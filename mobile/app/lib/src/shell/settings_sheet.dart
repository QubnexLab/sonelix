/// Shared settings sheet: account, theme and brightness.
///
/// Shown from the tablet navigation rail and from the Library app bar, so the
/// phone layout can reach it too.
library;

import 'package:flutter/material.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth_controller.dart';
import '../audio/audio_handler.dart';
import '../localization/labels.dart';
import '../theme/theme_barrel.dart';
import '../update/update_settings_section.dart';
import 'appearance_settings_section.dart';
import '../features/accounts/dashboard/connected_accounts_dashboard.dart';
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
                SoneliSettingsGroup(title: tr(context, 'settings-connected-accounts'), children: [
                  const _AccountsConnectedList(),
                ]),
                const Divider(),
                const UpdateSettingsSection(),
                const SoneliSettingsGroup(title: tr(context, 'settings-general'), children: [
                  const UpdateSettingsSection(),
                  const Divider(),
                  ListTile(leading: const Icon(Icons.info_outline),
                    title: Text(tr(context, 'settings-about')),
                    subtitle: const Text('Sonelix ? QubnexLab'),
                    onTap: () => showAboutDialog(context: context, applicationName: 'Sonelix',
                      applicationLegalese: 'GPL-3.0-only',
                      children: [Text(tr(context, 'mobile-brand-credit')), const SelectableText('https://github.com/grapedjuice/ytm-rs')])]),
                ]),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Settings section showing connected accounts list.
class _AccountsConnectedList extends StatefulWidget {
  const _AccountsConnectedList({super.key});

  @override
  State<_AccountsConnectedList> createState() => _ConnectedAccountsListState();
}

class _ConnectedAccountsListState extends State<_AccountsConnectedList> {
  late List<ConnectedService> _services;
  bool _isLoading = false;
  AccountDto? _sonelixAccount;

  @override
  void initState() {
    super.initState();
    _initializeServices();
    _sonelixAccount = AuthController.instance.account;
    AuthController.instance.addListener(_onAuthStateChanged);
  }

  void _onAuthStateChanged() {
    setState(() {
      _sonelixAccount = AuthController.instance.account;
    });
  }

  Future<void> _initializeServices() async {
    setState(() => _isLoading = true);

    final services = <ConnectedService>[];

    // Sonelix profile section
    services.add(ConnectedService(
      name: 'Sonelix Profile',
      provider: 'local',
      status: _sonelixAccount != null ? ConnectionStatus.connected : ConnectionStatus.disconnected,
      account: _sonelixAccount,
      lastSync: null,
      onConnect: () {},
      onDisconnect: _sonelixAccount != null
          ? () async {
              await AuthController.instance.signOut();
              if (mounted) setState(() {});
            }
          : () {},
      details: _sonelixAccount != null
          ? 'Profile with listening history, favorites, and settings'
          : 'Guest mode - no saved data',
    ));

    // Google/YouTube section
    services.add(ConnectedService(
      name: 'Google / YouTube',
      provider: 'google',
      status: _isGoogleConnected() ? ConnectionStatus.connected : ConnectionStatus.disconnected,
      lastSync: _lastGoogleSync(),
      onConnect: _connectGoogle,
      onDisconnect: _disconnectGoogle,
      details: _googleDetails(),
    ));

    // Spotify section
    services.add(ConnectedService(
      name: 'Spotify',
      provider: 'spotify',
      status: _isSpotifyConnected() ? ConnectionStatus.connected : ConnectionStatus.disconnected,
      lastSync: _lastSpotifySync(),
      onConnect: _connectSpotify,
      onDisconnect: _disconnectSpotify,
      details: _spotifyDetails(),
    ));

    // Apple Music section
    services.add(ConnectedService(
      name: 'Apple Music',
      provider: 'apple_music',
      status: _isAppleMusicConnected() ? ConnectionStatus.connected : ConnectionStatus.disconnected,
      lastSync: _lastAppleMusicSync(),
      onConnect: _connectAppleMusic,
      onDisconnect: _disconnectAppleMusic,
      details: _appleMusicDetails(),
    ));

    setState(() {
      _services = services;
      _isLoading = false;
    });
  }

  bool _isGoogleConnected() {
    final account = AuthController.instance.account;
    return account != null && account.name != null && account.name!.isNotEmpty;
  }

