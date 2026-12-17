import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../audio/audio_handler.dart';
import '../../data/api_client.dart' show YtmApiClient;
import '../../data/auth_service.dart' show AuthService, YouTubePlaylistItem;
import '../../data/listening_history.dart';
import '../../data/models.dart' as m;
import '../../data/playlists_store.dart';
import '../../localization/labels.dart';
import '../../theme/theme_barrel.dart';
import '../../widgets/widgets_barrel.dart';

typedef YouTubeTrackPlayed = Future<void> Function(YouTubePlaylistItem track);
typedef YouTubePlaylistPlayed =
    Future<void> Function(List<YouTubePlaylistItem> tracks);

class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({
    super.key,
    this.auth,
    this.onPlayTrack,
    this.onPlayPlaylist,
  });
  final AuthService? auth;

  /// Overridable for tests; defaults to engine-backed YouTube playback.
  final YouTubeTrackPlayed? onPlayTrack;
  final YouTubePlaylistPlayed? onPlayPlaylist;

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  AuthService get _auth => widget.auth ?? AuthService.instance;
  List<LocalPlaylist> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_auth.initialize());
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _items = PlaylistsStore(p).load();
      _loading = false;
    });
  }

  /// Resolves one synced track through the engine and starts playback, the
  /// same path guest streaming uses. Tests may replace it via [onPlayTrack].
  Future<void> _playSyncedTrack(YouTubePlaylistItem track) async {
    final custom = widget.onPlayTrack;
    if (custom != null) {
      await custom(track);
      return;
    }
    final result = await YtmApiClient.instance.song(track.videoId);
    final resolved = result.data;
    if (resolved == null) {
      throw StateError(result.error ?? 'Track unavailable');
    }
    await playerController.playTrack(resolved);
  }

  /// Queues every synced track of a playlist and plays the first, matching
  /// the album playback pattern. Tests may replace it via [onPlayPlaylist].
  Future<void> _playPlaylist(List<YouTubePlaylistItem> tracks) async {
    final custom = widget.onPlayPlaylist;
    if (custom != null) {
      await custom(tracks);
      return;
    }
    final queue = <m.Track>[];
    for (final item in tracks) {
      final result = await YtmApiClient.instance.song(item.videoId);
      final resolved = result.data;
      if (resolved == null) {
        throw StateError(result.error ?? 'Track unavailable');
      }
      queue.add(resolved);
    }
    if (queue.isEmpty) return;
    await playerController.playTrack(
      queue.first,
      queueTracks: queue,
      startIndex: 0,
    );
  }

  Future<void> _runPlay(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${tr(context, 'mobile-playback-failed')}: $error'),
        ),
      );
    }
  }

  Widget? _subtitleFor(YouTubePlaylistItem track) {
    final parts = <String>[
      if (track.channelTitle != null) track.channelTitle!,
      if (track.duration != null) _formatDuration(track.duration!),
    ];
    return parts.isEmpty ? null : Text(parts.join(' · '));
  }

  static String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    final mm = hours > 0 ? minutes.toString().padLeft(2, '0') : '$minutes';
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$minutes:$ss';
  }

  Future<void> _create() async {
    final name = await _ask('New playlist');
    if (name == null || name.trim().isEmpty) return;
    final p = await SharedPreferences.getInstance();
    await PlaylistsStore(p).create(name);
    await _load();
  }

  Future<void> _rename(LocalPlaylist pl) async {
    final name = await _ask('Rename playlist', initial: pl.name);
    if (name == null || name.trim().isEmpty) return;
    final p = await SharedPreferences.getInstance();
    final s = PlaylistsStore(p);
    final items = s.load();
    final i = items.indexWhere((x) => x.id == pl.id);
    if (i < 0) return;
    items[i] = LocalPlaylist(id: pl.id, name: name.trim(), tracks: pl.tracks);
    await s.save(items);
    await _load();
  }

  Future<void> _delete(LocalPlaylist pl) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${pl.name}"?'),
        content: const Text('This removes the playlist from this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final p = await SharedPreferences.getInstance();
    await PlaylistsStore(p).remove(pl.id);
    await _load();
  }

  Future<String?> _ask(String title, {String initial = ''}) async {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Playlist name',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(RadiusTokens.md),
            ),
          ),
          onSubmitted: (value) => Navigator.pop(ctx, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Playlists'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: _create,
            tooltip: 'Create playlist',
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: _auth,
        builder: (context, _) {
          final auth = _auth;
          final connected = auth.googleConnected;
          final remote = auth.youtubePlaylists;
          final offset = connected ? remote.length + 2 : 0;
          return _loading
          ? const SoneliLoadingState(label: 'Loading playlists…')
          : !connected && _items.isEmpty
              ? SoneliEmptyState(
                  icon: Icons.queue_music_rounded,
                  title: 'No playlists yet',
                  message: 'Create a playlist and add tracks from your listening history.',
                  actionLabel: 'Create playlist',
                  actionIcon: Icons.add_rounded,
                  onAction: _create,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    SpacingTokens.lg,
                    SpacingTokens.sm,
                    SpacingTokens.lg,
                    SpacingTokens.xxl,
                  ),
                  itemCount: offset + _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: SpacingTokens.sm),
                  itemBuilder: (context, index) {
                    if (connected && index == 0) {
                      return ListTile(
                        title: Text(tr(context, 'mobile-youtube-title')),
                        subtitle: Text(auth.syncingGoogle
                            ? tr(context, 'mobile-youtube-syncing')
                            : auth.googleSyncError ?? (remote.isEmpty
                                ? tr(context, 'mobile-youtube-empty')
                                : '${tr(context, 'mobile-youtube-readonly')} · ${remote.length}')),
                        trailing: IconButton(
                          tooltip: tr(context, 'mobile-youtube-sync'),
                          icon: const Icon(Icons.refresh),
                          onPressed: auth.syncingGoogle
                              ? null
                              : () async {
                                  await auth.syncYouTubePlaylists(rethrowErrors: false);
                                },
                        ),
                      );
                    }
                    if (connected && index == offset - 1) {
                      return ListTile(
                        title: Text(tr(context, 'mobile-local-playlists')),
                        subtitle: _items.isEmpty
                            ? Text(tr(context, 'mobile-local-playlists-empty'))
                            : null,
                      );
                    }
                    if (index < offset) {
                      final playlist = remote[index - 1];
                      final tracks = auth.youtubeItemsFor(playlist.id);
                      return ExpansionTile(
                        key: ValueKey(playlist.id),
                        title: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    playlist.isLikedMusic
                                        ? tr(context, 'mobile-youtube-liked')
                                        : playlist.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${tr(context, 'mobile-youtube-items')}: ${playlist.itemCount}',
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.play_arrow_rounded),
                              tooltip: tr(context, 'mobile-play-playlist'),
                              onPressed: tracks.isEmpty
                                  ? null
                                  : () => _runPlay(
                                      context,
                                      () => _playPlaylist(tracks),
                                    ),
                            ),
                          ],
                        ),
                        children: [
                          if (tracks.isEmpty)
                            ListTile(title: Text(tr(context, playlist.itemCount == 0
                                ? 'mobile-youtube-empty-list'
                                : 'mobile-youtube-unavailable'))),
                          for (final track in tracks)
                            ListTile(
                              leading: _TrackArtwork(url: track.thumbnailUrl),
                              title: Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: _subtitleFor(track),
                              trailing: IconButton(
                                icon: const Icon(Icons.play_arrow_rounded),
                                tooltip: tr(context, 'mobile-play-track'),
                                onPressed: () =>
                                    _runPlay(context, () => _playSyncedTrack(track)),
                              ),
                            ),
                        ],
                      );
                    }
                    final pl = _items[index - offset];
                    return Material(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(RadiusTokens.xl),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.of(context)
                            .push(MaterialPageRoute(
                              builder: (_) => PlaylistDetailScreen(playlistId: pl.id),
                            ))
                            .then((_) => _load()),
                        child: Padding(
                          padding: const EdgeInsets.all(SpacingTokens.sm + 2),
                          child: Row(
                            children: [
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      scheme.primaryContainer,
                                      scheme.tertiaryContainer,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(RadiusTokens.md + 2),
                                ),
                                child: Icon(
                                  Icons.queue_music_rounded,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                              const SizedBox(width: SpacingTokens.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      pl.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TypographyTokens.bodyLarge.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${pl.tracks.length} ${pl.tracks.length == 1 ? 'track' : 'tracks'}',
                                      style: TypographyTokens.bodySmall.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Playlist options',
                                onSelected: (v) async {
                                  if (v == 'rename') await _rename(pl);
                                  if (v == 'delete') await _delete(pl);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'rename',
                                    child: Text('Rename'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
        },
      ),
    );
  }
}

class PlaylistDetailScreen extends StatefulWidget {
  final String playlistId;
  const PlaylistDetailScreen({super.key, required this.playlistId});

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  LocalPlaylist? _pl;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final items = PlaylistsStore(p).load();
    if (!mounted) return;
    setState(() {
      LocalPlaylist? found;
      for (final x in items) {
        if (x.id == widget.playlistId) {
          found = x;
          break;
        }
      }
      _pl = found;
      _loading = false;
    });
  }

  Future<void> _removeTrack(String trackId) async {
    final p = await SharedPreferences.getInstance();
    final s = PlaylistsStore(p);
    final items = s.load();
    final i = items.indexWhere((x) => x.id == widget.playlistId);
    if (i < 0) return;
    final pl = items[i];
    items[i] = LocalPlaylist(
      id: pl.id,
      name: pl.name,
      tracks: pl.tracks.where((t) => t.id != trackId).toList(),
    );
    await s.save(items);
    await _load();
  }

  Future<void> _addFromHistory() async {
    final p = await SharedPreferences.getInstance();
    final history = ListeningHistoryStore(p).load().take(30).toList();
    if (!mounted) return;
    final selected = await showModalBottomSheet<ListeningHistoryEntry>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (ctx, scrollController) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                SpacingTokens.lg,
                0,
                SpacingTokens.lg,
                SpacingTokens.sm,
              ),
              child: SoneliSectionHeader(
                title: 'Add from recent history',
                padding: EdgeInsets.zero,
              ),
            ),
            Expanded(
              child: history.isEmpty
                  ? const SoneliEmptyState(
                      icon: Icons.history_rounded,
                      title: 'Nothing in history yet',
                      message: 'Play a track first, then come back to add it.',
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
                      itemCount: history.length,
                      itemBuilder: (context, i) {
                        final e = history[i];
                        return SoneliTrackTile(
                          title: e.title,
                          subtitle: e.subtitle,
                          artworkUrl: e.artworkUrl,
                          onTap: () => Navigator.pop(ctx, e),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await PlaylistsStore(p).addTrack(widget.playlistId, selected);
    await _load();
  }

  Future<void> _playTrack(ListeningHistoryEntry e) async {
    try {
      if (e.source == 'local') {
        await playerController.playLocalMediaId(e.id, e.title);
      } else {
        await playerController.playTrack(m.Track(
          id: e.id,
          title: e.title,
          artists: [m.Link(name: e.subtitle, id: '')],
          thumbs: e.artworkUrl != null && e.artworkUrl!.isNotEmpty
              ? [m.Thumb(url: e.artworkUrl!, width: 0, height: 0)]
              : const [],
        ));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not play this item')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pl = _pl;
    final scheme = Theme.of(context).colorScheme;
    final tracks = pl?.tracks ?? const <ListeningHistoryEntry>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(pl?.name ?? 'Playlist'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Add from history',
            onPressed: _addFromHistory,
          ),
        ],
      ),
      body: _loading
          ? const SoneliLoadingState()
          : pl == null
              ? const SoneliEmptyState(
                  icon: Icons.queue_music_rounded,
                  title: 'Playlist not found',
                  message: 'This playlist may have been deleted.',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    SpacingTokens.lg,
                    SpacingTokens.sm,
                    SpacingTokens.lg,
                    SpacingTokens.xxl,
                  ),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(SpacingTokens.lg),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(RadiusTokens.xl),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  scheme.primaryContainer,
                                  scheme.tertiaryContainer,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(RadiusTokens.lg),
                            ),
                            child: Icon(
                              Icons.queue_music_rounded,
                              size: 30,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: SpacingTokens.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Playlist',
                                  style: TypographyTokens.labelMedium.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${tracks.length} ${tracks.length == 1 ? 'track' : 'tracks'}',
                                  style: TypographyTokens.bodyMedium.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: tracks.isEmpty
                                ? null
                                : () => _playTrack(tracks.first),
                            icon: const Icon(Icons.play_arrow_rounded, size: 20),
                            label: const Text('Play'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: SpacingTokens.lg),
                    if (tracks.isEmpty)
                      SoneliEmptyState(
                        icon: Icons.music_note_rounded,
                        title: 'This playlist is empty',
                        message: 'Add tracks from your listening history.',
                        actionLabel: 'Add from history',
                        actionIcon: Icons.add_rounded,
                        onAction: _addFromHistory,
                      )
                    else
                      for (final e in tracks)
                        Padding(
                          padding: const EdgeInsets.only(bottom: SpacingTokens.xs),
                          child: SoneliTrackTile(
                            title: e.title,
                            subtitle: e.subtitle,
                            artworkUrl: e.artworkUrl,
                            trailing: IconButton(
                              icon: const Icon(Icons.remove_circle_outline_rounded),
                              tooltip: 'Remove from playlist',
                              onPressed: () => _removeTrack(e.id),
                            ),
                            onTap: () => _playTrack(e),
                          ),
                        ),
                  ],
                ),
    );
  }
}

/// Square track artwork with a graceful fallback when no thumbnail exists
/// or the network image fails to load.
class _TrackArtwork extends StatelessWidget {
  const _TrackArtwork({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(
      Icons.music_note_rounded,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final source = url;
    if (source == null || source.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Image.network(
          source,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}
