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
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../data/listening_history.dart';
import 'media_item.dart';
import 'queue_state.dart';
import 'queue_checkpoint.dart';
import 'loop_segment.dart';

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
      androidNotificationChannelName: 'Sonelix',
      androidNotificationIcon: 'drawable/ic_notification',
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
  Future<void> play() => _controller.play(origin: 'media_session');

  @override
  Future<void> pause() => _controller.pause(origin: 'media_session');

  @override
  Future<void> stop() async {
    await _controller.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _controller.seek(position);

  @override
  Future<void> setSpeed(double speed) => _controller.setSpeed(speed);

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
      speed: _controller.speed,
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

/// Playback surface consumed by the fullscreen Now Playing screen.
///
/// [PlayerController] implements this over `just_audio`; widget tests inject
/// deterministic fakes so every player layout can be exercised without a
/// platform audio plugin.
abstract class NowPlayingController {
  Stream<PlayerState> get stream;
  PlayerState get currentState;
  MediaItem? get currentMediaItem;
  Duration get position;
  Duration get duration;
  int get currentIndex;
  double get speed;
  ValueNotifier<Duration?> get sleepAfter;
  LoopSegment get segment;
  bool get normalizationSupported;
  bool get equalizerSupported;
  bool get normalizationEnabled;
  bool get equalizerEnabled;
  Future<dynamic> get equalizerParameters;

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration pos);
  Future<void> skipToNext();
  Future<void> skipToPrevious();
  void setShuffle(bool enabled);
  void setLoopMode(ja.LoopMode mode);
  void addToQueue(MediaItem item);
  Future<void> removeAt(int index);
  void restoreQueueItem(int index, MediaItem item);
  void move(int from, int to);
  Future<void> clearQueue();
  Future<void> skipToQueueItem(int index);
  Future<void> setSpeed(double value);
  void setSleepTimer(Duration? delay);
  Future<void> setNormalizationEnabled(bool enabled);
  Future<void> setEqualizerEnabled(bool enabled);
  Future<void> applyEqualizerPreset(String name);
  Future<void> setEqualizerBandGain(int index, double gainDb);
  Future<void> playTrack(
    Track track, {
    List<Track>? queueTracks,
    int startIndex = 0,
  });
}

class PlayerController extends ChangeNotifier implements NowPlayingController {
  PlayerController() : _player = _buildPlayer();

  static ja.AudioPlayer _buildPlayer() {
    if (Platform.isAndroid) {
      return ja.AudioPlayer(
        audioPipeline: ja.AudioPipeline(
          androidAudioEffects: [
            _androidLoudnessEnhancer,
            _androidEqualizer,
          ],
        ),
      );
    }
    return ja.AudioPlayer();
  }

  static final ja.AndroidLoudnessEnhancer _androidLoudnessEnhancer = ja.AndroidLoudnessEnhancer();
  static final ja.AndroidEqualizer _androidEqualizer = ja.AndroidEqualizer();

  final ja.AudioPlayer _player;
  final QueueState _queueState = QueueState();
  @override
  final segment = LoopSegment();
  bool _seekingToLoopStart = false;

  List<MediaItem> get _queue => _queueState.items;
  int get _currentIndex => _queueState.currentIndex;
  set _currentIndex(int value) => _queueState.currentIndex = value;

  bool _shuffle = false;
  int _sourceRevision = 0;
  bool _loadingSource = false;
  bool _sourceFailed = false;
  SharedPreferences? _preferences;
  Duration? _resumePosition;
  Timer? _checkpointTimer;
  Future<void> _lastSave = Future.value();
  static const _checkpointKey = 'playback_queue_v1';
  static const _speedKey = 'audio_speed_v1';
  static const _normalizationKey = 'audio_normalization_v1';
  static const _eqEnabledKey = 'audio_eq_enabled_v1';
  static const _eqPresetKey = 'audio_eq_preset_v1';
  static const _eqBandPrefix = 'audio_eq_band_';

