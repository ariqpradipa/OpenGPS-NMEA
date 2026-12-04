import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the current app session has been unlocked with the settings
/// password.
///
/// This is deliberately in-memory only: backgrounding the app relocks it, and
/// nothing about the unlock survives a restart.
class SessionNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void unlock() => state = true;

  void lock() => state = false;
}

final sessionUnlockedProvider = NotifierProvider<SessionNotifier, bool>(
  SessionNotifier.new,
);
