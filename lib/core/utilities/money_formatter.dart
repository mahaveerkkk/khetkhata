import 'package:intl/intl.dart';

class MoneyFormatter {
  MoneyFormatter._();

  static final NumberFormat _indianWhole = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static final NumberFormat _indianDecimal = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  /// Formats integer paise to Indian Rupee string, e.g. 500000 -> ₹5,000.
  static String format(int paise, {bool showSign = false}) {
    final isNegative = paise < 0;
    final absPaise = paise.abs();
    final rupees = absPaise ~/ 100;
    final remPaise = absPaise % 100;

    final formatted = remPaise == 0
        ? _indianWhole.format(rupees)
        : _indianDecimal.format(absPaise / 100.0);

    if (isNegative) return '-$formatted';
    if (showSign && paise > 0) return '+$formatted';
    return formatted;
  }

  /// Parses user rupee input (e.g. "1,250.50" or "500") into exact integer paise.
  /// Returns null if invalid or negative.
  static int? parseRupeesToPaise(String raw) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll('₹', '');
    if (cleaned.isEmpty) return null;

    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(cleaned);
    if (match == null) return null;

    final wholePart = int.tryParse(match.group(1)!);
    if (wholePart == null) return null;

    final fracRaw = match.group(2) ?? '';
    final fracPadded = fracRaw.padRight(2, '0');
    final fracPart = int.tryParse(fracPadded) ?? 0;

    return wholePart * 100 + fracPart;
  }

  /// Converts paise to plain editable string (e.g. 125050 -> "1250.50", 50000 -> "500").
  static String toEditableString(int paise) {
    final rupees = paise ~/ 100;
    final rem = paise % 100;
    if (rem == 0) return rupees.toString();
    return '$rupees.${rem.toString().padLeft(2, '0')}';
  }
}
