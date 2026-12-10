/// Simple audio playback controller using just_audio directly.
///
/// This is a simpler alternative to audio_service that works reliably.
/// AudioService can be added later for background playback/notifications.
library;

import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart' as audio_service;
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart' as ja;

import '../data/api_client.dart';
import '../data/models.dart';
import 'media_item.dart';
import 'queue_state.dart';

export 'media_item.dart';

// ---------------------------------------------------------------------------
// Player state snapshot sent through the stream.
// ---------------------------------------------------------------------------

class PlayerState {
  final MediaItem? mediaItem;
  final bool playing;
  final Duration position;
  final Duration duration;
  final Duration bufferedPosition;
  final List<MediaItem> queue;
  final int currentIndex;
  final bool shuffle;
  final ja.LoopMode loopMode;

  const PlayerState({
    this.mediaItem,
    this.playing = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.queue = const [],
    this.currentIndex = -1,
    this.shuffle = false,
    this.loopMode = ja.LoopMode.off,
  });

  PlayerState copyWith({
    MediaItem? mediaItem,
    bool? playing,
    Duration? position,
    Duration? duration,
    Duration? bufferedPosition,
    List<MediaItem>? queue,
    int? currentIndex,
    bool? shuffle,
    ja.LoopMode? loopMode,
  }) {
    return PlayerState(
      mediaItem: mediaItem ?? this.mediaItem,
      playing: playing ?? this.playing,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      shuffle: shuffle ?? this.shuffle,
      loopMode: loopMode ?? this.loopMode,
    );
  }
}

// ---------------------------------------------------------------------------
// Global instance & initialiser.
// ---------------------------------------------------------------------------

PlayerController? _playerControllerInstance;

late PlayerController playerController;

/// The shared player once [initPlayerController] has finished, else null.
PlayerController? get playerControllerOrNull => _playerControllerInstance;

