/// Connected accounts dashboard for the real OAuth providers.
///
/// Shows the engine profile (or guest mode), Spotify (PKCE), and
/// Google / YouTube Music (read-only playlist sync) with live connection,
/// sync, switch-account, and disconnect controls.
library;

import 'package:material_ui/material_ui.dart';

import '../../../data/auth_controller.dart';
import '../../../data/auth_service.dart';
import '../../../localization/labels.dart';

/// Dashboard cards bound to [AuthService] and [AuthController].
class ConnectedAccountsDashboard extends StatelessWidget {
  const ConnectedAccountsDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[
        AuthService.instance,
        AuthController.instance,
      ]),
      builder: (context, _) {
        final auth = AuthService.instance;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildProfileCard(context),
            const SizedBox(height: 8),
            _buildSpotifyCard(context, auth),
            const SizedBox(height: 8),
            _buildGoogleCard(context, auth),
          ],
        );
      },
    );
  }

  Widget _buildProfileCard(BuildContext context) {
    final controller = AuthController.instance;
    final account = controller.account;
    final connected = account != null;
    return _ServiceCard(
      title: 'Sonelix Profile',
      icon: Icons.person,
      color: Theme.of(context).colorScheme.primary,
      connected: connected,
      busy: controller.busy,
      details: connected
          ? 'Signed in as ${account.name ?? 'Sonelix listener'}'
          : 'Guest mode — browse and play without an account',
      actions: <Widget>[
        if (connected)
          OutlinedButton.icon(
            onPressed: controller.busy ? null : controller.signOut,
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Sign out'),
          ),
      ],
    );
  }

  Widget _buildSpotifyCard(BuildContext context, AuthService auth) {
    final session = auth.spotify;
    final connected = session != null;
    final busy = auth.busy && auth.busyProvider == 'spotify';
    final details = StringBuffer();
    if (connected) {
      final name = session.displayName ?? session.userId ?? 'Spotify account';
      details.write('Connected as $name');
      final summary = auth.lastSpotifySummary;
      if (summary != null) {
        if (summary.playlistCount == 0 && auth.spotifySyncError == null) {
          details.write('\n${tr(context, 'mobile-spotify-empty')}');
        }
        details.write(
          ' · ${summary.playlistCount} playlists, ${summary.trackCount} tracks',
        );
        if (summary.savedTrackCount != null) {
          details.write(' · ${tr(context, 'mobile-spotify-saved')}: ${summary.savedTrackCount}');
        }
      }
      if (auth.spotifyLastSync != null) {
        details.write(' · Last sync ${_formatTimestamp(auth.spotifyLastSync)}');
      }
    } else {
      details.write(tr(context, 'mobile-spotify-connect'));
    }
    if (auth.spotifySyncError != null) {
      details.write('\n${auth.spotifySyncError}');
    }
    return _ServiceCard(
      title: 'Spotify',
      icon: Icons.music_note,
      color: const Color(0xFF1DB954),
      connected: connected,
      busy: busy || auth.syncingSpotify,
      details: details.toString(),
      actions: <Widget>[
        if (!connected)
          FilledButton.icon(
            onPressed: busy ? null : () => _runAction(
              context,
              auth.connectSpotify,
              successMessage: 'Spotify connected.',
            ),
            icon: const Icon(Icons.link, size: 18),
            label: const Text('Connect'),
          )
        else ...<Widget>[
          FilledButton.tonalIcon(
            onPressed: busy || auth.syncingSpotify
                ? null
                : () => _runAction(
                    context,
                    () => auth.syncSpotifyPlaylists(),
                    successMessage: 'Spotify playlists synced.',
                  ),
            icon: auth.syncingSpotify
                ? const _SmallSpinner()
                : const Icon(Icons.sync, size: 18),
            label: Text(auth.syncingSpotify ? 'Syncing…' : 'Sync'),
          ),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () => _runAction(
                    context,
                    auth.disconnectSpotify,
                    successMessage: 'Spotify disconnected.',
                  ),
            icon: const Icon(Icons.link_off, size: 18),
            label: const Text('Disconnect'),
          ),
        ],
      ],
    );
  }

  Widget _buildGoogleCard(BuildContext context, AuthService auth) {
    final session = auth.google;
    final connected = session != null;
    final busy = auth.busy && auth.busyProvider == 'google';
    final details = StringBuffer();
    if (connected) {
      final name = session.displayName ?? session.email ?? 'Google account';
      details.write('Connected as $name');
      final summary = auth.lastGoogleSummary;
      if (summary != null) {
        if (summary.playlistCount == 0 && auth.googleSyncError == null) {
          details.write('\n${tr(context, 'mobile-youtube-empty')}');
        }
        details.write(
          ' · ${summary.playlistCount} playlists, ${summary.trackCount} tracks',
        );
      }
      if (auth.googleLastSync != null) {
        details.write(' · Last sync ${_formatTimestamp(auth.googleLastSync)}');
      }
    } else {
      details.write(
        'Not connected — link Google to sync music from your YouTube playlists read-only. '
        'No YouTube data is modified.',
      );
    }
    if (auth.googleSyncError != null) {
      details.write('\n${auth.googleSyncError}');
    }
    return _ServiceCard(
      title: 'Google / YouTube Music',
      icon: Icons.play_circle_outline,
      color: const Color(0xFFEA4335),
      connected: connected,
      busy: busy || auth.syncingGoogle,
      details: details.toString(),
      actions: <Widget>[
        if (!connected)
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => _runAction(
                    context,
                    auth.connectGoogle,
                    successMessage: 'Google account connected.',
                  ),
            icon: const Icon(Icons.link, size: 18),
            label: const Text('Connect'),
          )
        else ...<Widget>[
          FilledButton.tonalIcon(
            onPressed: busy || auth.syncingGoogle
                ? null
                : () => _runAction(
                    context,
                    () => auth.syncYouTubePlaylists(),
                    successMessage: 'Music playlists synced.',
                  ),
            icon: auth.syncingGoogle
                ? const _SmallSpinner()
                : const Icon(Icons.sync, size: 18),
            label: Text(auth.syncingGoogle ? 'Syncing…' : 'Sync'),
          ),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () => _runAction(
                    context,
                    auth.switchGoogleAccount,
                    successMessage: 'Google account switched.',
                  ),
            icon: const Icon(Icons.switch_account, size: 18),
            label: const Text('Switch'),
          ),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () => _runAction(
                    context,
                    auth.disconnectGoogle,
                    successMessage: tr(context, 'mobile-google-disconnected'),
                  ),
            icon: const Icon(Icons.link_off, size: 18),
            label: const Text('Disconnect'),
          ),
        ],
      ],
    );
  }

  Future<void> _runAction(
    BuildContext context,
    Future<Object?> Function() action, {
    String? successMessage,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final accountActionFailed = tr(context, 'mobile-account-action-failed');
    try {
      await action();
      if (successMessage != null && messenger != null) {
        messenger.showSnackBar(SnackBar(content: Text(successMessage)));
      }
    } on AuthCancelledException {
      if (messenger != null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Sign-in was cancelled.')),
        );
      }
    } on AuthException catch (e) {
      if (messenger != null) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (messenger != null) {
        messenger.showSnackBar(
          SnackBar(content: Text(accountActionFailed)),
        );
      }
    }
  }
}

String _formatTimestamp(DateTime? time) {
  if (time == null) return 'Never';
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

class _SmallSpinner extends StatelessWidget {
  const _SmallSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.title,
    required this.icon,
    required this.color,
    required this.connected,
    required this.busy,
    required this.details,
    required this.actions,
  });

  final String title;
  final IconData icon;
  final Color color;
  final bool connected;
  final bool busy;
  final String details;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: connected
                        ? const Color(0xFF1DB954).withValues(alpha: 0.16)
                        : theme.colorScheme.onSurface.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    busy && !connected
                        ? 'Working…'
                        : (connected ? 'Connected' : 'Disconnected'),
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(details, style: theme.textTheme.bodySmall),
            if (actions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
