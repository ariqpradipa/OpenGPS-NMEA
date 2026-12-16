import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/validators.dart';
import '../../../data/providers/location_provider.dart';
import '../../../domain/models/connection_profile.dart';

class ConnectionProfilesScreen extends ConsumerWidget {
  const ConnectionProfilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(connectionProfilesProvider);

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
        title: const Text('Connection Profiles'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'New profile',
            onPressed: () => _showEditDialog(context, ref, null),
          ),
        ],
      ),
      body: profiles.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.wifi_off, size: 48, color: Colors.grey),
                  const SizedBox(height: 12),
                  const Text(
                    'No saved profiles.\nTap + to create one.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => _showEditDialog(context, ref, null),
                    icon: const Icon(Icons.add),
                    label: const Text('Create profile'),
                  ),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: profiles.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final profile = profiles[index];
                return _ProfileCard(
                  profile: profile,
                  onEdit: () => _showEditDialog(context, ref, profile),
                  onDelete: () => _confirmDelete(context, ref, profile),
                  onApply: () => _applyProfile(context, ref, profile),
                );
              },
            ),
    );
  }

  void _showEditDialog(
    BuildContext context,
    WidgetRef ref,
    ConnectionProfile? existing,
  ) {
    showDialog<void>(
      context: context,
      builder: (context) => _ProfileEditDialog(
        existing: existing,
        onSave: (profile) {
          ref.read(connectionProfilesProvider.notifier).saveProfile(profile);
        },
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    ConnectionProfile profile,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete profile?'),
        content: Text('Delete "${profile.name}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(connectionProfilesProvider.notifier)
          .deleteProfile(profile.id);
    }
  }

  Future<void> _applyProfile(
    BuildContext context,
    WidgetRef ref,
    ConnectionProfile profile,
  ) async {
    await ref
        .read(appSettingsProvider.notifier)
        .updateSingle(
          (s) => s.copyWith(
            connectionMethodIndex: profile.connectionMethodIndex,
            targetIpAddress: profile.targetIpAddress,
            targetPort: profile.targetPort,
            multicastGroupAddress: profile.multicastGroupAddress,
            socketPort: profile.socketPort,
            websocketPort: profile.websocketPort,
            websocketUrl: profile.websocketUrl,
            taipDeviceId: profile.taipDeviceId,
          ),
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Applied "${profile.name}"')));
  }
}

// ── Profile card ──────────────────────────────────────────────────────────────

class _ProfileCard extends StatelessWidget {
  final ConnectionProfile profile;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onApply;

  const _ProfileCard({
    required this.profile,
    required this.onEdit,
    required this.onDelete,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        title: Text(
          profile.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          describeProfileEndpoint(profile),
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit',
              onPressed: onEdit,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              tooltip: 'Delete',
              onPressed: onDelete,
            ),
            FilledButton.tonal(onPressed: onApply, child: const Text('Apply')),
          ],
        ),
      ),
    );
  }
}

/// Human-readable endpoint for the profile's transport.
String describeProfileEndpoint(ConnectionProfile profile) {
  final method = connectionMethodName(profile.connectionMethodIndex);
  switch (profile.connectionMethodIndex) {
    case ConnectionMethodPreset.socket:
      return '$method · port ${profile.socketPort}';
    case ConnectionMethodPreset.udpMulticast:
      return '$method · ${profile.multicastGroupAddress}:${profile.targetPort}';
    case ConnectionMethodPreset.udpBroadcast:
      return '$method · ${profile.targetIpAddress}:${profile.targetPort}';
    case ConnectionMethodPreset.webSocket:
      final url = profile.websocketUrl;
      return url != null && url.isNotEmpty
          ? '$method · $url'
          : '$method · ${profile.targetIpAddress}:${profile.websocketPort}';
    default:
      return '$method · ${profile.targetIpAddress}:${profile.targetPort}';
  }
}

