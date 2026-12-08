import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/calendar/calendar_send_rows.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/shared/post_send_groups.dart';

// Owner decision 2026-12-08: posts that one tap of Send created as one post
// per channel (a clip trimmed for some channels, or channels with their own
// times) show as one row when they go at the same time.

final _created = DateTime.utc(2026, 12, 8, 13);
final _noon = DateTime.utc(2026, 12, 9, 5);

PostSummaryResult _post(
  String id,
  String platform, {
  String? group,
  String status = 'PUBLISHED',
  DateTime? scheduledAt,
  DateTime? createdAt,
  String caption = 'PostDee speed test',
  List<PostPlatformResult> results = const [],
  Map<String, String> accounts = const {},
}) =>
    PostSummaryResult(
      id: id,
      caption: caption,
      videoS3Key: 'uploads/seller/$id/clip.mp4',
      platforms: [platform],
      status: status,
      createdAt: createdAt ?? _created,
      scheduledAt: scheduledAt,
      sendGroupId: group,
      platformResults: results,
      platformAccountNames: accounts,
    );

CalendarPostResult _calendarPost(String id, String platform,
        {String? group, DateTime? scheduledAt}) =>
    CalendarPostResult(
      id: id,
      caption: 'Clip',
      videoS3Key: 'uploads/seller/$id/clip.mp4',
      platforms: [platform],
      status: 'QUEUED',
      createdAt: _created,
      scheduledAt: scheduledAt,
      sendGroupId: group,
    );

