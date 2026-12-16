import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/web/web_home_page.dart';
import 'package:postdee_mobile/features/web/web_posts_page.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';

import 'support/web_home_posts_harness.dart';

final _now = DateTime(2026, 11, 29, 9);

CalendarPostResult _post(
  String id, {
  String status = 'PUBLISHED',
  List<String> platforms = const ['TIKTOK'],
  DateTime? createdAt,
  DateTime? scheduledAt,
  DateTime? publishedAt,
  List<PostPlatformResult> results = const [],
  String? userId = webTestOwner,
}) =>
    CalendarPostResult(
      id: id,
      caption: 'Caption $id',
      videoS3Key: 'uploads/$id.mp4',
      platforms: platforms,
      status: status,
      createdAt: createdAt ?? _now.subtract(const Duration(days: 1)),
      scheduledAt: scheduledAt,
      publishedAt: publishedAt,
      platformResults: results,
      userId: userId,
    );

/// A week of posts with known counts: 2 waiting (the next on 30 Nov 18:00),
/// 3 delivered in the last 7 days on 2 channels, 1 failed in that week.
List<CalendarPostResult> _week() => [
      _post('next',
          status: 'QUEUED',
          scheduledAt: DateTime(2026, 11, 30, 18),
          platforms: const ['TIKTOK', 'YOUTUBE_SHORTS']),
      _post('later',
          status: 'QUEUED',
          scheduledAt: DateTime(2026, 12, 2, 20),
          platforms: const ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS']),
      // Another account's post never counts.
      _post('someone-else',
          status: 'QUEUED',
          scheduledAt: DateTime(2026, 11, 30, 10),
          userId: 'another-owner'),
      _post('d1',
          publishedAt: _now.subtract(const Duration(days: 1)),
          results: const [
            PostPlatformResult(
                postId: 'd1', platform: 'TIKTOK', status: 'PUBLISHED'),
            PostPlatformResult(
                postId: 'd1', platform: 'YOUTUBE_SHORTS', status: 'FAILED'),
          ]),
      _post('d2', publishedAt: _now.subtract(const Duration(days: 3))),
      _post('d3',
          platforms: const ['INSTAGRAM_REELS'],
          publishedAt: _now.subtract(const Duration(days: 6))),
      // Delivered before the week: not counted.
      _post('old',
          createdAt: _now.subtract(const Duration(days: 12)),
          publishedAt: _now.subtract(const Duration(days: 11))),
      _post('f1', status: 'FAILED'),
      _post('f-old',
          status: 'FAILED', createdAt: _now.subtract(const Duration(days: 20))),
    ];

List<PostSummaryResult> _recent() => [
      _post('d1', publishedAt: _now.subtract(const Duration(days: 1))),
      _post('next',
          status: 'QUEUED', scheduledAt: DateTime(2026, 11, 30, 18)),
      _post('f1', status: 'FAILED'),
    ];

const _connections = [
  SocialConnectionResult(platform: 'TIKTOK', connected: true),
  SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: true),
  // Must be connected again, so it does not count.
  SocialConnectionResult(
      platform: 'INSTAGRAM_REELS', connected: true, reconnectRequired: true),
];

LinkInBioProfileResult _profile({bool published = true}) =>
    LinkInBioProfileResult(
      storeName: 'Mina shop',
      slug: 'mina-shop',
      links: const [],
      isPublished: published,
      updatedAt: DateTime(2026, 11, 20),
      publishedAt: published ? DateTime(2026, 11, 20) : null,
      publicPath: published ? '/p/mina-shop' : null,
      publicUrl: published ? Uri.parse('https://postdee.link/mina-shop') : null,
    );

Finder _inTile(String tile, String text) => find.descendant(
    of: find.byKey(ValueKey('web-home-tile-$tile')), matching: find.text(text));

