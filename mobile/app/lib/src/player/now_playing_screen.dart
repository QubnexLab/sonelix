/// Fullscreen Now Playing screen with artwork, controls, queue, and lyrics.
library;

import '../localization/labels.dart';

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
import 'synced_lyrics_lines.dart';
import 'artwork_background.dart';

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
  final _paletteCache = <Uri, PaletteColor>{};

  final LyricsController _lyricsController = LyricsController();
  String? _lyricsTrackId;
  bool _lyricsExpanded = false;
  int _lyricsOffsetMs = 0;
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
    if (ThemeController.instance.reduceMotion ||
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
      _animationController.value = 1;
    } else {
      _animationController.forward();
    }
    _paletteTrackId = playerController.currentMediaItem?.id;
    _extractPalette();
    // The artwork gradient has to follow the track, not just the first one.
    _paletteSubscription = playerController.stream.listen((state) {
      final id = state.mediaItem?.id;
      if (id != _paletteTrackId) {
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
    final trackId = _paletteTrackId;
    if (artUri == null || _paletteCache.containsKey(artUri)) {
      setState(() => _dominantColor = _paletteCache[artUri]);
      return;
    }
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        CachedNetworkImageProvider(artUri.toString()),
        size: const Size(96, 96),
      );
      if (mounted && trackId == _paletteTrackId) {
        setState(() {
          _dominantColor =
              palette.dominantColor ?? palette.vibrantColor ?? palette.mutedColor;
          if (_dominantColor != null) {
            _paletteCache[artUri] = _dominantColor!;
            if (_paletteCache.length > 24) _paletteCache.remove(_paletteCache.keys.first);
          }
        });
      }
    } catch (_) {
      if (mounted && trackId == _paletteTrackId) setState(() => _dominantColor = null);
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
          tooltip: tr(context, 'window-minimize'),
        ),
        actions: [
          IconButton(
            isSelected: _lyricsExpanded,
            icon: const Icon(Icons.lyrics_outlined),
            selectedIcon: const Icon(Icons.lyrics),
            tooltip: tr(context, 'settings-lyrics'),
            onPressed: () => setState(() {
              _lyricsExpanded = !_lyricsExpanded;
            }),
          ),
          IconButton(
            icon: const Icon(Icons.queue_music, size: 28),
            onPressed: _showQueueSheet,
            tooltip: tr(context, 'ui-queue'),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.dashboard_customize_outlined),
            tooltip: 'Player layout',
            onSelected: (v) => ThemeController.instance.setPlayerLayout(v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'signature', child: Text('Signature')),
              PopupMenuItem(value: 'immersive', child: Text('Immersive Artwork')),
              PopupMenuItem(value: 'minimal', child: Text('Minimal')),
              PopupMenuItem(value: 'material', child: Text('Material Expressive')),
              PopupMenuItem(value: 'compact', child: Text('Compact Classic')),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.more_vert, size: 28),
            onPressed: _showMoreOptions,
            tooltip: tr(context, 'ui-more-options'),
          ),
        ],
      ),
      body: StreamBuilder<PlayerState>(
        stream: playerController.stream,
        initialData: playerController.currentState,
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
              final layout = ThemeController.instance.playerLayout;
              final isMinimal = layout == 'minimal';
              final isCompact = layout == 'compact';
              final isImmersive = layout == 'immersive';
              final isMaterial = layout == 'material';
              final content = SafeArea(
                   child: LayoutBuilder(builder: (context, bounds) {
                     if (_lyricsExpanded) {
                       return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                         Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                           child: Text(mediaItem.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                             style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600))),
                         Expanded(child: _buildLyricsTab()),
                         _buildProgressBar(position, buffered, duration),
                         _buildMainControls(playing),
                       ]);
                     }
                     final wide = bounds.maxWidth >= 600 && bounds.maxWidth > bounds.maxHeight;
                     final artworkFactor = isImmersive ? (wide ? 0.62 : 0.52) : isMinimal ? (wide ? 0.58 : 0.48) : (wide ? 0.54 : 0.44);
                     final artworkHeight = (bounds.maxHeight * artworkFactor)
                         .clamp(112.0, ThemeController.instance.palette.coverMaxSize).toDouble();
                     final verticalGap = isCompact ? SpacingTokens.sm : SpacingTokens.lg;
                     final transport = SingleChildScrollView(child: Column(
                    children: [
                      // Artwork
                       SizedBox(
                         height: artworkHeight,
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
                      SizedBox(height: verticalGap),
                      // Progress bar
                      FadeTransition(
                        opacity: _controlsFadeAnimation,
                        child: _buildProgressBar(position, buffered, duration),
                      ),
                      SizedBox(height: isCompact ? SpacingTokens.sm : SpacingTokens.md),
                      // Main controls
                      FadeTransition(
                        opacity: _controlsFadeAnimation,
                        child: _buildMainControls(playing),
                      ),
                      SizedBox(height: isCompact ? SpacingTokens.xs : SpacingTokens.md),
                      // Secondary controls
                      if (!isMinimal)
                      FadeTransition(
                        opacity: _controlsFadeAnimation,
                        child: _buildSecondaryControls(shuffle, loopMode),
                      ),
                      if (!isMinimal) SizedBox(height: verticalGap),
                      if (isMaterial)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.lg),
                          child: Card(
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.all(SpacingTokens.sm),
                              child: Text('Material layout keeps controls and queue accessible with tonal surfaces.', style: theme.textTheme.bodySmall),
                            ),
                          ),
                        ),
                      if (isMaterial) const SizedBox(height: SpacingTokens.sm),
                      // Bottom tabs
                       if (!wide && !isMinimal && !isImmersive) FadeTransition(
                         opacity: _controlsFadeAnimation,
                         child: _buildBottomTabs(),
                       ),
                     ],
                     ));
                     if (!wide) return transport;
                     return Row(children: [
                       Expanded(child: transport),
                       if (!isMinimal) Expanded(child: _buildBottomTabs(height: bounds.maxHeight)),
                     ]);
                   }),
              );
              final gradientTop = isImmersive ? bgColor.withValues(alpha: 0.28) : bgColor;
              if (ThemeController.instance.palette == kStudioPalette && !isMinimal) {
                return AdaptiveArtworkBackground(
                  accent: _dominantColor?.color ?? theme.colorScheme.primary,
                  moving: playing && ThemeController.instance.animatedArtwork,
                  child: content,
                );
              }
              return DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                begin: ThemeController.instance.palette.gradientAcross ? Alignment.centerLeft : Alignment.topCenter,
                end: ThemeController.instance.palette.gradientAcross ? Alignment.centerRight : Alignment.bottomCenter,
                colors: [gradientTop, theme.colorScheme.surface],
              )), child: content);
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
    final look = ThemeController.instance.palette;
    return AspectRatio(
      aspectRatio: 1,
      child: Center(
        child: Hero(
          tag: 'artwork-${mediaItem.id}',
          child: Container(
            width: look.coverMaxSize,
            height: look.coverMaxSize,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(look.coverRadius),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: look.coverShadow),
                  blurRadius: look.coverBlur,
                  offset: const Offset(0, 10),
                  spreadRadius: 2,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(look.coverRadius),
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
    final look = ThemeController.instance.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SpacingTokens.xl,
        vertical: SpacingTokens.md,
      ),
      child: Column(
        crossAxisAlignment: look.titleAlignment == TextAlign.start
            ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        children: [
          Text(
            mediaItem.title,
            style: TypographyTokens.headlineSmall.copyWith(
              fontSize: look.titleSize,
              fontWeight: FontWeight.w600,
            ),
            textAlign: look.titleAlignment,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: SpacingTokens.xs),
          Text(
            mediaItem.artist ?? 'Unknown Artist',
            style: TypographyTokens.bodyLarge.copyWith(
              fontSize: look.artistSize,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: look.titleAlignment,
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
                textAlign: look.titleAlignment,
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
        SizedBox(
          width: 72,
          height: 72,
          child: IconButton(
            icon: Icon(
              playing ? Icons.pause : Icons.play_arrow,
              color: theme.colorScheme.onSurface,
              size: 52,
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

  Widget _buildBottomTabs({double height = 260}) {
    return SizedBox(
      height: height,
      child: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            TabBar(
              tabs: [
                Tab(icon: const Icon(Icons.lyrics), text: tr(context, 'settings-lyrics')),
                Tab(icon: const Icon(Icons.queue_music), text: tr(context, 'ui-queue')),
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
      initialData: playerController.currentState,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final mediaItem = state?.mediaItem;
        if (mediaItem == null) {
          return const Center(child: Text('No track playing'));
        }
        if (_lyricsTrackId != mediaItem.id) {
          _lyricsTrackId = mediaItem.id;
          _lyricsOffsetMs = 0;
        }

        return FutureBuilder<LyricsDto?>(
          key: ValueKey(mediaItem.id),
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
            if (!lyrics.synced || lyrics.lines.isEmpty) {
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
              style: TypographyTokens.bodyLarge.copyWith(
                height: 1.35, fontWeight: FontWeight.w600, fontSize: _lyricsExpanded ? 28 : 18),
              textAlign: TextAlign.start,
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
    final offset = Duration(milliseconds: _lyricsOffsetMs);
    final active = LyricsController.activeLine(lyrics, state.position + offset);
    return Column(
      children: [
        _buildLyricsSource(context, lyrics.source),
        if (_lyricsExpanded) Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(tooltip: tr(context, 'mobile-lyrics-later'),
            onPressed: _lyricsOffsetMs <= -5000 ? null : () => setState(() => _lyricsOffsetMs -= 250),
            icon: const Icon(Icons.remove)),
          Text('${(_lyricsOffsetMs / 1000).toStringAsFixed(2)} s'),
          IconButton(tooltip: tr(context, 'mobile-lyrics-earlier'),
            onPressed: _lyricsOffsetMs >= 5000 ? null : () => setState(() => _lyricsOffsetMs += 250),
            icon: const Icon(Icons.add)),
        ]),
        Expanded(
          child: SyncedLyricsLines(lines: lyrics.lines, active: active, expanded: _lyricsExpanded,
            onLineTap: (line) => playerController.seek(Duration(milliseconds:
              (line.startMs - _lyricsOffsetMs).clamp(0, state.duration.inMilliseconds > 0
                  ? state.duration.inMilliseconds : 0x7fffffff)))),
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
      initialData: playerController.currentState,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final queue = state?.queue ?? [];
        final currentIndex = state?.currentIndex ?? -1;
        if (queue.isEmpty) {
          return const Center(child: Text('Queue is empty'));
        }
        return Column(
          children: [
            if (scrollController != null && state?.mediaItem != null)
              ListTile(leading: const Icon(Icons.graphic_eq),
                title: Text(tr(context, 'ui-now-playing')),
                subtitle: Text(state!.mediaItem!.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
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
                buildDefaultDragHandles: false,
                scrollController: scrollController,
                padding: const EdgeInsets.all(SpacingTokens.md),
                itemCount: queue.length,
                onReorderItem: playerController.move,
                itemBuilder: (context, index) {
                  final item = queue[index];
                  final isCurrent = index == currentIndex;
                  return ListTile(
                    key: ObjectKey(item),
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
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final removed = tr(context, 'status-removed-queue');
                            final undo = tr(context, 'ui-undo');
                            await playerController.removeAt(index);
                            if (!messenger.mounted) return;
                            messenger.hideCurrentSnackBar();
                            messenger.showSnackBar(SnackBar(content: Text(removed),
                              action: SnackBarAction(label: undo,
                                  onPressed: () => playerController.restoreQueueItem(index, item))));
                          },
                        ),
                        ReorderableDragStartListener(index: index,
                          child: const SizedBox.square(dimension: 48, child: Icon(Icons.drag_handle))),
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
                Expanded(child: ScaffoldMessenger(child: Scaffold(
                  backgroundColor: Colors.transparent,
                  body: _buildQueueTab(scrollController: scrollController),
                ))),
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
        child: SingleChildScrollView(child: Column(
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
            ListTile(
              leading: const Icon(Icons.speed),
              title: Text('Playback speed (${playerController.speed.toStringAsFixed(2)}x)'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showSpeedPicker();
              },
            ),
            ListTile(
              leading: const Icon(Icons.bedtime_outlined),
              title: Text(playerController.sleepAfter.value == null
                  ? 'Sleep timer'
                  : 'Sleep timer (${_fmtDur(playerController.sleepAfter.value!)})'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showSleepTimerPicker();
              },
            ),
            ListTile(
              leading: const Icon(Icons.equalizer),
              title: const Text('Equalizer and normalization'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showAudioSettings();
              },
            ),
            if (playerController.duration > Duration.zero) ...[
              ListTile(
                leading: const Icon(Icons.first_page),
                title: Text(tr(context, 'mobile-mark-loop-start')),
                onTap: () {
                  if (identical(item, playerController.currentMediaItem)) {
                    playerController.segment.markStart(playerController.position);
                  }
                  Navigator.pop(sheetContext);
                },
              ),
              if (playerController.segment.start != null) ListTile(
                leading: const Icon(Icons.last_page),
                title: Text(tr(context, 'mobile-mark-loop-end')),
                enabled: playerController.segment.canSetEnd(playerController.position),
                onTap: () {
                  if (identical(item, playerController.currentMediaItem)) {
                    playerController.segment.markEnd(playerController.position);
                  }
                  Navigator.pop(sheetContext);
                },
              ),
              if (playerController.segment.start != null) ListTile(
                leading: const Icon(Icons.clear),
                title: Text(tr(context, 'mobile-clear-segment')),
                onTap: () {
                  if (identical(item, playerController.currentMediaItem)) {
                    playerController.segment.clear();
                  }
                  Navigator.pop(sheetContext);
                },
              ),
            ],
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
                if (index >= 0 && identical(item, playerController.currentMediaItem)) {
                  playerController.removeAt(index);
                }
              },
            ),
          ],
        )),
      ),
    );
  }

  Future<void> _showSpeedPicker() async {
    final speeds = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    final selected = await showModalBottomSheet<double>(
      context: context,
      builder: (ctx) => SafeArea(child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(title: Text('Playback speed'), subtitle: Text('Applies to current playback and is saved.')),
          for (final speed in speeds)
            ListTile(
              title: Text('${speed.toStringAsFixed(speed == 1.0 ? 0 : 2)}x'),
              trailing: (playerController.speed - speed).abs() < 0.01 ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(ctx, speed),
            ),
        ],
      )),
    );
    if (selected != null) await playerController.setSpeed(selected);
  }

  Future<void> _showSleepTimerPicker() async {
    final options = <String, Duration?>{
      'Off': null,
      '5 minutes': const Duration(minutes: 5),
      '15 minutes': const Duration(minutes: 15),
      '30 minutes': const Duration(minutes: 30),
      '45 minutes': const Duration(minutes: 45),
      'End of hour': const Duration(minutes: 60),
    };
    const offSentinel = Duration(days: -1);
    final selected = await showModalBottomSheet<Duration?>(
      context: context,
      builder: (ctx) => SafeArea(child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(title: Text('Sleep timer'), subtitle: Text('Pauses playback with a short fade-out.')),
          for (final entry in options.entries)
            ListTile(
              title: Text(entry.key),
              onTap: () => Navigator.pop(ctx, entry.value ?? offSentinel),
            ),
        ],
      )),
    );
    if (!mounted || selected == null) return;
    if (selected == offSentinel) {
      playerController.setSleepTimer(null);
      _showToast('Sleep timer off');
    } else {
      playerController.setSleepTimer(selected);
      _showToast('Sleep timer set');
    }
  }

  Future<void> _showAudioSettings() async {
    if (!playerController.normalizationSupported && !playerController.equalizerSupported) {
      _showToast('Audio effects are not available on this device');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(child: Padding(
        padding: const EdgeInsets.all(16),
        child: StatefulBuilder(builder: (ctx, setLocal) {
          return FutureBuilder<dynamic>(
            future: playerController.equalizerSupported ? playerController.androidEqualizer.parameters : Future<dynamic>.value(null),
            builder: (ctx, snap) {
              final params = snap.data;
              return SingleChildScrollView(child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Audio settings', style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  if (playerController.normalizationSupported)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Loudness enhancement'),
                      subtitle: const Text('Uses Android LoudnessEnhancer on supported devices. Not track ReplayGain normalization.'),
                      value: playerController.normalizationEnabled,
                      onChanged: (v) async { await playerController.setNormalizationEnabled(v); setLocal(() {}); },
                    ),
                  if (playerController.equalizerSupported) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Equalizer'),
                      subtitle: const Text('Adjust frequency bands.'),
                      value: playerController.equalizerEnabled,
                      onChanged: (v) async { await playerController.setEqualizerEnabled(v); setLocal(() {}); },
                    ),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final name in PlayerController.eqPresetNames)
                        ActionChip(label: Text(name[0].toUpperCase() + name.substring(1)),
                          onPressed: () async { await playerController.applyEqualizerPreset(name); setLocal(() {}); }),
                    ]),
                    const SizedBox(height: 12),
                    if (params == null)
                      const Text('Equalizer parameters unavailable on this device.')
                    else
                      ..._buildEqBands(ctx, params, setLocal),
                  ],
                ],
              ));
            },
          );
        }),
      )),
    );
  }

  List<Widget> _buildEqBands(BuildContext ctx, dynamic params, void Function(void Function()) setLocal) {
    final bands = (params.bands as List);
    final min = (params.minDecibels as num).toDouble();
    final max = (params.maxDecibels as num).toDouble();
    final widgets = <Widget>[];
    for (var i = 0; i < bands.length; i++) {
      final band = bands[i];
      widgets.add(FutureBuilder<double>(
        future: band.gain as Future<double>,
        builder: (ctx, snap) {
          final gain = snap.data ?? 0.0;
          final freq = ((band.centerFrequency as num).toDouble() / 1000).round();
          return Row(children: [
            SizedBox(width: 52, child: Text('${freq}Hz', style: Theme.of(ctx).textTheme.labelSmall)),
            Expanded(child: Slider(
              min: min, max: max, value: gain.clamp(min, max),
              label: '${gain.toStringAsFixed(1)} dB',
              onChanged: playerController.equalizerEnabled ? (v) async {
                await playerController.setEqualizerBandGain(i, v);
                setLocal(() {});
              } : null,
            )),
            SizedBox(width: 52, child: Text('${gain.toStringAsFixed(1)}dB', style: Theme.of(ctx).textTheme.labelSmall)),
          ]);
        },
      ));
    }
    return widgets;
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
