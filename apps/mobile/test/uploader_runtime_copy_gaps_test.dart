import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/clip_split_prompt.dart';
import 'package:postdee_mobile/features/uploader/uploader_localizations.dart';

// These are complete app-owned phrases from the split/group flow. Without an
// explicit entry, generic templates such as "Review {platform}" can accept the
// whole English tail as data and silently produce mixed-language copy.
const _phrases = <(String, String, String, String)>[
  (
    'เลือกแบ่งเฉพาะช่องทางที่จะลงได้ ช่องทางที่รับความยาวนี้ได้ยังใช้คลิปเต็ม',
    'Choose only the channels you want to post to. Channels that accept this duration can keep the full video.',
    'Chỉ chọn các kênh bạn muốn đăng lên. Các kênh cho phép thời lượng này vẫn có thể dùng toàn bộ video.',
    'Piliin lang ang mga channel kung saan mo gustong mag-post. Puwede pa ring gamitin ang buong video sa mga channel na pinapayagan ang haba nito.'
  ),
  (
    'ดูแผนแบ่งคลิป',
    'Review split plan',
    'Xem lại kế hoạch chia video',
    'Suriin ang plano ng paghati ng video'
  ),
  (
    'ตรวจข้อความเดิมและเลือกใช้แคปชั่นเดียวกันทุกตอนก่อนไปต่อ',
    'Review the original captions and choose one caption per channel before continuing.',
    'Xem lại các chú thích gốc và chọn một chú thích cho mỗi kênh trước khi tiếp tục.',
    'Suriin ang mga orihinal na caption at pumili ng isang caption para sa bawat channel bago magpatuloy.'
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
    'Gamitin ang caption para sa buong set'
  ),
  (
    'ยืนยันส่งโพสต์',
    'Confirm posts',
    'Xác nhận gửi bài đăng',
    'Kumpirmahin ang pagpapadala ng mga post'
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

    testWidgets('$code split prompt renders complete guidance and action',
        (tester) async {
      await tester.pumpWidget(_localized(
          code,
          SingleChildScrollView(
            child: ClipSplitPrompt(
              exceededPlatforms: const [SocialPlatform.youtubeShorts],
              onOpen: () {},
            ),
          )));
      for (final phrase in _phrases.take(2)) {
        expect(find.text(code == 'vi' ? phrase.$3 : phrase.$4), findsOneWidget);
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
