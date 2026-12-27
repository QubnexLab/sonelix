/// Mini player widget at the bottom of the screen.
library;

import 'package:material_ui/material_ui.dart';

import '../audio/audio_handler.dart';
import '../localization/labels.dart';
import '../theme/glass.dart';
import '../theme/theme_barrel.dart';
import '../widgets/widgets_barrel.dart';
import 'now_playing_screen.dart';

Route<void> _nowPlayingRoute(BuildContext context) {
  final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  return PageRouteBuilder<void>(
    transitionDuration: reduce ? Duration.zero : const Duration(milliseconds: 320),
    reverseTransitionDuration:
        reduce ? Duration.zero : const Duration(milliseconds: 240),
    pageBuilder: (_, _, _) => const NowPlayingScreen(),
    transitionsBuilder: (_, animation, _, child) {
      if (reduce) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Mini player widget at the bottom of the screen.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.controller, this.onOpen});

  /// Optional injectable controller so tests can drive the real widget.
  final NowPlayingController? controller;

  /// Optional test seam for the Now Playing navigation.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller ?? playerControllerOrNull;
    if (controller == null) return const SizedBox.shrink();
    return StreamBuilder<PlayerState>(
      stream: controller.stream,
      initialData: controller.currentState,
      builder: (context, snapshot) {
        final state = snapshot.data;
        if (state == null) return const SizedBox.shrink();

        final mediaItem = state.mediaItem;
        final playing = state.playing;

        // Hide when nothing to show.
        if (mediaItem == null && state.queue.isEmpty) {
          return const SizedBox.shrink();
        }

        final scheme = Theme.of(context).colorScheme;
        void openNowPlaying() {
          if (state.mediaItem == null) return;
          final open = onOpen;
          if (open != null) {
            open();
          } else {
            Navigator.of(context).push(_nowPlayingRoute(context));
          }
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            SpacingTokens.md,
            SpacingTokens.xs,
            SpacingTokens.md,
            SpacingTokens.xs,
          ),
          child: GlassSurface(
            radius: 22,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    SpacingTokens.md,
                    SpacingTokens.sm,
                    SpacingTokens.xs,
                    SpacingTokens.sm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          button: true,
                          excludeFromSemantics: true,
                          label: mediaItem?.title == null
                              ? tr(context, 'mobile-mini-player-open')
                              : '${tr(context, 'mobile-mini-player-open')}: ${mediaItem!.title}',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: openNowPlaying,
                            onVerticalDragEnd: (details) {
                              if ((details.primaryVelocity ?? 0) < -300) {
                                openNowPlaying();
                              }
                            },
                            child: Row(
                              children: [
                                Hero(
                                  tag: 'artwork-${mediaItem?.id}',
                                  child: SizedBox.square(
                                    dimension: 52,
                                    child: SoneliArtwork(
                                      url: mediaItem?.artUri?.toString(),
                                      radius: ArtworkTokens.tile,
                                      cacheWidth: 160,
                                      semanticLabel: mediaItem?.title,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: SpacingTokens.md),
                                Expanded(
                                    child: _buildTrackInfo(context, mediaItem),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      _buildControls(context, controller, playing),
                    ],
                  ),
                ),
                if (state.duration.inMilliseconds > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      SpacingTokens.md,
                      0,
                      SpacingTokens.md,
                      SpacingTokens.sm,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(RadiusTokens.full),
                      child: LinearProgressIndicator(
                        minHeight: 3,
                        backgroundColor: scheme.surfaceContainerHighest,
                        value: (state.position.inMilliseconds /
                                state.duration.inMilliseconds)
                            .clamp(0.0, 1.0),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTrackInfo(BuildContext context, MediaItem? mediaItem) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          mediaItem?.title ?? 'Unknown',
          style: TypographyTokens.bodyMedium.copyWith(
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        if (mediaItem?.artist?.isNotEmpty == true)
          Text(
            mediaItem!.artist!,
            style: TypographyTokens.labelSmall.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }

  Widget _buildControls(
    BuildContext context,
    NowPlayingController controller,
    bool playing,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: DurationTokens.fast,
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: animation,
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: IconButton(
            key: ValueKey(playing),
            icon: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 32,
            ),
            onPressed: () {
              if (playing) {
                controller.pause();
              } else {
                controller.play();
              }
            },
            tooltip: playing ? 'Pause' : 'Play',
          ),
        ),
        IconButton(
          icon: const Icon(Icons.skip_next_rounded, size: 28),
          onPressed: controller.skipToNext,
          tooltip: 'Next',
        ),
      ],
    );
  }
}
