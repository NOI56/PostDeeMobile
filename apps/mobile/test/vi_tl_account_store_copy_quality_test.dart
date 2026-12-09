import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';

void main() {
  test('credit balances name both units, including before account deletion',
      () {
    const balance = 'Purchased credits left: 123 post · 45 AI';
    // Account lines read with "and" or a comma, not "·" (owner decision
    // 2026-12-01).
    const deletion =
        'You have purchased credits left: 123 post credits and 45 AI credits. These credits cannot be used after account deletion. Review them before confirming.';
    const purchased = 'Purchased: 123 post, 45 AI';
    for (final code in ['vi', 'tl', 'fil']) {
      for (final source in [balance, deletion, purchased]) {
        final text = translatePostDeeEnglish(code, source);
        expect(
            text,
            contains(
                code == 'vi' ? '123 lượt đăng' : '123 post'));
        expect(
            text, contains(code == 'vi' ? '45 lượt AI' : '45 AI'));
      }
      expect(
          translatePostDeeEnglish(code, deletion),
          contains(code == 'vi'
              ? 'sau khi xóa tài khoản'
              : 'matapos i-delete ang account'));
    }
  });

  test('scheduling limits describe future days rather than days before today',
      () {
    const source =
        'Yes, on a paid plan: Starter up to 10 days ahead, Pro up to 15 days and Business up to 30 days. Basic cannot schedule.';
    final vietnamese = translatePostDeeEnglish('vi', source);
    expect(vietnamese, contains('10 ngày tới'));
    expect(vietnamese, contains('15 ngày tới'));
    expect(vietnamese, contains('30 ngày tới'));
    final filipino = translatePostDeeEnglish('tl', source);
    expect(filipino, contains('10 araw mula ngayon'));
    expect(filipino, contains('15 araw mula ngayon'));
    expect(filipino, contains('30 araw mula ngayon'));
    expect(translatePostDeeEnglish('en', source), source);
  });

  test(
      'pill in store customization describes button shape rather than medicine',
      () {
    expect(translatePostDeeEnglish('vi', 'Pill'), 'Bo tròn hai đầu');
    expect(translatePostDeeEnglish('tl', 'Pill'), 'Hugis kapsula');
    expect(postDeeTextForLocale('th', 'โค้งเต็ม', 'Pill'), 'โค้งเต็ม');
  });

  test('sign-out confirmation is translated for Vietnamese and Filipino', () {
    const title = 'Sign out?';
    const body = "You'll need to sign in again to use PostDee on this phone.";
    for (final code in ['vi', 'tl', 'fil']) {
      expect(translatePostDeeEnglish(code, title), isNot(title));
      expect(translatePostDeeEnglish(code, body), isNot(body));
      expect(translatePostDeeEnglish(code, body), contains('PostDee'));
    }
    expect(translatePostDeeEnglish('en', title), title);
  });
}
