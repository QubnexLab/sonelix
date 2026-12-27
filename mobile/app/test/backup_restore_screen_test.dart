import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/data/app_backup.dart';
import 'package:ytm_mobile/src/data/favorites_store.dart';
import 'package:ytm_mobile/src/data/listening_history.dart';
import 'package:ytm_mobile/src/data/playlists_store.dart';
import 'package:ytm_mobile/src/shell/backup_restore_screen.dart';
import 'package:ytm_mobile/src/shell/settings_sheet.dart';

ListeningHistoryEntry _entry(String id, String title) => ListeningHistoryEntry(
      id: id,
      title: title,
      subtitle: 'Artist',
      source: 'remote',
      playedAtMs: DateTime.utc(2026, 12, 27).millisecondsSinceEpoch,
    );

Future<String> _backupJson() async {
  SharedPreferences.setMockInitialValues({
    'theme_name': 'Rose Aurora',
    'appearance_amoled': true,
    'appearance_player_layout': 'immersive',
    'audio_eq_band_0': -1.5,
  });
  final prefs = await SharedPreferences.getInstance();
  final playlists = PlaylistsStore(prefs);
  await playlists.create('Backup playlist');
  await playlists.addTrack(
    playlists.load().single.id,
    _entry('backup-track', 'Backup track'),
  );
  await FavoritesStore(prefs).toggle(_entry('backup-track', 'Backup track'));
  final history = ListeningHistoryStore(prefs);
  await history.record(_entry('backup-track', 'Backup track'));
  await history.addListeningDurationMs(
    60000,
    at: DateTime.utc(2026, 12, 27),
  );
  return AppBackupService.encode(prefs);
}

Future<void> _pumpScreen(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(home: BackupRestoreScreen()),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('paste restore asks before replacing data and reloads preferences',
      (tester) async {
    final json = await _backupJson();
    SharedPreferences.setMockInitialValues({
      'theme_name': 'Ocean Blue',
      'appearance_amoled': false,
      'appearance_player_layout': 'signature',
      'audio_eq_band_0': 4.0,
      'youtube_cookie': 'keep-me',
    });
    final prefs = await SharedPreferences.getInstance();
    await PlaylistsStore(prefs).create('Temporary playlist');
    await FavoritesStore(prefs).toggle(_entry('temporary', 'Temporary'));
    await ListeningHistoryStore(prefs).record(
      _entry('temporary', 'Temporary'),
    );

    await _pumpScreen(tester);
    expect(find.text('Backup and restore'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('backup-export')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('backup-restore-paste')));
    await tester.pumpAndSettle();
    // The screen tile and the open dialog both carry the same label.
    expect(find.text('Paste JSON'), findsNWidgets(2));

    await tester.enterText(
      find.byKey(const ValueKey('backup-paste-field')),
      json,
    );
    await tester.tap(find.byKey(const ValueKey('backup-paste-continue')));
    await tester.pumpAndSettle();

    expect(find.text('Restore backup?'), findsOneWidget);
    expect(find.text('Playlists'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('History entries'), findsOneWidget);
    expect(find.text('Stats entries'), findsOneWidget);
    expect(find.text('Saved settings'), findsOneWidget);
    // The preview has not written anything yet.
    expect(prefs.getString('theme_name'), 'Ocean Blue');

    await tester.tap(find.byKey(const ValueKey('backup-restore-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Backup restored'), findsOneWidget);
    expect(prefs.getString('theme_name'), 'Rose Aurora');
    expect(prefs.getBool('appearance_amoled'), isTrue);
    expect(prefs.getString('appearance_player_layout'), 'immersive');
    expect(prefs.getDouble('audio_eq_band_0'), -1.5);
    expect(PlaylistsStore(prefs).load().single.name, 'Backup playlist');
    expect(FavoritesStore(prefs).contains('backup-track'), isTrue);
    expect(ListeningHistoryStore(prefs).load().single.id, 'backup-track');
    expect(ListeningHistoryStore(prefs).loadStats()['totalDurationMs'], 60000);
    expect(prefs.getString('youtube_cookie'), 'keep-me');
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings sheet exposes the full backup entry', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showSettingsSheet(context),
          child: const Text('Open settings'),
        ),
      ),
    ));
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-backup-restore')),
        findsOneWidget);
    expect(find.text('Playlists, favorites, history, stats and settings'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid pasted backup is rejected without changing preferences',
      (tester) async {
    SharedPreferences.setMockInitialValues({'theme_name': 'Rose Aurora'});
    final prefs = await SharedPreferences.getInstance();
    await _pumpScreen(tester);

    await tester.tap(find.byKey(const ValueKey('backup-restore-paste')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('backup-paste-field')),
      '{"format":"not-sonelix"}',
    );
    await tester.tap(find.byKey(const ValueKey('backup-paste-continue')));
    await tester.pumpAndSettle();

    expect(find.text('This is not a Sonelix backup file.'), findsOneWidget);
    expect(find.text('Restore backup?'), findsNothing);
    expect(prefs.getString('theme_name'), 'Rose Aurora');
    expect(tester.takeException(), isNull);
  });
}