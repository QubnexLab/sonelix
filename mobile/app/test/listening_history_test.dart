
import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/data/listening_history.dart';

void main() {
  test('ListeningHistoryEntry json round trip', () {
    final e = ListeningHistoryEntry(id: 't1', title: 'Title', subtitle: 'Artist', artworkUrl: 'https://x', source: 'local', playedAtMs: 123);
    final j = e.toJson();
    final back = ListeningHistoryEntry.fromJson(j);
    expect(back, isNotNull);
    expect(back!.id, 't1');
    expect(back.title, 'Title');
    expect(back.subtitle, 'Artist');
    expect(back.artworkUrl, 'https://x');
    expect(back.source, 'local');
    expect(back.playedAtMs, 123);
  });

  test('ListeningHistoryEntry rejects invalid json', () {
    expect(ListeningHistoryEntry.fromJson({'title':'x'}), isNull);
    expect(ListeningHistoryEntry.fromJson('nope'), isNull);
  });
}
