/// Color palettes for all built-in themes.
///
/// Each theme provides a complete light and dark color scheme following
/// Material 3 color roles. Themes are:
/// 1. YTM-RS (brand) - Deep red/black aesthetic
/// 2. Apple Music - Pink/white with vibrant accents
/// 3. Material 3 Baseline - Google's default M3 palette
/// 4. Fluent - Microsoft's blue/system neutrals
/// 5. Spicy - Warm orange/terracotta
/// 6. Classic - Neutral grayscale with blue accent
library;

import 'package:material_ui/material_ui.dart';

/// Base color scheme builder for a theme.
///
/// Provides both light and dark variants from a seed color and optional
/// overrides for specific color roles.
class ThemePalette {
  const ThemePalette({
    required this.name,
    required this.seedLight,
    required this.seedDark,
    this.titleSize = 24,
    this.artistSize = 16,
    this.titleAlignment = TextAlign.center,
    this.coverRadius = 8,
    this.coverMaxSize = 280,
    this.coverShadow = 0.3,
    this.coverBlur = 24,
    this.gradientAcross = false,
    this.primaryLight,
    this.primaryDark,
    this.secondaryLight,
    this.secondaryDark,
    this.tertiaryLight,
    this.tertiaryDark,
    this.surfaceLight,
    this.surfaceDark,
    this.backgroundLight,
    this.backgroundDark,
    this.errorLight,
    this.errorDark,
  });

  final String name;
  final Color seedLight;
  final Color seedDark;
  // Compact-screen equivalents of cover and now_playing in assets/themes/presets.
  final double titleSize;
  final double artistSize;
  final TextAlign titleAlignment;
  final double coverRadius;
  final double coverMaxSize;
  final double coverShadow;
  final double coverBlur;
  final bool gradientAcross;

  // Optional overrides for specific roles
  final Color? primaryLight;
  final Color? primaryDark;
  final Color? secondaryLight;
  final Color? secondaryDark;
  final Color? tertiaryLight;
  final Color? tertiaryDark;
  final Color? surfaceLight;
  final Color? surfaceDark;
  final Color? backgroundLight;
  final Color? backgroundDark;
  final Color? errorLight;
  final Color? errorDark;

  /// Build the light [ColorScheme] from this palette.
  ColorScheme lightScheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedLight,
      brightness: Brightness.light,
    );
    return _applyOverrides(scheme, true);
  }

  /// Build the dark [ColorScheme] from this palette.
  ColorScheme darkScheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedDark,
      brightness: Brightness.dark,
    );
    return _applyOverrides(scheme, false);
  }

  ColorScheme _applyOverrides(ColorScheme scheme, bool isLight) {
    return scheme.copyWith(
      primary: isLight ? primaryLight : primaryDark ?? scheme.primary,
      secondary: isLight ? secondaryLight : secondaryDark ?? scheme.secondary,
      tertiary: isLight ? tertiaryLight : tertiaryDark ?? scheme.tertiary,
      surface: isLight ? surfaceLight : surfaceDark ?? scheme.surface,
      error: isLight ? errorLight : errorDark ?? scheme.error,
      onPrimary: isLight ? _onColor(primaryLight ?? scheme.primary) : _onColor(primaryDark ?? scheme.primary),
      onSecondary: isLight ? _onColor(secondaryLight ?? scheme.secondary) : _onColor(secondaryDark ?? scheme.secondary),
      onSurface: isLight ? _onColor(surfaceLight ?? scheme.surface) : _onColor(surfaceDark ?? scheme.surface),
      onError: isLight ? _onColor(errorLight ?? scheme.error) : _onColor(errorDark ?? scheme.error),
    );
  }

  Color _onColor(Color color) {
    // Return white or black based on luminance for accessibility
    // Pick whichever has the higher WCAG contrast against the actual fill.
    return color.computeLuminance() > 0.17913 ? Colors.black : Colors.white;
  }
}

