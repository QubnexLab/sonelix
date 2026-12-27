/// Shared settings sheet: account, theme and brightness.
///
/// Shown from the tablet navigation rail and from the Library app bar, so the
/// phone layout can reach it too.
library;

import 'package:material_ui/material_ui.dart';

import '../data/auth_controller.dart';
import '../features/accounts/account_screen.dart';
import '../audio/audio_handler.dart';
import '../localization/labels.dart';
import '../theme/theme_barrel.dart';
import '../update/update_settings_section.dart';
import 'appearance_settings_section.dart';
import 'backup_restore_screen.dart';
import '../widgets/widgets_barrel.dart';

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
                  SoneliSettingsGroup(title: tr(context, 'settings-playback'), children: [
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
                const AppearanceSettingsSection(),
                SoneliSettingsGroup(title: tr(context, 'settings-general'), children: [
                  ListTile(
                    key: const ValueKey('settings-backup-restore'),
                    leading: const Icon(Icons.backup_outlined),
                    title: Text(tr(context, 'settings-backup-restore')),
                    subtitle: Text(tr(context, 'settings-backup-restore-subtitle')),
                    onTap: () {
                      final navigator = Navigator.of(context, rootNavigator: true);
                      navigator.pop();
                      navigator.push(MaterialPageRoute<void>(
                        builder: (_) => const BackupRestoreScreen(),
                      ));
                    },
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.link),
                    title: const Text('Connected accounts'),
                    subtitle: const Text('Spotify and YouTube Music'),
                    onTap: () {
                      final navigator = Navigator.of(context, rootNavigator: true);
                      navigator.pop();
                      navigator.push(MaterialPageRoute<void>(
                        builder: (_) => const AccountScreen(),
                      ));
                    },
                  ),
                  const Divider(),
                  const UpdateSettingsSection(),
                  const Divider(),
                  ListTile(leading: const Icon(Icons.info_outline),
                    title: Text(tr(context, 'settings-about')),
                    subtitle: Text(tr(context, 'mobile-about-byline')),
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
