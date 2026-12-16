import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/password_hasher.dart';
import '../../../core/utils/validators.dart';
import '../../../data/providers/location_provider.dart';
import '../../../data/providers/session_provider.dart';
import '../../../domain/models/app_settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);

    ref.listen(settingsPersistenceErrorProvider, (_, message) {
      if (message == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          IconButton(
            icon: const Icon(Icons.bookmark_border),
            tooltip: 'Connection profiles',
            onPressed: () => context.go('/settings/profiles'),
          ),
          IconButton(
            icon: const Icon(Icons.restore),
            tooltip: 'Reset to defaults',
            onPressed: () => _confirmReset(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _GeneralSection(settings: settings, notifier: notifier),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: Durations.short4,
            child: settings.protocolIndex == ProtocolPreset.nmea
                ? _NmeaSection(
                    key: const ValueKey('nmea'),
                    settings: settings,
                    notifier: notifier,
                  )
                : settings.protocolIndex == ProtocolPreset.taip
                ? _TaipSection(
                    key: const ValueKey('taip'),
                    settings: settings,
                    notifier: notifier,
                  )
                : const SizedBox.shrink(key: ValueKey('none')),
          ),
          const SizedBox(height: 12),
          _ConnectionSection(settings: settings, notifier: notifier),
          const SizedBox(height: 12),
          _NetworkSection(settings: settings, notifier: notifier),
          const SizedBox(height: 12),
          _SecuritySection(settings: settings, notifier: notifier),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset all settings?'),
        content: const Text(
          'All settings and saved profiles will be returned to their defaults. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(appSettingsProvider.notifier).resetToDefaults();
    }
  }
}

// ── General section ───────────────────────────────────────────────────────────

class _GeneralSection extends StatelessWidget {
  final AppSettings settings;
  final AppSettingsNotifier notifier;
  const _GeneralSection({required this.settings, required this.notifier});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        title: const Text(
          'General',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        initiallyExpanded: true,
        children: [
          _DropdownRow<int>(
            label: 'GPS Accuracy',
            value: settings.accuracyIndex,
            items: const [
              DropdownMenuItem(
                value: GpsAccuracyPreset.best,
                child: Text('Very Best'),
              ),
              DropdownMenuItem(
                value: GpsAccuracyPreset.good,
                child: Text('Pretty Good'),
              ),
              DropdownMenuItem(
                value: GpsAccuracyPreset.moderate,
                child: Text('Moderate'),
              ),
              DropdownMenuItem(
                value: GpsAccuracyPreset.lazy,
                child: Text('Lazy'),
              ),
            ],
            onChanged: (v) => notifier.updateSingle(
              (s) => s.copyWith(accuracyIndex: v ?? s.accuracyIndex),
            ),
          ),
          _DropdownRow<int>(
            label: 'Update Frequency',
            value: settings.frequencyIndex,
            items: const [
              DropdownMenuItem(
                value: TransmissionFrequencyPreset.noDelay,
                child: Text('No Delay'),
              ),
              DropdownMenuItem(
                value: TransmissionFrequencyPreset.oneSecond,
                child: Text('1 second'),
              ),
              DropdownMenuItem(
                value: TransmissionFrequencyPreset.fiveSeconds,
                child: Text('5 seconds'),
              ),
              DropdownMenuItem(
                value: TransmissionFrequencyPreset.thirtySeconds,
                child: Text('30 seconds'),
              ),
              DropdownMenuItem(
                value: TransmissionFrequencyPreset.sixtySeconds,
                child: Text('1 minute'),
              ),
              DropdownMenuItem(
                value: TransmissionFrequencyPreset.fiveMinutes,
                child: Text('5 minutes'),
              ),
              DropdownMenuItem(
                value: TransmissionFrequencyPreset.thirtyMinutes,
                child: Text('30 minutes'),
              ),
              DropdownMenuItem(
                value: TransmissionFrequencyPreset.oneHour,
                child: Text('1 hour'),
              ),
            ],
            onChanged: (v) => notifier.updateSingle(
              (s) => s.copyWith(frequencyIndex: v ?? s.frequencyIndex),
            ),
          ),
          _DropdownRow<int>(
            label: 'Protocol',
            value: settings.protocolIndex,
            items: const [
              DropdownMenuItem(
                value: ProtocolPreset.nmea,
                child: Text('NMEA 0183'),
              ),
              DropdownMenuItem(value: ProtocolPreset.taip, child: Text('TAIP')),
            ],
            onChanged: (v) => notifier.updateSingle(
              (s) => s.copyWith(protocolIndex: v ?? s.protocolIndex),
            ),
          ),
          _DropdownRow<int>(
            label: 'Speed Unit',
            value: settings.speedUnitIndex,
            items: const [
              DropdownMenuItem(
                value: SpeedUnitPreset.knots,
                child: Text('Knots'),
              ),
              DropdownMenuItem(value: SpeedUnitPreset.kmh, child: Text('km/h')),
              DropdownMenuItem(value: SpeedUnitPreset.mph, child: Text('mph')),
              DropdownMenuItem(value: SpeedUnitPreset.ms, child: Text('m/s')),
            ],
            onChanged: (v) => notifier.updateSingle(
              (s) => s.copyWith(speedUnitIndex: v ?? s.speedUnitIndex),
            ),
          ),
          const Divider(),
          _SwitchRow(
            label: 'Keep Updating in Background',
            value: settings.operateInBackground,
            onChanged: (v) => notifier.updateSingle(
              (s) => s.copyWith(operateInBackground: v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Uses a foreground service on Android and the background '
              'location indicator on iOS while transmission is active. '
              'A force-quit app cannot continue; the operating system stops it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          _SwitchRow(
            label: 'Bundle into 1 Transmission',
            value: settings.sendInOneTransmission,
            onChanged: (v) => notifier.updateSingle(
              (s) => s.copyWith(sendInOneTransmission: v),
            ),
          ),
          _SwitchRow(
            label: 'High Contrast',
            value: settings.highContrast,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(highContrast: v)),
          ),
          _SwitchRow(
            label: 'Display Decimal Minutes',
            value: settings.displayDecimalMinutes,
            onChanged: (v) => notifier.updateSingle(
              (s) => s.copyWith(displayDecimalMinutes: v),
            ),
          ),
          _SwitchRow(
            label: 'Disable When Static',
            value: settings.disableWhenStatic,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(disableWhenStatic: v)),
          ),
          AnimatedSwitcher(
            duration: Durations.short4,
            child: settings.disableWhenStatic
                ? _StaticThresholdSlider(
                    key: const ValueKey('static-slider'),
                    value: settings.staticThresholdMeters,
                    onChanged: (v) => notifier.updateSingle(
                      (s) => s.copyWith(staticThresholdMeters: v),
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('static-slider-hidden')),
          ),
        ],
      ),
    );
  }
}

// ── Static threshold slider ───────────────────────────────────────────────────

class _StaticThresholdSlider extends StatelessWidget {
  final double value;
  final ValueChanged<double> onChanged;
  const _StaticThresholdSlider({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Static Threshold', style: TextStyle(fontSize: 14)),
              Text(
                '${value.toStringAsFixed(1)} m',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(0.5, 50.0),
            min: 0.5,
            max: 50.0,
            divisions: 99,
            label: '${value.toStringAsFixed(1)} m',
            onChanged: (v) => onChanged(double.parse(v.toStringAsFixed(1))),
          ),
        ],
      ),
    );
  }
}

