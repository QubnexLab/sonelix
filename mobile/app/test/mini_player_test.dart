import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/player/mini_player.dart';

import 'support/fake_now_playing_controller.dart';

Future<void> _pumpMiniPlayer(
  WidgetTester tester, {
  required FakeNowPlayingController controller,
  required VoidCallback onOpen,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: MiniPlayer(controller: controller, onOpen: onOpen),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mini player tap opens now playing through the test seam',
      (tester) async {
    final fake = FakeNowPlayingController(items: fixtureQueue());
    var opened = 0;
    await _pumpMiniPlayer(tester, controller: fake, onOpen: () => opened++);

    expect(find.text('Midnight Drive'), findsOneWidget);
    await tester.tap(find.text('Midnight Drive'));
    await tester.pump();
    expect(opened, 1);

    // Transport controls stay separate from the open-now-playing target.
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    expect(fake.calls, contains('play'));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
    fake.dispose();
  });

  testWidgets('mini player swipe-up opens now playing', (tester) async {
    final fake = FakeNowPlayingController(items: fixtureQueue());
    var opened = 0;
    await _pumpMiniPlayer(tester, controller: fake, onOpen: () => opened++);

    await tester.fling(
      find.text('Midnight Drive'),
      const Offset(0, -220),
      900,
    );
    await tester.pump();
    expect(opened, 1);
    expect(tester.takeException(), isNull);
    fake.dispose();
  });
}