import 'package:geolocator/geolocator.dart';

import '../../domain/models/gps_position.dart';

/// Largest horizontal accuracy, in metres, that is still treated as a usable
/// position fix.
///
/// Beyond this the platform is typically reporting a coarse network/cell
/// location rather than a satellite fix, and a navigation receiver is better
/// served by no position at all than by a kilometres-wide one. The value is a
/// documented product policy rather than a physical constant; callers may pass
/// a different threshold when they have a reason to.
const double kMaxUsableAccuracyMeters = 500;

/// Validates a platform [Position] and converts it into a domain
/// [GpsPosition].
///
/// Returns `null` when the sample cannot be trusted as a position at all
/// (non-finite or out-of-range coordinates). Optional fields are reported as
/// `null` when the platform flags them as unavailable or sends negative
/// platform sentinels (such as CoreLocation's `-1.0` course or accuracy),
/// instead of leaking sentinel values into the protocol encoders.
///
/// A platform sample is *usable*, not proven to be a GNSS fix: `hasFix` only
/// states that the horizontal accuracy is valid and good enough to publish.
/// `isMocked` is preserved so callers can label simulated locations.
GpsPosition? mapPlatformPosition(
  Position position, {
  double maxAccuracyMeters = kMaxUsableAccuracyMeters,
}) {
  final latitude = position.latitude;
  final longitude = position.longitude;
  if (!_isValidCoordinate(latitude, 90) ||
      !_isValidCoordinate(longitude, 180)) {
    return null;
  }

  // Distinguish an omitted accuracy (`hasAccuracy == false`) from an explicit
  // invalid-fix sentinel (`hasAccuracy == true` with negative or non-finite
  // value, such as iOS `CLLocation.horizontalAccuracy == -1.0`).
  final hasExplicitInvalidAccuracy =
      position.hasAccuracy &&
      (!position.accuracy.isFinite || position.accuracy < 0);

  final accuracy =
      position.hasAccuracy &&
          position.accuracy.isFinite &&
          position.accuracy >= 0
      ? position.accuracy
      : null;

  final speed =
      position.hasSpeed && position.speed.isFinite && position.speed >= 0
      ? position.speed
      : null;

  // On iOS `CLLocation.course` reports `-1.0` when stationary / unknown, and
  // `geolocator_apple` forwards that key unconditionally (`hasHeading == true`).
  // Reject negative values so `-1.0` is never wrapped into `359.0°`.
  final heading =
      position.hasHeading && position.heading.isFinite && position.heading >= 0
      ? normaliseHeading(position.heading)
      : null;

  final altitude = position.hasAltitude && position.altitude.isFinite
      ? position.altitude
      : null;

  final verticalSpeed =
      position.hasVerticalSpeed && position.verticalSpeed.isFinite
      ? position.verticalSpeed
      : null;

  // Unknown accuracy (omitted by the platform) is treated as usable so the
  // first sample is not dropped, whereas an explicit negative sentinel marks
  // the location as invalid.
  final hasFix =
      !hasExplicitInvalidAccuracy &&
      (accuracy == null || accuracy <= maxAccuracyMeters);

  return GpsPosition(
    latitude: latitude,
    longitude: longitude,
    altitude: altitude,
    speed: speed,
    heading: heading,
    accuracy: accuracy,
    timestamp: position.timestamp,
    hasFix: hasFix,
    verticalAccuracy:
        position.hasAltitudeAccuracy &&
            position.altitudeAccuracy.isFinite &&
            position.altitudeAccuracy > 0
        ? position.altitudeAccuracy
        : null,
    headingAccuracy:
        position.hasHeadingAccuracy &&
            position.headingAccuracy.isFinite &&
            position.headingAccuracy >= 0
        ? position.headingAccuracy
        : null,
    verticalSpeed: verticalSpeed,
    isMocked: position.isMocked,
  );
}

/// Normalises a heading to `[0, 360)`, mapping `-0.0` to `0.0`.
double normaliseHeading(double heading) {
  var normalised = heading % 360;
  if (normalised < 0) normalised += 360;
  if (normalised >= 360) normalised = 0;
  return normalised == 0 ? 0.0 : normalised;
}

bool _isValidCoordinate(double value, double limit) {
  return value.isFinite && value >= -limit && value <= limit;
}
