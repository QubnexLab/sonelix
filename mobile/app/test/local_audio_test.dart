import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/audio/media_item.dart';
import 'package:ytm_mobile/src/player/lyrics_controller.dart';

void main() {
  test('Android audio documents remain content URIs and reject remote URLs', () {
    const id = 'content://media/external/audio/media/100';
    expect(MediaItem.fromDocument(id, 'Reference').localFile.toString(), id);
    expect(() => MediaItem.fromDocument('https://example.org/audio', 'remote'),
        throwsFormatException);
  });
  test('local paths are encoded as file URIs rather than provider IDs', () {
    final item = MediaItem.fromLocalFile('/Music/a #1.wav', 'a #1.wav');
    expect(item.localFile, Uri.parse('file:///Music/a%20%231.wav'));
    expect(item.title, 'a #1.wav');
    expect(item.extras.containsKey('videoId'), isFalse);
  });

  test('local playback does not send filenames to the lyrics service', () async {
    final lyrics = LyricsController(fetcher: (_) => fail('Unexpected request'));
    final item = MediaItem.fromLocalFile('/Music/private.wav', 'private.wav');
    expect(await lyrics.forTrack(item), isNull);
  });
}
