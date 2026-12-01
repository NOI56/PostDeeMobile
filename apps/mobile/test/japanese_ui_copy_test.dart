import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/config/app_config.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_ja.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/localization/postdee_ui_languages.dart';
import 'package:postdee_mobile/features/auth/phone_verification_countries.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/legal/postdee_legal_translations.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';

/// Japanese (2026-11-29) is fully translated. Since 2026-12-01 Staging builds
/// offer it in the picker; tests and Production builds keep it hidden.
void main() {
  final placeholder = RegExp(r'\{[a-zA-Z][a-zA-Z0-9_]*\}');
  final thaiLetters = RegExp('[฀-๿]');
  final japaneseLetters = RegExp('[぀-ヿ一-鿿]');

  group('registry', () {
    test('Japanese is selectable in Staging builds only', () {
      final japanese = postDeeUiLanguageFor('ja');
      expect(japanese, isNotNull);
      expect(japanese!.nativeName, '日本語');
      // Staging builds pass POSTDEE_STAGING_BUILD=true; tests and Production
      // builds do not, so Japanese stays out of their picker.
      expect(japanese.selectable, AppConfig.isStagingBuild);
      expect(AppConfig.isStagingBuild, isFalse);
      expect(japanese.selectable, isFalse);
      expect(postDeeUiLocales, isNot(contains(const Locale('ja'))));
      expect(normalizePostDeeUiLocale(const Locale('ja', 'JP')), isNull);
    });
  });

  group('catalog', () {
    test('translates every app-owned English message', () {
      expect(postDeeMissingUiTranslations('ja'), isEmpty);
      expect(japaneseUiTranslations.keys.toSet(),
          postDeeUiTranslations.keys.toSet());
    });

    test('keeps every placeholder and contains no Thai', () {
      for (final MapEntry(key: english, value: japanese)
          in japaneseUiTranslations.entries) {
        final want = placeholder.allMatches(english).map((m) => m[0]).toList()
          ..sort();
        final got = placeholder.allMatches(japanese).map((m) => m[0]).toList()
          ..sort();
        expect(got, want, reason: english);
        expect(thaiLetters.hasMatch(japanese), isFalse, reason: english);
        expect(japanese.trim(), isNotEmpty, reason: english);
      }
    });

    test('keeps the same line breaks as the English source', () {
      for (final MapEntry(key: english, value: japanese)
          in japaneseUiTranslations.entries) {
        expect('\n'.allMatches(japanese).length,
            '\n'.allMatches(english).length,
            reason: english);
      }
    });

    test('postDeeText returns Japanese and fills templates', () {
      expect(postDeeTextForLocale('ja', 'ส่งคลิปสำเร็จ', 'Video delivered'),
          '動画を配信しました');
      expect(translatePostDeeEnglish('ja', '3 post units left'),
          translatePostDeeEnglish('ja', '{count} post units left')
              .replaceAll('{count}', '3'));
      expect(translatePostDeeEnglish('ja', 'unknown provider text'),
          'unknown provider text');
    });

    test('quoted button names match the buttons themselves', () {
      expect(translatePostDeeEnglish('ja', 'Check again'), 'もう一度確認');
      expect(
          translatePostDeeEnglish('ja',
              "Couldn't check whether posting is allowed. Tap “Check again”."),
          contains('「もう一度確認」'));
    });
  });

  group('dates', () {
    final value = DateTime(2026, 11, 12, 7, 5);

    test('use year, month and day marks', () {
      expect(postDeeDate(value, languageCode: 'ja'), '2026年11月12日');
      expect(postDeeDate(value, languageCode: 'ja', withYear: false),
          '11月12日');
      expect(postDeeDateTime(value, languageCode: 'ja'),
          '2026年11月12日 · 07:05');
      expect(postDeeDayMonth(3, 1, 'ja'), '1月3日');
      expect(postDeeMonthYear(11, 2026, 'ja'), '2026年11月');
      expect(postDeeWeekdayLabels('ja'),
          ['月', '火', '水', '木', '金', '土', '日']);
    });

    test('other languages keep their order', () {
      expect(postDeeDate(value, languageCode: 'en'), '12 Nov 2026');
      expect(postDeeDate(value, languageCode: 'th'), '12 พ.ย. 2026');
      expect(postDeeMonthYear(11, 2026, 'en'), 'November 2026');
      expect(postDeeDayMonth(3, 1, 'vi'), '3 Thg 1');
    });
  });

  group('legal summaries', () {
    for (final document in [
      PostDeeLegalDocuments.privacyPolicy,
      PostDeeLegalDocuments.termsOfService,
    ]) {
      test('${document.englishTitle} mirrors the English layout', () {
        final japanese = postDeeLegalBody(document.englishTitle!, 'ja');
        expect(japanese, isNotNull);
        final englishLines = document.englishBody!.split('\n');
        final japaneseLines = japanese!.split('\n');
        expect(japaneseLines, hasLength(englishLines.length));
        for (var i = 0; i < englishLines.length; i++) {
          expect(japaneseLines[i].isEmpty, englishLines[i].isEmpty,
              reason: 'line $i');
          expect(japaneseLines[i].startsWith('- '),
              englishLines[i].startsWith('- '),
              reason: 'line $i');
        }
        expect(japanese, contains('postdee.support@gmail.com'));
        expect(japaneseLetters.hasMatch(japanese), isTrue);
      });
    }
  });

  test('every phone country has a Japanese name', () {
    for (final country in phoneVerificationCountries) {
      final name = country.nameFor('ja');
      expect(japaneseLetters.hasMatch(name), isTrue, reason: country.isoCode);
    }
    expect(phoneVerificationCountryByIso('TH')!.nameFor('ja'), 'タイ');
  });

  test('the moved-account push switches to and from Japanese', () {
    const english = (
      title: 'TikTok account moved',
      body: 'Your TikTok account "Welcome" was connected to another PostDee '
          'account. Your scheduled TikTok posts were cancelled. If this '
          "wasn't you, reconnect it on the Connect channels page.",
    );
    const japanese = (
      title: 'TikTokアカウントが移動されました',
      body: 'TikTokアカウント「Welcome」が別のPostDeeアカウントに連携されました。'
          '予約していたTikTokの投稿はキャンセルされました。心当たりがない場合は、'
          '「チャンネルを連携」ページで再連携してください。',
    );
    expect(socialConnectionMovedCopy(english, languageCode: 'ja'), japanese);
    expect(socialConnectionMovedCopy(japanese, languageCode: 'en'), english);

    const namelessJapanese = (
      title: 'YouTubeアカウントが移動されました',
      body: 'YouTubeアカウントが別のPostDeeアカウントに連携されました。'
          '予約していたYouTubeの投稿はキャンセルされました。心当たりがない場合は、'
          '「チャンネルを連携」ページで再連携してください。',
    );
    expect(
        socialConnectionMovedCopy(namelessJapanese, languageCode: 'en')?.body,
        'Your YouTube account was connected to another PostDee account. '
        'Your scheduled YouTube posts were cancelled. If this wasn\'t you, '
        'reconnect it on the Connect channels page.');
    expect(
        socialConnectionMovedCopy(
            (title: 'YouTubeアカウントが移動されました', body: 'x'),
            languageCode: 'en'),
        isNull);
  });
}
