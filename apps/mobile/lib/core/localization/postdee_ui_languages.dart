import 'package:flutter/widgets.dart';

import '../config/app_config.dart';

/// One interface language the app knows about.
///
/// The registry below is the single list of interface languages. Every
/// per-language table in the app (copy catalogs, month names, legal
/// summaries, phone country names) is keyed by [code] and falls back to
/// English when a language has no entry. To add a language, follow
/// `docs/ADDING_A_UI_LANGUAGE.md`.
class PostDeeUiLanguage {
  const PostDeeUiLanguage({
    required this.code,
    required this.nativeName,
    this.aliases = const [],
    this.selectable = true,
  });

  /// Canonical lowercase language code, for example `tl`.
  final String code;

  /// The name shown in the language picker, written in the language itself.
  final String nativeName;

  /// Other codes a phone or an older client may send for the same language,
  /// for example `fil` for Filipino.
  final List<String> aliases;

  /// Only a language whose app copy is complete may appear in the picker or
  /// be restored from a phone preference. A registered language that is not
  /// selectable yet can still be translated and tested.
  final bool selectable;

  Locale get locale => Locale(code);
}

/// Thai is the starting market; English is the fallback for everything else.
const postDeeUiLanguages = <PostDeeUiLanguage>[
  PostDeeUiLanguage(code: 'th', nativeName: 'ไทย'),
  PostDeeUiLanguage(code: 'en', nativeName: 'English'),
  PostDeeUiLanguage(code: 'vi', nativeName: 'Tiếng Việt'),
  PostDeeUiLanguage(
      code: 'tl', nativeName: 'Filipino (Tagalog)', aliases: ['fil']),
  // Japanese (2026-11-29): translated; Staging builds offered it from
  // 2026-12-01 and every build since 2026-12-03 (owner). A language is not a
  // market: Japan was opened the same day through its own pieces (phone
  // verification countries, store prices and the Japanese seller notice).
  PostDeeUiLanguage(code: 'ja', nativeName: '日本語'),
  // Latin-American Spanish and Brazilian Portuguese (2026-12-03, owner):
  // translated, and offered in the picker of Staging builds only so the
  // owner can look first; Production builds keep them hidden until the
  // Production API knows them and the owner opens the countries.
  PostDeeUiLanguage(
      code: 'es', nativeName: 'Español', selectable: AppConfig.isStagingBuild),
  PostDeeUiLanguage(
      code: 'pt',
      nativeName: 'Português (Brasil)',
      selectable: AppConfig.isStagingBuild),
];

/// The languages with complete feature copy and an entry in the app picker.
/// Other legacy app-wide labels do not make a language selectable.
final List<Locale> postDeeUiLocales = List.unmodifiable([
  for (final language in postDeeUiLanguages)
    if (language.selectable) language.locale,
]);

/// The registered language for [code] or one of its aliases, selectable or
/// not. Matching ignores case.
PostDeeUiLanguage? postDeeUiLanguageFor(String? code) {
  if (code == null) return null;
  final lower = code.toLowerCase();
  for (final language in postDeeUiLanguages) {
    if (language.code == lower || language.aliases.contains(lower)) {
      return language;
    }
  }
  return null;
}

/// [code] with an alias replaced by its canonical code (`fil` -> `tl`).
/// Unknown codes come back lowercased and unchanged, so callers can still
/// fall back to English for them.
String postDeeCanonicalLanguageCode(String code) =>
    postDeeUiLanguageFor(code)?.code ?? code.toLowerCase();

Locale? normalizePostDeeUiLocale(Locale? locale) {
  final language = postDeeUiLanguageFor(locale?.languageCode);
  return language != null && language.selectable ? language.locale : null;
}

String postDeeLanguageName(Locale locale) {
  final language = postDeeUiLanguageFor(locale.languageCode);
  return language == null || !language.selectable
      ? 'English'
      : language.nativeName;
}
