import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/data/models.dart';
import 'package:ytm_mobile/src/features/home/home_screen.dart';

void main() {
  testWidgets('a single row of track cards takes only its content height',
      (tester) async {
    const shelf = Shelf(
      title: 'Songs',
      kind: ShelfKind.songs([
        Track(id: '1', title: 'First', artists: [], thumbs: []),
      ], rows: 4),
    );
    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const ListViewHost(shelf: shelf),
          ),
        ),
      ));
      final height = tester.getSize(find.byType(HomeShelfItems)).height;
      expect(height, tester.getSize(find.byType(TrackCard)).height);
      expect(height, lessThan(288));
      expect(tester.takeException(), isNull);
    }
  });
}

class ListViewHost extends StatelessWidget {
  const ListViewHost({super.key, required this.shelf});
  final Shelf shelf;
  @override
  Widget build(BuildContext context) => ListView(children: [HomeShelfItems(shelf: shelf)]);
}