// ── NMEA section ──────────────────────────────────────────────────────────────

class _NmeaSection extends StatelessWidget {
  final AppSettings settings;
  final AppSettingsNotifier notifier;
  const _NmeaSection({
    super.key,
    required this.settings,
    required this.notifier,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        title: const Text(
          'NMEA Messages',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        children: [
          _SwitchRow(
            label: 'GGA  (Fix data)',
            value: settings.ggaEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(ggaEnabled: v)),
          ),
          _SwitchRow(
            label: 'GLL  (Lat/Lon)',
            value: settings.gllEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(gllEnabled: v)),
          ),
          _SwitchRow(
            label: 'GSA  (DOP + Sats)',
            value: settings.gsaEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(gsaEnabled: v)),
          ),
          _SwitchRow(
            label: 'HDG  (Mag heading)',
            value: settings.hdgEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(hdgEnabled: v)),
          ),
          _SwitchRow(
            label: 'HDM  (Mag heading simple)',
            value: settings.hdmEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(hdmEnabled: v)),
          ),
          _SwitchRow(
            label: 'HDT  (True heading)',
            value: settings.hdtEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(hdtEnabled: v)),
          ),
          _SwitchRow(
            label: 'RMC  (Recommended minimum)',
            value: settings.rmcEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(rmcEnabled: v)),
          ),
          _SwitchRow(
            label: 'VTG  (Speed/Track)',
            value: settings.vtgEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(vtgEnabled: v)),
          ),
          _SwitchRow(
            label: 'ZDA  (Date/Time)',
            value: settings.zdaEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(zdaEnabled: v)),
          ),
          _SwitchRow(
            label: 'PASHR  (Ashtech attitude)',
            value: settings.pashrEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(pashrEnabled: v)),
          ),
          AnimatedSwitcher(
            duration: Durations.short4,
            child: settings.pashrEnabled
                ? _SwitchRow(
                    key: const ValueKey('pashr-true-north'),
                    label: 'PASHR True North Marker (T vs M)',
                    value: settings.trueNorth,
                    onChanged: (v) =>
                        notifier.updateSingle((s) => s.copyWith(trueNorth: v)),
                  )
                : const SizedBox.shrink(
                    key: ValueKey('pashr-true-north-hidden'),
                  ),
          ),
          _SwitchRow(
            label: 'GPTXT  (Custom text)',
            value: settings.gptxtEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(gptxtEnabled: v)),
          ),
          AnimatedSwitcher(
            duration: Durations.short4,
            child: settings.gptxtEnabled
                ? _TextFieldRow(
                    key: const ValueKey('gptxt'),
                    label: 'GPTXT Text',
                    value: settings.customGptxt ?? '',
                    onChanged: (v) => notifier.updateSingle(
                      (s) => s.copyWith(customGptxt: v.isEmpty ? null : v),
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('gptxt-hidden')),
          ),
        ],
      ),
    );
  }
}

