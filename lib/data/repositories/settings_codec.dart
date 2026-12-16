import 'dart:math' as math;

import '../../core/constants/app_constants.dart';
import '../../core/utils/validators.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/protocols/taip/taip_builder.dart';

/// Encodes and decodes [AppSettings] as a single versioned document.
///
/// Decoding is intentionally tolerant: every field falls back to the current
/// default when it is missing or has the wrong type, so an older document, a
/// partially written one, or a value from a future version cannot make the app
/// unusable. The decode layer is also where out-of-range presets and malformed
/// addresses are clamped or repaired.
abstract class SettingsCodec {
  SettingsCodec._();

  /// Bumped whenever the layout or the meaning of a field changes.
  static const int version = 2;

  static const String versionKey = 'version';

  /// Serialises [settings] for storage.
  static Map<String, dynamic> encode(AppSettings settings) {
    return <String, dynamic>{versionKey: version, ...settings.toJson()};
  }

  /// Reads [json], filling anything missing or invalid from [AppSettings.defaults].
  static AppSettings decode(Map<String, dynamic> json) {
    final d = AppSettings.defaults();

    return AppSettings(
      protocolIndex: _int(json, 'protocolIndex', d.protocolIndex),
      connectionMethodIndex: _int(
        json,
        'connectionMethodIndex',
        d.connectionMethodIndex,
      ),
      networkIndex: _int(json, 'networkIndex', d.networkIndex),
      frequencyIndex: _int(json, 'frequencyIndex', d.frequencyIndex),
      accuracyIndex: _int(json, 'accuracyIndex', d.accuracyIndex),
      operateInBackground: _bool(
        json,
        'operateInBackground',
        d.operateInBackground,
      ),
      sendInOneTransmission: _bool(
        json,
        'sendInOneTransmission',
        d.sendInOneTransmission,
      ),
      highContrast: _bool(json, 'highContrast', d.highContrast),
      trueNorth: _bool(json, 'trueNorth', d.trueNorth),
      disableWhenStatic: _bool(json, 'disableWhenStatic', d.disableWhenStatic),
      displayDecimalMinutes: _bool(
        json,
        'displayDecimalMinutes',
        d.displayDecimalMinutes,
      ),
      passwordHash: _nullableString(json, 'passwordHash', d.passwordHash),
      targetIpAddress: _string(json, 'targetIpAddress', d.targetIpAddress),
      targetPort: _int(json, 'targetPort', d.targetPort),
      multicastGroupAddress: _string(
        json,
        'multicastGroupAddress',
        d.multicastGroupAddress,
      ),
      socketPort: _int(json, 'socketPort', d.socketPort),
      taipDeviceId: _string(json, 'taipDeviceId', d.taipDeviceId),
      customGptxt: _nullableString(json, 'customGptxt', d.customGptxt),
      websocketPort: _int(json, 'websocketPort', d.websocketPort),
      websocketUrl: _nullableString(json, 'websocketUrl', d.websocketUrl),
      staticThresholdMeters: _double(
        json,
        'staticThresholdMeters',
        d.staticThresholdMeters,
      ),
      speedUnitIndex: _int(json, 'speedUnitIndex', d.speedUnitIndex),
      ggaEnabled: _bool(json, 'ggaEnabled', d.ggaEnabled),
      gllEnabled: _bool(json, 'gllEnabled', d.gllEnabled),
      gsaEnabled: _bool(json, 'gsaEnabled', d.gsaEnabled),
      hdgEnabled: _bool(json, 'hdgEnabled', d.hdgEnabled),
      hdmEnabled: _bool(json, 'hdmEnabled', d.hdmEnabled),
      hdtEnabled: _bool(json, 'hdtEnabled', d.hdtEnabled),
      rmcEnabled: _bool(json, 'rmcEnabled', d.rmcEnabled),
      vtgEnabled: _bool(json, 'vtgEnabled', d.vtgEnabled),
      zdaEnabled: _bool(json, 'zdaEnabled', d.zdaEnabled),
      pashrEnabled: _bool(json, 'pashrEnabled', d.pashrEnabled),
      gptxtEnabled: _bool(json, 'gptxtEnabled', d.gptxtEnabled),
      taipPvEnabled: _bool(json, 'taipPvEnabled', d.taipPvEnabled),
      taipAlEnabled: _bool(json, 'taipAlEnabled', d.taipAlEnabled),
    ).sanitized();
  }

