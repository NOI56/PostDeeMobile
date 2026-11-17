import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';

void main() {
  test('credit balances name both units, including before account deletion',
      () {
    const balance = 'Credits remaining: 123 post units · 45 AI caption credits';
    const deletion =
        'You have purchased credits remaining: 123 post units · 45 AI caption credits. These credits cannot be used after account deletion. Review them before confirming.';
    for (final code in ['vi', 'tl', 'fil']) {
      for (final source in [balance, deletion]) {
        final text = translatePostDeeEnglish(code, source);
        expect(
            text,
            contains(
                code == 'vi' ? '123 tín dụng đăng bài' : '123 post credit'));
        expect(
            text, contains(code == 'vi' ? '45 tín dụng AI' : '45 AI credit'));
      }
      expect(
          translatePostDeeEnglish(code, deletion),
          contains(code == 'vi'
              ? 'sau khi xóa tài khoản'
              : 'matapos tanggalin ang account'));
    }
  });

  test('scheduling limits describe future days rather than days before today',
      () {
    const source =
        'Starter lets you schedule up to 14 days ahead, and Pro up to 30 days.';
    final vietnamese = translatePostDeeEnglish('vi', source);
    expect(vietnamese, contains('14 ngày tới'));
    expect(vietnamese, contains('30 ngày tới'));
    final filipino = translatePostDeeEnglish('tl', source);
    expect(filipino, contains('14 araw mula ngayon'));
    expect(filipino, contains('30 araw mula ngayon'));
    expect(translatePostDeeEnglish('en', source), source);
  });

  test('account setup does not imply a live broadcast feature', () {
    const source = 'Connect your email before using live features.';
    expect(translatePostDeeEnglish('vi', source),
        'Liên kết email trước khi bắt đầu sử dụng.');
    expect(translatePostDeeEnglish('tl', source),
        'Ikonekta ang email mo bago simulang gamitin ang app.');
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
