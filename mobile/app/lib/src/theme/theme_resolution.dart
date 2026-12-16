/// Resolves the actual [ColorScheme] for a palette and the user's appearance
/// settings (accent seed, high contrast, AMOLED, debug-only design overrides).
library;

import 'package:material_ui/material_ui.dart';

import 'dev_design_overrides.dart';
import 'palettes.dart';

/// Apply pure-black OLED surfaces while keeping elevated tiers distinguishable.
ColorScheme applyAmoledScheme(ColorScheme scheme) {
  return scheme.copyWith(
    surface: Colors.black,
    surfaceDim: Colors.black,
    surfaceContainerLowest: Colors.black,
    surfaceContainerLow: const Color(0xFF0B0B0B),
    surfaceContainer: const Color(0xFF101010),
    surfaceContainerHigh: const Color(0xFF151515),
    surfaceContainerHighest: const Color(0xFF1C1C1C),
  );
}

/// Resolve the actual [ColorScheme] used by the app.
///
/// Both [buildTheme] and `ThemeController.effectiveScheme` call this so the
/// controller's advertised scheme can never drift from the rendered theme.
ColorScheme resolveAppColorScheme(
  ThemePalette palette,
  Brightness brightness, {
  Color? accentSeed,
  bool amoled = false,
  bool highContrast = false,
}) {
  var scheme = brightness == Brightness.light
      ? palette.lightScheme()
      : palette.darkScheme();

  if (accentSeed != null) {
    scheme = ColorScheme.fromSeed(
      seedColor: accentSeed,
      brightness: brightness,
      contrastLevel: highContrast ? 1.0 : 0.0,
    );
  } else if (highContrast) {
    scheme = ColorScheme.fromSeed(
      seedColor: scheme.primary,
      brightness: brightness,
      contrastLevel: 1.0,
    );
  }

  if (highContrast) {
    scheme = scheme.copyWith(
      outline: scheme.onSurface,
      outlineVariant: scheme.onSurfaceVariant,
    );
  }

  if (amoled && brightness == Brightness.dark) {
    scheme = applyAmoledScheme(scheme);
  }

  if (DevDesignOverrides.active) {
    final seed = Color(DevDesignOverrides.seedColor);
    scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    if (DevDesignOverrides.amoled && brightness == Brightness.dark) {
      scheme = applyAmoledScheme(scheme);
    }
  }
  return scheme;
}
