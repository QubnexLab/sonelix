/// Visual regression goldens for the Sonelix 1.2.0 redesign.
///
/// Goldens are generated and verified on Windows (the platform used for the
/// Android/desktop test workflow) and skipped elsewhere because text and icon
/// rasterization differs slightly between operating systems.
@TestOn('vm')
library;

import 'dart:io' show Platform;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/player/now_playing_screen.dart';
import 'package:ytm_mobile/src/theme/theme_barrel.dart';
import 'package:ytm_mobile/src/widgets/widgets_barrel.dart';

import 'support/fake_now_playing_controller.dart';

final bool _skipGoldens = !Platform.isWindows;
final GlobalKey _captureKey = GlobalKey();

Widget _galleryHarness({
  required Widget child,
  required Brightness brightness,
  bool amoled = false,
  bool highContrast = false,
  Size size = const Size(420, 1000),
}) {
  final theme = buildTheme(
    kStudioPalette,
    brightness,
    amoled: amoled,
    highContrast: highContrast,
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    home: Scaffold(
      body: RepaintBoundary(
        key: _captureKey,
        child: SizedBox(width: size.width, height: size.height, child: child),
      ),
    ),
  );
}

Widget _previewGrid(Brightness brightness) {
  return ColoredBox(
    color: brightness == Brightness.dark
        ? kStudioPalette.backgroundDark!
        : kStudioPalette.backgroundLight!,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (var i = 0; i < kAllPalettes.length; i++)
            SoneliThemePreviewCard(
              palette: kAllPalettes[i],
              label: kAllPalettes[i].name == 'YTM-RS'
                  ? 'Classic'
                  : kAllPalettes[i].name,
              selected: i == 0,
              brightness: brightness,
              onTap: () {},
            ),
        ],
      ),
    ),
  );
}

