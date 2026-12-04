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
    if (state == AppLifecycleState.resumed) {
      // Verify transmitter is still healthy after returning from background.
      ref.read(transmissionCoordinatorProvider.notifier).verifyHealth();

      // A denied permission is only fixable in the system settings, so re-run
      // the location pipeline when we come back from there.
      if (ref.read(rawPositionStreamProvider).hasError) {
        ref.invalidate(rawPositionStreamProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final connectionMethodIndex = ref.watch(
      appSettingsProvider.select((s) => s.connectionMethodIndex),
    );
    final socketPort = ref.watch(
      appSettingsProvider.select((s) => s.socketPort),
    );
    final networkInfo = ref.watch(networkInfoProvider);
    final txState = ref.watch(transmissionCoordinatorProvider);
    final settingsState = ref.watch(settingsLoadStateProvider);
    final settingsError = ref.watch(settingsLoadErrorProvider);
    final passwordHash = ref.watch(
      appSettingsProvider.select((s) => s.passwordHash),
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
            onPressed: () => context.push('/log'),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () {
              if (passwordHash != null && passwordHash.isNotEmpty) {
                context.push('/lock');
              } else {
                context.push('/settings');
              }
            },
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
            _buildToggleCard(txState.isActive, txState),
            const SizedBox(height: 16),
            const _PositionCardWidget(),
            const SizedBox(height: 16),
            _buildStatusCard(
              txState,
              networkInfo,
              connectionMethodIndex,
              socketPort,
            ),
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
    int connectionMethodIndex,
    int socketPort,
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
            const Text(
              'Status',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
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
                return Column(
                  children: [
                    if (info.wifiIp != null)
                      _StatusRowWidget(label: 'WiFi IP', value: info.wifiIp!),
                    if (info.cellularIp != null)
                      _StatusRowWidget(
                        label: 'Cellular IP',
                        value: info.cellularIp!,
                      ),
                    if (info.hotspotIp != null)
                      _StatusRowWidget(
                        label: 'Hotspot IP',
                        value: info.hotspotIp!,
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
            if (connectionMethodIndex == ConnectionMethodPreset.socket)
              _StatusRowWidget(label: 'Port', value: socketPort.toString()),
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
  const _PositionCardWidget();

  @override
  ConsumerState<_PositionCardWidget> createState() =>
      _PositionCardWidgetState();
}

class _PositionCardWidgetState extends ConsumerState<_PositionCardWidget> {
  Timer? _ageTicker;

  @override
  void initState() {
    super.initState();
    // The stream is event driven; without a ticker the age of the last fix
    // would freeze on screen if the platform stops delivering updates.
    _ageTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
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
