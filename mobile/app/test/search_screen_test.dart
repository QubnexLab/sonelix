import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ytm_mobile/src/features/search/search_screen.dart';

void main() {
  testWidgets('Search opens without a keyboard and can clear saved queries', (tester) async {
    SharedPreferences.setMockInitialValues({
      'submitted_searches_v1': ['Piano'],
    });
    await tester.pumpWidget(const MaterialApp(home: SearchScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Piano'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isFalse);
    await tester.tap(find.byTooltip('Clear recent searches'));
    await tester.pumpAndSettle();
    expect(find.text('Piano'), findsNothing);
    expect((await SharedPreferences.getInstance()).containsKey('submitted_searches_v1'), isFalse);
  });
}