Widget _componentGallery(Brightness brightness, {bool highContrast = false}) {
  final scheme = resolveAppColorScheme(
    kStudioPalette,
    brightness,
    highContrast: highContrast,
  );
  return ColoredBox(
    color: brightness == Brightness.dark
        ? kStudioPalette.backgroundDark!
        : kStudioPalette.backgroundLight!,
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: SpacingTokens.lg),
            child: SoneliScreenTitle(
              'Library',
              subtitle: '42 tracks • 3 hours 18 minutes',
            ),
          ),
          const SizedBox(height: SpacingTokens.lg),
          SoneliSectionHeader(
            title: 'Recently played',
            subtitle: 'Pick up where you left off',
            actionLabel: 'See all',
            onAction: () {},
          ),
          const SizedBox(height: SpacingTokens.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
            child: Column(
              children: [
                SoneliTrackTile(
                  title: 'Midnight Drive',
                  subtitle: 'Nova Lane',
                  caption: 'After Hours',
                  trailingText: '3:30',
                  trailing: Icon(Icons.more_vert, color: scheme.onSurfaceVariant),
                ),
                SoneliTrackTile(
                  title: 'Second Wind',
                  subtitle: 'Aster',
                  caption: 'Open Roads',
                  trailingText: '4:05',
                  active: true,
                  trailing: Icon(
                    Icons.graphic_eq_rounded,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SoneliTrackTile(
                  title: 'Unavailable track',
                  subtitle: 'Disabled state',
                  trailingText: '—',
                ),
              ],
            ),
          ),
          const SizedBox(height: SpacingTokens.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.lg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: SoneliArtworkCard(
                    title: 'Daily Mix 1',
                    subtitle: 'Made for you',
                    aspectRatio: 1,
                  ),
                ),
                const SizedBox(width: SpacingTokens.md),
                Expanded(
                  child: SoneliArtworkCard(
                    title: 'Deep Focus',
                    subtitle: 'Instrumental',
                    icon: Icons.headphones_rounded,
                    badge: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'NEW',
                        style: TypographyTokens.labelSmall.copyWith(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: SpacingTokens.md),
                const Expanded(
                  child: Column(
                    children: [
                      SoneliArtworkCard(
                        title: 'Nova Lane',
                        subtitle: 'Artist',
                        circle: true,
                        icon: Icons.person_rounded,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: SpacingTokens.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.lg),
            child: Row(
              children: const [
                Expanded(
                  child: SoneliStatCard(
                    label: 'Minutes listened',
                    value: '1,284',
                    icon: Icons.timer_outlined,
                  ),
                ),
                SizedBox(width: SpacingTokens.sm),
                Expanded(
                  child: SoneliStatCard(
                    label: 'Top artist',
                    value: 'Nova Lane',
                    highlight: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: SpacingTokens.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.lg),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {},
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Play all'),
                  ),
                ),
                const SizedBox(width: SpacingTokens.sm),
                OutlinedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.shuffle_rounded),
                  label: const Text('Shuffle'),
                ),
                const SizedBox(width: SpacingTokens.sm),
                IconButton.filledTonal(
                  onPressed: () {},
                  icon: const Icon(Icons.more_horiz),
                  tooltip: 'More',
                ),
              ],
            ),
          ),
          const SizedBox(height: SpacingTokens.lg),
          SizedBox(
            height: 320,
            child: SoneliEmptyState(
              icon: Icons.favorite_border_rounded,
              title: 'No favorites yet',
              message: 'Tap the heart on any track to keep it here.',
              actionLabel: 'Browse library',
              onAction: () {},
            ),
          ),
        ],
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final controller = ThemeController.instance;
    controller.resetForTest();
    await controller.setBrightnessMode(BrightnessMode.dark);
    await controller.setReduceMotion(true);
    await controller.setAnimatedArtwork(false);
    await controller.setPlayerLayout('signature');
  });

  testWidgets('golden: theme preview grid (dark)', (tester) async {
    tester.view.physicalSize = const Size(780, 560);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_galleryHarness(
      child: _previewGrid(Brightness.dark),
      brightness: Brightness.dark,
      size: const Size(780, 560),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    await expectLater(
      find.byKey(_captureKey),
      matchesGoldenFile('goldens/theme_previews_dark.png'),
    );
  }, skip: _skipGoldens);

  testWidgets('golden: theme preview grid (light)', (tester) async {
    tester.view.physicalSize = const Size(780, 560);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_galleryHarness(
      child: _previewGrid(Brightness.light),
      brightness: Brightness.light,
      size: const Size(780, 560),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    await expectLater(
      find.byKey(_captureKey),
      matchesGoldenFile('goldens/theme_previews_light.png'),
    );
  }, skip: _skipGoldens);

  testWidgets('golden: component gallery (dark)', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_galleryHarness(
      child: _componentGallery(Brightness.dark),
      brightness: Brightness.dark,
      size: const Size(420, 1000),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    await expectLater(
      find.byKey(_captureKey),
      matchesGoldenFile('goldens/component_gallery_dark.png'),
    );
  }, skip: _skipGoldens);

  testWidgets('golden: component gallery (AMOLED high contrast)',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_galleryHarness(
      child: _componentGallery(Brightness.dark, highContrast: true),
      brightness: Brightness.dark,
      amoled: true,
      highContrast: true,
      size: const Size(420, 1000),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    await expectLater(
      find.byKey(_captureKey),
      matchesGoldenFile('goldens/component_gallery_amoled_hc.png'),
    );
  }, skip: _skipGoldens);

  for (final layout in kPlayerLayouts) {
    testWidgets('golden: now playing ${layout.id}', (tester) async {
      final controller = ThemeController.instance;
      await controller.setPlayerLayout(layout.id);
      final fake = FakeNowPlayingController(
        items: fixtureQueue(),
        playing: false,
        position: const Duration(seconds: 42),
      );
      addTearDown(fake.dispose);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final theme = buildTheme(kStudioPalette, Brightness.dark);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: RepaintBoundary(
          key: _captureKey,
          child: NowPlayingScreen(controller: fake),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      await expectLater(
        find.byKey(_captureKey),
        matchesGoldenFile('goldens/now_playing_${layout.id}.png'),
      );
    }, skip: _skipGoldens);
  }
}
