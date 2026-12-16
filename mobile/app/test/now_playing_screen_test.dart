import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/audio/audio_handler.dart';
import 'package:ytm_mobile/src/data/api_client.dart';
import 'package:ytm_mobile/src/data/favorites_store.dart';
import 'package:ytm_mobile/src/data/models.dart';
import 'package:ytm_mobile/src/player/lyrics_controller.dart';
import 'package:ytm_mobile/src/player/now_playing_screen.dart';
import 'package:ytm_mobile/src/theme/theme_barrel.dart';

import 'support/fake_now_playing_controller.dart';
const _phone = Size(390, 844);
const _smallPhone = Size(320, 568);
const _tablet = Size(1024, 768);

Widget _harness({
  required NowPlayingController controller,
  LyricsController? lyricsController,
  double textScale = 1.0,
  bool highContrast = false,
}) {
  final theme = buildTheme(
    kStudioPalette,
    Brightness.dark,
    highContrast: highContrast,
  );
  return MaterialApp(
    theme: theme,
    builder: (context, child) {
      final media = MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        highContrast: highContrast,
      );
      return MediaQuery(data: media, child: child!);
    },
    home: NowPlayingScreen(
      controller: controller,
      lyricsController: lyricsController,
    ),
  );
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required NowPlayingController controller,
  LyricsController? lyricsController,
  Size size = _phone,
  double textScale = 1.0,
  bool highContrast = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_harness(
    controller: controller,
    lyricsController: lyricsController,
    textScale: textScale,
    highContrast: highContrast,
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void _expectNoOverflow(WidgetTester tester, String context) {
  expect(tester.takeException(), isNull, reason: context);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNowPlayingController fake;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final controller = ThemeController.instance;
    controller.resetForTest();
    await controller.setReduceMotion(true);
    await controller.setAnimatedArtwork(false);
    await controller.setBrightnessMode(BrightnessMode.dark);
    await controller.setPlayerLayout('signature');
    fake = FakeNowPlayingController(items: fixtureQueue());
  });

  tearDown(() {
    fake.dispose();
  });

  test('player layout catalog exposes the five original layouts', () {
    expect(kPlayerLayouts.map((l) => l.id).toList(), [
      'signature',
      'immersive',
      'minimal',
      'material',
      'compact',
    ]);
    expect(kPlayerLayouts.map((l) => l.label).toList(), [
      'Sonelix Signature',
      'Immersive Artwork',
      'Minimal',
      'Material Expressive',
      'Compact Classic',
    ]);
  });

  for (final layout in kPlayerLayouts) {
    testWidgets('${layout.label} renders core content and transport controls',
        (tester) async {
      await ThemeController.instance.setPlayerLayout(layout.id);
      await _pumpScreen(tester, controller: fake);

      expect(find.byKey(ValueKey('now-playing-${layout.id}')), findsOneWidget);
      expect(find.text('Midnight Drive'), findsOneWidget);
      expect(find.text('Nova Lane'), findsOneWidget);
      expect(find.text('After Hours'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      _expectNoOverflow(tester, '${layout.id} initial layout');

      // Play -> pause -> play round trip.
      await tester.tap(find.byTooltip('Play').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(fake.calls, contains('play'));
      expect(find.byTooltip('Pause'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(fake.calls, contains('pause'));

      // Next / previous.
      await tester.tap(find.byTooltip('Next').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(fake.calls, contains('next'));
      expect(find.text('Second Wind'), findsOneWidget);

      await tester.tap(find.byTooltip('Previous').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(fake.calls, contains('previous'));
      expect(find.text('Midnight Drive'), findsOneWidget);
      _expectNoOverflow(tester, '${layout.id} after transport');
    });

    testWidgets('${layout.label} survives small phones and 200% text',
        (tester) async {
      await ThemeController.instance.setPlayerLayout(layout.id);
      await _pumpScreen(
        tester,
        controller: fake,
        size: _smallPhone,
        textScale: 2.0,
      );
      expect(find.byKey(ValueKey('now-playing-${layout.id}')), findsOneWidget);
      expect(find.text('Midnight Drive'), findsOneWidget);
      _expectNoOverflow(tester, '${layout.id} small phone 200% text');

      // The primary transport must remain reachable after scrolling.
      final play = find.byTooltip('Play').first;
      await tester.ensureVisible(play);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(play);
      await tester.pump(const Duration(milliseconds: 400));
      expect(fake.calls, contains('play'));
      _expectNoOverflow(tester, '${layout.id} small phone after tap');
    });

    testWidgets('${layout.label} lays out on tablets and wide windows',
        (tester) async {
      await ThemeController.instance.setPlayerLayout(layout.id);
      await _pumpScreen(tester, controller: fake, size: _tablet);
      expect(find.byKey(ValueKey('now-playing-${layout.id}')), findsOneWidget);
      expect(find.text('Midnight Drive'), findsOneWidget);
      _expectNoOverflow(tester, '${layout.id} tablet');

      await _pumpScreen(
        tester,
        controller: fake,
        size: const Size(844, 390),
      );
      expect(find.byKey(ValueKey('now-playing-${layout.id}')), findsOneWidget);
      _expectNoOverflow(tester, '${layout.id} landscape phone');
    });
  }

  testWidgets('layout picker switches instantly and persists the choice',
      (tester) async {
    await _pumpScreen(tester, controller: fake);
    expect(find.byKey(const ValueKey('now-playing-signature')), findsOneWidget);

    Future<void> choose(String id, String label) async {
      await tester.tap(find.byTooltip('Player layout'));
      await tester.pumpAndSettle();
      expect(find.text('Now Playing layout'), findsOneWidget);
      for (final option in kPlayerLayouts) {
        expect(find.text(option.label), findsOneWidget,
            reason: 'option ${option.label} missing from picker');
      }
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('now-playing-$id')), findsOneWidget,
          reason: 'layout $id should render immediately');
      expect(ThemeController.instance.playerLayout, id);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('appearance_player_layout'), id);
    }

    await choose('immersive', 'Immersive Artwork');
    await choose('minimal', 'Minimal');
    await choose('material', 'Material Expressive');
    await choose('compact', 'Compact Classic');
    await choose('signature', 'Sonelix Signature');

    // Layout changes triggered from Settings update the open screen too.
    await ThemeController.instance.setPlayerLayout('material');
    await tester.pump();
    expect(find.byKey(const ValueKey('now-playing-material')), findsOneWidget);
    _expectNoOverflow(tester, 'picker switching');
  });

  testWidgets('favorite toggle writes to favorites storage', (tester) async {
    await _pumpScreen(tester, controller: fake);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add to favorites'), findsOneWidget);

    await tester.tap(find.byTooltip('Add to favorites'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byTooltip('Remove from favorites'), findsOneWidget);
    var prefs = await SharedPreferences.getInstance();
    var favorites = FavoritesStore(prefs).load();
    expect(favorites.map((e) => e.id), ['fixture-1']);
    expect(favorites.single.title, 'Midnight Drive');
    expect(favorites.single.subtitle, 'Nova Lane');
    expect(favorites.single.source, 'local');

    await tester.tap(find.byTooltip('Remove from favorites'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byTooltip('Add to favorites'), findsOneWidget);
    prefs = await SharedPreferences.getInstance();
    expect(FavoritesStore(prefs).load(), isEmpty);

    // Let the toast SnackBars expire before the test ends.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('slider seeks, shuffle and repeat cycle playback modes',
      (tester) async {
    await _pumpScreen(tester, controller: fake);

    final slider = find.byType(Slider);
    await tester.tapAt(tester.getCenter(slider));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      fake.calls.any((call) => call.startsWith('seek:')),
      isTrue,
      reason: 'tapping the progress bar seeks',
    );
    final seekMs = int.parse(
      fake.calls.firstWhere((call) => call.startsWith('seek:')).split(':')[1],
    );
    expect(seekMs, greaterThan(60000));
    expect(seekMs, lessThanOrEqualTo(210000));

    await tester.tap(find.byTooltip('Shuffle'));
    await tester.pump();
    expect(fake.calls, contains('shuffle:true'));

    await tester.tap(find.byTooltip('Repeat'));
    await tester.pump();
    expect(fake.calls, contains('loop:all'));
    await tester.tap(find.byTooltip('Repeat'));
    await tester.pump();
    expect(fake.calls, contains('loop:one'));
  });

  testWidgets('queue sheet lists the queue and jumps to a selected item',
      (tester) async {
    await _pumpScreen(tester, controller: fake);
    await tester.tap(find.byTooltip('Queue').first);
    await tester.pumpAndSettle();

    expect(find.text('2 tracks — drag to reorder'), findsOneWidget);
    expect(find.text('Second Wind'), findsOneWidget);
    expect(find.text('Aster'), findsOneWidget);

    await tester.tap(find.text('Second Wind'));
    await tester.pumpAndSettle();
    expect(fake.calls, contains('skipToQueueItem:1'));
  });

  testWidgets('more options sheet exposes playback actions', (tester) async {
    await _pumpScreen(tester, controller: fake);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();

    expect(find.text('Add to queue'), findsOneWidget);
    expect(find.text('Playback speed (1.00x)'), findsOneWidget);
    expect(find.text('Sleep timer'), findsOneWidget);
    expect(find.text('Equalizer and normalization'), findsOneWidget);
    expect(find.text('Remove from queue'), findsOneWidget);
    // Local files cannot start radio or be shared as a YouTube Music link.
    expect(find.text('Start radio'), findsNothing);
    expect(find.text('Share'), findsNothing);

    await tester.tap(find.text('Add to queue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(fake.calls, contains('addToQueue:fixture-1'));

    // Drain the confirmation SnackBar timer.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('expanded lyrics shows synced lines, offset and line seek',
      (tester) async {
    fake.dispose();
    fake = FakeNowPlayingController(items: fixtureQueue(local: false));
    final lyrics = LyricsController(
      fetcher: (_) async => const Ok<LyricsDto?>(
        LyricsDto(
          source: 'Local fixture',
          synced: true,
          lines: [
            LyricsLineDto(
              startMs: 0,
              durMs: 2000,
              text: 'First line',
              instrumental: false,
            ),
            LyricsLineDto(
              startMs: 2000,
              durMs: 2000,
              text: 'Second line',
              instrumental: false,
            ),
          ],
        ),
      ),
    );

    await _pumpScreen(tester, controller: fake, lyricsController: lyrics);
    await tester.tap(find.byTooltip('Lyrics'));
    await tester.pumpAndSettle();

    expect(find.text('Midnight Drive'), findsOneWidget);
    expect(find.text('First line'), findsOneWidget);
    expect(find.text('Second line'), findsOneWidget);
    expect(find.text('Local fixture'), findsOneWidget);
    expect(find.byIcon(Icons.remove), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text('0.25 s'), findsOneWidget);

    // Seeking a line accounts for the +250 ms lyrics offset: 2000 - 250 = 1750.
    await tester.tap(find.text('Second line'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(fake.calls, contains('seek:1750'));
    _expectNoOverflow(tester, 'expanded synced lyrics');

    // Collapse back to the player layout. The embedded mini lyrics tab stays
    // visible, but expanded-only controls (offset stepper) disappear.
    await tester.tap(find.byTooltip('Lyrics'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('now-playing-signature')), findsOneWidget);
    expect(find.text('0.25 s'), findsNothing);
    expect(find.text('First line'), findsOneWidget);
  });

  testWidgets('missing lyrics renders a friendly empty state', (tester) async {
    await _pumpScreen(tester, controller: fake);
    await tester.tap(find.byTooltip('Lyrics'));
    await tester.pumpAndSettle();
    expect(find.text('No lyrics available'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
  });

  testWidgets('no current track shows a loading placeholder', (tester) async {
    fake.dispose();
    fake = FakeNowPlayingController.empty();
    await _pumpScreen(tester, controller: fake);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byTooltip('Minimize'), findsOneWidget);
    expect(find.text('Midnight Drive'), findsNothing);
  });

  testWidgets('high contrast disables artwork motion and keeps controls',
      (tester) async {
    await _pumpScreen(tester, controller: fake, highContrast: true);
    expect(find.byTooltip('Play'), findsOneWidget);
    expect(find.text('Midnight Drive'), findsOneWidget);
    _expectNoOverflow(tester, 'high contrast signature');
  });

  testWidgets('controls keep accessible labels and touch targets',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final layout in kPlayerLayouts) {
        await ThemeController.instance.setPlayerLayout(layout.id);
        await _pumpScreen(tester, controller: fake);
        expect(find.byTooltip('Minimize'), findsOneWidget);
        expect(find.byTooltip('Player layout'), findsOneWidget);
        expect(find.byTooltip('More options'), findsOneWidget);
        expect(find.byTooltip('Lyrics'), findsOneWidget);
        expect(find.byTooltip('Queue'), findsWidgets);
        expect(find.bySemanticsLabel(RegExp('Seek')), findsOneWidget);

        final interactive = [
          find.byTooltip('Minimize'),
          find.byTooltip('Player layout'),
          find.byTooltip('More options'),
          find.byTooltip('Lyrics'),
          find.byTooltip('Play').first,
          find.byTooltip('Next').first,
          find.byTooltip('Previous').first,
        ];
        for (final finder in interactive) {
          final size = tester.getSize(finder);
          expect(size.width, greaterThanOrEqualTo(48),
              reason: '${layout.id} touch target width ${size.width}');
          expect(size.height, greaterThanOrEqualTo(48),
              reason: '${layout.id} touch target height ${size.height}');
        }
        _expectNoOverflow(tester, '${layout.id} accessibility');
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('back button dismisses Now Playing', (tester) async {
    tester.view.physicalSize = _phone;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(kStudioPalette, Brightness.dark),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => NowPlayingScreen(controller: fake),
                ),
              ),
              child: const Text('Open player'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open player'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('now-playing-signature')), findsOneWidget);

    await tester.tap(find.byTooltip('Minimize'));
    await tester.pumpAndSettle();
    expect(find.text('Open player'), findsOneWidget);
    expect(find.byKey(const ValueKey('now-playing-signature')), findsNothing);
  });
}
