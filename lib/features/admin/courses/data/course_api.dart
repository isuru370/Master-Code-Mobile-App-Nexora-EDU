import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/constants/api_constants.dart';
import '../../../../core/offline/offline_courses.dart';
import '../../../../core/offline/offline_engine.dart';
import '../../../../core/storage/session_storage.dart';
import 'course_models.dart';

/// Calls /api/courses/... (staff app). Throws [CourseApiException] with the
/// server's message (or the first validation error) when something fails.
///
/// No internet / server not reachable: today's class days, attendance,
/// enrolling and payments work from the offline data ([OfflineCourses]).
class CourseApi {
  const CourseApi();

  static String get _base => '${ApiConstants.apiUrl}/courses';

  /* ----------------------------- Attendance ----------------------------- */

  /// Class days on [date] (yyyy-MM-dd), default today.
  Future<List<CourseSessionItem>> sessions({String? date}) async {
    final query = date == null ? '' : '?date=$date';
    dynamic sessions;
    try {
      final body = await _get('$_base/sessions$query');
      sessions = _data(body)['sessions'];
    } on _Offline {
      if (date != null && date != _today()) {
        throw const CourseApiException('No internet. Only today\'s class days are on this phone.');
      }
      sessions = await _offline(OfflineCourses.sessions);
    }

    return sessions is List
        ? sessions
            .whereType<Map<String, dynamic>>()
            .map(CourseSessionItem.fromJson)
            .toList()
        : <CourseSessionItem>[];
  }

  Future<CourseAttendanceResult> markAttendance({
    required int sessionId,
    required String code,
    bool scanned = true,
  }) async {
    try {
      final body = await _post('$_base/sessions/$sessionId/attendance', {
        'code': code.trim(),
        'mark_method': scanned ? 'qr_mobile' : 'manual_mobile',
      });

      return CourseAttendanceResult.fromJson(_data(body), _message(body));
    } on _Offline {
      final data = await _offline(() => OfflineCourses.markAttendance(sessionId: sessionId, code: code.trim(), scanned: scanned));
      return CourseAttendanceResult.fromJson(data, data['_message']?.toString() ?? '');
    }
  }

  Future<CourseSessionReport> report(int sessionId) async {
    try {
      final body = await _get('$_base/sessions/$sessionId/report');

      return CourseSessionReport.fromJson(_data(body));
    } on _Offline {
      throw const CourseApiException('No internet. The class day report needs the internet.');
    }
  }

  /* ------------------------------ Payment ------------------------------- */

  Future<CourseStudentResult> student(String code) async {
    try {
      final body = await _post('$_base/student', {'code': code.trim()});

      return CourseStudentResult.fromJson(_data(body));
    } on _Offline {
      return CourseStudentResult.fromJson(await _offline(() => OfflineCourses.student(code.trim())));
    }
  }

  Future<CourseEnrollmentItem> enroll({
    required int courseId,
    required String code,
    required String paymentPlan,
    double? specialFee,
    String? specialFeeReason,
  }) async {
    try {
      final body = await _post('$_base/$courseId/enroll', {
        'code': code.trim(),
        'payment_plan': paymentPlan,
        if (specialFee != null) 'special_fee': specialFee,
        if (specialFee != null) 'special_fee_reason': specialFeeReason,
      });

      return CourseEnrollmentItem.fromJson(_map(_data(body)['enrollment']));
    } on _Offline {
      return CourseEnrollmentItem.fromJson(await _offline(() => OfflineCourses.enroll(
            courseId: courseId,
            code: code.trim(),
            paymentPlan: paymentPlan,
            specialFee: specialFee,
            specialFeeReason: specialFeeReason,
          )));
    }
  }

  Future<CourseReceipt> pay({
    required int enrollmentId,
    required double amount,
    required String paymentMethod,
    bool scanned = true,
  }) async {
    // a course enrolled offline is not on the server yet: offline only
    if (enrollmentId < 0) {
      return CourseReceipt.fromJson(await _offline(() => OfflineCourses.pay(enrollmentId: enrollmentId, amount: amount, scanned: scanned)));
    }

    try {
      final body = await _post('$_base/enrollments/$enrollmentId/pay', {
        'amount': amount,
        'payment_method': paymentMethod,
        'mark_method': scanned ? 'qr_mobile' : 'manual_mobile',
      });

      return CourseReceipt.fromJson(_map(_data(body)['receipt']));
    } on _Offline {
      return CourseReceipt.fromJson(await _offline(() => OfflineCourses.pay(enrollmentId: enrollmentId, amount: amount, scanned: scanned)));
    }
  }

  Future<CourseReceipt> receipt(int paymentId) async {
    try {
      final body = await _get('$_base/payments/$paymentId/receipt');

      return CourseReceipt.fromJson(_map(_data(body)['receipt']));
    } on _Offline {
      throw const CourseApiException('No internet. Printing an old receipt again needs the internet.');
    }
  }

  /* ------------------------------ Helpers ------------------------------- */

  Future<Map<String, dynamic>> _get(String url) async {
    final token = await SessionStorage.getToken();

    return _handle(
      () => http.get(Uri.parse(url), headers: ApiConstants.headers(token: token)).timeout(OfflineEngine.timeout),
    );
  }

  Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> data) async {
    final token = await SessionStorage.getToken();

    return _handle(
      () => http.post(
        Uri.parse(url),
        headers: ApiConstants.headers(token: token),
        body: jsonEncode(data),
      ).timeout(OfflineEngine.timeout),
    );
  }

  Future<Map<String, dynamic>> _handle(Future<http.Response> Function() call) async {
    final http.Response response;

    try {
      response = await call();
    } catch (e) {
      // no internet / server not reachable -> offline; a slow server -> its message
      try {
        await OfflineEngine.offlineOrThrow(e);
      } on ServerSlowException catch (slow) {
        throw CourseApiException(slow.message);
      } on http.ClientException catch (ce) {
        throw CourseApiException(ce.message);
      }
      throw const _Offline();
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const CourseApiException('The server sent an unexpected response. Please try again.');
    }

    final body = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    if (response.statusCode == 404) {
      throw CourseApiException(
        _message(body).isNotEmpty && _message(body) != 'Not Found'
            ? _message(body)
            : 'Not found. Courses may be switched off for this institute.',
        statusCode: 404,
      );
    }

    // 422: show the first validation error ("No student found for ...")
    final errors = body['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final first = errors.values.first;
      if (first is List && first.isNotEmpty) {
        throw CourseApiException(first.first.toString(), statusCode: response.statusCode);
      }
    }

    throw CourseApiException(
      _message(body).isNotEmpty ? _message(body) : 'Something went wrong. Please try again.',
      statusCode: response.statusCode,
    );
  }

  /// An offline answer; its errors as [CourseApiException] (no "Exception:" prefix).
  static Future<T> _offline<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on CourseApiException {
      rethrow;
    } catch (e) {
      throw CourseApiException(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  static String _today() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static Map<String, dynamic> _data(Map<String, dynamic> body) => _map(body['data']);

  static Map<String, dynamic> _map(dynamic value) =>
      value is Map<String, dynamic> ? value : <String, dynamic>{};

  static String _message(Map<String, dynamic> body) => body['message']?.toString() ?? '';
}

class CourseApiException implements Exception {
  final String message;
  final int? statusCode;

  const CourseApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// The call did not reach the server: answer from the offline data.
class _Offline implements Exception {
  const _Offline();
}
