import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/features/legal/postdee_legal_translations.dart';

void main() {
  test('disconnect warning refers to submitted post requests, not employment',
      () {
    const message =
        'PostDee cannot send new posts to this channel until you reconnect. '
        'Scheduled posts may fail. Review the calendar and cancel any posts '
        'you no longer need. Disconnecting does not cancel jobs already submitted.';
    final vietnamese = translatePostDeeEnglish('vi', message);
    final filipino = translatePostDeeEnglish('tl', message);

    expect(vietnamese,
        contains('không hủy các yêu cầu đăng bài đã gửi vào hệ thống'));
    expect(
        filipino,
        contains(
            'Hindi kinakansela ng pagdiskonekta ang mga kahilingang mag-post na naisumite na sa system'));
    expect(filipino, isNot(contains('trabaho')));
    expect(vietnamese, contains('cho đến khi bạn kết nối lại'));
    expect(filipino, contains('hangga’t hindi mo ito ikinokonekta muli'));
  });

  test('phone verification names the number and preserves its free allowance',
      () {
    for (final code in ['tl', 'fil']) {
      final message = translatePostDeeEnglish(
          code, 'Verify your phone to get 3 free post units per month');
      expect(message, contains('numero ng telepono'));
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
