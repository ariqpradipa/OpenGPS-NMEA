import 'dart:math' as math;

/// Mean Earth radius in metres (IUGG), used for great-circle distances.
const double earthRadiusMeters = 6371008.8;

/// Great-circle distance between two WGS-84 coordinates, in metres.
///
/// This is a plain haversine implementation so distance filtering stays a pure
/// function that can be unit tested without a platform plugin.
double haversineMeters(
  double latitude1,
  double longitude1,
  double latitude2,
  double longitude2,
) {
  final lat1 = _toRadians(latitude1);
  final lat2 = _toRadians(latitude2);
  final deltaLat = _toRadians(latitude2 - latitude1);
  final deltaLon = _toRadians(longitude2 - longitude1);

  final sinLat = math.sin(deltaLat / 2);
  final sinLon = math.sin(deltaLon / 2);
  final a = sinLat * sinLat + math.cos(lat1) * math.cos(lat2) * sinLon * sinLon;
  return 2 * earthRadiusMeters * math.asin(math.sqrt(math.min(1.0, a)));
}

double _toRadians(double degrees) => degrees * math.pi / 180.0;
