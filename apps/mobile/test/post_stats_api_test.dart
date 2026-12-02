import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

const _summaryJson = {
  'status': 'ok',
  'available': true,
  'range': '7d',
  'updatedAt': '2026-12-01T09:30:00.000Z',
  'totals': {'views': 12400, 'likes': 830, 'comments': 41, 'shares': 17},
  'previousTotals': {'views': 9800, 'likes': 700, 'comments': 0, 'shares': 20},
  'change': {'views': 26.5, 'likes': 18.6, 'comments': null, 'shares': -15},
  'days': [
    {'day': '2026-11-25', 'views': 1200, 'likes': 80, 'comments': 3, 'shares': 1},
    {'day': 'not-a-day', 'views': 1},
  ],
  'platforms': [
    {
      'platform': 'YOUTUBE_SHORTS',
      'views': 500,
      'likes': 20,
      'comments': 2,
      'shares': 0,
      'unavailable': ['shares', 'unknown'],
    },
  ],
};

void main() {
  group('subscription.postStats', () {
    Map<String, Object?> status([Object? postStats]) => {
          'userId': 'seller',
          'plan': 'STARTER',
          'status': 'ACTIVE',
          'canSchedule': true,
          'canUseAiCaptions': true,
          'canUseAnalytics': false,
          if (postStats != null) 'postStats': postStats,
        };

    test('reads enabled and included', () {
      final access = SubscriptionStatusResult.fromJson(
              status({'enabled': true, 'included': true}))
          .postStats;
      expect(access.enabled, isTrue);
      expect(access.included, isTrue);
    });

    test('an older server or a malformed value means off', () {
      for (final value in [null, 'on', {'enabled': 'true', 'included': 1}]) {
        final access = SubscriptionStatusResult.fromJson(status(value)).postStats;
        expect(access.enabled, isFalse, reason: '$value');
        expect(access.included, isFalse, reason: '$value');
      }
    });
  });

  group('summary', () {
    test('parses totals, change, days and platforms', () {
      final summary = PostStatsSummaryResult.fromJson(_summaryJson);
      expect(summary.available, isTrue);
      expect(summary.isEmpty, isFalse);
      expect(summary.updatedAt, DateTime.utc(2026, 12, 1, 9, 30));
      expect(summary.totals.views, 12400);
      expect(summary.previousTotals.comments, 0);
      expect(summary.change[PostStatsMetric.views], 26.5);
      expect(summary.change[PostStatsMetric.shares], -15);
      expect(summary.change.containsKey(PostStatsMetric.comments), isFalse);
      expect(summary.days.single.day, DateTime.utc(2026, 11, 25));
      expect(summary.days.single.totals.likes, 80);
      final platform = summary.platforms.single;
      expect(platform.platform, 'YOUTUBE_SHORTS');
      expect(platform.unavailable, {PostStatsMetric.shares});
    });

    test('unavailable answers carry their reason', () {
      expect(
          PostStatsSummaryResult.fromJson(const {
            'status': 'ok',
            'available': false,
            'reason': 'PAID_PLAN_REQUIRED',
          }).unavailableReason,
          PostStatsUnavailableReason.paidPlanRequired);
      expect(
          PostStatsSummaryResult.fromJson(const {
            'status': 'ok',
            'available': false,
            'reason': 'NOT_ENABLED',
          }).unavailableReason,
          PostStatsUnavailableReason.notEnabled);
    });

    test('no read yet and no numbers is empty', () {
      final summary = PostStatsSummaryResult.fromJson(const {
        'status': 'ok',
        'available': true,
        'range': '7d',
        'updatedAt': null,
        'totals': {'views': 0, 'likes': 0, 'comments': 0, 'shares': 0},
      });
      expect(summary.isEmpty, isTrue);
    });
  });

  test('posts parse caption, totals and platforms', () {
    final result = PostStatsPostsResult.fromJson(const {
      'status': 'ok',
      'available': true,
      'range': '30d',
      'posts': [
        {
          'postId': 'post-1',
          'captionPreview': 'First caption',
          'publishedAt': '2026-11-28T09:00:00.000Z',
          'totals': {'views': 1000, 'likes': 45, 'comments': 7, 'shares': 3},
          'platforms': [
            {
              'platform': 'TIKTOK',
              'views': 900,
              'likes': 40,
              'comments': 6,
              'shares': 3,
              'unavailable': <String>[],
            },
          ],
        },
        {'captionPreview': 'missing id'},
      ],
    });
    expect(result.range, PostStatsRange.thirtyDays);
    final post = result.posts.single;
    expect(post.postId, 'post-1');
    expect(post.captionPreview, 'First caption');
    expect(post.totals.views, 1000);
    expect(post.platforms.single.totals.views, 900);
  });

  test('post detail platform entries read stats only when sent', () {
    final withStats = PostPlatformResult.fromJson(const {
      'postId': 'post-1',
      'platform': 'YOUTUBE_SHORTS',
      'status': 'PUBLISHED',
      'stats': {
        'views': 50,
        'likes': 4,
        'comments': 1,
        'shares': 0,
        'unavailable': ['shares'],
        'updatedAt': '2026-12-01T08:00:00.000Z',
      },
    });
    expect(withStats.stats?.totals.views, 50);
    expect(withStats.stats?.unavailable, {PostStatsMetric.shares});
    final without = PostPlatformResult.fromJson(const {
      'postId': 'post-1',
      'platform': 'TIKTOK',
      'status': 'PUBLISHED',
    });
    expect(without.stats, isNull);
  });

  test('the client asks the two routes with the chosen range', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final client = PostDeeApiClient(
        baseUrl: 'http://${server.address.address}:${server.port}',
        authHeaders: PostDeeApiAuthHeaders(
          authTokenProvider: () async => null,
          mockUserId: 'stats-test-user',
          mockSubscriptionPlan: 'PRO',
        ),
      );
      final requests = <Uri>[];
      server.listen((request) async {
        requests.add(request.uri);
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(request.uri.path == '/post-stats/summary'
              ? _summaryJson
              : {'status': 'ok', 'available': true, 'range': '30d', 'posts': []}));
        await request.response.close();
      });
      final summary = await client.loadPostStatsSummary();
      final posts = await client.loadPostStatsPosts(PostStatsRange.thirtyDays);
      expect(summary.totals.views, 12400);
      expect(posts.posts, isEmpty);
      expect(requests.map((uri) => uri.path),
          ['/post-stats/summary', '/post-stats/posts']);
      expect(requests.map((uri) => uri.queryParameters['range']), ['7d', '30d']);
      // Every account set together: no accountSet in the query.
      expect(requests.every((uri) => !uri.queryParameters.containsKey('accountSet')),
          isTrue);

      requests.clear();
      await client.loadPostStatsSummary(PostStatsRange.sevenDays, 2);
      await client.loadPostStatsPosts(PostStatsRange.thirtyDays, 3);
      expect(requests.map((uri) => uri.queryParameters['accountSet']), ['2', '3']);
      expect(requests.map((uri) => uri.queryParameters['range']), ['7d', '30d']);

      // 90 days (2026-12-02).
      requests.clear();
      await client.loadPostStatsSummary(PostStatsRange.ninetyDays);
      await client.loadPostStatsPosts(PostStatsRange.ninetyDays, 2);
      expect(requests.map((uri) => uri.queryParameters['range']), ['90d', '90d']);
    } finally {
      await server.close(force: true);
    }
  });

  test('reads the account set of the answers and of each post', () {
    final summary = PostStatsSummaryResult.fromJson({..._summaryJson, 'accountSet': 2});
    expect(summary.accountSet, 2);
    expect(PostStatsSummaryResult.fromJson(_summaryJson).accountSet, isNull);
    final posts = PostStatsPostsResult.fromJson({
      'status': 'ok',
      'available': true,
      'range': '7d',
      'accountSet': 3,
      'posts': [
        {'postId': 'with-set', 'captionPreview': '', 'accountSet': 3},
        {'postId': 'without-set', 'captionPreview': ''},
        {'postId': 'bad-set', 'captionPreview': '', 'accountSet': 0},
      ],
    });
    expect(posts.accountSet, 3);
    expect(posts.posts.map((post) => post.accountSet), [3, null, null]);
  });
}
