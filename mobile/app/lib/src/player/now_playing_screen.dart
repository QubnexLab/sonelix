/// Fullscreen Now Playing screen with five selectable layouts, artwork,
/// transport controls, queue, lyrics, favorites, and audio settings.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:material_ui/material_ui.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/audio_handler.dart';
import '../data/data_barrel.dart';
import '../data/favorites_store.dart';
import '../data/listening_history.dart';
import '../localization/labels.dart';
import '../theme/theme_barrel.dart';
import '../widgets/widgets_barrel.dart';
import 'artwork_background.dart';
import 'lyrics_controller.dart';
import 'synced_lyrics_lines.dart';

/// Available Now Playing layouts. The ids are persisted by [ThemeController].
const List<({String id, String label, String description})> kPlayerLayouts = [
  (
    id: 'signature',
    label: 'Sonelix Signature',
    description: 'Adaptive wash, large cover, classic transport',
  ),
  (
    id: 'immersive',
    label: 'Immersive Artwork',
    description: 'Full-bleed blurred art with floating controls',
  ),
  (
    id: 'minimal',
    label: 'Minimal',
    description: 'Typography first, tiny cover, essential controls',
  ),
  (
    id: 'material',
    label: 'Material Expressive',
    description: 'Tonal card, pill controls, expressive shape',
  ),
  (
    id: 'compact',
    label: 'Compact Classic',
    description: 'Dense rows with queue and lyrics close',
  ),
];

String normalizePlayerLayout(String value) {
  for (final layout in kPlayerLayouts) {
    if (layout.id == value) return value;
  }
  return 'signature';
}

