import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/connection_profile.dart';
import 'settings_codec.dart';

/// SharedPreferences-backed persistence.
///
/// All settings live in a single versioned JSON document, so one user action
/// produces at most one write and every save is atomic with respect to the
/// file. Documents written by the previous per-key layout are migrated on
/// first launch.
class SettingsRepository {
  SettingsRepository._(this._prefs, this._settings);

  final SharedPreferences _prefs;
  AppSettings _settings;
  bool _recoveredFromCorruption = false;
  Future<void> _writeChain = Future<void>.value();

  /// Key holding the whole settings document.
  static const String settingsKey = 'settings';

  static Future<SettingsRepository> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    return forTesting(prefs);
  }

  /// Builds a repository over an already-created [SharedPreferences] instance.
  @visibleForTesting
  static Future<SettingsRepository> forTesting(SharedPreferences prefs) async {
    final repository = SettingsRepository._(prefs, AppSettings.defaults());
    await repository._loadOrMigrate();
    return repository;
  }

  /// The settings currently persisted (or migrated) in this repository.
  AppSettings get settings => _settings;

  /// Whether stored settings JSON was unreadable and fell back to defaults.
  bool get recoveredFromCorruption => _recoveredFromCorruption;

  /// Persists [settings] as a single document.
  ///
  /// Writes are serialised so out-of-order async completions cannot overwrite
  /// newer values in storage or in [_settings]. Throws [StateError] when the
  /// platform reports a failed write.
  Future<void> saveSettings(AppSettings settings) {
    final sanitized = settings.sanitized();
    return _enqueueWrite(() async {
      final encoded = jsonEncode(SettingsCodec.encode(sanitized));
      final written = await _prefs.setString(settingsKey, encoded);
      if (!written) {
        throw StateError('Could not persist settings');
      }
      _settings = sanitized;
      _recoveredFromCorruption = false;
    });
  }

  // ── Connection profiles ───────────────────────────────────────────────────

  List<ConnectionProfile> get connectionProfiles {
    final raw = _prefs.getString(SettingsKeys.connectionProfiles);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final profiles = <ConnectionProfile>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        try {
          profiles.add(
            ConnectionProfile.fromJson(Map<String, dynamic>.from(entry)),
          );
        } catch (e) {
          debugPrint('[SettingsRepository] Skipping malformed profile: $e');
        }
      }
      return List<ConnectionProfile>.unmodifiable(profiles);
    } catch (e) {
      debugPrint('[SettingsRepository] Failed to decode profiles: $e');
      return const [];
    }
  }

  Future<void> saveConnectionProfiles(List<ConnectionProfile> profiles) {
    final snapshot = List<ConnectionProfile>.unmodifiable(profiles);
    return _enqueueWrite(() async {
      final encoded = jsonEncode(snapshot.map((p) => p.toJson()).toList());
      final written = await _prefs.setString(
        SettingsKeys.connectionProfiles,
        encoded,
      );
      if (!written) {
        throw StateError('Could not persist connection profiles');
      }
    });
  }

  // ── Reset ─────────────────────────────────────────────────────────────────

  /// Restores every setting to its default and removes saved profiles.
  Future<void> reset() async {
    await saveSettings(AppSettings.defaults());
    await saveConnectionProfiles(const []);
  }

  /// Removes all persisted state, including the legacy keys.
  Future<void> clearAll() {
    return _enqueueWrite(() async {
      await _prefs.clear();
      _settings = AppSettings.defaults();
      _recoveredFromCorruption = false;
    });
  }

  // ── Internals ─────────────────────────────────────────────────────────────

  Future<void> _enqueueWrite(Future<void> Function() task) {
    final completer = Completer<void>();
    _writeChain = _writeChain.catchError((Object _) {}).then((_) async {
      try {
        await task();
        completer.complete();
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> _loadOrMigrate() async {
    final raw = _prefs.getString(settingsKey);
    if (raw != null) {
      final decoded = _decodeDocument(raw);
      if (decoded != null) {
        _settings = SettingsCodec.decode(decoded);
        return;
      }
      debugPrint(
        '[SettingsRepository] Stored settings were unreadable; '
        'falling back to defaults',
      );
      _recoveredFromCorruption = true;
      _settings = AppSettings.defaults();
      return;
    }

    // No document yet: import the per-key layout from earlier versions if any
    // legacy keys exist.
    final legacy = _readLegacyValues();
    if (legacy.isEmpty) {
      _settings = AppSettings.defaults();
      return;
    }

    _settings = SettingsCodec.decode(legacy);
    try {
      await saveSettings(_settings);
      await _removeLegacyKeys();
    } catch (e) {
      debugPrint('[SettingsRepository] Legacy migration failed: $e');
    }
  }

  Map<String, dynamic> _readLegacyValues() {
    final values = <String, dynamic>{};
    for (final key in SettingsKeys.all) {
      if (key == SettingsKeys.connectionProfiles) continue;
      final value = _prefs.get(key);
      if (value != null) values[key] = value;
    }
    return values;
  }

  Future<void> _removeLegacyKeys() async {
    for (final key in SettingsKeys.all) {
      if (key == settingsKey || key == SettingsKeys.connectionProfiles) {
        continue;
      }
      if (_prefs.containsKey(key)) {
        await _prefs.remove(key);
      }
    }
  }

  static Map<String, dynamic>? _decodeDocument(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return decoded.cast<String, dynamic>();
    } catch (e) {
      debugPrint('[SettingsRepository] Failed to decode settings: $e');
    }
    return null;
  }
}