// ── TAIP section ──────────────────────────────────────────────────────────────

class _TaipSection extends StatelessWidget {
  final AppSettings settings;
  final AppSettingsNotifier notifier;
  const _TaipSection({
    super.key,
    required this.settings,
    required this.notifier,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        title: const Text(
          'TAIP Messages',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        children: [
          _SwitchRow(
            label: 'PV  (Position/Velocity)',
            value: settings.taipPvEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(taipPvEnabled: v)),
          ),
          _SwitchRow(
            label: 'AL  (Altitude)',
            value: settings.taipAlEnabled,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(taipAlEnabled: v)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'AL requires vertical speed from the platform location provider '
              'and is omitted when unavailable (standard iOS and most Android '
              'providers do not expose vertical speed).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          _ValidatedTextFieldRow(
            label: 'Device ID',
            value: settings.taipDeviceId,
            validator: validateTaipDeviceId,
            onChanged: (v) =>
                notifier.updateSingle((s) => s.copyWith(taipDeviceId: v)),
          ),
        ],
      ),
    );
  }
}

// ── Connection section ────────────────────────────────────────────────────────

class _ConnectionSection extends StatelessWidget {
  final AppSettings settings;
  final AppSettingsNotifier notifier;
  const _ConnectionSection({required this.settings, required this.notifier});

