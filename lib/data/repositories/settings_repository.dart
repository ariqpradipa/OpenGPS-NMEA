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

  /// Persists [settings] as a single document.
  ///
  /// Throws [StateError] when the platform reports a failed write, so callers
  /// can surface it instead of silently losing the change.
  Future<void> saveSettings(AppSettings settings) async {
    final encoded = jsonEncode(SettingsCodec.encode(settings));
    final written = await _prefs.setString(settingsKey, encoded);
    if (!written) {
      throw StateError('Could not persist settings');
    }
    _settings = settings;
  }

  // ── Connection profiles ───────────────────────────────────────────────────

  List<ConnectionProfile> get connectionProfiles {
    final raw = _prefs.getString(SettingsKeys.connectionProfiles);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ConnectionProfile.fromJson)
          .toList(growable: false);
    } catch (e) {
      debugPrint('[SettingsRepository] Failed to decode profiles: $e');
      return const [];
    }
  }

  Future<void> saveConnectionProfiles(List<ConnectionProfile> profiles) async {
    final encoded = jsonEncode(profiles.map((p) => p.toJson()).toList());
    final written = await _prefs.setString(
      SettingsKeys.connectionProfiles,
      encoded,
    );
    if (!written) {
      throw StateError('Could not persist connection profiles');
    }
  }

  // ── Reset ─────────────────────────────────────────────────────────────────

  /// Restores every setting to its default and removes saved profiles.
  Future<void> reset() async {
    await saveSettings(AppSettings.defaults());
    await saveConnectionProfiles(const []);
  }

  /// Removes all persisted state, including the legacy keys.
  Future<void> clearAll() async {
    await _prefs.clear();
    _settings = AppSettings.defaults();
  }

  // ── Internals ─────────────────────────────────────────────────────────────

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
      _settings = AppSettings.defaults();
      return;
    }

    // No document yet: import the per-key layout from earlier versions.
    final legacy = _readLegacyValues();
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
      await _prefs.remove(key);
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
