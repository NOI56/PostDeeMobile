import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';

const _messages = {
  'Video cleanup failed. Please try again later.':
      'เตรียมคลิปไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
  'Captions must not exceed 12000 characters. Shorten the caption before posting.':
      'แคปชั่นต้องไม่เกิน 12000 ตัวอักษร กรุณาย่อแคปชั่นก่อนโพสต์',
  'YouTube descriptions cannot contain < or >. Edit the caption before posting.':
      'คำอธิบาย YouTube ห้ามมี < หรือ > กรุณาแก้แคปชั่นก่อนโพสต์',
  'YouTube descriptions must not exceed 5000 UTF-8 bytes. Shorten the caption before posting.':
      'แคปชั่นยาวเกินที่ YouTube รับได้ กรุณาย่อแคปชั่นก่อนโพสต์',
  'Instagram captions must not exceed 2200 characters. Shorten the caption before posting.':
      'แคปชั่น Instagram ยาวได้ไม่เกิน 2,200 ตัวอักษร กรุณาย่อแคปชั่นก่อนโพสต์',
  'Facebook captions must not exceed 63206 characters. Shorten the caption before posting.':
      'แคปชั่น Facebook ยาวได้ไม่เกิน 63,206 ตัวอักษร กรุณาย่อแคปชั่นก่อนโพสต์',
  'Threads posts must not exceed 500 characters. Shorten the Threads caption before posting.':
      'แคปชั่น Threads ยาวได้ไม่เกิน 500 ตัวอักษร กรุณาย่อแคปชั่น Threads ก่อนโพสต์',
  'Threads is not available yet': 'Threads ยังใช้ไม่ได้',
  "TikTok's daily posting limit for this account was reached, so this video was not posted. This is not a problem with your video. Try again tomorrow.":
      'วันนี้บัญชี TikTok นี้โพสต์ครบจำนวนที่ TikTok กำหนดแล้ว คลิปนี้จึงยังไม่ได้โพสต์ ไม่ใช่ปัญหาที่คลิปของคุณ ลองใหม่พรุ่งนี้',
  'A new public failure reason.':
      'โพสต์ไปยังช่องทางนี้ไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
};

// Server reasons whose English the app words in its own way.
const _englishShown = {
  'Video cleanup failed. Please try again later.':
      'Could not prepare the video. Please try again later.',
  'YouTube descriptions must not exceed 5000 UTF-8 bytes. Shorten the caption before posting.':
      'The caption is too long for YouTube. Shorten it before posting.',
  'Instagram captions must not exceed 2200 characters. Shorten the caption before posting.':
      'Instagram captions can have up to 2,200 characters. Shorten the caption before posting.',
  'Facebook captions must not exceed 63206 characters. Shorten the caption before posting.':
      'Facebook captions can have up to 63,206 characters. Shorten the caption before posting.',
  'Threads posts must not exceed 500 characters. Shorten the Threads caption before posting.':
      'Threads captions can have up to 500 characters. Shorten the Threads caption before posting.',
};

Widget _app(String language, String message) => MaterialApp(
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: PostDetailScreen(
        refreshOnOpen: false,
        post: PostSummaryResult(
          id: 'failed-post',
          caption: 'User caption ข้อความของผู้ใช้',
          videoS3Key: '',
          platforms: const ['YOUTUBE_SHORTS'],
          status: 'FAILED',
          createdAt: DateTime(2026, 11, 12),
          platformResults: [
            PostPlatformResult(
              postId: 'failed-post',
              platform: 'YOUTUBE_SHORTS',
              status: 'FAILED',
              errorMessage: message,
            ),
          ],
        ),
      ),
    );

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner', idToken: 'token')));
  tearDown(PostDeeAuthSessionStore.instance.clear);

  for (final language in ['th', 'en']) {
    for (final entry in _messages.entries) {
      testWidgets('$language post failure: ${entry.key}', (tester) async {
        await tester.pumpWidget(_app(language, entry.key));
        await tester.pumpAndSettle();
        final expected = language == 'th'
            ? entry.value
            : _englishShown[entry.key] ?? entry.key;
        expect(
            find.text('${language == 'th' ? 'สาเหตุ' : 'Reason'}: $expected'),
            findsOneWidget);
        expect(find.text('User caption ข้อความของผู้ใช้'), findsOneWidget);
        if (language == 'th') {
          expect(find.textContaining(entry.key), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('English unknown Thai failure uses the English notice fallback',
      (tester) async {
    await tester.pumpWidget(_app('en', 'ข้อความผิดพลาดใหม่จากเซิร์ฟเวอร์'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Reason: Could not post to this channel. Please try again later.'),
        findsOneWidget);
    expect(
        find.textContaining('ข้อความผิดพลาดใหม่จากเซิร์ฟเวอร์'), findsNothing);
  });
}
