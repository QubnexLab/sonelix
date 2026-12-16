/// Deterministic in-memory [NowPlayingController] for widget and golden tests.
///
/// Avoids platform audio channels, network artwork and timers so tests are
/// fast and reproducible.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/audio/audio_handler.dart';
import 'package:ytm_mobile/src/audio/loop_segment.dart';
import 'package:ytm_mobile/src/data/models.dart';
class FakeNowPlayingController extends ChangeNotifier
    implements NowPlayingController {
  FakeNowPlayingController({
    required List<MediaItem> items,
    int index = 0,
    Duration position = const Duration(seconds: 42),
    Duration duration = const Duration(minutes: 3, seconds: 30),
    bool playing = false,
  })  : _state = PlayerState(
          mediaItem: items[index],
          playing: playing,
          position: position,
          duration: duration,
          bufferedPosition: const Duration(minutes: 1),
          queue: items,
          currentIndex: index,
        ),
        _speed = 1.0;

  FakeNowPlayingController.empty()
      : _state = const PlayerState(),
        _speed = 1.0;

  PlayerState _state;
  double _speed;
  final _states = StreamController<PlayerState>.broadcast();
  final _sleepAfter = ValueNotifier<Duration?>(null);
  final _segment = LoopSegment();

  final List<String> calls = [];

  void _emit(PlayerState next) {
    _state = next;
    if (!_states.isClosed) _states.add(next);
    notifyListeners();
  }

  PlayerState _compose({
    MediaItem? mediaItem,
    bool clearMedia = false,
    bool? playing,
    Duration? position,
    Duration? bufferedPosition,
    List<MediaItem>? queue,
    int? currentIndex,
    bool? shuffle,
    ja.LoopMode? loopMode,
  }) {
    return PlayerState(
      mediaItem: clearMedia ? null : (mediaItem ?? _state.mediaItem),
      playing: playing ?? _state.playing,
      position: position ?? _state.position,
      duration: _state.duration,
      bufferedPosition: bufferedPosition ?? _state.bufferedPosition,
      queue: queue ?? _state.queue,
      currentIndex: currentIndex ?? _state.currentIndex,
      shuffle: shuffle ?? _state.shuffle,
      loopMode: loopMode ?? _state.loopMode,
    );
  }

  @override
  Stream<PlayerState> get stream => _states.stream;

  @override
  PlayerState get currentState => _state;

  @override
  MediaItem? get currentMediaItem => _state.mediaItem;

  @override
  Duration get position => _state.position;

  @override
  Duration get duration => _state.duration;

  @override
  int get currentIndex => _state.currentIndex;

  @override
  double get speed => _speed;

  @override
  ValueNotifier<Duration?> get sleepAfter => _sleepAfter;

  @override
  LoopSegment get segment => _segment;

  @override
  bool get normalizationSupported => false;

  @override
  bool get equalizerSupported => false;

  @override
  bool get normalizationEnabled => false;

  @override
  bool get equalizerEnabled => false;

  @override
  Future<dynamic> get equalizerParameters => Future<dynamic>.value(null);

  @override
  Future<void> play() async {
    calls.add('play');
    _emit(_compose(playing: true));
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    _emit(_compose(playing: false));
  }

  @override
  Future<void> seek(Duration pos) async {
    calls.add('seek:${pos.inMilliseconds}');
    _emit(_compose(position: pos));
  }

  @override
  Future<void> skipToNext() async {
    calls.add('next');
    final queue = _state.queue;
    final nextIndex = _state.currentIndex + 1;
    if (nextIndex < queue.length) {
      _emit(_compose(
        mediaItem: queue[nextIndex],
        currentIndex: nextIndex,
        position: Duration.zero,
      ));
    }
  }

  @override
  Future<void> skipToPrevious() async {
    calls.add('previous');
    final queue = _state.queue;
    final prevIndex = _state.currentIndex - 1;
    if (prevIndex >= 0) {
      _emit(_compose(
        mediaItem: queue[prevIndex],
        currentIndex: prevIndex,
        position: Duration.zero,
      ));
    }
  }

  @override
  void setShuffle(bool enabled) {
    calls.add('shuffle:$enabled');
    _emit(_compose(shuffle: enabled));
  }

  @override
  void setLoopMode(ja.LoopMode mode) {
    calls.add('loop:${mode.name}');
    _emit(_compose(loopMode: mode));
  }

  @override
  void addToQueue(MediaItem item) {
    calls.add('addToQueue:${item.id}');
    _emit(_compose(queue: [..._state.queue, item]));
  }

  @override
  Future<void> removeAt(int index) async {
    calls.add('removeAt:$index');
    final queue = [..._state.queue]..removeAt(index);
    if (queue.isEmpty) {
      _emit(_compose(clearMedia: true, queue: queue, currentIndex: -1));
      return;
    }
    var indexNow = _state.currentIndex;
    if (index < indexNow) indexNow--;
    indexNow = indexNow.clamp(0, queue.length - 1);
    _emit(_compose(
      mediaItem: queue[indexNow],
      queue: queue,
      currentIndex: indexNow,
    ));
  }

  @override
  void restoreQueueItem(int index, MediaItem item) {
    calls.add('restoreQueueItem:$index:${item.id}');
    final queue = [..._state.queue]..insert(index.clamp(0, _state.queue.length), item);
    _emit(_compose(queue: queue));
  }

  @override
  void move(int from, int to) {
    calls.add('move:$from:$to');
    final queue = [..._state.queue];
    if (from < 0 || from >= queue.length) return;
    final item = queue.removeAt(from);
    queue.insert(to.clamp(0, queue.length), item);
    _emit(_compose(queue: queue));
  }

  @override
  Future<void> clearQueue() async {
    calls.add('clearQueue');
    _emit(_compose(clearMedia: true, queue: const [], currentIndex: -1));
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    calls.add('skipToQueueItem:$index');
    final queue = _state.queue;
    if (index < 0 || index >= queue.length) return;
    _emit(_compose(
      mediaItem: queue[index],
      currentIndex: index,
      position: Duration.zero,
    ));
  }

  @override
  Future<void> setSpeed(double value) async {
    calls.add('speed:$value');
    _speed = value;
  }

  @override
  void setSleepTimer(Duration? delay) {
    calls.add('sleep:${delay?.inMinutes ?? 0}');
    _sleepAfter.value = delay;
  }

  @override
  Future<void> setNormalizationEnabled(bool enabled) async {
    calls.add('normalization:$enabled');
  }

  @override
  Future<void> setEqualizerEnabled(bool enabled) async {
    calls.add('equalizer:$enabled');
  }

  @override
  Future<void> applyEqualizerPreset(String name) async {
    calls.add('eqPreset:$name');
  }

  @override
  Future<void> setEqualizerBandGain(int index, double gainDb) async {
    calls.add('eqBand:$index:$gainDb');
  }

  @override
  Future<void> playTrack(
    Track track, {
    List<Track>? queueTracks,
    int startIndex = 0,
  }) async {
    calls.add('playTrack:${track.id}');
  }

  @override
  void dispose() {
    _states.close();
    _sleepAfter.dispose();
    super.dispose();
  }
}

MediaItem fixtureItem(String id, {bool local = true}) => MediaItem(
      id: id,
      title: id == 'fixture-1' ? 'Midnight Drive' : 'Second Wind',
      artist: id == 'fixture-1' ? 'Nova Lane' : 'Aster',
      album: id == 'fixture-1' ? 'After Hours' : 'Open Roads',
      duration: const Duration(minutes: 3, seconds: 30),
      localFile: local ? Uri.file('C:/fixtures/$id.mp3') : null,
      extras: {'videoId': id},
    );

List<MediaItem> fixtureQueue({bool local = true}) => [
      fixtureItem('fixture-1', local: local),
      fixtureItem('fixture-2', local: local),
    ];
