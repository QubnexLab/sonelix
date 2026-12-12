import 'dart:convert';

import 'media_item.dart';

/// Persist metadata, not resolved URLs, request headers, or provider credentials.
class QueueCheckpoint {
  const QueueCheckpoint(this.items, this.index, this.position);

  final List<MediaItem> items;
  final int index;
  final Duration position;

  String encode() => jsonEncode({
    'version': 1,
    'index': index,
    'positionMs': position.inMilliseconds,
    'items': [
      for (final item in items) {
        'id': item.id,
        'title': item.title,
        'artist': item.artist,
        'album': item.album,
        'durationMs': item.duration?.inMilliseconds,
        'art': item.artUri?.toString(),
        'local': item.localFile != null,
        for (final key in ['videoId', 'artistId', 'albumId'])
          if (item.extras[key] is String) key: item.extras[key],
      },
    ],
  });

  static QueueCheckpoint? decode(String? raw) {
    if (raw == null) return null;
    try {
      final value = jsonDecode(raw);
      if (value is! Map || value['version'] != 1) return null;
      final items = <MediaItem>[];
      for (final record in value['items'] as List) {
        final id = record['id'] as String;
        final local = record['local'] == true ? Uri.parse(id) : null;
        if (local != null && local.scheme != 'file' && local.scheme != 'content') return null;
        items.add(MediaItem(
          id: id, title: record['title'] as String,
          artist: record['artist'] as String?, album: record['album'] as String?,
          duration: record['durationMs'] == null ? null : Duration(milliseconds: record['durationMs'] as int),
          artUri: record['art'] == null ? null : Uri.tryParse(record['art'] as String),
          localFile: local,
          extras: {
            for (final key in ['videoId', 'artistId', 'albumId'])
              if (record[key] is String) key: record[key],
          },
        ));
      }
      final index = value['index'] as int;
      final ms = value['positionMs'] as int;
      if (index < 0 || index >= items.length || ms < 0) return null;
      return QueueCheckpoint(items, index, Duration(milliseconds: ms));
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    } on NoSuchMethodError {
      return null;
    }
  }
}
