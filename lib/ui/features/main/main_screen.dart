import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_errors.dart';
import '../../../core/utils/coordinate_formatter.dart';
import '../../../data/providers/location_provider.dart';
import '../../../data/providers/transmission_provider.dart';
import '../../../domain/models/app_settings.dart';
import '../../../domain/models/gps_position.dart';
import '../../../domain/models/network_info.dart';
import '../../../domain/transmission/abstract_transmitter.dart';

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen>
    with WidgetsBindingObserver {
  bool _isForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_isForeground && mounted) {
        setState(() => _isForeground = false);
      }
      return;
    }

    if (state == AppLifecycleState.resumed) {
      if (!_isForeground && mounted) {
        setState(() => _isForeground = true);
      }

      // Verify transmitter is still healthy after returning from background.
      unawaited(
        ref.read(transmissionCoordinatorProvider.notifier).verifyHealth(),
      );

      // Refresh local network IP in case Wi-Fi or hotspot changed.
      ref.invalidate(networkInfoProvider);

      // A denied permission is only fixable in the system settings, so re-run
      // the location pipeline when we come back from there.
      if (ref.read(rawPositionStreamProvider).hasError) {
        ref.invalidate(rawPositionStreamProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final networkInfo = ref.watch(networkInfoProvider);
    final txState = ref.watch(transmissionCoordinatorProvider);
    final settingsState = ref.watch(settingsLoadStateProvider);
    final settingsError = ref.watch(settingsLoadErrorProvider);
    final recoveredFromCorruption = ref.watch(
      settingsRecoveredFromCorruptionProvider,
    );

    // Show transmission errors as a snackbar.
    ref.listen(transmissionCoordinatorProvider.select((s) => s.error), (
      _,
      error,
    ) {
      if (error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: Theme.of(context).colorScheme.error,
            action: SnackBarAction(
              label: 'Dismiss',
              textColor: Colors.white,
              onPressed: () =>
                  ScaffoldMessenger.of(context).hideCurrentSnackBar(),
            ),
          ),
        );
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('OpenGPS-NMEA'),
        actions: [
          IconButton(
            icon: const Icon(Icons.terminal_outlined),
            tooltip: 'Sentence log',
            onPressed: () => context.go('/log'),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            // Block opening Settings while persisted settings (and any lock
            // password hash) are still loading. Router redirect enforces lock.
            onPressed: settingsState == SettingsLoadState.loading
                ? null
                : () => context.go('/settings'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (settingsState == SettingsLoadState.loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (settingsState == SettingsLoadState.failed)
            _SettingsLoadErrorCard(
              onRetry: () => ref.invalidate(settingsRepositoryProvider),
              debugMessage: kDebugMode ? '$settingsError' : null,
            )
          else ...[
            if (recoveredFromCorruption) ...[
              const _CorruptSettingsNoticeCard(),
              const SizedBox(height: 16),
            ],
            _buildToggleCard(txState.isActive, txState),
            const SizedBox(height: 16),
            _PositionCardWidget(isForeground: _isForeground),
            const SizedBox(height: 16),
            _buildStatusCard(txState, networkInfo, settings),
          ],
        ],
      ),
    );
  }

  Widget _buildToggleCard(bool isActive, TransmissionState txState) {
    final transmitterStatus = txState.transmitterStatus;
    final statusLabel = switch (transmitterStatus) {
      TransmitterStatus.idle => 'Off',
      TransmitterStatus.connecting => 'Connecting…',
      TransmitterStatus.connected => 'Active',
      TransmitterStatus.reconnecting => 'Reconnecting…',
      TransmitterStatus.error => 'Error',
    };
    final statusColor = switch (transmitterStatus) {
      TransmitterStatus.connected => Colors.green,
      TransmitterStatus.connecting ||
      TransmitterStatus.reconnecting => Colors.orange,
      TransmitterStatus.error => Colors.red,
      TransmitterStatus.idle => Colors.grey,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            AnimatedSwitcher(
              duration: Durations.short4,
              child: Icon(
                key: ValueKey(transmitterStatus),
                isActive ? Icons.power_settings_new : Icons.power_off,
                color: statusColor,
                size: 32,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: AnimatedSwitcher(
                duration: Durations.short4,
                child: Text(
                  key: ValueKey(transmitterStatus),
                  statusLabel,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
            ),
            Switch(
              value: isActive,
              onChanged: (value) {
                HapticFeedback.mediumImpact();
                if (value) {
                  ref.read(transmissionCoordinatorProvider.notifier).start();
                } else {
                  ref.read(transmissionCoordinatorProvider.notifier).stop();
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(
    TransmissionState txState,
    AsyncValue<NetworkInfo> networkInfo,
    AppSettings settings,
  ) {
    final lastTx = txState.lastTxTime;
    final lastTxStr = lastTx == null
        ? '—'
        : '${lastTx.hour.toString().padLeft(2, '0')}:'
              '${lastTx.minute.toString().padLeft(2, '0')}:'
              '${lastTx.second.toString().padLeft(2, '0')}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Status',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 18),
                  tooltip: 'Refresh network info',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => ref.invalidate(networkInfoProvider),
                ),
              ],
            ),
            const Divider(),
            _StatusRowWidget(
              label: 'Sent',
              value: txState.totalTxCount.toString(),
              hint: 'Frames accepted by the transport',
            ),
            if (txState.tracksRecipients)
              _StatusRowWidget(
                label: 'Clients',
                value: txState.clientCount.toString(),
              ),
            if (txState.undeliveredCount > 0)
              _StatusRowWidget(
                label: 'Undelivered',
                value: txState.undeliveredCount.toString(),
              ),
            _StatusRowWidget(label: 'Last Tx', value: lastTxStr),
            const Divider(),
            networkInfo.when(
              data: (info) {
                final hasAnyAddress =
                    info.wifiIp != null ||
                    info.cellularIp != null ||
                    info.hotspotIp != null;
                return Column(
                  children: [
                    if (info.wifiIp != null)
                      _StatusRowWidget(
                        label: settings.networkIndex == NetworkPreset.wifi
                            ? 'Wi-Fi IP (preferred)'
                            : 'Wi-Fi IP',
                        value: info.wifiIp!,
                      ),
                    if (info.cellularIp != null)
                      _StatusRowWidget(
                        label: settings.networkIndex == NetworkPreset.cellular
                            ? 'Cellular IP (preferred)'
                            : 'Cellular IP',
                        value: info.cellularIp!,
                      )
                    else if (settings.networkIndex == NetworkPreset.cellular)
                      const _StatusRowWidget(
                        label: 'Cellular IP',
                        value: 'Not exposed by OS',
                      ),
                    if (info.hotspotIp != null)
                      _StatusRowWidget(
                        label: settings.networkIndex == NetworkPreset.hotspot
                            ? 'Hotspot IP (preferred)'
                            : 'Hotspot IP',
                        value: info.hotspotIp!,
                      ),
                    if (!hasAnyAddress &&
                        settings.networkIndex != NetworkPreset.cellular)
                      const _StatusRowWidget(
                        label: 'Network',
                        value: 'No Wi-Fi address',
                      ),
                  ],
                );
              },
              loading: () => const _LoadingRow(),
              error: (_, _) => const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber, size: 16, color: Colors.orange),
                    SizedBox(width: 8),
                    Text(
                      'Network info unavailable',
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
            ..._buildEndpointRows(settings),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildEndpointRows(AppSettings settings) {
    switch (settings.connectionMethodIndex) {
      case ConnectionMethodPreset.socket:
        return [
          _StatusRowWidget(
            label: 'Port',
            value: settings.socketPort.toString(),
          ),
        ];
      case ConnectionMethodPreset.udpMulticast:
        return [
          _StatusRowWidget(
            label: 'Multicast',
            value: '${settings.multicastGroupAddress}:${settings.targetPort}',
          ),
        ];
      case ConnectionMethodPreset.webSocket:
        final url = settings.websocketUrl;
        return [
          _StatusRowWidget(
            label: 'WebSocket',
            value: (url != null && url.isNotEmpty)
                ? url
                : '${settings.targetIpAddress}:${settings.websocketPort}',
          ),
        ];
      default:
        return [
          _StatusRowWidget(
            label: 'Target',
            value: '${settings.targetIpAddress}:${settings.targetPort}',
          ),
        ];
    }
  }
}

class _CorruptSettingsNoticeCard extends StatelessWidget {
  const _CorruptSettingsNoticeCard();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: colorScheme.error),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Stored settings were unreadable and have been reset to '
                'defaults. Review your connection and security settings.',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsLoadErrorCard extends StatelessWidget {
  final VoidCallback onRetry;
  final String? debugMessage;

  const _SettingsLoadErrorCard({required this.onRetry, this.debugMessage});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: colorScheme.error),
                const SizedBox(width: 8),
                const Text(
                  'Settings could not be loaded',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'The app is running with default settings and changes may not '
              'be saved.',
            ),
            if (debugMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                debugMessage!,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Position card ─────────────────────────────────────────────────────────────

class _PositionCardWidget extends ConsumerStatefulWidget {
  final bool isForeground;

  const _PositionCardWidget({required this.isForeground});

  @override
  ConsumerState<_PositionCardWidget> createState() =>
      _PositionCardWidgetState();
}

class _PositionCardWidgetState extends ConsumerState<_PositionCardWidget> {
  Timer? _ageTicker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(_PositionCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isForeground != widget.isForeground) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    if (widget.isForeground) {
      _ageTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        // Only rebuild when there is an observation whose age can advance.
        if (ref.read(lastKnownPositionProvider) != null) {
          setState(() {});
        }
      });
    } else {
      _ageTicker?.cancel();
      _ageTicker = null;
    }
  }

  @override
  void dispose() {
    _ageTicker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pos = ref.watch(lastKnownPositionProvider);
    // `select` limits rebuilds to changes of the error itself, so a 1 Hz
    // position stream does not rebuild this card through the error path.
    final locationError = ref.watch(
      rawPositionStreamProvider.select((value) => value.error),
    );
    final displayDecimalMinutes = ref.watch(
      appSettingsProvider.select((s) => s.displayDecimalMinutes),
    );
    final speedUnitIndex = ref.watch(
      appSettingsProvider.select((s) => s.speedUnitIndex),
    );
    final hasPosition = pos != null;
    final stale = pos != null && pos.isStale();
    final errorText = _describeLocationError(locationError);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Position',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                _AccuracyDotWidget(pos: pos, stale: stale),
              ],
            ),
            const Divider(),
            if (errorText != null && hasPosition)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: Colors.orange,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        errorText,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.orange,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            AnimatedSwitcher(
              duration: Durations.short4,
              child: errorText != null && !hasPosition
                  ? Padding(
                      key: const ValueKey('location-error'),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 32,
                            color: Colors.orange,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            errorText,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.orange,
                            ),
                          ),
                        ],
                      ),
                    )
                  : !hasPosition
                  ? const Center(
                      key: ValueKey('no-fix'),
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No Fix',
                          style: TextStyle(fontSize: 18, color: Colors.grey),
                        ),
                      ),
                    )
                  : _PositionData(
                      key: const ValueKey('position-data'),
                      pos: pos,
                      stale: stale,
                      displayDecimalMinutes: displayDecimalMinutes,
                      speedUnitIndex: speedUnitIndex,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

String? _describeLocationError(Object? error) {
  if (error == null) return null;
  if (error is LocationPermissionDeniedError) {
    if (error.isPermanent) {
      return 'Location permission permanently denied. Enable access in '
          'system Settings → OpenGPS-NMEA → Location.';
    }
    return 'Location permission denied. Grant access in Settings → '
        'OpenGPS-NMEA → Location.';
  }
  if (error is LocationUnavailableError) {
    return 'Location services are disabled. Enable them in Settings → '
        'Privacy → Location Services.';
  }
  return 'Location unavailable: $error';
}

class _PositionData extends StatelessWidget {
  final GpsPosition pos;
  final bool stale;
  final bool displayDecimalMinutes;
  final int speedUnitIndex;

  const _PositionData({
    super.key,
    required this.pos,
    required this.stale,
    required this.displayDecimalMinutes,
    required this.speedUnitIndex,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!pos.hasFix)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Reported location is too inaccurate to publish as a fix.',
              style: TextStyle(fontSize: 13, color: Colors.orange),
            ),
          ),
        if (stale)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Icon(Icons.history, size: 16, color: theme.colorScheme.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Last fix was ${_formatAge(pos.age())} ago. '
                    'This position is no longer current.',
                    style: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        SelectableText(
          displayDecimalMinutes
              ? '${decimalToDecimalMinutesLatitude(pos.latitude, 4)}\n'
                    '${decimalToDecimalMinutesLongitude(pos.longitude, 4)}'
              : '${decimalToDmsLatitude(pos.latitude, 2)}\n'
                    '${decimalToDmsLongitude(pos.longitude, 2)}',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: stale ? theme.colorScheme.onSurface.withAlpha(150) : null,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            if (pos.isMocked)
              const _ChipWidget(label: 'Source', value: 'Mock location'),
            if (pos.altitude != null)
              _ChipWidget(
                label: 'Alt',
                value: '${pos.altitude!.toStringAsFixed(1)} m',
              ),
            ..._buildSpeedChips(),
            if (pos.heading != null)
              _ChipWidget(
                label: 'Course',
                value:
                    '${pos.heading!.toStringAsFixed(1)}° '
                    '${_headingToCardinal(pos.heading!)}',
              ),
            _ChipWidget(label: 'Age', value: _formatAge(pos.age())),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildSpeedChips() {
    final speed = pos.speed;
    if (speed == null) return const [];

    switch (speedUnitIndex) {
      case SpeedUnitPreset.knots:
        return [
          _ChipWidget(
            label: 'Speed',
            value: '${(speed * 1.94384).toStringAsFixed(1)} kn',
          ),
        ];
      case SpeedUnitPreset.kmh:
        return [
          _ChipWidget(
            label: 'Speed',
            value: '${(speed * 3.6).toStringAsFixed(1)} km/h',
          ),
        ];
      case SpeedUnitPreset.mph:
        return [
          _ChipWidget(
            label: 'Speed',
            value: '${(speed * 2.23694).toStringAsFixed(1)} mph',
          ),
        ];
      case SpeedUnitPreset.ms:
        return [
          _ChipWidget(label: 'Speed', value: '${speed.toStringAsFixed(1)} m/s'),
        ];
      default:
        return [
          _ChipWidget(
            label: 'Speed',
            value: '${(speed * 1.94384).toStringAsFixed(1)} kn',
          ),
        ];
    }
  }

  String _headingToCardinal(double heading) {
    const cardinals = [
      'N',
      'NNE',
      'NE',
      'ENE',
      'E',
      'ESE',
      'SE',
      'SSE',
      'S',
      'SSW',
      'SW',
      'WSW',
      'W',
      'WNW',
      'NW',
      'NNW',
    ];
    final index = ((heading + 11.25) / 22.5).floor() % 16;
    return cardinals[index];
  }
}

String _formatAge(Duration age) {
  final seconds = age.inSeconds;
  if (seconds < 0) return 'now';
  if (seconds < 60) return '${seconds}s';
  if (seconds < 3600) return '${(seconds / 60).floor()}m';
  return '${(seconds / 3600).floor()}h';
}

// ── Supporting widgets ────────────────────────────────────────────────────────

class _LoadingRow extends StatelessWidget {
  const _LoadingRow();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 20,
      child: Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _StatusRowWidget extends StatelessWidget {
  final String label;
  final String value;
  final String? hint;

  const _StatusRowWidget({required this.label, required this.value, this.hint});

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: const TextStyle(color: Colors.grey)),
              if (hint != null) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: Theme.of(context).colorScheme.onSurface.withAlpha(110),
                ),
              ],
            ],
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );

    if (hint == null) return row;
    return Tooltip(message: hint!, child: row);
  }
}

class _AccuracyDotWidget extends StatelessWidget {
  final GpsPosition? pos;
  final bool stale;

  const _AccuracyDotWidget({required this.pos, required this.stale});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final p = pos;
    Color color;
    String label;

    if (p == null || !p.hasFix) {
      color = colorScheme.error;
      label = 'No fix';
    } else if (stale) {
      color = colorScheme.error;
      label = 'Stale';
    } else if (p.isMocked) {
      color = colorScheme.tertiary;
      label = 'Mock';
    } else if (p.accuracy != null && p.accuracy! <= 10) {
      color = colorScheme.primary;
      label = 'Good';
    } else if (p.accuracy != null && p.accuracy! <= 25) {
      color = colorScheme.tertiary;
      label = 'Moderate';
    } else {
      color = colorScheme.secondary;
      label = 'Low';
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }
}

class _ChipWidget extends StatelessWidget {
  final String label;
  final String value;

  const _ChipWidget({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: RichText(
        text: TextSpan(
          style: DefaultTextStyle.of(context).style,
          children: [
            TextSpan(
              text: '$label  ',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurface.withAlpha(128),
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
