/// Formats d'affichage partagés (écrans et documents imprimés).
library;

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// « 05/11/2026 ».
String formatDay(DateTime value) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(value.day)}/${two(value.month)}/${value.year}';
}

/// Montant en dinars avec séparateur de milliers : « 12 500,00 DA ».
String formatAmount(double value) {
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final digits = parts.first;
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    buffer.write(digits[i]);
    if (remaining > 1 && remaining % 3 == 1) {
      buffer.write(' ');
    }
  }
  return '${negative ? '-' : ''}$buffer,${parts.last} DA';
}

/// « 12 », « 2,5 ».
String formatQuantity(double value) {
  if (value == value.roundToDouble()) {
    return value.toStringAsFixed(0);
  }
  return value.toStringAsFixed(2).replaceAll('.', ',');
}
