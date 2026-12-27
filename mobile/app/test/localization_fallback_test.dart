import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ytm_mobile/src/localization/catalog.dart';
import 'package:ytm_mobile/src/localization/labels.dart';

Widget _harness(Locale locale, String id) {
  return Localizations(
    locale: locale,
    delegates: const [DefaultWidgetsLocalizations.delegate],
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Builder(
        builder: (context) => Text(tr(context, id)),
      ),
    ),
  );
}

void main() {
  testWidgets('existing keys translate for supported locales', (tester) async {
    await tester.pumpWidget(_harness(const Locale('ar'), 'ui-queue'));
    expect(find.text(labels['ar']!['ui-queue']!), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing key returns the id instead of crashing', (tester) async {
    await tester.pumpWidget(_harness(const Locale('ar'), 'definitely-missing-key'));
    expect(find.text('definitely-missing-key'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_harness(const Locale('en', 'US'), 'definitely-missing-key'));
    expect(find.text('definitely-missing-key'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('all supported locales keep the en-US fallback map', () {
    expect(labels.containsKey('en-US'), isTrue);
    expect(supportedCatalogLocales.length, labels.length);
    for (final locale in supportedCatalogLocales) {
      expect(labels.containsKey(locale.toLanguageTag()), isTrue,
          reason: 'missing catalog for ${locale.toLanguageTag()}');
    }
  });
}