/// Versioned, validated backup and restore for the listener's local data.
///
/// A backup contains playlists, favorites, listening history, listening
/// statistics and selected preferences. Credentials, tokens, local file
/// references, queued playback and transient update state are deliberately
/// outside the allow-list and are never read into or written from a backup.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../theme/palettes.dart' show kAllPalettes;
import '../theme/theme_controller.dart'
    show BrightnessMode, kPlayerLayoutIds;
import '../update/update_constants.dart' show kSonelixVersion;
import 'favorites_store.dart';
import 'listening_history.dart';
import 'playlists_store.dart';

/// The declared backup container. It keeps old history-only backups separate
/// from complete backups that include playlists, favorites and settings.
const String kAppBackupFormat = 'sonelix-backup';

/// The complete-backup schema understood by this build.
const int kAppBackupSchemaVersion = 1;

/// Keys for the backup format's supported preference subset. Anything not
/// named here is excluded from export and left untouched by restore.
abstract final class AppBackupKeys {
  static const String themeName = 'theme_name';
  static const String brightnessMode = 'brightness_mode';

  static const String appearanceTranslucency = 'appearance_translucency';
  static const String appearanceReduceMotion = 'appearance_reduce_motion';
  static const String appearanceAnimatedArtwork =
      'appearance_animated_artwork';
  static const String appearanceAmoled = 'appearance_amoled';
  static const String appearanceHighContrast = 'appearance_high_contrast';
  static const String appearanceAccentSeed = 'appearance_accent_seed';
  static const String appearancePlayerLayout = 'appearance_player_layout';

  static const String audioSpeed = 'audio_speed_v1';
  static const String audioNormalization = 'audio_normalization_v1';
  static const String audioEqEnabled = 'audio_eq_enabled_v1';
  static const String audioEqPreset = 'audio_eq_preset_v1';
  static const String audioEqBandPrefix = 'audio_eq_band_';

  static const String updateAutoCheck = 'sonelix_update_auto_check';
  static const String updateWifiOnly = 'sonelix_update_wifi_only';
  static const String updatePrerelease = 'sonelix_update_prerelease';

  static const Set<String> booleanKeys = {
    appearanceTranslucency,
    appearanceReduceMotion,
    appearanceAnimatedArtwork,
    appearanceAmoled,
    appearanceHighContrast,
    audioNormalization,
    audioEqEnabled,
    updateAutoCheck,
    updateWifiOnly,
    updatePrerelease,
  };

  static const Set<String> fixedKeys = {
    themeName,
    brightnessMode,
    appearanceAccentSeed,
    appearancePlayerLayout,
    audioSpeed,
    audioEqPreset,
    appearanceTranslucency,
    appearanceReduceMotion,
    appearanceAnimatedArtwork,
    appearanceAmoled,
    appearanceHighContrast,
    audioNormalization,
    audioEqEnabled,
    updateAutoCheck,
    updateWifiOnly,
    updatePrerelease,
  };

  static const Set<String> equalizerPresets = {
    'flat',
    'bass',
    'vocal',
    'bright',
    'custom',
  };

  static const int maxEqualizerBands = 31;
}

/// The reason a backup was rejected. UI code maps these codes to localized
/// text; the optional [detail] is for tests and diagnostics, not a user
/// message.
enum AppBackupErrorCode {
  invalidJson,
  notAppBackup,
  unsupportedSchemaVersion,
  malformedBackup,
  invalidSettings,
}

class AppBackupException implements Exception {
  const AppBackupException(this.code, [this.detail]);

  final AppBackupErrorCode code;
  final String? detail;

  @override
  String toString() =>
      detail == null ? 'AppBackupException(${code.name})' : '$code: $detail';
}

Never _malformed(String detail) =>
    throw AppBackupException(AppBackupErrorCode.malformedBackup, detail);

Never _invalidSettings(String detail) =>
    throw AppBackupException(AppBackupErrorCode.invalidSettings, detail);

/// A parsed, normalized backup ready to be restored.
class AppBackup {
  const AppBackup({
    required this.legacyHistoryOnly,
    required this.schemaVersion,
    required this.exportedAtMs,
    required this.appVersion,
    required this.playlists,
    required this.favorites,
    required this.history,
    required this.stats,
    required this.settings,
  });

  /// Older builds can export listening history and stats only. Restoring one
  /// of those files updates history and stats without touching other data.
  final bool legacyHistoryOnly;
  final int schemaVersion;
  final int? exportedAtMs;
  final String? appVersion;
  final List<Map<String, dynamic>> playlists;
  final List<Map<String, dynamic>> favorites;
  final List<Map<String, dynamic>> history;
  final Map<String, dynamic> stats;
  final Map<String, Object> settings;

