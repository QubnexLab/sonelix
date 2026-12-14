import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/theme/palettes.dart';
import 'package:ytm_mobile/src/theme/theme.dart';

void main() {
  test('player presets retain upstream cover and caption differences', () {
    expect(kAppleMusicPalette.coverMaxSize, 200);
    expect(kYtmRsPalette.titleAlignment, TextAlign.start);
    expect(kFluentPalette.coverRadius, 8);
    expect(kSpicyPalette.titleSize, greaterThan(kYtmRsPalette.titleSize));
    expect(kClassicPalette.gradientAcross, isTrue);
  });

  test('system bars contrast with the app surface in both modes', () {
    for (final brightness in Brightness.values) {
      final theme = buildTheme(kStudioPalette, brightness);
      final style = sonelixSystemUiOverlay(theme);
      final icons = brightness == Brightness.light ? Brightness.dark : Brightness.light;
      expect(style.statusBarIconBrightness, icons);
      expect(style.systemNavigationBarIconBrightness, icons);
      expect(style.systemNavigationBarColor, theme.scaffoldBackgroundColor);
    }
  });

  test('primary button text meets normal-text contrast in both modes', () {
    for (final palette in kAllPalettes) {
      for (final scheme in [palette.lightScheme(), palette.darkScheme()]) {
        final a = scheme.primary.computeLuminance();
        final b = scheme.onPrimary.computeLuminance();
        final ratio = a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
        expect(ratio, greaterThanOrEqualTo(4.5), reason: palette.name);
      }
    }
  });
}