/// 1. YTM-RS Brand Theme
/// Deep red (#E62117) on near-black (#121212) for dark, white for light.
const ThemePalette kYtmRsPalette = ThemePalette(
  name: 'YTM-RS',
  titleSize: 28, artistSize: 17, titleAlignment: TextAlign.start,
  coverRadius: 12, coverBlur: 60, coverShadow: 0.55,
  seedLight: Color(0xFFE62117),
  seedDark: Color(0xFFE62117),
  primaryLight: Color(0xFFE62117),
  primaryDark: Color(0xFFFF6B5B),
  secondaryLight: Color(0xFFBF1E16),
  secondaryDark: Color(0xFFFF8A7A),
  tertiaryLight: Color(0xFF1E1E1E),
  tertiaryDark: Color(0xFF2A2A2A),
  surfaceLight: Color(0xFFFFFFFF),
  surfaceDark: Color(0xFF1E1E1E),
  backgroundLight: Color(0xFFF5F5F5),
  backgroundDark: Color(0xFF121212),
  errorLight: Color(0xFFBA1A1A),
  errorDark: Color(0xFFFFB4AB),
);

/// 2. Apple Music Theme
/// Vibrant pink (#FA2373) on white / near-black.
const ThemePalette kAppleMusicPalette = ThemePalette(
  name: 'Apple Music',
  titleSize: 20, artistSize: 20, titleAlignment: TextAlign.start,
  coverRadius: 12, coverMaxSize: 200,
  seedLight: Color(0xFFFA2373),
  seedDark: Color(0xFFFF458A),
  primaryLight: Color(0xFFFA2373),
  primaryDark: Color(0xFFFF458A),
  secondaryLight: Color(0xFFD0185D),
  secondaryDark: Color(0xFFFF7AB0),
  tertiaryLight: Color(0xFF1D1D1F),
  tertiaryDark: Color(0xFF2C2C2E),
  surfaceLight: Color(0xFFFFFFFF),
  surfaceDark: Color(0xFF1C1C1E),
  backgroundLight: Color(0xFFF5F5F7),
  backgroundDark: Color(0xFF000000),
  errorLight: Color(0xFFFF3B30),
  errorDark: Color(0xFFFF453A),
);

/// 3. Material 3 Baseline Theme
/// Google's default M3 blue palette.
const ThemePalette kMaterial3Palette = ThemePalette(
  name: 'Material 3',
  seedLight: Color(0xFF6750A4),
  seedDark: Color(0xFFD0BCFF),
  // Use M3 defaults (no overrides)
);

/// 4. Fluent Theme
/// Microsoft's blue (#0078D4) with neutral grays.
const ThemePalette kFluentPalette = ThemePalette(
  name: 'Fluent',
  titleSize: 28, artistSize: 14, coverShadow: 0.4,
  seedLight: Color(0xFF0078D4),
  seedDark: Color(0xFF60CDFF),
  primaryLight: Color(0xFF0078D4),
  primaryDark: Color(0xFF60CDFF),
  secondaryLight: Color(0xFF005A9E),
  secondaryDark: Color(0xFF8ED6FF),
  tertiaryLight: Color(0xFF323130),
  tertiaryDark: Color(0xFF3B3A39),
  surfaceLight: Color(0xFFFFFFFF),
  surfaceDark: Color(0xFF1B1A19),
  backgroundLight: Color(0xFFFAFAFA),
  backgroundDark: Color(0xFF201F1E),
  errorLight: Color(0xFFA4262C),
  errorDark: Color(0xFFFF8A8C),
);

/// 5. Spicy Theme
/// Warm terracotta/orange palette.
const ThemePalette kSpicyPalette = ThemePalette(
  name: 'Spicy',
  titleSize: 33, artistSize: 23, coverBlur: 20, coverShadow: 0.271,
  seedLight: Color(0xFFE85D04),
  seedDark: Color(0xFFFF8C42),
  primaryLight: Color(0xFFE85D04),
  primaryDark: Color(0xFFFF8C42),
  secondaryLight: Color(0xFFC44703),
  secondaryDark: Color(0xFFFFAB6B),
  tertiaryLight: Color(0xFF7A2E0E),
  tertiaryDark: Color(0xFF8B4513),
  surfaceLight: Color(0xFFFFF8F0),
  surfaceDark: Color(0xFF2D1B10),
  backgroundLight: Color(0xFFFFF3E8),
  backgroundDark: Color(0xFF1A0D05),
  errorLight: Color(0xFFBA1A1A),
  errorDark: Color(0xFFFFB4AB),
);

