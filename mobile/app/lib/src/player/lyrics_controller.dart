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
  final _recent = <String, LyricsDto>{};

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
      final cached = _recent.remove(item.id);
      if (cached != null) {
        _recent[item.id] = cached;
        _future = Future.value(cached);
      } else {
        _future = item.localFile == null ? _load(item) : Future.value(null);
      }
    }
    return _future!;
  }

  Future<LyricsDto?> _load(MediaItem item) async {
    final result = await _fetcher(item).timeout(const Duration(seconds: 15));
    final lyrics = result.data;
    if (lyrics != null) {
      _recent[item.id] = lyrics;
      if (_recent.length > 32) _recent.remove(_recent.keys.first);
    }
    return lyrics;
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
