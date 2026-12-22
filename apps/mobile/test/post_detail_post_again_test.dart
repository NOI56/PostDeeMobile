import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';

const _genericFailure =
    'Publishing to this platform failed. Please try again later.';
const _unconfirmedFailure =
    'Publishing result could not be confirmed. Check the platform before trying again.';

PostSummaryResult _post(
        {String status = 'FAILED',
        List<PostPlatformResult> results = const [],
        DateTime? scheduledAt}) =>
    PostSummaryResult(
      id: 'post-again',
      caption: 'แคปชั่นเดิมของร้าน',
      videoS3Key: 'uploads/clip.mp4',
      platforms: const ['TIKTOK', 'YOUTUBE_SHORTS'],
      status: status,
      createdAt: DateTime(2026, 10, 1, 10),
      scheduledAt: scheduledAt,
      platformResults: results,
    );

PostPlatformResult _result(String platform, String status, [String? error]) =>
    PostPlatformResult(
        postId: 'post-again',
        platform: platform,
        status: status,
        errorMessage: error);

void main() {
  final again = find.byKey(const ValueKey('post-detail-post-again'));

  Future<List<PostAgainRequest>> pump(
      WidgetTester tester, PostSummaryResult post,
      {bool withHandler = true,
      Locale locale = const Locale('th'),
      PostDetailReader? loadPost}) async {
    final calls = <PostAgainRequest>[];
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        locale: locale,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate
        ],
        home: PostDetailScreen(
          refreshOnOpen: false,
          post: post,
          loadPost: loadPost,
          onPostAgain:
              withHandler ? (request) async => calls.add(request) : null,
        )));
    await tester.pumpAndSettle();
    return calls;
  }

  Future<void> tapAgain(WidgetTester tester) async {
    await tester.ensureVisible(again);
    await tester.pumpAndSettle();
    await tester.tap(again);
    await tester.pumpAndSettle();
  }

  testWidgets('a fresh successful result cancels the new attempt',
      (tester) async {
    final calls = await pump(
      tester,
      _post(results: [_result('TIKTOK', 'FAILED', _genericFailure)]),
      loadPost: (_) async => _post(status: 'PUBLISHED', results: [
        _result('TIKTOK', 'PUBLISHED'),
        _result('YOUTUBE_SHORTS', 'PUBLISHED')
      ]),
    );
    await tapAgain(tester);
    expect(calls, isEmpty);
    expect(again, findsNothing);
  });

  testWidgets(
      'failed refresh leaves the post visible without opening a new attempt',
      (tester) async {
    final calls = await pump(
      tester,
      _post(results: [_result('TIKTOK', 'FAILED', _genericFailure)]),
      loadPost: (_) async => throw const ApiException('Unavailable'),
    );
    await tapAgain(tester);
    expect(calls, isEmpty);
    expect(find.text('อัปเดตไม่สำเร็จ กำลังแสดงข้อมูลเดิม'), findsOneWidget);
    // That line is at the top of the page, far from this button.
    expect(find.text('เช็กโพสต์นี้ไม่ได้ ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่'),
        findsOneWidget);
  });

  testWidgets('changing owner during refresh cannot carry the old content',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    sessions
        .signIn(const AuthSession(userId: 'old-owner', idToken: 'old-token'));
    final refresh = Completer<PostSummaryResult?>();
    final calls = await pump(
      tester,
      _post(results: [_result('TIKTOK', 'FAILED', _genericFailure)]),
      loadPost: (_) => refresh.future,
    );
    await tester.ensureVisible(again);
    await tester.pumpAndSettle();
    await tester.tap(again);
    await tester.pump();
    sessions
        .signIn(const AuthSession(userId: 'new-owner', idToken: 'new-token'));
    refresh.complete(_post());
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
  });

  testWidgets('an unconfirmed dialog cannot continue after changing owner',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    sessions
        .signIn(const AuthSession(userId: 'old-owner', idToken: 'old-token'));
    final calls = await pump(tester,
        _post(results: [_result('TIKTOK', 'FAILED', _unconfirmedFailure)]));
    await tapAgain(tester);
    sessions
        .signIn(const AuthSession(userId: 'new-owner', idToken: 'new-token'));
    await tester.pump();
    await tester.tap(find.text('ส่งใหม่'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
  });

  testWidgets('a failed channel can be sent again with the same caption',
      (tester) async {
    final calls = await pump(
        tester,
        _post(results: [
          _result('TIKTOK', 'FAILED', _genericFailure),
          _result('YOUTUBE_SHORTS', 'PUBLISHED'),
        ]));

    expect(again, findsOneWidget);
    expect(find.text('ส่งใหม่เฉพาะช่องทางที่ไม่สำเร็จ'), findsOneWidget);
    await tapAgain(tester);

    // The channel that already succeeded is never sent twice.
    expect(calls, hasLength(1));
    expect(calls.single.caption, 'แคปชั่นเดิมของร้าน');
    expect(calls.single.platformApiValues, {'TIKTOK'});
  });

  testWidgets('a post that failed before any channel result resends them all',
      (tester) async {
    final calls = await pump(tester, _post());
    await tapAgain(tester);
    expect(calls.single.platformApiValues, {'TIKTOK', 'YOUTUBE_SHORTS'});
  });

  testWidgets('an unconfirmed result asks before risking a duplicate post',
      (tester) async {
    final calls = await pump(
        tester,
        _post(results: [
          _result('TIKTOK', 'FAILED', _unconfirmedFailure),
          _result('YOUTUBE_SHORTS', 'PUBLISHED'),
        ]));

    await tapAgain(tester);
    expect(find.text('ตรวจช่องทางก่อนส่งใหม่'), findsOneWidget);
    await tester.tap(find.text('ไม่'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);

    await tapAgain(tester);
    await tester.tap(find.text('ส่งใหม่'));
    await tester.pumpAndSettle();
    expect(calls.single.platformApiValues, {'TIKTOK'});
  });

  testWidgets('delivered, pending, and scheduled posts offer no resend',
      (tester) async {
    await pump(
        tester,
        _post(status: 'PUBLISHED', results: [
          _result('TIKTOK', 'PUBLISHED'),
          _result('YOUTUBE_SHORTS', 'PUBLISHED'),
        ]));
    expect(again, findsNothing);

    // One channel failed early, but the other is still being sent.
    await pump(
        tester,
        _post(status: 'PUBLISHING', results: [
          _result('TIKTOK', 'FAILED', _genericFailure),
          _result('YOUTUBE_SHORTS', 'PUBLISHING'),
        ]));
    expect(again, findsNothing);

    await pump(
        tester, _post(status: 'QUEUED', scheduledAt: DateTime(2099, 1, 1, 9)));
    expect(again, findsNothing);
  });

  testWidgets('without a composer to open, the resend action is hidden',
      (tester) async {
    await pump(
        tester, _post(results: [_result('TIKTOK', 'FAILED', _genericFailure)]),
        withHandler: false);
    expect(again, findsNothing);
  });

  testWidgets('the resend action is translated to English', (tester) async {
    await pump(
        tester, _post(results: [_result('TIKTOK', 'FAILED', _genericFailure)]),
        locale: const Locale('en'));
    expect(find.text('Post again to failed channels'), findsOneWidget);
    expect(
        find.text('Keeps your caption. Choose the video again.'),
        findsOneWidget);
  });
}
