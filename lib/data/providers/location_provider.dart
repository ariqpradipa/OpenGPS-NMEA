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

// ── Settings ──────────────────────────────────────────────────────────────────

final settingsRepositoryProvider = FutureProvider<SettingsRepository>((
  ref,
) async {
  return SettingsRepository.initialize();
});

final locationServiceProvider = Provider<LocationService>((ref) {
  final service = LocationService();
  ref.onDispose(() => service.dispose());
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

/// True once the settings document has been read from storage.
final settingsReadyProvider = Provider<bool>(
  (ref) => ref.watch(settingsLoadStateProvider) == SettingsLoadState.ready,
);

/// The settings document could not be read; the app runs on defaults.
final settingsLoadErrorProvider = Provider<Object?>(
  (ref) => ref.watch(settingsRepositoryProvider).error,
);

/// Last persistence failure, surfaced by the settings screen.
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
  /// Kept outside `state` because a rebuild triggered by the repository
  /// finishing its load must not discard an edit the user already made.
  AppSettings _current = AppSettings.defaults();
  bool _userEdited = false;

  @override
  AppSettings build() {
    final repository = ref.watch(settingsRepositoryProvider).value;
    if (repository != null && !_userEdited) {
      _current = repository.settings;
    }
    return _current;
  }

  Future<void> updateSettings(AppSettings settings) =>
      _apply(settings.sanitized());

  Future<void> updateSingle(AppSettings Function(AppSettings) setter) =>
      _apply(setter(_current).sanitized());

  /// Restores defaults for settings *and* profiles, keeping both notifiers and
  /// storage in agreement.
  Future<void> resetToDefaults() async {
    _userEdited = true;
    _current = AppSettings.defaults();
    state = _current;

    final repository = ref.read(settingsRepositoryProvider).value;
    if (repository != null) {
      try {
        await repository.reset();
        ref.read(settingsPersistenceErrorProvider.notifier).clear();
      } catch (e) {
        ref.read(settingsPersistenceErrorProvider.notifier).report(e);
      }
    }

    ref.read(connectionProfilesProvider.notifier).replaceAll(const []);
  }

  Future<void> _apply(AppSettings next) async {
    _userEdited = true;
    _current = next;
    state = next;
    await _persist();
  }

  Future<void> _persist() async {
    final repository = ref.read(settingsRepositoryProvider).value;
    // Editing before the document is loaded is allowed; the value is kept in
    // memory and written by the next save once the repository is available.
    if (repository == null) return;
    try {
      await repository.saveSettings(_current);
      ref.read(settingsPersistenceErrorProvider.notifier).clear();
    } catch (e) {
      ref.read(settingsPersistenceErrorProvider.notifier).report(e);
    }
  }
}

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(
  AppSettingsNotifier.new,
);

// ── Connection profiles ───────────────────────────────────────────────────────

class ConnectionProfilesNotifier extends Notifier<List<ConnectionProfile>> {
  @override
  List<ConnectionProfile> build() {
    final repository = ref.watch(settingsRepositoryProvider).value;
    return repository?.connectionProfiles ?? const [];
  }

  Future<void> saveProfile(ConnectionProfile profile) async {
    final next = List<ConnectionProfile>.from(state);
    final index = next.indexWhere((p) => p.id == profile.id);
    if (index >= 0) {
      next[index] = profile;
    } else {
      next.add(profile);
    }
    await replaceAll(next);
  }

  Future<void> deleteProfile(String id) async {
    await replaceAll(state.where((p) => p.id != id).toList());
  }

  Future<void> replaceAll(
    List<ConnectionProfile> profiles, {
    bool persist = true,
  }) async {
    state = List<ConnectionProfile>.unmodifiable(profiles);
    if (!persist) return;

    final repository = ref.read(settingsRepositoryProvider).value;
    if (repository == null) return;
    try {
      await repository.saveConnectionProfiles(state);
      ref.read(settingsPersistenceErrorProvider.notifier).clear();
    } catch (e) {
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
  final locationService = ref.watch(locationServiceProvider);
  final accuracyPreset = ref.watch(
    appSettingsProvider.select((s) => s.accuracyIndex),
  );
  final background = ref.watch(
    appSettingsProvider.select((s) => s.operateInBackground),
  );

  if (!await locationService.checkAndRequestPermission(
    background: background,
  )) {
    throw const LocationPermissionDeniedError();
  }
  if (!await locationService.isLocationServiceEnabled()) {
    throw const LocationUnavailableError();
  }

  await for (final position in locationService.getPositionStream(
    accuracyPreset: accuracyPreset,
    background: background,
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
      if (throttle.shouldEmit(position)) controller.add(position);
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
  bool isHotspot = false;

  if (wifiIp != null) {
    isHotspot = _isHotspotIp(wifiIp);
    if (isHotspot) {
      hotspotIp = wifiIp;
      final parts = wifiIp.split('.');
      if (parts.length == 4) {
        hotspotSubnet = '${parts[0]}.${parts[1]}.${parts[2]}.0/24';
      }
    }
  }

  // Attempt to get cellular IP via getWifiBSSID fallback is not reliable;
  // left as null until a platform channel is available.
  return NetworkInfo(
    wifiIp: isHotspot ? null : wifiIp,
    cellularIp: null,
    hotspotIp: hotspotIp,
    hotspotSubnet: hotspotSubnet,
    isHotspotActive: isHotspot,
  );
});

bool _isHotspotIp(String ip) {
  return ip.startsWith('192.168.43.') ||
      ip.startsWith('172.20.') ||
      ip.startsWith('100.64.');
}
