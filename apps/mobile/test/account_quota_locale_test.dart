import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';

void main() {
  test(
      'Vietnamese quota copy prioritizes the monthly allowance without implying rollover',
      () {
    const shortCopy =
        'Purchased credits do not expire · Monthly credits are used first';
    const fullCopy = '$shortCopy · No automatic renewal';
    for (final message in [shortCopy, fullCopy]) {
      final translated = translatePostDeeEnglish('vi', message);
      expect(translated, contains('Lượt mua thêm không hết hạn'));
      expect(translated, contains('Ưu tiên dùng lượt hằng tháng'));
      expect(translated, isNot(contains('tháng trước')));
      expect(translatePostDeeEnglish('en', message), message);
    }
    expect(translatePostDeeEnglish('vi', fullCopy),
        contains('Không tự động gia hạn'));
  });
}
