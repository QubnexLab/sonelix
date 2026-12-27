import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/data/app_backup.dart';
import 'package:ytm_mobile/src/data/favorites_store.dart';
import 'package:ytm_mobile/src/data/listening_history.dart';
import 'package:ytm_mobile/src/data/playlists_store.dart';
import 'package:ytm_mobile/src/update/update_constants.dart';

ListeningHistoryEntry _entry(String id, String title) => ListeningHistoryEntry(
      id: id,
      title: title,
      subtitle: 'Artist',
      source: 'remote',
      playedAtMs: DateTime.utc(2026, 12, 27).millisecondsSinceEpoch,
    );

Future<SharedPreferences> _prefsWithEverything() async {
  SharedPreferences.setMockInitialValues({
    'theme_name': 'Rose Aurora',
    'brightness_mode': 1,
    'appearance_translucency': false,
    'appearance_reduce_motion': true,
    'appearance_animated_artwork': false,
    'appearance_amoled': true,
    'appearance_high_contrast': false,
    'appearance_accent_seed': 0xFF1E88E5,
    'appearance_player_layout': 'immersive',
    'audio_speed_v1': 1.25,
    'audio_normalization_v1': true,
    'audio_eq_enabled_v1': true,
    'audio_eq_preset_v1': 'custom',
    'audio_eq_band_0': -2.5,
    'audio_eq_band_1': 3.0,
    'sonelix_update_auto_check': false,
    'sonelix_update_wifi_only': true,
    'sonelix_update_prerelease': true,
    // Values that must never enter a backup.
    'youtube_cookie': 'secret-cookie',
    'google_access_token': 'secret-google-token',
    'spotify_refresh_token': 'secret-spotify-token',
    'local_music_v1': <String>['secret-local-uri'],
    'playback_queue_v1': 'secret-queue',
    'submitted_searches_v1': <String>['secret search'],
    'sonelix_update_last_check_ms': 123456,
    'update_verified_apk_path': '/tmp/secret.apk',
    'update_verified_apk_version': 'secret-version',
    'update_verified_apk_sha256': 'secret-digest',
  });
  final prefs = await SharedPreferences.getInstance();
  final playlists = PlaylistsStore(prefs);
  await playlists.create('Road trip');
  final playlist = playlists.load().single;
  await playlists.addTrack(playlist.id, _entry('track-1', 'Track one'));
  await playlists.addTrack(playlist.id, _entry('track-2', 'Track two'));
  await FavoritesStore(prefs).toggle(_entry('track-1', 'Track one'));
  final history = ListeningHistoryStore(prefs);
  await history.record(_entry('track-1', 'Track one'));
  await history.record(_entry('track-2', 'Track two'));
  await history.addListeningDurationMs(
    90000,
    at: DateTime.utc(2026, 12, 27),
  );
  return prefs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('full backup round trips every supported data type and excludes secrets', () async {
    final prefs = await _prefsWithEverything();
    final json = AppBackupService.encode(
      prefs,
      now: DateTime.utc(2026, 12, 27, 10, 30),
    );

    expect(json, isNot(contains('secret-cookie')));
    expect(json, isNot(contains('secret-google-token')));
    expect(json, isNot(contains('secret-spotify-token')));
    expect(json, isNot(contains('secret-local-uri')));
    expect(json, isNot(contains('secret-queue')));
    expect(json, isNot(contains('secret search')));
    expect(json, isNot(contains('secret.apk')));
    expect(json, isNot(contains('secret-digest')));
    expect(json, isNot(contains('youtube_cookie')));
    expect(json, isNot(contains('google_access_token')));
    expect(json, isNot(contains('local_music_v1')));
    expect(json, isNot(contains('playback_queue_v1')));
    expect(json, isNot(contains('submitted_searches_v1')));

    final backup = AppBackupService.parseJson(json);
    expect(backup.legacyHistoryOnly, isFalse);
    expect(backup.schemaVersion, kAppBackupSchemaVersion);
    expect(backup.exportedAtMs, DateTime.utc(2026, 12, 27, 10, 30).millisecondsSinceEpoch);
    expect(backup.appVersion, kSonelixVersion);
    expect(backup.playlists.single['name'], 'Road trip');
    expect(backup.playlists.single['tracks'], hasLength(2));
    expect(backup.favorites.single['id'], 'track-1');
    // The store keeps the newest play first.
    expect(backup.history.map((entry) => entry['id']), ['track-2', 'track-1']);
    expect(backup.stats['totalPlays'], 2);
    expect(backup.stats['totalDurationMs'], 90000);
    expect(backup.settings['theme_name'], 'Rose Aurora');
    expect(backup.settings['brightness_mode'], 1);
    expect(backup.settings['appearance_translucency'], isFalse);
    expect(backup.settings['appearance_accent_seed'], 0xFF1E88E5);
    expect(backup.settings['appearance_player_layout'], 'immersive');
    expect(backup.settings['audio_speed_v1'], 1.25);
    expect(backup.settings['audio_eq_preset_v1'], 'custom');
    expect(backup.settings['audio_eq_band_0'], -2.5);
    expect(backup.settings['audio_eq_band_1'], 3.0);
    expect(backup.settings['sonelix_update_prerelease'], isTrue);

    SharedPreferences.setMockInitialValues({
      'theme_name': 'Ocean Blue',
      'brightness_mode': 2,
      'appearance_amoled': false,
      'appearance_player_layout': 'signature',
      'audio_speed_v1': 1.0,
      'audio_eq_band_9': 4.5,
      'sonelix_update_auto_check': true,
      'youtube_cookie': 'new-cookie',
      'local_music_v1': <String>['new-local-uri'],
      'playback_queue_v1': 'new-queue',
      'submitted_searches_v1': <String>['new search'],
      'sonelix_update_last_check_ms': 999,
    });
    final restored = await SharedPreferences.getInstance();
    await AppBackupService.restore(restored, backup);

    expect(PlaylistsStore(restored).load().single.tracks, hasLength(2));
    expect(FavoritesStore(restored).contains('track-1'), isTrue);
    expect(ListeningHistoryStore(restored).load().length, 2);
    expect(ListeningHistoryStore(restored).loadStats()['totalDurationMs'], 90000);
    expect(restored.getString('theme_name'), 'Rose Aurora');
    expect(restored.getInt('brightness_mode'), 1);
    expect(restored.getBool('appearance_amoled'), isTrue);
    expect(restored.getString('appearance_player_layout'), 'immersive');
    expect(restored.getDouble('audio_speed_v1'), 1.25);
    expect(restored.getDouble('audio_eq_band_0'), -2.5);
    expect(restored.getDouble('audio_eq_band_1'), 3.0);
    expect(restored.getDouble('audio_eq_band_9'), isNull);
    expect(restored.getBool('sonelix_update_auto_check'), isFalse);
    expect(restored.getBool('sonelix_update_wifi_only'), isTrue);
    expect(restored.getBool('sonelix_update_prerelease'), isTrue);

    // Credentials and transient local state are outside the backup schema,
    // so restoring one backup leaves them untouched.
    expect(restored.getString('youtube_cookie'), 'new-cookie');
    expect(restored.getStringList('local_music_v1'), ['new-local-uri']);
    expect(restored.getString('playback_queue_v1'), 'new-queue');
    expect(restored.getStringList('submitted_searches_v1'), ['new search']);
    expect(restored.getInt('sonelix_update_last_check_ms'), 999);
    expect(restored.getString('update_verified_apk_path'), isNull);
    expect(restored.getString('update_verified_apk_version'), isNull);
    expect(restored.getString('update_verified_apk_sha256'), isNull);
  });

  test('legacy history-only backup leaves other data unchanged', () async {
    SharedPreferences.setMockInitialValues({});
    final source = await SharedPreferences.getInstance();
    final history = ListeningHistoryStore(source);
    await history.record(_entry('old-1', 'Old song'));
    await history.addListeningDurationMs(
      45000,
      at: DateTime.utc(2026, 1, 2),
    );
    final legacy = history.exportJson();

    SharedPreferences.setMockInitialValues({
      'theme_name': 'Ocean Blue',
      'audio_eq_band_0': 2.0,
      'sonelix_update_auto_check': false,
    });
    final target = await SharedPreferences.getInstance();
    final playlists = PlaylistsStore(target);
    await playlists.create('Keep me');
    await FavoritesStore(target).toggle(_entry('favorite-1', 'Favorite'));
    final backup = AppBackupService.parse(legacy);

    expect(backup.legacyHistoryOnly, isTrue);
    expect(backup.history.single['id'], 'old-1');
    expect(backup.stats['totalDurationMs'], 45000);
    expect(backup.playlists, isEmpty);
    expect(backup.favorites, isEmpty);
    expect(backup.settings, isEmpty);

    await AppBackupService.restore(target, backup);

    expect(ListeningHistoryStore(target).load().single.id, 'old-1');
    expect(ListeningHistoryStore(target).loadStats()['totalDurationMs'], 45000);
    expect(PlaylistsStore(target).load().single.name, 'Keep me');
    expect(FavoritesStore(target).contains('favorite-1'), isTrue);
    expect(target.getString('theme_name'), 'Ocean Blue');
    expect(target.getDouble('audio_eq_band_0'), 2.0);
    expect(target.getBool('sonelix_update_auto_check'), isFalse);
  });

  test('invalid JSON is rejected before preferences change', () async {
    SharedPreferences.setMockInitialValues({'theme_name': 'Rose Aurora'});
    final prefs = await SharedPreferences.getInstance();
    expect(
      () => AppBackupService.parseJson('not json'),
      throwsA(isA<AppBackupException>()
          .having((error) => error.code, 'code', AppBackupErrorCode.invalidJson)),
    );
    expect(prefs.getString('theme_name'), 'Rose Aurora');
  });

  test('unrelated and newer-schema files are rejected', () async {
    expect(
      () => AppBackupService.parseJson('{"version":2}'),
      throwsA(isA<AppBackupException>()
          .having((error) => error.code, 'code', AppBackupErrorCode.notAppBackup)),
    );
    expect(
      () => AppBackupService.parseJson(jsonEncode({
        'format': kAppBackupFormat,
        'schemaVersion': kAppBackupSchemaVersion + 1,
        'data': {},
      })),
      throwsA(isA<AppBackupException>().having(
          (error) => error.code, 'code', AppBackupErrorCode.unsupportedSchemaVersion)),
    );
  });

  test('malformed data and unsupported settings are rejected', () async {
    final base = AppBackupService.export(await _prefsWithEverything());
    final missingList = Map<String, dynamic>.from(base);
    final data = Map<String, dynamic>.from(missingList['data']!);
    data['history'] = 'not a list';
    missingList['data'] = data;
    expect(
      () => AppBackupService.parse(missingList),
      throwsA(isA<AppBackupException>()
          .having((error) => error.code, 'code', AppBackupErrorCode.malformedBackup)),
    );

    final duplicateHistory = Map<String, dynamic>.from(base);
    final duplicateData = Map<String, dynamic>.from(duplicateHistory['data']!);
    final entries = List<Map<String, dynamic>>.from(duplicateData['history']!);
    entries.add(Map<String, dynamic>.from(entries.first));
    duplicateData['history'] = entries;
    duplicateHistory['data'] = duplicateData;
    expect(
      () => AppBackupService.parse(duplicateHistory),
      throwsA(isA<AppBackupException>()
          .having((error) => error.code, 'code', AppBackupErrorCode.malformedBackup)),
    );

    final negativeStats = Map<String, dynamic>.from(base);
    final statsData = Map<String, dynamic>.from(negativeStats['data']!);
    final stats = Map<String, dynamic>.from(statsData['stats']!);
    stats['totalPlays'] = -1;
    statsData['stats'] = stats;
    negativeStats['data'] = statsData;
    expect(
      () => AppBackupService.parse(negativeStats),
      throwsA(isA<AppBackupException>()
          .having((error) => error.code, 'code', AppBackupErrorCode.malformedBackup)),
    );

    final credentialSetting = Map<String, dynamic>.from(base);
    final settingsData = Map<String, dynamic>.from(credentialSetting['data']!);
    final settings = Map<String, dynamic>.from(settingsData['settings']!);
    settings['google_access_token'] = 'must-not-restore';
    settingsData['settings'] = settings;
    credentialSetting['data'] = settingsData;
    expect(
      () => AppBackupService.parse(credentialSetting),
      throwsA(isA<AppBackupException>()
          .having((error) => error.code, 'code', AppBackupErrorCode.invalidSettings)),
    );

    final invalidTheme = Map<String, dynamic>.from(base);
    final themeData = Map<String, dynamic>.from(invalidTheme['data']!);
    final themeSettings = Map<String, dynamic>.from(themeData['settings']!);
    themeSettings['theme_name'] = 'Not a palette';
    themeData['settings'] = themeSettings;
    invalidTheme['data'] = themeData;
    expect(
      () => AppBackupService.parse(invalidTheme),
      throwsA(isA<AppBackupException>()
          .having((error) => error.code, 'code', AppBackupErrorCode.invalidSettings)),
    );
  });

  test('empty preferences produce a valid empty backup', () async {
    SharedPreferences.setMockInitialValues({'theme_name': 'Rose Aurora'});
    final prefs = await SharedPreferences.getInstance();
    final backup = AppBackupService.parseJson(AppBackupService.encode(prefs));
    expect(backup.playlists, isEmpty);
    expect(backup.favorites, isEmpty);
    expect(backup.history, isEmpty);
    expect(backup.stats, isEmpty);
    expect(backup.settings['theme_name'], 'Rose Aurora');
  });
}