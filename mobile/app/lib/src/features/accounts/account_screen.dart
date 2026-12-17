/// Account selection screen for Sonelix.
///
/// Connections use official provider APIs only:
/// - Spotify OAuth 2.0 with PKCE (system browser + `sonelix://oauth/spotify`)
/// - Google Sign-In with read-only YouTube Data API access
/// - Continue as Guest keeps the app usable without connecting anything
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/auth_controller.dart';
import '../../data/auth_service.dart';
import '../library/playlists_screen.dart';
import 'dashboard/connected_accounts_dashboard.dart';

/// Shows connected providers and lets the listener connect or disconnect them.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(AuthService.instance.initialize());
  }

  Future<void> _continueAsGuest() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.maybeOf(context);
    try {
      await AuthController.instance.signOut();
      if (!mounted) return;
      messenger?.showSnackBar(
        const SnackBar(content: Text('Signed out. Continuing as guest.')),
      );
      if (navigator != null && navigator.canPop()) navigator.pop();
    } catch (e) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(content: Text('Could not sign out: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[
        AuthService.instance,
        AuthController.instance,
      ]),
      builder: (context, _) {
        final account = AuthController.instance.account;
        final auth = AuthService.instance;
        return Scaffold(
          appBar: AppBar(title: const Text('Accounts')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Text(
                'Sonelix — ${isDark ? 'Dark' : 'Light'} Mode — '
                '${account != null || auth.googleConnected || auth.spotifyConnected ? 'Connected Account' : 'Guest Mode'}',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'Connect a provider to sync playlists. Guest playback and the '
                'local library work without connecting an account.',
                style: theme.textTheme.bodySmall,
              ),
              if (auth.error != null) ...<Widget>[
                const SizedBox(height: 12),
                Card(
                  color: theme.colorScheme.errorContainer,
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(
                          Icons.error_outline,
                          color: theme.colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            auth.error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (auth.googleConnected)
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const PlaylistsScreen()),
                  ),
                  icon: const Icon(Icons.queue_music_rounded),
                  label: const Text('View YouTube playlists'),
                ),
              const ConnectedAccountsDashboard(),
              const SizedBox(height: 16),
              Text(
                'Spotify redirect URI: ${auth.spotifyRedirectUri}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ElevatedButton.icon(
                onPressed: auth.googleConnected || auth.spotifyConnected
                    ? () => Navigator.of(context).maybePop()
                    : AuthController.instance.busy
                    ? null
                    : _continueAsGuest,
                icon: Icon(auth.googleConnected || auth.spotifyConnected
                    ? Icons.check : Icons.person_off),
                label: Text(auth.googleConnected || auth.spotifyConnected
                    ? 'Done' : 'Continue as Guest'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
