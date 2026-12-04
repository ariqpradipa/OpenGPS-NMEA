import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/password_hasher.dart';
import '../../../data/providers/location_provider.dart';
import '../../../data/providers/session_provider.dart';

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _controller = TextEditingController();
  bool _obscure = true;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final input = _controller.text;
    if (input.isEmpty) {
      setState(() => _errorText = 'Enter the password');
      return;
    }

    final destination =
        GoRouterState.of(context).uri.queryParameters['from'] ?? '/settings';
    final storedHash = ref.read(appSettingsProvider).passwordHash;
    if (storedHash == null) {
      ref.read(sessionUnlockedProvider.notifier).unlock();
      context.go(destination);
      return;
    }

    if (verifyPassword(input, storedHash)) {
      HapticFeedback.lightImpact();
      if (needsRehash(storedHash)) {
        // Upgrade a legacy or lower-cost hash now that the password is known.
        await ref
            .read(appSettingsProvider.notifier)
            .updateSingle(
              (settings) =>
                  settings.copyWith(passwordHash: hashPassword(input)),
            );
      }
      ref.read(sessionUnlockedProvider.notifier).unlock();
      if (mounted) context.go(destination);
    } else {
      HapticFeedback.heavyImpact();
      setState(() {
        _errorText = 'Incorrect password';
        _controller.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 56, color: Colors.grey),
                const SizedBox(height: 24),
                const Text(
                  'Settings Locked',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Enter the password to access settings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _controller,
                  obscureText: _obscure,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    errorText: _errorText,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscure ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    child: const Text('Unlock'),
                  ),
                ),
                TextButton(
                  onPressed: () => context.pop(),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
