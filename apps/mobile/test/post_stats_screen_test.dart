import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_ja.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_post_stats.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/stats/post_stats_parts.dart';
import 'package:postdee_mobile/features/stats/post_stats_screen.dart';

Map<String, Object?> _platform(String platform, int views,
        {List<String> unavailable = const []}) =>
    {
      'platform': platform,
      'views': views,
      'likes': views ~/ 10,
      'comments': 2,
      'shares': unavailable.contains('shares') ? 0 : 1,
      'unavailable': unavailable,
    };

PostStatsSummaryResult _summary(PostStatsRange range) =>
    PostStatsSummaryResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': range.apiValue,
      'updatedAt': '2026-12-01T09:30:00.000Z',
      'totals': {
        'views': range == PostStatsRange.sevenDays ? 1500 : 45000,
        'likes': 150,
        'comments': 4,
        'shares': 1,
      },
      'change': {'views': 10},
      'days': const [],
      'platforms': [
        _platform('TIKTOK', 1000),
        _platform('YOUTUBE_SHORTS', 500, unavailable: ['shares']),
      ],
    });

PostStatsPostsResult _posts(PostStatsRange range) =>
    PostStatsPostsResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': range.apiValue,
      'posts': [
        {
          'postId': 'post-top',
          'captionPreview': 'Top clip of the week',
          'publishedAt': '2026-11-28T09:00:00.000Z',
          'totals': {'views': 1200, 'likes': 100, 'comments': 3, 'shares': 1},
          'platforms': [_platform('TIKTOK', 1200)],
        },
        {
          'postId': 'post-second',
          'captionPreview': '',
          'publishedAt': null,
          'totals': {'views': 300, 'likes': 50, 'comments': 1, 'shares': 0},
          'platforms': [
            _platform('YOUTUBE_SHORTS', 300, unavailable: ['shares'])
          ],
        },
      ],
    });

Widget _app(Widget home, {Locale locale = const Locale('th')}) => MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: MediaQuery(
          data: const MediaQueryData(
              size: Size(430, 2400), disableAnimations: true),
          child: home),
    );

