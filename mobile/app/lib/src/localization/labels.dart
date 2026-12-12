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
  return labels[tag]?[id] ?? labels['en-US']![id]!;
}
