import 'package:freezed_annotation/freezed_annotation.dart';

part 'connection_profile.freezed.dart';
part 'connection_profile.g.dart';

/// A saved connection preset that can be quickly switched to.
@freezed
abstract class ConnectionProfile with _$ConnectionProfile {
  const factory ConnectionProfile({
    required String id,
    required String name,
    required int connectionMethodIndex,
    required String targetIpAddress,
    required int targetPort,
    required String multicastGroupAddress,
    required int socketPort,
    required int websocketPort,
    String? websocketUrl,
    required String taipDeviceId,
  }) = _ConnectionProfile;

  factory ConnectionProfile.fromJson(Map<String, dynamic> json) =>
      _$ConnectionProfileFromJson(json);
}
