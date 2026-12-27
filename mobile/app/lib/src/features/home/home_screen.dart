/// Home screen with chips, shelves, pull-to-refresh, and pagination.
library;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../audio/audio_handler.dart';
import '../../data/data_barrel.dart';
import '../../data/listening_history.dart';
import '../../data/models.dart' as m;
import '../../features/collection/collection_barrel.dart';
import '../../player/player_barrel.dart';
import '../../localization/labels.dart';
import '../../shell/settings_sheet.dart';
import '../../theme/theme_barrel.dart';
import '../../widgets/widgets_barrel.dart';
import 'home_controller.dart';

/// Home screen widget.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeController _controller;
  late bool _wasSignedIn;
  Future<List<ListeningHistoryEntry>>? _recentFuture;

  @override
  void initState() {
    super.initState();
    _controller = HomeController();
    _wasSignedIn = AuthController.instance.signedIn;
    AuthController.instance.addListener(_onAuthChanged);
    _recentFuture = _loadRecent();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.load();
    });
  }

  Future<List<ListeningHistoryEntry>> _loadRecent() async {
    final prefs = await SharedPreferences.getInstance();
    return ListeningHistoryStore(prefs).load().take(12).toList();
  }

  Future<void> _refreshAll() async {
    setState(() { _recentFuture = _loadRecent(); });
    await _controller.refresh();
  }

  void _onAuthChanged() {
    final signedIn = AuthController.instance.signedIn;
    if (signedIn == _wasSignedIn) return;
    _wasSignedIn = signedIn;
    // The personal feed replaces the anonymous one after sign-in/out.
    _controller.refresh();
  }

  @override
  void dispose() {
    AuthController.instance.removeListener(_onAuthChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final shelves = _controller.homePage?.shelves.where((shelf) =>
              shelf.isSongRows ? shelf.tracks.isNotEmpty : shelf.cards.isNotEmpty).toList() ?? <Shelf>[];
          return RefreshIndicator(
            onRefresh: _refreshAll,
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Builder(builder: (context) {
                    final scheme = Theme.of(context).colorScheme;
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(
                        SpacingTokens.lg,
                        SpacingTokens.md,
                        SpacingTokens.md,
                        SpacingTokens.sm,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(RadiusTokens.md + 2),
                            ),
                            child: Image.asset(
                              'assets/brand/signal.png',
                              semanticLabel: 'Sonelix',
                            ),
                          ),
                          const SizedBox(width: SpacingTokens.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    'Sonelix',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineLarge
                                        ?.copyWith(
                                          fontSize: 27,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.8,
                                        ),
                                  ),
                                ),
                                Text(
                                  tr(context, 'mobile-brand-tagline'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TypographyTokens.bodySmall.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton.filledTonal(
                            icon: const Icon(Icons.tune_rounded),
                            tooltip: tr(context, 'settings-title'),
                            onPressed: () => showSettingsSheet(context),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
                // Mood chips
                if (_controller.hasData && _controller.homePage!.chips.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _buildChipsSection(_controller),
                  ),

                SliverToBoxAdapter(
                  child: FutureBuilder<List<ListeningHistoryEntry>>(
                    future: _recentFuture,
                    builder: (context, snap) {
                      final items = snap.data ?? const <ListeningHistoryEntry>[];
                      if (items.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: SpacingTokens.md),
                            child: SoneliSectionHeader(title: 'Recently played'),
                          ),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.fromLTRB(
                              SpacingTokens.lg,
                              SpacingTokens.xs,
                              SpacingTokens.lg,
                              SpacingTokens.xs,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: SpacingTokens.md,
                              children: [
                                for (final e in items)
                                  SoneliArtworkCard(
                                    width: 136,
                                    title: e.title,
                                    subtitle: e.subtitle,
                                    artworkUrl: e.artworkUrl,
                                    semanticLabel: e.title,
                                    onTap: () {
                                      if (e.source == 'local') {
                                        // Local files need SAF permission; open via library.
                                        return;
                                      }
                                      playerController.playTrack(m.Track(
                                        id: e.id,
                                        title: e.title,
                                        artists: [m.Link(name: e.subtitle, id: '')],
                                        thumbs: e.artworkUrl != null && e.artworkUrl!.isNotEmpty
                                            ? [m.Thumb(url: e.artworkUrl!, width: 0, height: 0)]
                                            : const [],
                                      ));
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

                // Shelves
                if (_controller.loading && !_controller.hasData)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: SoneliLoadingState(label: 'Loading your mix…'),
                  )
                else if (_controller.error != null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: SoneliErrorState(
                      title: 'Failed to load home',
                      message: _controller.error,
                      onRetry: () => _controller.load(),
                    ),
                  )
                else if (_controller.hasData)
                  SliverList.separated(
                    itemCount: shelves.length +
                        (_controller.hasMore ? 1 : 0),
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: SpacingTokens.lg),
                    itemBuilder: (context, index) {
                      if (index < shelves.length) {
                        return _buildShelf(shelves[index]);
                      }
                      // Load more trigger
                      if (_controller.hasMore && !_controller.loadingMore) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _controller.loadMore();
                        });
                      }
                      return _controller.loadingMore
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(SpacingTokens.lg),
                                child: CircularProgressIndicator(),
                              ),
                            )
                          : const SizedBox.shrink();
                    },
                  )
                else
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: SoneliEmptyState(
                      icon: Icons.explore_off_rounded,
                      title: 'Nothing here yet',
                      message: 'Pull down to refresh, or pick a mood above.',
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildChipsSection(HomeController controller) {
    final scheme = Theme.of(context).colorScheme;
    final chips = controller.homePage!.chips;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(
        SpacingTokens.lg,
        SpacingTokens.xs,
        SpacingTokens.lg,
        SpacingTokens.sm,
      ),
      child: Row(
        spacing: SpacingTokens.sm,
        children: [
          for (final chip in chips)
            FilterChip(
              shape: const StadiumBorder(),
              side: BorderSide(
                color: chip.selected
                    ? Colors.transparent
                    : (MediaQuery.highContrastOf(context)
                        ? scheme.onSurface
                        : scheme.outlineVariant),
              ),
              backgroundColor: scheme.surfaceContainerHigh,
              selectedColor: scheme.primary,
              labelStyle: TypographyTokens.labelLarge.copyWith(
                color: chip.selected ? scheme.onPrimary : scheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
              label: Text(chip.title),
              selected: chip.selected,
              onSelected: (_) {
                if (chip.params != null) {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MoodScreen(params: chip.params!, title: chip.title),
                    ),
                  );
                } else {
                  controller.load();
                }
              },
              showCheckmark: false,
            ),
        ],
      ),
    );
  }

  Widget _buildShelf(Shelf shelf) {
    final count = shelf.isSongRows ? shelf.tracks.length : shelf.cards.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SoneliSectionHeader(
          title: shelf.title,
          subtitle: shelf.strapline,
          actionIcon: count > 1 ? Icons.chevron_right_rounded : null,
          actionTooltip: tr(context, 'mobile-see-all'),
          onAction: count > 1 ? () => _openShelf(shelf) : null,
        ),
        const SizedBox(height: SpacingTokens.xs),
        HomeShelfItems(shelf: shelf),
      ],
    );
  }

  void _openShelf(Shelf shelf) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (context) => Scaffold(
        appBar: AppBar(title: Text(shelf.title)),
        body: ListView.separated(
          padding: const EdgeInsets.all(SpacingTokens.lg),
          itemCount: shelf.isSongRows ? shelf.tracks.length : shelf.cards.length,
          separatorBuilder: (_, _) => const SizedBox(height: SpacingTokens.md),
          itemBuilder: (context, i) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: shelf.isSongRows
                ? TrackCard(track: shelf.tracks[i], queue: shelf.tracks, index: i, width: 180)
                : CardItemWidget(card: shelf.cards[i]),
          ),
        ),
      ),
    ));
  }
}

