import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_activity_section.dart';
import 'package:postdee_mobile/features/home/home_channel_warning_bar.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/home/home_stats_card.dart';
import 'package:postdee_mobile/features/stats/post_stats_screen.dart';

import 'support/line_break_expectations.dart';

final _now = DateTime.utc(2026, 12, 1, 10);
final _updatedAt = DateTime.utc(2026, 12, 1, 9, 30);

/// Seven UTC days ending on Tuesday 2026-12-01, views 100..700 (today most).
const _dayNames = [
  '2026-11-25',
  '2026-11-26',
  '2026-11-27',
  '2026-11-28',
  '2026-11-29',
  '2026-11-30',
  '2026-12-01',
];

List<Map<String, Object?>> _days() => [
      for (var i = 0; i < 7; i++)
        {
          'day': _dayNames[i],
          'views': (i + 1) * 100,
          'likes': i,
          'comments': 0,
          'shares': 0,
        },
    ];

PostStatsSummaryResult _summary({
  Object? viewsChange = 26.5,
  bool withUpdate = true,
  Map<String, int> totals = const {
    'views': 12400,
    'likes': 830,
    'comments': 41,
    'shares': 17,
  },
}) =>
    PostStatsSummaryResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': '7d',
      'updatedAt': withUpdate ? _updatedAt.toIso8601String() : null,
      'totals': totals,
      'previousTotals': const {'views': 9800},
      'change': {'views': viewsChange},
      'days': _days(),
      'platforms': const [],
    });

Widget _app(Widget child, {Locale locale = const Locale('th')}) => MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SingleChildScrollView(
              child: Padding(padding: const EdgeInsets.all(16), child: child)),
        ),
      ),
    );

Color? _barColor(WidgetTester tester, String key) =>
    (tester.widget<DecoratedBox>(find.byKey(ValueKey(key))).decoration
            as BoxDecoration)
        .color;

