import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/localization/postdee_ui_languages.dart';
import 'package:postdee_mobile/features/auth/phone_verification_countries.dart';
import 'package:postdee_mobile/features/legal/postdee_legal_translations.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';

/// Step 0 of adding interface languages (2026-11-29): one registry of
/// languages and per-language tables with an English fallback. These tests
/// pin the selectable languages to their old behaviour and guard the
/// rules a new language must follow (docs/ADDING_A_UI_LANGUAGE.md).
/// Japanese is selectable in every build since 2026-12-03; its own checks
/// live in japanese_ui_copy_test.dart. Spanish and Portuguese (2026-12-03)
/// are selectable in every build since 2026-12-09; their own checks live in
/// spanish_portuguese_ui_copy_test.dart.
void main() {
  final codes = [for (final language in postDeeUiLanguages) language.code];

  group('registry', () {
    test('lists the seven selectable languages in picker order', () {
      expect(codes, ['th', 'en', 'vi', 'tl', 'ja', 'es', 'pt']);
      expect(postDeeUiLocales, const [
        Locale('th'),
        Locale('en'),
        Locale('vi'),
        Locale('tl'),
        Locale('ja'),
        Locale('es'),
        Locale('pt'),
      ]);
    });

    test('codes and aliases are lowercase and never collide', () {
      final seen = <String>{};
      for (final language in postDeeUiLanguages) {
        for (final code in [language.code, ...language.aliases]) {
          expect(code, code.toLowerCase());
          expect(seen.add(code), isTrue, reason: 'duplicate code $code');
        }
        expect(language.nativeName.trim(), isNotEmpty);
      }
    });

    test('aliases and unknown codes normalize as before', () {
      expect(normalizePostDeeUiLocale(const Locale('fil')), const Locale('tl'));
      expect(normalizePostDeeUiLocale(const Locale('vi', 'VN')),
          const Locale('vi'));
      expect(normalizePostDeeUiLocale(const Locale('ja')), const Locale('ja'));
      expect(normalizePostDeeUiLocale(const Locale('ko')), isNull);
      expect(normalizePostDeeUiLocale(const Locale('es', 'MX')),
          const Locale('es'));
      expect(normalizePostDeeUiLocale(const Locale('pt', 'BR')),
          const Locale('pt'));
      expect(normalizePostDeeUiLocale(null), isNull);
      expect(postDeeCanonicalLanguageCode('fil'), 'tl');
      expect(postDeeCanonicalLanguageCode('JA'), 'ja');
      expect(postDeeCanonicalLanguageCode('KO'), 'ko');
      expect(postDeeLanguageName(const Locale('fil')), 'Filipino (Tagalog)');
      expect(postDeeLanguageName(const Locale('ja')), '日本語');
      expect(postDeeLanguageName(const Locale('ko')), 'English');
      expect(postDeeLanguageName(const Locale('es')), 'Español');
    });
  });

  group('copy catalogs', () {
    test('Vietnamese and Filipino return exactly the stored pair', () {
      for (final entry in postDeeUiTranslations.entries) {
        expect(translatePostDeeEnglish('vi', entry.key), entry.value.$1,
            reason: entry.key);
        expect(translatePostDeeEnglish('tl', entry.key), entry.value.$2,
            reason: entry.key);
        expect(translatePostDeeEnglish('fil', entry.key), entry.value.$2,
            reason: entry.key);
      }
    });

    test('Thai, English and unknown languages keep the English source', () {
      const message = 'Channel set {number}';
      for (final code in ['th', 'en', 'ko', 'xx']) {
        expect(translatePostDeeEnglish(code, 'Channel set 3'), 'Channel set 3',
            reason: code);
        expect(translatePostDeeEnglish(code, message), message, reason: code);
      }
    });

    test('templates still fill placeholders per language', () {
      expect(translatePostDeeEnglish('vi', 'Channel set 2'),
          translatePostDeeEnglish('vi', 'Channel set {number}')
              .replaceAll('{number}', '2'));
      expect(translatePostDeeEnglish('tl', 'Channel set 2'),
          translatePostDeeEnglish('tl', 'Channel set {number}')
              .replaceAll('{number}', '2'));
    });

    test('every catalog belongs to a registered language', () {
      expect(postDeeUiTranslationsByLanguage.keys, everyElement(isIn(codes)));
    });

    test('every selectable language other than Thai and English is complete',
        () {
      for (final language in postDeeUiLanguages) {
        if (!language.selectable || language.code == 'th' ||
            language.code == 'en') {
          continue;
        }
        expect(postDeeMissingUiTranslations(language.code), isEmpty,
            reason: '${language.code} has untranslated messages');
      }
    });

    test('a language without a catalog reports every message missing', () {
      expect(postDeeMissingUiTranslations('ko'),
          postDeeUiTranslations.keys.toList());
      expect(postDeeMissingUiTranslations('vi'), isEmpty);
      expect(postDeeMissingUiTranslations('fil'), isEmpty);
    });
  });

  group('dates', () {
    final tables = {
      'short months': (postDeeShortMonthsByLanguage, 12),
      'full months': (postDeeFullMonthsByLanguage, 12),
      'weekday labels': (postDeeWeekdayLabelsByLanguage, 7),
    };

    for (final MapEntry(key: name, value: (table, length)) in tables.entries) {
      test('$name cover every selectable language with $length labels', () {
        for (final language in postDeeUiLanguages) {
          if (!language.selectable) continue;
          expect(table[language.code], hasLength(length),
              reason: '${language.code} $name');
        }
        expect(table.keys, everyElement(isIn(codes)));
      });
    }

    test('date lookups keep their old values and fall back to English', () {
      expect(postDeeShortMonths('fil'), postDeeFilipinoMonthsShort);
      expect(postDeeShortMonths('ko'), postDeeEnglishMonthsShort);
      expect(postDeeFullMonths('th').first, 'มกราคม');
      expect(postDeeFullMonths('vi').last, 'Tháng 12');
      expect(postDeeFullMonths('ko').first, 'January');
      expect(postDeeWeekdayLabels('tl'),
          ['Lun', 'Mar', 'Miy', 'Huw', 'Biy', 'Sab', 'Lin']);
      expect(postDeeWeekdayLabels('ko').first, 'Mon');
    });
  });

  group('legal summaries', () {
    test('every selectable language other than Thai and English has both',
        () {
      for (final language in postDeeUiLanguages) {
        if (!language.selectable || language.code == 'th' ||
            language.code == 'en') {
          continue;
        }
        for (final title in ['Privacy policy', 'Terms of service']) {
          expect(postDeeLegalBody(title, language.code), isNotNull,
              reason: '${language.code} $title');
        }
      }
      expect(postDeeLegalBodiesByLanguage.keys, everyElement(isIn(codes)));
    });

    test('aliases resolve and other languages keep the original document', () {
      expect(postDeeLegalBody('Terms of service', 'fil'),
          postDeeLegalBody('Terms of service', 'tl'));
      for (final code in ['th', 'en', 'ko']) {
        expect(postDeeLegalBody('Privacy policy', code), isNull, reason: code);
      }
      expect(postDeeLegalBody('Some other document', 'vi'), isNull);
    });
  });

  group('phone country names', () {
    test('every country names itself in every selectable language', () {
      for (final country in phoneVerificationCountries) {
        for (final language in postDeeUiLanguages) {
          if (!language.selectable) continue;
          expect(country.names[language.code]?.trim(), isNotEmpty,
              reason: '${country.isoCode} ${language.code}');
        }
        expect(country.names.keys, everyElement(isIn(codes)),
            reason: country.isoCode);
      }
    });

    test('lookups keep their old values and fall back to English', () {
      final vietnam = phoneVerificationCountryByIso('VN')!;
      expect(vietnam.nameFor('vi'), 'Việt Nam');
      expect(vietnam.nameFor('fil'), 'Vietnam');
      expect(vietnam.nameFor('th'), 'เวียดนาม');
      expect(vietnam.nameFor('ko'), 'Vietnam');
    });
  });
}
