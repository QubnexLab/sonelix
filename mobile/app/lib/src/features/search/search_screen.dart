/// Search screen with debounced query, sections, and pagination.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../localization/labels.dart';
import '../../theme/glass.dart';

import '../../audio/audio_barrel.dart';
import '../../data/data_barrel.dart';
import '../../player/player_barrel.dart';
import '../../player/track_actions.dart';
import '../../theme/theme_barrel.dart';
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
      _searchFieldController.value = TextEditingValue(text: query,
          selection: TextSelection.collapsed(offset: query.length));
    }
    _controller.search();
    final store = await _historyStore;
    if (!mounted) return;
    setState(() => _recent = [query,
      ..._recent.where((old) => old.toLowerCase() != query.toLowerCase())].take(12).toList());
    await store.setStringList(_historyKey, _recent);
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
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Semantics(header: true, child: Text(tr(context, 'settings-search'),
              style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                fontSize: 34, fontWeight: FontWeight.bold, letterSpacing: -1.2)))),
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: GlassSurface(radius: 16, child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _searchFieldController,
              builder: (context, value, _) => _buildSearchField()))),
          Expanded(child: Consumer<YtmSearchController>(
          builder: (context, controller, _) {
            if (controller.query.isEmpty) {
              return _recent.isEmpty ? _buildEmptyState() : ListView(
                padding: const EdgeInsets.all(16), children: [
                  ListTile(contentPadding: EdgeInsets.zero,
                    title: Text(tr(context, 'mobile-recent-searches'),
                      style: Theme.of(context).textTheme.titleLarge),
                    trailing: IconButton(tooltip: tr(context, 'mobile-clear-recent'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        setState(() => _recent = []);
                        await (await _historyStore).remove(_historyKey);
                      })),
                  for (final query in _recent) ListTile(
                    leading: const Icon(Icons.history), title: Text(query),
                    onTap: () => _submit(query)),
                ]);
            }
            if (controller.loading && !controller.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (controller.error != null) {
              return _buildErrorState(controller);
            }
            if (!controller.hasData) {
              return _buildEmptyState();
            }

            return CustomScrollView(
              slivers: [
                // Filter tabs
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _FilterTabDelegate(controller: controller),
                ),
                // Suggestions (when query is short and no results yet)
                if (controller.suggestions != null &&
                    (controller.suggestions!.terms.isNotEmpty ||
                        controller.suggestions!.hits.isNotEmpty) &&
                    controller.allTracks.isEmpty &&
                    controller.allCards.isEmpty)
                  SliverToBoxAdapter(
                    child: _buildSuggestions(controller.suggestions!),
                  ),
                // Results
                if (controller.filter == SearchFilter.songs ||
                    controller.filter == SearchFilter.videos ||
                    controller.filter == SearchFilter.episodes)
                  _buildTracksList(controller)
                else
                  _buildCardsGrid(controller),
              ],
            );
          },
        ))]),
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
        hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        suffixIcon: _searchFieldController.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                tooltip: tr(context, 'nav-clear-search'),
                onPressed: () {
                  _searchFieldController.clear();
                  _controller.clear();
                },
              )
            : null,
      ),
      style: TypographyTokens.bodyLarge,
      textInputAction: TextInputAction.search,
      onSubmitted: _submit,
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.search,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: SpacingTokens.md),
          Text(
            'Search for music',
            style: TypographyTokens.titleMedium.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SpacingTokens.xs),
          Text(
            'Enter a query to search songs, artists, albums, and more',
            style: TypographyTokens.bodyMedium.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(YtmSearchController controller) {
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
              'Search failed',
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
              onPressed: () => controller.search(),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestions(SuggestionsResult suggestions) {
    if (suggestions.terms.isEmpty && suggestions.hits.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (suggestions.terms.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.all(SpacingTokens.md),
            child: Text('Suggestions', style: TypographyTokens.titleMedium),
          ),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: suggestions.terms.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              indent: SpacingTokens.md,
              endIndent: SpacingTokens.md,
            ),
            itemBuilder: (context, index) {
              final term = suggestions.terms[index];
              return ListTile(
                leading: const Icon(Icons.search),
                title: Text(term.text),
                onTap: () {
                  _searchFieldController.text = term.text;
                  _controller.updateQuery(term.text);
                  _controller.search();
                },
              );
            },
          ),
          if (suggestions.hits.isNotEmpty)
            const Divider(height: 1),
        ],
        if (suggestions.hits.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.all(SpacingTokens.md),
            child: Text('Top results', style: TypographyTokens.titleMedium),
          ),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: suggestions.hits.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              indent: SpacingTokens.md,
              endIndent: SpacingTokens.md,
            ),
            itemBuilder: (context, index) {
              final hit = suggestions.hits[index];
              return _SearchHitTile(
                hit: hit,
                onTap: () => _handleTarget(context, hit.target),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildTracksList(YtmSearchController controller) {
    final tracks = controller.allTracks;
    if (tracks.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Text(
            'No songs found',
            style: TypographyTokens.bodyMedium.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return SliverList.separated(
      itemCount: tracks.length + (controller.hasMore ? 1 : 0),
      separatorBuilder: (_, _) => Divider(
        height: 1,
        indent: SpacingTokens.md,
        endIndent: SpacingTokens.md,
      ),
      itemBuilder: (context, index) {
        if (index < tracks.length) {
          final track = tracks[index];
          return _TrackListTile(
            track: track,
            onTap: () => _playTrack(
              context,
              track,
              queueTracks: tracks,
              startIndex: index,
            ),
            onLongPress: () => showTrackActions(context, track),
          );
        }
        // Load more trigger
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
    );
  }

  Widget _buildCardsGrid(YtmSearchController controller) {
    final cards = controller.allCards;
    if (cards.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Text(
            'No results found',
            style: TypographyTokens.bodyMedium.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.8,
        crossAxisSpacing: SpacingTokens.md,
        mainAxisSpacing: SpacingTokens.md,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index < cards.length) {
            final card = cards[index];
            return _CardGridItem(
              card: card,
              onTap: () => _handleTarget(context, card.target),
            );
          }
          return const SizedBox.shrink();
        },
        childCount: cards.length,
      ),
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
            content: Text(
              'Failed to load track: ${result.error ?? 'Unknown error'}',
            ),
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
          SnackBar(content: Text('Playback failed: $error')),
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
                SnackBar(content: Text('Playback failed: $error')),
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

/// Filter tabs for search.
class _FilterTabDelegate extends SliverPersistentHeaderDelegate {
  final YtmSearchController controller;

  const _FilterTabDelegate({required this.controller});

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.sm),
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: SearchFilter.values.map((filter) {
            final selected = controller.filter == filter;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.xs),
              child: FilterChip(
                label: Text(filter.label),
                selected: selected,
                onSelected: (_) => controller.setFilter(filter),
                showCheckmark: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: SpacingTokens.md,
                  vertical: SpacingTokens.xs,
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  double get maxExtent => 48;

  @override
  double get minExtent => 48;

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) {
    // The same controller mutates its filter, so identity is not enough.
    return true;
  }
}

/// Search hit tile in suggestions.
class _SearchHitTile extends StatelessWidget {
  const _SearchHitTile({required this.hit, required this.onTap});

  final CardItem hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: hit.thumbnailUrl != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(RadiusTokens.sm),
              child: Image.network(
                hit.thumbnailUrl!,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 48,
                  height: 48,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: Icon(
                    _iconForTarget(hit.target),
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          : Container(
              width: 48,
              height: 48,
              color: theme.colorScheme.surfaceContainerHighest,
              child: Icon(
                _iconForTarget(hit.target),
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
      title: Text(hit.title, style: TypographyTokens.bodyMedium),
      subtitle: hit.subtitle.isNotEmpty
          ? Text(hit.subtitle, style: TypographyTokens.bodySmall.copyWith(
              color: theme.colorScheme.onSurfaceVariant))
          : null,
      onTap: onTap,
    );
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

/// Track list tile.
class _TrackListTile extends StatelessWidget {
  const _TrackListTile({required this.track, required this.onTap, this.onLongPress});

  final Track track;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: track.thumbnailUrl != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(RadiusTokens.sm),
              child: Image.network(
                track.thumbnailUrl!,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 48,
                  height: 48,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: Icon(
                    Icons.music_note,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          : Container(
              width: 48,
              height: 48,
              color: theme.colorScheme.surfaceContainerHighest,
              child: Icon(
                Icons.music_note,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
      title: Text(track.title, style: TypographyTokens.bodyMedium),
      subtitle: Text(
        track.artistLine,
        style: TypographyTokens.bodySmall.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: track.duration != null
          ? Text(
              _formatDuration(track.duration!),
              style: TypographyTokens.labelSmall.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : null,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  String _formatDuration(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }
}

/// Card grid item.
class _CardGridItem extends StatelessWidget {
  const _CardGridItem({required this.card, required this.onTap});

  final CardItem card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitleWidget = card.subtitle.isNotEmpty
        ? Text(
            card.subtitle,
            style: TypographyTokens.labelSmall.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          )
        : const SizedBox.shrink();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(RadiusTokens.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildImageWidget(context, theme),
          const SizedBox(height: SpacingTokens.xs),
          Text(
            card.title,
            style: TypographyTokens.bodySmall.copyWith(fontWeight: FontWeight.w500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitleWidget,
        ],
      ),
    );
  }

  Widget _buildImageWidget(BuildContext context, ThemeData theme) {
    final imageWidget = card.thumbnailUrl != null
        ? Image.network(
            card.thumbnailUrl!,
            fit: BoxFit.cover,
            width: double.infinity,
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
          );

    return AspectRatio(
      aspectRatio: card.round ? 1 : 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          card.round ? RadiusTokens.full : RadiusTokens.sm,
        ),
        child: imageWidget,
      ),
    );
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
