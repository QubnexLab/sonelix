import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/theme/theme_barrel.dart';
import 'package:ytm_mobile/src/widgets/widgets_barrel.dart';

Widget _wrap(
  Widget child, {
  Brightness brightness = Brightness.dark,
  bool amoled = false,
  bool highContrast = false,
  double textScale = 1.0,
  bool scroll = true,
}) {
  final theme = buildTheme(
    kStudioPalette,
    brightness,
    amoled: amoled,
    highContrast: highContrast,
  );
  return MaterialApp(
    theme: theme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        highContrast: highContrast,
      ),
      child: child!,
    ),
    home: Scaffold(
      body: scroll ? SingleChildScrollView(child: child) : child,
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.dark,
  bool amoled = false,
  bool highContrast = false,
  double textScale = 1.0,
  Size size = const Size(420, 900),
  bool scroll = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_wrap(
    child,
    brightness: brightness,
    amoled: amoled,
    highContrast: highContrast,
    textScale: textScale,
    scroll: scroll,
  ));
  await tester.pump();
  // Let any MaterialApp theme transition finish before inspecting colors.
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
  group('SoneliArtwork', () {
    testWidgets('renders tonal fallback with the active scheme', (tester) async {
      final scheme = resolveAppColorScheme(
        kStudioPalette,
        Brightness.dark,
        amoled: true,
      );
      await _pump(
        tester,
        Center(
          child: SizedBox.square(
            dimension: 120,
            child: const SoneliArtwork(icon: Icons.album_rounded),
          ),
        ),
        amoled: true,
      );

      expect(find.byIcon(Icons.album_rounded), findsOneWidget);
      final decorated = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(SoneliArtwork),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final gradient =
          (decorated.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors, [
        scheme.surfaceContainerHighest,
        scheme.surfaceContainerHigh,
      ]);
      // AMOLED keeps elevated artwork placeholders distinguishable from black.
      expect(gradient.colors.first, isNot(Colors.black));
    });

    testWidgets('honors circle clipping and exposes a semantic label',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await _pump(
          tester,
          const Center(
            child: SizedBox.square(
              dimension: 80,
              child: SoneliArtwork(circle: true, semanticLabel: 'Cover art'),
            ),
          ),
        );
        final clip = tester.widget<ClipRRect>(
          find.descendant(
            of: find.byType(SoneliArtwork),
            matching: find.byType(ClipRRect),
          ),
        );
        expect(clip.borderRadius, BorderRadius.circular(RadiusTokens.full));
        expect(find.bySemanticsLabel('Cover art'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('network artwork uses the cached, resized image path',
        (tester) async {
      await _pump(
        tester,
        const Center(
          child: SizedBox.square(
            dimension: 80,
            child: SoneliArtwork(url: 'https://example.test/cover.png'),
          ),
        ),
      );
      // Artwork is served through the shared cached path, decoded only as
      // large as the layout needs, instead of raw Image.network.
      final image = tester.widget<CachedNetworkImage>(
        find.descendant(
          of: find.byType(SoneliArtwork),
          matching: find.byType(CachedNetworkImage),
        ),
      );
      expect(image.imageUrl, 'https://example.test/cover.png');
      expect(image.memCacheWidth, isNotNull);
      expect(image.memCacheWidth!, inInclusiveRange(96, 1024));
    });

    testWidgets('falls back when the cached image cannot load',
        (tester) async {
      await _pump(
        tester,
        const Center(
          child: SizedBox.square(
            dimension: 80,
            child: SoneliArtwork(url: 'https://invalid.test/cover.png'),
          ),
        ),
      );
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.errorWidget, isNotNull);
      // Render the placeholder/error builder the widget installs so the
      // tonal fallback icon is verified without real cache or network I/O.
      final context = tester.element(find.byType(SoneliArtwork));
      final fallback =
          image.placeholder!(context, 'https://invalid.test/cover.png');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox.square(dimension: 80, child: fallback),
          ),
        ),
      ));
      await tester.pump();
      expect(find.byIcon(Icons.music_note_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SoneliTrackTile', () {
    testWidgets('shows metadata, triggers tap and long press', (tester) async {
      var taps = 0;
      var longs = 0;
      await _pump(
        tester,
        SoneliTrackTile(
          title: 'Midnight Drive',
          subtitle: 'Nova Lane',
          caption: 'After Hours',
          trailingText: '3:30',
          trailing: const Icon(Icons.more_vert),
          onTap: () => taps++,
          onLongPress: () => longs++,
        ),
      );

      expect(find.text('Midnight Drive'), findsOneWidget);
      expect(find.text('Nova Lane'), findsOneWidget);
      expect(find.text('After Hours'), findsOneWidget);
      expect(find.text('3:30'), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);

      await tester.tap(find.text('Midnight Drive'));
      expect(taps, 1);
      await tester.longPress(find.text('Midnight Drive'));
      expect(longs, 1);
    });

    testWidgets('disabled row ignores taps and stays quiet', (tester) async {
      await _pump(
        tester,
        const SoneliTrackTile(title: 'No handler'),
      );
      final inkWell = tester.widget<InkWell>(
        find.descendant(
          of: find.byType(SoneliTrackTile),
          matching: find.byType(InkWell),
        ),
      );
      expect(inkWell.onTap, isNull);
      await tester.tap(find.text('No handler'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('active state highlights against the scheme', (tester) async {
      final scheme = resolveAppColorScheme(kStudioPalette, Brightness.dark);
      await _pump(
        tester,
        const SoneliTrackTile(title: 'Now playing', active: true),
      );
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(SoneliTrackTile),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, scheme.primaryContainer.withValues(alpha: 0.62));
      final title = tester.widget<Text>(find.text('Now playing'));
      expect(title.style?.color, scheme.onPrimaryContainer);
      expect(title.style?.fontWeight, FontWeight.w700);

      // High contrast uses a solid container instead of a translucent tint.
      await _pump(
        tester,
        const SoneliTrackTile(title: 'Now playing', active: true),
        highContrast: true,
      );
      final hcMaterial = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(SoneliTrackTile),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(
        hcMaterial.color,
        resolveAppColorScheme(
          kStudioPalette,
          Brightness.dark,
          highContrast: true,
        ).primaryContainer,
      );
    });

    testWidgets('long metadata truncates instead of overflowing',
        (tester) async {
      await _pump(
        tester,
        const SoneliTrackTile(
          title: 'An extremely long song title that should be truncated cleanly',
          subtitle:
              'An extremely long artist name that also needs to be truncated',
          caption: 'A very long album name that would never fit on one line',
          trailingText: '1:02:03',
        ),
        size: const Size(320, 640),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      final title = tester.widget<Text>(find.textContaining('extremely long song'));
      expect(title.maxLines, 1);
      expect(title.overflow, TextOverflow.ellipsis);
    });
  });

  group('SoneliArtworkCard', () {
    testWidgets('shows title, subtitle, badge and handles taps',
        (tester) async {
      var taps = 0;
      var longs = 0;
      await _pump(
        tester,
        SizedBox(
          width: 180,
          child: SoneliArtworkCard(
            title: 'Daily Mix',
            subtitle: 'Made for you',
            icon: Icons.queue_music_rounded,
            badge: const Icon(Icons.play_arrow),
            onTap: () => taps++,
            onLongPress: () => longs++,
          ),
        ),
      );
      expect(find.text('Daily Mix'), findsOneWidget);
      expect(find.text('Made for you'), findsOneWidget);
      expect(find.byIcon(Icons.queue_music_rounded), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);

      await tester.tap(find.text('Daily Mix'));
      expect(taps, 1);
      await tester.longPress(find.text('Daily Mix'));
      expect(longs, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('circle variant fills a square aspect ratio with ellipsis',
        (tester) async {
      await _pump(
        tester,
        SizedBox(
          width: 140,
          child: SoneliArtworkCard(
            title: 'A very long playlist title that will not fit',
            circle: true,
          ),
        ),
        textScale: 2.0,
      );
      final aspect = tester.widget<AspectRatio>(
        find.descendant(
          of: find.byType(SoneliArtworkCard),
          matching: find.byType(AspectRatio),
        ),
      );
      expect(aspect.aspectRatio, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('SoneliSectionHeader', () {
    testWidgets('renders header semantics and text action', (tester) async {
      var actions = 0;
      await _pump(
        tester,
        SoneliSectionHeader(
          title: 'Recently played',
          subtitle: 'Pick up where you left off',
          actionLabel: 'See all',
          onAction: () => actions++,
        ),
      );
      expect(find.text('Recently played'), findsOneWidget);
      expect(find.text('Pick up where you left off'), findsOneWidget);
      await tester.tap(find.text('See all'));
      expect(actions, 1);

      final semantics = tester.getSemantics(find.text('Recently played'));
      expect(semantics.flagsCollection.isHeader, isTrue);
    });

    testWidgets('renders icon action with tooltip', (tester) async {
      var actions = 0;
      await _pump(
        tester,
        SoneliSectionHeader(
          title: 'Queue',
          actionIcon: Icons.shuffle,
          actionTooltip: 'Shuffle queue',
          onAction: () => actions++,
        ),
      );
      await tester.tap(find.byTooltip('Shuffle queue'));
      expect(actions, 1);
    });

    testWidgets('long titles wrap to two lines without overflow',
        (tester) async {
      await _pump(
        tester,
        SoneliSectionHeader(
          title: 'A very long section heading that should wrap nicely instead of overflowing its row',
          subtitle: 'A very long subtitle that should also wrap without breaking the layout',
          actionLabel: 'See all',
          onAction: () {},
        ),
        size: const Size(320, 640),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      final title = tester.widget<Text>(
        find.textContaining('very long section heading'),
      );
      expect(title.maxLines, 2);
      expect(title.overflow, TextOverflow.ellipsis);
    });
  });

  group('SoneliStatCard', () {
    testWidgets('uses tonal backgrounds and distinguishes highlight',
        (tester) async {
      final scheme = resolveAppColorScheme(kStudioPalette, Brightness.dark);
      await _pump(
        tester,
        const Column(
          children: [
            SoneliStatCard(
              label: 'Minutes listened',
              value: '1,284',
              icon: Icons.timer_outlined,
            ),
            SoneliStatCard(
              label: 'Top artist',
              value: 'Nova Lane',
              highlight: true,
            ),
          ],
        ),
      );
      expect(find.text('1,284'), findsOneWidget);
      expect(find.text('Nova Lane'), findsOneWidget);
      expect(find.byIcon(Icons.timer_outlined), findsOneWidget);

      final containers = tester
          .widgetList<Container>(find.descendant(
            of: find.byType(SoneliStatCard),
            matching: find.byType(Container),
          ))
          .where((c) => c.decoration is BoxDecoration)
          .toList();
      final backgrounds = containers
          .map((c) => (c.decoration! as BoxDecoration).color)
          .toList();
      expect(backgrounds, contains(scheme.surfaceContainerHigh));
      expect(backgrounds, contains(scheme.primaryContainer));
    });

    testWidgets('large values scale down inside narrow cards', (tester) async {
      await _pump(
        tester,
        const SizedBox(
          width: 160,
          child: SoneliStatCard(
            label: 'Total listening time with a long label',
            value: '123,456,789 minutes',
          ),
        ),
        size: const Size(320, 640),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(FittedBox), findsWidgets);
    });
  });

  group('state components', () {
    testWidgets('empty state shows message and fires its action',
        (tester) async {
      var acts = 0;
      await _pump(
        tester,
        SoneliEmptyState(
          icon: Icons.favorite_border,
          title: 'No favorites yet',
          message: 'Tap the heart on any track.',
          actionLabel: 'Browse',
          onAction: () => acts++,
        ),
      );
      expect(find.text('No favorites yet'), findsOneWidget);
      expect(find.text('Tap the heart on any track.'), findsOneWidget);
      await tester.tap(find.text('Browse'));
      expect(acts, 1);
    });

    testWidgets('error state shows message and retries', (tester) async {
      var retries = 0;
      await _pump(
        tester,
        SoneliErrorState(
          title: 'Could not load history',
          message: 'Check your connection and try again.',
          retryLabel: 'Try again',
          onRetry: () => retries++,
        ),
      );
      expect(find.text('Could not load history'), findsOneWidget);
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      expect(retries, 1);
    });

    testWidgets('loading state shows progress and optional label',
        (tester) async {
      await _pump(
        tester,
        const Center(
          child: SizedBox(
            height: 300,
            child: SoneliLoadingState(label: 'Loading insights'),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading insights'), findsOneWidget);
    });

    testWidgets('skeleton honors size, circle and scheme color', (tester) async {
      final scheme = resolveAppColorScheme(kStudioPalette, Brightness.dark);
      await _pump(
        tester,
        const Row(
          children: [
            SoneliSkeleton(width: 40, height: 40, circle: true),
            Expanded(child: SoneliSkeleton(height: 12)),
          ],
        ),
      );
      final containers = tester.widgetList<Container>(
        find.descendant(
          of: find.byType(SoneliSkeleton),
          matching: find.byType(Container),
        ),
      );
      for (final container in containers) {
        final decoration = container.decoration! as BoxDecoration;
        expect(decoration.color, scheme.surfaceContainerHigh);
      }
      expect(
        (containers.first.decoration! as BoxDecoration).shape,
        BoxShape.circle,
      );
    });

    testWidgets('all state components survive short viewports at 200% text',
        (tester) async {
      for (final child in <Widget>[
        SoneliEmptyState(
          icon: Icons.lyrics,
          title: 'No lyrics available',
          message: 'Lyrics are not available for this track right now.',
          actionLabel: 'Search lyrics',
          onAction: () {},
        ),
        SoneliErrorState(
          title: 'Something went wrong',
          message: 'We could not reach the engine. Try again in a moment.',
          onRetry: () {},
        ),
      ]) {
        await _pump(
          tester,
          SizedBox(height: 180, child: child),
          size: const Size(320, 400),
          textScale: 2.0,
          scroll: false,
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('SoneliScreenTitle', () {
    testWidgets('renders title, subtitle and header semantics', (tester) async {
      await _pump(
        tester,
        const SoneliScreenTitle('Library', subtitle: '42 tracks'),
      );
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('42 tracks'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Library')).flagsCollection.isHeader,
        isTrue,
      );
    });

    testWidgets('truncates long titles on narrow screens', (tester) async {
      await _pump(
        tester,
        const SoneliScreenTitle(
          'A very long destination title that will never fit on one line',
          subtitle: 'And an equally long subtitle that must be clipped',
        ),
        size: const Size(320, 640),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      final title = tester.widget<Text>(
        find.textContaining('very long destination title'),
      );
      expect(title.maxLines, 1);
      expect(title.overflow, TextOverflow.ellipsis);
    });
  });

  group('SoneliThemePreviewCard', () {
    testWidgets('uses the palette scheme, selection border and check',
        (tester) async {
      final palette = kAllPalettes.firstWhere((p) => p.name == 'Rose Aurora');
      var taps = 0;
      await _pump(
        tester,
        Center(
          child: SoneliThemePreviewCard(
            palette: palette,
            label: palette.name,
            selected: true,
            brightness: Brightness.dark,
            onTap: () => taps++,
          ),
        ),
        size: const Size(600, 400),
      );

      final scheme = palette.darkScheme();
      final container = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(SoneliThemePreviewCard),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, scheme.surface);
      expect((decoration.border! as Border).top.color, scheme.primary);
      expect((decoration.border! as Border).top.width, 2);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);

      await tester.tap(find.text('Rose Aurora'));
      expect(taps, 1);
      expect(tester.getSemantics(find.byType(SoneliThemePreviewCard)),
          matchesSemantics(
            label: 'Theme Rose Aurora',
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            hasTapAction: true,
          ));
    });

    testWidgets('unselected card uses outline border and light scheme',
        (tester) async {
      final palette = kAllPalettes.firstWhere((p) => p.name == 'Ocean Blue');
      await _pump(
        tester,
        Center(
          child: SoneliThemePreviewCard(
            palette: palette,
            label: palette.name,
            selected: false,
            brightness: Brightness.light,
            onTap: () {},
          ),
        ),
        size: const Size(600, 400),
      );
      final scheme = palette.lightScheme();
      final container = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(SoneliThemePreviewCard),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, scheme.surface);
      expect((decoration.border! as Border).top.color, scheme.outlineVariant);
      expect((decoration.border! as Border).top.width, 1);
      expect(find.byIcon(Icons.check_circle), findsNothing);
    });

    test('heightFor grows with text scale and stays bounded', () {
      expect(SoneliThemePreviewCard.heightFor(TextScaler.noScaling),
          SoneliThemePreviewCard.cardHeight);
      final doubled = SoneliThemePreviewCard.heightFor(TextScaler.linear(2.0));
      expect(doubled, greaterThan(SoneliThemePreviewCard.cardHeight));
      expect(doubled, lessThanOrEqualTo(SoneliThemePreviewCard.cardHeight + 96));
      expect(
        SoneliThemePreviewCard.heightFor(const _FixedTextScaler(10)),
        lessThanOrEqualTo(SoneliThemePreviewCard.cardHeight + 96),
      );
    });
  });

  group('SoneliSettingsGroup', () {
    testWidgets('wraps ListTiles in a Material so ink and tiles work',
        (tester) async {
      await _pump(
        tester,
        SoneliSettingsGroup(
          title: 'General',
          children: [
            SwitchListTile.adaptive(
              title: const Text('Toggle me'),
              value: false,
              onChanged: (_) {},
            ),
          ],
        ),
      );
      expect(find.text('General'), findsOneWidget);
      expect(find.text('Toggle me'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _FixedTextScaler extends TextScaler {
  const _FixedTextScaler(this.factor);
  final double factor;

  @override
  double scale(double fontSize) => fontSize * factor;

  @override
  double get textScaleFactor => factor;
}
