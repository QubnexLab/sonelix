import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/player/artwork_background.dart';

void main() {
  testWidgets('artwork motion stops when paused or reduced motion is requested', (tester) async {
    Future<void> show({required bool playing, required bool reduce}) =>
      tester.pumpWidget(MaterialApp(home: MediaQuery(data: MediaQueryData(disableAnimations: reduce),
        child: AdaptiveArtworkBackground(accent: Colors.red, moving: playing,
          child: const Text('Track')))));
    await show(playing: true, reduce: true);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    await show(playing: true, reduce: false);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await show(playing: false, reduce: false);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });
}
