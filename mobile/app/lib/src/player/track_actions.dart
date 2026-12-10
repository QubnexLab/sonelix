/// Long-press actions shared by every track list: queue editing, radio, share.
library;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../audio/audio_handler.dart';
import '../data/data_barrel.dart';

void showTrackActions(BuildContext context, Track track) {
  final item = MediaItem.fromTrack(track);
  showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.play_arrow),
            title: const Text('Play next'),
            onTap: () {
              playerController.playNext(item);
              Navigator.pop(sheetContext);
              _toast(context, 'Will play next');
            },
          ),
          ListTile(
            leading: const Icon(Icons.add_to_queue),
            title: const Text('Add to queue'),
            onTap: () {
              playerController.addToQueue(item);
              Navigator.pop(sheetContext);
              _toast(context, 'Added to queue');
            },
          ),
          ListTile(
            leading: const Icon(Icons.radio),
            title: const Text('Start radio'),
            onTap: () {
              Navigator.pop(sheetContext);
              _startRadio(context, track);
            },
          ),
          ListTile(
            leading: const Icon(Icons.share),
            title: const Text('Share'),
            onTap: () {
              Navigator.pop(sheetContext);
              SharePlus.instance.share(ShareParams(
                text: 'https://music.youtube.com/watch?v=${track.id}',
                subject: track.title,
              ));
            },
          ),
        ],
      ),
    ),
  );
}

Future<void> _startRadio(BuildContext context, Track track) async {
  try {
    final result = await YtmApiClient.instance.radio(
      videoId: track.id,
      auth: AuthController.instance.signedIn,
    );
    if (!context.mounted) return;
    final tracks = result.data?.tracks ?? [];
    if (tracks.isEmpty) {
      _toast(context, result.error ?? 'No radio tracks available');
      return;
    }
    await playerController.playTrack(tracks.first, queueTracks: tracks);
  } catch (_) {
    if (context.mounted) _toast(context, 'Could not start radio');
  }
}

void _toast(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));
}
