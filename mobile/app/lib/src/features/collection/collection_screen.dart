/// Collection screens for Album, Playlist, and Artist pages.
library;

import 'package:material_ui/material_ui.dart';

import '../../audio/audio_handler.dart';
import '../../data/data_barrel.dart';
import '../../player/player_barrel.dart';
import '../../theme/theme_barrel.dart';
import '../home/home_screen.dart' show CardItemWidget;
import '../library/library_screen.dart' show LibraryTrackTile;

/// Collection screen for Album, Playlist, or Artist.
class CollectionScreen extends StatelessWidget {
  const CollectionScreen({
    super.key,
    required this.id,
    required this.type,
    this.title,
  });

  final String id;
  final CollectionType type;
  final String? title;

  @override
  Widget build(BuildContext context) {
    return _CollectionScreenBody(id: id, type: type, title: title);
  }
}

enum CollectionType { album, playlist, artist }

class _CollectionScreenBody extends StatefulWidget {
  const _CollectionScreenBody({
    required this.id,
    required this.type,
    this.title,
  });

  final String id;
  final CollectionType type;
  final String? title;

  @override
  State<_CollectionScreenBody> createState() => _CollectionScreenBodyState();
}

class _CollectionScreenBodyState extends State<_CollectionScreenBody> {
  late final YtmApiClient _api = YtmApiClient.instance;
  CollectionPage? _page;
  ArtistPage? _artistPage;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      switch (widget.type) {
        case CollectionType.album:
        case CollectionType.playlist:
          final auth = widget.type == CollectionType.playlist;
          final result = widget.type == CollectionType.album
              ? await _api.album(widget.id)
              : await _api.playlist(widget.id, auth: auth);
          switch (result) {
            case Ok(value: final page):
              setState(() {
                _page = page;
                _loading = false;
              });
            case Err(error: final e):
              setState(() {
                _error = e;
                _loading = false;
              });
          }
        case CollectionType.artist:
          final result = await _api.artist(widget.id, auth: true);
          switch (result) {
            case Ok(value: final page):
              setState(() {
                _artistPage = page;
                _loading = false;
              });
            case Err(error: final e):
              setState(() {
                _error = e;
                _loading = false;
              });
          }
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title ?? 'Loading...')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title ?? 'Error')),
        body: _buildErrorState(),
      );
    }

    return switch (widget.type) {
      CollectionType.album => _buildAlbumScreen(),
      CollectionType.playlist => _buildPlaylistScreen(),
      CollectionType.artist => _buildArtistScreen(),
    };
  }

  Widget _buildAlbumScreen() {
    if (_page == null) return const SizedBox.shrink();
    return _CollectionScaffold(
      title: widget.title ?? _page!.title,
      subtitle: _page!.subtitle,
      artworkUrl: _page!.thumbnailUrl,
      actions: [
        _PlayShuffleButton(
          onPlay: () => _playAlbum(_page!),
          onShuffle: () => _shuffleAlbum(_page!),
        ),
      ],
      slivers: [
        if (_page!.description != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(SpacingTokens.md),
              child: Text(
                _page!.description!,
                style: TypographyTokens.bodyMedium,
              ),
            ),
          ),
        // Tracks
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
            child: Row(
              children: [
                Text('Tracks', style: TypographyTokens.titleMedium),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.all(SpacingTokens.md),
          sliver: SliverList.separated(
            itemCount: _page!.tracks.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              indent: SpacingTokens.md,
              endIndent: SpacingTokens.md,
            ),
            itemBuilder: (context, index) {
              final track = _page!.tracks[index];
              return LibraryTrackTile(
                track: track,
                queueTracks: _page!.tracks,
                startIndex: index,
              );
            },
          ),
        ),
        if (_page!.sorts.isNotEmpty && _page!.tracks.isEmpty)
          const SliverFillRemaining(
            child: Center(child: Text('No tracks')),
          ),
      ],
    );
  }

  Widget _buildPlaylistScreen() {
    if (_page == null) return const SizedBox.shrink();
    return _CollectionScaffold(
      title: widget.title ?? _page!.title,
      subtitle: _page!.subtitle,
      artworkUrl: _page!.thumbnailUrl,
      actions: [
        _PlayShuffleButton(
          onPlay: () => _playPlaylist(_page!),
          onShuffle: () => _shufflePlaylist(_page!),
        ),
      ],
      slivers: [
        if (_page!.description != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(SpacingTokens.md),
              child: Text(
                _page!.description!,
                style: TypographyTokens.bodyMedium,
              ),
            ),
          ),
        // Tracks
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
            child: Row(
              children: [
                Text('Tracks', style: TypographyTokens.titleMedium),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.all(SpacingTokens.md),
          sliver: SliverList.separated(
            itemCount: _page!.tracks.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              indent: SpacingTokens.md,
              endIndent: SpacingTokens.md,
            ),
            itemBuilder: (context, index) {
              final track = _page!.tracks[index];
              return LibraryTrackTile(
                track: track,
                queueTracks: _page!.tracks,
                startIndex: index,
              );
            },
          ),
        ),
        // Load more for playlists
        if (_page!.sorts.isNotEmpty && _page!.tracks.isEmpty)
          const SliverFillRemaining(
            child: Center(child: Text('No tracks')),
          ),
      ],
    );
  }

  Widget _buildArtistScreen() {
    if (_artistPage == null) return const SizedBox.shrink();
    return _CollectionScaffold(
      title: widget.title ?? _artistPage!.name,
      subtitle: _formatArtistSubtitle(_artistPage!),
      artworkUrl: _artistPage!.bannerUrl,
      actions: [
        _PlayShuffleButton(
          onPlay: () => _playArtistTop(_artistPage!),
          onShuffle: () => _shuffleArtist(_artistPage!),
        ),
        if (AuthController.instance.signedIn && _artistPage!.channelId != null)
          IconButton(
            icon: Icon(
              _artistPage!.subscribed ? Icons.check_circle : Icons.add_circle_outline,
            ),
            onPressed: () => _toggleSubscription(_artistPage!),
            tooltip: _artistPage!.subscribed ? 'Subscribed' : 'Subscribe',
          ),
      ],
      slivers: [
        // Top tracks
        if (_artistPage!.top.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(SpacingTokens.md),
              child: Row(
                children: [
                  Text('Popular', style: TypographyTokens.titleMedium),
                  const Spacer(),
                  TextButton(
                    onPressed: _showAllTopTracks,
                    child: const Text('View all'),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(SpacingTokens.md),
            sliver: SliverList.separated(
              itemCount: _artistPage!.top.length.clamp(0, 10),
            separatorBuilder: (_, _) => Divider(
                height: 1,
                indent: SpacingTokens.md,
                endIndent: SpacingTokens.md,
              ),
              itemBuilder: (context, index) {
                final track = _artistPage!.top[index];
                return LibraryTrackTile(
                  track: track,
                  queueTracks: _artistPage!.top,
                  startIndex: index,
                );
              },
            ),
          ),
        ],
        // Releases
        if (_artistPage!.releases.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(SpacingTokens.md),
              child: Text('Releases', style: TypographyTokens.titleMedium),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(SpacingTokens.md),
            sliver: SliverList.separated(
              itemCount: _artistPage!.releases.length,
            separatorBuilder: (_, _) => const SizedBox(height: SpacingTokens.lg),
              itemBuilder: (context, index) {
                final release = _artistPage!.releases[index];
                return _ReleaseSection(release: release);
              },
            ),
          ),
        ],
        // Videos
        if (_artistPage!.videos.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(SpacingTokens.md),
              child: Row(
                children: [
                  Text('Videos', style: TypographyTokens.titleMedium),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 220,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
                itemCount: _artistPage!.videos.length,
              separatorBuilder: (_, _) => const SizedBox(width: SpacingTokens.md),
                itemBuilder: (context, index) {
                  final card = _artistPage!.videos[index];
                  return CardItemWidget(card: card);
                },
              ),
            ),
          ),
        ],
        // Similar artists
        if (_artistPage!.similar.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(SpacingTokens.md),
              child: Text('Similar artists', style: TypographyTokens.titleMedium),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 200,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
                itemCount: _artistPage!.similar.length,
              separatorBuilder: (_, _) => const SizedBox(width: SpacingTokens.md),
                itemBuilder: (context, index) {
                  final card = _artistPage!.similar[index];
                  return CardItemWidget(card: card);
                },
              ),
            ),
          ),
        ],
      ],
    );
  }

  String _formatArtistSubtitle(ArtistPage page) {
    final parts = <String>[];
    if (page.subscribers != null) {
      parts.add('${_formatCount(page.subscribers!)} subscribers');
    }
    if (page.monthlyAudience != null) {
      parts.add('${_formatCount(page.monthlyAudience!)} monthly listeners');
    }
    return parts.join(' \u2022 ');
  }

  String _formatCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    } else if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count.toString();
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(SpacingTokens.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: SpacingTokens.md),
            Text(
              'Failed to load',
              style: TypographyTokens.titleMedium,
            ),
            const SizedBox(height: SpacingTokens.xs),
            Text(
              _error ?? 'Unknown error',
              style: TypographyTokens.bodyMedium.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: SpacingTokens.lg),
            FilledButton(
              onPressed: _load,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _playAlbum(CollectionPage page) => _playTracks(page.tracks);

  Future<void> _shuffleAlbum(CollectionPage page) =>
      _playTracks(page.tracks, shuffle: true);

  Future<void> _playPlaylist(CollectionPage page) => _playTracks(page.tracks);

  Future<void> _shufflePlaylist(CollectionPage page) =>
      _playTracks(page.tracks, shuffle: true);

  Future<void> _playArtistTop(ArtistPage page) => _playTracks(page.top);

  Future<void> _shuffleArtist(ArtistPage page) =>
      _playTracks(page.top, shuffle: true);

  Future<void> _toggleSubscription(ArtistPage page) async {
    final channelId = page.channelId;
    if (channelId == null) return;
    final result = await _api.setSubscribed(channelId, !page.subscribed);
    if (!mounted) return;
    if (result is Err) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update subscription: ${result.error}'),
        ),
      );
      return;
    }
    await _load();
  }

  void _showAllTopTracks() {
    final page = _artistPage;
    if (page == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _AllTracksScreen(
          title: '${page.name} · Popular',
          tracks: page.top,
        ),
      ),
    );
  }

  Future<void> _playTracks(List<Track> tracks, {bool shuffle = false}) async {
    if (tracks.isEmpty) return;
    try {
      // Shuffle is a player mode, so Next/Previous and the indicator agree.
      await playerController.playTrack(tracks.first, queueTracks: tracks);
      playerController.setShuffle(shuffle);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Playback failed: $error')),
        );
      }
      return;
    }
    if (mounted) {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
      );
    }
  }
}

