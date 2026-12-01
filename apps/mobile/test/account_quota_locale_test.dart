import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';

void main() {
  test(
      'Vietnamese quota copy prioritizes the monthly allowance without implying rollover',
      () {
    // Account shows these as two lines (owner decision 2026-12-01).
    const expiry = 'Purchased credits do not expire';
    const order = 'Monthly credits are used first';
    expect(translatePostDeeEnglish('vi', expiry), 'Lượt mua thêm không hết hạn');
    expect(translatePostDeeEnglish('vi', order), 'Ưu tiên dùng lượt hằng tháng');
    for (final message in [expiry, order]) {
      expect(translatePostDeeEnglish('vi', message),
          isNot(contains('tháng trước')));
      expect(translatePostDeeEnglish('en', message), message);
    }
  });
}
