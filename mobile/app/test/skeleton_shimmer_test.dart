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

  final shimmer = find.byKey(const ValueKey('soneli-skeleton-shimmer'));

  testWidgets('skeleton shimmers when motion is allowed', (tester) async {
    await _pumpSkeleton(tester, disableAnimations: false);
    expect(shimmer, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduce motion and high contrast disable the shimmer',
      (tester) async {
    await _pumpSkeleton(tester, disableAnimations: true);
    expect(shimmer, findsNothing);

    await _pumpSkeleton(tester, disableAnimations: false, highContrast: true);
    expect(shimmer, findsNothing);
    expect(tester.takeException(), isNull);
  });
}