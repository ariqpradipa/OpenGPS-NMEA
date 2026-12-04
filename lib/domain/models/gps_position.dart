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