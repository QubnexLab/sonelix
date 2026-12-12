import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/shell/destination_stack.dart';

void main() {
  testWidgets('tab changes retain details and Android back pops the active stack', (tester) async {
    final selected = ValueNotifier(0);
    addTearDown(selected.dispose);
    await tester.pumpWidget(MaterialApp(home: ValueListenableBuilder<int>(
      valueListenable: selected,
      builder: (_, index, _) => DestinationStack(index: index, count: 2,
        buildRoot: (i) => Builder(builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => Text('detail $i'))),
          child: Text('root $i')))),
    )));
    await tester.tap(find.text('root 0'));
    await tester.pumpAndSettle();
    selected.value = 1;
    await tester.pumpAndSettle();
    expect(find.text('root 1'), findsOneWidget);
    selected.value = 0;
    await tester.pumpAndSettle();
    expect(find.text('detail 0'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('root 0'), findsOneWidget);
  });
}
