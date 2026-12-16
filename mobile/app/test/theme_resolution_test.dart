import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/player/now_playing_screen.dart'
    show normalizePlayerLayout;
import 'package:ytm_mobile/src/theme/theme_barrel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ThemeController.instance.resetForTest();
  });

  test('all 13 palettes keep unique public names', () {
    expect(kAllPalettes, hasLength(13));
    final names = kAllPalettes.map((p) => p.name).toList();
    expect(names.toSet(), hasLength(13));
    expect(
      names,
      containsAll([
        'YTM-RS',
        'Apple Music',
        'Material 3',
        'Fluent',
        'Spicy',
        'Classic',
        'Midnight Violet',
        'Rose Aurora',
        'Ocean Blue',
        'Emerald Forest',
        'Sunset Amber',
        'Monochrome',
        'ytm-rs Studio',
      ]),
    );
  });

  test('buildTheme uses resolveAppColorScheme for every palette and mode', () {
    for (final palette in kAllPalettes) {
      for (final brightness in Brightness.values) {
        final resolved = resolveAppColorScheme(palette, brightness);
        final theme = buildTheme(palette, brightness);
        expect(
          theme.colorScheme,
          resolved,
          reason: '${palette.name} / ${brightness.name}',
        );
        expect(theme.brightness, brightness);
      }
    }
  });

  test('AMOLED only blacks out dark surfaces and keeps tiers distinct', () {
    const light = Brightness.light;
    const dark = Brightness.dark;
    for (final palette in kAllPalettes) {
      final lightResolved =
          resolveAppColorScheme(palette, light, amoled: true);
      expect(
        lightResolved,
        palette.lightScheme(),
        reason: '${palette.name} light surfaces must not be blacked out',
      );

      final darkResolved = resolveAppColorScheme(palette, dark, amoled: true);
      expect(darkResolved.surface, Colors.black, reason: palette.name);
      expect(darkResolved.surfaceDim, Colors.black, reason: palette.name);
      expect(darkResolved.surfaceContainerLowest, Colors.black,
          reason: palette.name);
      // Elevated tiers stay distinguishable instead of collapsing to black.
      expect(darkResolved.surfaceContainerLow, isNot(Colors.black));
      expect(
        darkResolved.surfaceContainerLow
            .computeLuminance(),
        lessThan(darkResolved.surfaceContainerHigh.computeLuminance()),
      );
      expect(
        darkResolved.surfaceContainerHigh.computeLuminance(),
        lessThan(darkResolved.surfaceContainerHighest.computeLuminance()),
      );
      expect(
        buildTheme(palette, dark, amoled: true).scaffoldBackgroundColor,
        Colors.black,
      );
    }
  });

  test('custom accent seed and high contrast resolve deterministically', () {
    const seed = Color(0xFF1E88E5);
    for (final brightness in Brightness.values) {
      for (final palette in kAllPalettes) {
        final seeded =
            resolveAppColorScheme(palette, brightness, accentSeed: seed);
        final expected = ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
        );
        expect(seeded, expected, reason: '${palette.name}/${brightness.name}');
        expect(
          seeded.primary,
          isNot(
            brightness == Brightness.light
                ? palette.lightScheme().primary
                : palette.darkScheme().primary,
          ),
        );
      }
    }

    for (final brightness in Brightness.values) {
      final base = resolveAppColorScheme(
        kFluentPalette,
        brightness,
        highContrast: true,
      );
      expect(base.outline, base.onSurface);
      expect(base.outlineVariant, base.onSurfaceVariant);

      final seededHighContrast = resolveAppColorScheme(
        kFluentPalette,
        brightness,
        accentSeed: seed,
        highContrast: true,
      );
      expect(
        seededHighContrast,
        ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
          contrastLevel: 1.0,
        ).copyWith(
          outline: seededHighContrast.onSurface,
          outlineVariant: seededHighContrast.onSurfaceVariant,
        ),
      );
    }
  });

  test('ThemeController.effectiveScheme never drifts from the app theme', () async {
    final controller = ThemeController.instance;
    const seed = Color(0xFFE85C9A);

    for (final palette in kAllPalettes) {
      await controller.setPalette(palette);
      for (final mode in [BrightnessMode.light, BrightnessMode.dark]) {
        await controller.setBrightnessMode(mode);
        final brightness = controller.effectiveBrightness;
        expect(brightness, mode == BrightnessMode.light
            ? Brightness.light
            : Brightness.dark);

        // Baseline palette.
        await controller.setAmoled(false);
        await controller.setHighContrast(false);
        await controller.setAccentSeed(null);
        expect(controller.effectiveScheme, createAppTheme(controller).colorScheme);
        expect(controller.effectiveScheme,
            resolveAppColorScheme(palette, brightness));

        // Custom accent.
        await controller.setAccentSeed(seed);
        expect(controller.effectiveScheme, createAppTheme(controller).colorScheme);

        // High contrast without accent.
        await controller.setAccentSeed(null);
        await controller.setHighContrast(true);
        expect(controller.effectiveScheme, createAppTheme(controller).colorScheme);
        expect(controller.effectiveScheme.outline, controller.effectiveScheme.onSurface);

        // AMOLED on top of high contrast in dark mode.
        await controller.setHighContrast(false);
        await controller.setAmoled(true);
        expect(controller.effectiveScheme, createAppTheme(controller).colorScheme);
        if (brightness == Brightness.dark) {
          expect(controller.effectiveScheme.surface, Colors.black);
        } else {
          expect(controller.effectiveScheme.surface, isNot(Colors.black));
        }
        await controller.setAmoled(false);
      }
    }
  });

  test('appearance preferences load from disk and survive a restart', () async {
    SharedPreferences.setMockInitialValues({
      'theme_name': 'Rose Aurora',
      'brightness_mode': BrightnessMode.dark.index,
      'appearance_translucency': false,
      'appearance_reduce_motion': true,
      'appearance_animated_artwork': false,
      'appearance_amoled': true,
      'appearance_high_contrast': true,
      'appearance_accent_seed': 0xFF1E88E5,
      'appearance_player_layout': 'immersive',
    });
    final controller = ThemeController.instance;
    controller.resetForTest();
    await controller.initialize();

    expect(controller.palette.name, 'Rose Aurora');
    expect(controller.brightnessMode, BrightnessMode.dark);
    expect(controller.translucent, isFalse);
    expect(controller.reduceMotion, isTrue);
    expect(controller.animatedArtwork, isFalse);
    expect(controller.amoled, isTrue);
    expect(controller.highContrast, isTrue);
    expect(controller.accentSeed, const Color(0xFF1E88E5));
    expect(controller.playerLayout, 'immersive');
    expect(controller.effectiveScheme.surface, Colors.black);

    // Mutations are written back immediately.
    await controller.setTheme('Ocean Blue');
    await controller.setBrightnessMode(BrightnessMode.light);
    await controller.setAmoled(false);
    await controller.setHighContrast(false);
    await controller.setAccentSeed(null);
    await controller.setTranslucent(true);
    await controller.setReduceMotion(false);
    await controller.setAnimatedArtwork(true);
    await controller.setPlayerLayout('compact');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_name'), 'Ocean Blue');
    expect(prefs.getInt('brightness_mode'), BrightnessMode.light.index);
    expect(prefs.getBool('appearance_amoled'), isFalse);
    expect(prefs.getBool('appearance_high_contrast'), isFalse);
    expect(prefs.containsKey('appearance_accent_seed'), isFalse);
    expect(prefs.getBool('appearance_translucency'), isTrue);
    expect(prefs.getBool('appearance_reduce_motion'), isFalse);
    expect(prefs.getBool('appearance_animated_artwork'), isTrue);
    expect(prefs.getString('appearance_player_layout'), 'compact');

    // Simulated restart reads the newly written values.
    controller.resetForTest();
    await controller.initialize();
    expect(controller.palette.name, 'Ocean Blue');
    expect(controller.brightnessMode, BrightnessMode.light);
    expect(controller.playerLayout, 'compact');
    expect(controller.accentSeed, isNull);
  });

  test('every player layout persists and unknown values fall back safely', () async {
    final controller = ThemeController.instance;
    for (final layout in [
      'signature',
      'immersive',
      'minimal',
      'material',
      'compact',
    ]) {
      await controller.setPlayerLayout(layout);
      expect(controller.playerLayout, layout);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('appearance_player_layout'), layout);

      controller.resetForTest();
      await controller.initialize();
      expect(controller.playerLayout, layout);
    }

    await controller.setPlayerLayout('bogus');
    expect(controller.playerLayout, 'signature');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('appearance_player_layout'), 'signature');

    SharedPreferences.setMockInitialValues({
      'appearance_player_layout': 'bogus',
      'theme_name': 'No Such Theme',
      'brightness_mode': 42,
    });
    controller.resetForTest();
    await controller.initialize();
    expect(controller.playerLayout, 'signature');
    expect(controller.palette.name, 'ytm-rs Studio');
    expect(controller.brightnessMode, BrightnessMode.system);
  });

  test('normalizePlayerLayout keeps known ids and falls back to signature', () {
    expect(normalizePlayerLayout('immersive'), 'immersive');
    expect(normalizePlayerLayout('material'), 'material');
    expect(normalizePlayerLayout('nope'), 'signature');
    expect(normalizePlayerLayout(''), 'signature');
  });

  test('primary/onPrimary contrast holds across accent and high-contrast schemes', () {
    double ratio(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      return la > lb ? (la + .05) / (lb + .05) : (lb + .05) / (la + .05);
    }

    const seeds = [Color(0xFF6A5AE0), Color(0xFFE85C9A), Color(0xFFF0A03A)];
    for (final brightness in Brightness.values) {
      for (final seed in seeds) {
        for (final hc in [false, true]) {
          final scheme = resolveAppColorScheme(
            kStudioPalette,
            brightness,
            accentSeed: seed,
            highContrast: hc,
          );
          expect(ratio(scheme.primary, scheme.onPrimary),
              greaterThanOrEqualTo(4.5));
          expect(ratio(scheme.surface, scheme.onSurface),
              greaterThanOrEqualTo(4.5));
        }
      }
    }
  });
}
