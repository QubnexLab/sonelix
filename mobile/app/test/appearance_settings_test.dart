import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/player/now_playing_screen.dart'
    show kPlayerLayouts;
import 'package:ytm_mobile/src/shell/appearance_settings_section.dart';
import 'package:ytm_mobile/src/theme/theme_barrel.dart';

Widget _harness({double textScale = 1.0}) {
  final theme = buildTheme(kStudioPalette, Brightness.dark);
  return MaterialApp(
    theme: theme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: const Scaffold(
      body: SingleChildScrollView(child: AppearanceSettingsSection()),
    ),
  );
}

Future<void> _pump(WidgetTester tester,
    {Size size = const Size(480, 1400), double textScale = 1.0}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_harness(textScale: textScale));
  await tester.pumpAndSettle();
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _revealThemeCard(WidgetTester tester, String name) async {
  await tester.scrollUntilVisible(
    find.byKey(ValueKey('theme-preview-$name')),
    120,
    scrollable: find.descendant(
      of: find.byKey(const ValueKey('appearance-theme-list')),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final controller = ThemeController.instance;
    controller.resetForTest();
    await controller.setBrightnessMode(BrightnessMode.dark);
  });

  testWidgets('appearance section renders every palette preview card',
      (tester) async {
    await _pump(tester, size: const Size(480, 2400));
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.byKey(const ValueKey('appearance-theme-list')), findsOneWidget);

    // The horizontal preview list builds all 13 real palette cards.
    for (final palette in kAllPalettes) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('theme-preview-${palette.name}')),
        120,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('appearance-theme-list')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(
        find.byKey(ValueKey('theme-preview-${palette.name}')),
        findsOneWidget,
        reason: 'missing preview for ${palette.name}',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a palette preview switches the theme and persists it',
      (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await _pump(tester);
      final target = kAllPalettes.firstWhere((p) => p.name == 'Rose Aurora');
      final card = find.byKey(ValueKey('theme-preview-${target.name}'));
      await _revealThemeCard(tester, target.name);

      await tester.tap(card);
      await tester.pumpAndSettle();

      final controller = ThemeController.instance;
      expect(controller.currentThemeName, 'Rose Aurora');
      expect(controller.palette, target);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_name'), 'Rose Aurora');

      expect(tester.getSemantics(card).flagsCollection.isSelected, Tristate.isTrue);
      final studioCard =
          find.byKey(const ValueKey('theme-preview-ytm-rs Studio'));
      await tester.scrollUntilVisible(
        studioCard,
        -120,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('appearance-theme-list')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(studioCard).flagsCollection.isSelected,
        Tristate.isFalse,
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets('brightness, AMOLED and high-contrast toggles update state',
      (tester) async {
    final controller = ThemeController.instance;
    await _pump(tester);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(controller.brightnessMode, BrightnessMode.light);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(controller.brightnessMode, BrightnessMode.dark);

    await _reveal(tester, find.byKey(const ValueKey('appearance-amoled')));
    await tester.tap(find.byKey(const ValueKey('appearance-amoled')));
    await tester.pumpAndSettle();
    expect(controller.amoled, isTrue);
    expect(controller.effectiveScheme.surface, Colors.black);

    await tester.tap(find.byKey(const ValueKey('appearance-high-contrast')));
    await tester.pumpAndSettle();
    expect(controller.highContrast, isTrue);

    await tester.tap(find.byKey(const ValueKey('appearance-translucency')));
    await tester.pumpAndSettle();
    expect(controller.translucent, isFalse);

    await tester.tap(find.byKey(const ValueKey('appearance-reduce-motion')));
    await tester.pumpAndSettle();
    expect(controller.reduceMotion, isTrue);

    // AMOLED / high contrast / reduce motion persist immediately.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('appearance_amoled'), isTrue);
    expect(prefs.getBool('appearance_high_contrast'), isTrue);
    expect(prefs.getBool('appearance_translucency'), isFalse);
    expect(prefs.getBool('appearance_reduce_motion'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('animated artwork switch only shows for the Studio palette',
      (tester) async {
    final controller = ThemeController.instance;
    await _pump(tester);
    await _reveal(tester,
        find.byKey(const ValueKey('appearance-animated-artwork')));
    expect(find.byKey(const ValueKey('appearance-animated-artwork')),
        findsOneWidget);

    await controller.setTheme('Ocean Blue');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('appearance-animated-artwork')),
        findsNothing);

    await controller.setTheme('ytm-rs Studio');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('appearance-animated-artwork')),
        findsOneWidget);
  });

  testWidgets('custom accent swatches apply, show selection and reset',
      (tester) async {
    final handle = tester.ensureSemantics();
    try {
      final controller = ThemeController.instance;
      await _pump(tester);
      await _reveal(tester, find.byKey(const ValueKey('accent-default')));

      final defaultChip = find.byKey(const ValueKey('accent-default'));
      expect(tester.widget<ChoiceChip>(defaultChip).selected, isTrue);

      final firstAccent = AppearanceSettingsSection.accentChoices.first;
      final accentFinder = find.byWidgetPredicate((widget) {
        if (widget is! Semantics) return false;
        final label = widget.properties.label;
        return label != null && label.startsWith('Accent color #');
      });
      expect(accentFinder, findsNWidgets(8));

      final firstDot = find.byWidgetPredicate((widget) {
        if (widget is! Semantics) return false;
        return widget.properties.label == 'Accent color #6A5AE0';
      });
      await tester.tap(firstDot);
      await tester.pumpAndSettle();

      expect(controller.accentSeed, firstAccent);
      expect(controller.effectiveScheme.primary,
          createAppTheme(controller).colorScheme.primary);
      expect(controller.effectiveScheme.primary,
          isNot(kStudioPalette.darkScheme().primary));
      expect(tester.getSemantics(firstDot).flagsCollection.isSelected, Tristate.isTrue);
      expect(tester.widget<ChoiceChip>(defaultChip).selected, isFalse);

      await tester.tap(defaultChip);
      await tester.pumpAndSettle();
      expect(controller.accentSeed, isNull);
      expect(tester.widget<ChoiceChip>(defaultChip).selected, isTrue);
    } finally {
      handle.dispose();
    }
  });

  testWidgets('player layout chips switch and persist every layout',
      (tester) async {
    final controller = ThemeController.instance;
    await _pump(tester);
    await _reveal(tester, find.byKey(const ValueKey('layout-chip-signature')));

    for (final layout in kPlayerLayouts) {
      final chip = find.byKey(ValueKey('layout-chip-${layout.id}'));
      await _reveal(tester, chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(controller.playerLayout, layout.id);
      expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('appearance_player_layout'), layout.id);
    }
  });

  testWidgets('reset appearance restores every default', (tester) async {
    final controller = ThemeController.instance;
    await controller.setTheme('Rose Aurora');
    await controller.setBrightnessMode(BrightnessMode.dark);
    await controller.setAmoled(true);
    await controller.setHighContrast(true);
    await controller.setAccentSeed(const Color(0xFFE85C9A));
    await controller.setPlayerLayout('material');
    await controller.setTranslucent(false);
    await controller.setReduceMotion(true);
    await controller.setAnimatedArtwork(false);

    await _pump(tester);
    final reset = find.byKey(const ValueKey('appearance-reset'));
    await _reveal(tester, reset);
    await tester.tap(reset);
    await tester.pumpAndSettle();

    expect(controller.palette, kStudioPalette);
    expect(controller.brightnessMode, BrightnessMode.system);
    expect(controller.amoled, isFalse);
    expect(controller.highContrast, isFalse);
    expect(controller.accentSeed, isNull);
    expect(controller.playerLayout, 'signature');
    expect(controller.translucent, isTrue);
    expect(controller.reduceMotion, isFalse);
    expect(controller.animatedArtwork, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_name'), 'ytm-rs Studio');
    expect(prefs.getString('appearance_player_layout'), 'signature');
    expect(prefs.getBool('appearance_amoled'), isFalse);
    expect(prefs.getBool('appearance_high_contrast'), isFalse);
    expect(prefs.getBool('appearance_accent_seed'), isNull);
  });

  testWidgets('appearance section survives narrow screens and 200% text',
      (tester) async {
    await _pump(
      tester,
      size: const Size(320, 640),
      textScale: 2.0,
    );
    await _reveal(tester, find.byKey(const ValueKey('appearance-reset')));
    expect(find.byKey(const ValueKey('appearance-reset')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