Widget _app(Widget child) => MaterialApp(
      locale: const Locale('th'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

Future<SubscriptionStatusResult> _basic() async =>
    const SubscriptionStatusResult(
      userId: 'seller',
      plan: 'BASIC',
      status: 'ACTIVE',
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
    );

void main() {
  group('groupPostsBySend', () {
    test('puts the channels of one send at the same time in one row', () {
      final rows = groupPostsBySend([
        _post('yt', 'YOUTUBE_SHORTS', group: 'send-1'),
        _post('tt', 'TIKTOK', group: 'send-1'),
        _post('other', 'TIKTOK'),
      ]);

      expect(rows, hasLength(2));
      expect(rows.first.isGroup, isTrue);
      expect(rows.first.posts.map((post) => post.id), ['yt', 'tt']);
      expect(rows.first.lead.id, 'yt');
      expect(rows.last.isGroup, isFalse);
      expect(rows.last.display.id, 'other');
    });

    test('keeps channels of one send with their own times apart', () {
      final rows = groupPostsBySend([
        _post('tt', 'TIKTOK', group: 'send-1', scheduledAt: _noon),
        _post('yt', 'YOUTUBE_SHORTS',
            group: 'send-1', scheduledAt: _noon.add(const Duration(hours: 3))),
        _post('ig', 'INSTAGRAM_REELS',
            group: 'send-1', scheduledAt: _noon.toLocal()),
      ]);

      expect(rows.map((row) => row.posts.map((post) => post.id).toList()), [
        ['tt', 'ig'],
        ['yt'],
      ]);
    });

    test('never ties posts without a group, even with the same clip and time',
        () {
      final rows = groupPostsBySend([
        _post('a', 'TIKTOK', scheduledAt: _noon),
        _post('b', 'YOUTUBE_SHORTS', scheduledAt: _noon),
      ]);
      expect(rows, hasLength(2));
      expect(rows.every((row) => !row.isGroup), isTrue);
    });

    test('keeps the order of each row\'s first post', () {
      final rows = groupPostsBySend([
        _post('a', 'TIKTOK', group: 'one'),
        _post('b', 'TIKTOK', group: 'two'),
        _post('c', 'YOUTUBE_SHORTS', group: 'one'),
        _post('d', 'YOUTUBE_SHORTS', group: 'two'),
      ]);
      expect(rows.map((row) => row.lead.id), ['a', 'b']);
      expect(rows.map((row) => row.posts.length), [2, 2]);
    });
  });

  group('combinedPostSendStatus', () {
    test('keeps a status every post shares', () {
      expect(combinedPostSendStatus(['PUBLISHED', 'published']), 'PUBLISHED');
      expect(combinedPostSendStatus(['FAILED', 'FAILED']), 'FAILED');
      expect(combinedPostSendStatus(['QUEUED', 'QUEUED']), 'QUEUED');
    });

    test('reads delivered and failed together as partly delivered', () {
      expect(combinedPostSendStatus(['PUBLISHED', 'FAILED']),
          'PARTIAL_PUBLISHED');
      expect(combinedPostSendStatus(['PARTIAL_PUBLISHED', 'PUBLISHED']),
          'PARTIAL_PUBLISHED');
    });

    test('reads any post still sending, or waiting beside finished, as sending',
        () {
      expect(combinedPostSendStatus(['PUBLISHING', 'PUBLISHED']), 'PUBLISHING');
      expect(combinedPostSendStatus(['QUEUED', 'PUBLISHED']), 'PUBLISHING');
      expect(combinedPostSendStatus(['DRAFT', 'QUEUED']), 'QUEUED');
    });
  });

  test('the row post carries every channel, result and account in app order',
      () {
    final display = combinePostsForDisplay([
      _post('yt', 'YOUTUBE_SHORTS',
          status: 'FAILED',
          createdAt: _created.add(const Duration(seconds: 4)),
          results: [
            PostPlatformResult.fromJson(const {
              'platform': 'YOUTUBE_SHORTS',
              'status': 'FAILED',
            }),
          ],
          accounts: const {'YOUTUBE_SHORTS': 'Shop channel'}),
      _post('tt', 'TIKTOK',
          results: [
            PostPlatformResult.fromJson(const {
              'platform': 'TIKTOK',
              'status': 'PUBLISHED',
            }),
          ],
          accounts: const {'TIKTOK': '@shop'}),
    ]);

    expect(display.id, 'yt');
    expect(display.platforms, ['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(display.status, 'PARTIAL_PUBLISHED');
    expect(display.platformResults.map((result) => result.platform),
        ['YOUTUBE_SHORTS', 'TIKTOK']);
    expect(display.platformAccountNames,
        {'YOUTUBE_SHORTS': 'Shop channel', 'TIKTOK': '@shop'});
    expect(display.createdAt, _created.add(const Duration(seconds: 4)));
    expect(display.sendGroupId, isNull);
  });

  group('API shapes', () {
    test('a post request sends its group only when it has one', () {
      const base = CreatePostRequest(
        clientRequestId: 'submit_1:TIKTOK',
        caption: 'Clip',
        videoS3Key: 'uploads/seller/clip.mp4',
        platforms: ['TIKTOK'],
      );
      expect(base.toJson().containsKey('sendGroupId'), isFalse);
      const grouped = CreatePostRequest(
        clientRequestId: 'submit_1:TIKTOK',
        caption: 'Clip',
        videoS3Key: 'uploads/seller/clip.mp4',
        platforms: ['TIKTOK'],
        sendGroupId: 'submit_1',
      );
      expect(grouped.toJson()['sendGroupId'], 'submit_1');
      expect(grouped.withThumbnail('uploads/seller/thumb.jpg').sendGroupId,
          'submit_1');
    });

    test('a post reads its group, and older or bad values read as none', () {
      Map<String, Object?> json(Object? group) => {
            'id': 'p1',
            'caption': 'Clip',
            'videoS3Key': 'uploads/seller/clip.mp4',
            'platforms': ['TIKTOK'],
            'status': 'PUBLISHED',
            'createdAt': '2026-12-08T13:00:00.000Z',
            if (group != null) 'sendGroupId': group,
          };
      expect(PostSummaryResult.fromJson(json('submit_1')).sendGroupId,
          'submit_1');
      expect(CalendarPostResult.fromJson(json('submit_1')).sendGroupId,
          'submit_1');
      expect(PostSummaryResult.fromJson(json(null)).sendGroupId, isNull);
      expect(PostSummaryResult.fromJson(json(42)).sendGroupId, isNull);
      expect(PostSummaryResult.fromJson(json('  ')).sendGroupId, isNull);
    });
  });

  test('calendar rows count posts sent together once and find their posts',
      () {
    final rows = CalendarSendRows([
      _calendarPost('tt', 'TIKTOK', group: 'send-1', scheduledAt: _noon),
      _calendarPost('yt', 'YOUTUBE_SHORTS', group: 'send-1', scheduledAt: _noon),
      _calendarPost('solo', 'TIKTOK', scheduledAt: _noon),
    ]);

    expect(rows.shown.map((post) => post.id), ['tt', 'solo']);
    expect(rows.shown.first.platforms, ['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(rows.rowOf(rows.shown.first).posts.map((post) => post.id),
        ['tt', 'yt']);
    expect(rows.rowOf(rows.shown.last).isGroup, isFalse);
  });

  testWidgets('Home shows one row for a send and asks which channel to open',
      (tester) async {
    await tester.pumpWidget(_app(HomeScreen(
      loadSubscription: _basic,
      loadRecentPosts: () async => [
        _post('yt', 'YOUTUBE_SHORTS', group: 'send-1'),
        _post('tt', 'TIKTOK', group: 'send-1', status: 'FAILED'),
        _post('older', 'TIKTOK', caption: 'test'),
        _post('oldest', 'YOUTUBE_SHORTS', caption: 'first clip'),
        _post('hidden', 'TIKTOK', caption: 'fourth row'),
      ],
    )));
    await tester.pumpAndSettle();

    expect(find.text('PostDee speed test'), findsOneWidget);
    expect(find.text('TikTok · YouTube Shorts'), findsOneWidget);
    expect(find.text('ส่งบางส่วน'), findsOneWidget);
    expect(find.text('first clip'), findsOneWidget);
    // Three rows at most, counting a send as one row.
    expect(find.text('fourth row'), findsNothing);

    await tester.ensureVisible(find.text('PostDee speed test'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PostDee speed test'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('post-send-group-sheet')), findsOneWidget);
    expect(find.text('เลือกช่องทาง'), findsOneWidget);
    expect(find.byKey(const ValueKey('post-send-group-row-yt')), findsOneWidget);
    expect(find.byKey(const ValueKey('post-send-group-row-tt')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('post-send-group-row-tt')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('post-send-group-sheet')), findsNothing);
    expect(tester.widget<PostDetailScreen>(find.byType(PostDetailScreen)).post.id,
        'tt');
    expect(tester.takeException(), isNull);
  });

  testWidgets("Home's next scheduled post names every channel of its send",
      (tester) async {
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'home-owner', idToken: 'test-token'));
    addTearDown(PostDeeAuthSessionStore.instance.clear);
    final at = DateTime.now().toUtc().add(const Duration(days: 1));
    await tester.pumpWidget(_app(HomeScreen(
      loadSubscription: _basic,
      loadRecentPosts: () async => const [],
      loadDrafts: () async => const [],
      loadConnections: () async => const [],
      loadLinkProfile: () async => null,
      onCreatePost: () async {},
      loadScheduledPosts: () async => [
        _post('yt-next', 'YOUTUBE_SHORTS',
            group: 'send-2', status: 'QUEUED', scheduledAt: at),
        _post('tt-next', 'TIKTOK',
            group: 'send-2', status: 'QUEUED', scheduledAt: at),
      ],
    )));
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('home-upcoming-post'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    expect(
        find.descendant(of: card, matching: find.text('TikTok · YouTube Shorts')),
        findsOneWidget);

    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-send-group-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('post-send-group-row-tt-next')));
    await tester.pumpAndSettle();
    expect(tester.widget<PostDetailScreen>(find.byType(PostDetailScreen)).post.id,
        'tt-next');
  });

  testWidgets('a Home row for one post opens it without asking',
      (tester) async {
    await tester.pumpWidget(_app(HomeScreen(
      loadSubscription: _basic,
      loadRecentPosts: () async => [_post('solo', 'TIKTOK', caption: 'test')],
    )));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('test'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('test'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('post-send-group-sheet')), findsNothing);
    expect(tester.widget<PostDetailScreen>(find.byType(PostDetailScreen)).post.id,
        'solo');
  });

  testWidgets('All posts counts a send as one row and opens the chosen channel',
      (tester) async {
    final posts = [
      _post('yt', 'YOUTUBE_SHORTS', group: 'send-1'),
      _post('tt', 'TIKTOK', group: 'send-1'),
      _post('older', 'TIKTOK', caption: 'test'),
    ];
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('th'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PostsScreen(loadPosts: () async => posts),
    ));
    await tester.pumpAndSettle();

    expect(find.text('2 โพสต์'), findsOneWidget);
    expect(find.byKey(const ValueKey('all-post-yt')), findsOneWidget);
    expect(find.byKey(const ValueKey('all-post-tt')), findsNothing);
    expect(find.text('TikTok · YouTube Shorts'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('all-post-yt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('post-send-group-row-yt')));
    await tester.pumpAndSettle();

    expect(tester.widget<PostDetailScreen>(find.byType(PostDetailScreen)).post.id,
        'yt');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a channel filter shows only that channel\'s own post',
      (tester) async {
    final posts = [
      _post('yt', 'YOUTUBE_SHORTS', group: 'send-1'),
      _post('tt', 'TIKTOK', group: 'send-1'),
    ];
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PostsScreen(loadPosts: () async => posts),
    ));
    await tester.pumpAndSettle();
    expect(find.text('1 post'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('posts-platform-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TikTok').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('all-post-tt')), findsOneWidget);
    expect(find.byKey(const ValueKey('all-post-yt')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('all-post-tt')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-send-group-sheet')), findsNothing);
    expect(tester.widget<PostDetailScreen>(find.byType(PostDetailScreen)).post.id,
        'tt');
  });
}