/// Fullscreen Now Playing screen.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key, this.controller, this.lyricsController});

  /// Playback controller to render. Defaults to the running [playerController];
  /// tests inject a deterministic fake.
  final NowPlayingController? controller;

  /// Optional lyrics source override for tests.
  final LyricsController? lyricsController;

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

  NowPlayingController get _player => widget.controller ?? playerController;

  late final LyricsController _lyricsController;
  String? _lyricsTrackId;
  bool _lyricsExpanded = false;
  int _lyricsOffsetMs = 0;
  double? _dragFraction;
  String? _paletteTrackId;
  String? _favoriteItemId;
  bool _favorite = false;
  StreamSubscription<PlayerState>? _paletteSubscription;

  @override
  void initState() {
    super.initState();
    _lyricsController = widget.lyricsController ?? LyricsController();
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
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
            .disableAnimations) {
      _animationController.value = 1;
    } else {
      _animationController.forward();
    }
    final initialItem = _player.currentMediaItem;
    _paletteTrackId = initialItem?.id;
    if (initialItem != null) _refreshFavorite(initialItem);
    _extractPalette();
    // The artwork gradient and favorite state have to follow the track.
    _paletteSubscription = _player.stream.listen((state) {
      final item = state.mediaItem;
      final id = item?.id;
      if (id != _paletteTrackId) {
        _paletteTrackId = id;
        _extractPalette();
        if (item != null) _refreshFavorite(item);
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
    final artUri = _player.currentMediaItem?.artUri;
    final trackId = _paletteTrackId;
    if (artUri == null || _paletteCache.containsKey(artUri)) {
      if (mounted) {
        setState(() => _dominantColor = artUri == null ? null : _paletteCache[artUri]);
      }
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
            if (_paletteCache.length > 24) {
              _paletteCache.remove(_paletteCache.keys.first);
            }
          }
        });
      }
    } catch (_) {
      if (mounted && trackId == _paletteTrackId) {
        setState(() => _dominantColor = null);
      }
    }
  }

  Future<void> _refreshFavorite(MediaItem item) async {
    _favoriteItemId = item.id;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = FavoritesStore(prefs).load().any((e) => e.id == item.id);
      if (!mounted || _favoriteItemId != item.id) return;
      setState(() => _favorite = saved);
    } catch (_) {
      // Favorites are best-effort; playback must not depend on disk access.
    }
  }

  Future<void> _toggleFavorite(MediaItem item) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final store = FavoritesStore(prefs);
      final entry = ListeningHistoryEntry(
        id: item.id,
        title: item.title,
        subtitle: item.artist ?? '',
        artworkUrl: item.artUri?.toString(),
        source: item.localFile == null ? 'remote' : 'local',
        playedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      await store.toggle(entry);
      final saved = store.load().any((e) => e.id == item.id);
      if (!mounted) return;
      setState(() => _favorite = saved);
      _showToast(saved ? 'Added to favorites' : 'Removed from favorites');
    } catch (_) {
      _showToast('Could not update favorites');
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: StreamBuilder<PlayerState>(
        stream: _player.stream,
        initialData: _player.currentState,
        builder: (context, snapshot) {
          final state = snapshot.data;
          final mediaItem = state?.mediaItem;
          if (state == null || mediaItem == null) {
            return SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: IconButton(
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                      onPressed: () => Navigator.of(context).maybePop(),
                      tooltip: tr(context, 'window-minimize'),
                    ),
                  ),
                  const Expanded(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              ),
            );
          }

          return ListenableBuilder(
            listenable: ThemeController.instance,
            builder: (context, _) {
              final layout =
                  normalizePlayerLayout(ThemeController.instance.playerLayout);
              return AnimatedBuilder(
                animation: _animationController,
                builder: (context, _) => _buildLayout(context, layout, mediaItem, state),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildLayout(
    BuildContext context,
    String layout,
    MediaItem mediaItem,
    PlayerState state,
  ) {
    if (_lyricsExpanded) {
      return KeyedSubtree(
        key: ValueKey('now-playing-$layout'),
        child: _layoutBackground(
          context,
          layout: layout,
          playing: state.playing,
          mediaItem: mediaItem,
          child: SafeArea(
            child: Column(
              children: [
                _buildTopBar(context, mediaItem),
                Expanded(child: _buildLyricsExpandedBody(context, mediaItem, state, layout)),
              ],
            ),
          ),
        ),
      );
    }
    switch (layout) {
      case 'immersive':
        return _buildImmersive(context, mediaItem, state);
      case 'minimal':
        return _buildMinimal(context, mediaItem, state);
      case 'material':
        return _buildMaterial(context, mediaItem, state);
      case 'compact':
        return _buildCompact(context, mediaItem, state);
      default:
        return _buildSignature(context, mediaItem, state);
    }
  }

  Widget _layoutBackground(
    BuildContext context, {
    required String layout,
    required bool playing,
    required MediaItem mediaItem,
    required Widget child,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final accent = _dominantColor?.color ?? scheme.primary;
    final highContrast = MediaQuery.highContrastOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    switch (layout) {
      case 'immersive':
        final artUri = mediaItem.artUri;
        final scrim = highContrast ? 1.0 : null;
        final expensiveBlur = !highContrast && !reduceMotion && artUri != null;
        return Stack(
          fit: StackFit.expand,
          children: [
            if (expensiveBlur)
              ImageFiltered(
                imageFilter: ImageFilter.blur(
                  // A lower sigma keeps the wash recognizable while reducing
                  // fill cost on low-end GPUs.
                  sigmaX: 24,
                  sigmaY: 24,
                  tileMode: TileMode.clamp,
                ),
                child: CachedNetworkImage(
                  imageUrl: artUri.toString(),
                  fit: BoxFit.cover,
                  cacheWidth: 480,
                  memCacheWidth: 480,
                  placeholder: (_, _) => ColoredBox(color: scheme.surfaceContainerHighest),
                  errorWidget: (_, _, _) => ColoredBox(color: scheme.surfaceContainerHighest),
                ),
              )
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [scheme.primaryContainer, scheme.surfaceContainerHighest],
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: scrim != null
                      ? [scheme.surface, scheme.surface]
                      : [
                          scheme.surface.withValues(alpha: 0.44),
                          scheme.surface.withValues(alpha: 0.74),
                          scheme.surface.withValues(alpha: 0.93),
                        ],
                ),
              ),
            ),
            child,
          ],
        );
      case 'minimal':
        return ColoredBox(color: scheme.surface, child: child);
      case 'material':
        return Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [scheme.surfaceContainerLow, scheme.surface],
                ),
              ),
            ),
            if (!highContrast) ...[
              Positioned(
                right: -56,
                top: 92,
                child: _TonalBlob(size: 176, color: scheme.primaryContainer.withValues(alpha: 0.5)),
              ),
              Positioned(
                left: -64,
                bottom: 84,
                child: _TonalBlob(size: 204, color: scheme.tertiaryContainer.withValues(alpha: 0.42)),
              ),
            ],
            child,
          ],
        );
      case 'compact':
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [accent.withValues(alpha: 0.10), scheme.surface],
            ),
          ),
          child: child,
        );
      default:
        if (ThemeController.instance.palette == kStudioPalette) {
          return AdaptiveArtworkBackground(
            accent: accent,
            moving: playing && ThemeController.instance.animatedArtwork,
            child: child,
          );
        }
        final top = _dominantColor?.color.withValues(alpha: 0.15) ??
            scheme.surfaceContainer;
        final look = ThemeController.instance.palette;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: look.gradientAcross
                  ? Alignment.centerLeft
                  : Alignment.topCenter,
              end: look.gradientAcross
                  ? Alignment.centerRight
                  : Alignment.bottomCenter,
              colors: [top, scheme.surface],
            ),
          ),
          child: child,
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Top bar
  // ---------------------------------------------------------------------------

  Widget _buildTopBar(BuildContext context, MediaItem mediaItem) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.xs),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.keyboard_arrow_down_rounded, size: 30, color: foreground),
            onPressed: () => Navigator.of(context).maybePop(),
            tooltip: tr(context, 'window-minimize'),
          ),
          const Spacer(),
          IconButton(
            tooltip: _favorite ? 'Remove from favorites' : 'Add to favorites',
            icon: Icon(
              _favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: _favorite ? scheme.primary : foreground,
            ),
            onPressed: () => _toggleFavorite(mediaItem),
          ),
          IconButton(
            isSelected: _lyricsExpanded,
            icon: Icon(Icons.lyrics_outlined, color: foreground),
            selectedIcon: Icon(Icons.lyrics_rounded, color: scheme.primary),
            tooltip: tr(context, 'settings-lyrics'),
            onPressed: () => setState(() => _lyricsExpanded = !_lyricsExpanded),
          ),
          IconButton(
            icon: Icon(Icons.queue_music_rounded, size: 26, color: foreground),
            onPressed: _showQueueSheet,
            tooltip: tr(context, 'ui-queue'),
          ),
          IconButton(
            icon: Icon(Icons.dashboard_customize_outlined, color: foreground),
            tooltip: 'Player layout',
            onPressed: _showLayoutPicker,
          ),
          IconButton(
            icon: Icon(Icons.more_vert_rounded, color: foreground),
            onPressed: _showMoreOptions,
            tooltip: tr(context, 'ui-more-options'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Layout 1: Sonelix Signature
  // ---------------------------------------------------------------------------

  Widget _buildSignature(
    BuildContext context,
    MediaItem mediaItem,
    PlayerState state,
  ) {
    final look = ThemeController.instance.palette;
    final playing = state.playing;
    final scale = _artworkScaleAnimation.value;
    final cap = math.max(120.0, look.coverMaxSize);
    return KeyedSubtree(
      key: const ValueKey('now-playing-signature'),
      child: _layoutBackground(
        context,
        layout: 'signature',
        playing: playing,
        mediaItem: mediaItem,
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(context, mediaItem),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final wide = bounds.maxWidth >= 600 &&
                        bounds.maxWidth > bounds.maxHeight;
                    final artSize = wide
                        ? math.min(bounds.maxHeight * 0.5, cap)
                        : math.min(bounds.maxWidth * 0.62, math.min(bounds.maxHeight * 0.30, cap));
                    final artwork = Transform.scale(
                      scale: 0.86 + 0.14 * scale,
                      child: _buildArtwork(
                        mediaItem,
                        size: artSize,
                        radius: look.coverRadius,
                        shadow: look.coverShadow > 0,
                      ),
                    );
                    final transport = FadeTransition(
                      opacity: _controlsFadeAnimation,
                      child: Column(
                        children: [
                          _buildTrackInfo(context, mediaItem),
                          _buildProgressBar(
                            context,
                            state.position,
                            state.bufferedPosition,
                            state.duration,
                          ),
                          const SizedBox(height: SpacingTokens.xs),
                          _buildMainControls(context, playing, layout: 'signature'),
                          const SizedBox(height: SpacingTokens.xs),
                          _buildSecondaryControls(
                            context,
                            state.shuffle,
                            state.loopMode,
                            'signature',
                            mediaItem,
                          ),
                        ],
                      ),
                    );
                    if (wide) {
                      return Row(
                        children: [
                          Expanded(
                            flex: 5,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: SpacingTokens.xl,
                              ),
                              child: Column(
                                children: [
                                  const SizedBox(height: SpacingTokens.xs),
                                  artwork,
                                  transport,
                                  const SizedBox(height: SpacingTokens.md),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 4,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                0,
                                SpacingTokens.sm,
                                SpacingTokens.lg,
                                SpacingTokens.md,
                              ),
                              child: _buildBottomTabs(
                                height: math.max(180.0, bounds.maxHeight - 72),
                                layout: 'signature',
                              ),
                            ),
                          ),
                        ],
                      );
                    }
                    return SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: SpacingTokens.lg),
                      child: Column(
                        children: [
                          const SizedBox(height: SpacingTokens.xs),
                          artwork,
                          transport,
                          const SizedBox(height: SpacingTokens.md),
                          _buildBottomTabs(height: 224, layout: 'signature'),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Layout 2: Immersive Artwork
  // ---------------------------------------------------------------------------

  Widget _buildImmersive(
    BuildContext context,
    MediaItem mediaItem,
    PlayerState state,
  ) {
    final playing = state.playing;
    return KeyedSubtree(
      key: const ValueKey('now-playing-immersive'),
      child: _layoutBackground(
        context,
        layout: 'immersive',
        playing: playing,
        mediaItem: mediaItem,
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(context, mediaItem),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final wide = bounds.maxWidth >= 600 &&
                        bounds.maxWidth > bounds.maxHeight;
                    final artSize = wide
                        ? math.min(bounds.maxWidth * 0.36, bounds.maxHeight * 0.72)
                        : math.min(bounds.maxWidth - 48, bounds.maxHeight * 0.38);
                    final artwork = _buildArtwork(
                      mediaItem,
                      size: artSize.clamp(132.0, 420.0).toDouble(),
                      radius: 28,
                      shadow: true,
                    );
                    final controls = Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildImmersiveInfo(context, mediaItem),
                        const SizedBox(height: SpacingTokens.md),
                        _buildProgressBar(
                          context,
                          state.position,
                          state.bufferedPosition,
                          state.duration,
                          horizontalPadding: 0,
                        ),
                        const SizedBox(height: SpacingTokens.xs),
                        _buildMainControls(context, playing, layout: 'immersive'),
                        const SizedBox(height: SpacingTokens.xs),
                        _buildSecondaryControls(
                          context,
                          state.shuffle,
                          state.loopMode,
                          'immersive',
                          mediaItem,
                        ),
                      ],
                    );
                    if (wide) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(
                          SpacingTokens.xl,
                          SpacingTokens.sm,
                          SpacingTokens.xl,
                          SpacingTokens.lg,
                        ),
                        child: Row(
                          children: [
                            Expanded(child: Center(child: artwork)),
                            const SizedBox(width: SpacingTokens.xl),
                            Expanded(
                              child: Center(
                                child: SingleChildScrollView(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 460),
                                    child: controls,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        SpacingTokens.xl,
                        SpacingTokens.xs,
                        SpacingTokens.xl,
                        SpacingTokens.lg,
                      ),
                      child: Column(
                        children: [
                          artwork,
                          const SizedBox(height: SpacingTokens.lg),
                          controls,
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImmersiveInfo(BuildContext context, MediaItem mediaItem) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      children: [
        Text(
          mediaItem.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: (theme.textTheme.headlineMedium ?? TypographyTokens.headlineMedium)
              .copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
                color: scheme.onSurface,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          mediaItem.artist ?? 'Unknown Artist',
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TypographyTokens.titleMedium.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (mediaItem.album != null && mediaItem.album!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: SpacingTokens.sm),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh.withValues(alpha: 0.86),
                borderRadius: BorderRadius.circular(RadiusTokens.full),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                mediaItem.album!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TypographyTokens.labelSmall.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Layout 3: Minimal
  // ---------------------------------------------------------------------------

  Widget _buildMinimal(
    BuildContext context,
    MediaItem mediaItem,
    PlayerState state,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final playing = state.playing;
    return KeyedSubtree(
      key: const ValueKey('now-playing-minimal'),
      child: _layoutBackground(
        context,
        layout: 'minimal',
        playing: playing,
        mediaItem: mediaItem,
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(context, mediaItem),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final tight = bounds.maxHeight < 520;
                    final artSize = tight ? 60.0 : 84.0;
                    return SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        SpacingTokens.xl,
                        tight ? SpacingTokens.sm : SpacingTokens.lg,
                        SpacingTokens.xl,
                        SpacingTokens.xl,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  _buildArtwork(
                                    mediaItem,
                                    size: artSize,
                                    radius: 16,
                                    shadow: false,
                                  ),
                                  const Spacer(),
                                  if (state.shuffle)
                                    Tooltip(
                                      message: 'Shuffle on',
                                      child: Icon(
                                        Icons.shuffle_rounded,
                                        size: 18,
                                        color: scheme.primary,
                                      ),
                                    ),
                                ],
                              ),
                              SizedBox(height: tight ? 20 : 36),
                              Text(
                                mediaItem.title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: (theme.textTheme.headlineMedium ??
                                        TypographyTokens.headlineMedium)
                                    .copyWith(
                                  fontSize: tight ? 26 : 32,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.1,
                                  height: 1.08,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                mediaItem.artist ?? 'Unknown Artist',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TypographyTokens.titleMedium.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (mediaItem.album != null &&
                                  mediaItem.album!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    mediaItem.album!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TypographyTokens.bodySmall.copyWith(
                                      color: scheme.onSurfaceVariant
                                          .withValues(alpha: 0.8),
                                    ),
                                  ),
                                ),
                              SizedBox(height: tight ? 24 : 44),
                              _buildProgressBar(
                                context,
                                state.position,
                                state.bufferedPosition,
                                state.duration,
                                horizontalPadding: 0,
                                compact: true,
                              ),
                              const SizedBox(height: SpacingTokens.sm),
                              _buildMainControls(
                                context,
                                playing,
                                layout: 'minimal',
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Layout 4: Material Expressive
  // ---------------------------------------------------------------------------

  Widget _buildMaterial(
    BuildContext context,
    MediaItem mediaItem,
    PlayerState state,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final playing = state.playing;
    return KeyedSubtree(
      key: const ValueKey('now-playing-material'),
      child: _layoutBackground(
        context,
        layout: 'material',
        playing: playing,
        mediaItem: mediaItem,
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(context, mediaItem),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final wide = bounds.maxWidth >= 600 &&
                        bounds.maxWidth > bounds.maxHeight;
                    final artSize = wide
                        ? math.min(bounds.maxWidth * 0.26, bounds.maxHeight * 0.40)
                        : math.min(
                            bounds.maxWidth - SpacingTokens.xl * 2 - SpacingTokens.lg * 2,
                            bounds.maxHeight * 0.30,
                          );
                    final card = Container(
                      padding: const EdgeInsets.all(SpacingTokens.lg),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(32),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: _buildArtwork(
                              mediaItem,
                              size: artSize.clamp(112.0, 360.0).toDouble(),
                              radius: 28,
                              shadow: false,
                            ),
                          ),
                          const SizedBox(height: SpacingTokens.md),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      mediaItem.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: (theme.textTheme.titleLarge ??
                                              TypographyTokens.titleLarge)
                                          .copyWith(
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.5,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      mediaItem.artist ?? 'Unknown Artist',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TypographyTokens.bodyMedium.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    if (mediaItem.album != null &&
                                        mediaItem.album!.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          mediaItem.album!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TypographyTokens.labelSmall
                                              .copyWith(
                                            color: scheme.onSurfaceVariant
                                                .withValues(alpha: 0.8),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: SpacingTokens.sm),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.secondaryContainer,
                                  borderRadius: BorderRadius.circular(
                                    RadiusTokens.full,
                                  ),
                                ),
                                child: Text(
                                  mediaItem.localFile == null ? 'Stream' : 'Local',
                                  style: TypographyTokens.labelSmall.copyWith(
                                    color: scheme.onSecondaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: SpacingTokens.md),
                          _buildProgressBar(
                            context,
                            state.position,
                            state.bufferedPosition,
                            state.duration,
                            horizontalPadding: 0,
                            pill: true,
                          ),
                          const SizedBox(height: SpacingTokens.sm),
                          _buildMainControls(context, playing, layout: 'material'),
                          const SizedBox(height: SpacingTokens.sm),
                          _buildSecondaryControls(
                            context,
                            state.shuffle,
                            state.loopMode,
                            'material',
                            mediaItem,
                          ),
                        ],
                      ),
                    );
                    final quickActions = Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: () => setState(() => _lyricsExpanded = true),
                            icon: const Icon(Icons.lyrics_rounded, size: 18),
                            label: Text(tr(context, 'settings-lyrics')),
                          ),
                        ),
                        const SizedBox(width: SpacingTokens.sm),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _showQueueSheet,
                            icon: const Icon(Icons.queue_music_rounded, size: 18),
                            label: Text(tr(context, 'ui-queue')),
                          ),
                        ),
                      ],
                    );
                    if (wide) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(
                          SpacingTokens.lg,
                          SpacingTokens.sm,
                          SpacingTokens.lg,
                          SpacingTokens.lg,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: SingleChildScrollView(child: card),
                            ),
                            const SizedBox(width: SpacingTokens.lg),
                            Expanded(
                              flex: 4,
                              child: _buildBottomTabs(
                                height: math.max(180.0, bounds.maxHeight - 24),
                                layout: 'material',
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        SpacingTokens.lg,
                        SpacingTokens.xs,
                        SpacingTokens.lg,
                        SpacingTokens.lg,
                      ),
                      child: Column(
                        children: [
                          card,
                          const SizedBox(height: SpacingTokens.md),
                          quickActions,
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Layout 5: Compact Classic
  // ---------------------------------------------------------------------------

  Widget _buildCompact(
    BuildContext context,
    MediaItem mediaItem,
    PlayerState state,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final playing = state.playing;
    return KeyedSubtree(
      key: const ValueKey('now-playing-compact'),
      child: _layoutBackground(
        context,
        layout: 'compact',
        playing: playing,
        mediaItem: mediaItem,
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(context, mediaItem),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final wide = bounds.maxWidth >= 600 &&
                        bounds.maxWidth > bounds.maxHeight;
                    final artSize = wide
                        ? math.min(bounds.maxWidth * 0.22, 240.0)
                        : 76.0;
                    final header = Row(
                      children: [
                        _buildArtwork(
                          mediaItem,
                          size: artSize,
                          radius: 14,
                          shadow: false,
                        ),
                        const SizedBox(width: SpacingTokens.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                mediaItem.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TypographyTokens.titleMedium.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                mediaItem.artist ?? 'Unknown Artist',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TypographyTokens.bodySmall.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              if (mediaItem.album != null &&
                                  mediaItem.album!.isNotEmpty)
                                Text(
                                  mediaItem.album!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TypographyTokens.labelSmall.copyWith(
                                    color: scheme.onSurfaceVariant
                                        .withValues(alpha: 0.8),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                    final controls = Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildProgressBar(
                          context,
                          state.position,
                          state.bufferedPosition,
                          state.duration,
                          horizontalPadding: 0,
                          compact: true,
                        ),
                        _buildCompactTransport(
                          context,
                          playing,
                          state.shuffle,
                          state.loopMode,
                        ),
                      ],
                    );
                    if (wide) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(
                          SpacingTokens.lg,
                          SpacingTokens.sm,
                          SpacingTokens.lg,
                          SpacingTokens.lg,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: SingleChildScrollView(
                                child: Column(
                                  children: [
                                    header,
                                    const SizedBox(height: SpacingTokens.lg),
                                    controls,
                                    const SizedBox(height: SpacingTokens.sm),
                                    OutlinedButton.icon(
                                      onPressed: _showQueueSheet,
                                      icon: const Icon(Icons.queue_music_rounded, size: 18),
                                      label: Text(tr(context, 'ui-queue')),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: SpacingTokens.lg),
                            Expanded(
                              flex: 5,
                              child: _buildBottomTabs(
                                height: math.max(180.0, bounds.maxHeight - 24),
                                layout: 'compact',
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(
                        SpacingTokens.md,
                        SpacingTokens.xs,
                        SpacingTokens.md,
                        SpacingTokens.xs,
                      ),
                      child: Column(
                        children: [
                          header,
                          const SizedBox(height: SpacingTokens.sm),
                          controls,
                          const SizedBox(height: SpacingTokens.sm),
                          Expanded(
                            child: _buildBottomTabs(layout: 'compact'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactTransport(
    BuildContext context,
    bool playing,
    bool shuffle,
    ja.LoopMode loopMode,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          icon: Icon(
            Icons.shuffle_rounded,
            size: 22,
            color: shuffle ? scheme.primary : scheme.onSurfaceVariant,
          ),
          tooltip: 'Shuffle',
          onPressed: () => _player.setShuffle(!shuffle),
        ),
        IconButton(
          icon: const Icon(Icons.skip_previous_rounded, size: 30),
          tooltip: 'Previous',
          onPressed: () => _player.skipToPrevious(),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: IconButton.filled(
            icon: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 28,
            ),
            tooltip: playing ? 'Pause' : 'Play',
            onPressed: () => _togglePlay(playing),
            style: IconButton.styleFrom(
              minimumSize: const Size(52, 52),
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.skip_next_rounded, size: 30),
          tooltip: 'Next',
          onPressed: () => _player.skipToNext(),
        ),
        IconButton(
          icon: _buildRepeatIcon(loopMode),
          tooltip: 'Repeat',
          onPressed: () => _cycleRepeat(loopMode),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Artwork
  // ---------------------------------------------------------------------------

  Widget _buildArtwork(
    MediaItem mediaItem, {
    required double size,
    double radius = 16,
    bool shadow = true,
  }) {
    final fallback = _placeholderArtwork(size);
    return SizedBox(
      width: size,
      height: size,
      child: Hero(
        tag: 'artwork-${mediaItem.id}',
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: shadow
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.24),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: mediaItem.artUri != null
                ? CachedNetworkImage(
                    imageUrl: mediaItem.artUri.toString(),
                    fit: BoxFit.cover,
                    placeholder: (_, _) => fallback,
                    errorWidget: (_, _, _) => fallback,
                  )
                : fallback,
          ),
        ),
      ),
    );
  }

  Widget _placeholderArtwork([double size = 240]) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.music_note_rounded,
        size: (size * 0.32).clamp(18.0, 76.0),
        color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Track info
  // ---------------------------------------------------------------------------

  Widget _buildTrackInfo(BuildContext context, MediaItem mediaItem) {
    final look = ThemeController.instance.palette;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SpacingTokens.xl,
        vertical: SpacingTokens.sm,
      ),
      child: Column(
        crossAxisAlignment: look.titleAlignment == TextAlign.start
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.center,
        children: [
          Text(
            mediaItem.title,
            style: TypographyTokens.headlineSmall.copyWith(
              fontSize: look.titleSize,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
            textAlign: look.titleAlignment,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            mediaItem.artist ?? 'Unknown Artist',
            style: TypographyTokens.bodyLarge.copyWith(
              fontSize: look.artistSize,
              color: scheme.onSurfaceVariant,
            ),
            textAlign: look.titleAlignment,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (mediaItem.album != null && mediaItem.album!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                mediaItem.album!,
                style: TypographyTokens.bodySmall.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.84),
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

  Widget _buildProgressBar(
    BuildContext context,
    Duration position,
    Duration buffered,
    Duration duration, {
    double horizontalPadding = SpacingTokens.xl,
    bool compact = false,
    bool pill = false,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final posFraction = duration > Duration.zero
        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final bufFraction = duration > Duration.zero
        ? (buffered.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final slider = Semantics(
      label: 'Seek',
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: pill ? 6 : (compact ? 3 : 4),
          activeTrackColor: scheme.primary,
          inactiveTrackColor: highContrast
              ? scheme.outline
              : scheme.surfaceContainerHighest,
          secondaryActiveTrackColor:
              scheme.primary.withValues(alpha: highContrast ? 0.7 : 0.3),
          disabledActiveTrackColor: scheme.primary.withValues(alpha: 0.4),
          disabledInactiveTrackColor: scheme.surfaceContainerHighest,
          thumbColor: scheme.primary,
          thumbShape: RoundSliderThumbShape(
            enabledThumbRadius: compact ? 5 : 6,
          ),
          overlayColor: scheme.primary.withValues(alpha: 0.12),
          overlayShape: RoundSliderOverlayShape(overlayRadius: compact ? 12 : 14),
          trackShape: pill ? const RoundedRectSliderTrackShape() : null,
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
                  _player.seek(duration * v);
                }
              : null,
        ),
      ),
    );
    final timeStyle = TypographyTokens.labelSmall.copyWith(
      color: scheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final positionLabel = Text(_fmtDur(position), style: timeStyle);
    final durationLabel = Text(
      duration == Duration.zero ? '--:--' : _fmtDur(duration),
      style: timeStyle,
    );
    if (compact) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 28,
              child: slider,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [positionLabel, durationLabel],
              ),
            ),
          ],
        ),
      );
    }
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        slider,
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [positionLabel, durationLabel],
        ),
      ],
    );
    if (pill) {
      return Container(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(RadiusTokens.full),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: content,
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: content,
    );
  }

  // ---------------------------------------------------------------------------
  // Main controls (prev / play-pause / next)
  // ---------------------------------------------------------------------------

  void _togglePlay(bool playing) {
    if (playing) {
      _player.pause();
    } else {
      _player.play();
    }
  }

  void _cycleRepeat(ja.LoopMode loopMode) {
    const modes = [ja.LoopMode.off, ja.LoopMode.all, ja.LoopMode.one];
    final idx = (modes.indexOf(loopMode) + 1) % modes.length;
    _player.setLoopMode(modes[idx]);
  }

  Widget _buildMainControls(
    BuildContext context,
    bool playing, {
    String layout = 'signature',
  }) {
    final scheme = Theme.of(context).colorScheme;
    final playIcon = playing ? Icons.pause_rounded : Icons.play_arrow_rounded;
    final playTooltip = playing ? 'Pause' : 'Play';

    Widget previous({double size = 34}) => IconButton(
          icon: Icon(Icons.skip_previous_rounded, size: size),
          onPressed: () => _player.skipToPrevious(),
          tooltip: 'Previous',
        );
    Widget next({double size = 34}) => IconButton(
          icon: Icon(Icons.skip_next_rounded, size: size),
          onPressed: () => _player.skipToNext(),
          tooltip: 'Next',
        );

    switch (layout) {
      case 'minimal':
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            previous(size: 32),
            const SizedBox(width: SpacingTokens.md),
            IconButton(
              icon: Icon(playIcon, size: 64, color: scheme.onSurface),
              onPressed: () => _togglePlay(playing),
              tooltip: playTooltip,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 72, minHeight: 72),
            ),
            const SizedBox(width: SpacingTokens.md),
            next(size: 32),
          ],
        );
      case 'immersive':
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            previous(size: 38),
            const SizedBox(width: SpacingTokens.lg),
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.35),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: IconButton.filled(
                icon: Icon(playIcon, size: 42),
                onPressed: () => _togglePlay(playing),
                tooltip: playTooltip,
                style: IconButton.styleFrom(
                  minimumSize: const Size(78, 78),
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                ),
              ),
            ),
            const SizedBox(width: SpacingTokens.lg),
            next(size: 38),
          ],
        );
      case 'material':
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filledTonal(
              icon: const Icon(Icons.skip_previous_rounded),
              iconSize: 28,
              onPressed: () => _player.skipToPrevious(),
              tooltip: 'Previous',
              style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
            ),
            const SizedBox(width: SpacingTokens.lg),
            IconButton.filled(
              icon: Icon(playIcon, size: 38),
              onPressed: () => _togglePlay(playing),
              tooltip: playTooltip,
              style: IconButton.styleFrom(
                minimumSize: const Size(72, 72),
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
              ),
            ),
            const SizedBox(width: SpacingTokens.lg),
            IconButton.filledTonal(
              icon: const Icon(Icons.skip_next_rounded),
              iconSize: 28,
              onPressed: () => _player.skipToNext(),
              tooltip: 'Next',
              style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
            ),
          ],
        );
      default: // signature
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            previous(size: 36),
            const SizedBox(width: SpacingTokens.md),
            IconButton.filled(
              icon: Icon(playIcon, size: 40),
              onPressed: () => _togglePlay(playing),
              tooltip: playTooltip,
              style: IconButton.styleFrom(
                minimumSize: const Size(72, 72),
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
              ),
            ),
            const SizedBox(width: SpacingTokens.md),
            next(size: 36),
          ],
        );
    }
  }

  // ---------------------------------------------------------------------------
  // Secondary controls (shuffle / repeat / queue)
  // ---------------------------------------------------------------------------

  Widget _buildSecondaryControls(
    BuildContext context,
    bool shuffle,
    ja.LoopMode loopMode,
    String layout,
    MediaItem mediaItem,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final shuffleIcon = Icon(
      Icons.shuffle_rounded,
      color: shuffle ? scheme.primary : scheme.onSurfaceVariant,
    );
    final repeatIcon = _buildRepeatIcon(loopMode);
    final tonalStyle = IconButton.styleFrom(
      backgroundColor: scheme.surfaceContainerHighest,
    );
    if (layout == 'material') {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton.filledTonal(
            icon: shuffleIcon,
            tooltip: 'Shuffle',
            onPressed: () => _player.setShuffle(!shuffle),
            style: IconButton.styleFrom(
              backgroundColor: shuffle
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              foregroundColor: shuffle
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: SpacingTokens.md),
          IconButton.filledTonal(
            icon: repeatIcon,
            tooltip: 'Repeat',
            onPressed: () => _cycleRepeat(loopMode),
            style: tonalStyle,
          ),
          const SizedBox(width: SpacingTokens.md),
          IconButton.filledTonal(
            icon: const Icon(Icons.queue_music_rounded),
            tooltip: 'Queue',
            onPressed: _showQueueSheet,
            style: tonalStyle,
          ),
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: shuffleIcon,
          onPressed: () => _player.setShuffle(!shuffle),
          tooltip: 'Shuffle',
        ),
        const SizedBox(width: SpacingTokens.lg),
        IconButton(
          icon: repeatIcon,
          onPressed: () => _cycleRepeat(loopMode),
          tooltip: 'Repeat',
        ),
        const SizedBox(width: SpacingTokens.lg),
        IconButton(
          icon: const Icon(Icons.queue_music_rounded),
          onPressed: _showQueueSheet,
          tooltip: 'Queue',
        ),
      ],
    );
  }

  Widget _buildRepeatIcon(ja.LoopMode mode) {
    final scheme = Theme.of(context).colorScheme;
    if (mode == ja.LoopMode.off) {
      return Icon(Icons.repeat_rounded, color: scheme.onSurfaceVariant);
    } else if (mode == ja.LoopMode.all) {
      return Icon(Icons.repeat_rounded, color: scheme.primary);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(Icons.repeat_rounded, color: scheme.primary),
        Positioned(
          right: -6,
          top: -4,
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
            child: Text(
              '1',
              style: TextStyle(
                fontSize: 9,
                color: scheme.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom tabs (lyrics / queue)
  // ---------------------------------------------------------------------------

  Widget _buildBottomTabs({double? height, String layout = 'signature'}) {
    final tabs = DefaultTabController(length: 2, child: _buildTabsPanel(layout: layout));
    if (height == null) return tabs;
    return SizedBox(height: height, child: tabs);
  }

  Widget _buildTabsPanel({String layout = 'signature'}) {
    final scheme = Theme.of(context).colorScheme;
    final isMaterial = layout == 'material';
    final tabBar = TabBar(
      tabs: [
        Tab(
          icon: const Icon(Icons.lyrics_rounded, size: 20),
          text: tr(context, 'settings-lyrics'),
        ),
        Tab(
          icon: const Icon(Icons.queue_music_rounded, size: 20),
          text: tr(context, 'ui-queue'),
        ),
      ],
      labelColor: isMaterial ? scheme.onPrimaryContainer : scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: isMaterial ? Colors.transparent : scheme.primary,
      indicator: isMaterial
          ? BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(RadiusTokens.full),
            )
          : null,
      indicatorSize: isMaterial ? TabBarIndicatorSize.tab : TabBarIndicatorSize.label,
      dividerColor: Colors.transparent,
      labelStyle: TypographyTokens.labelLarge.copyWith(fontWeight: FontWeight.w700),
      unselectedLabelStyle: TypographyTokens.labelLarge,
    );
    final content = TabBarView(
      children: [_buildLyricsTab(), _buildQueueTab()],
    );
    if (isMaterial) {
      return Container(
        padding: const EdgeInsets.fromLTRB(
          SpacingTokens.sm,
          SpacingTokens.xs,
          SpacingTokens.sm,
          SpacingTokens.xs,
        ),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          children: [
            tabBar,
            const SizedBox(height: 2),
            Expanded(child: content),
          ],
        ),
      );
    }
    return Column(
      children: [
        tabBar,
        Expanded(child: content),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Lyrics
  // ---------------------------------------------------------------------------

  Widget _buildLyricsExpandedBody(
    BuildContext context,
    MediaItem mediaItem,
    PlayerState state,
    String layout,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SpacingTokens.xl,
            SpacingTokens.xs,
            SpacingTokens.xl,
            SpacingTokens.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                mediaItem.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (theme.textTheme.titleLarge ?? TypographyTokens.titleLarge)
                    .copyWith(fontWeight: FontWeight.w700),
              ),
              if ((mediaItem.artist ?? '').isNotEmpty)
                Text(
                  mediaItem.artist!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TypographyTokens.bodySmall.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: _buildLyricsTab()),
        _buildProgressBar(
          context,
          state.position,
          state.bufferedPosition,
          state.duration,
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: SpacingTokens.sm),
          child: layout == 'compact'
              ? _buildCompactTransport(
                  context,
                  state.playing,
                  state.shuffle,
                  state.loopMode,
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.lg),
                  child: _buildMainControls(context, state.playing, layout: layout),
                ),
        ),
      ],
    );
  }

  Widget _buildLyricsTab() {
    return StreamBuilder<PlayerState>(
      stream: _player.stream,
      initialData: _player.currentState,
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
    final scheme = Theme.of(context).colorScheme;
    // The tab can be short (compact layout, large text scale), so allow the
    // empty state to scroll rather than overflowing its bounded height.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(SpacingTokens.md),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(
              0.0,
              constraints.maxHeight - SpacingTokens.md * 2,
            ),
          ),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lyrics_rounded,
                  size: 48,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
                const SizedBox(height: SpacingTokens.sm),
                Text(
                  'No lyrics available',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TypographyTokens.bodyLarge.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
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
                height: 1.35,
                fontWeight: FontWeight.w600,
                fontSize: _lyricsExpanded ? 28 : 18,
              ),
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
        if (_lyricsExpanded)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: tr(context, 'mobile-lyrics-later'),
                onPressed: _lyricsOffsetMs <= -5000
                    ? null
                    : () => setState(() => _lyricsOffsetMs -= 250),
                icon: const Icon(Icons.remove),
              ),
              Text('${(_lyricsOffsetMs / 1000).toStringAsFixed(2)} s'),
              IconButton(
                tooltip: tr(context, 'mobile-lyrics-earlier'),
                onPressed: _lyricsOffsetMs >= 5000
                    ? null
                    : () => setState(() => _lyricsOffsetMs += 250),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        Expanded(
          child: SyncedLyricsLines(
            lines: lyrics.lines,
            active: active,
            expanded: _lyricsExpanded,
            onLineTap: (line) => _player.seek(Duration(
              milliseconds: (line.startMs - _lyricsOffsetMs).clamp(
                0,
                state.duration.inMilliseconds > 0
                    ? state.duration.inMilliseconds
                    : 0x7fffffff,
              ),
            )),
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
      stream: _player.stream,
      initialData: _player.currentState,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final queue = state?.queue ?? [];
        final currentIndex = state?.currentIndex ?? -1;
        if (queue.isEmpty) {
          return const SoneliEmptyState(
            icon: Icons.queue_music_rounded,
            title: 'Queue is empty',
            message: 'Tracks you play next will appear here.',
          );
        }
        final scheme = Theme.of(context).colorScheme;
        return Column(
          children: [
            if (scrollController != null && state?.mediaItem != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SpacingTokens.lg,
                  SpacingTokens.sm,
                  SpacingTokens.lg,
                  SpacingTokens.xs,
                ),
                child: Row(
                  children: [
                    Icon(Icons.graphic_eq_rounded, size: 18, color: scheme.primary),
                    const SizedBox(width: SpacingTokens.sm),
                    Expanded(
                      child: Text(
                        '${tr(context, 'ui-now-playing')} · ${state!.mediaItem!.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TypographyTokens.labelLarge.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: SpacingTokens.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${queue.length} ${queue.length == 1 ? 'track' : 'tracks'} — drag to reorder',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TypographyTokens.labelSmall.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _player.clearQueue(),
                    icon: const Icon(Icons.clear_all_rounded, size: 20),
                    label: const Text('Clear'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                scrollController: scrollController,
                padding: const EdgeInsets.fromLTRB(
                  SpacingTokens.md,
                  SpacingTokens.xs,
                  SpacingTokens.md,
                  SpacingTokens.md,
                ),
                itemCount: queue.length,
                onReorderItem: _player.move,
                itemBuilder: (context, index) {
                  final item = queue[index];
                  final isCurrent = index == currentIndex;
                  return Padding(
                    key: ObjectKey(item),
                    padding: const EdgeInsets.only(bottom: 2),
                    child: SoneliTrackTile(
                      title: item.title,
                      subtitle: item.artist,
                      artworkUrl: item.artUri?.toString(),
                      artworkSize: 44,
                      active: isCurrent,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isCurrent)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Icon(
                                Icons.equalizer_rounded,
                                color: scheme.primary,
                                size: 20,
                              ),
                            ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 20),
                            tooltip: 'Remove from queue',
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final removed = tr(context, 'status-removed-queue');
                              final undo = tr(context, 'ui-undo');
                              await _player.removeAt(index);
                              if (!messenger.mounted) return;
                              messenger.hideCurrentSnackBar();
                              messenger.showSnackBar(SnackBar(
                                content: Text(removed),
                                action: SnackBarAction(
                                  label: undo,
                                  onPressed: () =>
                                      _player.restoreQueueItem(index, item),
                                ),
                              ));
                            },
                          ),
                          ReorderableDragStartListener(
                            index: index,
                            child: const SizedBox.square(
                              dimension: 44,
                              child: Icon(Icons.drag_handle_rounded),
                            ),
                          ),
                        ],
                      ),
                      onTap: () => _player.skipToQueueItem(index),
                    ),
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

  void _showLayoutPicker() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            SpacingTokens.lg,
            0,
            SpacingTokens.lg,
            SpacingTokens.lg,
          ),
          child: ListenableBuilder(
            listenable: ThemeController.instance,
            builder: (context, _) {
              final scheme = Theme.of(context).colorScheme;
              final current =
                  normalizePlayerLayout(ThemeController.instance.playerLayout);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Now Playing layout',
                    style: (Theme.of(context).textTheme.titleLarge ??
                            TypographyTokens.titleLarge)
                        .copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Switch instantly. Your choice is saved on this device.',
                    style: TypographyTokens.bodySmall.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: SpacingTokens.md),
                  for (final option in kPlayerLayouts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: SpacingTokens.sm),
                      child: Material(
                        color: current == option.id
                            ? scheme.primaryContainer
                            : scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(20),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            Navigator.pop(sheetContext);
                            ThemeController.instance.setPlayerLayout(option.id);
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(SpacingTokens.sm + 2),
                            child: Row(
                              children: [
                                _LayoutPreview(layoutId: option.id),
                                const SizedBox(width: SpacingTokens.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        option.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TypographyTokens.bodyMedium.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: current == option.id
                                              ? scheme.onPrimaryContainer
                                              : scheme.onSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        option.description,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TypographyTokens.labelSmall.copyWith(
                                          color: current == option.id
                                              ? scheme.onPrimaryContainer
                                                  .withValues(alpha: 0.82)
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: SpacingTokens.xs),
                                Icon(
                                  current == option.id
                                      ? Icons.check_circle_rounded
                                      : Icons.circle_outlined,
                                  color: current == option.id
                                      ? scheme.primary
                                      : scheme.outlineVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _showQueueSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          builder: (context, scrollController) {
            return Material(
              color: scheme.surface,
              clipBehavior: Clip.antiAlias,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(RadiusTokens.xl),
              ),
              child: Column(
                children: [
                  const SizedBox(height: SpacingTokens.sm),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Expanded(
                    child: ScaffoldMessenger(
                      child: Scaffold(
                        backgroundColor: Colors.transparent,
                        body: _buildQueueTab(scrollController: scrollController),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showMoreOptions() {
    final item = _player.currentMediaItem;
    if (item == null) return;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.add_to_queue_rounded),
                title: const Text('Add to queue'),
                onTap: () {
                  _player.addToQueue(item);
                  Navigator.pop(sheetContext);
                  _showToast('Added to queue');
                },
              ),
              ListTile(
                leading: const Icon(Icons.speed_rounded),
                title: Text(
                  'Playback speed (${_player.speed.toStringAsFixed(2)}x)',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showSpeedPicker();
                },
              ),
              ListTile(
                leading: const Icon(Icons.bedtime_outlined),
                title: Text(
                  _player.sleepAfter.value == null
                      ? 'Sleep timer'
                      : 'Sleep timer (${_fmtDur(_player.sleepAfter.value!)})',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showSleepTimerPicker();
                },
              ),
              ListTile(
                leading: const Icon(Icons.equalizer_rounded),
                title: const Text('Equalizer and normalization'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showAudioSettings();
                },
              ),
              if (_player.duration > Duration.zero) ...[
                ListTile(
                  leading: const Icon(Icons.first_page_rounded),
                  title: Text(tr(context, 'mobile-mark-loop-start')),
                  onTap: () {
                    if (identical(item, _player.currentMediaItem)) {
                      _player.segment.markStart(_player.position);
                    }
                    Navigator.pop(sheetContext);
                  },
                ),
                if (_player.segment.start != null)
                  ListTile(
                    leading: const Icon(Icons.last_page_rounded),
                    title: Text(tr(context, 'mobile-mark-loop-end')),
                    enabled: _player.segment
                        .canSetEnd(_player.position),
                    onTap: () {
                      if (identical(item, _player.currentMediaItem)) {
                        _player.segment.markEnd(_player.position);
                      }
                      Navigator.pop(sheetContext);
                    },
                  ),
                if (_player.segment.start != null)
                  ListTile(
                    leading: const Icon(Icons.clear_rounded),
                    title: Text(tr(context, 'mobile-clear-segment')),
                    onTap: () {
                      if (identical(item, _player.currentMediaItem)) {
                        _player.segment.clear();
                      }
                      Navigator.pop(sheetContext);
                    },
                  ),
              ],
              if (item.localFile == null)
                ListTile(
                  leading: const Icon(Icons.radio_rounded),
                  title: const Text('Start radio'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _startRadio(item);
                  },
                ),
              if (item.localFile == null)
                ListTile(
                  leading: const Icon(Icons.share_rounded),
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
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('Remove from queue'),
                onTap: () {
                  final index = _player.currentIndex;
                  Navigator.pop(sheetContext);
                  if (index >= 0 &&
                      identical(item, _player.currentMediaItem)) {
                    _player.removeAt(index);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSpeedPicker() async {
    final speeds = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    final selected = await showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text('Playback speed'),
              subtitle: Text('Applies to current playback and is saved.'),
            ),
            for (final speed in speeds)
              ListTile(
                title: Text('${speed.toStringAsFixed(speed == 1.0 ? 0 : 2)}x'),
                trailing: (_player.speed - speed).abs() < 0.01
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(ctx, speed),
              ),
          ],
        ),
      ),
    );
    if (selected != null) await _player.setSpeed(selected);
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
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text('Sleep timer'),
              subtitle: Text('Pauses playback with a short fade-out.'),
            ),
            for (final entry in options.entries)
              ListTile(
                title: Text(entry.key),
                onTap: () => Navigator.pop(ctx, entry.value ?? offSentinel),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    if (selected == offSentinel) {
      _player.setSleepTimer(null);
      _showToast('Sleep timer off');
    } else {
      _player.setSleepTimer(selected);
      _showToast('Sleep timer set');
    }
  }

  Future<void> _showAudioSettings() async {
    if (!_player.normalizationSupported &&
        !_player.equalizerSupported) {
      _showToast('Audio effects are not available on this device');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            SpacingTokens.lg,
            0,
            SpacingTokens.lg,
            SpacingTokens.lg,
          ),
          child: StatefulBuilder(
            builder: (ctx, setLocal) {
              return FutureBuilder<dynamic>(
                future: _player.equalizerSupported
                    ? _player.equalizerParameters
                    : Future<dynamic>.value(null),
                builder: (ctx, snap) {
                  final params = snap.data;
                  return SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Audio settings',
                          style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 8),
                        if (_player.normalizationSupported)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Loudness enhancement'),
                            subtitle: const Text(
                              'Uses Android LoudnessEnhancer on supported devices. Not track ReplayGain normalization.',
                            ),
                            value: _player.normalizationEnabled,
                            onChanged: (v) async {
                              await _player.setNormalizationEnabled(v);
                              setLocal(() {});
                            },
                          ),
                        if (_player.equalizerSupported) ...[
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Equalizer'),
                            subtitle: const Text('Adjust frequency bands.'),
                            value: _player.equalizerEnabled,
                            onChanged: (v) async {
                              await _player.setEqualizerEnabled(v);
                              setLocal(() {});
                            },
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final name in PlayerController.eqPresetNames)
                                ActionChip(
                                  label: Text(
                                    name[0].toUpperCase() + name.substring(1),
                                  ),
                                  onPressed: () async {
                                    await playerController
                                        .applyEqualizerPreset(name);
                                    setLocal(() {});
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (params == null)
                            const Text('Equalizer parameters unavailable on this device.')
                          else
                            ..._buildEqBands(ctx, params, setLocal),
                        ],
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _buildEqBands(
    BuildContext ctx,
    dynamic params,
    void Function(void Function()) setLocal,
  ) {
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
          return Row(
            children: [
              SizedBox(
                width: 52,
                child: Text('${freq}Hz', style: Theme.of(ctx).textTheme.labelSmall),
              ),
              Expanded(
                child: Slider(
                  min: min,
                  max: max,
                  value: gain.clamp(min, max),
                  label: '${gain.toStringAsFixed(1)} dB',
                  onChanged: _player.equalizerEnabled
                      ? (v) async {
                          await _player.setEqualizerBandGain(i, v);
                          setLocal(() {});
                        }
                      : null,
                ),
              ),
              SizedBox(
                width: 52,
                child: Text(
                  '${gain.toStringAsFixed(1)}dB',
                  style: Theme.of(ctx).textTheme.labelSmall,
                ),
              ),
            ],
          );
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
      await _player.playTrack(tracks.first, queueTracks: tracks);
    } catch (_) {
      _showToast('Could not start radio');
    }
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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

/// Decorative tonal circle used behind the Material Expressive card.
class _TonalBlob extends StatelessWidget {
  const _TonalBlob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}

/// Miniature non-interactive preview of a Now Playing layout for the picker.
class _LayoutPreview extends StatelessWidget {
  const _LayoutPreview({required this.layoutId});

  final String layoutId;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget box(double w, double h, {Color? color, double r = 3}) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: color ?? scheme.onSurfaceVariant.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(r),
          ),
        );
    final Widget art = switch (layoutId) {
      'minimal' => Align(
          alignment: Alignment.topLeft,
          child: box(12, 12, color: scheme.primary, r: 4),
        ),
      'compact' => Align(
          alignment: Alignment.topLeft,
          child: box(22, 22, color: scheme.primary, r: 4),
        ),
      'material' => Center(
          child: box(30, 30, color: scheme.primary, r: 10),
        ),
      'immersive' => Center(
          child: box(38, 38, color: scheme.onSurface, r: 8),
        ),
      _ => Center(
          child: box(34, 34, color: scheme.primary, r: 5),
        ),
    };
    return Container(
      width: 58,
      height: 58,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: art),
          Align(
            alignment: Alignment.bottomCenter,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                box(6, 3, color: scheme.onSurfaceVariant.withValues(alpha: 0.35)),
                const SizedBox(width: 2),
                box(8, 8, color: scheme.primary, r: 4),
                const SizedBox(width: 2),
                box(6, 3, color: scheme.onSurfaceVariant.withValues(alpha: 0.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
