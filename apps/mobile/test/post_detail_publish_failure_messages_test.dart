import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';

import 'support/line_break_expectations.dart';

// Fixed English reasons the API stores on a failed channel result
// (apps/api/src/modules/postProxy/postProxyPublishing.ts), with the Thai the
// app shows for each.
const _known = {
  'TIKTOK': (
    'TikTok did not accept this post. Check the TikTok account and the video before trying again.',
    'TikTok ไม่รับโพสต์นี้ กรุณาตรวจบัญชี TikTok และคลิปก่อนลองอีกครั้ง'
  ),
  'YOUTUBE_SHORTS': (
    'YouTube did not accept this post. Check the YouTube channel and the video before trying again.',
    'YouTube ไม่รับโพสต์นี้ กรุณาตรวจช่อง YouTube และคลิปก่อนลองอีกครั้ง'
  ),
  'INSTAGRAM_REELS': (
    'Instagram did not accept this post. Check the Instagram account and the video before trying again.',
    'Instagram ไม่รับโพสต์นี้ กรุณาตรวจบัญชี Instagram และคลิปก่อนลองอีกครั้ง'
  ),
  'FACEBOOK_REELS': (
    'Facebook did not accept this post. Check the Facebook Page and the video before trying again.',
    'Facebook ไม่รับโพสต์นี้ กรุณาตรวจเพจ Facebook และคลิปก่อนลองอีกครั้ง'
  ),
};
const _prepared = (
  'This post could not be prepared for publishing. Check the video and the post settings before trying again.',
  'เตรียมโพสต์นี้เพื่อส่งไม่สำเร็จ กรุณาตรวจคลิปและการตั้งค่าโพสต์ก่อนลองอีกครั้ง'
);
const _media = (
  'The video could not be processed for publishing. Export the video again before trying again.',
  'PostDee เตรียมคลิปนี้เพื่อโพสต์ไม่ได้ บันทึกคลิปใหม่จากแอปตัดต่อ แล้วลองอีกครั้ง'
);
// The English the app shows for server reasons it words in its own way.
const _mediaShown = (
  'PostDee could not prepare this video for posting. Save it again from your editing app, then try again.',
  'PostDee เตรียมคลิปนี้เพื่อโพสต์ไม่ได้ บันทึกคลิปใหม่จากแอปตัดต่อ แล้วลองอีกครั้ง'
);
const _unconfirmedShown = (
  'The result could not be confirmed. Check the channel before trying again.',
  'ยังยืนยันผลการโพสต์ไม่ได้ กรุณาตรวจสอบช่องทางนี้ก่อนลองใหม่ เพื่อป้องกันโพสต์ซ้ำ'
);
const _lost = (
  'This post was not sent. Post it again.',
  'โพสต์นี้ไม่ได้ถูกส่ง กรุณาโพสต์อีกครั้ง'
);
// YouTube refused the upload because an upload limit was reached; the API
// returns the channel's post credit with it.
const _youTubeLimit = (
  'The YouTube upload limit was reached, so this video was not posted. This is not a problem with your video. Try again later.',
  'YouTube ถึงขีดจำกัดการอัปโหลดแล้ว คลิปนี้จึงยังไม่ได้โพสต์ ไม่ใช่ปัญหาที่คลิปของคุณ กรุณาลองใหม่ภายหลัง'
);
// PostDee's own TikTok app: TikTok refused because the account reached its
// daily posting limit; the API returns the channel's post credit with it.
const _tikTokDailyLimit = (
  "TikTok's daily posting limit for this account was reached, so this video was not posted. This is not a problem with your video. Try again tomorrow.",
  'บัญชีนี้โพสต์ TikTok ครบจำนวนต่อวันแล้ว คลิปนี้จึงยังไม่ได้โพสต์ ไม่ใช่ปัญหาที่คลิปของคุณ กรุณาลองใหม่พรุ่งนี้'
);
// A chosen privacy TikTok no longer offers, and other settings TikTok refused.
const _tikTokOptionsChanged = (
  'TikTok publishing options changed. Review the account and publishing settings before trying again.',
  'สิทธิ์หรือตัวเลือกการโพสต์ TikTok เปลี่ยนไป กรุณาเปิดการตั้งค่าช่องทางและทบทวนก่อนลองอีกครั้ง'
);
const _unconfirmed = (
  'Publishing result could not be confirmed. Check the platform before trying again.',
  'ยังยืนยันผลการโพสต์ไม่ได้ กรุณาตรวจสอบช่องทางนี้ก่อนลองใหม่ เพื่อป้องกันโพสต์ซ้ำ'
);
const _reconnect = (
  'Not sent: this account needs to be connected again. Reconnect it on the Connect channels screen, then post again.',
  'ไม่ได้ส่ง: บัญชีนี้หลุดการเชื่อมต่อ เชื่อมต่ออีกครั้งในหน้า "เชื่อมต่อช่องทาง" แล้วส่งใหม่'
);
const _generic = (
  'Publishing to this platform failed. Please try again later.',
  'โพสต์ไปยังช่องทางนี้ไม่สำเร็จ กรุณาลองใหม่ภายหลัง'
);

