/// Library screen with tabs for playlists, albums, artists, and songs.
library;

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/audio_handler.dart';
import '../../data/data_barrel.dart';
import '../../localization/labels.dart';
import '../../player/player_barrel.dart';
import '../../player/track_actions.dart';
import '../../shell/settings_sheet.dart';
import '../../theme/theme_barrel.dart';
import '../../widgets/widgets_barrel.dart';
import '../collection/collection_screen.dart';
import 'favorites_screen.dart';
import 'history_screen.dart';
import 'library_controller.dart';
import 'local_catalog.dart';
import 'playlists_screen.dart';

/// Library screen widget.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> with SingleTickerProviderStateMixin {
  late final LibraryController _controller;
  late final TabController _tabController;
  late bool _wasSignedIn;
  late final Future<LocalCatalog> _catalog;
  String _query = '';
  bool _favoritesOnly = false;
  bool _sortByTitle = false;

  @override
  void initState() {
    super.initState();
    _catalog = LocalCatalog.open();
    _controller = LibraryController();
    _tabController = TabController(length: LibraryTab.values.length, vsync: this);
    _tabController.addListener(_onTabChanged);
    _wasSignedIn = AuthController.instance.signedIn;
    AuthController.instance.addListener(_onAuthChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _wasSignedIn) _controller.load();
    });
  }

  void _onAuthChanged() {
    final signedIn = AuthController.instance.signedIn;
    if (signedIn == _wasSignedIn) return;
    setState(() => _wasSignedIn = signedIn);
    if (signedIn) _controller.load();
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) {
      _controller.setTab(LibraryTab.values[_tabController.index]);
    }
  }

  @override
  void dispose() {
    AuthController.instance.removeListener(_onAuthChanged);
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final signedIn = AuthController.instance.signedIn;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: SpacingTokens.lg,
        title: Text(
          tr(context, 'nav-library'),
          style: theme.textTheme.headlineLarge?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.9,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.favorite_border_rounded),
            tooltip: 'Favorites',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const FavoritesScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.queue_music_rounded),
            tooltip: 'Playlists',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PlaylistsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'History',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const HistoryScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => showSettingsSheet(context),
          ),
        ],
        bottom: !signedIn
            ? null
            : TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: scheme.primary,
                unselectedLabelColor: scheme.onSurfaceVariant,
                indicatorColor: scheme.primary,
                indicatorSize: TabBarIndicatorSize.label,
                dividerColor: Colors.transparent,
                tabs: LibraryTab.values.map((tab) {
                  return Tab(
                    icon: Icon(tab.icon, size: 20),
                    text: tab.label,
                  );
                }).toList(),
              ),
      ),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          // The document catalog is available without an account or a network.
          if (!_wasSignedIn) return _buildSignedOutState();
          if (_controller.loading && !_controller.hasData) {
            return const SoneliLoadingState(label: 'Loading library…');
          }
          if (_controller.error != null) {
            return SoneliErrorState(
              title: 'Failed to load library',
              message: _controller.error,
              onRetry: () => _controller.load(),
            );
          }
          if (!_controller.signedIn) {
            return _buildSignedOutState();
          }
          if (!_controller.hasData) {
            return SoneliEmptyState(
              icon: Icons.library_music_outlined,
              title: 'Library is empty',
              message: 'Music you save, like, or add to playlists appears here.',
              actionLabel: tr(context, 'mobile-local-audio'),
              actionIcon: Icons.library_music_outlined,
              onAction: _openLocalAudio,
            );
          }

          return TabBarView(
            controller: _tabController,
            children: LibraryTab.values.map((tab) {
              return _buildTabContent(tab, _controller);
            }).toList(),
          );
        },
      ),
    );
  }

  Widget _buildTabContent(LibraryTab tab, LibraryController controller) {
    final content = controller.currentContent;
    if (content.isEmpty) {
      return SoneliEmptyState(
        icon: tab.icon,
        title: 'No ${tab.label.toLowerCase()} yet',
        message: 'Add ${tab.label.toLowerCase()} to see them here.',
      );
    }

    return RefreshIndicator(
      onRefresh: () => controller.refresh(),
      child: switch (tab) {
        LibraryTab.songs => _buildSongsList(content.cast<Track>()),
        LibraryTab.playlists => _buildCardsGrid(content.cast<CardItem>()),
        LibraryTab.albums => _buildCardsGrid(content.cast<CardItem>()),
        LibraryTab.artists => _buildCardsGrid(content.cast<CardItem>()),
      },
    );
  }

  Widget _buildSongsList(List<Track> tracks) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        SpacingTokens.sm,
        SpacingTokens.sm,
        SpacingTokens.sm,
        SpacingTokens.xl,
      ),
      itemCount: tracks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 2),
      itemBuilder: (context, index) {
        final track = tracks[index];
        return LibraryTrackTile(
          track: track,
          queueTracks: tracks,
          startIndex: index,
        );
      },
    );
  }

  Widget _buildCardsGrid(List<CardItem> items) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 720 ? 4 : (width >= 480 ? 3 : 2);
        const horizontal = SpacingTokens.lg;
        final itemWidth =
            (width - horizontal * 2 - SpacingTokens.md * (columns - 1)) / columns;
        final textScaler = MediaQuery.textScalerOf(context);
        final textBlock = SpacingTokens.sm +
            textScaler.scale(14) * 1.5 +
            2 +
            textScaler.scale(11) * 1.5 +
            SpacingTokens.sm;
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(
            horizontal,
            SpacingTokens.md,
            horizontal,
            SpacingTokens.xl,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: SpacingTokens.lg,
            crossAxisSpacing: SpacingTokens.md,
            mainAxisExtent: itemWidth + textBlock,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) => LibraryGridItem(item: items[index]),
        );
      },
    );
  }

  Future<void> _openLocalAudio() async {
    const audio = XTypeGroup(
      label: 'Audio',
      mimeTypes: ['audio/*'],
      uniformTypeIdentifiers: ['public.audio'],
      extensions: ['mp3', 'm4a', 'aac', 'wav', 'flac', 'ogg', 'opus'],
    );
    try {
      final List<MediaItem> items;
      if (Platform.isAndroid) {
        const channel = MethodChannel('dev.ytmrs/audio_documents');
        final documents = await channel.invokeListMethod<Map>('open');
        items = [
          for (final document in documents ?? const [])
            MediaItem.fromDocument(document['uri'] as String, document['name'] as String),
        ];
      } else {
        final files = await openFiles(acceptedTypeGroups: [audio]);
        items = [for (final file in files) MediaItem.fromLocalFile(file.path, file.name)];
      }
      if (!mounted || items.isEmpty) return;
      final catalog = await _catalog;
      await catalog.add(items);
      if (!mounted) return;
      setState(() {});
      await playerController.updateQueue(items);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr(context, 'mobile-local-error'))),
      );
    }
  }

  Widget _buildSignedOutState() {
    return FutureBuilder<LocalCatalog>(
      future: _catalog,
      builder: (context, snapshot) {
        final catalog = snapshot.data;
        final all = catalog?.items ?? const <MediaItem>[];
        final items = all.reversed.where((item) {
          return (!_favoritesOnly || catalog!.favorite(item.id)) &&
              item.title.toLowerCase().contains(_query.toLowerCase());
        }).toList();
        if (_sortByTitle) {
          items.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            SpacingTokens.lg,
            SpacingTokens.md,
            SpacingTokens.lg,
            SpacingTokens.xxl,
          ),
          children: [
            _buildLocalHero(all.isEmpty),
            const SizedBox(height: SpacingTokens.lg),
            if (all.isNotEmpty) ...[
              TextField(
                onChanged: (value) => setState(() => _query = value.trim()),
                decoration: InputDecoration(
                  hintText: tr(context, 'mobile-find-local'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(RadiusTokens.lg),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: SpacingTokens.md),
              Row(
                children: [
                  FilterChip(
                    label: Text(tr(context, 'mobile-local-favorites')),
                    selected: _favoritesOnly,
                    shape: const StadiumBorder(),
                    showCheckmark: false,
                    onSelected: (value) => setState(() => _favoritesOnly = value),
                  ),
                  const Spacer(),
                  PopupMenuButton<bool>(
                    tooltip: tr(context, 'mobile-library-sort'),
                    initialValue: _sortByTitle,
                    icon: const Icon(Icons.sort_rounded),
                    onSelected: (value) => setState(() => _sortByTitle = value),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: false, child: Text(tr(context, 'mobile-recently-added'))),
                      PopupMenuItem(value: true, child: Text(tr(context, 'mobile-library-title'))),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: SpacingTokens.xs),
              SoneliSectionHeader(
                title: tr(
                  context,
                  _sortByTitle ? 'mobile-library-title' : 'mobile-recently-added',
                ),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(height: SpacingTokens.sm),
              if (items.isEmpty)
                SoneliEmptyState(
                  icon: Icons.search_off_rounded,
                  title: tr(context, 'mobile-no-local-matches'),
                )
              else
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: SpacingTokens.xs),
                    child: _buildLocalItem(context, catalog!, item, items),
                  ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildLocalHero(bool empty) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(SpacingTokens.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(RadiusTokens.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(RadiusTokens.md + 2),
                ),
                child: Icon(Icons.library_music_rounded, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: SpacingTokens.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'On this device',
                      style: (theme.textTheme.titleMedium ?? TypographyTokens.titleMedium)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr(context, 'mobile-library-intro'),
                      style: TypographyTokens.bodySmall.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: SpacingTokens.md),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: _openLocalAudio,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(tr(context, 'mobile-local-audio')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocalItem(
    BuildContext context,
    LocalCatalog catalog,
    MediaItem item,
    List<MediaItem> queue,
  ) {
    final favorite = catalog.favorite(item.id);
    final scheme = Theme.of(context).colorScheme;
    return SoneliTrackTile(
      key: ValueKey(item.id),
      title: item.title,
      subtitle: item.artist,
      artworkIcon: Icons.audio_file_rounded,
      artworkSize: 44,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: tr(context, favorite ? 'mobile-local-unfavorite' : 'mobile-local-favorite'),
            icon: Icon(
              favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: favorite ? scheme.primary : null,
            ),
            onPressed: () => _changeCatalog(catalog.toggleFavorite(item.id)),
          ),
          IconButton(
            tooltip: tr(context, 'mobile-local-remove'),
            icon: const Icon(Icons.remove_circle_outline_rounded),
            onPressed: () => _changeCatalog(catalog.remove(item.id)),
          ),
        ],
      ),
      onTap: () async {
        try {
          final index = queue.indexWhere((entry) => entry.id == item.id);
          await playerController.updateQueue(queue, startIndex: index < 0 ? 0 : index);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(tr(context, 'mobile-local-error'))),
            );
          }
        }
      },
    );
  }

  Future<void> _changeCatalog(Future<void> change) async {
    try {
      await change;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, 'mobile-catalog-error'))),
        );
      }
    }
    if (mounted) setState(() {});
  }
}

