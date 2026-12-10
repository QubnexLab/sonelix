// Basic widget test for the ytm-rs mobile app.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ytm_mobile/src/app.dart';

void main() {
  testWidgets('YtmApp loads without crashing', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const YtmApp());

    // Just pump once to render the loading screen
    await tester.pump();

    // Verify the app shell is rendered (MaterialApp)
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}