String _copy(String language, (String, String) copy) =>
    postDeeTextForLocale(language, copy.$2, copy.$1);

String _reason(String language) =>
    postDeeTextForLocale(language, 'สาเหตุ', 'Reason');

const _refundedLine = (
  'The post credit for this channel was returned.',
  'คืนเครดิตโพสต์ของช่องทางนี้แล้ว'
);

PostSummaryResult _failed(Map<String, String> errors,
        {Set<String> refunded = const {}}) =>
    PostSummaryResult(
      id: 'failed-post',
      caption: 'คลิปที่ส่งไม่สำเร็จ',
      videoS3Key: 'uploads/failed.mp4',
      platforms: errors.keys.toList(),
      status: 'FAILED',
      createdAt: DateTime(2030, 11, 3, 10),
      platformResults: [
        for (final entry in errors.entries)
          PostPlatformResult(
              postId: 'failed-post',
              platform: entry.key,
              status: 'FAILED',
              errorMessage: entry.value,
              refunded: refunded.contains(entry.key)),
      ],
    );

Widget _app(Widget home, String language) => MaterialApp(
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

Future<void> _open(
    WidgetTester tester, Map<String, String> errors, String language,
    {Set<String> refunded = const {}}) async {
  tester.view.physicalSize = const Size(430, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app(
      PostDetailScreen(
          post: _failed(errors, refunded: refunded), refreshOnOpen: false),
      language));
  await tester.pumpAndSettle();
}

void main() {
  test('every new reason has Vietnamese and Filipino copy', () {
    for (final english in [
      for (final copy in _known.values) copy.$1,
      _prepared.$1,
      _mediaShown.$1,
      _unconfirmedShown.$1,
      _lost.$1,
      _youTubeLimit.$1,
      _tikTokDailyLimit.$1,
      _reconnect.$1,
      socialAccountReconnectRequiredEnglishMessage,
      'Reconnect account',
      _refundedLine.$1,
    ]) {
      for (final language in ['vi', 'tl', 'ja']) {
        final translated = translatePostDeeEnglish(language, english);
        expect(translated, isNot(english), reason: '$language: $english');
        expect(translated, isNot(contains('PostProxy')));
        expect(translated, isNot(contains('PostPeer')));
      }
    }
  });

  test('creating a post for an account to reconnect explains itself', () {
    const error = ApiException('raw provider text',
        statusCode: 409, code: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED');
    expect(apiErrorMessage(error, languageCode: 'th'),
        socialAccountReconnectRequiredMessage);
    expect(apiErrorMessage(error, languageCode: 'en'),
        socialAccountReconnectRequiredEnglishMessage);
    for (final language in ['vi', 'tl']) {
      expect(
          apiErrorMessage(error, languageCode: language),
          translatePostDeeEnglish(
              language, socialAccountReconnectRequiredEnglishMessage));
    }
    expect(
        localizeApiErrorMessage(socialAccountReconnectRequiredMessage, 'en'),
        socialAccountReconnectRequiredEnglishMessage);
  });

  for (final language in ['th', 'en', 'vi', 'tl']) {
    testWidgets('$language: fixed channel reasons are shown in the app language',
        (tester) async {
      await _open(
          tester,
          {for (final entry in _known.entries) entry.key: entry.value.$1},
          language);
      for (final copy in _known.values) {
        expect(find.text('${_reason(language)}: ${_copy(language, copy)}'),
            findsOneWidget);
      }
      if (language == 'th') {
        expect(find.textContaining('did not accept'), findsNothing);
      }
    });

    testWidgets('$language: prepare, video, unconfirmed and unknown reasons',
        (tester) async {
      await _open(
          tester,
          {
            'TIKTOK': _prepared.$1,
            'YOUTUBE_SHORTS': _media.$1,
            'INSTAGRAM_REELS': _unconfirmed.$1,
            'FACEBOOK_REELS': 'Something the app does not know yet.',
          },
          language);
      for (final copy in [_prepared, _mediaShown, _unconfirmedShown]) {
        expect(find.text('${_reason(language)}: ${_copy(language, copy)}'),
            findsOneWidget);
      }
      if (language == 'th') {
        // Unknown English reasons fall back to the generic Thai text.
        expect(find.text('${_reason(language)}: ${_generic.$2}'),
            findsOneWidget);
      }
    });

    testWidgets('$language: a post the publishing service lost says it was not sent',
        (tester) async {
      await _open(tester, {'TIKTOK': _lost.$1}, language, refunded: {'TIKTOK'});
      expect(find.text('${_reason(language)}: ${_copy(language, _lost)}'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('post-detail-refunded-TIKTOK')),
          findsOneWidget);
    });

    testWidgets(
        '$language: a YouTube upload limit says the video was fine and shows the returned credit',
        (tester) async {
      await _open(tester, {'YOUTUBE_SHORTS': _youTubeLimit.$1}, language,
          refunded: {'YOUTUBE_SHORTS'});
      expect(
          find.text('${_reason(language)}: ${_copy(language, _youTubeLimit)}'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('post-detail-refunded-YOUTUBE_SHORTS')),
          findsOneWidget);
      if (language == 'th') {
        expect(find.textContaining('upload limit'), findsNothing);
      }
    });

    testWidgets('$language: a returned post credit is named under its channel',
        (tester) async {
      await _open(
          tester,
          {
            'TIKTOK': _prepared.$1,
            'YOUTUBE_SHORTS': _known['YOUTUBE_SHORTS']!.$1,
          },
          language,
          refunded: {'TIKTOK'});
      final line = find.byKey(const ValueKey('post-detail-refunded-TIKTOK'));
      expect(line, findsOneWidget);
      expect(
          find.descendant(
              of: line,
              matching: findDisplayText(_copy(language, _refundedLine)),
              matchRoot: true),
          findsOneWidget);
      if (language == 'th') expectWordOnOneLine(tester, line, 'ช่องทาง');
      // The reason stays, and the line follows it.
      final reason =
          find.text('${_reason(language)}: ${_copy(language, _prepared)}');
      expect(reason, findsOneWidget);
      expect(tester.getTopLeft(line).dy,
          greaterThan(tester.getTopLeft(reason).dy));
      // A platform that really tried and refused keeps its credit spent.
      expect(find.byKey(const ValueKey('post-detail-refunded-YOUTUBE_SHORTS')),
          findsNothing);
      expect(findDisplayText(_copy(language, _refundedLine)), findsOneWidget);
    });

    testWidgets('$language: an account to reconnect offers Connect channels',
        (tester) async {
      await _open(
          tester, {'TIKTOK': 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED'}, language);
      expect(find.text('${_reason(language)}: ${_copy(language, _reconnect)}'),
          findsOneWidget);
      expect(find.textContaining('SOCIAL_ACCOUNT_RECONNECT_REQUIRED'),
          findsNothing);
      final reconnect =
          find.byKey(const ValueKey('post-detail-reconnect-TIKTOK'));
      expect(reconnect, findsOneWidget);
      expect(
          find.descendant(
              of: reconnect,
              matching: find.text(postDeeTextForLocale(
                  language, 'เชื่อมต่อบัญชีใหม่', 'Reconnect account'))),
          findsOneWidget);
      // Reviewing cannot fix it, so the review action is not offered.
      expect(find.byKey(const ValueKey('post-detail-review-TIKTOK')),
          findsNothing);
      if (language == 'th') {
        await tester.tap(reconnect);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(ConnectionsScreen), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }

  for (final language in ['th', 'en', 'vi', 'tl', 'ja']) {
    testWidgets(
        "$language: TikTok's daily limit and changed options from PostDee's own TikTok app",
        (tester) async {
      await _open(
          tester,
          {
            'TIKTOK': _tikTokDailyLimit.$1,
            'YOUTUBE_SHORTS': _tikTokOptionsChanged.$1,
          },
          language,
          refunded: {'TIKTOK'});
      for (final copy in [_tikTokDailyLimit, _tikTokOptionsChanged]) {
        if (language != 'th' && language != 'en') {
          expect(_copy(language, copy), isNot(copy.$1), reason: language);
        }
        expect(find.text('${_reason(language)}: ${_copy(language, copy)}'),
            findsOneWidget);
      }
      expect(find.byKey(const ValueKey('post-detail-refunded-TIKTOK')),
          findsOneWidget);
      if (language == 'th') {
        expect(find.textContaining('daily posting limit'), findsNothing);
      }
    });
  }
}
