import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/audio/media_item.dart';
import 'package:ytm_mobile/src/audio/queue_checkpoint.dart';

void main() {
  test('restore preserves the selected occurrence, URI and paused position', () {
    final song = MediaItem.fromDocument('content://media/audio/11', 'Demo');
    final saved = QueueCheckpoint([song, song], 1, const Duration(seconds: 12));
    final restored = QueueCheckpoint.decode(saved.encode())!;
    expect(restored.index, 1);
    expect(restored.items, hasLength(2));
    expect(restored.items[1].localFile, song.localFile);
    expect(restored.position, const Duration(seconds: 12));
  });

  test('only navigation identifiers are saved from provider extras', () {
    const song = MediaItem(id: 'id', title: 'Demo', extras: {
      'videoId': 'id', 'albumId': 'album', 'headers': 'private',
    });
    final json = const QueueCheckpoint([song], 0, Duration.zero).encode();
    expect(json, isNot(contains('private')));
    expect(QueueCheckpoint.decode(json)!.items.single.extras,
        {'videoId': 'id', 'albumId': 'album'});
  });

  test('absent, corrupt or incompatible checkpoints do not interrupt launch', () {
    for (final raw in [null, '{', '[]', '{"version":2}', '{"version":1,"items":[null]}']) {
      expect(QueueCheckpoint.decode(raw), isNull);
    }
  });
}
