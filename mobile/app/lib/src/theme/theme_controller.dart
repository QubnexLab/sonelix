/// Theme controller for managing the active theme and brightness mode.
library;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'palettes.dart';
import 'dev_design_overrides.dart';

/// Keys for shared preferences storage.
const String _kThemeNameKey = 'theme_name';
const String _kBrightnessKey = 'brightness_mode';

/// Brightness mode preference.
enum BrightnessMode {
  system,
  light,
  dark,
}

/// Controller for the app's theme state.
///
/// Manages:
/// - Selected theme palette (one of [kAllPalettes])
/// - Brightness mode (system/light/dark)
/// - Persistence via [SharedPreferences]
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController _instance = ThemeController._();

  /// Singleton instance.
  static ThemeController get instance => _instance;

  ThemePalette _palette = kStudioPalette;
  BrightnessMode _brightnessMode = BrightnessMode.system;
  bool _initialized = false;
  bool _translucent = true;
  bool _reduceMotion = false;
  bool _animatedArtwork = true;
  bool _amoled = false;
  bool _highContrast = false;
  Color? _accentSeed;
  String _playerLayout = 'signature';
  bool get animatedArtwork => _animatedArtwork;
  bool get translucent => _translucent;
  bool get reduceMotion => _reduceMotion;
  bool get amoled => _amoled;
  bool get highContrast => _highContrast;
  Color? get accentSeed => _accentSeed;
  String get playerLayout => _playerLayout;

  /// Current theme palette.
  ThemePalette get palette => _palette;

  /// Current brightness mode.
  BrightnessMode get brightnessMode => _brightnessMode;

  /// Whether the controller has been initialized.
  bool get initialized => _initialized;

  /// Current effective brightness (resolved against system).
  Brightness get effectiveBrightness {
    switch (_brightnessMode) {
      case BrightnessMode.light:
        return Brightness.light;
      case BrightnessMode.dark:
        return Brightness.dark;
      case BrightnessMode.system:
        return WidgetsBinding.instance.platformDispatcher.platformBrightness;
    }
  }

  /// Current light [ColorScheme].
  ColorScheme get lightScheme => _palette.lightScheme();

  /// Current dark [ColorScheme].
  ColorScheme get darkScheme => _palette.darkScheme();

  /// Current effective [ColorScheme], matching actual app theme resolution.
  ColorScheme get effectiveScheme {
    final brightness = effectiveBrightness;
    var scheme = brightness == Brightness.light ? lightScheme : darkScheme;
    if (_accentSeed != null) {
      scheme = ColorScheme.fromSeed(seedColor: _accentSeed!, brightness: brightness, contrastLevel: _highContrast ? 1.0 : 0.0);
    } else if (_highContrast) {
      scheme = ColorScheme.fromSeed(seedColor: scheme.primary, brightness: brightness, contrastLevel: 1.0);
    }
    if (_amoled && brightness == Brightness.dark) {
      scheme = scheme.copyWith(surface: Colors.black);
    }
    if (DevDesignOverrides.active) {
      final seed = Color(DevDesignOverrides.seedColor);
      scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
      if (DevDesignOverrides.amoled && brightness == Brightness.dark) {
        scheme = scheme.copyWith(surface: Colors.black);
      }
    }
    return scheme;
  }

  /// Initialize the controller from stored preferences.
  Future<void> initialize() async {
    if (_initialized) return;

    final prefs = await SharedPreferences.getInstance();
    _translucent = prefs.getBool('appearance_translucency') ?? true;
    _reduceMotion = prefs.getBool('appearance_reduce_motion') ?? false;
    _animatedArtwork = prefs.getBool('appearance_animated_artwork') ?? true;
    _amoled = prefs.getBool('appearance_amoled') ?? false;
    _highContrast = prefs.getBool('appearance_high_contrast') ?? false;
    final accent = prefs.getInt('appearance_accent_seed');
    _accentSeed = accent == null ? null : Color(accent);
    _playerLayout = prefs.getString('appearance_player_layout') ?? 'signature';
    final themeName = prefs.getString(_kThemeNameKey);
    final brightnessIndex = prefs.getInt(_kBrightnessKey);

    if (themeName != null) {
      final palette = getPaletteByName(themeName);
      if (palette != null) {
        _palette = palette;
      }
    }

    if (brightnessIndex != null &&
        brightnessIndex >= 0 &&
        brightnessIndex < BrightnessMode.values.length) {
      _brightnessMode = BrightnessMode.values[brightnessIndex];
    }

    _initialized = true;
    notifyListeners();
  }

  /// Set the theme palette by name.
  Future<void> setTranslucent(bool enabled) async {
    _translucent = enabled;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('appearance_translucency', enabled);
  }

  Future<void> setReduceMotion(bool enabled) async {
    _reduceMotion = enabled;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('appearance_reduce_motion', enabled);
  }

  Future<void> setAnimatedArtwork(bool enabled) async {
    _animatedArtwork = enabled;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('appearance_animated_artwork', enabled);
  }

  Future<void> setAmoled(bool enabled) async {
    _amoled = enabled;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('appearance_amoled', enabled);
  }

  Future<void> setHighContrast(bool enabled) async {
    _highContrast = enabled;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('appearance_high_contrast', enabled);
  }

  Future<void> setAccentSeed(Color? color) async {
    _accentSeed = color;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (color == null) {
      await prefs.remove('appearance_accent_seed');
    } else {
      await prefs.setInt('appearance_accent_seed', color.toARGB32());
    }
  }

  Future<void> setPlayerLayout(String layout) async {
    const allowed = {'signature', 'immersive', 'minimal', 'material', 'compact'};
    _playerLayout = allowed.contains(layout) ? layout : 'signature';
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('appearance_player_layout', _playerLayout);
  }

  Future<void> setTheme(String name) async {
    final palette = getPaletteByName(name);
    if (palette == null) return;

    _palette = palette;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeNameKey, name);
    notifyListeners();
  }

  /// Set the theme palette directly.
  Future<void> setPalette(ThemePalette palette) async {
    _palette = palette;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeNameKey, palette.name);
    notifyListeners();
  }

  /// Set the brightness mode.
  Future<void> setBrightnessMode(BrightnessMode mode) async {
    _brightnessMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kBrightnessKey, mode.index);
    notifyListeners();
  }

  /// Toggle between light and dark (skips system).
  Future<void> toggleBrightness() async {
    // System mode follows the OS, so toggle away from what is actually shown
    // instead of always landing on dark.
    final target = effectiveBrightness == Brightness.dark
        ? BrightnessMode.light
        : BrightnessMode.dark;
    await setBrightnessMode(target);
  }

  /// Get all available theme names.
  List<String> get availableThemeNames =>
      kAllPalettes.map((p) => p.name).toList();

  /// Get the current theme's name.
  String get currentThemeName => _palette.name;

  /// Get the current brightness mode as a user-facing string.
  String get brightnessModeLabel {
    switch (_brightnessMode) {
      case BrightnessMode.system:
        return 'System';
      case BrightnessMode.light:
        return 'Light';
      case BrightnessMode.dark:
        return 'Dark';
    }
  }
}

/// Extension on [BuildContext] for easy access to theme controller.
extension ThemeControllerContext on BuildContext {
  /// The app's theme controller.
  ThemeController get themeController => ThemeController.instance;

  /// Current effective color scheme.
  ColorScheme get colorScheme => themeController.effectiveScheme;

  /// Current theme palette.
  ThemePalette get themePalette => themeController.palette;

  /// Whether the current theme is dark.
  bool get isDark => effectiveBrightness == Brightness.dark;

  /// Current effective brightness.
  Brightness get effectiveBrightness => themeController.effectiveBrightness;
}
