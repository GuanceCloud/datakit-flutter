void validateSamplingPercentage(String name, double? value) {
  if (value != null && (!value.isFinite || value < 0 || value > 100)) {
    throw ArgumentError.value(
        value, name, 'must be finite and between 0 and 100');
  }
}
