import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/audio/audio_handler.dart';
import 'package:ytm_mobile/src/data/api_client.dart';
import 'package:ytm_mobile/src/data/models.dart';
import 'package:ytm_mobile/src/player/lyrics_controller.dart';

MediaItem _item(String id) =>
    MediaItem(id: id, title: 'Track $id', extras: {'videoId': id});

LyricsDto _lyrics({bool synced = true}) => LyricsDto(
      source: 'test',
      synced: synced,
      lines: const [
        LyricsLineDto(startMs: 1000, durMs: 1000, text: 'one', instrumental: false),
        LyricsLineDto(startMs: 3000, durMs: 1000, text: 'two', instrumental: false),
        LyricsLineDto(startMs: 5000, durMs: 1000, text: 'three', instrumental: false),
      ],
    );

void main() {
  group('activeLine', () {
    test('is -1 before the first line starts', () {
      expect(LyricsController.activeLine(_lyrics(), Duration.zero), -1);
      expect(
        LyricsController.activeLine(_lyrics(), const Duration(milliseconds: 999)),
        -1,
      );
    });

    test('follows the line start times', () {
      expect(
        LyricsController.activeLine(_lyrics(), const Duration(milliseconds: 1000)),
        0,
      );
      expect(
        LyricsController.activeLine(_lyrics(), const Duration(milliseconds: 2999)),
        0,
      );
      expect(
        LyricsController.activeLine(_lyrics(), const Duration(milliseconds: 3000)),
        1,
      );
      expect(LyricsController.activeLine(_lyrics(), const Duration(seconds: 30)), 2);
    });

    test('is -1 for unsynced lyrics', () {
      expect(
        LyricsController.activeLine(_lyrics(synced: false), const Duration(seconds: 4)),
        -1,
      );
    });
  });

  group('forTrack', () {
    test('revisiting a track reuses its lyrics', () async {
      var calls = 0;
      final controller = LyricsController(fetcher: (_) async {
        calls++;
        return Ok<LyricsDto?>(_lyrics());
      });
      final first = await controller.forTrack(_item('a'));
      await controller.forTrack(_item('b'));
      expect(await controller.forTrack(_item('a')), same(first));
      expect(calls, 2);
    });
    test('fetches once per track and reuses the same future', () async {
      var calls = 0;
      final controller = LyricsController(fetcher: (item) async {
        calls++;
        return Ok<LyricsDto?>(_lyrics());
      });

      final first = controller.forTrack(_item('a'));
      final second = controller.forTrack(_item('a'));

      expect(identical(first, second), isTrue);
      await first;
      expect(calls, 1);
    });

    test('fetches again when the track changes', () async {
      var calls = 0;
      final controller = LyricsController(fetcher: (item) async {
        calls++;
        return Ok<LyricsDto?>(_lyrics());
      });

      await controller.forTrack(_item('a'));
      await controller.forTrack(_item('b'));

      expect(calls, 2);
    });
  });
}