  Map<String, dynamic> toDataJson() => {
    'playlists': playlists,
    'favorites': favorites,
    'history': history,
    'stats': stats,
    'settings': settings,
  };
}

/// Creates and validates complete Sonelix backups from [SharedPreferences].
abstract final class AppBackupService {
  static Map<String, dynamic> export(
    SharedPreferences prefs, {
    DateTime? now,
  }) {
    final payload = <String, dynamic>{
      'format': kAppBackupFormat,
      'schemaVersion': kAppBackupSchemaVersion,
      'app': 'Sonelix',
      'appVersion': kSonelixVersion,
      'exportedAtMs': (now ?? DateTime.now()).millisecondsSinceEpoch,
      'data': {
        'playlists': PlaylistsStore(prefs).exportJson(),
        'favorites': FavoritesStore(prefs).exportJson(),
        'history': ListeningHistoryStore(prefs).load().map((e) => e.toJson()).toList(),
        'stats': ListeningHistoryStore(prefs).loadStats(),
        'settings': _exportSettings(prefs),
      },
    };
    // Validate before handing the file to the user. Parsing also normalizes
    // the data maps, so exported bytes and parsed counts cannot disagree.
    parse(payload);
    return payload;
  }

  static String encode(SharedPreferences prefs, {DateTime? now}) =>
      const JsonEncoder.withIndent('  ').convert(export(prefs, now: now));

