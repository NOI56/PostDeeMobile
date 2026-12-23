import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/features/legal/postdee_legal_translations.dart';

void main() {
  test('disconnect warning says scheduled posts are not sent and credits '
      'come back', () {
    const message =
        'PostDee cannot post to this channel until you connect it again. '
        'Posts scheduled on this channel will not be sent, and their credits '
        'come back. If you connect it again later, check Calendar and schedule '
        'again the posts that were not sent.';
    final vietnamese = translatePostDeeEnglish('vi', message);
    final filipino = translatePostDeeEnglish('tl', message);

    expect(vietnamese, contains('sẽ không được gửi và được hoàn lại lượt đăng'));
    expect(filipino, contains('ibabalik ang credit nila'));
    expect(vietnamese, contains('cho đến khi bạn kết nối lại'));
    expect(filipino, contains('hangga’t hindi mo ito ikinokonekta muli'));
  });

  test('phone verification names the number and preserves its free allowance',
      () {
    for (final code in ['tl', 'fil']) {
      final message = translatePostDeeEnglish(
          code, 'Verify your phone to get 3 free post units per month');
      expect(message, contains('phone number'));
      expect(message, contains('3 libreng post credit bawat buwan'));
    }
  });

  test('latest-post list heading does not become one post status', () {
    expect(PostDeeLocalizations.lookup(const Locale('vi')).homeLatestPostStatus,
        'Bài đăng mới nhất');
    expect(PostDeeLocalizations.lookup(const Locale('tl')).homeLatestPostStatus,
        'Mga pinakabagong post');
  });

  test('privacy copy keeps verified contact fields and deletion caveats clear',
      () {
    final vietnamese = postDeeLegalBody('Privacy policy', 'vi')!;
    final filipino = postDeeLegalBody('Privacy policy', 'tl')!;

    expect(vietnamese,
        contains('trạng thái xác minh của địa chỉ email và số điện thoại'));
    expect(filipino,
        contains('kung verified ang email address at numero ng telepono mo'));
    expect(filipino,
        contains('petsa ng pagtatapos ng kasalukuyang subscription period'));
    expect(vietnamese,
        contains('Xóa tài khoản không hủy đăng ký App Store hoặc Google Play'));
    expect(
        filipino,
        contains(
            'Hindi kinakansela ng pagbura ng account ang App Store o Google Play subscription mo'));
    expect(vietnamese, contains('tối đa 20 tin nhắn'));
    expect(filipino, contains('hanggang 20 pinakahuling mensahe'));
    expect(vietnamese, contains('5 bài đăng gần nhất'));
    expect(filipino, contains('5 pinakahuling post'));
  });

  test('privacy copy states the 7-day file deletion and the kept post still',
      () {
    final vietnamese = postDeeLegalBody('Privacy policy', 'vi')!;
    final filipino = postDeeLegalBody('Privacy policy', 'tl')!;

    expect(vietnamese, contains('khoảng 7 ngày sau khi bài đăng hoàn tất'));
    expect(filipino, contains('mga 7 araw matapos makumpleto ang post'));
    expect(vietnamese,
        contains('được lưu cho đến khi tài khoản bị xóa'));
    expect(filipino, contains('iniingatan hanggang mabura ang account'));
    // The old promises no longer hold: the post still is uploaded.
    expect(vietnamese, isNot(contains('Không bảo đảm tệp sẽ được xóa')));
    expect(vietnamese, isNot(contains('Các ảnh này không được gửi đi đâu')));
    expect(filipino, isNot(contains('Hindi garantisado ang pagbura')));
    expect(filipino,
        isNot(contains('Hindi ipinapadala ang mga ito kahit saan')));
  });
}
