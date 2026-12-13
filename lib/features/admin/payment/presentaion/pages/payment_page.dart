import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:month_year_picker/month_year_picker.dart';

import '../../../../../core/institute/institute_info.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/utils/app_datetime.dart';
import '../../../../../core/utils/printer_service.dart';
import '../../../qr/data/datasources/scan_payment_remote_datasource.dart';
import '../../../qr/data/model/scan_payment_new/scan_payment_class_model.dart';
import '../../../qr/data/model/scan_payment_new/scan_payment_response_model.dart';
import '../../data/models/mark_payment_item_model.dart';
import '../../data/models/mark_payment_request_model.dart';
import '../../data/models/mark_payment_response_model.dart';
import '../../data/payment_month_info.dart';
import '../bloc/mark_payment/mark_payment_bloc.dart';
import 'utils/payment_receipt_print.dart';

class PaymentPage extends StatefulWidget {
  final String? markMethod;
  final ScanPaymentResponseModel paymentResponse;

  const PaymentPage({
    super.key,
    required this.paymentResponse,
    this.markMethod,
  });

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  final PrinterService _printerService = PrinterService();

  final Set<int> _selectedEnrollmentIds = <int>{};

  DateTime _selectedPaymentDate = DateTime.now();

  bool _isSubmitting = false;

  bool _skipping = false;