/// 6. Classic Theme
/// Neutral grayscale with blue accent - clean and timeless.
const ThemePalette kClassicPalette = ThemePalette(
  name: 'Classic',
  titleSize: 28, artistSize: 17, titleAlignment: TextAlign.start,
  coverRadius: 12, coverBlur: 60, coverShadow: 0.55, gradientAcross: true,
  seedLight: Color(0xFF1976D2),
  seedDark: Color(0xFF90CAF9),
  primaryLight: Color(0xFF1976D2),
  primaryDark: Color(0xFF90CAF9),
  secondaryLight: Color(0xFF546E7A),
  secondaryDark: Color(0xFFB0BEC5),
  tertiaryLight: Color(0xFF37474F),
  tertiaryDark: Color(0xFF455A64),
  surfaceLight: Color(0xFFFFFFFF),
  surfaceDark: Color(0xFF263238),
  backgroundLight: Color(0xFFFAFAFA),
  backgroundDark: Color(0xFF1E1E1E),
  errorLight: Color(0xFFD32F2F),
  errorDark: Color(0xFFEF5350),
);

/// 8. Midnight Violet - deep violet with soft lavender highlights.
const ThemePalette kMidnightVioletPalette = ThemePalette(
  name: 'Midnight Violet',
  titleSize: 26, artistSize: 16, titleAlignment: TextAlign.start,
  coverRadius: 16, coverShadow: 0.35, coverBlur: 36,
  seedLight: Color(0xFF6D4CFF),
  seedDark: Color(0xFFB9A7FF),
  primaryLight: Color(0xFF5B3FE0),
  primaryDark: Color(0xFFCCBEFF),
  secondaryLight: Color(0xFF7A5AF8),
  secondaryDark: Color(0xFFD8CCFF),
  surfaceLight: Color(0xFFFCFAFF),
  surfaceDark: Color(0xFF17132A),
  backgroundLight: Color(0xFFF6F2FF),
  backgroundDark: Color(0xFF0F0B1D),
);

/// 9. Rose Aurora - rose/magenta with warm dusk tones.
const ThemePalette kRoseAuroraPalette = ThemePalette(
  name: 'Rose Aurora',
  titleSize: 24, artistSize: 16, titleAlignment: TextAlign.start,
  coverRadius: 18, coverShadow: 0.30, coverBlur: 30,
  seedLight: Color(0xFFE85C9A),
  seedDark: Color(0xFFFFA9C9),
  primaryLight: Color(0xFFD94A8B),
  primaryDark: Color(0xFFFFB3D1),
  secondaryLight: Color(0xFFB63D73),
  secondaryDark: Color(0xFFFFC7DD),
  surfaceLight: Color(0xFFFFFBFD),
  surfaceDark: Color(0xFF26141D),
  backgroundLight: Color(0xFFFFF5F8),
  backgroundDark: Color(0xFF170C12),
);

/// 10. Ocean Blue - calm blue/teal inspired by ocean surfaces.
const ThemePalette kOceanBluePalette = ThemePalette(
  name: 'Ocean Blue',
  titleSize: 24, artistSize: 16, coverRadius: 14, coverShadow: 0.28,
  seedLight: Color(0xFF1E88E5),
  seedDark: Color(0xFF8CC8FF),
  primaryLight: Color(0xFF1976D2),
  primaryDark: Color(0xFF9DD2FF),
  secondaryLight: Color(0xFF0F6A8F),
  secondaryDark: Color(0xFF7FD3E8),
  surfaceLight: Color(0xFFF9FCFF),
  surfaceDark: Color(0xFF0F1B26),
  backgroundLight: Color(0xFFF2F8FF),
  backgroundDark: Color(0xFF08121A),
);

