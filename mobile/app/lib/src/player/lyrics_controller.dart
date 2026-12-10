/// Lyrics loading and synchronized-line tracking for Now Playing.
///
/// Fetching is cached per track: the player emits a new state on every
/// position tick, so creating the request in `build` would otherwise fire a
/// network call several times a second.
library;

import '../audio/audio_handler.dart';
import '../data/data_barrel.dart';

class LyricsController {
  LyricsController({
    Future<ApiResult<LyricsDto?>> Function(MediaItem item)? fetcher,
  }) : _fetcher = fetcher ?? _defaultFetch;

  final Future<ApiResult<LyricsDto?>> Function(MediaItem item) _fetcher;

  String? _trackId;
  Future<LyricsDto?>? _future;

  static Future<ApiResult<LyricsDto?>> _defaultFetch(MediaItem item) {
    // LRCLib synced lyrics first, then LRCLib plain text, then YouTube Music.
    return YtmApiClient.instance.syncedLyrics(
      videoId: item.extras['videoId'] as String? ?? item.id,
      title: item.title,
      artist: item.artist ?? '',
      album: item.album,
      durationSecs: item.duration?.inSeconds,
    );
  }

  /// The lyrics for [item], requested at most once per track.
  Future<LyricsDto?> forTrack(MediaItem item) {
    if (_future == null || _trackId != item.id) {
      _trackId = item.id;
      _future = item.localFile == null
          ? _fetcher(item).then((result) => result.data)
          : Future<LyricsDto?>.value(null);
    }
    return _future!;
  }

  /// The line being sung at [position], or -1 before the first line and for
  /// unsynced lyrics.
  static int activeLine(LyricsDto lyrics, Duration position) {
    if (!lyrics.synced || lyrics.lines.isEmpty) return -1;
    final ms = position.inMilliseconds;
    var index = -1;
    for (var i = 0; i < lyrics.lines.length; i++) {
      if (lyrics.lines[i].startMs <= ms) {
        index = i;
      } else {
        break;
      }
    }
    return index;
  }
}
