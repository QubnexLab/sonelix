/// Shared settings sheet: account, theme and brightness.
///
/// Shown from the tablet navigation rail and from the Library app bar, so the
/// phone layout can reach it too.
library;

import 'package:material_ui/material_ui.dart';

import '../data/auth_controller.dart';
import '../theme/theme_barrel.dart';

/// Open the settings sheet.
void showSettingsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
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
                Text('Account', style: TypographyTokens.titleMedium),
                const SizedBox(height: SpacingTokens.md),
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
                ] else ...[
                  const Text('Guest'),
                ],
                const SizedBox(height: SpacingTokens.lg),
                const Divider(),
                const SizedBox(height: SpacingTokens.lg),
                Text('Appearance', style: TypographyTokens.titleMedium),
                const SizedBox(height: SpacingTokens.md),
                Text('Theme', style: TypographyTokens.labelLarge),
                const SizedBox(height: SpacingTokens.sm),
                Wrap(
                  spacing: SpacingTokens.sm,
                  runSpacing: SpacingTokens.sm,
                  children: controller.availableThemeNames.map((name) {
                    return ChoiceChip(
                      label: Text(name),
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
              ],
            ),
          ),
        );
      },
    ),
  );
}
