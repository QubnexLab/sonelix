/// API client wrapping the Rust engine FFI bridge.
///
/// Provides typed, async methods for all engine operations. Runs on a worker
/// isolate so slow network requests never block the UI thread.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../native/engine_client.dart';
import 'models.dart';

/// Result wrapper for API calls that can fail.
sealed class ApiResult<T> {
  const ApiResult();

  T? get data => switch (this) {
        Ok(value: final v) => v,
        _ => null,
      };

  String? get error => switch (this) {
        Err(error: final e) => e,
        _ => null,
      };

  bool get isOk => this is Ok<T>;
}

class Ok<T> extends ApiResult<T> {
  final T value;
  const Ok(this.value);
}

class Err<T> extends ApiResult<T> {
  @override
  final String error;
  const Err(this.error);
}

/// High-level API client for the ytm-rs engine.
class YtmApiClient {
  YtmApiClient._(this._engine);

  final EngineClient _engine;
  static YtmApiClient? _instance;

  /// Singleton instance.
  static YtmApiClient get instance {
    _instance ??= YtmApiClient._(EngineClient.start());
    return _instance!;
  }

  /// The underlying engine client (for waiting on readiness).
  EngineClient get engineClient => _engine;

  /// Initialize the engine with the app's data directory.
  Future<ApiResult<void>> init({
    required String dataDir,
    String? hl,
    String? gl,
    bool restricted = false,
  }) async {
    try {
      await _engine.invoke('init', {
        'dataDir': dataDir,
        'hl': ?hl,
        'gl': ?gl,
        'restricted': restricted,
      });
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Check if engine is initialized.
  Future<bool> isInitialized() async {
    try {
      final response = await _engine.invoke('isInitialized', {});
      return response['value'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Get the engine's data directory.
  Future<String?> dataDir() async {
    try {
      final response = await _engine.invoke('dataDir', {});
      return response['value'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Set locale (language and region).
  Future<ApiResult<void>> setLocale(String hl, String gl) async {
    try {
      await _engine.invoke('setLocale', {'hl': hl, 'gl': gl});
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Set restricted mode.
  Future<ApiResult<void>> setRestricted(bool on) async {
    try {
      await _engine.invoke('setRestricted', {'on': on});
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  // Account methods

  /// Check if signed in.
  Future<bool> isSignedIn() async {
    try {
      final response = await _engine.invoke('isSignedIn', {});
      return response['value'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Sign in with a YouTube cookie.
  Future<ApiResult<AccountDto>> signIn(String cookie) async {
    try {
      final response = await _engine.invoke('signIn', {'cookie': cookie});
      return Ok(AccountDto.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Restore session from stored cookie.
  Future<ApiResult<AccountDto>> restoreSession(String cookie) async {
    try {
      final response = await _engine.invoke('restoreSession', {'cookie': cookie});
      return Ok(AccountDto.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Sign out.
  Future<ApiResult<void>> signOut() async {
    try {
      await _engine.invoke('signOut', {});
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get current account info.
  Future<ApiResult<AccountDto?>> account() async {
    try {
      final response = await _engine.invoke('account', {});
      return Ok(AccountDto.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  // Browse methods

  /// Get home feed.
  Future<ApiResult<HomePage>> home({String? params, bool auth = false}) async {
    try {
      final response = await _engine.invoke('home', {
        'params': ?params,
        'auth': auth,
      });
      return Ok(HomePage.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get next page of home feed.
  Future<ApiResult<HomePage>> homeMore(String token, {bool auth = false}) async {
    try {
      final response = await _engine.invoke('homeMore', {
        'token': token,
        'auth': auth,
      });
      return Ok(HomePage.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get moods/genres index.
  Future<ApiResult<List<MoodGroupDto>>> moods({bool auth = false}) async {
    try {
      final response = await _engine.invoke('moods', {'auth': auth});
      final groups = (response['value'] as List?)
              ?.map((e) => MoodGroupDto.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [];
      return Ok(groups);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get a mood page.
  Future<ApiResult<MoodPage>> mood(String params, {bool auth = false}) async {
    try {
      final response = await _engine.invoke('mood', {
        'params': params,
        'auth': auth,
      });
      return Ok(MoodPage.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Search.
  Future<ApiResult<SearchResult>> search({
    required String query,
    required String filter,
    bool auth = false,
  }) async {
    try {
      final response = await _engine.invoke('search', {
        'query': query,
        'filter': filter,
        'auth': auth,
      });
      return Ok(SearchResult.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Next page of search results.
  Future<ApiResult<SearchResult>> searchMore(String token, {bool auth = false}) async {
    try {
      final response = await _engine.invoke('searchMore', {
        'token': token,
        'auth': auth,
      });
      return Ok(SearchResult.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Search suggestions.
  Future<ApiResult<SuggestionsResult>> suggestions(String input, {bool auth = false}) async {
    try {
      final response = await _engine.invoke('suggestions', {
        'input': input,
        'auth': auth,
      });
      return Ok(SuggestionsResult.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get album page.
  Future<ApiResult<CollectionPage>> album(String id) async {
    try {
      final response = await _engine.invoke('album', {'id': id});
      return Ok(CollectionPage.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get playlist page.
  Future<ApiResult<CollectionPage>> playlist(String id, {bool auth = false, int? limit}) async {
    try {
      final response = await _engine.invoke('playlist', {
        'id': id,
        'auth': auth,
        'limit': ?limit,
      });
      return Ok(CollectionPage.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get artist page.
  Future<ApiResult<ArtistPage>> artist(String id, {bool auth = false}) async {
    try {
      final response = await _engine.invoke('artist', {
        'id': id,
        'auth': auth,
      });
      return Ok(ArtistPage.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get song metadata.
  Future<ApiResult<Track?>> song(String videoId, {bool auth = false}) async {
    try {
      final response = await _engine.invoke('song', {
        'videoId': videoId,
        'auth': auth,
      });
      return Ok(Track.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get library.
  Future<ApiResult<LibraryDto>> library() async {
    try {
      final response = await _engine.invoke('library', {});
      return Ok(LibraryDto.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  // Playback methods

  /// Resolve a stream URL for playback.
  Future<ApiResult<StreamDto>> resolveStream(String videoId, {bool aac = false}) async {
    try {
      final response = await _engine.invoke('resolveStream', {
        'videoId': videoId,
        'aac': aac,
      });
      return Ok(StreamDto.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Warm up the JavaScript solver.
  Future<ApiResult<void>> warmSolver() async {
    try {
      await _engine.invoke('warmSolver', {});
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get plain lyrics.
  Future<ApiResult<String?>> lyrics(String videoId) async {
    try {
      final response = await _engine.invoke('lyrics', {'videoId': videoId});
      // Primitive payloads arrive wrapped as {'value': ...}.
      return Ok(response['value'] as String?);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get synced lyrics.
  Future<ApiResult<LyricsDto?>> syncedLyrics({
    required String videoId,
    required String title,
    required String artist,
    String? album,
    int? durationSecs,
  }) async {
    try {
      final response = await _engine.invoke('syncedLyrics', {
        'videoId': videoId,
        'title': title,
        'artist': artist,
        'album': ?album,
        'durationSecs': ?durationSecs,
      });
      return Ok(LyricsDto.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get radio/mix.
  Future<ApiResult<RadioDto>> radio({
    required String videoId,
    String? mix,
    bool auth = false,
    int limit = 50,
  }) async {
    try {
      final response = await _engine.invoke('radio', {
        'videoId': videoId,
        'mix': ?mix,
        'auth': auth,
        'limit': limit,
      });
      // The engine returns a bare list of tracks, which the bridge wraps.
      final value = response['value'];
      if (value is List) {
        return Ok(RadioDto.fromJson({'tracks': value}));
      }
      return Ok(RadioDto.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  // Account actions

  /// Set like/dislike.
  Future<ApiResult<void>> setLike(String videoId, bool like) async {
    try {
      await _engine.invoke('setLike', {'videoId': videoId, 'like': like});
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Save/unsave song.
  Future<ApiResult<void>> saveSong(String videoId, bool save) async {
    try {
      await _engine.invoke('saveSong', {'videoId': videoId, 'save': save});
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Save/unsave collection.
  Future<ApiResult<void>> saveCollection(String playlistId, bool save) async {
    try {
      await _engine.invoke('saveCollection', {'playlistId': playlistId, 'save': save});
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Subscribe/unsubscribe to channel.
  Future<ApiResult<void>> setSubscribed(String channelId, bool on) async {
    try {
      await _engine.invoke('setSubscribed', {'channelId': channelId, 'on': on});
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Create playlist.
  Future<ApiResult<String>> createPlaylist(String title, {String? videoId}) async {
    try {
      final response = await _engine.invoke('createPlaylist', {
        'title': title,
        'videoId': ?videoId,
      });
      return Ok(response['value'] as String);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Add tracks to playlist.
  Future<ApiResult<bool>> addToPlaylist({
    required String playlistId,
    required List<String> videoIds,
    bool skipDuplicates = true,
  }) async {
    try {
      final response = await _engine.invoke('addToPlaylist', {
        'playlistId': playlistId,
        'videoIds': videoIds,
        'skipDuplicates': skipDuplicates,
      });
      return Ok(response['value'] == true);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Delete playlist.
  Future<ApiResult<void>> deletePlaylist(String playlistId) async {
    try {
      await _engine.invoke('deletePlaylist', {'playlistId': playlistId});
      return const Ok(null);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Get more playlist items.
  Future<ApiResult<CollectionPage>> playlistMore(String token, {bool auth = false}) async {
    try {
      final response = await _engine.invoke('playlistMore', {
        'token': token,
        'auth': auth,
      });
      return Ok(CollectionPage.fromJson(response));
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }

  /// Ping the engine (health check).
  Future<ApiResult<Map<String, dynamic>>> ping() async {
    try {
      final response = await _engine.invoke('ping', {});
      return Ok(response);
    } on EngineException catch (e) {
      return Err(e.message);
    }
  }
}

/// Mixin for controllers that load data with loading/error states.
mixin LoadingController<T> on ChangeNotifier {
  T? _data;
  String? _error;
  bool _loading = false;

  T? get data => _data;
  String? get error => _error;
  bool get loading => _loading;

  bool get hasData => _data != null;
  bool get hasError => _error != null;

  void setLoading(bool value) {
    _loading = value;
    notifyListeners();
  }

  void setData(T value) {
    _data = value;
    _error = null;
    _loading = false;
    notifyListeners();
  }

  void setError(String message) {
    _error = message;
    _data = null;
    _loading = false;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// Execute an async operation with loading/error handling.
  Future<void> runAsync(Future<T> Function() operation) async {
    setLoading(true);
    try {
      final result = await operation();
      setData(result);
    } catch (e) {
      setError(e.toString());
    }
  }
}
