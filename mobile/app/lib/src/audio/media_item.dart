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
  final Uri? localFile;
  final Map<String, dynamic> extras;

  const MediaItem({
    required this.id,
    required this.title,
    this.artist,
    this.album,
    this.duration,
    this.artUri,
    this.localFile,
    this.extras = const {},
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MediaItem && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  /// Each insertion gets its own identity even when callers reuse a song.
  MediaItem queueOccurrence() => MediaItem(id: id, title: title,
      artist: artist, album: album, duration: duration, artUri: artUri,
      localFile: localFile, extras: extras);

  factory MediaItem.fromLocalFile(String path, String name) {
    final uri = Uri.file(path);
    return MediaItem(id: uri.toString(), title: name, localFile: uri);
  }

  factory MediaItem.fromDocument(String id, String name) {
    final uri = Uri.parse(id);
    if (uri.scheme != 'content' || uri.authority.isEmpty) {
      throw const FormatException('Expected an Android document URI');
    }
    return MediaItem(id: id, title: name, localFile: uri);
  }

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
