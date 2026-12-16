import '../../models/app_settings.dart';
import '../../models/gps_position.dart';

/// TAIP message builder for the Trimble ASCII Interface Protocol.
///
/// Frame layout:
///
/// ```
/// >R<body>;ID=<4 chars>;*<checksum><
/// ```
///
/// The checksum is the XOR of **every** character between the opening `>` and
/// the `*` delimiter, both inclusive — unlike NMEA, the framing characters are
/// part of the XOR domain. For the reference frame published in the Trimble
/// Copernicus II manual this yields `7F`:
///
/// ```
/// >RPV15714+3739438-1220384601512612;ID=1234;*7F<
/// ```
///
/// PV payload (32 characters):
/// `PV` + time-of-day in seconds (5) + latitude (8) + longitude (9) +
/// speed in mph (3) + course in whole degrees (3) + source (1) + age (1).
///
/// AL payload (17 characters):
/// `AL` + time-of-day in seconds (5) + altitude in metres (5, signed) +
/// vertical velocity in mph (3, signed) + source (1) + age (1).
///
/// Age-of-data indicator follows the Trimble TAIP specification:
/// * `2` = fresh (< 10 seconds old)
/// * `1` = old (>= 10 seconds old)
/// * `0` = not available / no fix
///
/// Protocol limitation: TAIP has no "empty" field, so a scalar that is
/// genuinely unknown has to be encoded as zero. The `source` and `age` digits
/// carry the validity of the fix (`source=9, age=0` = no fix / unavailable).
class TaipBuilder {
  const TaipBuilder();

  /// Number of characters Trimble reserves for the vehicle/device ID.
  static const int deviceIdLength = 4;

  /// Source digit for a three-dimensional GPS fix.
  static const String sourceFix3D = '1';

  /// Source digit used when there is no usable position fix.
  static const String sourceNoFix = '9';

  /// Age-of-data digit for a fresh observation (< 10 seconds old).
  static const String ageFresh = '2';

  /// Age-of-data digit for an older observation (>= 10 seconds old).
  static const String ageOld = '1';

  /// Age-of-data digit when position data is unavailable / no fix.
  static const String ageUnavailable = '0';

  /// Threshold separating TAIP "fresh" (`2`) from "old" (`1`) fixes.
  static const Duration freshFixMaxAge = Duration(seconds: 10);

  // ── Public API ──────────────────────────────────────────────────────────

  /// Builds a PV (Position/Velocity) TAIP message.
  ///
  /// When [now] is provided, a valid fix older than [freshFixMaxAge] is marked
  /// with [ageOld] (`1`) rather than [ageFresh] (`2`).
  String buildPv(GpsPosition pos, AppSettings settings, {DateTime? now}) {
    final time = formatTaipTime(pos.timestamp);
    final lat = formatTaipLatitude(pos.latitude);
    final lon = formatTaipLongitude(pos.longitude);
    final rawSpeed = pos.speed;
    final speed = _fixedNumber(
      _metersPerSecondToMph(
        rawSpeed == null || !rawSpeed.isFinite || rawSpeed <= 0
            ? null
            : rawSpeed,
      ),
      3,
    );
    final rawHeading = pos.heading;
    final course = _fixedNumber(
      rawHeading != null && rawHeading.isFinite ? rawHeading : 0,
      3,
      wrapDegrees: true,
    );
    final source = pos.hasFix ? sourceFix3D : sourceNoFix;
    final age = _ageCode(pos, now: now);

    return _wrapMessage(
      'PV$time$lat$lon$speed$course$source$age',
      settings.taipDeviceId,
    );
  }

  /// Builds an AL (Altitude) TAIP message.
  ///
  /// Returns an empty string when the observation has no finite altitude or
  /// vertical velocity: TAIP requires both fields and has no way to express
  /// "unknown" without inventing a measurement.
  String buildAl(GpsPosition pos, AppSettings settings, {DateTime? now}) {
    final altitude = pos.altitude;
    final verticalSpeed = pos.verticalSpeed;
    if (altitude == null ||
        !altitude.isFinite ||
        verticalSpeed == null ||
        !verticalSpeed.isFinite) {
      return '';
    }

    final time = formatTaipTime(pos.timestamp);
    final alt = _signedFixedNumber(altitude, 4);
    final vvel = _signedFixedNumber(_metersPerSecondToMph(verticalSpeed), 2);
    final source = pos.hasFix ? sourceFix3D : sourceNoFix;
    final age = _ageCode(pos, now: now);

    return _wrapMessage('AL$time$alt$vvel$source$age', settings.taipDeviceId);
  }

  /// Builds all enabled TAIP messages based on [AppSettings] toggles.
  ///
  /// When [AppSettings.sendInOneTransmission] is true, frames are concatenated
  /// into a single element while preserving every `>R...<` frame boundary.
  List<String> buildAllEnabled(
    GpsPosition pos,
    AppSettings settings, {
    DateTime? now,
  }) {
    final messages = <String>[];
    if (settings.taipPvEnabled) {
      final pv = buildPv(pos, settings, now: now);
      if (pv.isNotEmpty) messages.add(pv);
    }
    if (settings.taipAlEnabled) {
      final al = buildAl(pos, settings, now: now);
      if (al.isNotEmpty) messages.add(al);
    }
    if (messages.isEmpty) return const [];
    if (settings.sendInOneTransmission) {
      return [messages.join()];
    }
    return messages;
  }

