import 'package:freezed_annotation/freezed_annotation.dart';

part 'gps_position.freezed.dart';
part 'gps_position.g.dart';

@freezed
abstract class GpsPosition with _$GpsPosition {
  const factory GpsPosition({
    required double latitude,
    required double longitude,
    double? altitude,
    double? speed,
    double? heading,
    double? accuracy,
    required DateTime timestamp,
    required bool hasFix,
    double? verticalAccuracy,
    double? headingAccuracy,
    double? verticalSpeed,
    @Default(false) bool isMocked,
  }) = _GpsPosition;

  factory GpsPosition.fromJson(Map<String, dynamic> json) =>
      _$GpsPositionFromJson(json);
}

/// Freshness helpers.
///
/// Transmission is event driven: when the platform stops delivering updates
/// nothing is repeated, so "stale" is a presentation concern. Keeping the
/// policy here means the UI and any future heartbeat logic agree on it.
extension GpsPositionFreshness on GpsPosition {
  /// How old this observation is relative to [now].
  Duration age({DateTime? now}) => (now ?? DateTime.now()).difference(timestamp);

  /// Whether the observation is older than [maxAge].
  ///
  /// Timestamps in the future (clock skew) are treated as fresh rather than
  /// stale, because the sample itself is usable.
  bool isStale({
    Duration maxAge = const Duration(seconds: 15),
    DateTime? now,
  }) {
    return age(now: now) > maxAge;
  }
}