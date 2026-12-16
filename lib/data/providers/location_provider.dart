import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:network_info_plus/network_info_plus.dart' as net_info;

import '../../core/constants/app_constants.dart';
import '../../core/errors/app_errors.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/connection_profile.dart';
import '../../domain/models/gps_position.dart';
import '../../domain/models/network_info.dart';
import '../../domain/services/position_throttle.dart';
import '../mappers/position_mapper.dart';
import '../repositories/settings_codec.dart';
import '../repositories/settings_repository.dart';
import '../services/location_service.dart';

// ── Transmission active intent (acyclic bridge for LocationService) ───────────

/// Tracks whether transmission is currently active so [rawPositionStreamProvider]
/// can enable the Android foreground service / WakeLock and frequency-matched
/// polling interval only while actively sharing position, without introducing a
/// circular dependency with [TransmissionCoordinator].
class TransmissionActiveIntentNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setActive(bool active) => state = active;
}

final transmissionActiveIntentProvider =
    NotifierProvider<TransmissionActiveIntentNotifier, bool>(
      TransmissionActiveIntentNotifier.new,
    );

// ── Settings ──────────────────────────────────────────────────────────────────

final settingsRepositoryProvider = FutureProvider<SettingsRepository>((
  ref,
) async {
  return SettingsRepository.initialize();
});

final locationServiceProvider = Provider<LocationService>((ref) {
  final service = LocationService();
  ref.onDispose(service.dispose);
  return service;
});

/// Coarse state of the settings document, so the UI does not have to
/// interpret an [AsyncValue] itself.
enum SettingsLoadState { loading, ready, failed }

final settingsLoadStateProvider = Provider<SettingsLoadState>((ref) {
  final repository = ref.watch(settingsRepositoryProvider);
  if (repository.hasValue) return SettingsLoadState.ready;
  if (repository.hasError) return SettingsLoadState.failed;
  return SettingsLoadState.loading;
});

/// The settings document could not be read; the app runs on defaults.
final settingsLoadErrorProvider = Provider<Object?>(
  (ref) => ref.watch(settingsRepositoryProvider).error,
);

/// Whether stored settings JSON was corrupted and reset to defaults on load.
final settingsRecoveredFromCorruptionProvider = Provider<bool>((ref) {
  final repository = ref.watch(settingsRepositoryProvider).value;
  return repository?.recoveredFromCorruption ?? false;
});

/// Last persistence failure, surfaced by the settings and profiles screens.
class SettingsPersistenceErrorNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void report(Object error) {
    state = 'Settings could not be saved: $error';
  }

  void clear() => state = null;
}

final settingsPersistenceErrorProvider =
    NotifierProvider<SettingsPersistenceErrorNotifier, String?>(
      SettingsPersistenceErrorNotifier.new,
    );

class AppSettingsNotifier extends Notifier<AppSettings> {
  /// Kept outside `state` so edits made before [settingsRepositoryProvider]
  /// resolves can be replayed cleanly onto the loaded document without
  /// discarding either persisted settings (such as `passwordHash`) or the
  /// user's early edit.
  AppSettings _current = AppSettings.defaults();
  final List<AppSettings Function(AppSettings)> _pendingEdits = [];
  bool _hydrated = false;

  @override
  AppSettings build() {
    ref.listen(settingsRepositoryProvider, (_, next) {
      final repo = next.value;
      if (repo != null && !_hydrated) {
        _hydrateFrom(repo, notifyState: true);
      }
    });

    final repository = ref.read(settingsRepositoryProvider).value;
    if (repository != null && !_hydrated) {
      _hydrateFrom(repository, notifyState: false);
    }
    return _current;
  }

  void _hydrateFrom(
    SettingsRepository repository, {
    required bool notifyState,
  }) {
    _hydrated = true;
    var merged = repository.settings;
    if (_pendingEdits.isNotEmpty) {
      for (final edit in _pendingEdits) {
        merged = edit(merged).sanitized();
      }
      _pendingEdits.clear();
      _current = merged;
      if (notifyState) state = merged;
      unawaited(_persistTo(repository, merged));
    } else {
      _current = merged;
      if (notifyState) state = merged;
    }
  }

