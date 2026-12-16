import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:opengps_nmea/core/constants/app_constants.dart';
import 'package:opengps_nmea/data/services/location_service.dart';

class _FakeGeolocator extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission permissionAfterRequest = LocationPermission.always;
  bool serviceEnabled = true;
  int requestCount = 0;
  int checkCount = 0;
  int streamCancelCount = 0;
  LocationSettings? lastSettings;

  @override
  Future<LocationPermission> checkPermission() async {
    checkCount++;
    return permission;
  }

  @override
  Future<LocationPermission> requestPermission() async {
    requestCount++;
    permission = permissionAfterRequest;
    return permission;
  }

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    lastSettings = locationSettings;
    final controller = StreamController<Position>(
      onCancel: () => streamCancelCount++,
    );
    return controller.stream;
  }
}

void main() {
  group('buildLocationSettings', () {
    test('Android + background attaches a foreground notification', () {
      final settings = LocationService.buildLocationSettings(
        accuracyPreset: GpsAccuracyPreset.best,
        distanceFilter: 0,
        background: true,
        platform: TargetPlatform.android,
      );

      expect(settings, isA<AndroidSettings>());
      final android = settings as AndroidSettings;
      expect(android.foregroundNotificationConfig, isNotNull);
      expect(android.foregroundNotificationConfig!.enableWakeLock, isTrue);
      expect(android.intervalDuration, const Duration(seconds: 1));
    });

    test('Android applies longer intervalDuration when requested', () {
      final settings = LocationService.buildLocationSettings(
        accuracyPreset: GpsAccuracyPreset.best,
        distanceFilter: 0,
        background: true,
        intervalDuration: const Duration(seconds: 30),
        platform: TargetPlatform.android,
      );

      expect(
        (settings as AndroidSettings).intervalDuration,
        const Duration(seconds: 30),
      );
    });

    test('Android without background has no foreground service', () {
      final settings = LocationService.buildLocationSettings(
        accuracyPreset: GpsAccuracyPreset.best,
        distanceFilter: 0,
        background: false,
        platform: TargetPlatform.android,
      );

      expect(
        (settings as AndroidSettings).foregroundNotificationConfig,
        isNull,
      );
    });

    test(
      'iOS + background allows background updates and shows the indicator',
      () {
        final settings = LocationService.buildLocationSettings(
          accuracyPreset: GpsAccuracyPreset.good,
          distanceFilter: 10,
          background: true,
          platform: TargetPlatform.iOS,
        );

        final apple = settings as AppleSettings;
        expect(apple.allowBackgroundLocationUpdates, isTrue);
        expect(apple.showBackgroundLocationIndicator, isTrue);
        expect(apple.pauseLocationUpdatesAutomatically, isFalse);
        expect(apple.distanceFilter, 10);
      },
    );

    test('iOS without background disables background updates', () {
      final settings = LocationService.buildLocationSettings(
        accuracyPreset: GpsAccuracyPreset.good,
        distanceFilter: 10,
        background: false,
        platform: TargetPlatform.iOS,
      );

      expect(
        (settings as AppleSettings).allowBackgroundLocationUpdates,
        isFalse,
      );
    });

    test('other platforms fall back to generic settings', () {
      final settings = LocationService.buildLocationSettings(
        accuracyPreset: GpsAccuracyPreset.moderate,
        distanceFilter: 100,
        background: true,
        platform: TargetPlatform.linux,
      );

      expect(settings, isA<LocationSettings>());
      expect(settings, isNot(isA<AndroidSettings>()));
      expect(settings, isNot(isA<AppleSettings>()));
      expect(settings.accuracy, LocationAccuracy.high);
      expect(settings.distanceFilter, 100);
    });
  });

  group('accuracy presets', () {
    test('map to platform accuracies', () {
      expect(
        LocationService.accuracyFromPreset(GpsAccuracyPreset.best),
        LocationAccuracy.bestForNavigation,
      );
      expect(
        LocationService.accuracyFromPreset(GpsAccuracyPreset.good),
        LocationAccuracy.best,
      );
      expect(
        LocationService.accuracyFromPreset(GpsAccuracyPreset.moderate),
        LocationAccuracy.high,
      );
      expect(
        LocationService.accuracyFromPreset(GpsAccuracyPreset.lazy),
        LocationAccuracy.medium,
      );
    });

    test('map to distance filters', () {
      expect(
        LocationService.distanceFilterFromPreset(GpsAccuracyPreset.best),
        0,
      );
      expect(
        LocationService.distanceFilterFromPreset(GpsAccuracyPreset.good),
        10,
      );
      expect(
        LocationService.distanceFilterFromPreset(GpsAccuracyPreset.moderate),
        100,
      );
      expect(
        LocationService.distanceFilterFromPreset(GpsAccuracyPreset.lazy),
        3000,
      );
    });
  });

  group('permissions', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('requests permission when it has not been granted yet', () async {
      final geolocator = _FakeGeolocator()
        ..permission = LocationPermission.denied;

      final service = LocationService(geolocator: geolocator);
      addTearDown(service.dispose);

      expect(await service.checkAndRequestPermission(), isTrue);
      expect(geolocator.requestCount, 1);
    });

    test('returns false when permission stays denied', () async {
      final geolocator = _FakeGeolocator()
        ..permission = LocationPermission.denied
        ..permissionAfterRequest = LocationPermission.denied;

      final service = LocationService(geolocator: geolocator);
      addTearDown(service.dispose);

      expect(await service.checkAndRequestPermission(), isFalse);
    });

    test('distinguishes deniedForever from transient denied', () async {
      final geolocator = _FakeGeolocator()
        ..permission = LocationPermission.deniedForever;

      final service = LocationService(geolocator: geolocator);
      addTearDown(service.dispose);

      expect(
        await service.checkAndRequestPermissionStatus(),
        LocationPermissionResult.deniedForever,
      );
      expect(geolocator.requestCount, 0);
    });

    test('upgrades to always on iOS when background is requested', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      final geolocator = _FakeGeolocator()
        ..permission = LocationPermission.whileInUse
        ..permissionAfterRequest = LocationPermission.always;

      final service = LocationService(geolocator: geolocator);
      addTearDown(service.dispose);

      expect(await service.checkAndRequestPermission(background: true), isTrue);
      expect(
        geolocator.requestCount,
        1,
        reason: 'a second request is what upgrades the grant on iOS',
      );
    });

    test(
      'does not request again on Android for a while-in-use grant',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;

        final geolocator = _FakeGeolocator()
          ..permission = LocationPermission.whileInUse;

        final service = LocationService(geolocator: geolocator);
        addTearDown(service.dispose);

        expect(
          await service.checkAndRequestPermission(background: true),
          isTrue,
        );
        expect(geolocator.requestCount, 0);
      },
    );
  });

  group('getPositionStream', () {
    test('forwards the platform-specific settings', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      final geolocator = _FakeGeolocator();
      final service = LocationService(geolocator: geolocator);
      addTearDown(() {
        service.dispose();
        debugDefaultTargetPlatformOverride = null;
      });

      service.getPositionStream(
        accuracyPreset: GpsAccuracyPreset.best,
        background: true,
      );

      final settings = geolocator.lastSettings;
      expect(settings, isA<AndroidSettings>());
      expect(
        (settings as AndroidSettings).foregroundNotificationConfig,
        isNotNull,
      );
    });

    test('replaces the previous stream when called again', () {
      final geolocator = _FakeGeolocator();
      final service = LocationService(geolocator: geolocator);
      addTearDown(service.dispose);

      service.getPositionStream(accuracyPreset: GpsAccuracyPreset.best);
      service.getPositionStream(accuracyPreset: GpsAccuracyPreset.moderate);

      expect(geolocator.lastSettings!.accuracy, LocationAccuracy.high);
    });

    test('cancels platform subscription when last listener cancels', () async {
      final geolocator = _FakeGeolocator();
      final service = LocationService(geolocator: geolocator);
      addTearDown(service.dispose);

      final stream = service.getPositionStream();
      final sub = stream.listen((_) {});
      expect(geolocator.streamCancelCount, 0);

      await sub.cancel();
      await Future<void>.delayed(Duration.zero);
      expect(geolocator.streamCancelCount, 1);
    });
  });

  group('isLocationServiceEnabled', () {
    test('forwards the platform answer', () async {
      final geolocator = _FakeGeolocator()..serviceEnabled = false;
      final service = LocationService(geolocator: geolocator);
      addTearDown(service.dispose);

      expect(await service.isLocationServiceEnabled(), isFalse);
    });
  });
}
