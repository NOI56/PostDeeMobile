import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/support/support_chat_screen.dart';

const _owner = 'loading-skeletons-owner';
final _now = DateTime(2026, 11, 14, 10, 30);

Finder _key(String value) => find.byKey(ValueKey(value));

PostSummaryResult _post({
  String id = 'skeleton-post',
  String caption = 'Short caption',
  String status = 'PUBLISHED',
  List<String> platforms = const ['YOUTUBE_SHORTS'],
}) =>
    PostSummaryResult(
      id: id,
      caption: caption,
      videoS3Key: '',
      platforms: platforms,
      status: status,
      createdAt: DateTime(2026, 11, 13, 18, 5),
      platformResults: [
        for (final platform in platforms)
          PostPlatformResult(postId: id, platform: platform, status: status),
      ],
    );

Widget _app(
  Widget home, {
  Locale locale = const Locale('en'),
  double scale = 1,
  bool dark = false,
  bool reduceMotion = false,
}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: home,
  );
}

String? _regionLabel(WidgetTester tester, String key) => tester
    .widget<Semantics>(find
        .descendant(of: _key(key), matching: find.byType(Semantics))
        .first)
    .properties
    .label;

SupportChatScreen _chat(Future<SupportChatResult> Function() load) =>
    SupportChatScreen(
      loadChat: ({String? after}) => after == null
          ? load()
          : Future.value(const SupportChatResult(messages: [])),
      sendMessage: ({required String id, required String body}) async =>
          SupportMessageResult(
              id: id, sender: 'MEMBER', body: body, createdAt: _now),
      loadServiceStatus: () async => const [],
      pollInterval: const Duration(days: 1),
      now: () => _now,
    );

SupportChatResult _chatResult() => SupportChatResult(messages: [
      SupportMessageResult(
          id: 'm1',
          sender: 'MEMBER',
          body: 'My post did not reach TikTok.',
          createdAt: _now.subtract(const Duration(minutes: 3))),
      SupportMessageResult(
          id: 'm2',
          sender: 'TEAM',
          body: 'We are checking it now.',
          createdAt: _now.subtract(const Duration(minutes: 2))),
    ]);