/// 11. Emerald Forest - natural green with restrained contrast.
const ThemePalette kEmeraldForestPalette = ThemePalette(
  name: 'Emerald Forest',
  titleSize: 24, artistSize: 16, coverRadius: 14, coverShadow: 0.28,
  seedLight: Color(0xFF2E9B6A),
  seedDark: Color(0xFF8EDBB6),
  primaryLight: Color(0xFF23875B),
  primaryDark: Color(0xFF9BE3C0),
  secondaryLight: Color(0xFF4E7D63),
  secondaryDark: Color(0xFFB7D9C8),
  surfaceLight: Color(0xFFF8FCFA),
  surfaceDark: Color(0xFF12201A),
  backgroundLight: Color(0xFFF2FAF6),
  backgroundDark: Color(0xFF0A1511),
);

/// 12. Sunset Amber - warm amber/gold with readable dark surfaces.
const ThemePalette kSunsetAmberPalette = ThemePalette(
  name: 'Sunset Amber',
  titleSize: 24, artistSize: 16, coverRadius: 14, coverShadow: 0.28,
  seedLight: Color(0xFFF0A03A),
  seedDark: Color(0xFFFFCC7A),
  primaryLight: Color(0xFFD9891C),
  primaryDark: Color(0xFFFFD08A),
  secondaryLight: Color(0xFFB86A3A),
  secondaryDark: Color(0xFFFFB59A),
  surfaceLight: Color(0xFFFFFBF5),
  surfaceDark: Color(0xFF24190F),
  backgroundLight: Color(0xFFFFF7EE),
  backgroundDark: Color(0xFF171008),
);

/// 13. Monochrome - neutral grayscale with subtle contrast accents.
const ThemePalette kMonochromePalette = ThemePalette(
  name: 'Monochrome',
  titleSize: 24, artistSize: 16, coverRadius: 10, coverShadow: 0.20,
  seedLight: Color(0xFF5F6368),
  seedDark: Color(0xFFD0D4D9),
  primaryLight: Color(0xFF3C4043),
  primaryDark: Color(0xFFE3E5E8),
  secondaryLight: Color(0xFF6A6F75),
  secondaryDark: Color(0xFFBFC5CC),
  surfaceLight: Color(0xFFFFFFFF),
  surfaceDark: Color(0xFF1A1C1E),
  backgroundLight: Color(0xFFF5F5F5),
  backgroundDark: Color(0xFF101214),
);

/// All available theme palettes.
const List<ThemePalette> kAllPalettes = [
  kStudioPalette,
  kYtmRsPalette,
  kAppleMusicPalette,
  kMaterial3Palette,
  kFluentPalette,
  kSpicyPalette,
  kClassicPalette,
  kMidnightVioletPalette,
  kRoseAuroraPalette,
  kOceanBluePalette,
  kEmeraldForestPalette,
  kSunsetAmberPalette,
  kMonochromePalette,
];

const kStudioPalette = ThemePalette(
  name: 'ytm-rs Studio',
  seedLight: Color(0xff794dc4), seedDark: Color(0xffa78bfa),
  primaryLight: Color(0xffa72857), primaryDark: Color(0xffff87aa),
  surfaceLight: Color(0xffffffff), surfaceDark: Color(0xff201f31),
  backgroundLight: Color(0xfff7f7fa), backgroundDark: Color(0xff10101d),
  titleSize: 25, artistSize: 17, titleAlignment: TextAlign.start,
  coverRadius: 16, coverMaxSize: 400, coverShadow: .24,
);

/// Get a palette by name (case-insensitive).
ThemePalette? getPaletteByName(String name) {
  for (final palette in kAllPalettes) {
    if (palette.name.toLowerCase() == name.toLowerCase()) {
      return palette;
    }
  }
  return null;
}