/// Library track tile with more details.
class LibraryTrackTile extends StatelessWidget {
  const LibraryTrackTile({super.key, required this.track, this.queueTracks, this.startIndex});

  final Track track;

  /// When set, tapping plays the whole surrounding list from [startIndex].
  final List<Track>? queueTracks;
  final int? startIndex;

  @override
  Widget build(BuildContext context) {
    return SoneliTrackTile(
      title: track.title,
      subtitle: track.artistLine,
      caption: track.album?.name,
      artworkUrl: track.thumbnailUrl,
      trailingText: track.duration != null ? _formatDuration(track.duration!) : null,
      onTap: () => _playTrack(context),
      onLongPress: () => showTrackActions(context, track),
    );
  }

  Future<void> _playTrack(BuildContext context) async {
    final api = YtmApiClient.instance;
    final result = await api.song(track.id, auth: false);
    if (result is! Ok || result.data == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load track: ${result.error ?? "Unknown error"}')),
        );
      }
      return;
    }
    final fullTrack = result.data!;
    try {
      await playerController.playTrack(
        fullTrack,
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
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
      );
    }
  }

  String _formatDuration(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }
}

/// Library grid item.
class LibraryGridItem extends StatelessWidget {
  const LibraryGridItem({super.key, required this.item});

  final CardItem item;

  @override
  Widget build(BuildContext context) {
    return SoneliArtworkCard(
      title: item.title,
      subtitle: item.subtitle,
      artworkUrl: item.thumbnailUrl,
      circle: item.round,
      icon: _iconForTarget(item.target),
      semanticLabel: item.title,
      onTap: () => _open(context),
    );
  }

  void _open(BuildContext context) {
    final target = item.target;
    final id = target.id;
    switch (target.type) {
      case TargetType.album:
        if (id != null) {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => CollectionScreen(id: id, type: CollectionType.album),
          ));
        }
      case TargetType.playlist:
        if (id != null) {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => CollectionScreen(id: id, type: CollectionType.playlist),
          ));
        }
      case TargetType.artist:
        if (id != null) {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => CollectionScreen(id: id, type: CollectionType.artist),
          ));
        }
      case TargetType.song:
        final track = target.track;
        if (track != null) {
          playerController.playTrack(track).catchError((_) {});
        }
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
