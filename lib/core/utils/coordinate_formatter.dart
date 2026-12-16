/// Formats a decimal-degree latitude as degrees, minutes, and seconds (DMS).
///
/// Uses integer arithmetic on scaled seconds so rounding carries cleanly into
/// minutes and degrees (e.g. `12.999999999` becomes `13° 00' 00.00" N`, never
/// `12° 59' 60.00" N`).
String decimalToDmsLatitude(double lat, int decimalPlaces) {
  return _formatDms(
    lat,
    decimalPlaces: decimalPlaces,
    positiveDir: 'N',
    negativeDir: 'S',
  );
}

/// Formats a decimal-degree longitude as degrees, minutes, and seconds (DMS).
String decimalToDmsLongitude(double lon, int decimalPlaces) {
  return _formatDms(
    lon,
    decimalPlaces: decimalPlaces,
    positiveDir: 'E',
    negativeDir: 'W',
  );
}

/// Formats a decimal-degree latitude as degrees and decimal minutes (DDM).
///
/// Rounding carries into the next degree rather than emitting `60.0000'`.
String decimalToDecimalMinutesLatitude(double lat, int decimalPlaces) {
  return _formatDecimalMinutes(
    lat,
    decimalPlaces: decimalPlaces,
    positiveDir: 'N',
    negativeDir: 'S',
  );
}

/// Formats a decimal-degree longitude as degrees and decimal minutes (DDM).
String decimalToDecimalMinutesLongitude(double lon, int decimalPlaces) {
  return _formatDecimalMinutes(
    lon,
    decimalPlaces: decimalPlaces,
    positiveDir: 'E',
    negativeDir: 'W',
  );
}

// ── Internals ────────────────────────────────────────────────────────────────

String _formatDms(
  double value, {
  required int decimalPlaces,
  required String positiveDir,
  required String negativeDir,
}) {
  _ensureValidInputs(value, decimalPlaces);
  final scale = _pow10(decimalPlaces);
  final totalScaledSeconds = (value.abs() * 3600 * scale).round();

  final scaledPerDegree = 3600 * scale;
  final scaledPerMinute = 60 * scale;

  final degrees = totalScaledSeconds ~/ scaledPerDegree;
  final remainderAfterDegrees = totalScaledSeconds % scaledPerDegree;
  final minutes = remainderAfterDegrees ~/ scaledPerMinute;
  final scaledSeconds = remainderAfterDegrees % scaledPerMinute;

  final wholeSeconds = scaledSeconds ~/ scale;
  final fractionalSeconds = scaledSeconds % scale;

  final minStr = _pad(minutes, 2);
  final secStr = decimalPlaces > 0
      ? '${_pad(wholeSeconds, 2)}.${_pad(fractionalSeconds, decimalPlaces)}'
      : _pad(wholeSeconds, 2);
  // Treat -0.0 as the positive hemisphere.
  final dir = value < 0 ? negativeDir : positiveDir;

  return '$degrees° $minStr\' $secStr" $dir';
}

String _formatDecimalMinutes(
  double value, {
  required int decimalPlaces,
  required String positiveDir,
  required String negativeDir,
}) {
  _ensureValidInputs(value, decimalPlaces);
  final scale = _pow10(decimalPlaces);
  final totalScaledMinutes = (value.abs() * 60 * scale).round();

  final scaledPerDegree = 60 * scale;
  final degrees = totalScaledMinutes ~/ scaledPerDegree;
  final scaledMinutes = totalScaledMinutes % scaledPerDegree;

  final wholeMinutes = scaledMinutes ~/ scale;
  final fractionalMinutes = scaledMinutes % scale;

  final minStr = decimalPlaces > 0
      ? '${_pad(wholeMinutes, 2)}.${_pad(fractionalMinutes, decimalPlaces)}'
      : _pad(wholeMinutes, 2);
  final dir = value < 0 ? negativeDir : positiveDir;

  return '$degrees° $minStr\' $dir';
}

void _ensureValidInputs(double value, int decimalPlaces) {
  if (!value.isFinite) {
    throw ArgumentError.value(value, 'coordinate', 'must be finite');
  }
  if (decimalPlaces < 0 || decimalPlaces > 8) {
    throw RangeError.range(decimalPlaces, 0, 8, 'decimalPlaces');
  }
}

int _pow10(int exponent) {
  var result = 1;
  for (var i = 0; i < exponent; i++) {
    result *= 10;
  }
  return result;
}

String _pad(int value, int width) => value.toString().padLeft(width, '0');