void main() {
  group('HomeStatsCard', () {
    testWidgets('shows views, an up badge, seven bars and the other numbers',
        (tester) async {
      await tester.pumpWidget(_app(HomeStatsCard(
          // The phone's own day is the server's newest day.
          now: () => DateTime(2026, 12, 1, 12),
          loadSummary: (_, [__]) async => _summary())));
      await tester.pumpAndSettle();

      expect(find.text('ยอดวิว 7 วันล่าสุด'), findsOneWidget);
      expect(find.text('12.4K'), findsOneWidget);
      expect(find.byKey(const ValueKey('post-stats-change-up')), findsOneWidget);
      expect(find.text('▲ 26.5%'), findsOneWidget);
      expect(find.text('ดูทั้งหมด'), findsOneWidget);

      // Seven bars; today's is the darker green.
      for (var i = 0; i < 6; i++) {
        expect(_barColor(tester, 'home-stats-bar-$i'),
            AppTheme.accent.withValues(alpha: 0.35));
      }
      expect(_barColor(tester, 'home-stats-bar-today'),
          AppTheme.actionBackground);
      // Wednesday 25 Nov to Tuesday 1 Dec, in Thai.
      const weekdays = ['พ', 'พฤ', 'ศ', 'ส', 'อา', 'จ', 'อ'];
      for (var i = 0; i < 7; i++) {
        expect(tester.widget<Text>(find.byKey(ValueKey('home-stats-weekday-$i'))).data,
            weekdays[i]);
      }

      expect(find.text('830'), findsOneWidget);
      expect(find.text('41'), findsOneWidget);
      expect(find.text('17'), findsOneWidget);
      // What the numbers count, in place of the last-updated time.
      expect(
          findDisplayText(
              'นับเฉพาะโพสต์ที่ส่งผ่าน PostDee ยอดอาจช้ากว่าในแอปเล็กน้อย'),
          findsOneWidget);
      expect(find.textContaining('อัปเดตล่าสุด'), findsNothing);
    });

    testWidgets('a drop shows a red down badge', (tester) async {
      await tester.pumpWidget(_app(HomeStatsCard(
          loadSummary: (_, [__]) async => _summary(viewsChange: -15))));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('post-stats-change-down')), findsOneWidget);
      expect(find.text('▼ 15%'), findsOneWidget);
    });

    testWidgets('no previous numbers hides the badge', (tester) async {
      await tester.pumpWidget(_app(HomeStatsCard(
          loadSummary: (_, [__]) async => _summary(viewsChange: null))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('post-stats-change-up')), findsNothing);
      expect(
          find.byKey(const ValueKey('post-stats-change-down')), findsNothing);
      expect(
          find.byKey(const ValueKey('post-stats-change-flat')), findsNothing);
    });

    testWidgets('before the first numbers it points to posting',
        (tester) async {
      await tester.pumpWidget(_app(HomeStatsCard(
          loadSummary: (_, [__]) async => _summary(
              withUpdate: false,
              viewsChange: null,
              totals: const {'views': 0}))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-stats-empty')), findsOneWidget);
      expect(findDisplayText('โพสต์แรกผ่าน PostDee แล้วตัวเลขจะขึ้นที่นี่'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('home-stats-view-all')), findsNothing);
      expect(find.byKey(const ValueKey('home-stats-bars')), findsNothing);
    });

    testWidgets('shows a skeleton while loading', (tester) async {
      final pending = Completer<PostStatsSummaryResult>();
      await tester.pumpWidget(
          _app(HomeStatsCard(loadSummary: (_, [__]) => pending.future)));
      await tester.pump();
      expect(find.byKey(const ValueKey('home-stats-loading')), findsOneWidget);
      expect(find.text('12.4K'), findsNothing);
      pending.complete(_summary());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-stats-loading')), findsNothing);
    });

    testWidgets('a failed read offers a retry that loads again',
        (tester) async {
      var calls = 0;
      await tester.pumpWidget(_app(HomeStatsCard(
          loadSummary: (_, [__]) async {
            calls++;
            if (calls == 1) throw const ApiException('offline');
            return _summary();
          })));
      await tester.pumpAndSettle();
      expect(find.text('โหลดสถิติโพสต์ไม่สำเร็จ'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('home-stats-retry')));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('12.4K'), findsOneWidget);
      expect(find.byKey(const ValueKey('home-stats-retry')), findsNothing);
    });

    testWidgets('a plan that no longer includes stats shows the teaser',
        (tester) async {
      await tester.pumpWidget(_app(HomeStatsCard(
          loadSummary: (_, [__]) async => PostStatsSummaryResult.fromJson(const {
                'status': 'ok',
                'available': false,
                'reason': 'PAID_PLAN_REQUIRED',
              }))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-stats-teaser')), findsOneWidget);
    });

    testWidgets('"ดูทั้งหมด" opens the stats screen', (tester) async {
      await tester.pumpWidget(_app(HomeStatsCard(
        loadSummary: (_, [__]) async => _summary(),
        loadPosts: (_, [__]) async => const PostStatsPostsResult(),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-stats-view-all')));
      await tester.pumpAndSettle();
      expect(find.byType(PostStatsScreen), findsOneWidget);
      expect(find.text('สถิติโพสต์'), findsOneWidget);
    });

    testWidgets('English copy and compact numbers', (tester) async {
      await tester.pumpWidget(_app(
          HomeStatsCard(loadSummary: (_, [__]) async => _summary()),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('Views in the last 7 days'), findsOneWidget);
      expect(find.text('View all'), findsOneWidget);
      expect(find.text('Tue'), findsOneWidget);
      expect(
          find.text('Counts posts sent through PostDee only. Numbers may be '
              'a little behind each app.'),
          findsOneWidget);
      expect(find.textContaining('Last updated'), findsNothing);
    });

    testWidgets('Vietnamese copy, weekdays and decimal comma', (tester) async {
      await tester.pumpWidget(_app(
          HomeStatsCard(loadSummary: (_, [__]) async => _summary()),
          locale: const Locale('vi')));
      await tester.pumpAndSettle();
      expect(find.text('Lượt xem 7 ngày qua'), findsOneWidget);
      expect(find.text('12,4K'), findsOneWidget);
      expect(find.text('▲ 26,5%'), findsOneWidget);
      expect(find.text('T3'), findsOneWidget);
    });
  });

  group('HomeStatsTeaser', () {
    testWidgets('shows the promise, two hidden tiles and opens the plans',
        (tester) async {
      var opened = 0;
      await tester
          .pumpWidget(_app(HomeStatsTeaser(onOpenPaywall: () => opened++)));
      await tester.pumpAndSettle();
      expect(find.text('ดูว่าโพสต์ไหนปัง'), findsOneWidget);
      expect(findDisplayText('ยอดวิว ไลก์ คอมเมนต์ และแชร์ของทุกโพสต์ ในที่เดียว'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('home-stats-teaser-tile-views')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('home-stats-teaser-tile-likes')),
          findsOneWidget);
      expect(find.text('• • •'), findsNWidgets(2));
      // Owner decision 2026-12-01: no chart chip and no lock on the button.
      expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
      expect(find.byIcon(Icons.bar_chart_rounded), findsNothing);
      await tester.tap(find.text('ดูแพ็กเกจ'));
      expect(opened, 1);
    });

    testWidgets('Filipino copy', (tester) async {
      await tester.pumpWidget(_app(const HomeStatsTeaser(),
          locale: const Locale('tl')));
      await tester.pumpAndSettle();
      expect(find.text('Tingnan kung aling post ang sumisikat'), findsOneWidget);
      expect(find.text('Tingnan ang mga plan'), findsOneWidget);
    });
  });

  group('channel warning', () {
    const tiktok = SocialConnectionResult(platform: 'TIKTOK', connected: true);
    const youtubeReconnect = SocialConnectionResult(
        platform: 'YOUTUBE_SHORTS', connected: true, reconnectRequired: true);

    test('nothing to say while a channel can post', () {
      expect(homeChannelWarningFor(const [tiktok]), isNull);
    });

    test('a channel to connect again comes first and is named', () {
      final warning =
          homeChannelWarningFor(const [tiktok, youtubeReconnect]);
      expect(warning?.kind, HomeChannelWarningKind.reconnect);
      expect(warning?.platforms.map((p) => p.apiValue), ['YOUTUBE_SHORTS']);
    });

    test('a standing cleanup warning', () {
      final warning = homeChannelWarningFor(SocialConnectionList(
        const [tiktok],
        cleanupWarnings: [
          SocialAccountSetCleanupWarning(
              setNumber: 1,
              reason: SocialAccountSetCleanupReason.inactive,
              deleteAfter: DateTime.utc(2026, 12, 20)),
        ],
      ));
      expect(warning?.kind, HomeChannelWarningKind.cleanup);
    });

    test('no usable channel', () {
      expect(homeChannelWarningFor(const [])?.kind,
          HomeChannelWarningKind.nothingConnected);
      expect(
          homeChannelWarningFor(const [
            SocialConnectionResult(platform: 'TIKTOK', connected: false)
          ])?.kind,
          HomeChannelWarningKind.nothingConnected);
    });

    testWidgets('the bar names the channel and opens Connect channels',
        (tester) async {
      var opened = 0;
      await tester.pumpWidget(_app(HomeChannelWarningBar(
        warning: homeChannelWarningFor(const [youtubeReconnect]),
        onOpenConnections: () => opened++,
      )));
      expect(findDisplayText('ต้องเชื่อมต่อ YouTube Shorts ใหม่'),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('home-channel-warning-open')));
      expect(opened, 1);
    });

    testWidgets('English and Vietnamese reconnect copy', (tester) async {
      final warning = homeChannelWarningFor(const [youtubeReconnect]);
      await tester.pumpWidget(_app(HomeChannelWarningBar(warning: warning),
          locale: const Locale('en')));
      expect(findDisplayText('Reconnect YouTube Shorts to keep posting'),
          findsOneWidget);
      await tester.pumpWidget(_app(HomeChannelWarningBar(warning: warning),
          locale: const Locale('vi')));
      expect(findDisplayText('Kết nối lại YouTube Shorts để tiếp tục đăng'),
          findsOneWidget);
    });
  });

  group('HomeActivitySection with post stats', () {
    setUp(() => PostDeeAuthSessionStore.instance.signIn(
          AuthSession.authenticated(userId: 'seller', idToken: 'test-seller'),
        ));
    tearDown(() => PostDeeAuthSessionStore.instance.clear());

    HomeActivitySection section({
      GlobalKey<HomeActivitySectionState>? key,
      PostStatsAccess postStats = PostStatsAccess.off,
      List<SocialConnectionResult> connections = const [
        SocialConnectionResult(platform: 'TIKTOK', connected: true),
      ],
      PostStatsSummaryLoader? loadSummary,
      VoidCallback? onOpenPaywall,
    }) =>
        HomeActivitySection(
          key: key,
          loadDrafts: () async => [],
          loadConnections: () async => connections,
          loadScheduledPosts: () async => [],
          onCreatePost: () async {},
          onResumeDraft: (_) async {},
          onOpenConnections: () {},
          now: () => _now,
          postStats: postStats,
          loadPostStatsSummary: loadSummary ?? (_, [__]) async => _summary(),
          onOpenPaywall: onOpenPaywall,
        );

    testWidgets('switched off keeps the connections card exactly',
        (tester) async {
      var statsCalls = 0;
      await tester.pumpWidget(_app(section(loadSummary: (_, [__]) async {
        statsCalls++;
        return _summary();
      })));
      await tester.pumpAndSettle();
      expect(find.text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('home-manage-connections')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-stats-card')), findsNothing);
      expect(find.byKey(const ValueKey('home-stats-teaser')), findsNothing);
      expect(statsCalls, 0);
    });

    testWidgets('paid plan: stats card instead of the connections card',
        (tester) async {
      await tester.pumpWidget(_app(section(
          postStats: const PostStatsAccess(enabled: true, included: true))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-stats-card')), findsOneWidget);
      expect(find.text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsNothing);
      expect(
          find.byKey(const ValueKey('home-manage-connections')), findsNothing);
      // Every channel can post, so no warning bar.
      expect(find.byType(HomeChannelWarningBar), findsNothing);
    });

    testWidgets('a channel that needs attention shows the warning bar',
        (tester) async {
      await tester.pumpWidget(_app(section(
        postStats: const PostStatsAccess(enabled: true, included: true),
        connections: const [],
      )));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('home-channel-warning-nothingConnected')),
          findsOneWidget);
      expect(findDisplayText('ยังไม่ได้เชื่อมช่องทาง'), findsOneWidget);
      expect(find.byKey(const ValueKey('home-stats-card')), findsOneWidget);
    });

    testWidgets('free plan: the teaser opens the plans', (tester) async {
      var opened = 0;
      var statsCalls = 0;
      await tester.pumpWidget(_app(section(
        postStats: const PostStatsAccess(enabled: true, included: false),
        loadSummary: (_, [__]) async {
          statsCalls++;
          return _summary();
        },
        onOpenPaywall: () => opened++,
      )));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-stats-teaser')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-stats-card')), findsNothing);
      expect(statsCalls, 0);
      await tester.tap(find.byKey(const ValueKey('home-stats-teaser-plans')));
      expect(opened, 1);
    });

    testWidgets('Home refresh reads the stats again', (tester) async {
      final key = GlobalKey<HomeActivitySectionState>();
      var statsCalls = 0;
      await tester.pumpWidget(_app(section(
        key: key,
        postStats: const PostStatsAccess(enabled: true, included: true),
        loadSummary: (_, [__]) async {
          statsCalls++;
          return _summary();
        },
      )));
      await tester.pumpAndSettle();
      expect(statsCalls, 1);
      final refreshed = await key.currentState!.refresh();
      await tester.pumpAndSettle();
      expect(refreshed, isTrue);
      expect(statsCalls, 2);
    });
  });

  group('HomeScreen reads the switch from the billing status', () {
    setUp(() => PostDeeAuthSessionStore.instance.signIn(
          AuthSession.authenticated(userId: 'seller', idToken: 'test-seller'),
        ));
    tearDown(() => PostDeeAuthSessionStore.instance.clear());

    SubscriptionStatusResult subscription(PostStatsAccess postStats) =>
        SubscriptionStatusResult(
          userId: 'seller',
          plan: 'PRO',
          status: 'ACTIVE',
          canSchedule: true,
          canUseAiCaptions: true,
          canUseAnalytics: false,
          postStats: postStats,
        );

    Future<void> pumpHome(WidgetTester tester, PostStatsAccess access) async {
      tester.view.physicalSize = const Size(430, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('th'),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: HomeScreen(
            loadSubscription: () async => subscription(access),
            loadRecentPosts: () async => const [],
            loadDrafts: () async => [],
            loadClipGroups: () async => [],
            loadConnections: () async =>
                const [SocialConnectionResult(platform: 'TIKTOK', connected: true)],
            loadScheduledPosts: () async => const [],
            loadLinkProfile: () async => null,
            loadServiceStatus: () async => const [],
            loadPostStatsSummary: (_, [__]) async => _summary(),
            now: () => _now,
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('switch on: the stats card replaces the connections card',
        (tester) async {
      await pumpHome(
          tester, const PostStatsAccess(enabled: true, included: true));
      expect(find.byKey(const ValueKey('home-stats-card')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('home-manage-connections')), findsNothing);
    });

    testWidgets('switch off (older server): Home is unchanged',
        (tester) async {
      await pumpHome(tester, PostStatsAccess.off);
      expect(find.byKey(const ValueKey('home-stats-card')), findsNothing);
      expect(find.byKey(const ValueKey('home-stats-teaser')), findsNothing);
      expect(
          find.byKey(const ValueKey('home-manage-connections')), findsOneWidget);
    });
  });

  for (final (locale, scale) in const [
    (Locale('th'), 2.0),
    (Locale('en'), 2.0),
    (Locale('vi'), 1.3),
    (Locale('tl'), 2.0),
  ]) {
    testWidgets('fits a 320 dp phone at ${scale}x text ($locale)',
        (tester) async {
      tester.view.physicalSize = const Size(320, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
                size: const Size(320, 3000),
                textScaler: TextScaler.linear(scale),
                disableAnimations: true),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  HomeChannelWarningBar(
                      warning: homeChannelWarningFor(const [
                        SocialConnectionResult(
                            platform: 'INSTAGRAM_REELS',
                            connected: true,
                            reconnectRequired: true),
                      ]),
                      onOpenConnections: () {}),
                  HomeStatsCard(
                      loadSummary: (_, [__]) async => _summary(viewsChange: -15)),
                  HomeStatsTeaser(onOpenPaywall: () {}),
                ]),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('home-stats-card')), findsOneWidget);
    });
  }
  // Launch audit 2026-12-08, B21: the server counts UTC days, so between
  // 00:00 and 07:00 in Thailand its newest day was the phone's yesterday and
  // Home drew it as today. Today's bar now follows the phone's own day.
  group('today follows the phone', () {
    List<PostStatsDay> serverDays() => [
          for (var i = 0; i < 7; i++)
            PostStatsDay(
                day: DateTime.parse('${_dayNames[i]}T00:00:00Z'),
                totals: PostStatsTotals(views: (i + 1) * 100)),
        ];
    String dayName(PostStatsDay day) =>
        day.day.toIso8601String().substring(0, 10);

    test('east of UTC after midnight: today gets its own empty bar', () {
      // 03:00 on Wednesday 2 Dec on the phone; the server's newest is 1 Dec.
      final bars = homeStatsBarDays(serverDays(), DateTime(2026, 12, 2, 3));
      expect(bars.map(dayName), [
        '2026-11-26',
        '2026-11-27',
        '2026-11-28',
        '2026-11-29',
        '2026-11-30',
        '2026-12-01',
        '2026-12-02',
      ]);
      expect(bars[5].totals.views, 700, reason: 'yesterday keeps its views');
      expect(bars.last.totals.views, 0);
    });

    test('west of UTC late in the evening: the next UTC day joins today', () {
      // 21:00 on Monday 30 Nov on the phone; the server has started 1 Dec.
      final bars = homeStatsBarDays(serverDays(), DateTime(2026, 11, 30, 21));
      expect(bars.map(dayName), [
        '2026-11-25',
        '2026-11-26',
        '2026-11-27',
        '2026-11-28',
        '2026-11-29',
        '2026-11-30',
      ], reason: 'no bar for a day the server did not send');
      expect(bars.last.totals.views, 600 + 700);
    });

    test('the same day keeps the server days; a far-off clock too', () {
      final days = serverDays();
      expect(homeStatsBarDays(days, DateTime(2026, 12, 1, 12)).map(dayName),
          days.map(dayName));
      expect(homeStatsBarDays(days, DateTime(2027, 3, 1, 12)), same(days));
      expect(homeStatsBarDays(const [], DateTime(2026, 12, 1)), isEmpty);
    });

    testWidgets('the darker bar is today on the phone', (tester) async {
      await tester.pumpWidget(_app(HomeStatsCard(
          now: () => DateTime(2026, 12, 2, 3),
          loadSummary: (_, [__]) async => _summary())));
      await tester.pumpAndSettle();
      expect(_barColor(tester, 'home-stats-bar-today'),
          AppTheme.actionBackground);
      // Thursday 26 Nov to Wednesday 2 Dec, in Thai; today is in bold.
      const weekdays = ['พฤ', 'ศ', 'ส', 'อา', 'จ', 'อ', 'พ'];
      for (var i = 0; i < 7; i++) {
        expect(
            tester
                .widget<Text>(find.byKey(ValueKey('home-stats-weekday-$i')))
                .data,
            weekdays[i]);
      }
      // The 7-day total is still the server's.
      expect(find.text('12.4K'), findsOneWidget);
    });
  });

  // Launch audit 2026-12-08, B15.
  group('quiet errors', () {
    testWidgets('without numbers the card hides; with numbers no retry row',
        (tester) async {
      var calls = 0;
      final key = GlobalKey<HomeStatsCardState>();
      await tester.pumpWidget(_app(HomeStatsCard(
          key: key,
          quietErrors: true,
          loadSummary: (_, [__]) async {
            calls++;
            if (calls != 2) throw const ApiException('down', statusCode: 503);
            return _summary();
          })));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-stats-error')), findsNothing);
      expect(find.text('โหลดสถิติโพสต์ไม่สำเร็จ'), findsNothing);
      expect(await key.currentState!.refresh(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('12.4K'), findsOneWidget);
      expect(await key.currentState!.refresh(), isFalse);
      await tester.pumpAndSettle();
      expect(find.text('12.4K'), findsOneWidget);
      expect(find.byKey(const ValueKey('home-stats-retry')), findsNothing);
    });
  });
}
