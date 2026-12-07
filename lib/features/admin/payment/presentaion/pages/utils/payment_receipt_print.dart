import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:intl/intl.dart';

import '../../../../../../core/receipt/receipt_settings.dart';
import '../../../../../../core/utils/app_datetime.dart';
import '../../../../../../core/utils/printer_service.dart';

class PaymentReceiptPrint {
  const PaymentReceiptPrint._();

  /// "2026-10", "2026-10-01" or "2026-10-01T00:00:00..." -> "2026 Oct".
  /// Anything else is printed as it is.
  static String monthLabel(String value) => AppDateTime.yearMonthLabel(value);

  static Future<void> printReceipt({
    required PrinterService printerService,
    required String instituteName,
    required String studentName,
    required String studentId,
    required String paymentMonth,
    String paymentMethod = '', // not printed on the receipt
    required List<ReceiptClassDetail> classes,
    PaperSize paperSize = PaperSize.mm58,
    double multiClassDiscount = 0,
  }) async {
    // What to print (web: Settings > Receipt); all on if not reachable
    final settings = await ReceiptSettings.load();

    final bytes = await buildReceiptData(
      settings: settings,
      instituteName: instituteName,
      studentName: studentName,
      studentId: studentId,
      paymentMonth: paymentMonth,
      classes: classes,
      paperSize: paperSize,
      multiClassDiscount: multiClassDiscount,
    );

    await printerService.printData(bytes);
  }

  static Future<List<int>> buildReceiptData({
    required String instituteName,
    required String studentName,
    required String studentId,
    required String paymentMonth,
    required List<ReceiptClassDetail> classes,
    PaperSize paperSize = PaperSize.mm58,
    ReceiptSettings settings = ReceiptSettings.allOn,
    double multiClassDiscount = 0,
  }) async {
    final profile = await CapabilityProfile.load();

    final generator = Generator(
      paperSize,
      profile,
    );

    final now = DateTime.now();

    final formattedDate = DateFormat(
      'yyyy-MM-dd HH:mm',
    ).format(now);

    final bytes = <int>[];

    bytes.addAll(
      generator.reset(),
    );

    // =========================================================
    // HEADER
    // =========================================================

    // Institute name (Settings > Receipt can turn it off)
    if (settings.instituteName) {
      bytes.addAll(
        generator.text(
          instituteName.toUpperCase(),
          styles: const PosStyles(
            align: PosAlign.center,
            bold: true,
            height: PosTextSize.size2,
          ),
        ),
      );
    }

    // Title (Settings > Receipt, e.g. PAYMENT SLIP)
    bytes.addAll(
      generator.text(
        settings.title,
        // no institute name: the title is the big top line
        styles: PosStyles(
          align: PosAlign.center,
          bold: true,
          height: settings.instituteName ? PosTextSize.size1 : PosTextSize.size2,
        ),
      ),
    );

    bytes.addAll(
      generator.hr(),
    );

    // =========================================================
    // RECEIPT INFO
    // =========================================================

    if (settings.date) {
      bytes.addAll(
        generator.text(
          'Date  : $formattedDate',
        ),
      );
    }

    if (settings.month) {
      bytes.addAll(
        generator.text(
          'Month : ${monthLabel(paymentMonth)}',
        ),
      );
    }

    if (settings.date || settings.month) {
      bytes.addAll(
        generator.hr(),
      );
    }

    // =========================================================
    // STUDENT DETAILS
    // =========================================================

    if (settings.studentName || settings.studentId) {
      bytes.addAll(
        generator.text(
          'STUDENT DETAILS',
          styles: const PosStyles(
            bold: true,
          ),
        ),
      );

      if (settings.studentName) {
        bytes.addAll(
          generator.text(
            'Name : $studentName',
          ),
        );
      }

      if (settings.studentId) {
        bytes.addAll(
          generator.text(
            'ID   : $studentId',
          ),
        );
      }

      bytes.addAll(
        generator.hr(),
      );
    }

    // =========================================================
    // CLASS DETAILS
    // =========================================================

    for (final item in classes) {
      // -------------------------------------------------------
      // Class
      // -------------------------------------------------------

      if (item.className.isNotEmpty) {
        bytes.addAll(
          generator.text(
            item.className,
            styles: const PosStyles(
              bold: true,
            ),
          ),
        );
      }

      // -------------------------------------------------------
      // Grade
      // -------------------------------------------------------

      if (settings.grade && item.grade.isNotEmpty) {
        bytes.addAll(
          generator.text(
            'Grade   : ${item.grade}',
          ),
        );
      }

      // -------------------------------------------------------
      // Teacher
      // -------------------------------------------------------

      if (settings.teacher && item.teacherName.isNotEmpty) {
        bytes.addAll(
          generator.text(
            'Teacher : ${item.teacherName}',
          ),
        );
      }

      // -------------------------------------------------------
      // Category
      // -------------------------------------------------------

      if (settings.category && item.categoryName.isNotEmpty) {
        bytes.addAll(
          generator.text(
            'Category: ${item.categoryName}',
          ),
        );
      }

      // -------------------------------------------------------
      // Fee Option
      // -------------------------------------------------------

      if (settings.feeOption && item.feeOptionName.isNotEmpty) {
        bytes.addAll(
          generator.text(
            'Option  : ${item.feeOptionName}',
          ),
        );
      }

      // -------------------------------------------------------
      // Receipt Number
      // -------------------------------------------------------

      if (settings.receiptNumber && item.receiptNumber.isNotEmpty) {
        bytes.addAll(
          generator.text(
            'Receipt : ${item.receiptNumber}',
          ),
        );

        // taken offline: the number printed on the phone then
        if (item.offlineReceiptNumber != null && item.offlineReceiptNumber != item.receiptNumber) {
          bytes.addAll(
            generator.text(
              'Offline : ${item.offlineReceiptNumber}',
            ),
          );
        }
      }

      // Per class day: the day paid
      if (item.classDay != null && item.classDay!.isNotEmpty) {
        bytes.addAll(
          generator.text(
            'Day : ${item.classDay}',
          ),
        );
      }

      // -------------------------------------------------------
      // Class fee = the amount paid (minus the hall fee, shown
      // on its own line only when it is not 0)
      // -------------------------------------------------------

      if (settings.fees) {
        bytes.addAll(
          generator.row([
            PosColumn(text: 'Class fee', width: 6),
            PosColumn(
              text: 'LKR ${item.paidClassFee.toStringAsFixed(2)}',
              width: 6,
              styles: const PosStyles(align: PosAlign.right, bold: true),
            ),
          ]),
        );

        if (item.hallFee > 0) {
          bytes.addAll(
            generator.row([
              PosColumn(text: 'Hall fee', width: 6),
              PosColumn(
                text: 'LKR ${item.hallFee.toStringAsFixed(2)}',
                width: 6,
                styles: const PosStyles(align: PosAlign.right, bold: true),
              ),
            ]),
          );
        }
      }

      bytes.addAll(
        generator.hr(
          ch: '-',
        ),
      );
    }

    // =========================================================
    // SUMMARY
    // =========================================================

    final total = classes.fold<double>(
      0,
      (sum, item) => sum + item.paidTotal,
    );

    final totalHallFee = classes.fold<double>(
      0,
      (sum, item) => sum + item.hallFee,
    );

    if (settings.fees && totalHallFee > 0 && classes.length > 1) {
      bytes.addAll(
        generator.row([
          PosColumn(text: 'Hall fee', width: 7),
          PosColumn(
            text: 'LKR ${totalHallFee.toStringAsFixed(2)}',
            width: 5,
            styles: const PosStyles(align: PosAlign.right),
          ),
        ]),
      );
    }

    // Several classes paid at once (Payment Rules): the total is already less it
    if (multiClassDiscount > 0) {
      bytes.addAll(
        generator.row([
          PosColumn(text: 'Multi-class disc.', width: 7),
          PosColumn(
            text: '-LKR ${multiClassDiscount.toStringAsFixed(2)}',
            width: 5,
            styles: const PosStyles(align: PosAlign.right),
          ),
        ]),
      );
    }

    // TOTAL: centered, bold, the amount in large letters
    bytes.addAll(
      generator.text(
        'TOTAL',
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
        ),
      ),
    );

