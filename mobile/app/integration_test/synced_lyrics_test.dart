import 'package:integration_test/integration_test.dart';

import '../test/synced_lyrics_lines_test.dart' as lyrics;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  lyrics.main();
}
