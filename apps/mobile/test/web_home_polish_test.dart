import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/shared/post_video_thumbnail.dart';
import 'package:postdee_mobile/features/web/web_home_page.dart';
import 'package:postdee_mobile/features/web/web_posts_page.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';

import 'support/line_break_expectations.dart';
import 'support/web_home_posts_harness.dart';

/// The website Home's competitor-study polish (2026-12-22): the
/// needs-attention strip, the connect-first card, the post stats card in the
/// side column, two columns on 1280-1366 px laptops and bigger thumbnails.
final _now = DateTime(2026, 11, 29, 9);

CalendarPostResult _post(
  String id, {
  String status = 'PUBLISHED',
  List<String> platforms = const ['TIKTOK'],
  DateTime? createdAt,
  DateTime? scheduledAt,
  DateTime? publishedAt,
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
      userId: webTestOwner,
    );

List<CalendarPostResult> _week({bool failed = true}) => [
      _post('next',
          status: 'QUEUED',
          scheduledAt: DateTime(2026, 11, 30, 18),
          platforms: const ['TIKTOK', 'YOUTUBE_SHORTS']),
      _post('d1', publishedAt: _now.subtract(const Duration(days: 1))),
      if (failed) _post('f1', status: 'FAILED'),
    ];

List<PostSummaryResult> _recent() => [
      _post('d1', publishedAt: _now.subtract(const Duration(days: 1))),
      _post('next', status: 'QUEUED', scheduledAt: DateTime(2026, 11, 30, 18)),
    ];

const _withReconnect = [
  SocialConnectionResult(platform: 'TIKTOK', connected: true),
  SocialConnectionResult(
      platform: 'INSTAGRAM_REELS', connected: true, reconnectRequired: true),
];

const _allFine = [
  SocialConnectionResult(platform: 'TIKTOK', connected: true),
  SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: true),
];

LinkInBioProfileResult _profile() => LinkInBioProfileResult(
      storeName: 'Mina shop',
      slug: 'mina-shop',
      links: const [],
      isPublished: true,
      updatedAt: DateTime(2026, 11, 20),
      publishedAt: DateTime(2026, 11, 20),
      publicPath: '/p/mina-shop',
      publicUrl: Uri.parse('https://postdee.link/mina-shop'),
    );

SubscriptionStatusResult _plan({
  String plan = 'PRO',
  bool phone = false,
  PostStatsAccess postStats = PostStatsAccess.off,
}) =>
    SubscriptionStatusResult(
      userId: webTestOwner,
      plan: plan,
      status: 'ACTIVE',
      canSchedule: true,
      canUseAiCaptions: true,
      canUseAnalytics: false,
      requiresPhoneVerification: phone,
      postStats: postStats,
    );

PostStatsSummaryResult _summary() => PostStatsSummaryResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': '7d',
      'totals': const {'views': 1200, 'likes': 80, 'comments': 4, 'shares': 2},
      'previousTotals': const {'views': 900},
      'change': const {'views': 33.3},
      'days': const [],
      'platforms': const [],
    });

/// The harness scope with [subscription] in place of its null plan.
class _WithPlan extends StatelessWidget {
  const _WithPlan({required this.subscription, required this.child});

  final SubscriptionStatusResult? subscription;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = WebShellScope.of(context);
    return WebShellScope(
      destination: s.destination,
      wide: s.wide,
      ownerUserId: s.ownerUserId,
      displayName: s.displayName,
      email: s.email,
      subscription: subscription,
      calendarRefreshToken: s.calendarRefreshToken,
      linkSessionGeneration: s.linkSessionGeneration,
      composerOpen: s.composerOpen,
      connectionsOpen: s.connectionsOpen,
      isDeletingAccount: s.isDeletingAccount,
      languageController: s.languageController,
      themeController: s.themeController,
      loadSubscription: s.loadSubscription,
      loadRecentPosts: s.loadRecentPosts,
      loadHomeDrafts: s.loadHomeDrafts,
      loadHomeClipGroups: s.loadHomeClipGroups,
      loadHomeScheduledPosts: s.loadHomeScheduledPosts,
      loadScheduledPosts: s.loadScheduledPosts,
      loadCalendarPosts: s.loadCalendarPosts,
      loadSocialConnections: s.loadSocialConnections,
      phoneScreenKey: s.phoneScreenKey,
      open: s.open,
      openComposer: s.openComposer,
      resumeDraft: s.resumeDraft,
      postAgain: s.postAgain,
      openPostDetail: s.openPostDetail,
      openPostDetailById: s.openPostDetailById,
      openNotifications: s.openNotifications,
      openConnections: s.openConnections,
      openSupportChat: s.openSupportChat,
      openTemplates: s.openTemplates,
      pushPage: s.pushPage,
      refreshSubscription: s.refreshSubscription,
      deleteAccount: s.deleteAccount,
      signOut: s.signOut,
      sendEmailVerification: s.sendEmailVerification,
      refreshEmailVerification: s.refreshEmailVerification,
      runNativePhoneAuthOperation: s.runNativePhoneAuthOperation,
      child: child,
    );
  }
}

