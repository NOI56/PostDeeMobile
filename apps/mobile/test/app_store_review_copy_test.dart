import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';

/// English copy added for the App Store review fixes (sign-in helper,
/// iPhone-only store wording, paywall renewal note, AI caption consent) has
/// Vietnamese and Filipino text, and the iPhone wording never names Google
/// Play in any language.
void main() {
  const iPhoneStoreCopy = [
    'You pay the price the App Store shows. Cancel renewal at any time in your App Store settings.',
    'Could not open subscription management. Open it from your App Store settings.',
    'Deleting your PostDee account does not cancel Business subscriptions or extra accounts purchased through the App Store or another app store. To stop renewal, cancel them in the app store before deleting your account.',
    'Deleting your PostDee account does not cancel Starter/Pro subscriptions or extra accounts purchased through the App Store or another app store. To stop renewal, cancel them in the app store before deleting your account.',
    'Do not buy again while your previous purchase is awaiting confirmation. You can close this page and check the credit pack purchase again later.\n\nIf you have paid but your credits have not arrived, contact postdee.support@gmail.com with your order number or proof of purchase from the App Store and the PostDee account email used for the purchase. Do not send your password.',
  ];
  const otherCopy = [
    // The sign-in helper (one line for Apple, Google and email since
    // 2026-12-03).
    'New to PostDee? Use the buttons above. It is free to start.',
    'Renews automatically every month until you cancel',
    'Let AI write your caption',
    'To write captions, hashtags and hooks, PostDee sends data from this clip to an external AI provider, including Google. Audio may also go to an external transcription provider as a backup.',
    'Audio from the clip',
    'Still frames taken from the clip',
    'A preview video of the clip in Smart mode',
    'Your instructions to AI, language and chosen channels',
    'We ask once per account. You can withdraw your consent in the Account tab. See the privacy policy for details.',
    'Agree and write caption',
    'Agree',
    'Withdraw AI consent',
    'PostDee will stop sending clip data to external AI providers until you agree again when you ask AI to write a caption. Posting and writing captions yourself still work as usual.',
    'Withdraw',
    'AI caption consent',
    'Consent given',
    'Not given yet',
    'Could not withdraw consent. Please try again.',
  ];

  test('new App Store review copy is translated for vi and fil', () {
    for (final english in [...iPhoneStoreCopy, ...otherCopy]) {
      for (final language in const ['vi', 'fil']) {
        expect(translatePostDeeEnglish(language, english), isNot(english),
            reason: '$language: $english');
      }
    }
  });

  test('iPhone store wording never names Google Play', () {
    for (final english in iPhoneStoreCopy) {
      expect(english, isNot(contains('Google Play')));
      for (final language in const ['vi', 'fil']) {
        expect(translatePostDeeEnglish(language, english),
            isNot(contains('Google Play')),
            reason: '$language: $english');
      }
    }
  });
}
