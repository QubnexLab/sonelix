
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/data/listening_history.dart';

void main() {
  test('history store records, dedupes recent, and keeps play stats', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = ListeningHistoryStore(prefs);
    await store.record(ListeningHistoryEntry(id: 'a', title: 'A', subtitle: 'x', source: 'remote', playedAtMs: 1000));
    await store.record(ListeningHistoryEntry(id: 'a', title: 'A', subtitle: 'x', source: 'remote', playedAtMs: 2000));
    final items = store.load();
    expect(items.length, 1);
    expect(items.first.playedAtMs, 2000);
    final stats = store.loadStats();
    expect(stats['totalPlays'], 2);
    expect((stats['byTrack'] as Map)['a'], 2);
  });

  test('duration stats accumulate and export/import round trips', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = ListeningHistoryStore(prefs);
    await store.record(ListeningHistoryEntry(id: 'b', title: 'B', subtitle: 'y', source: 'local', playedAtMs: DateTime(2026,1,2).millisecondsSinceEpoch));
    await store.addListeningDurationMs(90000, at: DateTime(2026,1,2));
    final exported = store.exportJson();
    SharedPreferences.setMockInitialValues({});
    final prefs2 = await SharedPreferences.getInstance();
    final store2 = ListeningHistoryStore(prefs2);
    final ok = await store2.importJson(Map<String, dynamic>.from(exported));
    expect(ok, true);
    expect(store2.load().single.id, 'b');
    expect(store2.loadStats()['totalDurationMs'], 90000);
  });
}
