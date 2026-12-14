import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/data/data_barrel.dart';
import 'package:ytm_mobile/src/features/explore/explore_screen.dart';

void main() {
  testWidgets('retry loads real group parameters and opens the matching mood',
      (tester) async {
    var requests = 0;
    String? opened;
    const group = MoodGroupDto(title: 'By mood', moods: [
      MoodDto(title: 'Quiet', params: 'opaque/123', color: 0),
      MoodDto(title: 'Missing target', params: '', color: 0),
    ]);
    await tester.pumpWidget(MaterialApp(home: ExploreScreen(
      loadGroups: () async => ++requests == 1 ? const Err('offline') : const Ok([group]),
      loadMood: (params) async {
        opened = params;
        return Ok(MoodPage(params: params, title: 'Quiet', shelves: const []));
      },
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('By mood'), findsOneWidget);
    expect(find.text('Missing target'), findsNothing);
    await tester.tap(find.text('Quiet'));
    await tester.pumpAndSettle();
    expect(opened, 'opaque/123');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(requests, 2);
  });
}