  Future<void> updateSettings(AppSettings settings) =>
      _apply((_) => settings.sanitized());

  Future<void> updateSingle(AppSettings Function(AppSettings) setter) =>
      _apply(setter);

  /// Restores defaults for settings *and* profiles, keeping both notifiers and
  /// storage in agreement.
  Future<void> resetToDefaults() async {
    _pendingEdits.clear();
    final defaults = AppSettings.defaults();
    _current = defaults;
    state = defaults;

    final repository = ref.read(settingsRepositoryProvider).value;
    if (repository != null) {
      _hydrated = true;
      try {
        await repository.reset();
        if (!ref.mounted) return;
        ref.read(settingsPersistenceErrorProvider.notifier).clear();
      } catch (e) {
        if (!ref.mounted) return;
        ref.read(settingsPersistenceErrorProvider.notifier).report(e);
      }
      if (!ref.mounted) return;
      // `repository.reset()` already cleared persisted profiles; only sync
      // in-memory state here to avoid a duplicate write.
      await ref
          .read(connectionProfilesProvider.notifier)
          .replaceAll(const [], persist: false);
    } else {
      _pendingEdits.add((_) => defaults);
      await ref
          .read(connectionProfilesProvider.notifier)
          .replaceAll(const [], persist: true);
    }
  }

  Future<void> _apply(AppSettings Function(AppSettings) transform) async {
    final next = transform(_current).sanitized();
    _current = next;
    state = next;

    final repository = ref.read(settingsRepositoryProvider).value;
    if (repository == null) {
      _pendingEdits.add(transform);
      return;
    }
    _hydrated = true;
    await _persistTo(repository, next);
  }

  Future<void> _persistTo(
    SettingsRepository repository,
    AppSettings snapshot,
  ) async {
    try {
      await repository.saveSettings(snapshot);
      if (!ref.mounted) return;
      ref.read(settingsPersistenceErrorProvider.notifier).clear();
    } catch (e) {
      if (!ref.mounted) return;
      ref.read(settingsPersistenceErrorProvider.notifier).report(e);
    }
  }
}

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(
  AppSettingsNotifier.new,
);

// ── Connection profiles ───────────────────────────────────────────────────────

class ConnectionProfilesNotifier extends Notifier<List<ConnectionProfile>> {
  List<ConnectionProfile> _current = const [];
  final List<List<ConnectionProfile> Function(List<ConnectionProfile>)>
  _pendingEdits = [];
  bool _hydrated = false;

  @override
  List<ConnectionProfile> build() {
    ref.listen(settingsRepositoryProvider, (_, next) {
      final repo = next.value;
      if (repo != null && !_hydrated) {
        _hydrateFrom(repo, notifyState: true);
      }
    });

    final repository = ref.read(settingsRepositoryProvider).value;
    if (repository != null && !_hydrated) {
      _hydrateFrom(repository, notifyState: false);
    }
    return _current;
  }

  void _hydrateFrom(
    SettingsRepository repository, {
    required bool notifyState,
  }) {
    _hydrated = true;
    var merged = repository.connectionProfiles;
    if (_pendingEdits.isNotEmpty) {
      for (final edit in _pendingEdits) {
        merged = List<ConnectionProfile>.unmodifiable(edit(merged));
      }
      _pendingEdits.clear();
      _current = merged;
      if (notifyState) state = merged;
      unawaited(_persistTo(repository, merged));
    } else {
      _current = merged;
      if (notifyState) state = merged;
    }
  }

  Future<void> saveProfile(ConnectionProfile profile) async {
    await _apply((profiles) {
      final next = List<ConnectionProfile>.from(profiles);
      final index = next.indexWhere((p) => p.id == profile.id);
      if (index >= 0) {
        next[index] = profile;
      } else {
        next.add(profile);
      }
      return next;
    });
  }