  // ── Formatters ──────────────────────────────────────────────────────────

  /// Formats [dt] as the 5-digit TAIP time of day, in seconds, UTC.
  String formatTaipTime(DateTime dt) {
    final utc = dt.toUtc();
    final seconds = utc.hour * 3600 + utc.minute * 60 + utc.second;
    return seconds.toString().padLeft(5, '0');
  }

  /// Formats a latitude as `±DD.DDDDD` (8 characters).
  String formatTaipLatitude(double lat) {
    return _formatDecimalDegrees(lat, degreeDigits: 2, limit: 90);
  }

  /// Formats a longitude as `±DDD.DDDDD` (9 characters).
  String formatTaipLongitude(double lon) {
    return _formatDecimalDegrees(lon, degreeDigits: 3, limit: 180);
  }

  /// XOR over the exact ASCII bytes the receiver sees, including framing.
  int taipChecksum(String data) {
    var checksum = 0;
    for (var i = 0; i < data.length; i++) {
      checksum ^= data.codeUnitAt(i);
    }
    return checksum & 0xFF;
  }

  // ── Internals ────────────────────────────────────────────────────────────

  String _ageCode(GpsPosition pos, {DateTime? now}) {
    if (!pos.hasFix) return ageUnavailable;
    if (now != null && now.difference(pos.timestamp) >= freshFixMaxAge) {
      return ageOld;
    }
    return ageFresh;
  }

  /// Wraps a payload as `>R<body>;ID=<id>;*<checksum><`.
  String _wrapMessage(String body, String deviceId) {
    final prefix = '>R$body;ID=${normaliseDeviceId(deviceId)};';
    final checksum = taipChecksum('$prefix*').toRadixString(16).toUpperCase();
    return '$prefix*${checksum.padLeft(2, '0')}<';
  }

  /// Normalises a device ID to the four upper-case alphanumerics TAIP allows.
  ///
  /// Values that are too long are truncated, too short are right-padded with
  /// `0`, and an empty value becomes `0000`, so a frame can never carry an
  /// invalid identifier.
  static String normaliseDeviceId(String? deviceId) {
    final alphanumeric = (deviceId ?? '').toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    if (alphanumeric.isEmpty) return '0000';
    if (alphanumeric.length >= deviceIdLength) {
      return alphanumeric.substring(0, deviceIdLength);
    }
    return alphanumeric.padRight(deviceIdLength, '0');
  }

  String _formatDecimalDegrees(
    double value, {
    required int degreeDigits,
    required double limit,
  }) {
    if (!value.isFinite) {
      throw ArgumentError.value(value, 'coordinate', 'must be finite');
    }
    if (value.abs() > limit) {
      throw ArgumentError.value(value, 'coordinate', 'must be within ±$limit');
    }

    // Round the full value once so the fraction carries into the degrees.
    const scale = 100000; // five decimal places
    final total = (value.abs() * scale).round();
    final degrees = total ~/ scale;
    final fraction = total % scale;

    final sign = value < 0 ? '-' : '+';
    return '$sign${degrees.toString().padLeft(degreeDigits, '0')}'
        '${fraction.toString().padLeft(5, '0')}';
  }

  /// Formats a non-negative number into exactly [width] digits.
  String _fixedNumber(
    double value,
    int width, {
    bool wrapDegrees = false,
    int max = 999,
  }) {
    if (!value.isFinite) {
      return '0'.padLeft(width, '0');
    }
    var rounded = value.round();
    if (wrapDegrees) {
      rounded %= 360;
      if (rounded < 0) rounded += 360;
    }
    if (rounded < 0) rounded = 0;
    if (rounded > max) rounded = max;
    return rounded.toString().padLeft(width, '0');
  }

  /// Formats a signed magnitude as sign plus [digits] zero-padded digits.
  String _signedFixedNumber(double value, int digits) {
    if (!value.isFinite) {
      return '+${'0'.padLeft(digits, '0')}';
    }
    final limit = _pow10(digits) - 1;
    var rounded = value.round();
    if (rounded > limit) rounded = limit;
    if (rounded < -limit) rounded = -limit;
    final sign = rounded < 0 ? '-' : '+';
    return '$sign${rounded.abs().toString().padLeft(digits, '0')}';
  }

  static int _pow10(int exponent) {
    var result = 1;
    for (var i = 0; i < exponent; i++) {
      result *= 10;
    }
    return result;
  }

  /// Converts m/s to mph. Returns zero for an unknown (null) value, which is
  /// the only representation TAIP offers for a missing scalar.
  static double _metersPerSecondToMph(double? metersPerSecond) {
    if (metersPerSecond == null || !metersPerSecond.isFinite) return 0;
    return metersPerSecond * 2.236936;
  }
}
