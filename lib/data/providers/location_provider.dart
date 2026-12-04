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
import '../repositories/settings_repository.dart';
import '../services/location_service.dart';

// ── Settings ──────────────────────────────────────────────────────────────────

final settingsRepositoryProvider =
    FutureProvider<SettingsRepository>((ref) async {
  return SettingsRepository.initialize();
});

final locationServiceProvider = Provider<LocationService>((ref) {
  final service = LocationService();
  ref.onDispose(() => service.dispose());
  return service;
});

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final repoAsync = ref.watch(settingsRepositoryProvider);
    return repoAsync.when(
      data: _loadFromRepo,
      loading: () => AppSettings.defaults(),
      error: (_, __) => AppSettings.defaults(),
    );
  }

  AppSettings _loadFromRepo(SettingsRepository repo) {
    return AppSettings(
      protocolIndex: repo.protocolIndex,
      connectionMethodIndex: repo.connectionMethodIndex,
      networkIndex: repo.networkIndex,
      frequencyIndex: repo.frequencyIndex,
      accuracyIndex: repo.accuracyIndex,
      operateInBackground: repo.operateInBackground,
      sendInOneTransmission: repo.sendInOneTransmission,
      highContrast: repo.highContrast,
      trueNorth: repo.trueNorth,
      operateWhenTerminated: repo.operateWhenTerminated,
      disableWhenStatic: repo.disableWhenStatic,
      displayDecimalMinutes: repo.displayDecimalMinutes,
      passwordHash: repo.passwordHash,
      targetIpAddress: repo.targetIpAddress,
      targetPort: repo.targetPort,
      multicastGroupAddress: repo.multicastGroupAddress,
      socketPort: repo.socketPort,
      taipDeviceId: repo.taipDeviceId,
      bleEnabled: repo.bleEnabled,
      bleDeviceName: repo.bleDeviceName,
      customGptxt: repo.customGptxt,
      websocketPort: repo.websocketPort,
      websocketUrl: repo.websocketUrl,
      staticThresholdMeters: repo.staticThresholdMeters,
      speedUnitIndex: repo.speedUnitIndex,
      ggaEnabled: repo.ggaEnabled,
      gllEnabled: repo.gllEnabled,
      gsaEnabled: repo.gsaEnabled,
      hdgEnabled: repo.hdgEnabled,
      hdmEnabled: repo.hdmEnabled,
      hdtEnabled: repo.hdtEnabled,
      rmcEnabled: repo.rmcEnabled,
      vtgEnabled: repo.vtgEnabled,
      zdaEnabled: repo.zdaEnabled,
      pashrEnabled: repo.pashrEnabled,
      gptxtEnabled: repo.gptxtEnabled,
      taipPvEnabled: repo.taipPvEnabled,
      taipAlEnabled: repo.taipAlEnabled,
    );
  }

  Future<void> updateSettings(AppSettings settings) async {
    state = settings;
    await _persist();
  }

  Future<void> updateSingle(AppSettings Function(AppSettings) setter) async {
    state = setter(state);
    await _persist();
  }

  Future<void> _persist() async {
    final repo = ref.read(settingsRepositoryProvider).value;
    if (repo == null) {
      // Repository not yet loaded — skip silently but log in debug.
      assert(false, '[AppSettingsNotifier] persist called before repo loaded');
      return;
    }
    try {
      await _saveToRepo(repo, state);
    } catch (e) {
      // Surface the error as a provider error so the UI can react.
      throw StateError('Failed to persist settings: $e');
    }
  }

  static Future<void> _saveToRepo(SettingsRepository repo, AppSettings s) {
    return Future.wait([
      repo.setProtocolIndex(s.protocolIndex),
      repo.setConnectionMethodIndex(s.connectionMethodIndex),
      repo.setNetworkIndex(s.networkIndex),
      repo.setFrequencyIndex(s.frequencyIndex),
      repo.setAccuracyIndex(s.accuracyIndex),
      repo.setOperateInBackground(s.operateInBackground),
      repo.setSendInOneTransmission(s.sendInOneTransmission),
      repo.setHighContrast(s.highContrast),
      repo.setTrueNorth(s.trueNorth),
      repo.setOperateWhenTerminated(s.operateWhenTerminated),
      repo.setDisableWhenStatic(s.disableWhenStatic),
      repo.setDisplayDecimalMinutes(s.displayDecimalMinutes),
      repo.setPasswordHash(s.passwordHash),
      repo.setTargetIpAddress(s.targetIpAddress),
      repo.setTargetPort(s.targetPort),
      repo.setMulticastGroupAddress(s.multicastGroupAddress),
      repo.setSocketPort(s.socketPort),
      repo.setTaipDeviceId(s.taipDeviceId),
      repo.setBleEnabled(s.bleEnabled),
      repo.setBleDeviceName(s.bleDeviceName),
      repo.setCustomGptxt(s.customGptxt),
      repo.setWebsocketPort(s.websocketPort),
      repo.setWebsocketUrl(s.websocketUrl),
      repo.setStaticThresholdMeters(s.staticThresholdMeters),
      repo.setSpeedUnitIndex(s.speedUnitIndex),
      repo.setGgaEnabled(s.ggaEnabled),
      repo.setGllEnabled(s.gllEnabled),
      repo.setGsaEnabled(s.gsaEnabled),
      repo.setHdgEnabled(s.hdgEnabled),
      repo.setHdmEnabled(s.hdmEnabled),
      repo.setHdtEnabled(s.hdtEnabled),
      repo.setRmcEnabled(s.rmcEnabled),
      repo.setVtgEnabled(s.vtgEnabled),
      repo.setZdaEnabled(s.zdaEnabled),
      repo.setPashrEnabled(s.pashrEnabled),
      repo.setGptxtEnabled(s.gptxtEnabled),
      repo.setTaipPvEnabled(s.taipPvEnabled),
      repo.setTaipAlEnabled(s.taipAlEnabled),
    ]);
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettings>(
  AppSettingsNotifier.new,
);

/// Whether the settings repository has finished loading.
final settingsReadyProvider = Provider<bool>((ref) {
  return ref.watch(settingsRepositoryProvider).hasValue;
});

// ── Connection profiles ───────────────────────────────────────────────────────

class ConnectionProfilesNotifier
    extends Notifier<List<ConnectionProfile>> {
  @override
  List<ConnectionProfile> build() {
    final repoAsync = ref.watch(settingsRepositoryProvider);
    return repoAsync.when(
      data: (repo) => repo.connectionProfiles,
      loading: () => [],
      error: (_, __) => [],
    );
  }

  Future<void> saveProfile(ConnectionProfile profile) async {
    final existing = List<ConnectionProfile>.from(state);
    final idx = existing.indexWhere((p) => p.id == profile.id);
    if (idx >= 0) {
      existing[idx] = profile;
    } else {
      existing.add(profile);
    }
    state = existing;
    await _persist();
  }

  Future<void> deleteProfile(String id) async {
    state = state.where((p) => p.id != id).toList();
    await _persist();
  }

  Future<void> _persist() async {
    final repo = ref.read(settingsRepositoryProvider).value;
    if (repo == null) return;
    await repo.setConnectionProfiles(state);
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
  final accuracyPreset =
      ref.watch(appSettingsProvider.select((s) => s.accuracyIndex));

  if (!await locationService.checkAndRequestPermission()) {
    throw const LocationPermissionDeniedError();
  }
  if (!await locationService.isLocationServiceEnabled()) {
    throw const LocationUnavailableError();
  }

  await for (final position
      in locationService.getPositionStream(accuracyPreset: accuracyPreset)) {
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
  final interval = ref.watch(appSettingsProvider.select(
      (s) => TransmissionFrequencyPreset.fromIndex(s.frequencyIndex)));
  final disableWhenStatic =
      ref.watch(appSettingsProvider.select((s) => s.disableWhenStatic));
  final staticThreshold =
      ref.watch(appSettingsProvider.select((s) => s.staticThresholdMeters));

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