  Future<void> deleteProfile(String id) async {
    await _apply((profiles) => profiles.where((p) => p.id != id).toList());
  }

  Future<void> replaceAll(
    List<ConnectionProfile> profiles, {
    bool persist = true,
  }) async {
    final snapshot = List<ConnectionProfile>.unmodifiable(profiles);
    _current = snapshot;
    state = snapshot;
    if (!persist) {
      _pendingEdits.clear();
      return;
    }

    final repository = ref.read(settingsRepositoryProvider).value;
    if (repository == null) {
      _pendingEdits
        ..clear()
        ..add((_) => snapshot);
      return;
    }
    _hydrated = true;
    await _persistTo(repository, snapshot);
  }

  Future<void> _apply(
    List<ConnectionProfile> Function(List<ConnectionProfile>) transform,
  ) async {
    final next = List<ConnectionProfile>.unmodifiable(transform(_current));
    _current = next;
    state = next;

    final repository = ref.read(settingsRepositoryProvider).value;
    if (repository == null) {
      _pendingEdits.add(transform);
      return;
    }
    _hydrated = true;
    await _persistTo(repository, next);
  }

  Future<void> _persistTo(
    SettingsRepository repository,
    List<ConnectionProfile> snapshot,
  ) async {
    try {
      await repository.saveConnectionProfiles(snapshot);
      if (!ref.mounted) return;
      ref.read(settingsPersistenceErrorProvider.notifier).clear();
    } catch (e) {
      if (!ref.mounted) return;
      ref.read(settingsPersistenceErrorProvider.notifier).report(e);
    }
  }
}

final connectionProfilesProvider =
    NotifierProvider<ConnectionProfilesNotifier, List<ConnectionProfile>>(
      ConnectionProfilesNotifier.new,
    );

// ── GPS position stream ───────────────────────────────────────────────────────

/// Raw position stream: every usable sample, validated at the platform
/// boundary and without rate limiting.
///
/// Failures are surfaced as typed [LocationPermissionDeniedError] /
/// [LocationUnavailableError] values on the provider itself, so consumers can
/// distinguish "no permission" from "no fix yet" without shared mutable state.
final rawPositionStreamProvider = StreamProvider<GpsPosition>((ref) async* {
  final loadState = ref.watch(settingsLoadStateProvider);
  if (loadState == SettingsLoadState.loading) {
    // Wait for persisted settings before configuring platform location so we
    // do not start with defaults and immediately tear down and restart GPS.
    return;
  }

  final locationService = ref.watch(locationServiceProvider);
  final accuracyPreset = ref.watch(
    appSettingsProvider.select((s) => s.accuracyIndex),
  );
  final operateInBackground = ref.watch(
    appSettingsProvider.select((s) => s.operateInBackground),
  );
  final isTransmitting = ref.watch(transmissionActiveIntentProvider);
  final frequencyIndex = ref.watch(
    appSettingsProvider.select((s) => s.frequencyIndex),
  );

  // Only keep the Android foreground service / WakeLock and iOS background
  // indicator active while transmission is actually running.
  final effectiveBackground = operateInBackground && isTransmitting;
  final intervalDuration = isTransmitting
      ? TransmissionFrequencyPreset.fromIndex(frequencyIndex)
      : const Duration(seconds: 1);

  final permissionStatus = await locationService
      .checkAndRequestPermissionStatus(background: effectiveBackground);
  if (permissionStatus != LocationPermissionResult.granted) {
    throw LocationPermissionDeniedError(
      isPermanent: permissionStatus == LocationPermissionResult.deniedForever,
    );
  }
  if (!await locationService.isLocationServiceEnabled()) {
    throw const LocationUnavailableError();
  }
  if (effectiveBackground) {
    await locationService.requestNotificationPermissionIfNeeded();
  }

  await for (final position in locationService.getPositionStream(
    accuracyPreset: accuracyPreset,
    background: effectiveBackground,
    intervalDuration: intervalDuration,
  )) {
    final mapped = mapPlatformPosition(position);
    // Unusable samples (non-finite or out-of-range) are dropped rather than
    // propagated: a receiver must never see an impossible coordinate.
    if (mapped != null) yield mapped;
  }
});