  static int _int(Map<String, dynamic> json, String key, int fallback) {
    final value = json[key];
    if (value is int) return value;
    if (value is double && value.isFinite) return value.round();
    return fallback;
  }

  static double _double(
    Map<String, dynamic> json,
    String key,
    double fallback,
  ) {
    final value = json[key];
    if (value is num) {
      final asDouble = value.toDouble();
      return asDouble.isFinite ? asDouble : fallback;
    }
    return fallback;
  }

  static bool _bool(Map<String, dynamic> json, String key, bool fallback) {
    final value = json[key];
    return value is bool ? value : fallback;
  }

  static String _string(
    Map<String, dynamic> json,
    String key,
    String fallback,
  ) {
    final value = json[key];
    return value is String && value.isNotEmpty ? value : fallback;
  }

  static String? _nullableString(
    Map<String, dynamic> json,
    String key,
    String? fallback,
  ) {
    if (!json.containsKey(key)) return fallback;
    final value = json[key];
    if (value == null) return null;
    return value is String ? value : fallback;
  }
}

/// Clamps and repairs persisted values into ranges the app can actually
/// operate on.
extension AppSettingsSanitizer on AppSettings {
  /// Returns a copy with presets, ports, thresholds, and network endpoints
  /// inside their valid ranges.
  ///
  /// Storage is not trusted: a corrupted or downgraded document must not be
  /// able to select a non-existent transport, impossible port, or malformed
  /// endpoint.
  AppSettings sanitized() {
    return copyWith(
      protocolIndex: protocolIndex.clamp(0, 1),
      connectionMethodIndex: connectionMethodIndex.clamp(0, 6),
      networkIndex: networkIndex.clamp(0, 2),
      frequencyIndex: frequencyIndex.clamp(0, 7),
      accuracyIndex: accuracyIndex.clamp(0, 3),
      speedUnitIndex: speedUnitIndex.clamp(0, 3),
      targetPort: _clampPort(targetPort),
      socketPort: _clampPort(socketPort),
      websocketPort: _clampPort(websocketPort),
      staticThresholdMeters: _clampThreshold(staticThresholdMeters),
      targetIpAddress: _sanitizeHostOrIp(targetIpAddress),
      multicastGroupAddress: _sanitizeMulticast(multicastGroupAddress),
      websocketUrl: _sanitizeWebSocketUrl(websocketUrl),
      taipDeviceId: _sanitizeTaipId(taipDeviceId),
    );
  }

  static int _clampPort(int port) => port.clamp(1, 65535);

  static double _clampThreshold(double value) {
    if (!value.isFinite || value < 0) {
      return DefaultSettings.staticThresholdMeters;
    }
    return math.min(value, 10000);
  }

  static String _sanitizeHostOrIp(String value) {
    final trimmed = value.trim();
    if (validateHostOrIp(trimmed) == null) return trimmed;
    return DefaultSettings.defaultTargetIpAddress;
  }

  static String _sanitizeMulticast(String value) {
    final trimmed = value.trim();
    if (validateMulticastAddress(trimmed) == null) return trimmed;
    return DefaultSettings.defaultMulticastAddress;
  }

  static String? _sanitizeWebSocketUrl(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return validateWebSocketUrl(trimmed) == null ? trimmed : null;
  }

  static String _sanitizeTaipId(String value) {
    final trimmed = value.trim();
    if (validateTaipDeviceId(trimmed) == null) return trimmed;
    return TaipBuilder.normaliseDeviceId(trimmed);
  }
}
