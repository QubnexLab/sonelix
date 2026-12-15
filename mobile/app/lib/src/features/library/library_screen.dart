/// Library screen with tabs for playlists, albums, artists, and songs.
library;

import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../../audio/audio_handler.dart';
import '../../data/data_barrel.dart';
import '../../player/player_barrel.dart';
import '../../shell/settings_sheet.dart';
import 'history_screen.dart';
import 'favorites_screen.dart';
import 'playlists_screen.dart';
import '../../theme/theme_barrel.dart';
import '../../player/track_actions.dart';
import '../collection/collection_screen.dart';
import 'library_controller.dart';
import 'local_catalog.dart';
import '../../localization/labels.dart';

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
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'nav-library'), style: Theme.of(context).textTheme.headlineLarge
            ?.copyWith(fontSize: 34, fontWeight: FontWeight.bold, letterSpacing: -1.2)),
        actions: [
          IconButton(icon: const Icon(Icons.favorite_border), tooltip: 'Favorites', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FavoritesScreen()))),
          IconButton(icon: const Icon(Icons.queue_music), tooltip: 'Playlists', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlaylistsScreen()))),
          IconButton(icon: const Icon(Icons.history), tooltip: 'History', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen()))),
          IconButton(icon: const Icon(Icons.settings_outlined), tooltip: 'Settings', onPressed: () => showSettingsSheet(context)),
        ],
        bottom: !AuthController.instance.signedIn ? null : TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: LibraryTab.values.map((tab) {
            return Tab(
              icon: Icon(tab.icon),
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
            return const Center(child: CircularProgressIndicator());
          }
          if (_controller.error != null) {
            return _buildErrorState(_controller);
          }
          if (!_controller.signedIn) {
            return _buildSignedOutState();
          }
          if (!_controller.hasData) {
            return _buildEmptyState();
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
      return _buildEmptyTab(tab);
    }

    return RefreshIndicator(
      onRefresh: () => controller.refresh(),
      child: switch (tab) {
        LibraryTab.songs => _buildSongsList(content.cast<Track>()),
        LibraryTab.playlists => _buildPlaylistsGrid(content.cast<CardItem>()),
        LibraryTab.albums => _buildAlbumsGrid(content.cast<CardItem>()),
        LibraryTab.artists => _buildArtistsGrid(content.cast<CardItem>()),
      },
    );
  }

  Widget _buildSongsList(List<Track> tracks) {
    return ListView.separated(
      padding: const EdgeInsets.all(SpacingTokens.md),
      itemCount: tracks.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        indent: SpacingTokens.md,
        endIndent: SpacingTokens.md,
      ),
      itemBuilder: (context, index) {
        final track = tracks[index];
        return LibraryTrackTile(track: track);
      },
    );
  }

  Widget _buildPlaylistsGrid(List<CardItem> playlists) {
    return GridView.builder(
      padding: const EdgeInsets.all(SpacingTokens.md),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.85,
        crossAxisSpacing: SpacingTokens.md,
        mainAxisSpacing: SpacingTokens.md,
      ),
      itemCount: playlists.length,
      itemBuilder: (context, index) {
        final playlist = playlists[index];
        return LibraryGridItem(item: playlist);
      },
    );
  }

  Widget _buildAlbumsGrid(List<CardItem> albums) {
    return GridView.builder(
      padding: const EdgeInsets.all(SpacingTokens.md),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.85,
        crossAxisSpacing: SpacingTokens.md,
        mainAxisSpacing: SpacingTokens.md,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        return LibraryGridItem(item: album);
      },
    );
  }

  Widget _buildArtistsGrid(List<CardItem> artists) {
    return GridView.builder(
      padding: const EdgeInsets.all(SpacingTokens.md),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.85,
        crossAxisSpacing: SpacingTokens.md,
        mainAxisSpacing: SpacingTokens.md,
      ),
      itemCount: artists.length,
      itemBuilder: (context, index) {
        final artist = artists[index];
        return LibraryGridItem(item: artist);
      },
    );
  }

  Widget _buildEmptyTab(LibraryTab tab) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            tab.icon,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: SpacingTokens.md),
          Text(
            'No ${tab.label.toLowerCase()} yet',
            style: TypographyTokens.titleMedium.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: SpacingTokens.xs),
          Text(
            'Add ${tab.label.toLowerCase()} to see them here',
            style: TypographyTokens.bodyMedium.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.library_music,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: SpacingTokens.md),
          Text(
            'Library is empty',
            style: TypographyTokens.titleMedium.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(LibraryController controller) {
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
              'Failed to load library',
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
        final items = all.reversed.where((item) =>
          (!_favoritesOnly || catalog!.favorite(item.id)) &&
          item.title.toLowerCase().contains(_query.toLowerCase())).toList();
        if (_sortByTitle) {
          items.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(SpacingTokens.md),
          itemCount: 1 + items.length,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (all.isNotEmpty) TextField(
                  onChanged: (value) => setState(() => _query = value.trim()),
                  decoration: InputDecoration(
                    hintText: tr(context, 'mobile-find-local'),
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
                Padding(padding: const EdgeInsets.symmetric(vertical: 12),
                  child: OutlinedButton.icon(
                  onPressed: _openLocalAudio,
                  icon: const Icon(Icons.library_music_outlined),
                  label: Text(tr(context, 'mobile-local-audio')))),
                if (all.isEmpty)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(tr(context, 'mobile-library-intro'),
                        style: Theme.of(context).textTheme.bodyLarge))
                else ...[
                  Wrap(spacing: 8, children: [
                    FilterChip(label: Text(tr(context, 'mobile-local-favorites')),
                      selected: _favoritesOnly,
                      onSelected: (value) => setState(() => _favoritesOnly = value)),
                    PopupMenuButton<bool>(
                      tooltip: tr(context, 'mobile-library-sort'),
                      initialValue: _sortByTitle,
                      icon: const Icon(Icons.sort),
                      onSelected: (value) => setState(() => _sortByTitle = value),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: false, child: Text(tr(context, 'mobile-recently-added'))),
                        PopupMenuItem(value: true, child: Text(tr(context, 'mobile-library-title'))),
                      ]),
                  ]),
                  Padding(padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(tr(context, _sortByTitle ? 'mobile-library-title' : 'mobile-recently-added'),
                        style: Theme.of(context).textTheme.titleLarge)),
                  if (items.isEmpty) Text(tr(context, 'mobile-no-local-matches')),
                ],
              ]);
            }
            final item = items[index - 1];
            final favorite = catalog!.favorite(item.id);
            return ListTile(
              key: ValueKey(item.id),
              title: Text(item.title),
              leading: IconButton(
                tooltip: tr(context, favorite ? 'mobile-local-unfavorite' : 'mobile-local-favorite'),
                icon: Icon(favorite ? Icons.favorite : Icons.favorite_border),
                onPressed: () => _changeCatalog(catalog.toggleFavorite(item.id)),
              ),
              trailing: IconButton(
                tooltip: tr(context, 'mobile-local-remove'),
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => _changeCatalog(catalog.remove(item.id)),
              ),
              onTap: () async {
                try {
                  await playerController.updateQueue(items, startIndex: index - 1);
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(tr(context, 'mobile-local-error'))),
                    );
                  }
                }
              },
            );
          },
        );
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
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            track.artistLine,
            style: TypographyTokens.bodySmall.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (track.album != null)
            Text(
              track.album!.name,
              style: TypographyTokens.labelSmall.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
        ],
      ),
      trailing: track.duration != null
          ? Text(
              _formatDuration(track.duration!),
              style: TypographyTokens.labelSmall.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : null,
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
    final theme = Theme.of(context);
    final subtitleWidget = item.subtitle.isNotEmpty
        ? Text(
            item.subtitle,
            style: TypographyTokens.labelSmall.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          )
        : const SizedBox.shrink();

    return InkWell(
      onTap: () => _open(context),
      borderRadius: BorderRadius.circular(RadiusTokens.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildImageWidget(context, theme),
          const SizedBox(height: SpacingTokens.xs),
          Text(
            item.title,
            style: TypographyTokens.bodySmall.copyWith(fontWeight: FontWeight.w500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitleWidget,
        ],
      ),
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

  Widget _buildImageWidget(BuildContext context, ThemeData theme) {
    final imageWidget = item.thumbnailUrl != null
        ? Image.network(
            item.thumbnailUrl!,
            fit: BoxFit.cover,
            width: double.infinity,
            errorBuilder: (_, _, _) => Container(
              color: theme.colorScheme.surfaceContainerHighest,
              child: Icon(
                _iconForTarget(item.target),
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        : Container(
            color: theme.colorScheme.surfaceContainerHighest,
            child: Icon(
              _iconForTarget(item.target),
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );

    return AspectRatio(
      aspectRatio: item.round ? 1 : 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          item.round ? RadiusTokens.full : RadiusTokens.sm,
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
