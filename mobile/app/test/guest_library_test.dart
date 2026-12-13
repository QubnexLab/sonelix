import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/audio/media_item.dart';
import 'package:ytm_mobile/src/features/library/library_screen.dart';
import 'package:ytm_mobile/src/features/library/local_catalog.dart';

void main() {
  testWidgets('guest can sort saved files and recover from a no-match search', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final catalog = await LocalCatalog.open();
    await catalog.add([
      MediaItem.fromDocument('content://media/audio/1', 'Alpha'),
      MediaItem.fromDocument('content://media/audio/2', 'Zulu'),
    ]);
    await tester.pumpWidget(const MaterialApp(home: LibraryScreen()));
    await tester.pumpAndSettle();
    double rowY(String title) => tester.getCenter(find.text(title)).dy;
    expect(rowY('Zulu'), lessThan(rowY('Alpha')));
    await tester.tap(find.byTooltip('Sort music'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Song title'));
    await tester.pumpAndSettle();
    expect(rowY('Alpha'), lessThan(rowY('Zulu')));
    await tester.enterText(find.byType(TextField), 'unmatched');
    await tester.pumpAndSettle();
    expect(find.text('No matching tracks.'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(rowY('Alpha'), lessThan(rowY('Zulu')));
  });
}
