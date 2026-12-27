import 'package:flutter/widgets.dart';

import 'catalog.dart';

final supportedCatalogLocales = [
  const Locale('en', 'US'),
  for (final tag in labels.keys.where((tag) => tag != 'en-US'))
    Locale.fromSubtags(languageCode: tag.split('-').first,
        countryCode: tag.contains('-') ? tag.split('-').last : null),
];

String tr(BuildContext context, String id) {
  final tag = Localizations.localeOf(context).toLanguageTag();
  // A missing fallback id must never crash the app. Returning the id keeps
  // the UI usable and makes the gap visible in development and tests.
  return labels[tag]?[id] ?? labels['en-US']?[id] ?? id;
}