  /// Old class after a Promote Class: months still to pay, and a button to
  /// skip them so the new class shows instead.
  Widget _previousClassBox(ScanPaymentClassModel payment) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xfffffbeb),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xfffcd34d)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.history_rounded, size: 18, color: Color(0xffb45309)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Previous class (promoted)',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: Color(0xff92400e),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'To pay: ${payment.previousDueMonths.join(', ')}',
            style: const TextStyle(fontSize: 13, color: Color(0xff92400e)),
          ),
          const SizedBox(height: 4),
          const Text(
            'The new class shows after these are paid or skipped.',
            style: TextStyle(fontSize: 12, color: Color(0xffa16207)),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _skipping || payment.enrollmentId == null
                  ? null
                  : () => _skipPreviousClass(payment),
              icon: const Icon(Icons.skip_next_rounded, size: 18),
              label: Text(_skipping ? 'Skipping...' : 'Skip previous class'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xffb45309),
                side: const BorderSide(color: Color(0xfff59e0b)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _skipPreviousClass(ScanPaymentClassModel payment) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Skip previous class?'),
        content: Text(
          '${payment.className}: ${payment.previousDueMonths.join(', ')} '
          'will not be asked again and the new class will show. '
          'An admin can undo this from the website.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Skip'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;

    setState(() => _skipping = true);

    try {
      final message = await ScanPaymentRemoteDatasource()
          .skipPreviousClass(payment.enrollmentId!);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$message Scan the student again.'),
          backgroundColor: AppColors.success,
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      setState(() => _skipping = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final student = widget.paymentResponse.student;
    final classes = widget.paymentResponse.classes;

    if (student == null) {
      return const Scaffold(body: Center(child: Text('No student data found')));
    }

    return BlocListener<MarkPaymentBloc, MarkPaymentState>(
      listener: (context, state) async {
        if (!mounted) return;

        if (state is MarkPaymentLoading) {
          setState(() {
            _isSubmitting = true;
          });
        } else if (state is MarkPaymentLoaded) {
          final response = state.response;

          // ============================================================
          // PRINT BACKEND RECEIPT (Payment Rules: only when it is on;
          // a receipt can still be reprinted from Today Payments)
          // ============================================================

          if (response.printReceipt) {
            try {
              await _printBulkReceipt(paymentResponse: response);
            } catch (e) {
              if (!mounted) return;

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: AppColors.warning,
                  content: Text('Receipt print failed: $e'),
                ),
              );
            }
          }

          setState(() {
            _isSubmitting = false;
            _selectedEnrollmentIds.clear();
          });

          if (!mounted) return;

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppColors.success,
              content: Text('Payments saved successfully'),
            ),
          );

          Future.delayed(const Duration(milliseconds: 900), () {
            if (!mounted) return;

            Navigator.pop(context);
          });
        } else if (state is MarkPaymentError) {
          setState(() {
            _isSubmitting = false;
          });

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppColors.danger,
              content: Text(state.message),
            ),
          );
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,

        appBar: AppBar(
          title: const Text(
            'Student Payments',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),

        body: SafeArea(
          child: Column(
            children: [
              // ============================================================
              // STUDENT HEADER
              // ============================================================
              Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: AppColors.largeShadow,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: Colors.white,

                      backgroundImage: student.imageUrl.isNotEmpty
                          ? NetworkImage(student.imageUrl)
                          : null,

                      child: student.imageUrl.isEmpty
                          ? const Icon(
                              Icons.person_rounded,
                              size: 32,
                              color: AppColors.primary,
                            )
                          : null,
                    ),

                    const SizedBox(width: 16),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            student.initialName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),

                          const SizedBox(height: 6),

                          Text(
                            'Student ID: ${student.customId}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.w500,
                            ),
                          ),

                          const SizedBox(height: 4),

                          Text(
                            'Mobile: ${student.guardianMobile}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ============================================================
              // CLASSES
              // ============================================================
              Expanded(
                child: classes.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.payments_outlined,
                              size: 80,
                              color: AppColors.textMuted,
                            ),

                            const SizedBox(height: 14),

                            Text(
                              'No Classes Available',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.darkLight,
                              ),
                            ),

                            const SizedBox(height: 8),

                            Text(
                              'This student has no active class enrollments.',
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        itemCount: classes.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          final payment = classes[index];

                          final latestPayment = payment.lastPayment;

                          final isSelected = _selectedEnrollmentIds.contains(
                            payment.enrollmentId,
                          );

                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.primary
                                    : AppColors.border,
                                width: isSelected ? 2 : 1,
                              ),
                              boxShadow: AppColors.softShadow,
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: payment.isFreeCard
                                  ? null
                                  : () {
                                      setState(() {
                                        if (isSelected) {
                                          _selectedEnrollmentIds.remove(
                                            payment.enrollmentId,
                                          );
                                        } else {
                                          _selectedEnrollmentIds.add(
                                            payment.enrollmentId!,
                                          );
                                        }
                                      });
                                    },
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // ==================================================
                                    // CLASS TITLE
                                    // ==================================================
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  payment.className,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w800,
                                                    color: AppColors.dark,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),

                                        Checkbox(
                                          value: isSelected,
                                          activeColor: AppColors.primary,
                                          visualDensity: VisualDensity.compact,
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              5,
                                            ),
                                          ),
                                          onChanged: payment.isFreeCard
                                              ? null
                                              : (value) {
                                                  setState(() {
                                                    if (value == true) {
                                                      _selectedEnrollmentIds
                                                          .add(
                                                            payment
                                                                .enrollmentId!,
                                                          );
                                                    } else {
                                                      _selectedEnrollmentIds
                                                          .remove(
                                                            payment
                                                                .enrollmentId,
                                                          );
                                                    }
                                                  });
                                                },
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 16),

                                    // ==================================================
                                    // BADGES
                                    // ==================================================
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        _premiumBadge(
                                          icon: Icons.category_rounded,
                                          text: payment.categoryName,
                                          color: AppColors.warning,
                                        ),

                                        _premiumBadge(
                                          icon: Icons.school_rounded,
                                          text: 'Grade ${payment.grade}',
                                          color: AppColors.violet,
                                        ),

                                        _premiumBadge(
                                          icon: Icons.payments_rounded,
                                          text: payment.isFreeCard
                                              ? 'Free Card'
                                              : 'LKR ${_formatAmount(payment.finalFee)}',
                                          color: AppColors.primary,
                                        ),

                                        // Hall fee is part of the amount above
                                        if (!payment.isFreeCard &&
                                            payment.hallFee > 0)
                                          _premiumBadge(
                                            icon: Icons.meeting_room_rounded,
                                            text:
                                                'Class ${_formatAmount(payment.classFee)} + Hall ${_formatAmount(payment.hallFee)}',
                                            color: AppColors.info,
                                          ),

                                        _premiumBadge(
                                          icon: Icons.person_rounded,
                                          text: payment.teacherInitials,
                                          color: AppColors.success,
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 12),

                                    if (payment.isPreviousClass &&
                                        payment.previousDueMonths.isNotEmpty)
                                      _previousClassBox(payment),

                                    // ==================================================
                                    // PAYMENT STATUS
                                    // ==================================================
                                    if (!payment.isFreeCard)
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xfff8fafc),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: Border.all(
                                            color: AppColors.border,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            // ==========================================================
                                            // PAYMENT STATUS HEADER
                                            // ==========================================================
                                            Row(
                                              children: [
                                                const Icon(
                                                  Icons.receipt_long_rounded,
                                                  size: 18,
                                                ),

                                                const SizedBox(width: 8),

                                                const Expanded(
                                                  child: Text(
                                                    'Last Payment Month',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                ),

                                                _paymentStatusBadge(
                                                  _getCurrentMonthPaymentStatus(
                                                    payment,
                                                  ),
                                                ),
                                              ],
                                            ),

                                            // ==========================================================
                                            // LATEST PAYMENT
                                            // ==========================================================
                                            if (latestPayment != null) ...[
                                              const SizedBox(height: 8),

                                              const Divider(height: 1),

                                              const SizedBox(height: 10),

                                              Row(
                                                children: [
                                                  // AMOUNT
                                                  Expanded(
                                                    child: _paymentInfoItem(
                                                      title: 'Amount',
                                                      value:
                                                          'LKR ${_formatAmount(latestPayment.amount)}',
                                                      icon: Icons
                                                          .payments_rounded,
                                                    ),
                                                  ),

                                                  const SizedBox(width: 8),

                                                  // MONTH
                                                  Expanded(
                                                    child: _paymentInfoItem(
                                                      title: 'Month',
                                                      value:
                                                          _formatPaymentMonth(
                                                            latestPayment
                                                                .paymentMonth!,
                                                          ),
                                                      icon: Icons
                                                          .calendar_month_rounded,
                                                    ),
                                                  ),

                                                  const SizedBox(width: 8),
                                                ],
                                              ),
                                            ] else ...[
                                              const SizedBox(height: 10),

                                              Text(
                                                'No payments made yet.',
                                                style: TextStyle(
                                                  color:
                                                      AppColors.textSecondary,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),

              // ============================================================
              // PAY BUTTON
              // ============================================================
              Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                decoration: const BoxDecoration(color: Colors.white),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isSubmitting || _selectedEnrollmentIds.isEmpty
                        ? null
                        : () => _showPayDialog(classes),
                    icon: _isSubmitting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.payments_rounded),
                    label: Text(
                      _isSubmitting
                          ? 'Processing...'
                          : 'Pay ${_selectedEnrollmentIds.length} Selected Class(es)',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // DEFAULT PAYMENT MONTH
  // ==========================================================================

  DateTime _getDefaultPaymentMonth(List<dynamic> selectedPayments) {
    final payablePayments = selectedPayments
        .where((item) => item.isFreeCard == false)
        .toList();

    if (payablePayments.isEmpty) {
      return DateTime.now();
    }

    // Single class payment
    if (payablePayments.length == 1) {
      final payment = payablePayments.first;
      final lastPayment = payment.lastPayment;

      // No previous payment
      if (lastPayment == null) {
        return DateTime.now();
      }

      try {
        final paymentMonth = lastPayment.paymentMonth.toString();

        DateTime lastMonth;

        if (paymentMonth.length >= 7) {
          lastMonth = DateTime.parse('${paymentMonth.substring(0, 7)}-01');
        } else {
          lastMonth = DateTime.parse('$paymentMonth-01');
        }

        // Always select NEXT month
        return DateTime(lastMonth.year, lastMonth.month + 1, 1);
      } catch (e) {
        return DateTime.now();
      }
    }

    // Multiple classes selected
    // Current month as default
    return DateTime(DateTime.now().year, DateTime.now().month, 1);
  }

  // ==========================================================================
  // PAYMENT DIALOG
  // ==========================================================================

  Future<void> _showPayDialog(List<dynamic> classes) async {
    final selectedPayments = classes
        .where((item) => _selectedEnrollmentIds.contains(item.enrollmentId))
        .where((item) => item.isFreeCard == false)
        .toList();

    if (selectedPayments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one payable class'),
        ),
      );

      return;
    }

    DateTime tempSelectedDate = _getDefaultPaymentMonth(selectedPayments);

    // Payment Rules (per institute): attendance this month, fee after the
    // rules, amount the cashier can change, optional tute. Without rules the
    // amounts stay the class fees, as before.
    final studentCode = widget.paymentResponse.student?.customId ?? '';
    final infos = <int, PaymentMonthInfo?>{};
    final giveTute = <int, bool>{};
    final chosenOption = <int, int?>{};
    // Payment Rules > multi-class discount: enrollment id => LKR off
    var multiClass = <int, double>{};
    // Per class day: enrollment id => the class days picked (schedule ids)
    final pickedDays = <int, Set<int>>{};
    final amountControllers = <int, TextEditingController>{
      for (final payment in selectedPayments)
        payment.enrollmentId as int: TextEditingController(
          text: _formatAmount(payment.finalFee),
        ),
    };
    var dialogOpen = true;
    var infoStarted = false;
    var loadingInfo = false;

    double amountOf(int enrollmentId) =>
        double.tryParse(amountControllers[enrollmentId]?.text.trim() ?? '') ??
        0;

    Future<void> loadInfos(StateSetter setDialogState) async {
      final month = DateFormat('yyyy-MM').format(tempSelectedDate);
      setDialogState(() => loadingInfo = true);

      final results = await Future.wait(
        selectedPayments.map(
          (payment) => PaymentMonthInfo.fetch(
            code: studentCode,
            enrollmentId: payment.enrollmentId as int,
            paymentMonth: month,
          ),
        ),
      );

      // Month changed again while loading, or the dialog was closed
      if (!dialogOpen ||
          month != DateFormat('yyyy-MM').format(tempSelectedDate)) {
        return;
      }

      setDialogState(() {
        for (var i = 0; i < selectedPayments.length; i++) {
          final payment = selectedPayments[i];
          final id = payment.enrollmentId as int;
          final info = results[i];

          infos[id] = info;
          giveTute[id] = false;

          // The student's own fee option first; the cashier can pick another
          final option = info != null && info.feeOptionEnabled
              ? info.studentOption
              : null;
          chosenOption[id] = option?.id;

          // No attendance this month (institute rule): no payment by default
          final amount = info != null && info.noAttendance
              ? 0
              : (option?.amount ?? payment.finalFee.toDouble());
          amountControllers[id]!.text = _formatAmount(amount);

          // Per class day: the first day to pay is picked; amount = days x fee
          final perDay = info?.perDay;
          if (perDay != null) {
            final first = perDay.firstOpen;
            pickedDays[id] = {if (first != null) first.scheduleId};
            amountControllers[id]!.text = _formatAmount(pickedDays[id]!.length * perDay.fee);
          } else {
            pickedDays.remove(id);
          }
        }

        // Several classes paid at once: the rule's amount off each class fee
        // (the server works it out the same way)
        multiClass = PaymentMonthInfo.multiClassDiscounts([
          for (final payment in selectedPayments)
            if (infos[payment.enrollmentId as int] != null && amountOf(payment.enrollmentId as int) > 0)
              infos[payment.enrollmentId as int]!,
        ]);
        multiClass.forEach((id, discount) {
          amountControllers[id]!.text = _formatAmount(amountOf(id) - discount);
        });

        loadingInfo = false;
      });
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            if (!infoStarted) {
              infoStarted = true;
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => loadInfos(setDialogState),
              );
            }

            final total = selectedPayments.fold<double>(
              0,
              (sum, payment) => sum + amountOf(payment.enrollmentId as int),
            );

            Future<void> pickMonth() async {
              final picked = await showMonthYearPicker(
                context: dialogContext,
                initialDate: tempSelectedDate,
                firstDate: DateTime.now().subtract(
                  const Duration(days: 365 * 5),
                ),
                lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
              );

              if (picked != null) {
                setDialogState(() {
                  tempSelectedDate = picked;
                });
                loadInfos(setDialogState);
              }
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              titlePadding: EdgeInsets.zero,
              contentPadding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              actionsPadding: const EdgeInsets.fromLTRB(14, 8, 14, 14),

              // ============================================================
              // HEADER: class count + payment month (tap to change)
              // ============================================================
              title: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Pay ${selectedPayments.length} class${selectedPayments.length == 1 ? '' : 'es'}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: pickMonth,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.calendar_month_rounded,
                                size: 16,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                DateFormat('yyyy MMM').format(tempSelectedDate),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                              const Icon(
                                Icons.arrow_drop_down,
                                color: AppColors.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (loadingInfo)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 6),
                          child: LinearProgressIndicator(minHeight: 2),
                        ),

                      ...selectedPayments.map((payment) {
                        final id = payment.enrollmentId as int;
                        final info = infos[id];
                        final editable = info?.customAmount ?? false;
                        final options = info != null && info.feeOptionEnabled
                            ? info.feeOptions
                            : const <PaymentFeeOption>[];

                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: info != null && info.alreadyPaid
                                  ? AppColors.danger
                                  : AppColors.border,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Class name + amount
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      payment.className,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.dark,
                                      ),
                                    ),
                                  ),
                                  if (!editable)
                                    Text(
                                      'LKR ${_formatAmount(amountOf(id))}',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                ],
                              ),

                              // Per class day: the days of the month to pay
                              if (info?.perDay != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Class days (LKR ${_formatAmount(info!.perDay!.fee)} a day)',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
                                ),
                                const SizedBox(height: 4),
                                if (info.perDay!.days.isEmpty)
                                  const Text(
                                    'No class days this month (the class needs a timetable).',
                                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                  ),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final day in info.perDay!.days)
                                      FilterChip(
                                        label: Text(
                                          day.open ? day.label : '${day.label} · ${day.statusLabel}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        selected: day.status == 'paid' || (pickedDays[id]?.contains(day.scheduleId) ?? false),
                                        onSelected: day.open
                                            ? (on) => setDialogState(() {
                                                  final set = pickedDays.putIfAbsent(id, () => <int>{});
                                                  on ? set.add(day.scheduleId) : set.remove(day.scheduleId);
                                                  amountControllers[id]!.text =
                                                      _formatAmount(set.length * info.perDay!.fee);
                                                })
                                            : null,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                  ],
                                ),
                                if (pickedDays[id]?.isEmpty ?? true) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    info.perDay!.days.any((d) => d.open)
                                        ? 'Choose the class day(s) to pay.'
                                        : 'No class day to pay this month. Remove this class to pay the others.',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.dangerText),
                                  ),
                                ],
                              ],

                              if ((multiClass[id] ?? 0) > 0) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Multi-class discount - LKR ${_formatAmount(multiClass[id])}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.successText,
                                  ),
                                ),
                              ],

                              // Attendance + already paid, in one line
                              if (info != null) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    _attendanceBox(info),
                                    if (info.alreadyPaid)
                                      _alreadyPaidChip(info.paidReceipt),
                                  ],
                                ),
                              ],

                              if (options.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                DropdownButtonFormField<int>(
                                  // new month = new list and selection
                                  key: ValueKey(
                                    'fee-option-$id-${info!.monthName}',
                                  ),
                                  initialValue: chosenOption[id],
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    labelText: 'Fee option',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  items: options
                                      .map(
                                        (option) => DropdownMenuItem<int>(
                                          value: option.id,
                                          child: Text(
                                            '${option.label} - LKR ${_formatAmount(option.amount)}'
                                            '${option.isStudentOption ? ' (student)' : ''}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (value) => setDialogState(() {
                                    chosenOption[id] = value;
                                    final picked = options.where(
                                      (o) => o.id == value,
                                    );
                                    if (picked.isNotEmpty) {
                                      amountControllers[id]!.text =
                                          _formatAmount(picked.first.amount);
                                    }
                                  }),
                                ),
                              ],

                              if (editable) ...[
                                const SizedBox(height: 8),
                                TextField(
                                  controller: amountControllers[id],
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  onChanged: (_) => setDialogState(() {}),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    labelText: 'Amount (LKR)',
                                    helperText: info!.noAttendance
                                        ? 'Leave 0 to skip'
                                        : 'Fee LKR ${_formatAmount(info.grossFee)}',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ],

                              if (info != null && info.tuteEnabled)
                                CheckboxListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  value: info.tuteIssued
                                      ? true
                                      : (giveTute[id] ?? false),
                                  onChanged: info.tuteIssued
                                      ? null
                                      : (value) => setDialogState(
                                          () => giveTute[id] = value ?? false,
                                        ),
                                  title: Text(
                                    info.tuteIssued
                                        ? 'Tute already given${info.tuteIssuedAt != null ? ' (${info.tuteIssuedAt})' : ''}'
                                        : 'Give ${info.monthName} tute',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                            ],
                          ),
                        );
                      }),

                      if (multiClass.isNotEmpty)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.successLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Multi-class discount: ${multiClass.length} classes x '
                            'LKR ${_formatAmount(multiClass.values.first)} = '
                            'LKR ${_formatAmount(multiClass.values.fold<double>(0, (a, b) => a + b))}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.successText,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // ============================================================
              // ACTIONS: Cancel + Pay in one row, total on the Pay button
              // ============================================================
              actions: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),

                    const SizedBox(width: 10),

                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        // a per class day class needs at least one day picked
                        onPressed: _isSubmitting ||
                                loadingInfo ||
                                selectedPayments.any((payment) {
                                  final id = payment.enrollmentId as int;
                                  return infos[id]?.perDay != null && (pickedDays[id]?.isEmpty ?? true);
                                })
                            ? null
                            : () {
                                setState(() {
                                  _selectedPaymentDate = tempSelectedDate;
                                });

                                final amounts = {
                                  for (final payment in selectedPayments)
                                    payment.enrollmentId as int: amountOf(
                                      payment.enrollmentId as int,
                                    ),
                                };
                                final tutes = Map<int, bool>.from(giveTute);
                                final feeOptions = Map<int, int?>.from(
                                  chosenOption,
                                );
                                final days = {
                                  for (final entry in pickedDays.entries)
                                    entry.key: entry.value.toList(),
                                };

                                Navigator.pop(dialogContext);

                                _submitBulkPayments(
                                  classes,
                                  amounts: amounts,
                                  giveTute: tutes,
                                  feeOptions: feeOptions,
                                  days: days,
                                );
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Pay LKR ${_formatAmount(total)}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );

    dialogOpen = false;

    // The dialog still rebuilds its fields during the closing animation, so
    // the controllers are disposed only after that has finished.
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      for (final controller in amountControllers.values) {
        controller.dispose();
      }
    });
  }

  /// Attendance of the payment month in one short line:
  /// green = came, amber = no attendance (rule: amount 0)
  Widget _attendanceBox(PaymentMonthInfo info) {
    final count = info.attendanceCount;
    final came = count > 0;
    final color = came ? AppColors.success : AppColors.warningText;

    final text = came
        ? 'Attendance: $count day${count == 1 ? '' : 's'}'
        : info.noAttendance
        ? 'No attendance · amount 0'
        : 'No attendance yet';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            came ? Icons.how_to_reg_rounded : Icons.event_busy_rounded,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  /// Red chip: this month is already paid (receipt number if known)
  Widget _alreadyPaidChip(String? receipt) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Already paid${receipt != null ? ' · $receipt' : ''}',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.dangerText,
        ),
      ),
    );
  }

  /// Latest payment: Amount / Month / Method, big enough to read at a glance
  Widget _paymentInfoItem({
    required String title,
    required String value,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: AppColors.primary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 4),

          // shrinks only when it would not fit the column
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // SUBMIT BULK PAYMENTS
  // ==========================================================================

  void _submitBulkPayments(
    List<dynamic> classes, {
    Map<int, double> amounts = const {},
    Map<int, bool> giveTute = const {},
    Map<int, int?> feeOptions = const {},
    Map<int, List<int>> days = const {},
  }) {
    final selectedPayments = classes
        .where((item) => _selectedEnrollmentIds.contains(item.enrollmentId))
        .where((item) => item.isFreeCard == false)
        // Payment Rules: a 0 amount (e.g. no fee this month) is not sent
        .where(
          (item) =>
              (amounts[item.enrollmentId] ?? item.finalFee.toDouble()) > 0,
        )
        .toList();

    if (selectedPayments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nothing to pay: no class has an amount above 0'),
        ),
      );

      return;
    }

    final student = widget.paymentResponse.student;

    if (student == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Student data not available')),
      );

      return;
    }

    final markMethod = widget.markMethod ?? 'manual_mobile';

    final paymentMonth = DateFormat('yyyy-MM').format(_selectedPaymentDate);

    /*
    |--------------------------------------------------------------------------
    | Payment Method
    |--------------------------------------------------------------------------
    |
    | Backend PaymentMarker defaults to cash when
    | payment_method is not supplied.
    |
    | So currently we use cash.
    |
    */

    const paymentMethod = 'cash';

    final request = MarkPaymentRequestModel(
      payments: selectedPayments.map((item) {
        final finalAmount =
            amounts[item.enrollmentId] ?? item.finalFee.toDouble();

        return MarkPaymentItemModel(
          code: student.customId,

          enrollmentId: item.enrollmentId,

          amount: finalAmount,

          discountAmount: 0,

          paymentMonth: paymentMonth,

          paidAt: DateTime.now(),

          paymentMethod: paymentMethod,

          markMethod: markMethod,

          giveTute: giveTute[item.enrollmentId] ?? false,

          feeOptionId: feeOptions[item.enrollmentId],

          // per class day: the days picked
          scheduleIds: days[item.enrollmentId] ?? const [],

          note:
              'Student Name ${student.initialName} | '
              '${item.className} | '
              '${item.categoryName} | '
              'Fee Option ${item.feeOption?.label ?? '-'} | '
              'Teacher ${item.teacherInitials} | '
              'Mobile payment',
        );
      }).toList(),
    );

    context.read<MarkPaymentBloc>().add(
      MarkPaymentRequested(requestModel: request),
    );
  }

  // ==========================================================================
  // PRINT BULK RECEIPT
  // ==========================================================================

  Future<void> _printBulkReceipt({
    required MarkPaymentResponseModel paymentResponse,
  }) async {
    final receipt = paymentResponse.receipt;

    if (receipt.classes.isEmpty) {
      return;
    }

    final classes = receipt.classes.map((item) {
      return ReceiptClassDetail(
        className: item.className,
        grade: item.grade,
        teacherName: item.teacherName,
        categoryName: item.categoryName,
        feeOptionName: item.feeOptionName,
        classFee: item.classFee,
        hallFee: item.hallFee,
        receiptNumber: item.receiptNumber,
        offlineReceiptNumber: item.offlineReceiptNumber,
        paidAmount: item.paidAmount,
        classDay: item.classDay,
      );
    }).toList();

    await PaymentReceiptPrint.printReceipt(
      printerService: _printerService,
      instituteName: InstituteInfo.name,
      studentName: receipt.studentDetails.name,
      studentId: receipt.studentDetails.customId,
      paymentMonth: DateFormat('yyyy-MM').format(_selectedPaymentDate),
      paymentMethod: receipt.paymentMethod,
      classes: classes,
      multiClassDiscount: receipt.multiClassDiscount,
    );
  }

  /*
    |--------------------------------------------------------------------------
    | Fallback
    |--------------------------------------------------------------------------
    */
}