  static AppBackup parseJson(String text) {
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      throw AppBackupException(
        AppBackupErrorCode.invalidJson,
        error.message,
      );
    }
    return parse(decoded);
  }

  static AppBackup parse(Object? decoded) {
    final root = _objectKeyedMap(decoded, 'backup');

    // A complete backup must declare its format. Accepting any object with a
    // schema-like key would make corrupted or unrelated files look valid.
    final format = root['format'];
    if (format == null) {
      if (root['version'] == 1 &&
          (root.containsKey('history') || root.containsKey('stats'))) {
        return _parseLegacyHistoryBackup(root);
      }
      throw const AppBackupException(
        AppBackupErrorCode.notAppBackup,
        'format is missing',
      );
    }
    if (format != kAppBackupFormat) {
      throw AppBackupException(
        AppBackupErrorCode.notAppBackup,
        'unsupported format: $format',
      );
    }

    final version = root['schemaVersion'];
    if (version is! int) _malformed('schemaVersion must be an integer');
    if (version < 1) _malformed('schemaVersion must be positive');
    if (version > kAppBackupSchemaVersion) {
      throw AppBackupException(
        AppBackupErrorCode.unsupportedSchemaVersion,
        'backup schema $version is newer than supported version $kAppBackupSchemaVersion',
      );
    }

    if (root.containsKey('appVersion') && root['appVersion'] is! String) {
      _malformed('appVersion must be a string');
    }
    final exportedAtMs = root['exportedAtMs'];
    if (exportedAtMs != null &&
        (exportedAtMs is! int || exportedAtMs < 0)) {
      _malformed('exportedAtMs must be a non-negative integer');
    }
    final data = _objectKeyedMap(root['data'], 'data');
    final playlists = _parsePlaylists(data['playlists'], 'data.playlists');
    final favorites = _parseEntryList(data['favorites'], 'data.favorites');
    final history = _parseEntryList(data['history'], 'data.history');
    final stats = _parseStats(data['stats']);
    final settingsRaw = _objectKeyedMap(data['settings'], 'data.settings');
    final settings = _parseSettings(settingsRaw);

    return AppBackup(
      legacyHistoryOnly: false,
      schemaVersion: version,
      exportedAtMs: exportedAtMs as int?,
      appVersion: root['appVersion'] as String?,
      playlists: playlists,
      favorites: favorites,
      history: history,
      stats: stats,
      settings: settings,
    );
  }

  /// Restore a parsed backup. Validation happens in [parse] before any
  /// preference is changed, so a rejected file cannot alter app data.
  static Future<void> restore(
    SharedPreferences prefs,
    AppBackup backup,
  ) async {
    if (backup.legacyHistoryOnly) {
      await prefs.setString(
        ListeningHistoryStore.key,
        jsonEncode(backup.history),
      );
      await prefs.setString(
        ListeningHistoryStore.statsKey,
        jsonEncode(backup.stats),
      );
      return;
    }

    await prefs.setString(
      PlaylistsStore.key,
      jsonEncode(backup.playlists),
    );
    await prefs.setString(
      FavoritesStore.key,
      jsonEncode(backup.favorites),
    );
    await prefs.setString(
      ListeningHistoryStore.key,
      jsonEncode(backup.history),
    );
    await prefs.setString(
      ListeningHistoryStore.statsKey,
      jsonEncode(backup.stats),
    );

    // Removing every managed preference first makes the restore complete:
    // settings absent from the backup return to their defaults instead of
    // leaking values from the device being restored.
    for (final key in prefs.getKeys().toList()) {
      if (_isKnownSettingKey(key)) await prefs.remove(key);
    }
    for (final entry in backup.settings.entries) {
      final value = entry.value;
      if (value is bool) {
        await prefs.setBool(entry.key, value);
      } else if (value is int) {
        await prefs.setInt(entry.key, value);
      } else if (value is double) {
        await prefs.setDouble(entry.key, value);
      } else if (value is String) {
        await prefs.setString(entry.key, value);
      } else {
        _invalidSettings('normalized setting ${entry.key} has no writer');
      }
    }
  }

  static AppBackup _parseLegacyHistoryBackup(Map<String, Object?> root) {
    final exportedAtMs = root['exportedAtMs'];
    if (exportedAtMs != null &&
        (exportedAtMs is! int || exportedAtMs < 0)) {
      _malformed('exportedAtMs must be a non-negative integer');
    }
    final history = _parseEntryList(
      root['history'],
      'legacy history',
    );
    final stats = root['stats'] == null
        ? <String, dynamic>{}
        : _parseStats(root['stats']);
    return AppBackup(
      legacyHistoryOnly: true,
      schemaVersion: 0,
      exportedAtMs: exportedAtMs as int?,
      appVersion: null,
      playlists: const [],
      favorites: const [],
      history: history,
      stats: stats,
      settings: const {},
    );
  }

  static Map<String, Object?> _objectKeyedMap(Object? value, String path) {
    if (value is! Map) _malformed('$path must be an object');
    final result = <String, Object?>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) _malformed('$path keys must be strings');
      result[key] = entry.value;
    }
    return result;
  }

  static List<Map<String, dynamic>> _parsePlaylists(
    Object? value,
    String path,
  ) {
    if (value is! List) _malformed('$path must be a list');
    final result = <Map<String, dynamic>>[];
    final ids = <String>{};
    for (var index = 0; index < value.length; index++) {
      final item = _objectKeyedMap(value[index], '$path[$index]');
      final id = item['id'];
      if (id is! String || id.isEmpty) {
        _malformed('$path[$index].id must be a non-empty string');
      }
      if (!ids.add(id)) _malformed('$path[$index].id is duplicated');
      final name = item['name'];
      if (name is! String || name.trim().isEmpty) {
        _malformed('$path[$index].name must be a non-empty string');
      }
      final tracks = _parseEntryList(
        item['tracks'],
        '$path[$index].tracks',
      );
      result.add({'id': id, 'name': name, 'tracks': tracks});
    }
    return result;
  }

  static List<Map<String, dynamic>> _parseEntryList(
    Object? value,
    String path,
  ) {
    if (value is! List) _malformed('$path must be a list');
    final result = <Map<String, dynamic>>[];
    final ids = <String>{};
    for (var index = 0; index < value.length; index++) {
      final item = _objectKeyedMap(value[index], '$path[$index]');
      final id = item['id'];
      if (id is! String || id.isEmpty) _malformed('$path[$index].id must be a non-empty string');
      if (!ids.add(id)) _malformed('$path[$index].id is duplicated');
      final title = item['title'];
      if (title is! String) _malformed('$path[$index].title must be a string');
      final subtitle = item['subtitle'];
      if (subtitle != null && subtitle is! String) {
        _malformed('$path[$index].subtitle must be a string');
      }
      final artworkUrl = item['artworkUrl'];
      if (artworkUrl != null && artworkUrl is! String) {
        _malformed('$path[$index].artworkUrl must be a string');
      }
      final source = item['source'] ?? 'remote';
      if (source is! String || (source != 'remote' && source != 'local')) {
        _malformed('$path[$index].source must be remote or local');
      }
      final playedAtMs = item['playedAtMs'];
      if (playedAtMs is! int || playedAtMs < 0) {
        _malformed('$path[$index].playedAtMs must be a non-negative integer');
      }
      result.add({
        'id': id,
        'title': title,
        'subtitle': subtitle ?? '',
        'artworkUrl': artworkUrl,
        'source': source,
        'playedAtMs': playedAtMs,
      });
    }
    if (path == 'data.history' && result.length > ListeningHistoryStore.maxItems) {
      _malformed('data.history contains more than the supported limit');
    }
    return result;
  }

  static Map<String, dynamic> _parseStats(Object? value) {
    final raw = _objectKeyedMap(value, 'stats');
    const allowed = {
      'totalPlays',
      'totalDurationMs',
      'byDay',
      'byTrack',
      'durationByDay',
    };
    for (final key in raw.keys) {
      if (!allowed.contains(key)) _malformed('stats contains unsupported key: $key');
    }

    final result = <String, dynamic>{};
    if (raw.containsKey('totalPlays')) {
      result['totalPlays'] = _nonNegativeInt(raw['totalPlays'], 'stats.totalPlays');
    }
    if (raw.containsKey('totalDurationMs')) {
      result['totalDurationMs'] = _nonNegativeInt(
        raw['totalDurationMs'],
        'stats.totalDurationMs',
      );
    }
    if (raw.containsKey('byDay')) {
      result['byDay'] = _dayMap(raw['byDay'], 'stats.byDay', 120);
    }
    if (raw.containsKey('byTrack')) {
      result['byTrack'] = _trackMap(raw['byTrack'], 'stats.byTrack', 500);
    }
    if (raw.containsKey('durationByDay')) {
      result['durationByDay'] = _dayMap(
        raw['durationByDay'],
        'stats.durationByDay',
        120,
      );
    }
    return result;
  }

  static int _nonNegativeInt(Object? value, String path) {
    if (value is! int || value < 0) _malformed('$path must be a non-negative integer');
    return value;
  }

  static Map<String, int> _dayMap(Object? value, String path, int maxEntries) {
    final raw = _objectKeyedMap(value, path);
    if (raw.length > maxEntries) _malformed('$path contains more than $maxEntries days');
    final result = <String, int>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key)) {
        _malformed('$path contains an invalid date key');
      }
      result[key] = _nonNegativeInt(entry.value, '$path[$key]');
    }
    return result;
  }

  static Map<String, int> _trackMap(Object? value, String path, int maxEntries) {
    final raw = _objectKeyedMap(value, path);
    if (raw.length > maxEntries) _malformed('$path contains more than $maxEntries tracks');
    final result = <String, int>{};
    for (final entry in raw.entries) {
      if (entry.key.isEmpty) _malformed('$path contains an empty track id');
      result[entry.key] = _nonNegativeInt(entry.value, '$path[${entry.key}]');
    }
    return result;
  }

  static Map<String, Object> _parseSettings(Map<String, Object?> raw) {
    final result = <String, Object>{};
    for (final key in raw.keys.toList()..sort()) {
      if (!_isKnownSettingKey(key)) {
        _invalidSettings('unsupported setting key: $key');
      }
      final value = _normalizeSetting(key, raw[key]);
      if (value == null) _invalidSettings('invalid value for setting: $key');
      result[key] = value;
    }
    return result;
  }

  static Map<String, Object> _exportSettings(SharedPreferences prefs) {
    final result = <String, Object>{};
    final keys = prefs.getKeys().where(_isKnownSettingKey).toList()..sort();
    for (final key in keys) {
      // Corrupted or stale preference values are omitted instead of making a
      // perfectly usable backup impossible to create.
      final value = _normalizeSetting(key, prefs.get(key));
      if (value != null) result[key] = value;
    }
    return result;
  }

  static bool _isKnownSettingKey(String key) {
    if (AppBackupKeys.fixedKeys.contains(key)) return true;
    if (!key.startsWith(AppBackupKeys.audioEqBandPrefix)) return false;
    final digits = key.substring(AppBackupKeys.audioEqBandPrefix.length);
    final index = int.tryParse(digits);
    return index != null &&
        index >= 0 &&
        index <= AppBackupKeys.maxEqualizerBands &&
        index.toString() == digits;
  }

  static Object? _normalizeSetting(String key, Object? value) {
    if (AppBackupKeys.booleanKeys.contains(key)) {
      return value is bool ? value : null;
    }
    switch (key) {
      case AppBackupKeys.themeName:
        return value is String &&
                kAllPalettes.any((palette) => palette.name == value)
            ? value
            : null;
      case AppBackupKeys.brightnessMode:
        return value is int &&
                value >= 0 &&
                value < BrightnessMode.values.length
            ? value
            : null;
      case AppBackupKeys.appearancePlayerLayout:
        return value is String && kPlayerLayoutIds.contains(value)
            ? value
            : null;
      case AppBackupKeys.appearanceAccentSeed:
        return value is int && value >= 0 && value <= 0xFFFFFFFF
            ? value
            : null;
      case AppBackupKeys.audioSpeed:
        return value is num &&
                value.isFinite &&
                value >= 0.5 &&
                value <= 2.0
            ? value.toDouble()
            : null;
      case AppBackupKeys.audioEqPreset:
        return value is String &&
                AppBackupKeys.equalizerPresets.contains(value)
            ? value
            : null;
    }
    if (key.startsWith(AppBackupKeys.audioEqBandPrefix)) {
      final digits = key.substring(AppBackupKeys.audioEqBandPrefix.length);
      final index = int.tryParse(digits);
      if (index == null ||
          index < 0 ||
          index > AppBackupKeys.maxEqualizerBands ||
          index.toString() != digits) {
        return null;
      }
      return value is num &&
              value.isFinite &&
              value >= -15 &&
              value <= 15
          ? value.toDouble()
          : null;
    }
    return null;
  }
}