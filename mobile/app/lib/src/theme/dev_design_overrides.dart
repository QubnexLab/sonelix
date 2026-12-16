/// Dev/live-editor design overrides.
///
/// This file is edited by Sonelix Live Studio dashboard (Apply action).
/// Keep values valid Dart constants.
library;

import 'package:flutter/foundation.dart';

class DevDesignOverrides {
  static const bool enabled = false;
  // Never allow Live Studio overrides to leak into production/release builds.
  static bool get active => enabled && kDebugMode;
  static const int seedColor = 0xFF6A5AE0;
  static const String themeMode = 'system'; // system|light|dark
  static const double fontScale = 1.00;
  static const double cornerRadius = 20.0;
  static const double spacingScale = 1.00;
  static const double animationScale = 1.00;
  static const bool amoled = false;
}
