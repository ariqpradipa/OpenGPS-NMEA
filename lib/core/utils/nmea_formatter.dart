/// Number of decimal places used for NMEA latitude/longitude minutes.
///
/// NMEA 0183 specifies `ddmm.mmmm` / `dddmm.mmmm` (four decimal places).
const int nmeaMinutePrecision = 4;

const int _minutesPerDegree = 60;
const int _minuteScale = 10000; // 10^nmeaMinutePrecision

/// Formats [decimalDegrees] as the NMEA `ddmm.mmmm` field plus hemisphere.
///
/// Uses integer arithmetic on the total scaled minutes so that rounding
/// carries into the next degree instead of producing an invalid `60.0000`
/// minute value (for example `12.999999999` must become `1300.0000`, not
/// `1260.0000`).
///
/// Throws [ArgumentError] for non-finite values and values outside the
/// latitude range, so malformed observations can never reach the wire.
String nmeaLatToField(double lat) {
  _validateCoordinate(lat, limit: 90, name: 'latitude');
  return _coordinateField(
    lat,
    degreeDigits: 2,
    positiveHemisphere: 'N',
    negativeHemisphere: 'S',
  );
}

/// Formats [decimalDegrees] as the NMEA `dddmm.mmmm` field plus hemisphere.
///
/// See [nmeaLatToField] for the rounding and validation behaviour.
String nmeaLonToField(double lon) {
  _validateCoordinate(lon, limit: 180, name: 'longitude');
  return _coordinateField(
    lon,
    degreeDigits: 3,
    positiveHemisphere: 'E',
    negativeHemisphere: 'W',
  );
}

/// Formats [dt] as the NMEA UTC time field (`hhmmss` or `hhmmss.sss`).
///
/// NMEA 0183 timestamps are always UTC. The value is normalised here so a
/// caller can pass any [DateTime] and still produce a valid sentence.
String nmeaTimeField(DateTime dt, {bool withMilliseconds = false}) {
  final utc = dt.toUtc();
  final base =
      '${_pad(utc.hour, 2)}'
      '${_pad(utc.minute, 2)}'
      '${_pad(utc.second, 2)}';
  if (withMilliseconds) {
    return '$base.${_pad(utc.millisecond, 3)}';
  }
  return base;
}

/// Formats [dt] as the NMEA UTC date field (`ddmmyy`).
String nmeaDateField(DateTime dt) {
  final utc = dt.toUtc();
  return '${_pad(utc.day, 2)}'
      '${_pad(utc.month, 2)}'
      '${_pad(utc.year % 100, 2)}';
}

/// Converts a speed in metres per second to a knots string with two decimals.
String knotsToNmeaSpeed(double mps) {
  return (mps * 1.94384).toStringAsFixed(2);
}

/// Converts a speed in metres per second to a km/h string with two decimals.
String kmPerHourToNmeaSpeed(double mps) {
  return (mps * 3.6).toStringAsFixed(2);
}

// ── Internals ───────────────────────────────────────────────────────────────

String _coordinateField(
  double value, {
  required int degreeDigits,
  required String positiveHemisphere,
  required String negativeHemisphere,
}) {
  final absolute = value.abs();

  // Work in integer minutes scaled by 10^precision. This makes the rounding
  // carry explicit: 59.99999 minutes rolls into one extra degree.
  final totalScaledMinutes = (absolute * _minutesPerDegree * _minuteScale)
      .round();
  final degrees = totalScaledMinutes ~/ (_minutesPerDegree * _minuteScale);
  final scaledMinutes = totalScaledMinutes % (_minutesPerDegree * _minuteScale);

  final wholeMinutes = scaledMinutes ~/ _minuteScale;
  final fractionalMinutes = scaledMinutes % _minuteScale;

  final minStr =
      '${_pad(wholeMinutes, 2)}.'
      '${_pad(fractionalMinutes, nmeaMinutePrecision)}';
  // Treat -0.0 as the positive hemisphere: it is not a real direction.
  final hemisphere = value < 0 ? negativeHemisphere : positiveHemisphere;

  return '${_pad(degrees, degreeDigits)}$minStr,$hemisphere';
}

void _validateCoordinate(
  double value, {
  required double limit,
  required String name,
}) {
  if (!value.isFinite) {
    throw ArgumentError.value(value, name, 'must be finite');
  }
  if (value.abs() > limit) {
    throw ArgumentError.value(value, name, 'must be within ±$limit');
  }
}

String _pad(int value, int width) => value.toString().padLeft(width, '0');