Future<void> initPlayerController() async {
  if (_playerControllerInstance != null) return; // already initialized
  final ctrl = PlayerController();
  // AudioService keeps the player and its media session alive in the same
  // Flutter engine (MainActivity extends AudioServiceActivity), so the OS can
  // show lock-screen/notification/Bluetooth controls without starting the app
  // a second time.
  await audio_service.AudioService.init(
    builder: () => PlayerAudioHandler(ctrl),
    config: const audio_service.AudioServiceConfig(
      androidNotificationChannelId: 'dev.ytmrs.ytm_mobile.playback',
      androidNotificationChannelName: 'Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  await ctrl.init();
  _playerControllerInstance = ctrl;
  playerController = ctrl;
}

/// Bridges the player to Android's media session.
///
/// Notification, lock-screen and Bluetooth buttons call these overrides, which
/// forward to the same queue logic the in-app controls use.
class PlayerAudioHandler extends audio_service.BaseAudioHandler {
  PlayerAudioHandler(this._controller) {
    // The player lives for the whole app; closing its stream also ends this
    // subscription, so no separate cancel is needed.
    _controller.stream.listen(_publish);
  }

  final PlayerController _controller;
  String? _publishedMediaId;
  Duration? _publishedDuration;
  String _publishedQueueIds = '';

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> stop() async {
    await _controller.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _controller.seek(position);

  @override
  Future<void> skipToNext() => _controller.skipToNext();

  @override
  Future<void> skipToPrevious() => _controller.skipToPrevious();

  void _publish(PlayerState state) {
    final item = state.mediaItem;

    playbackState.add(audio_service.PlaybackState(
      controls: [
        audio_service.MediaControl.skipToPrevious,
        state.playing ? audio_service.MediaControl.pause : audio_service.MediaControl.play,
        audio_service.MediaControl.skipToNext,
      ],
      systemActions: const {audio_service.MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: _processingState(),
      playing: state.playing,
      updatePosition: state.position,
      bufferedPosition: state.bufferedPosition,
      repeatMode: switch (state.loopMode) {
        ja.LoopMode.off => audio_service.AudioServiceRepeatMode.none,
        ja.LoopMode.all => audio_service.AudioServiceRepeatMode.all,
        ja.LoopMode.one => audio_service.AudioServiceRepeatMode.one,
      },
      shuffleMode: state.shuffle
          ? audio_service.AudioServiceShuffleMode.all
          : audio_service.AudioServiceShuffleMode.none,
      queueIndex: state.currentIndex >= 0 ? state.currentIndex : null,
    ));

    if (item != null) {
      final duration =
          state.duration > Duration.zero ? state.duration : item.duration;
      if (item.id != _publishedMediaId || duration != _publishedDuration) {
        _publishedMediaId = item.id;
        _publishedDuration = duration;
        mediaItem.add(audio_service.MediaItem(
          id: item.id,
          title: item.title,
          artist: item.artist,
          album: item.album,
          duration: duration,
          artUri: item.artUri,
          extras: {
            for (final entry in item.extras.entries)
              if (entry.value != null) entry.key: '${entry.value}',
          },
        ));
      }
    }

    final queueIds = state.queue.map((i) => i.id).join(',');
    if (queueIds != _publishedQueueIds) {
      _publishedQueueIds = queueIds;
      queue.add(state.queue
          .map((i) => audio_service.MediaItem(
                id: i.id,
                title: i.title,
                artist: i.artist,
                album: i.album,
                duration: i.duration,
                artUri: i.artUri,
              ))
          .toList());
    }
  }

  audio_service.AudioProcessingState _processingState() {
    final playerState = _controller.processingState;
    return switch (playerState) {
      ja.ProcessingState.idle => audio_service.AudioProcessingState.idle,
      ja.ProcessingState.loading => audio_service.AudioProcessingState.loading,
      ja.ProcessingState.buffering =>
        audio_service.AudioProcessingState.buffering,
      ja.ProcessingState.ready => audio_service.AudioProcessingState.ready,
      ja.ProcessingState.completed =>
        audio_service.AudioProcessingState.completed,
    };
  }
}

// ---------------------------------------------------------------------------
// Player controller.
// ---------------------------------------------------------------------------

class PlayerController extends ChangeNotifier {
  final ja.AudioPlayer _player = ja.AudioPlayer();
  final QueueState _queueState = QueueState();

  List<MediaItem> get _queue => _queueState.items;
  int get _currentIndex => _queueState.currentIndex;
  set _currentIndex(int value) => _queueState.currentIndex = value;

  bool _shuffle = false;
  Duration? _streamDuration;
  final List<int> _shuffleHistory = [];

  final _stateController = StreamController<PlayerState>.broadcast();
  StreamSubscription<ja.ProcessingState>? _processingSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration?>? _durationSubscription;
  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<void>? _noisySubscription;

  /// Stream of player state changes.
  Stream<PlayerState> get stream => _stateController.stream;

  // ---- State getters -------------------------------------------------------

  MediaItem? get currentMediaItem =>
      _currentIndex >= 0 && _currentIndex < _queue.length
          ? _queue[_currentIndex]
          : null;

  bool get playing => _player.playing;
  Duration get position => _player.position;
  Duration get duration =>
      _streamDuration ?? currentMediaItem?.duration ?? Duration.zero;
  Duration get bufferedPosition => _player.bufferedPosition;
  List<MediaItem> get queue => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;
  bool get shuffle => _shuffle;
  ja.LoopMode get loopMode => _player.loopMode;
  ja.ProcessingState get processingState => _player.processingState;

  // ---- Init ----------------------------------------------------------------

  Future<void> init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    // Unplugging headphones should pause, as every music player does.
    _noisySubscription = session.becomingNoisyEventStream.listen((_) {
      unawaited(_player.pause());
    });
    _processingSubscription =
        _player.processingStateStream.listen(_onProcessingState);
    _positionSubscription = _player.positionStream.listen((_) => _emitState());
    // Some tracks have no metadata duration; the stream knows the real one.
    _durationSubscription = _player.durationStream.listen((value) {
      if (value != null && value != _streamDuration) {
        _streamDuration = value;
        _emitState();
      }
    });
    _playingSubscription = _player.playingStream.listen((_) => _emitState());
    _emitState();
  }

  // ---- Internal helpers ----------------------------------------------------

  void _emitState() {
    _stateController.add(PlayerState(
      mediaItem: currentMediaItem,
      playing: playing,
      position: position,
      duration: duration,
      bufferedPosition: bufferedPosition,
      queue: queue,
      currentIndex: currentIndex,
      shuffle: shuffle,
      loopMode: loopMode,
    ));
    notifyListeners();
  }

  void _onProcessingState(ja.ProcessingState state) {
    if (state == ja.ProcessingState.completed) {
      _onTrackCompleted();
    }
    _emitState();
  }

  void _onTrackCompleted() {
    final loopMode = _player.loopMode;
    if (loopMode == ja.LoopMode.one) {
      unawaited(_player.seek(Duration.zero));
      unawaited(_player.play());
    } else if (_hasNext()) {
      skipToNext();
    } else if (loopMode == ja.LoopMode.all && _queue.isNotEmpty) {
      _currentIndex = 0;
      _playCurrent();
    } else {
      stop();
    }
  }

  bool _hasNext() {
    if (_shuffle) return _queue.length > 1;
    return _currentIndex + 1 < _queue.length;
  }

  int _pickShuffleIndex() {
    if (_queue.length <= 1) return 0;
    // Simple pseudo-random from current timestamp.
    final r = DateTime.now().microsecondsSinceEpoch & 0x7FFF;
    int idx = r % (_queue.length - 1);
    if (idx >= _currentIndex) idx++;
    return idx;
  }

  // ---- Audio-source helpers ------------------------------------------------

  /// Resolve a stream URL for [item] and set it as the active source.
  Future<void> _setSource(MediaItem item) async {
    final file = item.localFile;
    if (file != null) {
      _streamDuration = null;
      await _player.setAudioSource(ja.AudioSource.uri(file, tag: item));
      return;
    }
    final videoId = item.extras['videoId'] as String?;
    if (videoId == null) throw Exception('No videoId for ${item.id}');

    final api = YtmApiClient.instance;
    final result = await api.resolveStream(videoId, aac: Platform.isIOS);
    if (result is! Ok) throw Exception('Stream resolve failed: ${result.error}');

    final stream = result.data!;
    if (kDebugMode) {
      debugPrint(
        'Player: resolved $videoId '
        '(${stream.opus ? 'opus' : 'aac'}, ${stream.size} bytes, '
        '${stream.durationMs} ms)',
      );
    }
    _streamDuration = stream.durationMs > 0
        ? Duration(milliseconds: stream.durationMs)
        : null;
    await _player.setAudioSource(
      ja.ProgressiveAudioSource(
        Uri.parse(stream.url),
        headers: {'User-Agent': stream.userAgent},
        tag: item,
      ),
    );
  }

  /// Play whatever item is at [_currentIndex].
  Future<void> _playCurrent() async {
    if (_currentIndex < 0 || _currentIndex >= _queue.length) return;
    await _setSource(_queue[_currentIndex]);
    // just_audio's play() completes when playback pauses/stops/completes,
    // so do not await it; the state streams keep the UI updated.
    unawaited(_player.play());
    _emitState();
  }

  // ---- Queue management ----------------------------------------------------

  Future<void> updateQueue(List<MediaItem> newQueue) async {
    _shuffleHistory.clear();
    _queueState.setAll(newQueue, 0);
    if (_queue.isNotEmpty) {
      await _playCurrent();
    } else {
      await _player.stop();
      _emitState();
    }
  }

  /// Append [item] to the end of the queue without interrupting playback.
  void addToQueue(MediaItem item) {
    _queueState.add(item);
    _emitState();
  }

  /// Insert [item] directly after the current track.
  void playNext(MediaItem item) {
    _queueState.playNext(item);
    _emitState();
  }

  /// Remove the item at [index]. Removing the current track moves to the next
  /// one, or stops when nothing is left.
  Future<void> removeAt(int index) async {
    final removal = _queueState.removeAt(index);
    if (removal == null) return;
    if (removal.nowEmpty) {
      _streamDuration = null;
      await _player.stop();
      _emitState();
      return;
    }
    if (removal.wasCurrent) {
      await _playCurrent();
    } else {
      _emitState();
    }
  }

  /// Move an item to a new position, keeping the current track selected.
  void move(int from, int to) {
    _queueState.move(from, to);
    _emitState();
  }

  /// Stop playback and clear the queue.
  Future<void> clearQueue() async {
    _shuffleHistory.clear();
    _queueState.clear();
    _streamDuration = null;
    await _player.stop();
    _emitState();
  }

  // ---- Playback controls ---------------------------------------------------

  Future<void> play() async {
    // play() completes only when playback pauses/stops/completes.
    unawaited(_player.play());
    _emitState();
  }

  Future<void> pause() async {
    await _player.pause();
    _emitState();
  }

  Future<void> stop() async {
    await _player.stop();
    _emitState();
  }

  Future<void> seek(Duration pos) async {
    await _player.seek(pos);
    _emitState();
  }

  Future<void> skipToNext() async {
    if (_shuffle && _queue.length > 1) {
      if (_currentIndex >= 0) _shuffleHistory.add(_currentIndex);
      _currentIndex = _pickShuffleIndex();
    } else if (_currentIndex + 1 < _queue.length) {
      _currentIndex++;
    } else if (_player.loopMode == ja.LoopMode.all && _queue.isNotEmpty) {
      _currentIndex = 0;
    } else {
      return;
    }
    await _playCurrent();
  }

  Future<void> skipToPrevious() async {
    if (_shuffle && _queue.length > 1) {
      // Previous walks back through what shuffle actually played.
      if (_shuffleHistory.isNotEmpty) {
        _currentIndex = _shuffleHistory.removeLast();
      } else {
        _currentIndex = _pickShuffleIndex();
      }
    } else if (_currentIndex > 0) {
      _currentIndex--;
    } else if (_player.loopMode == ja.LoopMode.all && _queue.isNotEmpty) {
      _currentIndex = _queue.length - 1;
    } else {
      return;
    }
    await _playCurrent();
  }

  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _shuffleHistory.clear();
    _currentIndex = index;
    await _playCurrent();
  }

  // ---- Play a track (or list) directly -------------------------------------

  /// Play a [Track] (optionally queuing [queueTracks] around it).
  Future<void> playTrack(Track track, {List<Track>? queueTracks, int startIndex = 0}) async {
    final tracks = queueTracks ?? [track];
    _shuffleHistory.clear();
    _queueState.setAll(
      tracks.map(MediaItem.fromTrack).toList(),
      startIndex,
    );
    await _playCurrent();
  }

  // ---- Repeat & shuffle ----------------------------------------------------

  void setLoopMode(ja.LoopMode mode) {
    unawaited(_player.setLoopMode(mode));
    _emitState();
  }

  void setShuffle(bool enabled) {
    _shuffle = enabled;
    if (!enabled) _shuffleHistory.clear();
    _emitState();
  }

  // ---- Cleanup -------------------------------------------------------------

  @override
  void dispose() {
    _processingSubscription?.cancel();
    _positionSubscription?.cancel();
    _durationSubscription?.cancel();
    _playingSubscription?.cancel();
    _noisySubscription?.cancel();
    _player.dispose();
    _stateController.close();
    super.dispose();
  }
}
