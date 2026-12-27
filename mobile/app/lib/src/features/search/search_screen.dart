/// Search screen with debounced query, sections, and pagination.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../audio/audio_barrel.dart';
import '../../data/data_barrel.dart';
import '../../localization/labels.dart';
import '../../player/player_barrel.dart';
import '../../player/track_actions.dart';
import '../../theme/glass.dart';
import '../../theme/theme_barrel.dart';
import '../../widgets/widgets_barrel.dart';
import '../collection/collection_barrel.dart';
import 'search_controller.dart';

/// Search screen widget.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final YtmSearchController _controller;
  final _searchFieldController = TextEditingController();
  final _focusNode = FocusNode();
  final _historyStore = SharedPreferences.getInstance();
  static const _historyKey = 'submitted_searches_v1';
  List<String> _recent = [];

  @override
  void initState() {
    super.initState();
    _controller = YtmSearchController();
    _historyStore.then((store) {
      if (mounted) setState(() => _recent = store.getStringList(_historyKey) ?? []);
    });
    _searchFieldController.addListener(() {
      _controller.updateQuery(_searchFieldController.text);
    });
  }

  Future<void> _submit(String text) async {
    final query = text.trim();
    if (query.isEmpty) return;
    _focusNode.unfocus();
    if (_searchFieldController.text != query) {
      _searchFieldController.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    }
    _controller.search();
    final store = await _historyStore;
    if (!mounted) return;
    setState(() => _recent = [
          query,
          ..._recent.where((old) => old.toLowerCase() != query.toLowerCase()),
        ].take(12).toList());
    await store.setStringList(_historyKey, _recent);
  }

  Future<void> _clearRecent() async {
    setState(() => _recent = []);
    await (await _historyStore).remove(_historyKey);
  }

  @override
  void dispose() {
    _controller.dispose();
    _searchFieldController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _controller,
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SpacingTokens.lg,
                SpacingTokens.md,
                SpacingTokens.lg,
                SpacingTokens.md,
              ),
              child: SoneliScreenTitle(tr(context, 'settings-search')),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SpacingTokens.lg,
                0,
                SpacingTokens.lg,
                SpacingTokens.sm,
              ),
              child: GlassSurface(
                radius: 20,
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _searchFieldController,
                  builder: (context, value, _) => _buildSearchField(),
                ),
              ),
            ),
            Expanded(
              child: Consumer<YtmSearchController>(
                builder: (context, controller, _) {
                  if (controller.query.isEmpty) {
                    return _recent.isEmpty ? _buildEmptyState() : _buildRecentSearches();
                  }
                  if (controller.loading && !controller.hasData) {
                    return const SoneliLoadingState(label: 'Searching…');
                  }
                  if (controller.error != null) {
                    return _buildErrorState(controller);
                  }
                  if (!controller.hasData) {
                    return _buildEmptyState();
                  }

                  return CustomScrollView(
                    slivers: [
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _FilterTabDelegate(
                          controller: controller,
                          textScaler: MediaQuery.textScalerOf(context),
                        ),
                      ),
                      if (controller.suggestions != null &&
                          (controller.suggestions!.terms.isNotEmpty ||
                              controller.suggestions!.hits.isNotEmpty) &&
                          controller.allTracks.isEmpty &&
                          controller.allCards.isEmpty)
                        SliverToBoxAdapter(
                          child: _buildSuggestions(controller.suggestions!),
                        ),
                      if (controller.filter == SearchFilter.songs ||
                          controller.filter == SearchFilter.videos ||
                          controller.filter == SearchFilter.episodes)
                        _buildTracksList(controller)
                      else
                        _buildCardsGrid(controller),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    final theme = Theme.of(context);
    return TextField(
      controller: _searchFieldController,
      focusNode: _focusNode,
      decoration: InputDecoration(
        hintText: tr(context, 'mobile-search-hint'),
        filled: false,
        prefixIcon: const Icon(Icons.search_rounded),
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        suffixIcon: _searchFieldController.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear_rounded),
                tooltip: tr(context, 'nav-clear-search'),
                onPressed: () {
                  _searchFieldController.clear();
                  _controller.clear();
                },
              )
            : null,
      ),
      style: TypographyTokens.bodyLarge.copyWith(color: theme.colorScheme.onSurface),
      textInputAction: TextInputAction.search,
      onSubmitted: _submit,
    );
  }

  Widget _buildRecentSearches() {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        SpacingTokens.lg,
        SpacingTokens.sm,
        SpacingTokens.lg,
        SpacingTokens.xl,
      ),
      children: [
        SoneliSectionHeader(
          title: tr(context, 'mobile-recent-searches'),
          padding: EdgeInsets.zero,
          actionIcon: Icons.delete_outline_rounded,
          actionTooltip: tr(context, 'mobile-clear-recent'),
          onAction: _clearRecent,
        ),
        const SizedBox(height: SpacingTokens.xs),
        for (final query in _recent)
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(RadiusTokens.lg),
              onTap: () => _submit(query),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SpacingTokens.sm,
                  vertical: SpacingTokens.sm + 2,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.history_rounded, size: 18, color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(width: SpacingTokens.md),
                    Expanded(
                      child: Text(
                        query,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TypographyTokens.bodyLarge.copyWith(color: scheme.onSurface),
                      ),
                    ),
                    Icon(Icons.north_west_rounded, size: 18, color: scheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return const SoneliEmptyState(
      icon: Icons.search_rounded,
      title: 'Search for music',
      message: 'Enter a query to search songs, artists, albums, and more.',
    );
  }

  Widget _buildErrorState(YtmSearchController controller) {
    return SoneliErrorState(
      title: 'Search failed',
      message: controller.error,
      onRetry: () => controller.search(),
    );
  }

  Widget _buildSuggestions(SuggestionsResult suggestions) {
    if (suggestions.terms.isEmpty && suggestions.hits.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (suggestions.terms.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(SpacingTokens.lg, SpacingTokens.md, SpacingTokens.lg, SpacingTokens.xs),
            child: SoneliSectionHeader(title: 'Suggestions', padding: EdgeInsets.zero),
          ),
          for (final term in suggestions.terms)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
              child: SoneliTrackTile(
                title: term.text,
                artworkIcon: Icons.search_rounded,
                artworkSize: 40,
                onTap: () {
                  _searchFieldController.text = term.text;
                  _controller.updateQuery(term.text);
                  _controller.search();
                },
              ),
            ),
        ],
        if (suggestions.hits.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(SpacingTokens.lg, SpacingTokens.md, SpacingTokens.lg, SpacingTokens.xs),
            child: SoneliSectionHeader(title: 'Top results', padding: EdgeInsets.zero),
          ),
          for (final hit in suggestions.hits)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
              child: SoneliTrackTile(
                title: hit.title,
                subtitle: hit.subtitle,
                artworkUrl: hit.thumbnailUrl,
                artworkIcon: _iconForTarget(hit.target),
                onTap: () => _handleTarget(context, hit.target),
              ),
            ),
          const SizedBox(height: SpacingTokens.sm),
        ],
      ],
    );
  }

  Widget _buildTracksList(YtmSearchController controller) {
    final tracks = controller.allTracks;
    if (tracks.isEmpty) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: SoneliEmptyState(
          icon: Icons.music_off_rounded,
          title: 'No songs found',
          message: 'Try a different spelling or a broader search.',
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(
        SpacingTokens.sm,
        SpacingTokens.xs,
        SpacingTokens.sm,
        SpacingTokens.xl,
      ),
      sliver: SliverList.separated(
        itemCount: tracks.length + (controller.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 2),
        itemBuilder: (context, index) {
          if (index < tracks.length) {
            final track = tracks[index];
            return SoneliTrackTile(
              title: track.title,
              subtitle: track.artistLine,
              caption: track.album?.name,
              artworkUrl: track.thumbnailUrl,
              trailingText: track.duration != null ? _formatDuration(track.duration!) : null,
              onTap: () => _playTrack(
                context,
                track,
                queueTracks: tracks,
                startIndex: index,
              ),
              onLongPress: () => showTrackActions(context, track),
            );
          }
          if (controller.hasMore && !controller.loadingMore) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              controller.loadMore();
            });
          }
          return controller.loadingMore
              ? const Padding(
                  padding: EdgeInsets.all(SpacingTokens.lg),
                  child: Center(child: CircularProgressIndicator()),
                )
              : const SizedBox.shrink();
        },
      ),
    );
  }

  Widget _buildCardsGrid(YtmSearchController controller) {
    final cards = controller.allCards;
    if (cards.isEmpty) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: SoneliEmptyState(
          icon: Icons.search_off_rounded,
          title: 'No results found',
          message: 'Try a different spelling or a broader search.',
        ),
      );
    }
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = width >= 720 ? 4 : (width >= 480 ? 3 : 2);
        final textScaler = MediaQuery.textScalerOf(context);
        final itemWidth =
            (width - SpacingTokens.lg * 2 - SpacingTokens.md * (columns - 1)) / columns;
        final textBlock = SpacingTokens.sm +
            textScaler.scale(14) * 1.5 +
            2 +
            textScaler.scale(11) * 1.5 +
            SpacingTokens.sm;
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            SpacingTokens.lg,
            SpacingTokens.sm,
            SpacingTokens.lg,
            SpacingTokens.xl,
          ),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: SpacingTokens.lg,
              crossAxisSpacing: SpacingTokens.md,
              mainAxisExtent: itemWidth + textBlock,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final card = cards[index];
                return SoneliArtworkCard(
                  title: card.title,
                  subtitle: card.subtitle,
                  artworkUrl: card.thumbnailUrl,
                  circle: card.round,
                  icon: _iconForTarget(card.target),
                  semanticLabel: card.title,
                  onTap: () => _handleTarget(context, card.target),
                );
              },
              childCount: cards.length,
            ),
          ),
        );
      },
    );
  }

  Future<void> _playTrack(
    BuildContext context,
    Track track, {
    List<Track>? queueTracks,
    int? startIndex,
  }) {
    return _playSong(
      context,
      track.id,
      queueTracks: queueTracks,
      startIndex: startIndex,
    );
  }

  Future<void> _playSong(
    BuildContext context,
    String videoId, {
    List<Track>? queueTracks,
    int? startIndex,
  }) async {
    final api = YtmApiClient.instance;
    final result = await api.song(videoId, auth: false);
    if (result is! Ok || result.data == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr(context, 'mobile-track-load-failed')),
          ),
        );
      }
      return;
    }
    try {
      await playerController.playTrack(
        result.data!,
        queueTracks: queueTracks,
        startIndex: startIndex ?? 0,
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, 'mobile-playback-failed'))),
        );
      }
      return;
    }
    if (context.mounted) {
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
      );
    }
  }

  Future<void> _handleTarget(BuildContext context, CardTarget target) async {
    final id = target.id;
    switch (target.type) {
      case TargetType.song:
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
            return;
          }
          if (context.mounted) {
            await Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
            );
          }
        } else if (id != null) {
          await _playSong(context, id);
        }
      case TargetType.album:
        if (id != null) await _openCollection(context, id, CollectionType.album);
      case TargetType.playlist:
        if (id != null) await _openCollection(context, id, CollectionType.playlist);
      case TargetType.artist:
        if (id != null) await _openCollection(context, id, CollectionType.artist);
    }
  }

  Future<void> _openCollection(
    BuildContext context,
    String id,
    CollectionType type,
  ) async {
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CollectionScreen(id: id, type: type),
      ),
    );
  }
}

