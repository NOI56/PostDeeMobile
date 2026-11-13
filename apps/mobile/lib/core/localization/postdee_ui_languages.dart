import 'package:flutter/widgets.dart';

/// The languages with complete feature copy and an entry in the app picker.
/// Other legacy app-wide labels do not make a language selectable.
const postDeeUiLocales = [
  Locale('th'),
  Locale('en'),
  Locale('vi'),
  Locale('tl')
];

Locale? normalizePostDeeUiLocale(Locale? locale) =>
    switch (locale?.languageCode) {
      'th' => const Locale('th'),
      'en' => const Locale('en'),
      'vi' => const Locale('vi'),
      'tl' || 'fil' => const Locale('tl'),
      _ => null,
    };

String postDeeLanguageName(Locale locale) => switch (locale.languageCode) {
      'th' => 'ไทย',
      'vi' => 'Tiếng Việt',
      'tl' || 'fil' => 'Filipino (Tagalog)',
      _ => 'English',
    };