  DateTime? _lastGoogleSync() {
    return null; // TODO: Implement actual sync tracking
  }

  String _googleDetails() {
    final account = AuthController.instance.account;
    if (account != null && account.name != null) {
      return 'Connected: ${account.name}';
    }
    return 'Not connected';
  }

  bool _isSpotifyConnected() {
    return false; // TODO: Implement actual check
  }

  DateTime? _lastSpotifySync() {
    return null; // TODO: Implement actual check
  }

  String _spotifyDetails() {
    return 'Not connected'; // TODO: Implement actual details
  }

  bool _isAppleMusicConnected() {
    return false; // TODO: Implement actual check
  }

  DateTime? _lastAppleMusicSync() {
    return null; // TODO: Implement actual check
  }

  String _appleMusicDetails() {
    return 'Not connected'; // TODO: Implement actual details
  }

  Future<void> _connectGoogle() async {
    setState(() => _isLoading = true);
    try {
      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AccountScreen()),
        );
      }
    } catch (e) {
      debugPrint('Google connect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to connect Google account')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _disconnectGoogle() async {
    setState(() => _isLoading = true);
    try {
      final storage = FlutterSecureStorage();
      await storage.delete(key: 'google_profile_name');
      await storage.delete(key: 'google_profile_photo');
      await AuthController.instance.signOut();
      if (mounted) setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Google account disconnected')),
      );
    } catch (e) {
      debugPrint('Google disconnect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to disconnect Google account: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _connectSpotify() async {
    setState(() => _isLoading = true);
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Spotify connection requires Spotify Developer account setup. '
              'OAuth 2.0 with PKCE configuration needed.',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Spotify connect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to connect Spotify: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _disconnectSpotify() async {
    setState(() => _isLoading = true);
    try {
      final storage = FlutterSecureStorage();
      await storage.delete(key: 'spotify_access_token');
      await storage.delete(key: 'spotify_refresh_token');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Spotify account disconnected')),
      );
    } catch (e) {
      debugPrint('Spotify disconnect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to disconnect Spotify: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _connectAppleMusic() async {
    setState(() => _isLoading = true);
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Apple Music connection requires Apple Developer account with MusicKit. '
              'This feature requires iOS native integration.',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Apple Music connect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to connect Apple Music: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _disconnectAppleMusic() async {
    setState(() => _isLoading = true);
    try {
      final storage = FlutterSecureStorage();
      await storage.delete(key: 'apple_music_token');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Apple Music account disconnected')),
      );
    } catch (e) {
      debugPrint('Apple Music disconnect error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to disconnect Apple Music: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return _isLoading
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: _services.map((service) => _buildServiceCard(service)).toList(),
          );
  }

  Widget _buildServiceCard(ConnectedService service) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    Color? providerColor;
    IconData? providerIcon;
    switch (service.provider) {
      case 'google':
        providerColor = Colors.red;
        providerIcon = Icons.g_mobiledata;
        break;
      case 'spotify':
        providerColor = Colors.green;
        providerIcon = Icons.music_note;
        break;
      case 'apple_music':
        providerColor = Color(0xFF000000);
        providerIcon = Icons.apple;
        break;
      case 'youtube':
        providerColor = Colors.red;
        providerIcon = Icons.play_arrow;
        break;
      case 'local':
        providerColor = colorScheme.primary;
        providerIcon = Icons.person;
        break;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: providerColor?.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                providerIcon,
                color: providerColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        service.name,
                        style: Theme.of(context).textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    service.details ?? 'Status unknown',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: service.status == ConnectionStatus.connected
                        ? Colors.green.withOpacity(0.1)
                        : Colors.grey.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    service.status == ConnectionStatus.connected
                        ? 'Connected'
                        : 'Disconnected',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                const SizedBox(height: 4),
                ElevatedButton.icon(
                  onPressed: service.status == ConnectionStatus.connected
                      ? service.onDisconnect
                      : service.onConnect,
                  icon: Icon(
                    service.status == ConnectionStatus.connected
                        ? Icons.remove
                        : Icons.add,
                    size: 16,
                  ),
                  label: Text(
                    service.status == ConnectionStatus.connected
                        ? 'Disconnect'
                        : 'Connect',
                  ),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: const Size(0, 24),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}