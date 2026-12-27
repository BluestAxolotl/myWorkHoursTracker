List<String> payRateValidationErrors(String raw) {
  final String value = raw.trim();
  final List<String> errors = <String>[];
  final double? parsed = double.tryParse(value);

  if (parsed == null || !parsed.isFinite || parsed <= 0) {
    errors.add('Enter a positive non-zero pay rate.');
  }

  if (!RegExp(r'^\d+\.\d{2}$').hasMatch(value)) {
    errors.add(
      'Enter pay rate with two decimal places; use 0 as the last decimal if needed.',
    );
  }

  return errors;
}
