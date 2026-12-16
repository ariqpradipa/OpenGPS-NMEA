import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/data/repositories/settings_codec.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';

void main() {
  group('SettingsCodec', () {
    test('round-trips every field', () {
      final settings = AppSettings.defaults().copyWith(
        protocolIndex: ProtocolPreset.taip,
        connectionMethodIndex: ConnectionMethodPreset.webSocket,
        frequencyIndex: TransmissionFrequencyPreset.thirtyMinutes,
        accuracyIndex: GpsAccuracyPreset.lazy,
        highContrast: true,
        sendInOneTransmission: true,
        passwordHash: 'abc',
        targetIpAddress: '10.0.0.5',
        targetPort: 4242,
        customGptxt: 'repeater',
        websocketUrl: 'wss://example.test/ws',
        staticThresholdMeters: 12.5,
        taipAlEnabled: true,
        gptxtEnabled: true,
      );

      final decoded = SettingsCodec.decode(SettingsCodec.encode(settings));

      expect(decoded, settings);
    });

    test('writes a schema version', () {
      final encoded = SettingsCodec.encode(AppSettings.defaults());
      expect(encoded[SettingsCodec.versionKey], SettingsCodec.version);
    });

    test('an empty document decodes to defaults', () {
      expect(SettingsCodec.decode({}), AppSettings.defaults());
    });

    test('missing fields fall back to defaults', () {
      final decoded = SettingsCodec.decode({'highContrast': true});
      expect(decoded.highContrast, isTrue);
      expect(decoded.targetPort, AppSettings.defaults().targetPort);
      expect(decoded.ggaEnabled, AppSettings.defaults().ggaEnabled);
    });

    test('ignores values with the wrong type', () {
      final decoded = SettingsCodec.decode({
        'targetPort': 'not a number',
        'highContrast': 'yes',
        'targetIpAddress': 42,
        'staticThresholdMeters': 'wide',
      });

      final defaults = AppSettings.defaults();
      expect(decoded.targetPort, defaults.targetPort);
      expect(decoded.highContrast, defaults.highContrast);
      expect(decoded.targetIpAddress, defaults.targetIpAddress);
      expect(decoded.staticThresholdMeters, defaults.staticThresholdMeters);
    });

    test('accepts an int where a double is expected', () {
      final decoded = SettingsCodec.decode({'staticThresholdMeters': 3});
      expect(decoded.staticThresholdMeters, 3.0);
    });

    test('distinguishes an absent nullable field from an explicit null', () {
      expect(SettingsCodec.decode({}).passwordHash, isNull);
      expect(SettingsCodec.decode({'passwordHash': null}).passwordHash, isNull);
      expect(
        SettingsCodec.decode({'passwordHash': 'hash'}).passwordHash,
        'hash',
      );
    });
  });

  group('sanitizer', () {
    test('clamps presets into their valid ranges', () {
      final decoded = SettingsCodec.decode({
        'protocolIndex': 99,
        'connectionMethodIndex': -4,
        'networkIndex': 42,
        'frequencyIndex': 99,
        'accuracyIndex': 9,
        'speedUnitIndex': 7,
      });

      expect(decoded.protocolIndex, 1);
      expect(decoded.connectionMethodIndex, 0);
      expect(decoded.networkIndex, 2);
      expect(decoded.frequencyIndex, 7);
      expect(decoded.accuracyIndex, 3);
      expect(decoded.speedUnitIndex, 3);
    });

    test('clamps ports into 1..65535', () {
      final decoded = SettingsCodec.decode({
        'targetPort': 0,
        'socketPort': 70000,
        'websocketPort': -1,
      });

      expect(decoded.targetPort, 1);
      expect(decoded.socketPort, 65535);
      expect(decoded.websocketPort, 1);
    });

    test('repairs a non-finite or negative static threshold', () {
      expect(
        SettingsCodec.decode({
          'staticThresholdMeters': -5,
        }).staticThresholdMeters,
        DefaultSettings.staticThresholdMeters,
      );
    });

    test('repairs corrupted network addresses, URLs, and TAIP ID', () {
      final decoded = SettingsCodec.decode({
        'targetIpAddress': 'not a host!',
        'multicastGroupAddress': '192.168.1.1',
        'websocketUrl': 'ws://',
        'taipDeviceId': 'TOOLONG!!',
      });

      expect(decoded.targetIpAddress, DefaultSettings.defaultTargetIpAddress);
      expect(
        decoded.multicastGroupAddress,
        DefaultSettings.defaultMulticastAddress,
      );
      expect(decoded.websocketUrl, isNull);
      expect(decoded.taipDeviceId, 'TOOL');
    });

    test('leaves valid values untouched', () {
      final settings = AppSettings.defaults().copyWith(
        connectionMethodIndex: ConnectionMethodPreset.tcpClient,
        targetPort: 10110,
        staticThresholdMeters: 2.5,
      );
      expect(settings.sanitized(), settings);
    });
  });
}