  @override
  bool get normalizationSupported => Platform.isAndroid;
  @override
  bool get equalizerSupported => Platform.isAndroid;
  @override
  bool get normalizationEnabled => _androidLoudnessEnhancer.enabled;
  @override
  bool get equalizerEnabled => _androidEqualizer.enabled;
  ja.AndroidEqualizer get androidEqualizer => _androidEqualizer;
  @override
  Future<dynamic> get equalizerParameters => _androidEqualizer.parameters;

  void _saveQueue() {
    final preferences = _preferences;
    if (preferences == null) return;
    final record = _queue.isEmpty ? null :
        QueueCheckpoint(_queue, _currentIndex, _loadingSource ? Duration.zero : position).encode();
    _lastSave = _lastSave.then((_) async {
      if (record == null) {
        await preferences.remove(_checkpointKey);
      } else {
        await preferences.setString(_checkpointKey, record);
      }
    }).catchError((Object _) => _trace('queue_save_failed'));
  }
  bool _playWhenReady = false;
  Timer? _sleepTimer;
  @override
  final ValueNotifier<Duration?> sleepAfter = ValueNotifier(null);

  String? _historyRecordedId;
  DateTime? _playStartedAt;
  DateTime? _playingSince;
  @override
  double get speed => _player.speed;
  Stream<double> get speedStream => _player.speedStream;

  @override
  Future<void> setSpeed(double value) async {
    if (!value.isFinite || value < 0.5 || value > 2.0) return;
    await _player.setSpeed(value);
    await _preferences?.setDouble(_speedKey, value);
    _emitState();
  }

  @override
  Future<void> setNormalizationEnabled(bool enabled) async {
    if (!normalizationSupported) return;
    await _androidLoudnessEnhancer.setEnabled(enabled);
    await _preferences?.setBool(_normalizationKey, enabled);
    _emitState();
  }

  @override
  Future<void> setEqualizerEnabled(bool enabled) async {
    if (!equalizerSupported) return;
    await _androidEqualizer.setEnabled(enabled);
    await _preferences?.setBool(_eqEnabledKey, enabled);
    _emitState();
  }

  @override
  Future<void> setEqualizerBandGain(int index, double gainDb) async {
    if (!equalizerSupported) return;
    final params = await _androidEqualizer.parameters;
    final bands = params.bands;
    if (index < 0 || index >= bands.length) return;
    final clamped = gainDb.clamp(params.minDecibels, params.maxDecibels).toDouble();
    await bands[index].setGain(clamped);
    await _preferences?.setDouble('$_eqBandPrefix$index', clamped);
    await _preferences?.setString(_eqPresetKey, 'custom');
    _emitState();
  }

  @override
  Future<void> applyEqualizerPreset(String name) async {
    if (!equalizerSupported) return;
    final params = await _androidEqualizer.parameters;
    final bands = params.bands;
    final gains = eqPresetGains(name, bands.length, params.minDecibels, params.maxDecibels);
    for (var i = 0; i < bands.length && i < gains.length; i++) {
      await bands[i].setGain(gains[i]);
      await _preferences?.setDouble('$_eqBandPrefix$i', gains[i]);
    }
    await _preferences?.setString(_eqPresetKey, name);
    _emitState();
  }

  static List<double> eqPresetGains(String name, int count, double min, double max) {
    List<double> shape(List<double> base) {
      final out = List<double>.filled(count, 0.0);
      for (var i = 0; i < count; i++) {
        final t = count == 1 ? 0.0 : i / (count - 1);
        final pos = t * (base.length - 1);
        final lo = pos.floor();
        final hi = pos.ceil();
        final v = lo == hi ? base[lo] : base[lo] + (base[hi] - base[lo]) * (pos - lo);
        out[i] = v.clamp(min, max).toDouble();
      }
      return out;
    }
    switch (name) {
      case 'bass':
        return shape([4.5, 3.0, 1.0, 0.0, -0.5]);
      case 'vocal':
        return shape([-1.5, 0.0, 2.5, 3.0, 1.0]);
      case 'bright':
        return shape([-1.0, 0.0, 1.0, 2.5, 4.0]);
      case 'flat':
      default:
        return List<double>.filled(count, 0.0);
    }
  }

