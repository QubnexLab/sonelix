/// Design tokens for the ytm-rs mobile app.
///
/// These tokens define the foundational values (colors, spacing, typography, radii)
/// that all themes build upon. Each theme provides its own color palette while
/// sharing the same spacing, typography scale, and shape tokens.
library;

import 'package:material_ui/material_ui.dart';

/// Base spacing unit (4 dp). All spacing values are multiples of this.
const double _baseUnit = 4.0;

/// Spacing tokens - multiples of the base unit.
class SpacingTokens {
  const SpacingTokens._();

  static const double xs = _baseUnit; // 4
  static const double sm = _baseUnit * 2; // 8
  static const double md = _baseUnit * 3; // 12
  static const double lg = _baseUnit * 4; // 16
  static const double xl = _baseUnit * 6; // 24
  static const double xxl = _baseUnit * 8; // 32
  static const double xxxl = _baseUnit * 12; // 48
}

/// Border radius tokens.
class RadiusTokens {
  const RadiusTokens._();

  static const double none = 0;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double full = 9999;
}

/// Artwork corner radii shared by cards, rows, and hero surfaces.
class ArtworkTokens {
  const ArtworkTokens._();

  /// Small artwork inside compact track rows and the mini player.
  static const double tile = RadiusTokens.sm;

  /// Square artwork on media cards and grids.
  static const double card = RadiusTokens.lg;

  /// Large artwork on detail headers.
  static const double hero = RadiusTokens.xl;
}

/// Typography scale tokens.
///
/// Based on Material 3 type scale with small adjustments for ytm-rs.
class TypographyTokens {
  const TypographyTokens._();

  // Display styles
  static const TextStyle displayLarge = TextStyle(
    fontSize: 57,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.25,
    height: 1.12,
  );

  static const TextStyle displayMedium = TextStyle(
    fontSize: 45,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.16,
  );

  static const TextStyle displaySmall = TextStyle(
    fontSize: 36,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.22,
  );

  // Headline styles
  static const TextStyle headlineLarge = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 1.25,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 1.29,
  );

  static const TextStyle headlineSmall = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 1.33,
  );

  // Title styles
  static const TextStyle titleLarge = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: 1.27,
  );

  static const TextStyle titleMedium = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.15,
    height: 1.50,
  );

  static const TextStyle titleSmall = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.1,
    height: 1.43,
  );

  // Body styles
  static const TextStyle bodyLarge = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.5,
    height: 1.50,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.25,
    height: 1.43,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.4,
    height: 1.33,
  );

  // Label styles
  static const TextStyle labelLarge = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.1,
    height: 1.43,
  );

  static const TextStyle labelMedium = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
    height: 1.33,
  );

  static const TextStyle labelSmall = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
    height: 1.45,
  );
}

/// Elevation tokens for shadows.
class ElevationTokens {
  const ElevationTokens._();

  static const double level0 = 0;
  static const double level1 = 1;
  static const double level2 = 3;
  static const double level3 = 6;
  static const double level4 = 8;
  static const double level5 = 12;
}

/// Animation duration tokens.
class DurationTokens {
  const DurationTokens._();

  static const Duration instant = Duration.zero;
  static const Duration fast = Duration(milliseconds: 100);
  static const Duration medium = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 300);
  static const Duration slower = Duration(milliseconds: 500);
}

/// Breakpoint tokens for responsive layout.
class BreakpointTokens {
  const BreakpointTokens._();

  /// Phone breakpoint: < 720 dp
  static const double phone = 720;

  /// Tablet breakpoint: >= 720 dp
  static const double tablet = 720;

  /// Desktop breakpoint: >= 1024 dp
  static const double desktop = 1024;
}

/// Touch target minimum size (48 dp per Material guidelines).
const double kMinTouchTarget = 48.0;

/// Standard app bar height.
const double kAppBarHeight = 56.0;

/// Mini player height when collapsed.
const double kMiniPlayerHeight = 72.0;

/// Navigation bar height (phone).
const double kNavBarHeight = 64.0;

/// Navigation rail width (tablet).
const double kNavRailWidth = 80.0;