  @override
  Widget build(BuildContext context) {
    final method = settings.connectionMethodIndex;
    final isSocket = method == ConnectionMethodPreset.socket;
    final isMulticast = method == ConnectionMethodPreset.udpMulticast;
    final isWebSocket = method == ConnectionMethodPreset.webSocket;
    final isBroadcast = method == ConnectionMethodPreset.udpBroadcast;
    final needsHost =
        method == ConnectionMethodPreset.tcpClient ||
        method == ConnectionMethodPreset.udpClient ||
        method == ConnectionMethodPreset.taipUdp ||
        isBroadcast ||
        isWebSocket;
    final needsPort = !isSocket && !isWebSocket;

    final String? Function(String?) hostValidator;
    if (isBroadcast) {
      hostValidator = validateIpv4Address;
    } else if (isWebSocket) {
      final hasWsUrl =
          settings.websocketUrl != null && settings.websocketUrl!.isNotEmpty;
      hostValidator = (v) => validateHostOrIp(v, allowEmpty: hasWsUrl);
    } else {
      hostValidator = validateIpAddress;
    }

    return Card(
      child: ExpansionTile(
        title: const Text(
          'Connection',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        children: [
          RadioGroup<int>(
            groupValue: method,
            onChanged: (v) {
              if (v == null) return;
              HapticFeedback.lightImpact();
              notifier.updateSingle(
                (s) => s.copyWith(connectionMethodIndex: v),
              );
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in const [
                  (ConnectionMethodPreset.socket, 'Socket (TCP Server)'),
                  (ConnectionMethodPreset.tcpClient, 'TCP Client'),
                  (ConnectionMethodPreset.udpClient, 'UDP Unicast'),
                  (ConnectionMethodPreset.udpMulticast, 'UDP Multicast'),
                  (ConnectionMethodPreset.udpBroadcast, 'UDP Broadcast'),
                  (ConnectionMethodPreset.taipUdp, 'TAIP UDP'),
                  (ConnectionMethodPreset.webSocket, 'WebSocket'),
                ])
                  _RadioRow<int>(label: entry.$2, value: entry.$1),
              ],
            ),
          ),
          const Divider(),
          if (isSocket)
            _ValidatedNumberFieldRow(
              key: const ValueKey('socket-port'),
              label: 'Listening Port',
              value: settings.socketPort,
              validator: (v) => validatePort(v?.toString()),
              onChanged: (v) =>
                  notifier.updateSingle((s) => s.copyWith(socketPort: v)),
            ),
          if (isMulticast)
            _ValidatedTextFieldRow(
              key: const ValueKey('multicast-group'),
              label: 'Multicast Group',
              value: settings.multicastGroupAddress,
              hint: '239.255.255.250',
              validator: validateMulticastAddress,
              onChanged: (v) => notifier.updateSingle(
                (s) => s.copyWith(multicastGroupAddress: v),
              ),
            ),
          if (needsHost)
            _ValidatedTextFieldRow(
              key: const ValueKey('target-ip'),
              label: isWebSocket ? 'Fallback Host' : 'Target IP',
              value: settings.targetIpAddress,
              hint: isBroadcast
                  ? '192.168.1.255 (assumes a /24 subnet)'
                  : isWebSocket
                  ? '192.168.1.100 or gps.local'
                  : '192.168.1.100',
              validator: hostValidator,
              onChanged: (v) {
                if (v.isEmpty) return;
                notifier.updateSingle((s) => s.copyWith(targetIpAddress: v));
              },
            ),
          if (needsPort)
            _ValidatedNumberFieldRow(
              key: const ValueKey('target-port'),
              label: isMulticast ? 'Group Port' : 'Target Port',
              value: settings.targetPort,
              validator: (v) => validatePort(v?.toString()),
              onChanged: (v) =>
                  notifier.updateSingle((s) => s.copyWith(targetPort: v)),
            ),
          if (isWebSocket) ...[
            _ValidatedTextFieldRow(
              key: const ValueKey('ws-url'),
              label: 'WebSocket URL',
              value: settings.websocketUrl ?? '',
              hint: 'ws://192.168.1.100:8080',
              validator: validateWebSocketUrl,
              onChanged: (v) => notifier.updateSingle(
                (s) => s.copyWith(websocketUrl: v.isEmpty ? null : v),
              ),
            ),
            _ValidatedNumberFieldRow(
              key: const ValueKey('ws-port'),
              label: 'WebSocket Port',
              value: settings.websocketPort,
              validator: (v) => validatePort(v?.toString()),
              onChanged: (v) =>
                  notifier.updateSingle((s) => s.copyWith(websocketPort: v)),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Network section ───────────────────────────────────────────────────────────

class _NetworkSection extends StatelessWidget {
  final AppSettings settings;
  final AppSettingsNotifier notifier;
  const _NetworkSection({required this.settings, required this.notifier});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ExpansionTile(
        title: const Text(
          'Network',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'The app accepts connections on every interface and lets the '
              'operating system route traffic. This preference only labels '
              'the preferred address shown on the main screen.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          RadioGroup<int>(
            groupValue: settings.networkIndex.clamp(0, 2),
            onChanged: (v) {
              if (v == null) return;
              HapticFeedback.lightImpact();
              notifier.updateSingle((s) => s.copyWith(networkIndex: v));
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in const [
                  (NetworkPreset.wifi, 'Wi-Fi'),
                  (NetworkPreset.cellular, 'Cellular'),
                  (NetworkPreset.hotspot, 'Hotspot'),
                ])
                  _RadioRow<int>(label: entry.$2, value: entry.$1),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            dense: true,
            enabled: false,
            leading: const Icon(Icons.bluetooth_disabled),
            title: const Text('Bluetooth LE'),
            subtitle: const Text(
              'Not available yet. This build has no BLE peripheral, so the '
              'option is disabled rather than shown as advertising.',
            ),
          ),
        ],
      ),
    );
  }
}

// ── Security section ──────────────────────────────────────────────────────────

class _SecuritySection extends StatelessWidget {
  final AppSettings settings;
  final AppSettingsNotifier notifier;
  const _SecuritySection({required this.settings, required this.notifier});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        title: const Text(
          'Security',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        children: [_PasswordSettingRow(settings: settings, notifier: notifier)],
      ),
    );
  }
}

class _PasswordSettingRow extends ConsumerStatefulWidget {
  final AppSettings settings;
  final AppSettingsNotifier notifier;
  const _PasswordSettingRow({required this.settings, required this.notifier});

