import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/data/repositories/settings_repository.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/connection_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SettingsRepository> _repository() async {
  final prefs = await SharedPreferences.getInstance();
  return SettingsRepository.forTesting(prefs);
}

ConnectionProfile _profile(String id) => ConnectionProfile(
  id: id,
  name: 'Profile $id',
  connectionMethodIndex: ConnectionMethodPreset.socket,
  targetIpAddress: '192.168.1.20',
  targetPort: 11123,
  multicastGroupAddress: DefaultSettings.defaultMulticastAddress,
  socketPort: 10110,
  websocketPort: DefaultSettings.defaultWebsocketPort,
  taipDeviceId: 'D001',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('initial load', () {
    test('uses defaults on a fresh install', () async {
      final repo = await _repository();
      expect(repo.settings, AppSettings.defaults());
    });

    test('migrates the legacy per-key layout', () async {
      SharedPreferences.setMockInitialValues({
        SettingsKeys.targetPort: 4242,
        SettingsKeys.highContrast: true,
        SettingsKeys.protocolIndex: ProtocolPreset.taip,
      });

      final repo = await _repository();
      final prefs = await SharedPreferences.getInstance();

      expect(repo.settings.targetPort, 4242);
      expect(repo.settings.highContrast, isTrue);
      expect(repo.settings.protocolIndex, ProtocolPreset.taip);

      // The document is now authoritative and the legacy keys are gone.
      expect(prefs.getString(SettingsRepository.settingsKey), isNotNull);
      expect(prefs.getInt(SettingsKeys.targetPort), isNull);
      expect(prefs.getBool(SettingsKeys.highContrast), isNull);
    });

    test('reads an existing document without touching legacy keys', () async {
      final stored = AppSettings.defaults().copyWith(targetPort: 5050);
      SharedPreferences.setMockInitialValues({
        SettingsRepository.settingsKey: jsonEncode({
          'version': 2,
          ...stored.toJson(),
        }),
        SettingsKeys.highContrast: true, // stale legacy value
      });

      final repo = await _repository();
      expect(repo.settings.targetPort, 5050);
      // The document wins over a stale per-key value.
      expect(repo.settings.highContrast, AppSettings.defaults().highContrast);
    });

    test('falls back to defaults when the document is corrupt', () async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.settingsKey: '{not json',
      });

      final repo = await _repository();
      expect(repo.settings, AppSettings.defaults());
      expect(repo.recoveredFromCorruption, isTrue);
    });

    test('tolerates a document with out-of-range values', () async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.settingsKey: jsonEncode({
          'version': 2,
          'connectionMethodIndex': 99,
          'targetPort': 0,
        }),
      });

      final repo = await _repository();
      expect(repo.settings.connectionMethodIndex, 6);
      expect(repo.settings.targetPort, 1);
    });
  });

  group('saveSettings', () {
    test('writes exactly one key', () async {
      final repo = await _repository();
      final prefs = await SharedPreferences.getInstance();
      prefs.clear();

      await repo.saveSettings(
        AppSettings.defaults().copyWith(targetPort: 4242, highContrast: true),
      );

      expect(prefs.getKeys(), {SettingsRepository.settingsKey});
      final decoded =
          jsonDecode(prefs.getString(SettingsRepository.settingsKey)!) as Map;
      expect(decoded['targetPort'], 4242);
      expect(decoded['highContrast'], true);
    });

    test('updates the in-memory document', () async {
      final repo = await _repository();
      final settings = AppSettings.defaults().copyWith(targetPort: 4242);
      await repo.saveSettings(settings);
      expect(repo.settings, settings);
    });

    test('survives a reload', () async {
      final repo = await _repository();
      await repo.saveSettings(
        AppSettings.defaults().copyWith(targetPort: 4242),
      );

      final reloaded = await _repository();
      expect(reloaded.settings.targetPort, 4242);
    });
  });

  group('connection profiles', () {
    test('round-trip through storage', () async {
      final repo = await _repository();
      await repo.saveConnectionProfiles([_profile('a'), _profile('b')]);

      final reloaded = await _repository();
      expect(reloaded.connectionProfiles, hasLength(2));
      expect(reloaded.connectionProfiles.first.id, 'a');
    });

    test('are empty when nothing has been stored', () async {
      final repo = await _repository();
      expect(repo.connectionProfiles, isEmpty);
    });

    test('decode failure yields an empty list instead of throwing', () async {
      SharedPreferences.setMockInitialValues({
        SettingsKeys.connectionProfiles: '{broken',
      });

      final repo = await _repository();
      expect(repo.connectionProfiles, isEmpty);
    });

    test('skips one corrupted profile without discarding valid ones', () async {
      SharedPreferences.setMockInitialValues({
        SettingsKeys.connectionProfiles: jsonEncode([
          _profile('valid-1').toJson(),
          {'id': 'broken-missing-fields'},
          _profile('valid-2').toJson(),
        ]),
      });

      final repo = await _repository();
      expect(repo.connectionProfiles.map((p) => p.id), ['valid-1', 'valid-2']);
    });
  });

  group('reset', () {
    test('restores defaults and removes profiles', () async {
      final repo = await _repository();
      await repo.saveSettings(
        AppSettings.defaults().copyWith(targetPort: 4242, highContrast: true),
      );
      await repo.saveConnectionProfiles([_profile('a')]);

      await repo.reset();

      expect(repo.settings, AppSettings.defaults());
      expect(repo.connectionProfiles, isEmpty);
    });
  });
}
