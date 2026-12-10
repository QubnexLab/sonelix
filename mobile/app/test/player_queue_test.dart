import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:ytm_mobile/src/audio/audio_handler.dart';
import 'package:ytm_mobile/src/data/models.dart';

void main() {
  group('MediaItem.fromTrack', () {
    test('maps track metadata and video id', () {
      final track = Track(
        id: 'vid123',
        title: 'Song',
        artists: const [Link(id: 'a1', name: 'Singer')],
        duration: 245,
        thumbs: const [
          Thumb(url: 'https://img.test/a.jpg', width: 100, height: 100),
        ],
      );

      final item = MediaItem.fromTrack(track);

      expect(item.id, 'vid123');
      expect(item.title, 'Song');
      expect(item.artist, 'Singer');
      expect(item.duration, const Duration(seconds: 245));
      expect(item.extras['videoId'], 'vid123');
      expect(item.artUri.toString(), 'https://img.test/a.jpg');
    });
  });

  group('PlayerState', () {
    test('copyWith replaces only the requested fields', () {
      const initial = PlayerState(
        playing: false,
        position: Duration(seconds: 1),
        currentIndex: 0,
      );

      final updated = initial.copyWith(
        playing: true,
        position: const Duration(seconds: 42),
        loopMode: ja.LoopMode.one,
      );

      expect(updated.playing, isTrue);
      expect(updated.position, const Duration(seconds: 42));
      expect(updated.loopMode, ja.LoopMode.one);
      expect(updated.currentIndex, 0);
    });

    test('media items with the same id compare equal', () {
      const a = MediaItem(id: 'x', title: 'One');
      const b = MediaItem(id: 'x', title: 'Renamed');
      const c = MediaItem(id: 'y', title: 'One');

      expect(a, equals(b));
      expect(a, isNot(equals(c)));
    });
  });
}