void main() {
  group('PostStatsScreen', () {
    testWidgets('shows totals, per-app rows with "—" and ranked posts',
        (tester) async {
      tester.view.physicalSize = const Size(430, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app(PostStatsScreen(
          loadSummary: (range, [_]) async => _summary(range),
          loadPosts: (range, [_]) async => _posts(range))));
      await tester.pumpAndSettle();

      expect(find.text('สถิติโพสต์'), findsOneWidget);
      expect(find.text('ยอดวิว 7 วันล่าสุด'), findsOneWidget);
      expect(find.byKey(const ValueKey('post-stats-total-views')),
          findsOneWidget);
      expect(find.text('1,500'), findsOneWidget);

      final youtube =
          find.byKey(const ValueKey('post-stats-platform-YOUTUBE_SHORTS'));
      expect(find.descendant(of: youtube, matching: find.text('—')),
          findsOneWidget);
      final tiktok = find.byKey(const ValueKey('post-stats-platform-TIKTOK'));
      expect(find.descendant(of: tiktok, matching: find.text('—')),
          findsNothing);
      expect(find.text('แต่ละแอปนับยอดวิวไม่เหมือนกัน'), findsOneWidget);

      // Ranked by views, as the server sent them.
      final top = tester.getTopLeft(
          find.byKey(const ValueKey('post-stats-post-post-top')));
      final second = tester.getTopLeft(
          find.byKey(const ValueKey('post-stats-post-post-second')));
      expect(top.dy, lessThan(second.dy));
      expect(find.text('Top clip of the week'), findsOneWidget);
      // An empty caption is named, not left blank.
      expect(find.text('โพสต์ของคุณ'), findsOneWidget);
      final secondRow =
          find.byKey(const ValueKey('post-stats-post-post-second'));
      expect(find.descendant(of: secondRow, matching: find.text('—')),
          findsOneWidget);
    });

    testWidgets('the 30-day switch reads the other range', (tester) async {
      final asked = <PostStatsRange>[];
      await tester.pumpWidget(_app(PostStatsScreen(
          loadSummary: (range, [_]) async {
            asked.add(range);
            return _summary(range);
          },
          loadPosts: (range, [_]) async => _posts(range))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('post-stats-range-30d')));
      await tester.pumpAndSettle();
      expect(asked, [PostStatsRange.sevenDays, PostStatsRange.thirtyDays]);
      expect(find.text('ยอดวิว 30 วันล่าสุด'), findsOneWidget);
      expect(find.text('45K'), findsOneWidget);
    });

    testWidgets('a failed read offers a retry', (tester) async {
      var calls = 0;
      await tester.pumpWidget(_app(PostStatsScreen(
          loadSummary: (range, [_]) async {
            calls++;
            if (calls == 1) throw const ApiException('offline');
            return _summary(range);
          },
          loadPosts: (range, [_]) async => _posts(range))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('post-stats-error')), findsOneWidget);
      await tester.tap(find.text('ลองใหม่'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('post-stats-totals')), findsOneWidget);
    });

    testWidgets('a plan without stats points to the plans', (tester) async {
      var opened = 0;
      const unavailable = {
        'status': 'ok',
        'available': false,
        'reason': 'PAID_PLAN_REQUIRED',
      };
      await tester.pumpWidget(_app(PostStatsScreen(
        loadSummary: (_, [__]) async =>
            PostStatsSummaryResult.fromJson(unavailable),
        loadPosts: (_, [__]) async => PostStatsPostsResult.fromJson(unavailable),
        onOpenPaywall: () => opened++,
      )));
      await tester.pumpAndSettle();
      expect(find.text('สถิติโพสต์มีในแพ็กเกจที่ชำระเงิน'), findsOneWidget);
      await tester.tap(find.text('ดูแพ็กเกจ'));
      expect(opened, 1);
    });

    testWidgets('English copy', (tester) async {
      await tester.pumpWidget(_app(
          PostStatsScreen(
              loadSummary: (range, [_]) async => _summary(range),
              loadPosts: (range, [_]) async => _posts(range)),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('Post stats'), findsOneWidget);
      expect(find.text('7 days'), findsOneWidget);
      expect(find.text('30 days'), findsOneWidget);
      expect(find.text('By app'), findsOneWidget);
    });
  });

  testWidgets('fits a 320 dp phone at 2x text', (tester) async {
    tester.view.physicalSize = const Size(320, 4000);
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
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2), disableAnimations: true),
          child: child!),
      home: PostStatsScreen(
          loadSummary: (range, [_]) async => _summary(range),
          loadPosts: (range, [_]) async => _posts(range)),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('post-stats-totals')), findsOneWidget);
  });

  group('post detail', () {
    PostSummaryResult post({PostPlatformStats? stats}) => PostSummaryResult(
          id: 'post-1',
          caption: 'Published clip',
          videoS3Key: 'uploads/post-1.mp4',
          platforms: const ['YOUTUBE_SHORTS'],
          status: 'PUBLISHED',
          createdAt: DateTime.utc(2026, 11, 28),
          publishedAt: DateTime.utc(2026, 11, 28, 1),
          platformResults: [
            PostPlatformResult(
                postId: 'post-1',
                platform: 'YOUTUBE_SHORTS',
                status: 'PUBLISHED',
                stats: stats),
          ],
        );

    Future<void> open(WidgetTester tester, PostSummaryResult post) async {
      tester.view.physicalSize = const Size(430, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
          _app(PostDetailScreen(post: post, refreshOnOpen: false)));
      await tester.pumpAndSettle();
    }

    testWidgets('a channel with stats shows its four numbers', (tester) async {
      await open(
          tester,
          post(
              stats: PostPlatformStats(
                  totals: const PostStatsTotals(
                      views: 15300, likes: 420, comments: 12),
                  unavailable: const {PostStatsMetric.shares},
                  updatedAt: DateTime.utc(2026, 12, 1, 8))));
      final row = find.byKey(const ValueKey('post-detail-stats-YOUTUBE_SHORTS'));
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('15.3K')),
          findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('420')),
          findsOneWidget);
      expect(
          find.descendant(of: row, matching: find.text('—')), findsOneWidget);
    });

    testWidgets('no stats from the server, no row', (tester) async {
      await open(tester, post());
      expect(find.byKey(const ValueKey('post-detail-stats-YOUTUBE_SHORTS')),
          findsNothing);
    });
  });

  group('formatting', () {
    test('compact counts by language', () {
      expect(formatPostStatsCount(0, 'th'), '0');
      expect(formatPostStatsCount(9800, 'en'), '9,800');
      expect(formatPostStatsCount(12400, 'th'), '12.4K');
      expect(formatPostStatsCount(10000, 'en'), '10K');
      expect(formatPostStatsCount(999999, 'en'), '999K');
      expect(formatPostStatsCount(1250000, 'tl'), '1.2M');
      expect(formatPostStatsCount(3000000000, 'en'), '3B');
      expect(formatPostStatsCount(9800, 'vi'), '9.800');
      expect(formatPostStatsCount(12400, 'vi'), '12,4K');
      expect(formatPostStatsCount(12400, 'ja'), '1.2万');
      expect(formatPostStatsCount(9800, 'ja'), '9,800');
      expect(formatPostStatsCount(-5, 'en'), '0');
    });

    test('percent without sign', () {
      expect(formatPostStatsPercent(26.5, 'en'), '26.5%');
      expect(formatPostStatsPercent(-15, 'th'), '15%');
      expect(formatPostStatsPercent(26.5, 'vi'), '26,5%');
    });
  });

  group('copy', () {
    test('every post stats message has Vietnamese, Filipino and Japanese', () {
      for (final english in postStatsUiTranslations.keys) {
        expect(postDeeUiTranslations.containsKey(english), isTrue,
            reason: english);
        expect(japaneseUiTranslations[english], isNotNull, reason: english);
        expect(postStatsJapaneseTranslations[english], isNotNull,
            reason: english);
      }
      expect(postStatsJapaneseTranslations.keys.toSet(),
          postStatsUiTranslations.keys.toSet());
    });

    test('templates fill the channel names and percent', () {
      expect(
          translatePostDeeEnglish(
              'tl', 'Reconnect TikTok, Instagram Reels to keep posting'),
          'Ikonekta muli ang TikTok, Instagram Reels para makapag-post');
      expect(translatePostDeeEnglish('ja', 'Up 26.5% from the period before'),
          '前の期間より26.5%増加');
      expect(translatePostDeeEnglish('vi', 'Views: not available'),
          'Views: không có số liệu');
    });

    test('customer copy names no outside provider', () {
      final provider =
          RegExp('PostProxy|PostPeer|Gemini|OpenAI', caseSensitive: false);
      for (final entry in postStatsUiTranslations.entries) {
        expect(provider.hasMatch(entry.key), isFalse, reason: entry.key);
        expect(provider.hasMatch(entry.value.$1), isFalse, reason: entry.key);
        expect(provider.hasMatch(entry.value.$2), isFalse, reason: entry.key);
      }
      for (final value in postStatsJapaneseTranslations.values) {
        expect(provider.hasMatch(value), isFalse, reason: value);
      }
    });
  });
}