/// Horizontal scrolling leaves the cross-axis unconstrained so the shelf
/// takes the height of its actual artwork and scaled captions.
class HomeShelfItems extends StatelessWidget {
  const HomeShelfItems({super.key, required this.shelf});
  final Shelf shelf;

  @override
  Widget build(BuildContext context) {
    final items = shelf.isSongRows
        ? [for (final (index, track) in shelf.tracks.indexed)
            TrackCard(track: track, width: 160, queue: shelf.tracks, index: index)]
        : [for (final card in shelf.cards) CardItemWidget(card: card)];
    if (items.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SpacingTokens.md,
        children: items,
      ),
    );
  }
}

/// Compact track card for song rows.
class TrackCard extends StatelessWidget {
  const TrackCard({super.key, required this.track, required this.width,
    this.queue, this.index = 0});

  final Track track;
  final double width;
  final List<Track>? queue;
  final int index;

  @override
  Widget build(BuildContext context) {
    return SoneliArtworkCard(
      width: width,
      title: track.title,
      subtitle: track.artistLine,
      artworkUrl: track.thumbnailUrl,
      icon: Icons.music_note_rounded,
      semanticLabel: track.title,
      titleStyle: TypographyTokens.bodySmall.copyWith(
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      onTap: () => _playTrack(context),
    );
  }

  Future<void> _playTrack(BuildContext context) async {
    try {
      final loading = playerController.playTrack(track, queueTracks: queue, startIndex: index);
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
      );
      await loading;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, 'mobile-playback-failed'))),
        );
      }
      return;
    }
  }
}

/// Card item widget for shelves.
class CardItemWidget extends StatelessWidget {
  const CardItemWidget({super.key, required this.card});