  @override
  ConsumerState<_PasswordSettingRow> createState() =>
      _PasswordSettingRowState();
}

class _PasswordSettingRowState extends ConsumerState<_PasswordSettingRow> {
  final _controller = TextEditingController();
  bool _obscure = true;
  bool _isSaving = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    // Preserve exact characters (matching LockScreen) instead of trimming.
    final raw = _controller.text;
    if (raw.isEmpty) {
      setState(() => _errorText = 'Enter a password');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final hash = await hashPasswordAsync(raw);
      if (!mounted) return;
      // Keep the current settings session unlocked so router redirect does not
      // immediately eject the user to LockScreen upon setting a password.
      ref.read(sessionUnlockedProvider.notifier).unlock();
      await widget.notifier.updateSingle((s) => s.copyWith(passwordHash: hash));
      if (!mounted) return;
      _controller.clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Password lock set')));
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _confirmRemoveLock() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove password lock?'),
        content: const Text(
          'Anyone with access to this device will be able to open Settings '
          'and Connection Profiles without a password.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.notifier.updateSingle((s) => s.copyWith(passwordHash: null));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Password lock removed')));
  }

  @override
  Widget build(BuildContext context) {
    final isLocked =
        widget.settings.passwordHash != null &&
        widget.settings.passwordHash!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isLocked ? Icons.lock : Icons.lock_open,
                size: 16,
                color: Colors.grey,
              ),
              const SizedBox(width: 8),
              Text(
                isLocked ? 'Settings locked' : 'Settings unlocked',
                style: const TextStyle(fontSize: 14),
              ),
              const Spacer(),
              if (isLocked)
                TextButton(
                  onPressed: _isSaving ? null : _confirmRemoveLock,
                  child: const Text('Remove Lock'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  obscureText: _obscure,
                  enabled: !_isSaving,
                  onChanged: (_) {
                    if (_errorText != null) setState(() => _errorText = null);
                  },
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: isLocked ? 'Change password' : 'Set password',
                    hintText: isLocked
                        ? 'Enter new password'
                        : 'Enter password',
                    errorText: _errorText,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscure ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Set'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Reusable setting row widgets ──────────────────────────────────────────────

class _SwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(label),
      value: value,
      onChanged: (v) {
        HapticFeedback.lightImpact();
        onChanged(v);
      },
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    );
  }
}

class _DropdownRow<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  const _DropdownRow({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          DropdownButton<T>(
            value: value,
            items: items,
            onChanged: (v) {
              HapticFeedback.lightImpact();
              onChanged(v);
            },
            underline: const SizedBox(),
            isDense: true,
          ),
        ],
      ),
    );
  }
}

class _RadioRow<T> extends StatelessWidget {
  final String label;
  final T value;
  const _RadioRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return RadioListTile<T>(
      title: Text(label),
      value: value,
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    );
  }
}

