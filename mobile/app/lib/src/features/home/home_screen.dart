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
                SliverToBoxAdapter(child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
                  child: Row(children: [
                      Image.asset('assets/brand/signal.png', width: 36, height: 36, semanticLabel: 'Sonelix'),
                      const SizedBox(width: 8),
                      Expanded(child: Semantics(header: true, child: Text(
                      'Sonelix',
                      style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.7),
                    ))),
                    IconButton(icon: const Icon(Icons.tune_rounded),
                        tooltip: tr(context, 'settings-title'),
                        onPressed: () => showSettingsSheet(context)),
                  ]),
                )),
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
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          child: Text('Recently played', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                        ),
                        SizedBox(
                          height: 190,
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            scrollDirection: Axis.horizontal,
                            itemCount: items.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 12),
                            itemBuilder: (context, i) {
                              final e = items[i];
                              return InkWell(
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
                                child: SizedBox(width: 132, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  ClipRRect(borderRadius: BorderRadius.circular(12), child: e.artworkUrl != null && e.artworkUrl!.isNotEmpty
                                    ? Image.network(e.artworkUrl!, width: 132, height: 132, fit: BoxFit.cover, errorBuilder: (context, error, stackTrace) => _fallbackArt(context))
                                    : _fallbackArt(context)),
                                  const SizedBox(height: 8),
                                  Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                                  Text(e.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                                ])),
                              );
                            },
                          ),
                        ),
                      ]);
                    },
                  ),
                ),

                // Shelves
                if (_controller.loading && !_controller.hasData)
                  const SliverFillRemaining(
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_controller.error != null)
                  SliverFillRemaining(
                    child: _buildErrorState(_controller),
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
                    child: Center(child: Text('No content')),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _fallbackArt(BuildContext context) {
    return Container(width: 132, height: 132, color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Icon(Icons.music_note));
  }

  Widget _buildChipsSection(HomeController controller) {
    final chips = controller.homePage!.chips;
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: SpacingTokens.sm),
        itemBuilder: (context, index) {
          final chip = chips[index];
          return FilterChip(
            shape: const StadiumBorder(),
            side: MediaQuery.highContrastOf(context)
                ? BorderSide(color: Theme.of(context).colorScheme.onSurface)
                : BorderSide.none,
            backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .08),
            label: Text(chip.title),
            selected: chip.selected,
            onSelected: (_) {
              // Navigate to mood page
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
          );
        },
      ),
    );
  }

  Widget _buildShelf(Shelf shelf) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Shelf header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shelf.title,
                      style: TypographyTokens.titleLarge.copyWith(
                        fontWeight: FontWeight.w600, fontSize: 23, letterSpacing: -.5),
                    ),
                    if (shelf.strapline != null)
                      Text(
                        shelf.strapline!,
                        style: TypographyTokens.bodySmall.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if ((shelf.isSongRows ? shelf.tracks.length : shelf.cards.length) > 1)
                IconButton(
                  tooltip: tr(context, 'mobile-see-all'),
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (context) => Scaffold(
                      appBar: AppBar(title: Text(shelf.title)),
                      body: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: shelf.isSongRows ? shelf.tracks.length : shelf.cards.length,
                        itemBuilder: (context, i) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Align(alignment: AlignmentDirectional.centerStart,
                            child: shelf.isSongRows
                              ? TrackCard(track: shelf.tracks[i], queue: shelf.tracks, index: i, width: 180)
                              : CardItemWidget(card: shelf.cards[i])),
                        ),
                      ),
                    ),
                  )),
                ),
            ],
          ),
        ),
        const SizedBox(height: SpacingTokens.sm),
        // Shelf content
        HomeShelfItems(shelf: shelf),
      ],
    );
  }

  Widget _buildErrorState(HomeController controller) {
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
              'Failed to load home',
              style: TypographyTokens.titleMedium,
            ),
            const SizedBox(height: SpacingTokens.xs),
            Text(
              controller.error ?? 'Unknown error',
              style: TypographyTokens.bodyMedium.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: SpacingTokens.lg),
            FilledButton(
              onPressed: () => controller.load(),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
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
      padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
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
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: () => _playTrack(context),
        borderRadius: BorderRadius.circular(RadiusTokens.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(RadiusTokens.sm),
                child: track.thumbnailUrl != null
                    ? Image.network(
                        track.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: Icon(
                            Icons.music_note,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : Container(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.music_note,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: SpacingTokens.xs),
            Text(
              track.title,
              style: TypographyTokens.bodySmall.copyWith(fontWeight: FontWeight.w500),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              track.artistLine,
              style: TypographyTokens.labelSmall.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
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
          SnackBar(content: Text('Playback failed: $error')),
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
    final theme = Theme.of(context);
    return SizedBox(
      width: 160,
      child: InkWell(
        onTap: () => _handleCardTap(context),
        borderRadius: BorderRadius.circular(
          card.round ? RadiusTokens.full : RadiusTokens.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: card.round || card.target.type == TargetType.album ? 1 : 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  card.round ? RadiusTokens.full : RadiusTokens.sm,
                ),
                child: card.thumbnailUrl != null
                    ? Image.network(
                        card.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: Icon(
                            _iconForTarget(card.target),
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : Container(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Icon(
                          _iconForTarget(card.target),
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: SpacingTokens.xs),
            Text(
              card.title,
              style: TypographyTokens.bodySmall.copyWith(fontWeight: FontWeight.w500),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (card.subtitle.isNotEmpty)
              Text(
                card.subtitle,
                style: TypographyTokens.labelSmall.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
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
                SnackBar(content: Text('Playback failed: $error')),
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
          SnackBar(content: Text('Failed to load track: ${result.error ?? "Unknown error"}')),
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
          SnackBar(content: Text('Playback failed: $error')),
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
      TargetType.song => Icons.music_note,
      TargetType.album => Icons.album,
      TargetType.playlist => Icons.queue_music,
      TargetType.artist => Icons.person,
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Failed to load: $_error'),
            const SizedBox(height: SpacingTokens.md),
            FilledButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_page == null) {
      return const Center(child: Text('No content'));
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
                  child: Text(shelf.title, style: TypographyTokens.titleLarge),
                ),
                const SizedBox(height: SpacingTokens.sm),
                HomeShelfItems(shelf: shelf),
              ],
            );
          },
        ),
      ],
    );
  }
}
