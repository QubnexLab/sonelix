import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/widgets/soneli_components.dart';

Future<void> _pumpSkeleton(
  WidgetTester tester, {
  required bool disableAnimations,
  bool highContrast = false,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: disableAnimations,
          highContrast: highContrast,
        ),
        child: const Scaffold(
          body: Center(child: SoneliSkeleton(width: 120, height: 24)),
        ),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('skeleton shimmers when motion is allowed', (tester) async {
    await _pumpSkeleton(tester, disableAnimations: false);
    expect(find.byType(AnimatedBuilder), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduce motion and high contrast disable the shimmer',
      (tester) async {
    await _pumpSkeleton(tester, disableAnimations: true);
    expect(find.byType(AnimatedBuilder), findsNothing);

    await _pumpSkeleton(tester, disableAnimations: false, highContrast: true);
    expect(find.byType(AnimatedBuilder), findsNothing);
    expect(tester.takeException(), isNull);
  });
}