/// Scaffold for collection screens with artwork header.
class _CollectionScaffold extends StatelessWidget {
  const _CollectionScaffold({
    required this.title,
    required this.subtitle,
    this.artworkUrl,
    this.actions = const [],
    required this.slivers,
  });

  final String title;
  final String subtitle;
  final String? artworkUrl;
  final List<Widget> actions;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 280,
            pinned: true,
            stretch: true,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(title),
              titlePadding: const EdgeInsets.only(left: SpacingTokens.md, bottom: SpacingTokens.lg),
              collapseMode: CollapseMode.parallax,
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (artworkUrl != null)
                    Image.network(
                      artworkUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(color: theme.colorScheme.surfaceContainerHighest),
                    )
                  else
                    Container(color: theme.colorScheme.surfaceContainerHighest),
                  // Gradient overlay
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          theme.colorScheme.surface.withValues(alpha: 0.8),
                        ],
                        stops: const [0.5, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: actions,
          ),
          ...slivers,
        ],
      ),
    );
  }
}

/// Play/Shuffle button pair.
class _PlayShuffleButton extends StatelessWidget {
  const _PlayShuffleButton({
    required this.onPlay,
    required this.onShuffle,
  });

  final VoidCallback onPlay;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: SpacingTokens.md),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton.icon(
            onPressed: onPlay,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Play'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: SpacingTokens.lg,
                vertical: SpacingTokens.sm,
              ),
            ),
          ),
          const SizedBox(width: SpacingTokens.sm),
          OutlinedButton.icon(
            onPressed: onShuffle,
            icon: const Icon(Icons.shuffle),
            label: const Text('Shuffle'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: SpacingTokens.lg,
                vertical: SpacingTokens.sm,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-list view for an artist's popular tracks.
class _AllTracksScreen extends StatelessWidget {
  const _AllTracksScreen({required this.title, required this.tracks});

  final String title;
  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView.separated(
        padding: const EdgeInsets.all(SpacingTokens.md),
        itemCount: tracks.length,
        separatorBuilder: (_, _) => Divider(
          height: 1,
          indent: SpacingTokens.md,
          endIndent: SpacingTokens.md,
        ),
        itemBuilder: (context, index) => LibraryTrackTile(
          track: tracks[index],
          queueTracks: tracks,
          startIndex: index,
        ),
      ),
    );
  }
}

/// Release section for artist page.
class _ReleaseSection extends StatelessWidget {
  const _ReleaseSection({required this.release});

  final ReleaseDto release;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(release.title, style: TypographyTokens.titleMedium),
        const SizedBox(height: SpacingTokens.sm),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: release.cards.length,
            separatorBuilder: (_, _) => const SizedBox(width: SpacingTokens.md),
            itemBuilder: (context, index) {
              final card = release.cards[index];
              return CardItemWidget(card: card);
            },
          ),
        ),
      ],
    );
  }
}