// ==========================================================================
// PAYMENT STATUS BADGE
// ==========================================================================

Widget _paymentStatusBadge(String status) {
  final normalized = status.toLowerCase();

  Color color;

  if (normalized == 'paid' ||
      normalized == 'completed' ||
      normalized == 'fully_paid') {
    color = AppColors.success;
  } else if (normalized == 'partial' || normalized == 'partially_paid') {
    color = AppColors.warning;
  } else {
    color = AppColors.danger;
  }

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      status.isEmpty ? 'Pending' : status,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );
}

// ==========================================================================
// PREMIUM BADGE
// ==========================================================================

Widget _premiumBadge({
  required IconData icon,
  required String text,
  required Color color,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),

        const SizedBox(width: 6),

        Text(
          text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

// ==========================================================================
// FORMAT AMOUNT
// ==========================================================================

String _formatAmount(dynamic value) {
  final amount = _toDouble(value);

  if (amount == amount.roundToDouble()) {
    return amount.toStringAsFixed(0);
  }

  return amount.toStringAsFixed(2);
}

/// "2026-10" -> "2026 Oct"
String _formatPaymentMonth(String value) => AppDateTime.yearMonthLabel(value);

String _getCurrentMonthPaymentStatus(dynamic payment) {
  final lastPayment = payment.lastPayment;

  if (lastPayment == null) {
    return 'unpaid';
  }

  final paymentMonth = lastPayment.paymentMonth?.toString() ?? '';

  if (paymentMonth.isEmpty) {
    return 'unpaid';
  }

  try {
    final paidDate = DateTime.parse(
      paymentMonth.length >= 7
          ? '${paymentMonth.substring(0, 7)}-01'
          : '$paymentMonth-01',
    );

    final now = DateTime.now();

    if (paidDate.year == now.year && paidDate.month == now.month) {
      return 'paid';
    }

    return 'unpaid';
  } catch (e) {
    return 'unpaid';
  }
}

double _toDouble(dynamic value) {
  if (value == null) {
    return 0;
  }

  if (value is num) {
    return value.toDouble();
  }

  return double.tryParse(value.toString()) ?? 0;
}