  final CardItem card;

  @override
  Widget build(BuildContext context) {
    return SoneliArtworkCard(
      width: 160,
      title: card.title,
      subtitle: card.subtitle,
      artworkUrl: card.thumbnailUrl,
      aspectRatio: card.round || card.target.type == TargetType.album ? 1 : 16 / 9,
      circle: card.round,
      icon: _iconForTarget(card.target),
      semanticLabel: card.title,
      titleStyle: TypographyTokens.bodySmall.copyWith(
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      onTap: () => _handleCardTap(context),
    );
  }

  Future<void> _handleCardTap(BuildContext context) async {
    final target = card.target;
    final id = target.id;
    switch (target.type) {
      case TargetType.song:
        // Song cards carry a full Track; only some carry a bare video id.
        final track = target.track;
        if (track != null) {
          try {
            await playerController.playTrack(track);
          } catch (error) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(tr(context, 'mobile-playback-failed'))),
              );
            }
          }
        } else if (id != null) {
          await _playSong(context, id);
        }
      case TargetType.album:
        if (id != null && context.mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => CollectionScreen(id: id, type: CollectionType.album)),
          );
        }
      case TargetType.playlist:
        if (id != null && context.mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => CollectionScreen(id: id, type: CollectionType.playlist)),
          );
        }
      case TargetType.artist:
        if (id != null && context.mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => CollectionScreen(id: id, type: CollectionType.artist)),
          );
        }
    }
  }

  Future<void> _playSong(BuildContext context, String videoId) async {
    final api = YtmApiClient.instance;
    final result = await api.song(videoId, auth: false);
    if (result is! Ok || result.data == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, 'mobile-track-load-failed'))),
        );
      }
      return;
    }
    final track = result.data!;
    try {
      await playerController.playTrack(track);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, 'mobile-playback-failed'))),
        );
      }
      return;
    }
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
      );
    }
  }

  IconData _iconForTarget(CardTarget target) {
    return switch (target.type) {
      TargetType.song => Icons.music_note_rounded,
      TargetType.album => Icons.album_rounded,
      TargetType.playlist => Icons.queue_music_rounded,
      TargetType.artist => Icons.person_rounded,
    };
  }
}

/// Mood/genre screen.
class MoodScreen extends StatelessWidget {
  const MoodScreen({super.key, required this.params, required this.title, this.loadMood});

  final String params;
  final String title;
  final Future<ApiResult<MoodPage>> Function(String)? loadMood;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: _MoodScreenBody(
        key: ValueKey(params),
        params: params,
        loadMood: loadMood ?? YtmApiClient.instance.mood,
      ),
    );
  }
}

class _MoodScreenBody extends StatefulWidget {
  const _MoodScreenBody({super.key, required this.params, required this.loadMood});

  final String params;
  final Future<ApiResult<MoodPage>> Function(String) loadMood;

  @override
  State<_MoodScreenBody> createState() => _MoodScreenBodyState();
}

class _MoodScreenBodyState extends State<_MoodScreenBody> {
  MoodPage? _page;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.loadMood(widget.params).timeout(const Duration(seconds: 15));
      if (!mounted) return;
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Widget _staleBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerHigh,
      margin: const EdgeInsets.all(SpacingTokens.md),
      child: ListTile(
        leading: Icon(
          Icons.cloud_off_rounded,
          color: scheme.onSurface.withOpacity(0.6),
          size: 28,
        ),
        title: Text(
          tr(context, 'mobile-offline'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        subtitle: Text(
          tr(context, 'ui-try-again'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withOpacity(0.5),
              ),
        ),
        trailing: IconButton(
          icon: Icon(
            Icons.refresh,
            color: scheme.primary,
            size: 24,
          ),
          onPressed: _controller.refresh,
          tooltip: tr(context, 'retry'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SoneliLoadingState(label: 'Loading this mix…');
    }
    if (_error != null) {
      return SoneliErrorState(
        title: 'Failed to load',
        message: _error,
        onRetry: _load,
      );
    }
    if (_controller.stale && _controller.homePage != null) {
      return _staleBanner(context);
    }
    if (_page == null) {
      return const SoneliEmptyState(
        icon: Icons.music_off_rounded,
        title: 'No content',
        message: 'This mix does not have any tracks yet.',
      );
    }

    return CustomScrollView(
      slivers: [
        SliverList.separated(
          itemCount: _page!.shelves.length,
          separatorBuilder: (_, _) => const SizedBox(height: SpacingTokens.lg),
          itemBuilder: (context, index) {
            final shelf = _page!.shelves[index];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoneliSectionHeader(title: shelf.title),
                const SizedBox(height: SpacingTokens.xs),
                HomeShelfItems(shelf: shelf),
              ],
            );
          },
        ),
      ],
    );
  }
}
