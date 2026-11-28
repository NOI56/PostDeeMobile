import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';

/// Vietnamese readers take "tín dụng" for a bank loan and "hạn mức" for a
/// credit limit. PostDee credits are counted uses, so the catalogs call them
/// "lượt" ("lượt đăng", "lượt AI") everywhere (copy review 2026-11-28).
void main() {
  test('Vietnamese copy never uses banking words for credits', () {
    const bankingWords = ['tín dụng', 'hạn mức', 'số dư', 'nạp thêm'];
    final offenders = <String>[];
    for (final entry in postDeeUiTranslations.entries) {
      final vietnamese = entry.value.$1.toLowerCase();
      for (final word in bankingWords) {
        if (vietnamese.contains(word)) {
          offenders.add('${entry.key} -> ${entry.value.$1}');
        }
      }
    }
    expect(offenders, isEmpty);
  });

  test('credit lines translate with the counted-use word', () {
    expect(translatePostDeeEnglish('vi', '3 post credits left'),
        'Còn 3 lượt đăng');
    expect(translatePostDeeEnglish('vi', '+ 8 purchased credits'),
        '+ 8 lượt mua thêm');
    expect(translatePostDeeEnglish('tl', '+ 8 purchased credits'),
        '+ 8 biniling credit');
  });
}
