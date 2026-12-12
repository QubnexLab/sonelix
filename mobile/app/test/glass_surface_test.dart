import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/theme/glass.dart';

void main() {
  testWidgets('floating controls stay usable with blur disabled', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(home: MediaQuery(
      data: const MediaQueryData(highContrast: true),
      child: GlassSurface(child: IconButton(icon: const Icon(Icons.play_arrow),
          onPressed: () => tapped = true)),
    )));
    expect(find.byType(BackdropFilter), findsNothing);
    await tester.tap(find.byType(IconButton));
    expect(tapped, isTrue);
  });
}