Future<void> _pump(
  WidgetTester tester, {
  required WebScopeLog log,
  Size window = const Size(1440, 900),
  HomeRecentPostsLoader? loadRecentPosts,
  List<CalendarPostResult> Function()? week,
  LinkInBioProfileResult? profile,
  Future<bool> Function(PostSummaryResult post)? openPostDetail,
  bool wide = true,
  void Function()? onWeekRead,
}) async {
  useWebWindow(tester, window);
  await tester.pumpWidget(webScopeApp(
    WebHomePage(
      loadLinkProfile: () async => profile ?? _profile(),
      loadServiceStatus: () async => const [],
      now: () => _now,
    ),
    log: log,
    wide: wide,
    loadRecentPosts: loadRecentPosts ?? () async => _recent(),
    loadCalendarPosts: () async {
      onWeekRead?.call();
      return (week ?? _week)();
    },
    loadSocialConnections: () async => _connections,
    openPostDetail: openPostDetail,
  ));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(debugResetWebPostsStatusRequest);

  testWidgets('the four tiles count the seller\'s own posts and channels',
      (tester) async {
    final log = WebScopeLog();
    await _pump(tester, log: log);

    expect(find.text('Home'), findsOneWidget);
    expect(find.byKey(const ValueKey('web-header-notifications')),
        findsOneWidget);
    expect(_inTile('pending', '2'), findsOneWidget);
    expect(_inTile('pending', 'Next: 30 Nov · 18:00'), findsOneWidget);
    expect(_inTile('delivered', '3'), findsOneWidget);
    expect(_inTile('delivered', 'On 2 channels'), findsOneWidget);
    expect(_inTile('failed', '1'), findsOneWidget);
    expect(_inTile('failed', 'Open to see why'), findsOneWidget);
    expect(_inTile('channels', '2 / 4'), findsOneWidget);
    expect(_inTile('channels', 'Connect Instagram Reels'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tiles open the right destinations', (tester) async {
    final log = WebScopeLog();
    await _pump(tester, log: log);

    await tester.tap(find.byKey(const ValueKey('web-home-tile-failed')));
    await tester.tap(find.byKey(const ValueKey('web-home-tile-channels')));
    await tester.tap(find.byKey(const ValueKey('web-home-tile-pending')));
    await tester.pump();
    expect(log.opened, [
      WebDestination.posts,
      WebDestination.channels,
      WebDestination.posts,
    ]);

    await tester.tap(find.byKey(const ValueKey('web-home-view-all')));
    await tester.tap(find.byKey(const ValueKey('web-home-open-calendar')));
    await tester.tap(find.byKey(const ValueKey('web-home-open-store-link')));
    await tester.pump();
    expect(log.opened.skip(3), [
      WebDestination.posts,
      WebDestination.calendar,
      WebDestination.storeLink,
    ]);
  });

  testWidgets('no failed posts keeps the failed tile neutral', (tester) async {
    await _pump(tester,
        log: WebScopeLog(),
        week: () => _week().where((post) => post.status != 'FAILED').toList());
    expect(_inTile('failed', '0'), findsOneWidget);
    expect(_inTile('failed', 'No failed posts'), findsOneWidget);
  });

  testWidgets('latest posts rows open the post and reload after a change',
      (tester) async {
    final log = WebScopeLog();
    var weekReads = 0;
    await _pump(
      tester,
      log: log,
      openPostDetail: (_) async => true,
      onWeekRead: () => weekReads++,
    );
    final reads = weekReads;

    expect(find.byKey(const ValueKey('web-home-two-columns')), findsOneWidget);
    for (final id in ['d1', 'next', 'f1']) {
      expect(find.byKey(ValueKey('web-post-row-$id')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('web-post-row-f1')));
    await tester.pumpAndSettle();
    expect(log.openedPosts, ['f1']);
    expect(weekReads, greaterThan(reads));
  });

  testWidgets('Up next lists the next scheduled posts and opens them',
      (tester) async {
    final log = WebScopeLog();
    await _pump(tester, log: log);

    final card = find.byKey(const ValueKey('web-home-up-next'));
    expect(find.descendant(of: card, matching: find.text('Caption next')),
        findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Caption later')),
        findsOneWidget);
    expect(
        find.descendant(of: card, matching: find.text('Caption someone-else')),
        findsNothing);
    expect(find.descendant(of: card, matching: find.text('20:00 · 3 channels')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('web-home-up-next-later')));
    await tester.pumpAndSettle();
    expect(log.openedPosts, ['later']);
  });

  testWidgets('the store link card shows the public link and its state',
      (tester) async {
    await _pump(tester, log: WebScopeLog());
    final card = find.byKey(const ValueKey('web-home-link'));
    expect(find.descendant(of: card, matching: find.text('Published')),
        findsOneWidget);
    expect(
        find.descendant(of: card, matching: find.text('postdee.link/mina-shop')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('web-home-link-copy')), findsOneWidget);
  });

  testWidgets('an unpublished store link has no link to copy', (tester) async {
    await _pump(tester, log: WebScopeLog(), profile: _profile(published: false));
    expect(find.text('Not published'), findsOneWidget);
    expect(find.byKey(const ValueKey('web-home-link-copy')), findsNothing);
  });

  testWidgets('no posts yet offers to create one', (tester) async {
    final log = WebScopeLog();
    await _pump(tester,
        log: log, loadRecentPosts: () async => const [], week: () => const []);
    expect(find.byKey(const ValueKey('web-home-latest-empty')), findsOneWidget);
    expect(find.text('No posts yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('web-home-view-all')), findsNothing);
    expect(find.byKey(const ValueKey('web-home-up-next-empty')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('web-home-empty-create-post')));
    await tester.pump();
    expect(log.composerOpens, 1);
  });

  testWidgets('a failed read shows a retry that reads again', (tester) async {
    var calls = 0;
    await _pump(tester, log: WebScopeLog(), loadRecentPosts: () async {
      calls++;
      if (calls == 1) throw const ApiException('offline');
      return _recent();
    });
    expect(find.byKey(const ValueKey('web-home-latest-error')), findsOneWidget);

    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('web-home-latest-error')),
        matching: find.text('Try again')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-home-latest-error')), findsNothing);
    expect(find.byKey(const ValueKey('web-post-row-d1')), findsOneWidget);
  });

  testWidgets('at 1024 px the columns stack without overflowing',
      (tester) async {
    await _pump(tester, log: WebScopeLog(), window: const Size(1024, 768));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('web-home-two-columns')), findsNothing);
    final latest = tester.getRect(find.byKey(const ValueKey('web-home-latest')));
    final upNext =
        tester.getRect(find.byKey(const ValueKey('web-home-up-next')));
    expect(upNext.top, greaterThan(latest.bottom));
    expect(latest.width, upNext.width);
    // The four tiles stay on one row.
    final first =
        tester.getRect(find.byKey(const ValueKey('web-home-tile-pending')));
    final last =
        tester.getRect(find.byKey(const ValueKey('web-home-tile-channels')));
    expect(last.top, first.top);
  });

  testWidgets('Thai shows the approved Home words', (tester) async {
    useWebWindow(tester, const Size(1440, 900));
    await tester.pumpWidget(webScopeApp(
      WebHomePage(
        loadLinkProfile: () async => _profile(),
        loadServiceStatus: () async => const [],
        now: () => _now,
      ),
      log: WebScopeLog(),
      locale: const Locale('th'),
      loadRecentPosts: () async => _recent(),
      loadCalendarPosts: () async => _week(),
      loadSocialConnections: () async => _connections,
    ));
    await tester.pumpAndSettle();
    expect(find.text('หน้าหลัก'), findsOneWidget);
    expect(find.text('รอส่ง'), findsWidgets);
    expect(find.text('ส่งสำเร็จใน 7 วันล่าสุด'), findsOneWidget);
    expect(find.text('ช่องทางที่เชื่อม'), findsOneWidget);
    expect(find.text('เชื่อม Instagram Reels'), findsOneWidget);
    expect(find.text('โพสต์ล่าสุด'), findsOneWidget);
    expect(find.text('ดูทั้งหมด'), findsOneWidget);
    expect(find.text('ถัดไป'), findsOneWidget);
    expect(find.text('ลิงก์ร้าน'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (code, expected) in [
    ('vi', [
      'Đã gửi trong 7 ngày qua',
      'Tiếp theo: 30 Thg 11 · 18:00',
      'Trên 2 kênh',
      'Kết nối Instagram Reels',
      'Sắp tới',
    ]),
    ('tl', [
      'Naipadala sa nakaraang 7 araw',
      'Susunod: 30 Nob · 18:00',
      'Sa 2 channel',
      'Ikonekta ang Instagram Reels',
      'Mga nakakonektang channel',
    ]),
  ]) {
    testWidgets('$code shows the Home tiles in its own words', (tester) async {
      useWebWindow(tester, const Size(1440, 900));
      await tester.pumpWidget(webScopeApp(
        WebHomePage(
          loadLinkProfile: () async => _profile(),
          loadServiceStatus: () async => const [],
          now: () => _now,
        ),
        log: WebScopeLog(),
        locale: Locale(code),
        loadRecentPosts: () async => _recent(),
        loadCalendarPosts: () async => _week(),
        loadSocialConnections: () async => _connections,
      ));
      await tester.pumpAndSettle();
      for (final text in expected) {
        expect(find.text(text), findsWidgets, reason: text);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a narrow window keeps the phone Home', (tester) async {
    await _pump(tester,
        log: WebScopeLog(), window: const Size(600, 900), wide: false);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('web-home-tiles')), findsNothing);
  });
}
