/// Fullscreen Now Playing screen with artwork, controls, queue, and lyrics.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:palette_generator/palette_generator.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/theme_barrel.dart';
import '../audio/audio_handler.dart';
import '../data/data_barrel.dart';
import 'lyrics_controller.dart';

/// Fullscreen Now Playing screen.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _artworkScaleAnimation;
  late Animation<double> _controlsFadeAnimation;

  PaletteColor? _dominantColor;

  final LyricsController _lyricsController = LyricsController();
  final GlobalKey _activeLineKey = GlobalKey();
  String? _lyricsTrackId;
  int _lastActiveLine = -2;
  double? _dragFraction;
  String? _paletteTrackId;
  StreamSubscription<PlayerState>? _paletteSubscription;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _artworkScaleAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );
    _controlsFadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: const Interval(0.3, 1.0, curve: Curves.easeOut),
    );
    _animationController.forward();
    _extractPalette();
    // The artwork gradient has to follow the track, not just the first one.
    _paletteSubscription = playerController.stream.listen((state) {
      final id = state.mediaItem?.id;
      if (id != null && id != _paletteTrackId) {
        _paletteTrackId = id;
        _extractPalette();
      }
    });
  }

  @override
  void dispose() {
    _paletteSubscription?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _extractPalette() async {
    final artUri = playerController.currentMediaItem?.artUri;
    if (artUri == null) return;
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        CachedNetworkImageProvider(artUri.toString()),
      );
      if (mounted) {
        setState(() {
          _dominantColor =
              palette.dominantColor ?? palette.vibrantColor ?? palette.mutedColor;
        });
      }
    } catch (_) {
      // Ignore palette errors.
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bgColor = _dominantColor?.color.withValues(alpha: 0.15) ??
        theme.colorScheme.surfaceContainer;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down, size: 28),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Minimize',
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.queue_music, size: 28),
            onPressed: _showQueueSheet,
            tooltip: 'Queue',
          ),
          IconButton(
            icon: const Icon(Icons.more_vert, size: 28),
            onPressed: _showMoreOptions,
            tooltip: 'More options',
          ),
        ],
      ),
      body: StreamBuilder<PlayerState>(
        stream: playerController.stream,
        builder: (context, snapshot) {
          final state = snapshot.data;
          final mediaItem = state?.mediaItem;
          final playing = state?.playing ?? false;
          final position = state?.position ?? Duration.zero;
          final duration = state?.duration ?? Duration.zero;
          final buffered = state?.bufferedPosition ?? Duration.zero;
          final shuffle = state?.shuffle ?? false;
          final loopMode = state?.loopMode ?? ja.LoopMode.off;

          if (mediaItem == null) {
            return const Center(child: CircularProgressIndicator());
          }

          return AnimatedBuilder(
            animation: _animationController,
            builder: (context, child) {
              return Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [bgColor, theme.colorScheme.surface],
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      // Artwork
                      Expanded(
                        flex: 3,
                        child: Center(
                          child: Transform.scale(
                            scale: 0.8 + 0.2 * _artworkScaleAnimation.value,
                            child: _buildArtwork(mediaItem),
                          ),
                        ),
                      ),
                      // Track info
                      FadeTransition(
                        opacity: _controlsFadeAnimation,
                        child: _buildTrackInfo(mediaItem),
                      ),
                      const SizedBox(height: SpacingTokens.lg),
                      // Progress bar
                      FadeTransition(
                        opacity: _controlsFadeAnimation,
                        child: _buildProgressBar(position, buffered, duration),
                      ),
                      const SizedBox(height: SpacingTokens.md),
                      // Main controls
                      FadeTransition(
                        opacity: _controlsFadeAnimation,
                        child: _buildMainControls(playing),
                      ),
                      const SizedBox(height: SpacingTokens.md),
                      // Secondary controls
                      FadeTransition(
                        opacity: _controlsFadeAnimation,
                        child: _buildSecondaryControls(shuffle, loopMode),
                      ),
                      const SizedBox(height: SpacingTokens.lg),
                      // Bottom tabs
                      FadeTransition(
                        opacity: _controlsFadeAnimation,
                        child: _buildBottomTabs(),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Artwork
  // ---------------------------------------------------------------------------

  Widget _buildArtwork(MediaItem mediaItem) {
    return Hero(
      tag: 'artwork-${mediaItem.id}',
      child: Container(
        width: 280,
        height: 280,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(RadiusTokens.md),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 30,
              offset: const Offset(0, 10),
              spreadRadius: 2,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(RadiusTokens.md),
          child: mediaItem.artUri != null
              ? CachedNetworkImage(
                  imageUrl: mediaItem.artUri.toString(),
                  fit: BoxFit.cover,
                  placeholder: (_, _) => _placeholderArtwork(),
                  errorWidget: (_, _, _) => _placeholderArtwork(),
                )
              : _placeholderArtwork(),
        ),
      ),
    );
  }

  Widget _placeholderArtwork() {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Icon(Icons.music_note, size: 80),
    );
  }

  // ---------------------------------------------------------------------------
  // Track info
  // ---------------------------------------------------------------------------

  Widget _buildTrackInfo(MediaItem mediaItem) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SpacingTokens.xl,
        vertical: SpacingTokens.md,
      ),
      child: Column(
        children: [
          Text(
            mediaItem.title,
            style: TypographyTokens.headlineSmall.copyWith(
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: SpacingTokens.xs),
          Text(
            mediaItem.artist ?? 'Unknown Artist',
            style: TypographyTokens.bodyLarge.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (mediaItem.album != null)
            Padding(
              padding: const EdgeInsets.only(top: SpacingTokens.xs),
              child: Text(
                mediaItem.album!,
                style: TypographyTokens.bodyMedium.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Progress bar
  // ---------------------------------------------------------------------------

  Widget _buildProgressBar(Duration position, Duration buffered, Duration duration) {
    final theme = Theme.of(context);
    final posFraction = duration > Duration.zero
        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final bufFraction = duration > Duration.zero
        ? (buffered.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.xl),
      child: Column(
        children: [
          Semantics(
            label: 'Seek',
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: _dragFraction ?? posFraction,
                secondaryTrackValue: bufFraction > 0 ? bufFraction : null,
                onChanged: duration > Duration.zero
                    ? (v) => setState(() => _dragFraction = v)
                    : null,
                onChangeEnd: duration > Duration.zero
                    ? (v) {
                        setState(() => _dragFraction = null);
                        playerController.seek(duration * v);
                      }
                    : null,
              ),
            ),
          ),
          const SizedBox(height: SpacingTokens.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _fmtDur(position),
                style: TypographyTokens.labelSmall.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                duration == Duration.zero ? '--:--' : _fmtDur(duration),
                style: TypographyTokens.labelSmall.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Main controls (prev / play-pause / next)
  // ---------------------------------------------------------------------------

  Widget _buildMainControls(bool playing) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: const Icon(Icons.skip_previous, size: 36),
          onPressed: () => playerController.skipToPrevious(),
          tooltip: 'Previous',
        ),
        const SizedBox(width: SpacingTokens.md),
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.primary.withValues(alpha: 0.4),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: IconButton(
            icon: Icon(
              playing ? Icons.pause : Icons.play_arrow,
              color: theme.colorScheme.onPrimary,
              size: 32,
            ),
            onPressed: () {
              if (playing) {
                playerController.pause();
              } else {
                playerController.play();
              }
            },
            tooltip: playing ? 'Pause' : 'Play',
          ),
        ),
        const SizedBox(width: SpacingTokens.md),
        IconButton(
          icon: const Icon(Icons.skip_next, size: 36),
          onPressed: () => playerController.skipToNext(),
          tooltip: 'Next',
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Secondary controls (shuffle / repeat / queue)
  // ---------------------------------------------------------------------------

  Widget _buildSecondaryControls(bool shuffle, ja.LoopMode loopMode) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: Icon(
            Icons.shuffle,
            color: shuffle
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
          onPressed: () => playerController.setShuffle(!shuffle),
          tooltip: 'Shuffle',
        ),
        const SizedBox(width: SpacingTokens.lg),
        IconButton(
          icon: _buildRepeatIcon(loopMode),
          onPressed: () {
            final modes = [ja.LoopMode.off, ja.LoopMode.all, ja.LoopMode.one];
            final idx = (modes.indexOf(loopMode) + 1) % modes.length;
            playerController.setLoopMode(modes[idx]);
          },
          tooltip: 'Repeat',
        ),
        const SizedBox(width: SpacingTokens.lg),
        IconButton(
          icon: const Icon(Icons.queue_music),
          onPressed: _showQueueSheet,
          tooltip: 'Queue',
        ),
      ],
    );
  }

  Widget _buildRepeatIcon(ja.LoopMode mode) {
    final theme = Theme.of(context);
    if (mode == ja.LoopMode.off) {
      return Icon(Icons.repeat, color: theme.colorScheme.onSurfaceVariant);
    } else if (mode == ja.LoopMode.all) {
      return Icon(Icons.repeat, color: theme.colorScheme.primary);
    } else {
      // LoopMode.one
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(Icons.repeat, color: theme.colorScheme.primary),
          Positioned(
            right: -6,
            top: -4,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                shape: BoxShape.circle,
              ),
              child: Text(
                '1',
                style: TextStyle(
                  fontSize: 9,
                  color: theme.colorScheme.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Bottom tabs (lyrics / queue)
  // ---------------------------------------------------------------------------

  Widget _buildBottomTabs() {
    return SizedBox(
      height: 260,
      child: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            TabBar(
              tabs: const [
                Tab(icon: Icon(Icons.lyrics), text: 'Lyrics'),
                Tab(icon: Icon(Icons.queue_music), text: 'Queue'),
              ],
              labelColor: Theme.of(context).colorScheme.primary,
              unselectedLabelColor:
                  Theme.of(context).colorScheme.onSurfaceVariant,
              indicatorColor: Theme.of(context).colorScheme.primary,
              dividerColor: Colors.transparent,
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildLyricsTab(),
                  _buildQueueTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Lyrics tab
  // ---------------------------------------------------------------------------

  Widget _buildLyricsTab() {
    return StreamBuilder<PlayerState>(
      stream: playerController.stream,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final mediaItem = state?.mediaItem;
        if (mediaItem == null) {
          return const Center(child: Text('No track playing'));
        }
        if (_lyricsTrackId != mediaItem.id) {
          _lyricsTrackId = mediaItem.id;
          _lastActiveLine = -2;
        }

        return FutureBuilder<LyricsDto?>(
          future: _lyricsController.forTrack(mediaItem),
          builder: (context, lyricsSnapshot) {
            if (lyricsSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final lyrics = lyricsSnapshot.data;
            if (lyrics == null ||
                (lyrics.lines.isEmpty && (lyrics.plain ?? '').isEmpty)) {
              return _buildNoLyrics(context);
            }
            if (!lyrics.synced) {
              return _buildPlainLyrics(context, lyrics);
            }
            return _buildSyncedLyrics(context, lyrics, state!);
          },
        );
      },
    );
  }

  Widget _buildNoLyrics(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.lyrics,
            size: 64,
            color: Theme.of(context)
                .colorScheme
                .onSurfaceVariant
                .withValues(alpha: 0.5),
          ),
          const SizedBox(height: SpacingTokens.md),
          Text(
            'No lyrics available',
            style: TypographyTokens.bodyLarge.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlainLyrics(BuildContext context, LyricsDto lyrics) {
    return Column(
      children: [
        _buildLyricsSource(context, lyrics.source),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(SpacingTokens.xl),
            child: SelectableText(
              lyrics.plain ?? lyrics.lines.map((l) => l.text).join('\n'),
              style: TypographyTokens.bodyLarge.copyWith(height: 1.6),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSyncedLyrics(
    BuildContext context,
    LyricsDto lyrics,
    PlayerState state,
  ) {
    final active = LyricsController.activeLine(lyrics, state.position);
    if (active != _lastActiveLine) {
      _lastActiveLine = active;
      if (active >= 0) {
        // Keep the line being sung visible without a fixed line height.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final lineContext = _activeLineKey.currentContext;
          if (lineContext != null) {
            Scrollable.ensureVisible(
              lineContext,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              alignment: 0.4,
            );
          }
        });
      }
    }

    final theme = Theme.of(context);
    return Column(
      children: [
        _buildLyricsSource(context, lyrics.source),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(SpacingTokens.xl),
            itemCount: lyrics.lines.length,
            itemBuilder: (context, index) {
              final line = lyrics.lines[index];
              final isActive = index == active;
              return Padding(
                key: isActive ? _activeLineKey : null,
                padding: const EdgeInsets.symmetric(vertical: SpacingTokens.sm),
                child: Text(
                  line.text.trim().isEmpty ? '• • •' : line.text,
                  textAlign: TextAlign.center,
                  style: TypographyTokens.bodyLarge.copyWith(
                    height: 1.5,
                    fontSize: isActive ? 22 : 16,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
                    color: isActive
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLyricsSource(BuildContext context, String source) {
    if (source.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: SpacingTokens.sm),
      child: Text(
        source,
        style: TypographyTokens.labelSmall.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Queue tab
  // ---------------------------------------------------------------------------

  Widget _buildQueueTab({ScrollController? scrollController}) {
    return StreamBuilder<PlayerState>(
      stream: playerController.stream,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final queue = state?.queue ?? [];
        final currentIndex = state?.currentIndex ?? -1;
        if (queue.isEmpty) {
          return const Center(child: Text('Queue is empty'));
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${queue.length} tracks — drag to reorder',
                      style: TypographyTokens.labelSmall.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => playerController.clearQueue(),
                    icon: const Icon(Icons.clear_all, size: 20),
                    label: const Text('Clear'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                scrollController: scrollController,
                padding: const EdgeInsets.all(SpacingTokens.md),
                itemCount: queue.length,
                onReorderItem: playerController.move,
                itemBuilder: (context, index) {
                  final item = queue[index];
                  final isCurrent = index == currentIndex;
                  return ListTile(
                    key: ValueKey('queue-$index-${item.id}'),
                    leading: SizedBox(
                      width: 48,
                      height: 48,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(RadiusTokens.sm),
                        child: item.artUri != null
                            ? CachedNetworkImage(
                                imageUrl: item.artUri.toString(),
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => _placeholderArtwork(),
                              )
                            : _placeholderArtwork(),
                      ),
                    ),
                    title: Text(
                      item.title,
                      style: TypographyTokens.bodyMedium.copyWith(
                        fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
                        color: isCurrent
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      item.artist ?? '',
                      style: TypographyTokens.labelSmall.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isCurrent)
                          Icon(Icons.equalizer,
                              color: Theme.of(context).colorScheme.primary,
                              size: 20),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          tooltip: 'Remove from queue',
                          onPressed: () => playerController.removeAt(index),
                        ),
                        const Icon(Icons.drag_handle, size: 20),
                      ],
                    ),
                    onTap: () => playerController.skipToQueueItem(index),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom sheets
  // ---------------------------------------------------------------------------

  void _showQueueSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        builder: (context, scrollController) {
          return Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(RadiusTokens.xl),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: SpacingTokens.sm),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant
                        .withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Expanded(child: _buildQueueTab(scrollController: scrollController)),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showMoreOptions() {
    final item = playerController.currentMediaItem;
    if (item == null) return;
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add_to_queue),
              title: const Text('Add to queue'),
              onTap: () {
                playerController.addToQueue(item);
                Navigator.pop(sheetContext);
                _showToast('Added to queue');
              },
            ),
            if (item.localFile == null) ListTile(
              leading: const Icon(Icons.radio),
              title: const Text('Start radio'),
              onTap: () {
                Navigator.pop(sheetContext);
                _startRadio(item);
              },
            ),
            if (item.localFile == null) ListTile(
              leading: const Icon(Icons.share),
              title: const Text('Share'),
              onTap: () {
                Navigator.pop(sheetContext);
                final videoId = item.extras['videoId'] as String? ?? item.id;
                SharePlus.instance.share(ShareParams(
                  text: 'https://music.youtube.com/watch?v=$videoId',
                  subject: item.title,
                ));
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete),
              title: const Text('Remove from queue'),
              onTap: () {
                final index = playerController.currentIndex;
                Navigator.pop(sheetContext);
                if (index >= 0) playerController.removeAt(index);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startRadio(MediaItem item) async {
    final videoId = item.extras['videoId'] as String? ?? item.id;
    try {
      final result = await YtmApiClient.instance.radio(
        videoId: videoId,
        auth: AuthController.instance.signedIn,
      );
      if (!mounted) return;
      final tracks = result.data?.tracks ?? [];
      if (tracks.isEmpty) {
        _showToast(result.error ?? 'No radio tracks available');
        return;
      }
      await playerController.playTrack(tracks.first, queueTracks: tracks);
    } catch (_) {
      _showToast('Could not start radio');
    }
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  String _fmtDur(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '${d.inHours > 0 ? '${d.inHours}:' : ''}$m:$s';
  }
}
