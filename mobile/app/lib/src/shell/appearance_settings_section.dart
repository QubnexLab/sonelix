/// Appearance controls shared by the settings sheet.
///
/// Kept free of updater/account dependencies so it can be rendered and tested
/// on its own. Listens to [ThemeController.instance] so every change is
/// reflected immediately, including custom accent, AMOLED and player layout.
library;

import 'package:material_ui/material_ui.dart';

import '../localization/labels.dart';
import '../player/now_playing_screen.dart' show kPlayerLayouts;
import '../theme/theme_barrel.dart';
import '../widgets/widgets_barrel.dart';

/// Theme, brightness, contrast, accent, player layout and reset controls.
class AppearanceSettingsSection extends StatelessWidget {
  const AppearanceSettingsSection({super.key});

  /// Accent swatches offered in appearance settings.
  static const accentChoices = <Color>[
    Color(0xFF6A5AE0),
    Color(0xFFE85C9A),
    Color(0xFF1E88E5),
    Color(0xFF2E9B6A),
    Color(0xFFF0A03A),
    Color(0xFFE62117),
    Color(0xFF00A3A3),
    Color(0xFF8E8E93),
  ];

  /// Defaults restored by "Reset appearance to defaults".
  static Future<void> resetToDefaults(ThemeController controller) async {
    await controller.setTheme('ytm-rs Studio');
    await controller.setBrightnessMode(BrightnessMode.system);
    await controller.setAmoled(false);
    await controller.setHighContrast(false);
    await controller.setAccentSeed(null);
    await controller.setPlayerLayout('signature');
    await controller.setTranslucent(true);
    await controller.setReduceMotion(false);
    await controller.setAnimatedArtwork(true);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) {
        final controller = ThemeController.instance;
        return SoneliSettingsGroup(
          title: tr(context, 'settings-appearance'),
          children: [
            Text(tr(context, 'ui-theme'), style: TypographyTokens.labelLarge),
            const SizedBox(height: SpacingTokens.sm),
            SizedBox(
              height: SoneliThemePreviewCard.heightFor(
                MediaQuery.textScalerOf(context),
              ),
              child: ListView.separated(
                key: const ValueKey('appearance-theme-list'),
                scrollDirection: Axis.horizontal,
                itemCount: kAllPalettes.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(width: SpacingTokens.sm),
                itemBuilder: (context, index) {
                  final p = kAllPalettes[index];
                  return SoneliThemePreviewCard(
                    key: ValueKey('theme-preview-${p.name}'),
                    palette: p,
                    label: p.name == 'YTM-RS'
                        ? tr(context, 'mobile-theme-classic')
                        : p.name,
                    selected: controller.currentThemeName == p.name,
                    brightness: controller.effectiveBrightness,
                    onTap: () => controller.setTheme(p.name),
                  );
                },
              ),
            ),
            const SizedBox(height: SpacingTokens.lg),
            Text('Brightness', style: TypographyTokens.labelLarge),
            const SizedBox(height: SpacingTokens.sm),
            SegmentedButton<BrightnessMode>(
              segments: const [
                ButtonSegment(
                  value: BrightnessMode.system,
                  label: Text('System'),
                  icon: Icon(Icons.brightness_auto_outlined),
                ),
                ButtonSegment(
                  value: BrightnessMode.light,
                  label: Text('Light'),
                  icon: Icon(Icons.light_mode_outlined),
                ),
                ButtonSegment(
                  value: BrightnessMode.dark,
                  label: Text('Dark'),
                  icon: Icon(Icons.dark_mode_outlined),
                ),
              ],
              selected: {controller.brightnessMode},
              onSelectionChanged: (selection) {
                controller.setBrightnessMode(selection.first);
              },
            ),
            SwitchListTile.adaptive(
              key: const ValueKey('appearance-amoled'),
              title: const Text('AMOLED black (dark mode)'),
              subtitle: const Text('Pure black surfaces for OLED screens'),
              value: controller.amoled,
              onChanged: controller.setAmoled,
            ),
            SwitchListTile.adaptive(
              key: const ValueKey('appearance-high-contrast'),
              title: const Text('High contrast'),
              subtitle: const Text('Stronger color contrast for readability'),
              value: controller.highContrast,
              onChanged: controller.setHighContrast,
            ),
            SwitchListTile.adaptive(
              key: const ValueKey('appearance-translucency'),
              title: Text(tr(context, 'mobile-translucency')),
              value: controller.translucent,
              onChanged: controller.setTranslucent,
            ),
            SwitchListTile.adaptive(
              key: const ValueKey('appearance-reduce-motion'),
              title: Text(tr(context, 'mobile-reduce-motion')),
              value: controller.reduceMotion,
              onChanged: controller.setReduceMotion,
            ),
            if (controller.palette == kStudioPalette)
              SwitchListTile.adaptive(
                key: const ValueKey('appearance-animated-artwork'),
                title: Text(tr(context, 'mobile-animated-artwork')),
                value: controller.animatedArtwork,
                onChanged: controller.setAnimatedArtwork,
              ),
            const SizedBox(height: SpacingTokens.sm),
            Text('Accent color', style: TypographyTokens.labelLarge),
            const SizedBox(height: SpacingTokens.sm),
            Wrap(
              spacing: SpacingTokens.sm,
              runSpacing: SpacingTokens.sm,
              children: [
                ChoiceChip(
                  key: const ValueKey('accent-default'),
                  label: const Text('Theme default'),
                  selected: controller.accentSeed == null,
                  onSelected: (_) => controller.setAccentSeed(null),
                ),
                for (final color in accentChoices)
                  _AccentDot(
                    color: color,
                    selected:
                        controller.accentSeed?.toARGB32() == color.toARGB32(),
                    onTap: () => controller.setAccentSeed(color),
                  ),
              ],
            ),
            const SizedBox(height: SpacingTokens.lg),
            Text('Now Playing layout', style: TypographyTokens.labelLarge),
            const SizedBox(height: SpacingTokens.sm),
            Wrap(
              spacing: SpacingTokens.sm,
              runSpacing: SpacingTokens.sm,
              children: [
                for (final layout in kPlayerLayouts)
                  ChoiceChip(
                    key: ValueKey('layout-chip-${layout.id}'),
                    label: Text(layout.label),
                    selected: controller.playerLayout == layout.id,
                    onSelected: (_) => controller.setPlayerLayout(layout.id),
                  ),
              ],
            ),
            const SizedBox(height: SpacingTokens.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('appearance-reset'),
                onPressed: () => resetToDefaults(controller),
                icon: const Icon(Icons.restart_alt),
                label: const Text('Reset appearance to defaults'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Dark check mark on light accents, white on dark accents, so the selected
    // indicator stays legible for every swatch and theme.
    final checkColor =
        color.computeLuminance() > 0.45 ? Colors.black : Colors.white;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Accent color #${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? scheme.onSurface : Colors.transparent,
              width: 2,
            ),
          ),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: selected
                ? Icon(Icons.check, size: 16, color: checkColor)
                : null,
          ),
        ),
      ),
    );
  }
}
