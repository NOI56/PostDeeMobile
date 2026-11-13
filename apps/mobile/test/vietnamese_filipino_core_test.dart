import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';

void main() {
  test('Vietnamese and Filipino API notices do not fall back to English', () {
    expect(localizeApiErrorMessage(apiTimeoutMessage, 'vi'),
        'Yêu cầu mất quá nhiều thời gian. Vui lòng thử lại.');
    expect(localizeApiErrorMessage(apiTimeoutMessage, 'tl'),
        'Masyadong matagal ang tugon. Subukan muli.');
    expect(localizeApiErrorMessage('Home', 'vi'), 'Home');
  });

  test('new locales have their own Gregorian date labels', () {
    final value = DateTime(2026, 11, 13, 17, 42);
    expect(postDeeDate(value, languageCode: 'vi'), '13 Thg 11 2026');
    expect(postDeeDate(value, languageCode: 'tl'), '13 Nob 2026');
    expect(postDeeDateTime(value, languageCode: 'fil'), '13 Nob 2026 · 17:42');
  });

  test('only known app copy is translated; template data is kept verbatim', () {
    expect(translatePostDeeEnglish('vi', 'Step 2 of 3'), 'Bước 2/3');
    expect(translatePostDeeEnglish('fil', 'Step 2 of 3'), 'Hakbang 2 sa 3');
    const ownerText = r'ร้านคุณ Mai: สินค้า mới {count} \$100';
    expect(translatePostDeeEnglish('vi', ownerText), ownerText);
    expect(translatePostDeeEnglish('tl', ownerText), ownerText);
    expect(translatePostDeeEnglish('en', 'Step 2 of 3'), 'Step 2 of 3');
    expect(postDeeTextForLocale('th', 'ภาษา', 'Language'), 'ภาษา');
    expect(translatePostDeeEnglish('vi', 'Removed “Home” from the draft.'),
        'Đã xóa “Home” khỏi bản nháp.');
    expect(
        translatePostDeeEnglish(
            'tl', r'Removed “{count} Home $100” from the draft.'),
        r'Inalis ang “{count} Home $100” sa draft.');
  });

  test('all translated templates retain exactly their declared placeholders',
      () {
    final placeholder = RegExp(r'\{([A-Za-z][A-Za-z0-9_]*)\}');
    Set<String> names(String value) =>
        placeholder.allMatches(value).map((match) => match.group(1)!).toSet();
    for (final entry in postDeeUiTranslations.entries) {
      expect(entry.value.$1.trim(), isNotEmpty, reason: entry.key);
      expect(entry.value.$2.trim(), isNotEmpty, reason: entry.key);
      expect(names(entry.value.$1), names(entry.key),
          reason: 'Vietnamese: ${entry.key}');
      expect(names(entry.value.$2), names(entry.key),
          reason: 'Filipino: ${entry.key}');
    }
  });

  testWidgets('native Material dialogs support Vietnamese and Tagalog',
      (tester) async {
    for (final code in ['vi', 'tl']) {
      await tester.pumpWidget(MaterialApp(
          locale: Locale(code),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate
          ],
          home: Builder(
              builder: (context) =>
                  Text(postDeeText(context, 'ภาษา', 'Language')))));
      await tester.pumpAndSettle();
      expect(find.text(code == 'vi' ? 'Ngôn ngữ' : 'Wika'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
