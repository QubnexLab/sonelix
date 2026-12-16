/// App theme configuration and [MaterialApp] theme builder.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';
import 'palettes.dart';
import 'theme_controller.dart';
import 'dev_design_overrides.dart';
import 'theme_resolution.dart';

export 'theme_resolution.dart';

/// Keep system-bar icons readable even on screens without an AppBar.
SystemUiOverlayStyle sonelixSystemUiOverlay(ThemeData theme) {
  final icons = theme.brightness == Brightness.light
      ? Brightness.dark : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: theme.brightness,
    statusBarIconBrightness: icons,
    systemNavigationBarColor: theme.scaffoldBackgroundColor,
    systemNavigationBarIconBrightness: icons,
  );
}

/// Build the [ThemeData] for the given [ThemePalette] and [Brightness].
ThemeData buildTheme(ThemePalette palette, Brightness brightness, {Color? accentSeed, bool amoled = false, bool highContrast = false}) {
  final scheme = resolveAppColorScheme(palette, brightness, accentSeed: accentSeed, amoled: amoled, highContrast: highContrast);
  final radius = DevDesignOverrides.active ? DevDesignOverrides.cornerRadius : RadiusTokens.lg;
  final amoledDark = amoled && brightness == Brightness.dark;
  final scaffold = amoledDark
      ? Colors.black
      : (brightness == Brightness.light
          ? palette.backgroundLight ?? scheme.surface
          : palette.backgroundDark ?? scheme.surface);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.standard,
    scaffoldBackgroundColor: scaffold,
    canvasColor: scaffold,
    brightness: brightness,

    // Typography - use our custom scale
    textTheme: _buildTextTheme(scheme).apply(
      fontSizeFactor: DevDesignOverrides.active ? DevDesignOverrides.fontScale : 1.0,
    ),

    // App bar theme
    appBarTheme: AppBarTheme(
      systemOverlayStyle: brightness == Brightness.light
          ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      backgroundColor: scaffold,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      centerTitle: false,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TypographyTokens.titleLarge.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
    ),

    // Navigation bar theme (phone)
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return TypographyTokens.labelSmall.copyWith(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w600,
          );
        }
        return TypographyTokens.labelSmall.copyWith(
          color: scheme.onSurfaceVariant,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return IconThemeData(color: scheme.onPrimaryContainer, size: 24);
        }
        return IconThemeData(color: scheme.onSurfaceVariant, size: 24);
      }),
      height: kNavBarHeight,
    ),

    // Navigation rail theme (tablet)
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primaryContainer,
      selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer, size: 24),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 24),
      selectedLabelTextStyle: TypographyTokens.labelSmall.copyWith(
        color: scheme.onPrimaryContainer,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: TypographyTokens.labelSmall.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      minWidth: kNavRailWidth,
      useIndicator: true,
    ),

    // Card theme
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shadowColor: scheme.shadow,
      elevation: ElevationTokens.level0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
      ),
      margin: const EdgeInsets.all(SpacingTokens.sm),
    ),

    // Popup menu theme
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: ElevationTokens.level3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RadiusTokens.lg),
      ),
      textStyle: TypographyTokens.labelLarge.copyWith(color: scheme.onSurface),
    ),

    // Menu theme
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RadiusTokens.lg),
          ),
        ),
      ),
    ),

    // Checkbox / radio / switch follow the resolved scheme everywhere
    checkboxTheme: CheckboxThemeData(
      side: BorderSide(color: scheme.outline, width: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(RadiusTokens.xs)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? scheme.primary : scheme.outline),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? scheme.onPrimary : scheme.outline),
      trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? scheme.primary : scheme.surfaceContainerHighest),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) ? scheme.primary : scheme.outline),
    ),

    // Elevated button theme
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: ElevationTokens.level1,
        shadowColor: scheme.shadow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RadiusTokens.full),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: SpacingTokens.xl,
          vertical: SpacingTokens.md,
        ),
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        textStyle: TypographyTokens.labelLarge,
      ),
    ),

    // Filled button theme
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RadiusTokens.full),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: SpacingTokens.xl,
          vertical: SpacingTokens.md,
        ),
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        textStyle: TypographyTokens.labelLarge,
      ),
    ),

    // Outlined button theme
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.primary,
        side: BorderSide(color: scheme.outline, width: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RadiusTokens.full),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: SpacingTokens.xl,
          vertical: SpacingTokens.md,
        ),
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        textStyle: TypographyTokens.labelLarge,
      ),
    ),

    // Text button theme
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RadiusTokens.full),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: SpacingTokens.lg,
          vertical: SpacingTokens.sm,
        ),
        minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        textStyle: TypographyTokens.labelLarge,
      ),
    ),

    // Icon button theme
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.all(scheme.onSurface),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered)) {
            return scheme.onSurface.withValues(alpha: 0.08);
          }
          if (states.contains(WidgetState.pressed)) {
            return scheme.onSurface.withValues(alpha: 0.12);
          }
          return Colors.transparent;
        }),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RadiusTokens.full),
          ),
        ),
        padding: WidgetStateProperty.all(
          const EdgeInsets.all(SpacingTokens.md),
        ),
        minimumSize: WidgetStateProperty.all(
          const Size(kMinTouchTarget, kMinTouchTarget),
        ),
      ),
    ),

    // Floating action button theme
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      elevation: ElevationTokens.level3,
      focusElevation: ElevationTokens.level4,
      hoverElevation: ElevationTokens.level4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RadiusTokens.full),
      ),
    ),

    // Chip theme
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      selectedColor: scheme.primaryContainer,
      disabledColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      labelStyle: TypographyTokens.labelMedium.copyWith(color: scheme.onSurface),
      secondaryLabelStyle: TypographyTokens.labelMedium.copyWith(color: scheme.onPrimaryContainer),
      padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md, vertical: SpacingTokens.xs),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RadiusTokens.full),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      brightness: brightness,
    ),

    // Input decoration theme
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: SpacingTokens.lg,
        vertical: SpacingTokens.md,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(RadiusTokens.md),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(RadiusTokens.md),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(RadiusTokens.md),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(RadiusTokens.md),
        borderSide: BorderSide(color: scheme.error),
      ),
      labelStyle: TypographyTokens.bodyMedium.copyWith(color: scheme.onSurfaceVariant),
      hintStyle: TypographyTokens.bodyMedium.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.6)),
      errorStyle: TypographyTokens.bodySmall.copyWith(color: scheme.error),
    ),

    // Dialog theme
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: ElevationTokens.level4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RadiusTokens.xl),
      ),
      titleTextStyle: TypographyTokens.titleLarge.copyWith(color: scheme.onSurface),
      contentTextStyle: TypographyTokens.bodyMedium.copyWith(color: scheme.onSurface),
    ),

    // Bottom sheet theme
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: ElevationTokens.level4,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RadiusTokens.xl)),
      ),
      modalBackgroundColor: scheme.surface,
      dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
      showDragHandle: true,
    ),

    // Snack bar theme
    snackBarTheme: SnackBarThemeData(
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TypographyTokens.bodyMedium.copyWith(color: scheme.onInverseSurface),
      actionTextColor: scheme.primary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RadiusTokens.md),
      ),
      elevation: ElevationTokens.level3,
    ),

    // Divider theme
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),

    // List tile theme
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: SpacingTokens.md,
        vertical: SpacingTokens.xs,
      ),
      minLeadingWidth: 40,
      minVerticalPadding: SpacingTokens.xs,
      titleTextStyle: TypographyTokens.titleMedium.copyWith(color: scheme.onSurface),
      subtitleTextStyle: TypographyTokens.bodySmall.copyWith(color: scheme.onSurfaceVariant),
      leadingAndTrailingTextStyle: TypographyTokens.bodyMedium.copyWith(color: scheme.onSurfaceVariant),
      iconColor: scheme.onSurfaceVariant,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(RadiusTokens.md)),
    ),

    // Tab bar theme
    tabBarTheme: TabBarThemeData(
      labelColor: scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: scheme.primary,
      indicatorSize: TabBarIndicatorSize.label,
      labelStyle: TypographyTokens.labelLarge.copyWith(fontWeight: FontWeight.w600),
      unselectedLabelStyle: TypographyTokens.labelLarge,
      dividerColor: scheme.outlineVariant,
    ),

    // Slider theme
    sliderTheme: SliderThemeData(
      activeTrackColor: scheme.primary,
      inactiveTrackColor: scheme.surfaceContainerHighest,
      thumbColor: scheme.primary,
      overlayColor: scheme.primary.withValues(alpha: 0.12),
      valueIndicatorColor: scheme.primary,
      valueIndicatorTextStyle: TypographyTokens.labelSmall.copyWith(color: scheme.onPrimary),
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
    ),

    // Progress indicator theme
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
      circularTrackColor: scheme.surfaceContainerHighest,
    ),

    // Tooltip theme
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(RadiusTokens.sm),
      ),
      textStyle: TypographyTokens.labelSmall.copyWith(color: scheme.onInverseSurface),
      padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md, vertical: SpacingTokens.sm),
      verticalOffset: 8,
    ),

    // Scrollbar theme
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) {
          return scheme.onSurfaceVariant.withValues(alpha: 0.5);
        }
        return scheme.onSurfaceVariant.withValues(alpha: 0.3);
      }),
      trackColor: WidgetStateProperty.all(Colors.transparent),
      thickness: WidgetStateProperty.all(6),
      radius: const Radius.circular(RadiusTokens.full),
      crossAxisMargin: 4,
      mainAxisMargin: 4,
    ),

    // Platform-specific overrides
    extensions: <ThemeExtension<dynamic>>[],
  );
}