String _formatDuration(int seconds) {
  final mins = seconds ~/ 60;
  final secs = seconds % 60;
  return '$mins:${secs.toString().padLeft(2, '0')}';
}

IconData _iconForTarget(CardTarget target) {
  return switch (target.type) {
    TargetType.song => Icons.music_note_rounded,
    TargetType.album => Icons.album_rounded,
    TargetType.playlist => Icons.queue_music_rounded,
    TargetType.artist => Icons.person_rounded,
  };
}

/// Filter tabs for search.
class _FilterTabDelegate extends SliverPersistentHeaderDelegate {
  final YtmSearchController controller;
  final TextScaler textScaler;

  const _FilterTabDelegate({required this.controller, required this.textScaler});

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final scheme = Theme.of(context).colorScheme;
    final scaffold = Theme.of(context).scaffoldBackgroundColor;
    return Material(
      color: scaffold,
      child: SizedBox(
        height: maxExtent,
        child: Stack(
          children: [
            ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                SpacingTokens.md,
                SpacingTokens.xs,
                SpacingTokens.xl,
                SpacingTokens.xs,
              ),
              children: [
                for (final filter in SearchFilter.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SpacingTokens.xs,
                      vertical: SpacingTokens.xs,
                    ),
                    child: FilterChip(
                      label: Text(filter.label),
                      selected: controller.filter == filter,
                      onSelected: (_) => controller.setFilter(filter),
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      side: BorderSide(
                        color: controller.filter == filter
                            ? Colors.transparent
                            : (MediaQuery.highContrastOf(context)
                                ? scheme.onSurface
                                : scheme.outlineVariant),
                      ),
                      backgroundColor: scheme.surfaceContainerHigh,
                      selectedColor: scheme.primary,
                      labelStyle: TypographyTokens.labelLarge.copyWith(
                        color: controller.filter == filter ? scheme.onPrimary : scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            // A soft edge makes the horizontal overflow visible without
            // covering the selected chip or intercepting taps.
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 28,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        scaffold.withValues(alpha: 0.0),
                        scaffold.withValues(alpha: 0.92),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  double get maxExtent {
    final scaled = (textScaler.scale(14) - 14) * 2.2;
    final extra = scaled < 0 ? 0.0 : (scaled > 44 ? 44.0 : scaled);
    return 52 + extra;
  }

  @override
  double get minExtent => maxExtent;

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) {
    // The same controller mutates its filter, so identity is not enough.
    return true;
  }
}
