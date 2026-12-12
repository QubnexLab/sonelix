import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/localization/catalog.dart';
import 'package:ytm_mobile/src/localization/labels.dart';

void main() {
  testWidgets('player labels follow the selected desktop catalog', (tester) async {
    await tester.pumpWidget(Localizations(
      locale: const Locale('de', 'DE'),
      delegates: const [DefaultWidgetsLocalizations.delegate],
      child: Builder(builder: (context) => Text(tr(context, 'ui-queue'),
          textDirection: TextDirection.ltr)),
    ));
    expect(find.text(labels['de-DE']!['ui-queue']!), findsOneWidget);
    expect(labels['de-DE']!['ui-queue'], isNot(labels['en-US']!['ui-queue']));
    expect(supportedCatalogLocales.first.toLanguageTag(), 'en-US');
  });
}
