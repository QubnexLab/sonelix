import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/data/data_barrel.dart';
import 'package:ytm_mobile/src/features/home/home_screen.dart';

void main() {
  testWidgets('a timed-out mood request can be retried without its stale error',
      (tester) async {
    final first = Completer<ApiResult<MoodPage>>();
    const page = MoodPage(params: 'focus', title: 'Focus', shelves: []);
    var requests = 0;
    await tester.pumpWidget(MaterialApp(home: MoodScreen(
      params: 'focus',
      title: 'Focus',
      loadMood: (_) => ++requests == 1 ? first.future : Future.value(Ok(page)),
    )));
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    first.complete(Err('late'));
    await tester.pump();
    expect(requests, 2);
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(CustomScrollView), findsOneWidget);
  });

  testWidgets('leaving a loading mood ignores the response', (tester) async {
    final pending = Completer<ApiResult<MoodPage>>();
    await tester.pumpWidget(MaterialApp(home: MoodScreen(
      params: 'focus', title: 'Focus', loadMood: (_) => pending.future,
    )));
    await tester.pumpWidget(const SizedBox());
    pending.complete(Err('offline'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
