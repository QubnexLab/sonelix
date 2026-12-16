/// Shared settings sheet: account, theme and brightness.
///
/// Shown from the tablet navigation rail and from the Library app bar, so the
/// phone layout can reach it too.
library;

import 'package:material_ui/material_ui.dart';

import '../data/auth_controller.dart';
import '../audio/audio_handler.dart';
import '../localization/labels.dart';
import '../theme/theme_barrel.dart';
import '../update/update_settings_section.dart';

/// Open the settings sheet.
void showSettingsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => AnimatedBuilder(
      animation: Listenable.merge([
        ThemeController.instance,
        AuthController.instance,
      ]),
      builder: (context, _) {
        final controller = ThemeController.instance;
        final account = AuthController.instance.account;
        final player = playerControllerOrNull;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              SpacingTokens.lg,
              0,
              SpacingTokens.lg,
              SpacingTokens.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(tr(context, 'settings-title'), style: Theme.of(context).textTheme.headlineLarge
                    ?.copyWith(fontSize: 34, fontWeight: FontWeight.bold)),
                if (account != null) ...[
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundImage: account.photo != null
                            ? NetworkImage(account.photo!)
                            : null,
                        child: account.photo == null
                            ? const Icon(Icons.person)
                            : null,
                      ),
                      const SizedBox(width: SpacingTokens.sm),
                      Expanded(
                        child: Text(
                          account.name ?? 'Signed in',
                          style: TypographyTokens.bodyMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SpacingTokens.sm),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.logout),
                    label: const Text('Sign out'),
                    onPressed: AuthController.instance.busy
                        ? null
                        : () => AuthController.instance.signOut(),
                  ),
                ],
                if (player != null) ...[
                  _SettingsGroup(title: tr(context, 'settings-playback'), children: [
                  StreamBuilder<double>(
                    stream: player.speedStream,
                    initialData: player.speed,
                    builder: (context, snapshot) => ListTile(
                      title: Text(tr(context, 'settings-speed')),
                      trailing: PopupMenuButton<double>(
                        tooltip: tr(context, 'settings-speed'),
                        initialValue: snapshot.data,
                        onSelected: player.setSpeed,
                        itemBuilder: (_) => [
                          for (final rate in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                            PopupMenuItem(value: rate, child: Text('${rate}x')),
                        ],
                        child: Text('${snapshot.data}x'),
                      ),
                    ),
                  ),
                  ValueListenableBuilder<Duration?>(
                    valueListenable: player.sleepAfter,
                    builder: (context, duration, _) => ListTile(
                      title: Text(tr(context, 'player-sleep-timer')),
                      trailing: PopupMenuButton<int>(
                        tooltip: tr(context, 'player-sleep-timer'),
                        initialValue: duration?.inMinutes ?? 0,
                        onSelected: (minutes) => player.setSleepTimer(
                          minutes == 0 ? null : Duration(minutes: minutes),
                        ),
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 0, child: Text(tr(context, 'player-sleep-off'))),
                          for (final minutes in [5, 15, 30, 60])
                            PopupMenuItem(value: minutes, child: Text('$minutes min')),
                        ],
                        child: Text(duration == null ? tr(context, 'player-sleep-off') : '${duration.inMinutes} min'),
                      ),
                    ),
                  ),
                  ]),
                ],
                _SettingsGroup(title: tr(context, 'settings-appearance'), children: [
                Text(tr(context, 'ui-theme'), style: TypographyTokens.labelLarge),
                const SizedBox(height: SpacingTokens.sm),
                SizedBox(
                  height: 118,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kAllPalettes.length,
                    separatorBuilder: (context, index) => const SizedBox(width: SpacingTokens.sm),
                    itemBuilder: (context, index) {
                      final p = kAllPalettes[index];
                      final selected = controller.currentThemeName == p.name;
                      final scheme = controller.effectiveBrightness == Brightness.dark ? p.darkScheme() : p.lightScheme();
                      return Semantics(
                        button: true,
                        selected: selected,
                        label: 'Theme ${p.name}',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(RadiusTokens.md),
                          onTap: () => controller.setTheme(p.name),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 112,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              borderRadius: BorderRadius.circular(RadiusTokens.md),
                              border: Border.all(
                                color: selected ? scheme.primary : scheme.outlineVariant,
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  _swatch(scheme.primary),
                                  const SizedBox(width: 6),
                                  _swatch(scheme.secondary),
                                  const SizedBox(width: 6),
                                  _swatch(scheme.tertiary),
                                  const Spacer(),
                                  if (selected) Icon(Icons.check_circle, size: 18, color: scheme.primary),
                                ]),
                                const Spacer(),
                                Container(height: 8, width: 72, decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(99))),
                                const SizedBox(height: 6),
                                Container(height: 6, width: 48, decoration: BoxDecoration(color: scheme.onSurfaceVariant.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(99))),
                                const SizedBox(height: 8),
                                Text(
                                  p.name == 'YTM-RS' ? tr(context, 'mobile-theme-classic') : p.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TypographyTokens.labelSmall.copyWith(color: scheme.onSurface, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: SpacingTokens.lg),
                Text('Brightness', style: TypographyTokens.labelLarge),
                const SizedBox(height: SpacingTokens.sm),
                SegmentedButton<BrightnessMode>(
                  segments: const [
                    ButtonSegment(value: BrightnessMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto_outlined)),
                    ButtonSegment(value: BrightnessMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                    ButtonSegment(value: BrightnessMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
                  ],
                  selected: {controller.brightnessMode},
                  onSelectionChanged: (selection) {
                    controller.setBrightnessMode(selection.first);
                  },
                ),
                SwitchListTile.adaptive(
                  title: const Text('AMOLED black (dark mode)'),
                  subtitle: const Text('Pure black surfaces for OLED screens'),
                  value: controller.amoled, onChanged: controller.setAmoled),
                SwitchListTile.adaptive(
                  title: const Text('High contrast'),
                  subtitle: const Text('Stronger color contrast for readability'),
                  value: controller.highContrast, onChanged: controller.setHighContrast),
                SwitchListTile.adaptive(
                  title: Text(tr(context, 'mobile-translucency')),
                  value: controller.translucent, onChanged: controller.setTranslucent),
                SwitchListTile.adaptive(
                  title: Text(tr(context, 'mobile-reduce-motion')),
                  value: controller.reduceMotion, onChanged: controller.setReduceMotion),
                if (controller.palette == kStudioPalette) SwitchListTile.adaptive(
                  title: Text(tr(context, 'mobile-animated-artwork')),
                  value: controller.animatedArtwork, onChanged: controller.setAnimatedArtwork),
                const SizedBox(height: SpacingTokens.sm),
                Text('Accent color', style: TypographyTokens.labelLarge),
                const SizedBox(height: SpacingTokens.sm),
                Wrap(
                  spacing: SpacingTokens.sm,
                  runSpacing: SpacingTokens.sm,
                  children: [
                    ChoiceChip(
                      label: const Text('Theme default'),
                      selected: controller.accentSeed == null,
                      onSelected: (_) => controller.setAccentSeed(null),
                    ),
                    for (final color in const [
                      Color(0xFF6A5AE0), Color(0xFFE85C9A), Color(0xFF1E88E5),
                      Color(0xFF2E9B6A), Color(0xFFF0A03A), Color(0xFFE62117),
                      Color(0xFF00A3A3), Color(0xFF8E8E93),
                    ])
                      _AccentDot(
                        color: color,
                        selected: controller.accentSeed?.toARGB32() == color.toARGB32(),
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
                    for (final entry in const {
                      'signature': 'Signature',
                      'immersive': 'Immersive',
                      'minimal': 'Minimal',
                      'material': 'Material',
                      'compact': 'Compact',
                    }.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: controller.playerLayout == entry.key,
                        onSelected: (_) => controller.setPlayerLayout(entry.key),
                      ),
                  ],
                ),
                const SizedBox(height: SpacingTokens.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      await controller.setTheme('ytm-rs Studio');
                      await controller.setBrightnessMode(BrightnessMode.system);
                      await controller.setAmoled(false);
                      await controller.setHighContrast(false);
                      await controller.setAccentSeed(null);
                      await controller.setPlayerLayout('signature');
                      await controller.setTranslucent(true);
                      await controller.setReduceMotion(false);
                    },
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Reset appearance to defaults'),
                  ),
                ),
                ]),
                _SettingsGroup(title: tr(context, 'settings-general'), children: [
                  const UpdateSettingsSection(),
                  const Divider(),
                  ListTile(leading: const Icon(Icons.info_outline),
                    title: Text(tr(context, 'settings-about')),
                    subtitle: const Text('Sonelix ? QubnexLab'),
                    onTap: () => showAboutDialog(context: context, applicationName: 'Sonelix',
                      applicationLegalese: 'GPL-3.0-only',
                      children: [Text(tr(context, 'mobile-brand-credit')),
                        const SelectableText('https://github.com/grapedjuice/ytm-rs')])),
                ]),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Widget _swatch(Color color) => Container(
  width: 16, height: 16,
  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
);

class _AccentDot extends StatelessWidget {
  const _AccentDot({required this.color, required this.selected, required this.onTap});
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Accent color',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34, height: 34,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: selected ? Theme.of(context).colorScheme.onSurface : Colors.transparent, width: 2),
          ),
          child: selected ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
      const SizedBox(height: 8),
      DecoratedBox(decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20)),
        child: Padding(padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children))),
    ]),
  );
}
