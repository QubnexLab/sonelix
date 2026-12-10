/// A playable item shown in the UI and managed by the player queue.
library;

import '../data/models.dart';

class MediaItem {
  final String id;
  final String title;
  final String? artist;
  final String? album;
  final Duration? duration;
  final Uri? artUri;
  final Map<String, dynamic> extras;

  const MediaItem({
    required this.id,
    required this.title,
    this.artist,
    this.album,
    this.duration,
    this.artUri,
    this.extras = const {},
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MediaItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  /// Build a MediaItem from a Track model.
  factory MediaItem.fromTrack(Track track) {
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artistLine,
      album: track.album?.name,
      duration: track.duration != null ? Duration(seconds: track.duration!) : null,
      artUri: track.thumbnailUrl != null ? Uri.parse(track.thumbnailUrl!) : null,
      extras: {
        'videoId': track.id,
        'albumId': track.album?.id,
        'artistId': track.firstArtistId,
      },
    );
  }
}
