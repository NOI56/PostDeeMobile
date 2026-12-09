import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/config/app_config.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_es.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_pt.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/localization/postdee_ui_languages.dart';
import 'package:postdee_mobile/features/auth/phone_verification_countries.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/legal/postdee_legal_translations.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';
import 'package:postdee_mobile/features/stats/post_stats_parts.dart';

/// Latin-American Spanish (`es`) and Brazilian Portuguese (`pt`), translated
/// 2026-12-03 for the owner's Latin America and Brazil plan. Staging builds
/// offered them first; since 2026-12-09 every build does. This file checks
/// their catalogs directly, on top of the "every selectable language" guards
/// of ui_language_registry_test.dart.
void main() {
  final placeholder = RegExp(r'\{[a-zA-Z][a-zA-Z0-9_]*\}');
  final otherScripts = RegExp('[฀-๿぀-ヿ一-鿿가-힯]');
  final catalogs = {'es': spanishUiTranslations, 'pt': portugueseUiTranslations};

  group('registry', () {
    test('Spanish and Portuguese are offered by every build', () {
      for (final (code, name) in const [
        ('es', 'Español'),
        ('pt', 'Português (Brasil)'),
      ]) {
        final language = postDeeUiLanguageFor(code);
        expect(language, isNotNull, reason: code);
        expect(language!.nativeName, name);
        expect(language.selectable, isTrue, reason: code);
        // Tests run without POSTDEE_STAGING_BUILD, like Production builds, so
        // this proves a Production picker lists them (owner, 2026-12-09).
        expect(AppConfig.isStagingBuild, isFalse);
        expect(postDeeUiLocales, contains(Locale(code)));
        expect(normalizePostDeeUiLocale(Locale(code)), Locale(code));
        expect(postDeeLanguageName(Locale(code)), name);
        expect(postDeeCanonicalLanguageCode(code.toUpperCase()), code);
      }
    });

    test('the app-wide labels exist for both', () {
      expect(PostDeeLocalizations.lookup(const Locale('es')).navigationHome,
          'Inicio');
      expect(PostDeeLocalizations.lookup(const Locale('pt')).navigationHome,
          'Início');
    });
  });

  for (final MapEntry(key: code, value: catalog) in catalogs.entries) {
    group('$code catalog', () {
      test('translates every app-owned English message', () {
        expect(postDeeMissingUiTranslations(code), isEmpty);
        expect(catalog.keys.toSet(), postDeeUiTranslations.keys.toSet());
        expect(postDeeUiTranslationsByLanguage[code], same(catalog));
      });

      test('keeps placeholders and line breaks, and has no other script', () {
        for (final MapEntry(key: english, value: text) in catalog.entries) {
          final want = placeholder.allMatches(english).map((m) => m[0]).toList()
            ..sort();
          final got = placeholder.allMatches(text).map((m) => m[0]).toList()
            ..sort();
          expect(got, want, reason: english);
          expect('\n'.allMatches(text).length, '\n'.allMatches(english).length,
              reason: english);
          expect(text.trim(), isNotEmpty, reason: english);
          if (!otherScripts.hasMatch(english)) {
            expect(otherScripts.hasMatch(text), isFalse, reason: english);
          }
        }
      });

      test('names no outside provider', () {
        const internal = [
          'PostProxy',
          'PostPeer',
          'Gemini',
          'ElevenLabs',
          'OpenAI',
          'RevenueCat',
          'Cloudflare',
          'Firebase',
        ];
        for (final MapEntry(key: english, value: text) in catalog.entries) {
          for (final name in internal) {
            if (english.contains(name)) continue;
            expect(text.contains(name), isFalse, reason: '$name in $english');
          }
        }
      });

      test('quoted button names match the buttons themselves', () {
        final quoted = RegExp(r'[“"]([^”"]{2,60})[”"]');
        for (final MapEntry(key: english, value: text) in catalog.entries) {
          for (final match in quoted.allMatches(english)) {
            final button = catalog[match.group(1)!];
            if (button == null) continue;
            expect(text, contains(button), reason: english);
          }
        }
      });

      test('postDeeText fills templates and leaves unknown text alone', () {
        expect(postDeeTextForLocale(code, 'ส่งคลิปสำเร็จ', 'Video delivered'),
            catalog['Video delivered']);
        expect(translatePostDeeEnglish(code, 'Channel set 2'),
            catalog['Channel set {number}']!.replaceAll('{number}', '2'));
        expect(translatePostDeeEnglish(code, 'unknown provider text'),
            'unknown provider text');
      });
    });
  }

  test('key app words', () {
    expect(spanishUiTranslations['Post now'], 'Publicar ahora');
    expect(portugueseUiTranslations['Post now'], 'Postar agora');
    expect(spanishUiTranslations['Connect channels'], 'Conectar canales');
    expect(portugueseUiTranslations['Connect channels'], 'Conectar canais');
  });

  group('dates', () {
    final value = DateTime(2026, 11, 12, 7, 5);

    test('Spanish writes day, short month and year', () {
      expect(postDeeDate(value, languageCode: 'es'), '12 nov 2026');
      expect(postDeeDateTime(value, languageCode: 'es'), '12 nov 2026 · 07:05');
      expect(postDeeMonthYear(11, 2026, 'es'), 'Noviembre 2026');
      expect(postDeeWeekdayLabels('es'),
          ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom']);
    });

    test('Portuguese writes day, short month and year', () {
      expect(postDeeDate(value, languageCode: 'pt'), '12 nov 2026');
      expect(postDeeDayMonth(3, 2, 'pt'), '3 fev');
      expect(postDeeMonthYear(3, 2026, 'pt'), 'Março 2026');
      expect(postDeeWeekdayLabels('pt'),
          ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom']);
    });

    test('every date table has both languages', () {
      for (final code in ['es', 'pt']) {
        expect(postDeeShortMonthsByLanguage[code], hasLength(12));
        expect(postDeeFullMonthsByLanguage[code], hasLength(12));
        expect(postDeeWeekdayLabelsByLanguage[code], hasLength(7));
      }
    });
  });

  test('post stats numbers follow each language', () {
    expect(formatPostStatsCount(9800, 'es'), '9,800');
    expect(formatPostStatsCount(12400, 'es'), '12.4K');
    expect(formatPostStatsCount(9800, 'pt'), '9.800');
    expect(formatPostStatsCount(12400, 'pt'), '12,4K');
    expect(formatPostStatsPercent(26.5, 'pt'), '26,5%');
  });

  group('legal summaries', () {
    for (final code in ['es', 'pt']) {
      for (final document in [
        PostDeeLegalDocuments.privacyPolicy,
        PostDeeLegalDocuments.termsOfService,
      ]) {
        test('$code ${document.englishTitle} mirrors the English layout', () {
          final body = postDeeLegalBody(document.englishTitle!, code);
          expect(body, isNotNull);
          final englishLines = document.englishBody!.split('\n');
          final lines = body!.split('\n');
          expect(lines, hasLength(englishLines.length));
          for (var i = 0; i < englishLines.length; i++) {
            expect(lines[i].isEmpty, englishLines[i].isEmpty, reason: 'line $i');
            expect(lines[i].startsWith('- '), englishLines[i].startsWith('- '),
                reason: 'line $i');
          }
          expect(body, contains('postdee.support@gmail.com'));
          expect(otherScripts.hasMatch(body), isFalse);
        });
      }
    }
  });

  test('every phone country has a Spanish and a Portuguese name', () {
    for (final country in phoneVerificationCountries) {
      for (final code in ['es', 'pt']) {
        expect(country.names[code]?.trim(), isNotEmpty,
            reason: '${country.isoCode} $code');
      }
    }
    expect(phoneVerificationCountryByIso('TH')!.nameFor('es'), 'Tailandia');
    expect(phoneVerificationCountryByIso('JP')!.nameFor('pt'), 'Japão');
    // With no country on the phone, Spanish starts the picker on Mexico and
    // Portuguese on Brazil (open since 2026-12-09).
    expect(
        defaultPhoneVerificationCountry(
                deviceLocales: const [Locale('es')], languageCode: 'es')
            .isoCode,
        'MX');
    expect(
        defaultPhoneVerificationCountry(
                deviceLocales: const [Locale('pt')], languageCode: 'pt')
            .isoCode,
        'BR');
  });

  test('the moved-account push switches to and from Spanish and Portuguese',
      () {
    const english = (
      title: 'TikTok account moved',
      body: 'Your TikTok account "Welcome" was connected to another PostDee '
          'account. Your scheduled TikTok posts were cancelled. If this '
          "wasn't you, reconnect it on the Connect channels page.",
    );
    const spanish = (
      title: 'Se movió la cuenta de TikTok',
      body: 'Tu cuenta de TikTok "Welcome" se conectó a otra cuenta de '
          'PostDee. Se cancelaron tus publicaciones programadas de TikTok. '
          'Si no fuiste tú, vuelve a conectarla en la página Conectar canales.',
    );
    const portuguese = (
      title: 'A conta do TikTok foi movida',
      body: 'Sua conta do TikTok "Welcome" foi conectada a outra conta '
          'PostDee. Seus posts agendados no TikTok foram cancelados. Se não '
          'foi você, reconecte-a na página Conectar canais.',
    );
    expect(socialConnectionMovedCopy(english, languageCode: 'es'), spanish);
    expect(socialConnectionMovedCopy(english, languageCode: 'pt'), portuguese);
    expect(socialConnectionMovedCopy(spanish, languageCode: 'en'), english);
    expect(socialConnectionMovedCopy(portuguese, languageCode: 'es'), spanish);

    const namelessSpanish = (
      title: 'Se movió la cuenta de YouTube',
      body: 'Tu cuenta de YouTube se conectó a otra cuenta de PostDee. '
          'Se cancelaron tus publicaciones programadas de YouTube. '
          'Si no fuiste tú, vuelve a conectarla en la página Conectar canales.',
    );
    expect(
        socialConnectionMovedCopy(namelessSpanish, languageCode: 'en')?.body,
        'Your YouTube account was connected to another PostDee account. '
        'Your scheduled YouTube posts were cancelled. If this wasn\'t you, '
        'reconnect it on the Connect channels page.');
  });
}
