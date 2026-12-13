import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/data/models.dart';
import 'package:ytm_mobile/src/player/synced_lyrics_lines.dart';

void main() {
  for (final reduceMotion in [false, true]) {
    testWidgets('long seeks reveal the timed line (reduce motion: $reduceMotion)', (tester) async {
      // Original line-timed fixture; no network or synthesized word timing.
      final lines = List.generate(96, (i) => LyricsLineDto(startMs: 1300 * i,
        durMs: 1300, instrumental: false, text: 'Lantern $i on the winding shore'));
      int? seekMs;
      Future<void> show(int active) async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion, textScaler: TextScaler.linear(1.6)),
          child: SizedBox(width: 320, height: 350, child: SyncedLyricsLines(
            lines: lines, active: active, expanded: true,
            onLineTap: (line) => seekMs = line.startMs))))));
        await tester.pumpAndSettle();
      }
      await show(0);
      expect(find.text(lines[80].text).hitTestable(), findsNothing);
      await show(80);
      const firstLine = Alignment(-.9, -.9);
      final target = find.text(lines[80].text).hitTestable(at: firstLine);
      expect(target, findsOneWidget);
      await tester.tapAt(tester.getTopLeft(target) + const Offset(12, 20));
      expect(seekMs, 104000);
      await show(2);
      expect(find.text(lines[2].text).hitTestable(at: firstLine), findsOneWidget);
    });
  }
}