void _phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: _owner, idToken: 'fixture')));
  tearDown(PostDeeAuthSessionStore.instance.clear);
  tearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));

  testWidgets('All posts shows a skeleton only before its first rows',
      (tester) async {
    var reads = 0;
    final first = Completer<List<PostSummaryResult>>();
    final second = Completer<List<PostSummaryResult>>();
    await tester.pumpWidget(_app(
        PostsScreen(loadPosts: () {
          reads++;
          return reads == 1 ? first.future : second.future;
        }),
        reduceMotion: true));
    await tester.pump();

    expect(_key('posts-loading'), findsOneWidget);
    expect(_regionLabel(tester, 'posts-loading'), 'Loading posts');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('No posts yet'), findsNothing);
    expect(_key('posts-status-filter'), findsOneWidget);
    expect(_key('posts-platform-filter'), findsOneWidget);
    expect(_key('posts-date-filter'), findsOneWidget);

    first.complete([_post()]);
    await tester.pumpAndSettle();
    expect(_key('posts-loading'), findsNothing);
    expect(_key('all-post-skeleton-post'), findsOneWidget);

    // Pull to refresh with rows on screen keeps the rows.
    await tester.fling(
        find.byType(CustomScrollView), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(reads, 2);
    expect(_key('posts-loading'), findsNothing);
    expect(_key('all-post-skeleton-post'), findsOneWidget);
    second.complete([_post()]);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(_key('posts-loading'), findsNothing);
    await _unmount(tester);
  });

  testWidgets('All posts skeleton rows match a real one-line row',
      (tester) async {
    final load = Completer<List<PostSummaryResult>>();
    await tester.pumpWidget(_app(PostsScreen(loadPosts: () => load.future),
        reduceMotion: true));
    await tester.pump();
    final skeletonRow = tester.getRect(_key('posts-loading-row-0'));
    final skeletonGroup = tester.getRect(_key('posts-loading-group'));

    load.complete([_post(caption: 'One line')]);
    await tester.pumpAndSettle();
    final realRow = tester.getRect(_key('all-post-skeleton-post'));

    expect(skeletonRow.height, closeTo(realRow.height, 2));
    expect(skeletonGroup.left, closeTo(realRow.left, 0.5));
    expect(skeletonGroup.right, closeTo(realRow.right, 0.5));
    await _unmount(tester);
  });

  testWidgets('Post details skeleton keeps the preview and title in place',
      (tester) async {
    final load = Completer<PostSummaryResult?>();
    await tester.pumpWidget(_app(
        PostDetailLoaderScreen(postId: 'p1', loadPost: (_) => load.future),
        reduceMotion: true));
    await tester.pump();
    expect(_key('post-detail-loading'), findsOneWidget);
    expect(_regionLabel(tester, 'post-detail-loading'), 'Loading post details');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final skeletonPreview = tester.getRect(_key('post-detail-loading-preview'));
    final titleBefore = tester.getRect(find.text('Post details'));

    load.complete(_post(
        id: 'p1', platforms: const ['TIKTOK', 'YOUTUBE_SHORTS']));
    await tester.pumpAndSettle();
    expect(_key('post-detail-loading'), findsNothing);
    final preview = find.byKey(const ValueKey('post-detail-preview')).evaluate().isNotEmpty
        ? _key('post-detail-preview')
        : _key('post-detail-preview-unavailable');
    final realPreview = tester.getRect(preview);
    final titleAfter = tester.getRect(find.text('Post details'));

    expect(skeletonPreview.left, closeTo(realPreview.left, 1));
    expect(skeletonPreview.top, closeTo(realPreview.top, 1));
    expect(skeletonPreview.width, closeTo(realPreview.width, 1));
    expect(skeletonPreview.height, closeTo(realPreview.height, 1));
    expect(titleAfter, titleBefore);
    await _unmount(tester);
  });

  testWidgets('support chat skeleton lines up with the intro', (tester) async {
    final load = Completer<SupportChatResult>();
    await tester.pumpWidget(_app(_chat(() => load.future), reduceMotion: true));
    await tester.pump();
    expect(_key('support-chat-loading'), findsOneWidget);
    expect(_regionLabel(tester, 'support-chat-loading'), 'Loading chat');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final introLine = tester.getRect(_key('support-chat-loading-intro'));

    load.complete(_chatResult());
    await tester.pumpAndSettle();
    expect(_key('support-chat-loading'), findsNothing);
    final intro = tester.getRect(_key('support-chat-intro'));
    expect(introLine.top, closeTo(intro.top, 3));
    await _unmount(tester);
  });

  group('reduced motion keeps every skeleton still', () {
    Future<void> expectStill(WidgetTester tester, String key) async {
      await tester.pump();
      expect(_key(key), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    }

    testWidgets('All posts', (tester) async {
      final load = Completer<List<PostSummaryResult>>();
      await tester.pumpWidget(_app(PostsScreen(loadPosts: () => load.future),
          reduceMotion: true));
      await expectStill(tester, 'posts-loading');
      await _unmount(tester);
    });

    testWidgets('Post details', (tester) async {
      final load = Completer<PostSummaryResult?>();
      await tester.pumpWidget(_app(
          PostDetailLoaderScreen(postId: 'p1', loadPost: (_) => load.future),
          reduceMotion: true));
      await expectStill(tester, 'post-detail-loading');
      await _unmount(tester);
    });

    testWidgets('support chat', (tester) async {
      final load = Completer<SupportChatResult>();
      await tester
          .pumpWidget(_app(_chat(() => load.future), reduceMotion: true));
      await expectStill(tester, 'support-chat-loading');
      await _unmount(tester);
    });
  });

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    testWidgets('skeletons fit 320x568 at 2x text in $theme', (tester) async {
      _phone(tester, const Size(320, 568));
      final posts = Completer<List<PostSummaryResult>>();
      final detail = Completer<PostSummaryResult?>();
      final chat = Completer<SupportChatResult>();
      for (final (screen, key) in [
        (PostsScreen(loadPosts: () => posts.future), 'posts-loading'),
        (
          PostDetailLoaderScreen(postId: 'p1', loadPost: (_) => detail.future),
          'post-detail-loading'
        ),
        (_chat(() => chat.future), 'support-chat-loading'),
      ]) {
        await tester.pumpWidget(_app(screen, scale: 2, dark: dark));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_key(key), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _unmount(tester);
      }
    });
  }

  test('new skeleton labels have Vietnamese and Filipino copy', () {
    for (final english in ['Loading posts', 'Loading post details']) {
      for (final language in ['vi', 'tl']) {
        final translated = translatePostDeeEnglish(language, english);
        expect(translated.trim(), isNotEmpty);
        expect(translated, isNot(english), reason: '$language: $english');
      }
    }
  });
}
