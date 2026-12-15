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
                            PopupMenuItem(value: rate, child: Text('$rate×')),
                        ],
                        child: Text('${snapshot.data}×'),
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
                Wrap(
                  spacing: SpacingTokens.sm,
                  runSpacing: SpacingTokens.sm,
                  children: controller.availableThemeNames.map((name) {
                    return ChoiceChip(
                      label: Text(name == 'YTM-RS' ? tr(context, 'mobile-theme-classic') : name),
                      selected: controller.currentThemeName == name,
                      onSelected: (_) => controller.setTheme(name),
                    );
                  }).toList(),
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
                  title: Text(tr(context, 'mobile-translucency')),
                  value: controller.translucent, onChanged: controller.setTranslucent),
                SwitchListTile.adaptive(
                  title: Text(tr(context, 'mobile-reduce-motion')),
                  value: controller.reduceMotion, onChanged: controller.setReduceMotion),
                if (controller.palette == kStudioPalette) SwitchListTile.adaptive(
                  title: Text(tr(context, 'mobile-animated-artwork')),
                  value: controller.animatedArtwork, onChanged: controller.setAnimatedArtwork),
                ]),
                _SettingsGroup(title: tr(context, 'settings-general'), children: [
                  const UpdateSettingsSection(),
                  const Divider(),
                  ListTile(leading: const Icon(Icons.info_outline),
                    title: Text(tr(context, 'settings-about')),
                    subtitle: const Text('Sonelix · QubnexLab'),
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
