import 'offline_pack.dart';
import 'offline_store.dart';
import 'offline_sync.dart';

/// Courses without internet, from the day's pack (pack['courses']), in the
/// same shapes as the online /api/courses calls, and queued for the server:
///
///  - course attendance   (course_attendance)
///  - enrolling           (course_enrollment; the new enrollment gets a
///                         negative id until the server saves it)
///  - course payments     (course_payment, offline receipt OF-...)
///
/// The same rules as the server: only the student's own course, a class day
/// of today that is not cancelled, a payment up to the balance (the
/// payments taken on this phone are counted).
class OfflineCourses {
  OfflineCourses._();

  static const _offlineNote = 'Saved on this phone (offline). It will be sent when online.';

  static Future<_CoursePack> _load() async {
    final pack = await OfflinePack.load();
    final courses = pack.json['courses'];
    if (courses is! Map) {
      throw Exception('No internet, and the course data is not on this phone.');
    }
    return _CoursePack(pack, Map<String, dynamic>.from(courses));
  }

  /* ------------------------------------------------------ attendance */

  /// GET /api/courses/sessions (today only).
  static Future<List<Map<String, dynamic>>> sessions() async {
    final c = await _load();
    return c.sessions.map(c.sessionJson).toList();
  }

  /// POST /api/courses/sessions/{id}/attendance -> data (+ message)
  static Future<Map<String, dynamic>> markAttendance({
    required int sessionId,
    required String code,
    required bool scanned,
  }) async {
    final c = await _load();
    final session = c.session(sessionId);
    if (session == null) throw Exception('This class day is not in today\'s offline data.');
    if (session['can_mark'] != true) throw Exception('This class day is over.');

    final student = c.pack.studentByCode(code);
    if (student == null) throw Exception('No student found for $code (offline).');
    final studentId = _int(student['id']);

    final enrollment = c.enrollmentOf(studentId, _int(session['course_id']));
    if (enrollment == null) {
      throw Exception('${student['name'] ?? code} is not enrolled in this course.');
    }

    final already = c.isMarked(sessionId, studentId);
    final now = DateTime.now();

    if (!already) {
      await OfflineStore.addToQueue({
        'local_uuid': OfflineStore.uuid(),
        'type': 'course_attendance',
        'happened_at': OfflineStore.timestamp(now),
        'student_id': studentId,
        ...c.pack.refs(studentId: studentId),
        'course_session_id': sessionId,
        'mark_method': scanned ? 'qr_mobile' : 'manual_mobile',
        '_status': 'pending',
        '_label': '${student['name'] ?? ''} - ${session['course_name'] ?? 'Course'}',
      });
      OfflineSync.instance.queued();
    }

    return {
      '_message': already ? 'Already marked for this class day (offline).' : 'Attendance marked. $_offlineNote',
      'already_marked': already,
      'attended_at': _dateTime(now),
      'student': c.studentJson(student),
      'session': c.sessionJson(session),
      'fees': c.feesOf(enrollment),
      'attendance': null,
    };
  }

  /* -------------------------------------------------------- payments */

  /// POST /api/courses/student
  static Future<Map<String, dynamic>> student(String code) async {
    final c = await _load();
    final student = c.pack.studentByCode(code);
    if (student == null) throw Exception('No student found for $code (offline).');
    final studentId = _int(student['id']);

    final enrollments = c.enrollmentsOf(studentId);
    final joined = enrollments.map((e) => _int(e['course_id'])).toSet();

    return {
      'student': c.studentJson(student),
      'enrollments': enrollments.map(c.enrollmentJson).toList(),
      'available_courses': c.courses.where((course) => !joined.contains(_int(course['id']))).toList(),
      // offline: cash only
      'payment_methods': const ['cash'],
    };
  }