Future<void> _pump(
  WidgetTester tester, {
  WebScopeLog? log,
  Size window = const Size(1440, 900),
  Locale locale = const Locale('en'),
  List<PostSummaryResult> Function()? recent,
  List<CalendarPostResult> Function()? week,
  List<SocialConnectionResult> connections = _withReconnect,
  SubscriptionStatusResult? subscription,
  Future<PostStatsSummaryResult> Function()? stats,
}) async {
  useWebWindow(tester, window);
  // A fresh page each time, so a second pump in one test reads again.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(webScopeApp(
    _WithPlan(
      subscription: subscription,
      child: WebHomePage(
        loadLinkProfile: () async => _profile(),
        loadServiceStatus: () async => const [],
        loadPostStatsSummary: (range, [accountSet]) =>
            (stats ?? () async => _summary())(),
        now: () => _now,
      ),
    ),
    log: log ?? WebScopeLog(),
    locale: locale,
    loadRecentPosts: () async => (recent ?? _recent)(),
    loadCalendarPosts: () async => (week ?? _week)(),
    loadSocialConnections: () async => connections,
  ));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

Finder _inside(String key, Finder finder) =>
    find.descendant(of: _key(key), matching: finder);

void main() {
  tearDown(debugResetWebPostsStatusRequest);

  group('needs-attention strip', () {
    testWidgets('names each problem and leads to its fix', (tester) async {
      final log = WebScopeLog();
      await _pump(tester, log: log);

      expect(_key('web-home-attention'), findsOneWidget);
      expect(_inside('web-home-attention', find.text('Needs your attention')),
          findsOneWidget);
      expect(
          _inside(
              'web-home-attention-reconnect',
              findDisplayText(
                  'Instagram Reels must be reconnected before your next post')),
          findsOneWidget);
      expect(
          _inside('web-home-attention-failed',
              findDisplayText('1 post failed in the last 7 days')),
          findsOneWidget);
      expect(
          _inside('web-home-attention-failed-action', find.text('See why')),
          findsOneWidget);
      // One outlined button per problem; the page's filled button stays the
      // sidebar's.
      expect(
          find.descendant(
              of: _key('web-home-attention'),
              matching: find.byType(OutlinedButton)),
          findsNWidgets(2));
      expect(
          find.descendant(
              of: _key('web-home-attention'),
              matching: find.byType(FilledButton)),
          findsNothing);

      await tester.tap(_key('web-home-attention-reconnect-action'));
      await tester.tap(_key('web-home-attention-failed-action'));
      await tester.pump();
      expect(log.opened, [WebDestination.channels, WebDestination.posts]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sits at the top of the main column', (tester) async {
      await _pump(tester);
      final strip = tester.getRect(_key('web-home-attention'));
      final rail = tester.getRect(_key('web-home-rail'));
      final summary = tester.getRect(_key('web-home-tiles'));
      expect(strip.bottom, lessThan(summary.top));
      expect(strip.left, summary.left);
      expect(strip.right, summary.right);
      expect(strip.right, lessThan(rail.left));
      // Both columns still start on the same line.
      expect(rail.top, strip.top);
    });

    testWidgets('shows only the part that needs the member', (tester) async {
      await _pump(tester, connections: _allFine);
      expect(_key('web-home-attention-reconnect'), findsNothing);
      expect(_key('web-home-attention-failed'), findsOneWidget);

      await _pump(tester, week: () => _week(failed: false));
      expect(_key('web-home-attention-reconnect'), findsOneWidget);
      expect(_key('web-home-attention-failed'), findsNothing);
    });

    testWidgets('is absent when nothing needs attention', (tester) async {
      await _pump(tester,
          connections: _allFine, week: () => _week(failed: false));
      expect(_key('web-home-attention'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Thai uses the agreed words', (tester) async {
      await _pump(tester, locale: const Locale('th'));
      expect(find.text('ต้องจัดการ'), findsOneWidget);
      expect(
          findDisplayText('Instagram Reels ต้องเชื่อมต่ออีกครั้งก่อนโพสต์ถัดไป'),
          findsOneWidget);
      expect(find.text('เชื่อมต่ออีกครั้ง'), findsOneWidget);
      expect(findDisplayText('ส่งไม่สำเร็จ 1 โพสต์ใน 7 วันล่าสุด'),
          findsOneWidget);
      expect(find.text('ดูสาเหตุ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('first-post card', () {
    testWidgets('with no channel, it shows the two numbered steps',
        (tester) async {
      final log = WebScopeLog();
      await _pump(tester,
          log: log,
          recent: () => const [],
          week: () => const [],
          connections: const []);
      final card = _key('web-home-first-post');
      expect(card, findsOneWidget);
      expect(find.text('Create your first post'), findsOneWidget);
      final connectStep = _key('web-home-first-post-step-connect');
      final createStep = _key('web-home-first-post-step-create');
      expect(find.descendant(of: connectStep, matching: find.text('1')),
          findsOneWidget);
      expect(
          find.descendant(
              of: connectStep,
              matching: findDisplayText('Connect your first channel')),
          findsOneWidget);
      expect(find.descendant(of: createStep, matching: find.text('2')),
          findsOneWidget);
      expect(
          find.descendant(
              of: createStep, matching: findDisplayText('Create first post')),
          findsOneWidget);
      expect(tester.getRect(createStep).top,
          greaterThan(tester.getRect(connectStep).bottom - 1));
      // One filled button, on the first step; creating stays possible,
      // outlined.
      expect(find.descendant(of: card, matching: find.byType(FilledButton)),
          findsOneWidget);
      expect(
          find.descendant(
              of: connectStep, matching: _key('web-home-first-post-connect')),
          findsOneWidget);
      expect(tester.widget(_key('web-home-first-post-create')),
          isA<OutlinedButton>());
      expect(_key('web-home-first-post-phone'), findsNothing);

      await tester.tap(_key('web-home-first-post-connect'));
      await tester.tap(_key('web-home-first-post-create'));
      await tester.pump();
      expect(log.opened, [WebDestination.channels]);
      expect(log.composerOpens, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with a channel connected, it stays the create card',
        (tester) async {
      await _pump(tester,
          recent: () => const [], week: () => const [], connections: _allFine);
      expect(_key('web-home-first-post-connect'), findsNothing);
      expect(_key('web-home-first-post-step-connect'), findsNothing);
      expect(tester.widget(_key('web-home-first-post-create')),
          isA<FilledButton>());
    });

    testWidgets('a channel to reconnect is left to the strip', (tester) async {
      await _pump(tester,
          recent: () => const [],
          week: () => const [],
          connections: const [
            SocialConnectionResult(
                platform: 'TIKTOK', connected: true, reconnectRequired: true),
          ]);
      expect(_key('web-home-attention-reconnect'), findsOneWidget);
      expect(_key('web-home-first-post-connect'), findsNothing);
    });

    testWidgets('a free plan learns about the phone check once, in amber',
        (tester) async {
      await _pump(tester,
          recent: () => const [],
          week: () => const [],
          connections: const [],
          subscription: _plan(plan: 'BASIC', phone: true));
      const english =
          'The free plan must verify a phone number in the mobile app before the first post';
      expect(
          find.descendant(
              of: _key('web-home-first-post-step-create'),
              matching: findDisplayText(english)),
          findsOneWidget);
      expect(findDisplayText(english), findsOneWidget);
      final line = tester.widget<Text>(findDisplayText(english));
      expect(line.style?.color, AppTheme.warning);

      await _pump(tester,
          locale: const Locale('th'),
          recent: () => const [],
          week: () => const [],
          connections: const [],
          subscription: _plan(plan: 'BASIC', phone: true));
      expect(findDisplayText('แพ็กเกจฟรีต้องยืนยันเบอร์โทรในแอปมือถือก่อนโพสต์แรก'),
          findsOneWidget);
      expect(findDisplayText('เชื่อมช่องทางแรก'), findsOneWidget);
      expect(findDisplayText('สร้างโพสต์แรก'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with a channel, the phone line sits under the button',
        (tester) async {
      await _pump(tester,
          recent: () => const [],
          week: () => const [],
          connections: _allFine,
          subscription: _plan(plan: 'BASIC', phone: true));
      expect(_key('web-home-first-post-phone'), findsOneWidget);
      expect(tester.getRect(_key('web-home-first-post-phone')).top,
          greaterThan(tester.getRect(_key('web-home-first-post-create')).bottom));
    });

    testWidgets('a verified plan has no phone line', (tester) async {
      await _pump(tester,
          recent: () => const [],
          week: () => const [],
          connections: const [],
          subscription: _plan(plan: 'BASIC'));
      expect(_key('web-home-first-post-phone'), findsNothing);
    });
  });

  group('post stats in the side column', () {
    const on = PostStatsAccess(enabled: true, included: true);
    const teaser = PostStatsAccess(enabled: true, included: false);

    testWidgets('a paid plan sees its stats card', (tester) async {
      await _pump(tester, subscription: _plan(postStats: on));
      expect(
          find.descendant(
              of: _key('web-home-rail'), matching: _key('home-stats-card')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Basic sees the locked teaser', (tester) async {
      await _pump(tester,
          subscription: _plan(plan: 'BASIC', postStats: teaser));
      expect(
          find.descendant(
              of: _key('web-home-rail'), matching: _key('home-stats-teaser')),
          findsOneWidget);
      expect(_key('home-stats-card'), findsNothing);
    });

    testWidgets('stats switched off show nothing', (tester) async {
      await _pump(tester, subscription: _plan());
      expect(_key('home-stats-card'), findsNothing);
      expect(_key('home-stats-teaser'), findsNothing);
    });

    testWidgets('a new account waits for its first post', (tester) async {
      await _pump(tester,
          recent: () => const [],
          week: () => const [],
          subscription: _plan(postStats: on));
      expect(_key('home-stats-card'), findsNothing);
    });
  });

  group('laptop widths', () {
    for (final width in [1280.0, 1366.0]) {
      testWidgets('at ${width.toInt()} px Home keeps two columns',
          (tester) async {
        await _pump(tester,
            window: Size(width, 800),
            subscription: _plan(
                postStats: const PostStatsAccess(enabled: true, included: true)));
        expect(tester.takeException(), isNull);
        expect(_key('web-home-two-columns'), findsOneWidget);
        final latest = tester.getRect(_key('web-home-latest'));
        final rail = tester.getRect(_key('web-home-rail'));
        expect(rail.left, greaterThan(latest.right));
        expect(rail.width, width == 1280 ? 300 : 340);
      });

      testWidgets('a new account at ${width.toInt()} px keeps two columns',
          (tester) async {
        await _pump(tester,
            window: Size(width, 800),
            recent: () => const [],
            week: () => const [],
            connections: const [],
            subscription: _plan(plan: 'BASIC', phone: true));
        expect(tester.takeException(), isNull);
        expect(_key('web-home-two-columns'), findsOneWidget);
      });
    }

    testWidgets('at 1024 px the columns still stack', (tester) async {
      await _pump(tester, window: const Size(1024, 768));
      expect(tester.takeException(), isNull);
      expect(_key('web-home-two-columns'), findsNothing);
      final strip = tester.getRect(_key('web-home-attention'));
      final latest = tester.getRect(_key('web-home-latest'));
      expect(strip.width, latest.width);
      expect(strip.top, lessThan(latest.top));
    });

    testWidgets('Thai at 1280 px fits the strip and the card',
        (tester) async {
      await _pump(tester,
          window: const Size(1280, 800),
          locale: const Locale('th'),
          recent: () => const [],
          week: () => const [],
          connections: const [],
          subscription: _plan(plan: 'BASIC', phone: true));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('latest posts show a bigger clip picture', (tester) async {
    await _pump(tester);
    final thumb = find.descendant(
        of: _key('web-home-latest'), matching: find.byType(PostVideoThumbnail));
    expect(thumb, findsWidgets);
    final size = tester.getSize(thumb.first);
    expect(size.width, 34);
    expect(size.height, 60);
  });

  testWidgets('a narrow window keeps the phone Home', (tester) async {
    useWebWindow(tester, const Size(600, 900));
    await tester.pumpWidget(webScopeApp(
      WebHomePage(
        loadLinkProfile: () async => _profile(),
        loadServiceStatus: () async => const [],
        now: () => _now,
      ),
      log: WebScopeLog(),
      wide: false,
      loadRecentPosts: () async => _recent(),
      loadCalendarPosts: () async => _week(),
      loadSocialConnections: () async => _withReconnect,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(_key('web-home-attention'), findsNothing);
  });
}