  static const eqPresetNames = ['flat', 'bass', 'vocal', 'bright'];

  @override
  void setSleepTimer(Duration? delay) {
    _sleepTimer?.cancel();
    sleepAfter.value = delay;
    if (delay == null) return;
    _sleepTimer = Timer(delay, () async {
      sleepAfter.value = null;
      await _fadeOutAndPause();
    });
  }

  Future<void> _fadeOutAndPause() async {
    final startVolume = _player.volume;
    const steps = 10;
    for (var i = steps - 1; i >= 0; i--) {
      if (!playing) break;
      await _player.setVolume(startVolume * (i / steps));
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    await pause(origin: 'sleep_timer');
    await _player.setVolume(startVolume);
  }
  Duration? _streamDuration;

  final _stateController = StreamController<PlayerState>.broadcast();
  StreamSubscription<ja.ProcessingState>? _processingSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration?>? _durationSubscription;
  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<void>? _noisySubscription;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSubscription;
  StreamSubscription<ja.PlayerException>? _errorSubscription;

  final _diagnosticClock = Stopwatch()..start();

  void _trace(String event) {
    final sample = _player.playbackEvent;
    debugPrint('ytm_audio ${DateTime.now().toUtc().toIso8601String()} '
        '$event index=$_currentIndex playing=$playing '
        'processing=${processingState.name} position_ms=${position.inMilliseconds} '
        'event_position_ms=${sample.updatePosition.inMilliseconds} '
        'event_time_ms=${sample.updateTime.millisecondsSinceEpoch} '
        'elapsed_ms=${_diagnosticClock.elapsedMilliseconds} '
        'source_revision=$_sourceRevision speed=$speed');
  }

  /// Stream of player state changes.
  @override
  Stream<PlayerState> get stream => _stateController.stream;

  // ---- State getters -------------------------------------------------------

  @override
  MediaItem? get currentMediaItem =>
      _currentIndex >= 0 && _currentIndex < _queue.length
          ? _queue[_currentIndex]
          : null;

  bool get playing => _player.playing;
  @override
  Duration get position => _resumePosition ?? _player.position;
  @override
  Duration get duration =>
      _streamDuration ?? currentMediaItem?.duration ?? Duration.zero;
  Duration get bufferedPosition => _player.bufferedPosition;
  List<MediaItem> get queue => List.unmodifiable(_queue);
  @override
  int get currentIndex => _currentIndex;
  bool get shuffle => _shuffle;
  ja.LoopMode get loopMode => _player.loopMode;
  ja.ProcessingState get processingState => _player.processingState;

  // ---- Init ----------------------------------------------------------------

  Future<void> _flushListeningDuration() async {
    final started = _playingSince;
    final prefs = _preferences;
    _playingSince = null;
    if (started == null || prefs == null) return;
    final delta = DateTime.now().difference(started).inMilliseconds;
    if (delta < 1000) return;
    try {
      await ListeningHistoryStore(prefs).addListeningDurationMs(delta);
    } catch (_) {}
  }

  Future<void> _recordHistoryIfNeeded() async {
    final item = currentMediaItem;
    final prefs = _preferences;
    if (item == null || prefs == null) return;
    if (_historyRecordedId == item.id && _playStartedAt != null) return;
    _historyRecordedId = item.id;
    _playStartedAt = DateTime.now();
    try {
      final store = ListeningHistoryStore(prefs);
      await store.record(ListeningHistoryEntry(
        id: item.id,
        title: item.title,
        subtitle: item.artist ?? '',
        artworkUrl: item.artUri?.toString(),
        source: item.localFile != null ? 'local' : 'remote',
        playedAtMs: DateTime.now().millisecondsSinceEpoch,
      ));
    } catch (_) {}
  }

  /// Re-read saved audio preferences after a backup restore. Playback state
  /// and the queue are untouched; only speed and device effects are applied.
  Future<void> reloadAudioSettings() async {
    _preferences = await SharedPreferences.getInstance();
    await _restoreAudioSettings().timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        debugPrint('[ytm_audio] reloadAudioSettings timeout');
      },
    );
    _emitState();
  }

  Future<void> _restoreAudioSettings() async {
    final prefs = _preferences;
    if (prefs == null) return;
    final speed = prefs.getDouble(_speedKey);
    if (speed != null && speed >= 0.5 && speed <= 2.0) {
      try { await _player.setSpeed(speed); } catch (_) {}
    }
    if (normalizationSupported) {
      try {
        final norm = prefs.getBool(_normalizationKey) ?? false;
        await _androidLoudnessEnhancer.setEnabled(norm).timeout(const Duration(seconds: 2));
      } catch (_) {
        // Loudness enhancer unavailable on this device.
      }
    }
    if (equalizerSupported) {
      try {
        final eqEnabled = prefs.getBool(_eqEnabledKey) ?? false;
        await _androidEqualizer.setEnabled(eqEnabled).timeout(const Duration(seconds: 2));
        final params = await _androidEqualizer.parameters.timeout(const Duration(seconds: 2));
        for (var i = 0; i < params.bands.length; i++) {
          final gain = prefs.getDouble('$_eqBandPrefix$i');
          if (gain != null) {
            final clamped = gain.clamp(params.minDecibels, params.maxDecibels).toDouble();
            await params.bands[i].setGain(clamped).timeout(const Duration(seconds: 2));
          }
        }
      } catch (_) {
        // Equalizer unavailable on this device.
      }
    }
  }

  Future<void> init() async {
    _preferences = await SharedPreferences.getInstance();
    final saved = QueueCheckpoint.decode(_preferences!.getString(_checkpointKey));
    if (saved != null) {
      _queueState.setAll(saved.items, saved.index);
      _resumePosition = saved.position;
    }
    // Non-blocking: DSP effects are optional and must never block startup.
    unawaited(_restoreAudioSettings().timeout(const Duration(seconds: 5), onTimeout: () {
      debugPrint('[ytm_audio] restoreAudioSettings timeout');
    }).catchError((Object e) {
      debugPrint('[ytm_audio] restoreAudioSettings error: ${e.runtimeType}');
    }));
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    // just_audio handles audio focus and route-loss pauses. Observe these
    // events without sending a second pause or resuming on focus gain here.
    _noisySubscription = session.becomingNoisyEventStream.listen((_) {
      _playWhenReady = false;
      _trace('route_becoming_noisy');
    });
    _interruptionSubscription = session.interruptionEventStream.listen((event) {
      if (event.begin && event.type != AudioInterruptionType.duck) {
        _playWhenReady = false;
      }
      _trace('focus_${event.begin ? "begin" : "end"}_${event.type.name}');
    });
    _errorSubscription = _player.errorStream.listen((error) {
      _trace('decoder_error code=${error.code}');
    });
    _processingSubscription =
        _player.processingStateStream.listen(_onProcessingState);
    _positionSubscription = _player.positionStream.listen((position) {
      if (!_loadingSource && playing && segment.reachedEnd(position)) {
        unawaited(_returnToLoopStart());
      }
      _emitState();
    });
    // Some tracks have no metadata duration; the stream knows the real one.
    _durationSubscription = _player.durationStream.listen((value) {
      if (value != null && value != _streamDuration) {
        _streamDuration = value;
        _emitState();
      }
    });
    _playingSubscription = _player.playingStream.distinct().listen((value) {
      _checkpointTimer?.cancel();
      if (value) {
        _playingSince ??= DateTime.now();
        _checkpointTimer = Timer.periodic(const Duration(seconds: 15), (_) {
          _saveQueue();
          final since = _playingSince;
          if (since != null) {
            _playingSince = DateTime.now();
            final delta = DateTime.now().difference(since).inMilliseconds;
            if (delta > 0) {
              final prefs = _preferences;
              if (prefs != null) unawaited(ListeningHistoryStore(prefs).addListeningDurationMs(delta));
            }
          }
        });
        unawaited(_recordHistoryIfNeeded());
      } else {
        unawaited(_flushListeningDuration());
        if (!_loadingSource) _saveQueue();
      }
      _trace('playing_changed=$value');
      _emitState();
    });
    _emitState();
  }

  // ---- Internal helpers ----------------------------------------------------

  @override
  PlayerState get currentState => PlayerState(
      mediaItem: currentMediaItem,
      playing: playing,
      position: position,
      duration: duration,
      bufferedPosition: bufferedPosition,
      queue: queue,
      currentIndex: currentIndex,
      shuffle: shuffle,
      loopMode: loopMode,
    );

  void _emitState() {
    _stateController.add(currentState);
    notifyListeners();
  }

  void _onProcessingState(ja.ProcessingState state) {
    _trace('processing_changed=${state.name}');
    if (!_loadingSource && state == ja.ProcessingState.completed) {
      _onTrackCompleted();
    }
    _emitState();
  }

  void _onTrackCompleted() {
    _historyRecordedId = null;
    if (segment.end != null && playing) {
      unawaited(_returnToLoopStart());
      return;
    }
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

  Future<void> _returnToLoopStart() async {
    final start = segment.start;
    if (_seekingToLoopStart || start == null) return;
    _seekingToLoopStart = true;
    try {
      await _player.seek(start);
    } catch (_) {
      segment.clear();
      _trace('segment_seek_failed');
    } finally {
      _seekingToLoopStart = false;
    }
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
  Future<void> _setSource(MediaItem item, int revision) async {
    final file = item.localFile;
    if (file != null) {
      _streamDuration = null;
      await _player.setAudioSource(ja.AudioSource.uri(file, tag: item));
      return;
    }
    final videoId = item.extras['videoId'] as String?;
    if (videoId == null) throw Exception('No videoId for ${item.id}');

    final api = YtmApiClient.instance;
    final result = await api.resolveStream(videoId, aac: Platform.isIOS)
        .timeout(const Duration(seconds: 25));
    if (revision != _sourceRevision) return;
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
  Future<void> _playCurrent({Duration startAt = Duration.zero}) async {
    if (_currentIndex < 0 || _currentIndex >= _queue.length) return;
    _trace('source_load');
    final item = _queue[_currentIndex];
    segment.clear();
    final revision = ++_sourceRevision;
    _loadingSource = true;
    _resumePosition = null;
    _sourceFailed = false;
    _playWhenReady = true;
    _streamDuration = null;
    try {
      await _player.pause();
      if (revision != _sourceRevision) return;
      _emitState();
      await _setSource(item, revision);
      if (revision == _sourceRevision && startAt > Duration.zero) {
        await _player.seek(startAt);
      }
      if (revision == _sourceRevision && _playWhenReady) {
        unawaited(_player.play());
      }
    } catch (_) {
      if (revision == _sourceRevision) {
        _sourceFailed = true;
        rethrow;
      }
    } finally {
      if (revision == _sourceRevision) {
        _loadingSource = false;
        _saveQueue();
        _emitState();
      }
    }
  }

  // ---- Queue management ----------------------------------------------------

  Future<void> updateQueue(List<MediaItem> newQueue, {int startIndex = 0}) async {
    _queueState.setAll(newQueue, startIndex);
    if (_queue.isNotEmpty) {
      await _playCurrent();
    } else {
      await stop();
    }
  }

  /// Append [item] to the end of the queue without interrupting playback.
  @override
  void addToQueue(MediaItem item) {
    _queueState.add(item);
    _saveQueue();
    _emitState();
  }

  /// Insert [item] directly after the current track.
  void playNext(MediaItem item) {
    _queueState.playNext(item);
    _saveQueue();
    _emitState();
  }

  @override
  void restoreQueueItem(int index, MediaItem item) {
    _queueState.insertAtIndex(index, item);
    if (_currentIndex < 0) {
      _currentIndex = 0;
      _resumePosition = Duration.zero;
    }
    _saveQueue();
    _emitState();
  }

  /// Remove the item at [index]. Removing the current track moves to the next
  /// one, or stops when nothing is left.
  @override
  Future<void> removeAt(int index) async {
    final removal = _queueState.removeAt(index);
    if (removal == null) return;
    if (!removal.wasCurrent) _saveQueue();
    if (removal.nowEmpty) {
      _streamDuration = null;
      await stop();
      return;
    }
    if (removal.wasCurrent) {
      await _playCurrent();
    } else {
      _emitState();
    }
  }

  /// Move an item to a new position, keeping the current track selected.
  @override
  void move(int from, int to) {
    _queueState.move(from, to);
    _saveQueue();
    _emitState();
  }

  /// Stop playback and clear the queue.
  @override
  Future<void> clearQueue() async {
    _queueState.clear();
    _streamDuration = null;
    await stop();
  }

  // ---- Playback controls ---------------------------------------------------

  @override
  Future<void> play({String origin = 'ui'}) async {
    _trace('play_requested origin=$origin');
    _playWhenReady = true;
    if (_loadingSource) return;
    final restored = _resumePosition;
    if (restored != null) return _playCurrent(startAt: restored);
    if (_sourceFailed) return _playCurrent();
    // play() completes only when playback pauses/stops/completes.
    unawaited(_player.play());
    _emitState();
  }

  @override
  Future<void> pause({String origin = 'ui'}) async {
    _trace('pause_requested origin=$origin');
    _playWhenReady = false;
    await _player.pause();
    _emitState();
  }

  Future<void> stop() async {
    _trace('stop_requested');
    _sourceRevision++;
    _loadingSource = false;
    _playWhenReady = false;
    await _player.stop();
    if (_queue.isEmpty) _resumePosition = null;
    _saveQueue();
    _emitState();
  }

  @override
  Future<void> seek(Duration pos) async {
    _trace('seek_requested target_ms=${pos.inMilliseconds}');
    if (_resumePosition != null) {
      _resumePosition = pos;
    } else {
      await _player.seek(pos);
    }
    _saveQueue();
    _emitState();
  }

  @override
  Future<void> skipToNext() async {
    if (_shuffle && _queue.length > 1) {
      _queueState.rememberCurrent();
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

  @override
  Future<void> skipToPrevious() async {
    if (_shuffle && _queue.length > 1) {
      // Previous walks back through what shuffle actually played.
      _currentIndex = _queueState.takePrevious() ?? _pickShuffleIndex();
    } else if (_currentIndex > 0) {
      _currentIndex--;
    } else if (_player.loopMode == ja.LoopMode.all && _queue.isNotEmpty) {
      _currentIndex = _queue.length - 1;
    } else {
      return;
    }
    await _playCurrent();
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _queueState.resetHistory();
    _currentIndex = index;
    await _playCurrent();
  }

  // ---- Play a track (or list) directly -------------------------------------

  /// Play a [Track] (optionally queuing [queueTracks] around it).
  @override
  Future<void> playTrack(Track track, {List<Track>? queueTracks, int startIndex = 0}) async {
    final tracks = queueTracks ?? [track];
    _queueState.setAll(
      tracks.map(MediaItem.fromTrack).toList(),
      startIndex,
    );
    await _playCurrent();
  }

  Future<void> playLocalMediaId(String id, String title) async {
    final uri = Uri.parse(id);
    final item = uri.scheme == 'content'
        ? MediaItem.fromDocument(id, title)
        : MediaItem.fromLocalFile(uri.toFilePath(), title);
    _queueState.setAll([item], 0);
    await _playCurrent();
  }

  // ---- Repeat & shuffle ----------------------------------------------------

  @override
  void setLoopMode(ja.LoopMode mode) {
    unawaited(_player.setLoopMode(mode));
    _emitState();
  }

  @override
  void setShuffle(bool enabled) {
    _shuffle = enabled;
    if (!enabled) _queueState.resetHistory();
    _emitState();
  }

  // ---- Cleanup -------------------------------------------------------------

  @override
  void dispose() {
    _checkpointTimer?.cancel();
    _sourceRevision++;
    _sleepTimer?.cancel();
    sleepAfter.dispose();
    _processingSubscription?.cancel();
    _positionSubscription?.cancel();
    _durationSubscription?.cancel();
    _playingSubscription?.cancel();
    _noisySubscription?.cancel();
    _interruptionSubscription?.cancel();
    _errorSubscription?.cancel();
    _player.dispose();
    _stateController.close();
    super.dispose();
  }
}