  /// POST /api/courses/{course}/enroll -> the enrollment (negative id until saved)
  static Future<Map<String, dynamic>> enroll({
    required int courseId,
    required String code,
    required String paymentPlan,
    double? specialFee,
    String? specialFeeReason,
  }) async {
    final c = await _load();
    final course = c.course(courseId);
    if (course == null) throw Exception('This course is not in the offline data.');

    final student = c.pack.studentByCode(code);
    if (student == null) throw Exception('No student found for $code (offline).');
    final studentId = _int(student['id']);

    if (c.enrollmentOf(studentId, courseId) != null) {
      throw Exception('This student is already in this course.');
    }
    if (paymentPlan != 'full' && paymentPlan != 'installment') {
      throw Exception('Choose full payment or installments.');
    }
    if (specialFee != null && (specialFeeReason ?? '').trim().isEmpty) {
      throw Exception('Give a reason for the special fee.');
    }

    final standard = paymentPlan == 'full' ? _num(course['one_time_fee']) : _num(course['full_fee']);
    final total = specialFee ?? standard;
    final uuid = OfflineStore.uuid();
    final localId = await OfflineStore.nextLocalId();
    final now = DateTime.now();

    final row = {
      'id': localId,
      '_ref': uuid,
      'status': 'active',
      'student_id': studentId,
      'course_id': courseId,
      'course': {'id': courseId, 'code': course['code'], 'name': course['name']},
      'payment_plan': paymentPlan,
      'enrolled_at': _date(now),
      'fees': {
        'total_fee': total,
        'standard_fee': standard,
        'special_fee': specialFee != null,
        'fee_reason': specialFee != null ? specialFeeReason : null,
        'paid': 0,
        'balance': total,
        'overdue': 0,
        // the installments are made on the server
        'next_installment': null,
        'installments': const [],
      },
    };

    await OfflineStore.addToQueue({
      'local_uuid': uuid,
      'type': 'course_enrollment',
      'happened_at': OfflineStore.timestamp(now),
      'student_id': studentId,
      ...c.pack.refs(studentId: studentId),
      'course_id': courseId,
      'payment_plan': paymentPlan,
      if (specialFee != null) 'special_fee': specialFee,
      if (specialFee != null) 'special_fee_reason': specialFeeReason,
      '_row': row,
      '_status': 'pending',
      '_label': '${student['name'] ?? ''} - joined ${course['name'] ?? 'course'}',
    });
    OfflineSync.instance.queued();

    return row;
  }

  /// POST /api/courses/enrollments/{id}/pay -> the receipt to print
  static Future<Map<String, dynamic>> pay({
    required int enrollmentId,
    required double amount,
    required bool scanned,
  }) async {
    final c = await _load();
    final enrollment = c.enrollment(enrollmentId);
    if (enrollment == null) throw Exception('This course enrollment is not in the offline data.');

    final fees = c.feesOf(enrollment);
    final balance = _num(fees['balance']);
    if (balance <= 0) throw Exception('This course is already fully paid.');
    if (amount <= 0 || amount > balance + 0.009) {
      throw Exception('Amount must be between 1 and the balance (Rs. ${balance.toStringAsFixed(2)}).');
    }

    final studentId = _int(enrollment['student_id']);
    final student = c.pack.studentById(studentId);
    final receipt = await OfflineStore.nextReceiptNumber();
    final now = DateTime.now();

    await OfflineStore.addToQueue({
      'local_uuid': OfflineStore.uuid(),
      'type': 'course_payment',
      'happened_at': OfflineStore.timestamp(now),
      'student_id': studentId,
      ...c.pack.refs(studentId: studentId),
      if (enrollmentId > 0) 'course_enrollment_id': enrollmentId,
      if (enrollmentId < 0) 'course_enrollment_ref': enrollment['_ref'],
      'amount': amount,
      'receipt_number': receipt,
      'mark_method': scanned ? 'qr_mobile' : 'manual_mobile',
      '_enrollment': enrollmentId,
      '_status': 'pending',
      '_label': '${student?['name'] ?? ''} - ${enrollment['course']?['name'] ?? 'Course'} - Rs. ${amount.toStringAsFixed(2)}',
    });
    OfflineSync.instance.queued();

    final paid = _num(fees['paid']) + amount;
    final total = _num(fees['total_fee']);
    final course = c.course(_int(enrollment['course_id']));

    return {
      'id': 0,
      'institute_name': c.pack.json['institute_name'] ?? '',
      'branch': null,
      'title': 'COURSE PAYMENT (OFFLINE)',
      'receipt_number': receipt,
      'paid_at': _dateTime(now),
      'status': 'completed',
      'student_id': student?['custom_id'],
      'student_name': student?['name'],
      'course_code': course?['code'] ?? enrollment['course']?['code'],
      'course_name': course?['name'] ?? enrollment['course']?['name'],
      'payment_method': 'cash',
      'amount': amount,
      'special_fee_reason': fees['special_fee'] == true ? fees['fee_reason'] : null,
      'course_fee': total,
      'total_paid': paid,
      'balance': (total - paid) < 0 ? 0 : total - paid,
      'next_due_date': null,
      'next_due_amount': null,
      'taken_by': null,
    };
  }

