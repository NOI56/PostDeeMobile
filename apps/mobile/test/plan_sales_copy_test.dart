import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_plan_sales.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';

// The "full for now" and "paused" copy exists in every interface language,
// Japanese, Spanish and Portuguese included, and names no provider or fixed
// currency.

void main() {
  const english = [
    'Full for now',
    'Not taking new members on this plan yet',
    'This plan is full for now. You have not been charged. Try another plan or come back later.',
    'Extra accounts paused for now',
    'Extra accounts are paused for now. You have not been charged.',
  ];

  test('every message is in the master list and every other catalog', () {
    expect(planSalesUiTranslations.keys, unorderedEquals(english));
    expect(planSalesJapaneseUiTranslations.keys, unorderedEquals(english));
    expect(planSalesSpanishUiTranslations.keys, unorderedEquals(english));
    expect(planSalesPortugueseUiTranslations.keys, unorderedEquals(english));
    for (final language in ['vi', 'tl', 'ja', 'es', 'pt']) {
      final missing = postDeeMissingUiTranslations(language);
      for (final message in english) {
        expect(missing, isNot(contains(message)), reason: '$language: $message');
        final translated = translatePostDeeEnglish(language, message);
        expect(translated, isNot(message), reason: '$language: $message');
        expect(translated.trim(), isNotEmpty);
      }
    }
  });

  test('no provider names, Thai text or fixed currency in any language', () {
    final all = [
      ...english,
      for (final pair in planSalesUiTranslations.values) ...[pair.$1, pair.$2],
      ...planSalesJapaneseUiTranslations.values,
      ...planSalesSpanishUiTranslations.values,
      ...planSalesPortugueseUiTranslations.values,
    ];
    for (final text in all) {
      expect(
          text,
          isNot(matches(RegExp(
              r'postproxy|postpeer|revenuecat|render|cloudflare|firebase',
              caseSensitive: false))));
      expect(text, isNot(matches(RegExp(r'[฀-๿]'))));
      expect(text, isNot(matches(RegExp(r'[฿$€¥]|THB|baht', caseSensitive: false))));
    }
  });
}