String connectionMethodName(int index) {
  switch (index) {
    case ConnectionMethodPreset.socket:
      return 'Socket';
    case ConnectionMethodPreset.tcpClient:
      return 'TCP Client';
    case ConnectionMethodPreset.udpClient:
      return 'UDP';
    case ConnectionMethodPreset.udpMulticast:
      return 'Multicast';
    case ConnectionMethodPreset.udpBroadcast:
      return 'Broadcast';
    case ConnectionMethodPreset.taipUdp:
      return 'TAIP UDP';
    case ConnectionMethodPreset.webSocket:
      return 'WebSocket';
    default:
      return 'Unknown';
  }
}

// ── Edit dialog ───────────────────────────────────────────────────────────────

class _ProfileEditDialog extends StatefulWidget {
  final ConnectionProfile? existing;
  final ValueChanged<ConnectionProfile> onSave;

  const _ProfileEditDialog({required this.existing, required this.onSave});

  @override
  State<_ProfileEditDialog> createState() => _ProfileEditDialogState();
}

class _ProfileEditDialogState extends State<_ProfileEditDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _ipCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _socketPortCtrl;
  late final TextEditingController _multicastCtrl;
  late final TextEditingController _websocketPortCtrl;
  late final TextEditingController _websocketUrlCtrl;
  late final TextEditingController _taipIdCtrl;
  late int _methodIndex;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _ipCtrl = TextEditingController(
      text: p?.targetIpAddress ?? DefaultSettings.defaultTargetIpAddress,
    );
    _portCtrl = TextEditingController(
      text: (p?.targetPort ?? DefaultSettings.defaultPort).toString(),
    );
    _socketPortCtrl = TextEditingController(
      text: (p?.socketPort ?? DefaultSettings.defaultPort).toString(),
    );
    _multicastCtrl = TextEditingController(
      text: p?.multicastGroupAddress ?? DefaultSettings.defaultMulticastAddress,
    );
    _websocketPortCtrl = TextEditingController(
      text: (p?.websocketPort ?? DefaultSettings.defaultWebsocketPort)
          .toString(),
    );
    _websocketUrlCtrl = TextEditingController(text: p?.websocketUrl ?? '');
    _taipIdCtrl = TextEditingController(
      text: p?.taipDeviceId ?? DefaultSettings.defaultTaipDeviceId,
    );
    _methodIndex = p?.connectionMethodIndex ?? ConnectionMethodPreset.socket;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _socketPortCtrl.dispose();
    _multicastCtrl.dispose();
    _websocketPortCtrl.dispose();
    _websocketUrlCtrl.dispose();
    _taipIdCtrl.dispose();
    super.dispose();
  }

  int _safePort(TextEditingController ctrl, int fallback) {
    final parsed = int.tryParse(ctrl.text.trim());
    if (parsed != null && parsed >= 1 && parsed <= 65535) return parsed;
    return fallback;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final existing = widget.existing;
    final isSocket = _methodIndex == ConnectionMethodPreset.socket;
    final isWebSocket = _methodIndex == ConnectionMethodPreset.webSocket;
    final isMulticast = _methodIndex == ConnectionMethodPreset.udpMulticast;
    final isTaip = _methodIndex == ConnectionMethodPreset.taipUdp;

    final fallbackIp =
        existing?.targetIpAddress ?? DefaultSettings.defaultTargetIpAddress;
    final fallbackPort = existing?.targetPort ?? DefaultSettings.defaultPort;
    final fallbackSocketPort =
        existing?.socketPort ?? DefaultSettings.defaultPort;
    final fallbackMulticast =
        existing?.multicastGroupAddress ??
        DefaultSettings.defaultMulticastAddress;
    final fallbackWsPort =
        existing?.websocketPort ?? DefaultSettings.defaultWebsocketPort;
    final fallbackTaipId =
        existing?.taipDeviceId ?? DefaultSettings.defaultTaipDeviceId;

    final ipText = _ipCtrl.text.trim();
    final wsUrlText = _websocketUrlCtrl.text.trim();

    final id = existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final profile = ConnectionProfile(
      id: id,
      name: _nameCtrl.text.trim(),
      connectionMethodIndex: _methodIndex,
      targetIpAddress: (!isSocket && !isMulticast && ipText.isNotEmpty)
          ? ipText
          : fallbackIp,
      targetPort: (!isSocket && !isWebSocket)
          ? _safePort(_portCtrl, fallbackPort)
          : fallbackPort,
      multicastGroupAddress: isMulticast
          ? _multicastCtrl.text.trim()
          : fallbackMulticast,
      socketPort: isSocket
          ? _safePort(_socketPortCtrl, fallbackSocketPort)
          : fallbackSocketPort,
      websocketPort: isWebSocket
          ? _safePort(_websocketPortCtrl, fallbackWsPort)
          : fallbackWsPort,
      websocketUrl: isWebSocket
          ? (wsUrlText.isEmpty ? null : wsUrlText)
          : existing?.websocketUrl,
      taipDeviceId: isTaip ? _taipIdCtrl.text.trim() : fallbackTaipId,
    );
    widget.onSave(profile);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isSocket = _methodIndex == ConnectionMethodPreset.socket;
    final isWebSocket = _methodIndex == ConnectionMethodPreset.webSocket;
    final isMulticast = _methodIndex == ConnectionMethodPreset.udpMulticast;
    final isBroadcast = _methodIndex == ConnectionMethodPreset.udpBroadcast;

    return AlertDialog(
      title: Text(widget.existing == null ? 'New Profile' : 'Edit Profile'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Profile Name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _methodIndex,
                decoration: const InputDecoration(
                  labelText: 'Connection Method',
                ),
                items: const [
                  DropdownMenuItem(
                    value: ConnectionMethodPreset.socket,
                    child: Text('Socket (TCP Server)'),
                  ),
                  DropdownMenuItem(
                    value: ConnectionMethodPreset.tcpClient,
                    child: Text('TCP Client'),
                  ),
                  DropdownMenuItem(
                    value: ConnectionMethodPreset.udpClient,
                    child: Text('UDP Unicast'),
                  ),
                  DropdownMenuItem(
                    value: ConnectionMethodPreset.udpMulticast,
                    child: Text('UDP Multicast'),
                  ),
                  DropdownMenuItem(
                    value: ConnectionMethodPreset.udpBroadcast,
                    child: Text('UDP Broadcast'),
                  ),
                  DropdownMenuItem(
                    value: ConnectionMethodPreset.taipUdp,
                    child: Text('TAIP UDP'),
                  ),
                  DropdownMenuItem(
                    value: ConnectionMethodPreset.webSocket,
                    child: Text('WebSocket'),
                  ),
                ],
                onChanged: (v) => setState(() => _methodIndex = v!),
              ),
              const SizedBox(height: 12),
              if (isSocket)
                TextFormField(
                  controller: _socketPortCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Listening Port',
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: validatePort,
                ),
              if (isMulticast)
                TextFormField(
                  controller: _multicastCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Multicast Group',
                  ),
                  validator: validateMulticastAddress,
                ),
              if (isWebSocket)
                TextFormField(
                  controller: _websocketUrlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'WebSocket URL (optional)',
                    hintText: 'ws://192.168.1.100:8080',
                  ),
                  validator: validateWebSocketUrl,
                ),
              if (!isSocket) ...[
                if (!isMulticast) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _ipCtrl,
                    decoration: InputDecoration(
                      labelText: isWebSocket
                          ? 'Fallback Host'
                          : 'Target IP Address',
                    ),
                    validator: isBroadcast
                        ? validateIpv4Address
                        : isWebSocket
                        ? (v) => validateHostOrIp(
                            v,
                            allowEmpty: _websocketUrlCtrl.text
                                .trim()
                                .isNotEmpty,
                          )
                        : validateIpAddress,
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: isWebSocket ? _websocketPortCtrl : _portCtrl,
                  decoration: InputDecoration(
                    labelText: isWebSocket ? 'WebSocket Port' : 'Target Port',
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: validatePort,
                ),
              ],
              if (_methodIndex == ConnectionMethodPreset.taipUdp) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _taipIdCtrl,
                  decoration: const InputDecoration(
                    labelText: 'TAIP Device ID',
                  ),
                  validator: validateTaipDeviceId,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
