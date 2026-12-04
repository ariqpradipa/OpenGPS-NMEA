import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/constants/app_constants.dart';

/// Thin, testable wrapper around [GeolocatorPlatform].
///
/// The service owns two platform concerns: which [LocationSettings] to use
/// (including the background configuration) and when to request the "always"
/// location permission.
class LocationService {
  final GeolocatorPlatform _geolocator;

  Stream<Position>? _positionStream;
  StreamSubscription<Position>? _subscription;
  StreamController<Position>? _controller;

  LocationService({GeolocatorPlatform? geolocator})
    : _geolocator = geolocator ?? GeolocatorPlatform.instance;

  /// Maps an accuracy preset to the platform enum.
  static LocationAccuracy accuracyFromPreset(int preset) {
    switch (preset) {
      case GpsAccuracyPreset.best:
        return LocationAccuracy.bestForNavigation;
      case GpsAccuracyPreset.good:
        return LocationAccuracy.best;
      case GpsAccuracyPreset.moderate:
        return LocationAccuracy.high;
      case GpsAccuracyPreset.lazy:
        return LocationAccuracy.medium;
      default:
        return LocationAccuracy.bestForNavigation;
    }
  }

  /// Maps an accuracy preset to the minimum distance between updates.
  static int distanceFilterFromPreset(int preset) {
    switch (preset) {
      case GpsAccuracyPreset.best:
        return 0;
      case GpsAccuracyPreset.good:
        return 10;
      case GpsAccuracyPreset.moderate:
        return 100;
      case GpsAccuracyPreset.lazy:
        return 3000;
      default:
        return 0;
    }
  }

  /// Builds the settings for the current platform.
  ///
  /// On Android, background operation requires a foreground service, so a
  /// notification configuration is attached when [background] is true. On iOS,
  /// background updates are enabled together with the system indicator that
  /// Apple requires while they are active.
  @visibleForTesting
  static LocationSettings buildLocationSettings({
    required int accuracyPreset,
    required int distanceFilter,
    required bool background,
    TargetPlatform? platform,
  }) {
    final accuracy = accuracyFromPreset(accuracyPreset);
    final target = platform ?? defaultTargetPlatform;

    switch (target) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: accuracy,
          distanceFilter: distanceFilter,
          intervalDuration: const Duration(seconds: 1),
          foregroundNotificationConfig: background
              ? _foregroundNotification
              : null,
        );
      case TargetPlatform.iOS:
        return AppleSettings(
          accuracy: accuracy,
          distanceFilter: distanceFilter,
          allowBackgroundLocationUpdates: background,
          showBackgroundLocationIndicator: background,
          pauseLocationUpdatesAutomatically: false,
        );
      default:
        return LocationSettings(
          accuracy: accuracy,
          distanceFilter: distanceFilter,
        );
    }
  }

  static const ForegroundNotificationConfig _foregroundNotification =
      ForegroundNotificationConfig(
        notificationTitle: 'OpenGPS-NMEA is sharing your position',
        notificationText: 'Tap to return to the app or stop transmission.',
        notificationChannelName: 'Location sharing',
        enableWakeLock: true,
        setOngoing: true,
      );

  /// Requests location permission.
  ///
  /// When [background] is true and the platform is iOS, a second request is
  /// made so the user can upgrade a "while in use" grant to "always"; iOS does
  /// not upgrade implicitly.
  Future<bool> checkAndRequestPermission({bool background = false}) async {
    try {
      var permission = await _geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _geolocator.requestPermission();
      }
      if (background &&
          permission == LocationPermission.whileInUse &&
          defaultTargetPlatform == TargetPlatform.iOS) {
        permission = await _geolocator.requestPermission();
      }
      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } catch (e) {
      debugPrint('[LocationService] permission check failed: $e');
      return false;
    }
  }

  Future<bool> isLocationServiceEnabled() async {
    try {
      return await _geolocator.isLocationServiceEnabled();
    } catch (e) {
      debugPrint('[LocationService] service check failed: $e');
      return false;
    }
  }

  /// Starts a position stream, replacing any previous one.
  Stream<Position> getPositionStream({
    int accuracyPreset = GpsAccuracyPreset.best,
    bool background = false,
    int? distanceFilterOverride,
  }) {
    final distanceFilter =
        distanceFilterOverride ?? distanceFilterFromPreset(accuracyPreset);

    _disposeStream();

    _positionStream = _geolocator.getPositionStream(
      locationSettings: buildLocationSettings(
        accuracyPreset: accuracyPreset,
        distanceFilter: distanceFilter,
        background: background,
      ),
    );

    _controller = StreamController<Position>.broadcast();
    _subscription = _positionStream!.listen(
      _controller!.add,
      onError: _controller!.addError,
      onDone: _controller!.close,
    );

    return _controller!.stream;
  }

  void dispose() {
    _disposeStream();
  }

  void _disposeStream() {
    _subscription?.cancel();
    _subscription = null;
    _positionStream = null;
    _controller?.close();
    _controller = null;
  }
}
