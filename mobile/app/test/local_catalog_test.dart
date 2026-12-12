import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/audio/media_item.dart';
import 'package:ytm_mobile/src/features/library/local_catalog.dart';

void main() {
  test('reimport, favorite and removal survive reopening without copying files', () async {
    SharedPreferences.setMockInitialValues({});
    final catalog = await LocalCatalog.open();
    final song = MediaItem.fromDocument('content://media/audio/10', 'Example');
    await catalog.add([song, song]);
    await catalog.toggleFavorite(song.id);
    final reopened = await LocalCatalog.open();
    expect(reopened.items.single.localFile, song.localFile);
    expect(reopened.favorite(song.id), isTrue);
    await reopened.remove(song.id);
    expect((await LocalCatalog.open()).items, isEmpty);
  });
}