/// Build a [TextTheme] from our typography tokens and the color scheme.
TextTheme _buildTextTheme(ColorScheme scheme) {
  final base = TextTheme(
    displayLarge: TypographyTokens.displayLarge.copyWith(color: scheme.onSurface),
    displayMedium: TypographyTokens.displayMedium.copyWith(color: scheme.onSurface),
    displaySmall: TypographyTokens.displaySmall.copyWith(color: scheme.onSurface),
    headlineLarge: TypographyTokens.headlineLarge.copyWith(color: scheme.onSurface),
    headlineMedium: TypographyTokens.headlineMedium.copyWith(color: scheme.onSurface),
    headlineSmall: TypographyTokens.headlineSmall.copyWith(color: scheme.onSurface),
    titleLarge: TypographyTokens.titleLarge.copyWith(color: scheme.onSurface),
    titleMedium: TypographyTokens.titleMedium.copyWith(color: scheme.onSurface),
    titleSmall: TypographyTokens.titleSmall.copyWith(color: scheme.onSurface),
    bodyLarge: TypographyTokens.bodyLarge.copyWith(color: scheme.onSurface),
    bodyMedium: TypographyTokens.bodyMedium.copyWith(color: scheme.onSurface),
    bodySmall: TypographyTokens.bodySmall.copyWith(color: scheme.onSurfaceVariant),
    labelLarge: TypographyTokens.labelLarge.copyWith(color: scheme.onSurface),
    labelMedium: TypographyTokens.labelMedium.copyWith(color: scheme.onSurface),
    labelSmall: TypographyTokens.labelSmall.copyWith(color: scheme.onSurfaceVariant),
  );

  return base.apply(
    bodyColor: scheme.onSurface,
    displayColor: scheme.onSurface,
  );
}

/// Create a [ThemeData] for the current theme controller state.
ThemeData createAppTheme(ThemeController controller) {
  return buildTheme(
    controller.palette,
    controller.effectiveBrightness,
    accentSeed: controller.accentSeed,
    amoled: controller.amoled,
    highContrast: controller.highContrast,
  );
}
