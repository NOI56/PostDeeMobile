import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/features/uploader/long_clip_actions.dart';
import 'package:postdee_mobile/features/uploader/uploader_localizations.dart';

import 'support/line_break_expectations.dart';

// These are complete app-owned phrases from the split/group flow. Without an
// explicit entry, generic templates such as "Review {platform}" can accept the
// whole English tail as data and silently produce mixed-language copy.
const _phrases = <(String, String, String, String)>[
  (
    'แบ่งเป็นหลายตอน',
    'Split into parts',
    'Chia thành nhiều phần',
    'Hatiin sa mga bahagi'
  ),
  (
    'โพสต์ครบทั้งคลิป',
    'Post the whole video',
    'Đăng toàn bộ video',
    'I-post ang buong video'
  ),
  (
    'ตัดคลิปให้พอดี',
    'Trim video to fit',
    'Cắt video cho vừa',
    'I-trim ang video para magkasya'
  ),
  (
    'โพสต์ช่วงเดียว',
    'Post one section',
    'Đăng một đoạn',
    'I-post ang isang range'
  ),
  (
    'ตรวจข้อความเดิมและเลือกใช้แคปชั่นเดียวกันทุกตอนก่อนไปต่อ',
    'Review the original captions and choose to use one caption for every part before continuing.',
    'Xem lại các chú thích gốc và chọn dùng một chú thích cho mọi phần trước khi tiếp tục.',
    'Suriin ang mga orihinal na caption at piliing gumamit ng iisang caption sa lahat ng bahagi bago magpatuloy.'
  ),
  (
    'ใช้แคปชั่นหน้านี้กับทุกตอน',
    'Use the captions on this page for every part',
    'Dùng các chú thích trên trang này cho mọi phần',
    'Gamitin ang mga caption sa pahinang ito para sa lahat ng bahagi'
  ),
  (
    'ใช้แคปชั่นร่วม',
    'Use shared caption',
    'Dùng chú thích chung',
    'Gamitin ang caption ng set'
  ),
  (
    'ยืนยันส่งโพสต์',
    'Confirm and send',
    'Xác nhận và gửi',
    'Kumpirmahin at ipadala'
  ),
  // After a split whose parts were cut without the HDR colour conversion.
  (
    'บางช่วงของคลิป HDR นี้ปรับสีไม่สำเร็จ อาจดูซีดกว่าคลิปต้นฉบับ',
    'Colors could not be adjusted in some parts of this HDR clip, so they may look paler than the original.',
    'Không điều chỉnh được màu ở một số phần của clip HDR này, nên chúng có thể trông nhạt hơn bản gốc.',
    'Hindi naayos ang kulay ng ilang bahagi ng HDR clip na ito, kaya maaaring mas maputla ang mga ito kaysa sa orihinal.'
  ),
];

Widget _localized(String code, Widget child) => MaterialApp(
      locale: Locale(code),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: child),
    );

void main() {
  for (final code in ['vi', 'tl']) {
    for (final phrase in _phrases) {
      test('$code translates the complete phrase: ${phrase.$2}', () {
        expect(postDeeTextForLocale(code, phrase.$1, phrase.$2),
            code == 'vi' ? phrase.$3 : phrase.$4);
      });
    }

    testWidgets('$code long-clip box renders both actions and their details',
        (tester) async {
      await tester.pumpWidget(_localized(
          code,
          SingleChildScrollView(
            child: LongClipActions(
                overLengthCount: 1,
                onTrimToFit: () {},
                showSplit: true,
                onSplit: () {}),
          )));
      for (final phrase in _phrases.take(4)) {
        expect(findDisplayText(code == 'vi' ? phrase.$3 : phrase.$4),
            findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('$code keeps unknown caption-like messages verbatim',
        (tester) async {
      late BuildContext context;
      await tester.pumpWidget(_localized(code, Builder(builder: (value) {
        context = value;
        return const SizedBox();
      })));
      for (final raw in const [
        'Review my original caption',
        'Use my caption for every part',
        'ข้อความของฉัน Tiếng Việt Filipino',
      ]) {
        expect(localizeUploaderMessage(context, raw), raw);
      }
    });
  }

  test('the same callsite pairs keep Thai and English unchanged', () {
    for (final phrase in _phrases) {
      expect(postDeeTextForLocale('th', phrase.$1, phrase.$2), phrase.$1);
      expect(postDeeTextForLocale('en', phrase.$1, phrase.$2), phrase.$2);
    }
  });
}
