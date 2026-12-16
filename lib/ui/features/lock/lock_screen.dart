import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/password_hasher.dart';
import '../../../data/providers/location_provider.dart';
import '../../../data/providers/session_provider.dart';
import '../../app.dart';

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _controller = TextEditingController();
  bool _obscure = true;
  bool _isVerifying = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _safeDestination(BuildContext context) {
    final raw = GoRouterState.of(context).uri.queryParameters['from'];
    if (raw != null && protectedRoutes.contains(raw)) {
      return raw;
    }
    return '/settings';
  }

  void _cancel() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  Future<void> _submit() async {
    if (_isVerifying) return;

    final input = _controller.text;
    if (input.isEmpty) {
      setState(() => _errorText = 'Enter the password');
      return;
    }

    final destination = _safeDestination(context);
    final storedHash = ref.read(appSettingsProvider).passwordHash;
    if (storedHash == null || storedHash.isEmpty) {
      ref.read(sessionUnlockedProvider.notifier).unlock();
      context.go(destination);
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorText = null;
    });

    try {
      final verified = await verifyPasswordAsync(input, storedHash);
      if (!mounted) return;

      if (verified) {
        HapticFeedback.lightImpact();
        if (needsRehash(storedHash)) {
          // Upgrade a legacy or lower-cost hash now that the password is known.
          final upgraded = await hashPasswordAsync(input);
          if (!mounted) return;
          await ref
              .read(appSettingsProvider.notifier)
              .updateSingle(
                (settings) => settings.copyWith(passwordHash: upgraded),
              );
        }
        if (!mounted) return;
        ref.read(sessionUnlockedProvider.notifier).unlock();
        context.go(destination);
      } else {
        HapticFeedback.heavyImpact();
        setState(() {
          _errorText = 'Incorrect password';
          _controller.clear();
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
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
                  enabled: !_isVerifying,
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
                    onPressed: _isVerifying ? null : _submit,
                    child: _isVerifying
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Unlock'),
                  ),
                ),
                TextButton(
                  onPressed: _isVerifying ? null : _cancel,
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
