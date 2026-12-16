import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/data/providers/location_provider.dart';
import 'package:opengps_nmea/data/repositories/settings_repository.dart';
import 'package:opengps_nmea/domain/models/app_settings.dart';
import 'package:opengps_nmea/domain/models/connection_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SettingsRepository> _newRepository() async {
  final prefs = await SharedPreferences.getInstance();
  return SettingsRepository.forTesting(prefs);
}

ProviderContainer _container(SettingsRepository repository) {
  return ProviderContainer(
    overrides: <Override>[
      settingsRepositoryProvider.overrideWith((ref) async => repository),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AppSettingsNotifier', () {
    test('starts from the persisted document', () async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.settingsKey:
            '{"version":2,"targetPort":4242,"highContrast":true}',
      });
      final repository = await _newRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(settingsRepositoryProvider.future);

      final settings = container.read(appSettingsProvider);
      expect(settings.targetPort, 4242);
      expect(settings.highContrast, isTrue);
    });

    test('persists a change as a single write', () async {
      final repository = await _newRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(settingsRepositoryProvider.future);

      final prefs = await SharedPreferences.getInstance();
      prefs.clear();

      await container
          .read(appSettingsProvider.notifier)
          .updateSingle((s) => s.copyWith(highContrast: true));

      expect(prefs.getKeys(), {SettingsRepository.settingsKey});
      expect(repository.settings.highContrast, isTrue);
      expect(container.read(appSettingsProvider).highContrast, isTrue);
    });

    test('sanitises values before they reach storage', () async {
      final repository = await _newRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(settingsRepositoryProvider.future);

      await container
          .read(appSettingsProvider.notifier)
          .updateSingle((s) => s.copyWith(socketPort: 0, protocolIndex: 9));

      expect(container.read(appSettingsProvider).socketPort, 1);
      expect(container.read(appSettingsProvider).protocolIndex, 1);
      expect(repository.settings.socketPort, 1);
    });

    test('reset restores defaults and clears profiles', () async {
      final repository = await _newRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(settingsRepositoryProvider.future);

      await container
          .read(appSettingsProvider.notifier)
          .updateSingle(
            (s) => s.copyWith(targetPort: 4242, highContrast: true),
          );
      await container
          .read(connectionProfilesProvider.notifier)
          .saveProfile(
            const ConnectionProfile(
              id: 'p1',
              name: 'Boat',
              connectionMethodIndex: ConnectionMethodPreset.socket,
              targetIpAddress: '192.168.1.20',
              targetPort: 11123,
              multicastGroupAddress: DefaultSettings.defaultMulticastAddress,
              socketPort: 10110,
              websocketPort: DefaultSettings.defaultWebsocketPort,
              taipDeviceId: 'D001',
            ),
          );

      await container.read(appSettingsProvider.notifier).resetToDefaults();

      expect(container.read(appSettingsProvider), AppSettings.defaults());
      // The notifier state and the storage agree.
      expect(container.read(connectionProfilesProvider), isEmpty);
      expect(repository.connectionProfiles, isEmpty);
      expect(repository.settings, AppSettings.defaults());
    });

    test(
      'an edit made before the document loads merges with persisted settings',
      () async {
        SharedPreferences.setMockInitialValues({
          SettingsRepository.settingsKey:
              '{"version":2,"targetPort":4242,"passwordHash":"saved-hash"}',
        });
        final repository = await _newRepository();
        final loaded = Completer<SettingsRepository>();

        final container = ProviderContainer(
          overrides: <Override>[
            settingsRepositoryProvider.overrideWith((ref) => loaded.future),
          ],
        );
        addTearDown(container.dispose);

        // Build the notifier while the repository is still loading.
        expect(container.read(appSettingsProvider), AppSettings.defaults());

        await container
            .read(appSettingsProvider.notifier)
            .updateSingle((s) => s.copyWith(highContrast: true));

        loaded.complete(repository);
        await container.read(settingsRepositoryProvider.future);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final merged = container.read(appSettingsProvider);
        expect(
          merged.highContrast,
          isTrue,
          reason: 'the repository load must not overwrite a user edit',
        );
        expect(
          merged.targetPort,
          4242,
          reason: 'persisted settings must survive a pre-load edit',
        );
        expect(
          merged.passwordHash,
          'saved-hash',
          reason: 'password lock must not be wiped by a pre-load edit',
        );
        expect(repository.settings.highContrast, isTrue);
        expect(repository.settings.passwordHash, 'saved-hash');
      },
    );
  });

  group('ConnectionProfilesNotifier', () {
    test('adds, updates and deletes profiles', () async {
      final repository = await _newRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      await container.read(settingsRepositoryProvider.future);

      const profile = ConnectionProfile(
        id: 'p1',
        name: 'Boat',
        connectionMethodIndex: ConnectionMethodPreset.socket,
        targetIpAddress: '192.168.1.20',
        targetPort: 11123,
        multicastGroupAddress: DefaultSettings.defaultMulticastAddress,
        socketPort: 10110,
        websocketPort: DefaultSettings.defaultWebsocketPort,
        taipDeviceId: 'D001',
      );

      final notifier = container.read(connectionProfilesProvider.notifier);
      await notifier.saveProfile(profile);
      expect(container.read(connectionProfilesProvider), hasLength(1));

      await notifier.saveProfile(profile.copyWith(name: 'Renamed'));
      expect(container.read(connectionProfilesProvider).single.name, 'Renamed');
      expect(repository.connectionProfiles.single.name, 'Renamed');

      await notifier.deleteProfile('p1');
      expect(container.read(connectionProfilesProvider), isEmpty);
      expect(repository.connectionProfiles, isEmpty);
    });
  });

  group('isKnownHotspotIp', () {
    test('detects Android legacy and iOS personal hotspot subnets', () {
      expect(isKnownHotspotIp('192.168.43.1'), isTrue);
      expect(isKnownHotspotIp('172.20.10.1'), isTrue);
    });

    test('does not misclassify corporate LAN or CGNAT/Tailscale IPs', () {
      expect(isKnownHotspotIp('172.20.5.12'), isFalse);
      expect(isKnownHotspotIp('100.64.0.10'), isFalse);
      expect(isKnownHotspotIp('192.168.1.42'), isFalse);
    });
  });
}
