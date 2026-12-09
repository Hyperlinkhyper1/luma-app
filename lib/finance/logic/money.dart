import 'package:intl/intl.dart';

/// Formats ledger amounts in a display currency using its EUR exchange rate.
class FinanceMoney {
  const FinanceMoney({this.code = 'EUR', this.eurPerUnit = 1});

  final String code;
  final double eurPerUnit;

  String get symbol => NumberFormat.simpleCurrency(name: code).currencySymbol;

  String formatCents(int cents) => NumberFormat.currency(
    name: code,
    symbol: symbol,
    decimalDigits: 2,
  ).format(cents / eurPerUnit / 100);

  String formatSignedCents(int cents) {
    final formatted = formatCents(cents.abs());
    if (cents > 0) return '+$formatted';
    if (cents < 0) return '-$formatted';
    return formatted;
  }

  String allocationAmountText(int cents) =>
      cents < 0 ? '← ${formatCents(-cents)}' : '→ ${formatCents(cents)}';

  String compact(double euros) =>
      NumberFormat.compactSimpleCurrency(name: code).format(euros / eurPerUnit);

  String inputForCents(int cents) =>
      ((cents / eurPerUnit).round() / 100).toStringAsFixed(2);

  /// Recovers the original ledger value when an editor round-trips its amount.
  int? parseInput(String input, {int? originalCents}) {
    final cents = parseToCents(input);
    if (cents == null) return null;
    if (originalCents != null &&
        cents == (originalCents / eurPerUnit).round()) {
      return originalCents;
    }
    final euros = cents * eurPerUnit;
    return euros.abs() <= _maxExactCents ? euros.round() : null;
  }
}

String formatCents(int cents) => const FinanceMoney().formatCents(cents);

String formatSignedCents(int cents) =>
    const FinanceMoney().formatSignedCents(cents);

const _maxExactCents = 9007199254740991;

/// Parses free-form user input into cents, tolerating both Dutch ("1.234,56")
/// and plain ("1234.56") number styles. Returns null if it isn't a number.
int? parseToCents(String input) {
  var s = input.trim().replaceAll('€', '').replaceAll(' ', '');
  if (s.isEmpty) return null;

  final hasComma = s.contains(',');
  final hasDot = s.contains('.');
  if (hasComma && hasDot) {
    // Last separator is the decimal one; the other groups thousands.
    if (s.lastIndexOf(',') > s.lastIndexOf('.')) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (hasComma) {
    s = s.replaceAll(',', '.');
  }

  final value = double.tryParse(s);
  if (value == null) return null;
  final cents = value * 100;
  return cents.abs() <= _maxExactCents ? cents.round() : null;
}
