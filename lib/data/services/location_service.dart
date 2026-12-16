import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/constants/app_constants.dart';

/// Outcome of a location permission check/request.
enum LocationPermissionResult { granted, denied, deniedForever }

/// Thin, testable wrapper around [GeolocatorPlatform].
///
/// The service owns two platform concerns: which [LocationSettings] to use
/// (including the background configuration) and when to request the "always"
/// location permission and Android 13+ notification permission.
class LocationService {
  static const MethodChannel _permissionsChannel = MethodChannel(
    'com.opengps_nmea/permissions',
  );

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
  /// notification configuration is attached when [background] is true, and
  /// [intervalDuration] lets slower update frequencies save GPS battery. On
  /// iOS, background updates are enabled together with the system indicator
  /// that Apple requires while they are active.
  @visibleForTesting
  static LocationSettings buildLocationSettings({
    required int accuracyPreset,
    required int distanceFilter,
    required bool background,
    Duration? intervalDuration,
    TargetPlatform? platform,
  }) {
    final accuracy = accuracyFromPreset(accuracyPreset);
    final target = platform ?? defaultTargetPlatform;

    switch (target) {
      case TargetPlatform.android:
        final effectiveInterval =
            intervalDuration != null &&
                intervalDuration > const Duration(seconds: 1)
            ? intervalDuration
            : const Duration(seconds: 1);
        return AndroidSettings(
          accuracy: accuracy,
          distanceFilter: distanceFilter,
          intervalDuration: effectiveInterval,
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

  /// Requests location permission and distinguishes a permanent denial from a
  /// transient one.
  ///
  /// When [background] is true and the platform is iOS, a second request is
  /// made so the user can upgrade a "while in use" grant to "always"; iOS does
  /// not upgrade implicitly.
  Future<LocationPermissionResult> checkAndRequestPermissionStatus({
    bool background = false,
  }) async {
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
      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        return LocationPermissionResult.granted;
      }
      if (permission == LocationPermission.deniedForever) {
        return LocationPermissionResult.deniedForever;
      }
      return LocationPermissionResult.denied;
    } catch (e) {
      debugPrint('[LocationService] permission check failed: $e');
      return LocationPermissionResult.denied;
    }
  }

  /// Convenience boolean wrapper around [checkAndRequestPermissionStatus].
  Future<bool> checkAndRequestPermission({bool background = false}) async {
    final status = await checkAndRequestPermissionStatus(
      background: background,
    );
    return status == LocationPermissionResult.granted;
  }

  /// Requests Android 13+ `POST_NOTIFICATIONS` permission so the location
  /// foreground service notification remains visible. Safe no-op on other
  /// platforms or when the platform channel is absent (e.g. unit tests).
  Future<void> requestNotificationPermissionIfNeeded() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _permissionsChannel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
    } on MissingPluginException {
      // Unit tests or platforms without the native handler.
    } catch (e) {
      debugPrint(
        '[LocationService] notification permission request failed: $e',
      );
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
  ///
  /// When the last subscriber cancels, the underlying native platform
  /// subscription is cancelled automatically so the GPS radio and Android
  /// foreground service do not keep running.
  Stream<Position> getPositionStream({
    int accuracyPreset = GpsAccuracyPreset.best,
    bool background = false,
    Duration? intervalDuration,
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
        intervalDuration: intervalDuration,
      ),
    );

    late final StreamController<Position> controller;
    controller = StreamController<Position>.broadcast(
      onCancel: () {
        if (identical(_controller, controller)) {
          _disposeStream();
        }
      },
    );
    _controller = controller;
    _subscription = _positionStream!.listen(
      (position) {
        if (!controller.isClosed) controller.add(position);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      },
      onDone: () {
        if (!controller.isClosed) controller.close();
      },
    );

    return controller.stream;
  }

  void dispose() {
    _disposeStream();
  }

  void _disposeStream() {
    final subscription = _subscription;
    final controller = _controller;
    _subscription = null;
    _positionStream = null;
    _controller = null;
    unawaited(subscription?.cancel());
    if (controller != null && !controller.isClosed) {
      unawaited(controller.close());
    }
  }
}
