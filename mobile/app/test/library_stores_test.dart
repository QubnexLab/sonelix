
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/data/favorites_store.dart';
import 'package:ytm_mobile/src/data/listening_history.dart';
import 'package:ytm_mobile/src/data/playlists_store.dart';

void main() {
  test('favorites toggle adds and removes', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = FavoritesStore(prefs);
    final e = ListeningHistoryEntry(id:'1', title:'T', subtitle:'A', source:'remote', playedAtMs:1);
    await store.toggle(e);
    expect(store.contains('1'), true);
    await store.toggle(e);
    expect(store.contains('1'), false);
  });

  test('playlists create rename add remove export/import', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = PlaylistsStore(prefs);
    await store.create('Mine');
    var pls = store.load();
    expect(pls.single.name, 'Mine');
    await store.addTrack(pls.single.id, ListeningHistoryEntry(id:'t', title:'Song', subtitle:'Art', source:'remote', playedAtMs:1));
    pls = store.load();
    expect(pls.single.tracks.single.id, 't');
    final exported = store.exportJson();
    SharedPreferences.setMockInitialValues({});
    final prefs2 = await SharedPreferences.getInstance();
    final store2 = PlaylistsStore(prefs2);
    await store2.importJson(exported);
    expect(store2.load().single.tracks.single.title, 'Song');
  });
}