  /* --------------------------------------------------------- helpers */

  static int _int(dynamic v) => int.tryParse(v?.toString() ?? '') ?? 0;

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _date(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)}';

  static String _dateTime(DateTime t) => '${_date(t)} ${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';
}

/// pack['courses'] with what this phone did offline on top.
class _CoursePack {
  _CoursePack(this.pack, this.data);

  final OfflinePack pack;
  final Map<String, dynamic> data;

  static int _int(dynamic v) => OfflineCourses._int(v);

  static double _num(dynamic v) => OfflineCourses._num(v);

  List<Map<String, dynamic>> _list(String key) =>
      (data[key] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  late final List<Map<String, dynamic>> courses = _list('courses');
  late final List<Map<String, dynamic>> sessions = _list('sessions');

  /// The pack's enrollments and the ones made on this phone (not sent yet).
  late final List<Map<String, dynamic>> enrollments = [
    ..._list('enrollments'),
    ...pack.queue
        .where((q) => q['type'] == 'course_enrollment' && q['_status'] == 'pending' && q['_row'] is Map)
        .map((q) => Map<String, dynamic>.from(q['_row'] as Map)),
  ];

  DateTime? get _packTime => DateTime.tryParse(pack.json['generated_at']?.toString() ?? '');

  /// Course items of the phone not in the pack yet: waiting, or sent after it was made.
  Iterable<Map<String, dynamic>> _phoneItems(String type) => pack.queue.where((q) {
        if (q['type'] != type) return false;
        final status = q['_status'];
        if (status == 'pending') return true;
        if (status != 'synced') return false;
        final at = DateTime.tryParse(q['happened_at']?.toString() ?? '');
        final packTime = _packTime;
        return at != null && packTime != null && at.isAfter(packTime);
      });

  Map<String, dynamic>? course(int id) {
    for (final c in courses) {
      if (_int(c['id']) == id) return c;
    }
    return null;
  }

  Map<String, dynamic>? session(int id) {
    for (final s in sessions) {
      if (_int(s['id']) == id) return s;
    }
    return null;
  }

  Map<String, dynamic>? enrollment(int id) {
    for (final e in enrollments) {
      if (_int(e['id']) == id) return e;
    }
    return null;
  }

  List<Map<String, dynamic>> enrollmentsOf(int studentId) =>
      enrollments.where((e) => _int(e['student_id']) == studentId).toList();

  Map<String, dynamic>? enrollmentOf(int studentId, int courseId) {
    for (final e in enrollmentsOf(studentId)) {
      if (_int(e['course_id']) == courseId) return e;
    }
    return null;
  }

  bool isMarked(int sessionId, int studentId) {
    final s = session(sessionId);
    final onServer = (s?['marked_student_ids'] as List? ?? const []).map(_int).contains(studentId);
    return onServer ||
        _phoneItems('course_attendance').any((q) => _int(q['course_session_id']) == sessionId && _int(q['student_id']) == studentId);
  }

  /// The enrollment's fees with the payments taken on this phone.
  Map<String, dynamic> feesOf(Map<String, dynamic> enrollment) {
    final fees = Map<String, dynamic>.from(enrollment['fees'] as Map? ?? const {});
    final id = _int(enrollment['id']);
    final phonePaid = _phoneItems('course_payment')
        .where((q) => _int(q['_enrollment']) == id || _int(q['course_enrollment_id']) == id)
        .fold<double>(0, (sum, q) => sum + _num(q['amount']));

    if (phonePaid > 0) {
      final total = _num(fees['total_fee']);
      final paid = _num(fees['paid']) + phonePaid;
      fees['paid'] = paid;
      fees['balance'] = total - paid < 0 ? 0 : total - paid;
    }
    return fees;
  }

  Map<String, dynamic> enrollmentJson(Map<String, dynamic> e) => {
        ...e,
        'fees': feesOf(e),
      };

  Map<String, dynamic> sessionJson(Map<String, dynamic> s) {
    final id = _int(s['id']);
    final phone = _phoneItems('course_attendance').where((q) => _int(q['course_session_id']) == id).length;
    return {
      ...s,
      'present_count': _int(s['present_count']) + phone,
    };
  }

  /// No phone numbers offline.
  Map<String, dynamic> studentJson(Map<String, dynamic> s) => {
        'id': s['id'],
        'custom_id': s['custom_id'],
        'initial_name': s['initial_name'] ?? s['name'],
        'mobile': null,
        'guardian_mobile': null,
        'img_url': null,
      };
}