/// Throttled + static-filtered stream used for transmission.
///
/// Only the three settings that actually affect the filter are watched, so
/// changing an unrelated preference no longer restarts the GPS subscription.
final positionStreamProvider = StreamProvider<GpsPosition>((ref) {
  final interval = ref.watch(
    appSettingsProvider.select(
      (s) => TransmissionFrequencyPreset.fromIndex(s.frequencyIndex),
    ),
  );
  final disableWhenStatic = ref.watch(
    appSettingsProvider.select((s) => s.disableWhenStatic),
  );
  final staticThreshold = ref.watch(
    appSettingsProvider.select((s) => s.staticThresholdMeters),
  );

  final throttle = PositionThrottle(
    interval: interval,
    disableWhenStatic: disableWhenStatic,
    staticThresholdMeters: staticThreshold,
  );
  final controller = StreamController<GpsPosition>();

  ref.listen(rawPositionStreamProvider, (_, next) {
    next.whenData((position) {
      if (!controller.isClosed && throttle.shouldEmit(position)) {
        controller.add(position);
      }
    });
  });

  ref.onDispose(controller.close);
  return controller.stream;
});

// ── Position tracker (last known / previous) ──────────────────────────────────

class _PositionTracker {
  final GpsPosition? previous;
  final GpsPosition? current;

  _PositionTracker({this.previous, this.current});

  _PositionTracker update(GpsPosition pos) =>
      _PositionTracker(previous: current, current: pos);
}

class _PositionTrackerNotifier extends Notifier<_PositionTracker> {
  @override
  _PositionTracker build() {
    // Listen to the raw stream so the displayed position updates immediately,
    // independent of the transmission throttle.
    ref.listen(rawPositionStreamProvider, (_, next) {
      next.whenData((pos) {
        state = state.update(pos);
      });
    });
    return _PositionTracker();
  }
}

final _positionTrackerProvider =
    NotifierProvider<_PositionTrackerNotifier, _PositionTracker>(
      _PositionTrackerNotifier.new,
    );

final lastKnownPositionProvider = Provider<GpsPosition?>((ref) {
  return ref.watch(_positionTrackerProvider).current;
});

// ── Network info ─────────────────────────────────────────────────────────────

final networkInfoProvider = FutureProvider<NetworkInfo>((ref) async {
  final netInfo = net_info.NetworkInfo();

  final wifiIp = await netInfo.getWifiIP();

  String? hotspotIp;
  String? hotspotSubnet;
  var isHotspot = false;

  if (wifiIp != null) {
    isHotspot = isKnownHotspotIp(wifiIp);
    if (isHotspot) {
      hotspotIp = wifiIp;
      final parts = wifiIp.split('.');
      if (parts.length == 4) {
        hotspotSubnet = '${parts[0]}.${parts[1]}.${parts[2]}.0/24';
      }
    }
  }

  // Cellular IP is not exposed by network_info_plus; left null.
  return NetworkInfo(
    wifiIp: isHotspot ? null : wifiIp,
    cellularIp: null,
    hotspotIp: hotspotIp,
    hotspotSubnet: hotspotSubnet,
    isHotspotActive: isHotspot,
  );
});

/// Recognises standard mobile hotspot interface prefixes without falsely
/// classifying corporate `172.20.x.x` LANs or RFC 6598 (`100.64.x.x` /
/// Tailscale) networks as phone hotspots.
bool isKnownHotspotIp(String ip) {
  // Android legacy hotspot (`192.168.43.x`) and iOS Personal Hotspot
  // (`172.20.10.x`).
  return ip.startsWith('192.168.43.') || ip.startsWith('172.20.10.');
}