    bytes.addAll(
      generator.text(
        'LKR ${total.toStringAsFixed(2)}',
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          width: PosTextSize.size2,
          height: PosTextSize.size2,
        ),
      ),
    );

    bytes.addAll(
      generator.hr(),
    );

    // =========================================================
    // PAYMENT COUNT
    // =========================================================

    if (settings.classesCount) {
      bytes.addAll(
        generator.text(
          'Classes Paid : ${classes.length}',
        ),
      );

      bytes.addAll(
        generator.hr(),
      );
    }

    // =========================================================
    // FOOTER
    // =========================================================


    bytes.addAll(
      generator.text(
        'Thank You',
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
        ),
      ),
    );

    if (settings.keepNote) {
      bytes.addAll(
        generator.text(
          'Please keep this receipt',
          styles: const PosStyles(
            align: PosAlign.center,
          ),
        ),
      );
    }

    // Institute's own line (e.g. a phone number)
    if (settings.footer.isNotEmpty) {
      bytes.addAll(
        generator.text(
          settings.footer,
          styles: const PosStyles(
            align: PosAlign.center,
          ),
        ),
      );
    }

    if (settings.noMargin) {
      // No blank paper after the slip: only enough to tear it off, then
      // "feed to the cutter and cut" (a printer without a cutter skips it)
      bytes.addAll(
        generator.feed(2),
      );

      bytes.addAll(const [0x1D, 0x56, 0x42, 0x00]);
    } else {
      bytes.addAll(
        generator.feed(1),
      );

      bytes.addAll(
        generator.cut(),
      );
    }

    return bytes;
  }
}


// =============================================================
// RECEIPT CLASS DETAIL
// =============================================================

class ReceiptClassDetail {
  final String className;
  final String grade;
  final String teacherName;
  final String categoryName;
  final String feeOptionName;
  final double classFee;

  /// Hall fee of the class (0 = no hall fee).
  final double hallFee;
  final String receiptNumber;

  /// Printed on the phone when it was taken offline (OF-...).
  final String? offlineReceiptNumber;

  /// Amount actually paid for this class (hall fee included).
  /// null = not known, the fee is printed.
  final double? paidAmount;

  /// Class fee + hall fee.
  double get totalFee => classFee + hallFee;

  /// What was paid: the entered amount, or the fee when not known.
  double get paidTotal => paidAmount ?? totalFee;

  /// Class part of what was paid (the hall fee is printed on its own).
  double get paidClassFee {
    final value = paidTotal - hallFee;
    return value < 0 ? 0 : value;
  }

  const ReceiptClassDetail({
    required this.className,
    required this.grade,
    required this.teacherName,
    required this.categoryName,
    required this.feeOptionName,
    required this.classFee,
    this.hallFee = 0,
    required this.receiptNumber,
    this.offlineReceiptNumber,
    this.paidAmount,
    this.classDay,
  });

  /// Per class day: the day paid.
  final String? classDay;
}