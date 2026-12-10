/// Mini player widget at the bottom of the screen.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/theme_barrel.dart';
import '../audio/audio_handler.dart';
import 'now_playing_screen.dart';

/// Mini player widget at the bottom of the screen.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = playerControllerOrNull;
    if (controller == null) return const SizedBox.shrink();
    return StreamBuilder<PlayerState>(
      stream: controller.stream,
      builder: (context, snapshot) {
        final state = snapshot.data;
        if (state == null) return const SizedBox.shrink();

        final mediaItem = state.mediaItem;
        final playing = state.playing;

        // Hide when nothing to show.
        if (mediaItem == null && state.queue.isEmpty) {
          return const SizedBox.shrink();
        }

        return GestureDetector(
          onTap: () {
            if (state.mediaItem != null) {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
              );
            }
          },
          onVerticalDragEnd: (details) {
            if (details.primaryVelocity! < -300 && state.mediaItem != null) {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
              );
            }
          },
          child: Container(
            height: 72,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  width: 0.5,
                ),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SpacingTokens.md,
                  vertical: SpacingTokens.xs,
                ),
                child: Row(
                  children: [
                    _buildArtwork(context, mediaItem),
                    const SizedBox(width: SpacingTokens.md),
                    Expanded(
                      child: _buildTrackInfo(context, mediaItem),
                    ),
                    _buildControls(context, playing),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildArtwork(BuildContext context, MediaItem? mediaItem) {
    return SizedBox(
      width: 56,
      height: 56,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(RadiusTokens.sm),
        child: mediaItem?.artUri != null
            ? Image.network(
                mediaItem!.artUri.toString(),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _placeholderArtwork(context),
              )
            : _placeholderArtwork(context),
      ),
    );
  }

  Widget _placeholderArtwork(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Icon(
        Icons.music_note,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        size: 24,
      ),
    );
  }

  Widget _buildTrackInfo(BuildContext context, MediaItem? mediaItem) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          mediaItem?.title ?? 'Unknown',
          style: TypographyTokens.bodyMedium.copyWith(
            fontWeight: FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          mediaItem?.artist ?? 'Unknown Artist',
          style: TypographyTokens.labelSmall.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildControls(BuildContext context, bool playing) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.skip_previous, size: 28),
          onPressed: () => playerController.skipToPrevious(),
          tooltip: 'Previous',
        ),
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: Icon(
              playing ? Icons.pause : Icons.play_arrow,
              color: Theme.of(context).colorScheme.onPrimary,
              size: 24,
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
        IconButton(
          icon: const Icon(Icons.skip_next, size: 28),
          onPressed: () => playerController.skipToNext(),
          tooltip: 'Next',
        ),
      ],
    );
  }
}