/// A text field row that validates locally and commits the value when the
/// field loses focus, is submitted, or is unmounted.
///
/// Committing on every keystroke would persist half-typed addresses and
/// reconnect the transport for each character; committing on dispose ensures
/// tapping a radio button or collapsing a section does not discard valid input.
class _ValidatedTextFieldRow extends StatefulWidget {
  final String label;
  final String value;
  final String? hint;
  final String? Function(String?) validator;
  final ValueChanged<String> onChanged;
  const _ValidatedTextFieldRow({
    super.key,
    required this.label,
    required this.value,
    this.hint,
    required this.validator,
    required this.onChanged,
  });

  @override
  State<_ValidatedTextFieldRow> createState() => _ValidatedTextFieldRowState();
}

class _ValidatedTextFieldRowState extends State<_ValidatedTextFieldRow> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(_ValidatedTextFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Adopt external changes (apply profile, reset) only while the user is not
    // editing this field, and clear any stale validation error.
    if (!_focusNode.hasFocus && widget.value != _controller.text) {
      _controller.text = widget.value;
      _error = null;
    }
  }

  @override
  void dispose() {
    _commitOnDispose();
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) _commit();
  }

  void _commit() {
    final value = _controller.text.trim();
    final error = widget.validator(value);
    if (mounted) setState(() => _error = error);
    if (error == null && value != widget.value) {
      widget.onChanged(value);
    }
  }

  void _commitOnDispose() {
    final value = _controller.text.trim();
    final error = widget.validator(value);
    if (error == null && value != widget.value) {
      final callback = widget.onChanged;
      Future<void>(() => callback(value));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(widget.label, style: const TextStyle(fontSize: 14)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              decoration: InputDecoration(
                isDense: true,
                hintText: widget.hint,
                errorText: _error,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
              ),
              textInputAction: TextInputAction.done,
              onChanged: (v) {
                // Show validation feedback immediately without persisting.
                final error = widget.validator(v.trim());
                if (error != _error) setState(() => _error = error);
              },
              onSubmitted: (_) => _commit(),
            ),
          ),
        ],
      ),
    );
  }
}

/// A validated numeric field row with commit-on-blur and commit-on-dispose
/// behaviour.
class _ValidatedNumberFieldRow extends StatefulWidget {
  final String label;
  final int value;
  final String? Function(int?) validator;
  final ValueChanged<int> onChanged;
  const _ValidatedNumberFieldRow({
    super.key,
    required this.label,
    required this.value,
    required this.validator,
    required this.onChanged,
  });

  @override
  State<_ValidatedNumberFieldRow> createState() =>
      _ValidatedNumberFieldRowState();
}

class _ValidatedNumberFieldRowState extends State<_ValidatedNumberFieldRow> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.toString());
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(_ValidatedNumberFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && widget.value.toString() != _controller.text) {
      _controller.text = widget.value.toString();
      _error = null;
    }
  }

  @override
  void dispose() {
    _commitOnDispose();
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) _commit();
  }

  void _commit() {
    final text = _controller.text.trim();
    final value = int.tryParse(text);
    final error = widget.validator(value);
    if (mounted) setState(() => _error = error);
    if (error == null && value != null && value != widget.value) {
      widget.onChanged(value);
    }
  }

  void _commitOnDispose() {
    final text = _controller.text.trim();
    final value = int.tryParse(text);
    final error = widget.validator(value);
    if (error == null && value != null && value != widget.value) {
      final callback = widget.onChanged;
      Future<void>(() => callback(value));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(widget.label, style: const TextStyle(fontSize: 14)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                isDense: true,
                errorText: _error,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
              ),
              textInputAction: TextInputAction.done,
              onChanged: (v) {
                final error = widget.validator(int.tryParse(v.trim()));
                if (error != _error) setState(() => _error = error);
              },
              onSubmitted: (_) => _commit(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Unvalidated text field (optional values such as the GPTXT payload), with
/// commit-on-blur and commit-on-dispose behaviour.
class _TextFieldRow extends StatefulWidget {
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  const _TextFieldRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_TextFieldRow> createState() => _TextFieldRowState();
}

class _TextFieldRowState extends State<_TextFieldRow> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(_TextFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    final value = _controller.text.trim();
    if (value != widget.value) {
      final callback = widget.onChanged;
      Future<void>(() => callback(value));
    }
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) _commit();
  }

  void _commit() {
    final value = _controller.text.trim();
    if (value != widget.value) widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(widget.label)),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
              ),
              onSubmitted: (_) => _commit(),
            ),
          ),
        ],
      ),
    );
  }
}
