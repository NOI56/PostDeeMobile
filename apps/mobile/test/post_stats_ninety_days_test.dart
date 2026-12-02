import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_post_stats.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/stats/post_stats_screen.dart';

// The 90-day range (owner, 2026-12-02): offered only when the server lists
// it in `ranges`; an older server answers 7d and 30d only.

Map<String, Object?> _summaryJson(PostStatsRange range,
        {List<String>? ranges}) =>
    {
      'status': 'ok',
      'available': true,
      'range': range.apiValue,
      if (ranges != null) 'ranges': ranges,
      'updatedAt': '2026-12-01T09:30:00.000Z',
      'totals': {
        'views': switch (range) {
          PostStatsRange.sevenDays => 1500,
          PostStatsRange.thirtyDays => 45000,
          PostStatsRange.ninetyDays => 120000,
        },
        'likes': 150,
        'comments': 4,
        'shares': 1,
      },
      'days': const [],
      'platforms': const [],
    };

Future<PostStatsPostsResult> _posts(PostStatsRange range, [int? _]) async =>
    PostStatsPostsResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': range.apiValue,
      'posts': const [],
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

const _allRanges = ['7d', '30d', '90d'];
const _firstMonthNoteKey = ValueKey('post-stats-first-month-note');

void main() {
  group('range parsing', () {
    test('reads 90d and the ranges the server answers', () {
      final summary = PostStatsSummaryResult.fromJson(
          _summaryJson(PostStatsRange.ninetyDays, ranges: _allRanges));
      expect(summary.range, PostStatsRange.ninetyDays);
      expect(summary.ranges, PostStatsRange.values);
      final posts = PostStatsPostsResult.fromJson(const {
        'status': 'ok',
        'available': true,
        'range': '90d',
        'posts': [],
      });
      expect(posts.range, PostStatsRange.ninetyDays);
    });

    test('an older server without a list offers 7 and 30 days', () {
      final summary = PostStatsSummaryResult.fromJson(
          _summaryJson(PostStatsRange.sevenDays));
      expect(summary.ranges,
          [PostStatsRange.sevenDays, PostStatsRange.thirtyDays]);
    });

    test('unknown or malformed ranges are skipped', () {
      final mixed = PostStatsSummaryResult.fromJson(_summaryJson(
          PostStatsRange.sevenDays,
          ranges: ['7d', '1y', '90d', 'today']));
      expect(
          mixed.ranges, [PostStatsRange.sevenDays, PostStatsRange.ninetyDays]);
      final empty = PostStatsSummaryResult.fromJson(
          _summaryJson(PostStatsRange.sevenDays, ranges: ['1y']));
      expect(
          empty.ranges, [PostStatsRange.sevenDays, PostStatsRange.thirtyDays]);
      final unknownRange = PostStatsSummaryResult.fromJson(
          {..._summaryJson(PostStatsRange.sevenDays), 'range': '1y'});
      expect(unknownRange.range, PostStatsRange.sevenDays);
    });
  });

  group('PostStatsScreen 90 days', () {
    testWidgets('a server that answers 90 days gets a 90-day button',
        (tester) async {
      final asked = <PostStatsRange>[];
      await tester.pumpWidget(_app(PostStatsScreen(
          loadSummary: (range, [_]) async {
            asked.add(range);
            return PostStatsSummaryResult.fromJson(
                _summaryJson(range, ranges: _allRanges));
          },
          loadPosts: _posts)));
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey('post-stats-range-90d')), findsOneWidget);
      expect(find.text('90 วัน'), findsOneWidget);
      // The first-month note belongs to the 90-day view only.
      expect(find.byKey(_firstMonthNoteKey), findsNothing);

      await tester.tap(find.byKey(const ValueKey('post-stats-range-90d')));
      await tester.pumpAndSettle();
      expect(asked, [PostStatsRange.sevenDays, PostStatsRange.ninetyDays]);
      expect(find.text('ยอดวิว 90 วันล่าสุด'), findsOneWidget);
      expect(find.text('120K'), findsOneWidget);
      expect(
          find.text(
              keepWordsTogether('ยอดของแต่ละโพสต์นับถึง 30 วันหลังโพสต์')),
          findsOneWidget);
      // Under the PostDee-only note.
      expect(
          tester.getTopLeft(find.byKey(_firstMonthNoteKey)).dy,
          greaterThan(tester
              .getTopLeft(find.byKey(const ValueKey('post-stats-source-note')))
              .dy));

      await tester.tap(find.byKey(const ValueKey('post-stats-range-30d')));
      await tester.pumpAndSettle();
      expect(find.text('ยอดวิว 30 วันล่าสุด'), findsOneWidget);
      expect(find.byKey(_firstMonthNoteKey), findsNothing);
    });

    testWidgets('an older server keeps 7 and 30 days only', (tester) async {
      await tester.pumpWidget(_app(PostStatsScreen(
          loadSummary: (range, [_]) async =>
              PostStatsSummaryResult.fromJson(_summaryJson(range)),
          loadPosts: _posts)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('post-stats-range-7d')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('post-stats-range-30d')), findsOneWidget);
      expect(find.byKey(const ValueKey('post-stats-range-90d')), findsNothing);
    });

    testWidgets('the 90-day copy reads in English', (tester) async {
      await tester.pumpWidget(_app(
          PostStatsScreen(
              initialRange: PostStatsRange.ninetyDays,
              loadSummary: (range, [_]) async =>
                  PostStatsSummaryResult.fromJson(
                      _summaryJson(range, ranges: _allRanges)),
              loadPosts: _posts),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('90 days'), findsOneWidget);
      expect(find.text('Views in the last 90 days'), findsOneWidget);
      expect(
          find.text(keepWordsTogether(
              "Each post's numbers are counted up to 30 days after posting.")),
          findsOneWidget);
    });
  });

  test('the 90-day copy has Vietnamese, Filipino and Japanese', () {
    for (final key in [
      '90 days',
      'Views in the last 90 days',
      "Each post's numbers are counted up to 30 days after posting.",
    ]) {
      final (vietnamese, filipino) = postStatsUiTranslations[key]!;
      expect(vietnamese, isNotEmpty, reason: key);
      expect(filipino, isNotEmpty, reason: key);
      expect(postStatsJapaneseTranslations[key], isNotEmpty, reason: key);
    }
  });
}
