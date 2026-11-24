import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/post_schedule_policy.dart';

// Package rules 2026-11-24: Business has no monthly post limit, and each
// platform caps posts per connected account in any rolling 24 hours.

Map<String, Object?> _status(Map<String, Object?> extra) => {
      'userId': 'rules-owner',
      'plan': 'BUSINESS',
      'status': 'ACTIVE',
      'canSchedule': true,
      'canUseAiCaptions': true,
      'canUseAnalytics': false,
      ...extra,
    };

const _tiktokPosts = PlatformDailyLimitDetails(
    platform: 'TIKTOK', limit: 15, accountSet: 1);
const _tiktokDrafts = PlatformDailyLimitDetails(
    platform: 'TIKTOK', limit: 5, accountSet: 2, draft: true);

ApiException _refusal(PlatformDailyLimitDetails? details) => ApiException(
    'TikTok allows 15 posts per account in 24 hours',
    statusCode: 409,
    code: platformDailyLimitReachedCode,
    platformDailyLimit: details);

void main() {
  group('billing status', () {
    test('reads unlimited posts with null counts and the daily limits', () {
      final result = SubscriptionStatusResult.fromJson(_status({
        'unlimitedPosts': true,
        'monthlyPostLimit': null,
        'baseMonthlyPostLimit': null,
        'remainingPostsThisMonth': null,
        'availablePostUnits': null,
        'usedPostsThisMonth': 42,
        'monthlyAiCaptionLimit': 220,
        'platformDailyPostLimits': {
          'TIKTOK': 15,
          'YOUTUBE_SHORTS': 15,
          'INSTAGRAM_REELS': 50,
          'FACEBOOK_REELS': 30,
        },
        'platformDailyDraftLimits': {'TIKTOK': 5},
      }));
      expect(result.unlimitedPosts, isTrue);
      expect(result.monthlyPostLimit, isNull);
      expect(result.remainingPostsThisMonth, isNull);
      expect(result.availablePostUnits, isNull);
      expect(result.usedPostsThisMonth, 42);
      expect(result.monthlyAiCaptionLimit, 220);
      expect(result.platformDailyPostLimits, {
        'TIKTOK': 15,
        'YOUTUBE_SHORTS': 15,
        'INSTAGRAM_REELS': 50,
        'FACEBOOK_REELS': 30,
      });
      expect(result.platformDailyDraftLimits, {'TIKTOK': 5});
    });

    test('older servers mean a monthly limit and no daily limits', () {
      final result = SubscriptionStatusResult.fromJson(_status({
        'plan': 'PRO',
        'monthlyPostLimit': 250,
        'remainingPostsThisMonth': 200,
      }));
      expect(result.unlimitedPosts, isFalse);
      expect(result.platformDailyPostLimits, isNull);
      expect(result.platformDailyDraftLimits, isNull);
      expect(result.remainingPostsThisMonth, 200);
    });

    test('malformed flags and limits are ignored', () {
      final result = SubscriptionStatusResult.fromJson(_status({
        'unlimitedPosts': 'true',
        'platformDailyPostLimits': {
          'TIKTOK': '15',
          'YOUTUBE_SHORTS': 0,
          'INSTAGRAM_REELS': -3,
          'FACEBOOK_REELS': 30,
        },
        'platformDailyDraftLimits': ['TIKTOK'],
      }));
      expect(result.unlimitedPosts, isFalse);
      expect(result.platformDailyPostLimits, {'FACEBOOK_REELS': 30});
      expect(result.platformDailyDraftLimits, isNull);
    });
  });

  group('daily-limit preflight', () {
    // Answers each request with the next (status, body) and records bodies.
    Future<({Object? result, List<Map<String, Object?>> bodies})> preflight(
        List<PlatformDailyLimitCheckPost> posts,
        List<(int, Map<String, Object?>)> answers) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final bodies = <Map<String, Object?>>[];
      final paths = <String>[];
      var index = 0;
      final subscription = server.listen((request) async {
        paths.add('${request.method} ${request.uri.path}');
        bodies.add(jsonDecode(await utf8.decoder.bind(request).join())
            as Map<String, Object?>);
        final (status, body) = answers[index++];
        request.response
          ..statusCode = status
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(body));
        await request.response.close();
      });
      try {
        final client = PostDeeApiClient(
          baseUrl: 'http://${server.address.address}:${server.port}',
          authTokenProvider: () async => 'owner-token',
        );
        Object? result;
        try {
          result = await client.checkPlatformDailyLimits(posts);
        } on ApiException catch (error) {
          result = error;
        }
        expect(paths.toSet(), {'POST /posts/daily-limit-check'});
        return (result: result, bodies: bodies);
      } finally {
        await subscription.cancel();
        await server.close(force: true);
      }
    }

    final scheduled = DateTime.utc(2026, 11, 25, 9);
    final posts = [
      PlatformDailyLimitCheckPost(
          platforms: const ['TIKTOK'],
          scheduledAt: scheduled,
          accountSet: 2,
          tikTokInboxDraft: true),
      const PlatformDailyLimitCheckPost(platforms: ['INSTAGRAM_REELS']),
    ];

    test('sends every post and passes on ok', () async {
      final run = await preflight(posts, [(200, {'status': 'ok'})]);
      expect(run.result, isTrue);
      expect(run.bodies.single, {
        'posts': [
          {
            'platforms': ['TIKTOK'],
            'scheduledAt': '2026-11-25T09:00:00.000Z',
            'accountSet': 2,
            'platformSettings': {
              'TIKTOK': {'publishMode': 'INBOX_DRAFT'},
            },
          },
          {
            'platforms': ['INSTAGRAM_REELS'],
          },
        ],
      });
    });

    test('a refusal is thrown with its details', () async {
      final run = await preflight(posts, [
        (409, {
          'status': 'error',
          'code': 'PLATFORM_DAILY_LIMIT_REACHED',
          'message': 'TikTok allows 5 drafts per account in 24 hours',
          'platform': 'TIKTOK',
          'limit': 5,
          'accountSet': 2,
          'draft': true,
        }),
      ]);
      final error = run.result as ApiException;
      expect(error.code, platformDailyLimitReachedCode);
      expect(error.platformDailyLimit!.draft, isTrue);
      expect(error.platformDailyLimit!.limit, 5);
    });

    for (final (status, code) in [
      (404, null),
      (405, null),
      (400, 'INVALID_DAILY_LIMIT_CHECK'),
    ]) {
      test('an older or unreadable check ($status) does not block posting',
          () async {
        final run = await preflight(posts, [
          (status, {
            'status': 'error',
            'message': 'Not available',
            if (code != null) 'code': code,
          }),
        ]);
        expect(run.result, isFalse);
      });
    }

    test('other errors are passed on', () async {
      final run = await preflight(posts, [
        (503, {
          'status': 'error',
          'code': 'PLATFORM_TARGET_LOOKUP_FAILED',
          'message': 'Connected accounts could not be checked.',
        }),
      ]);
      expect((run.result as ApiException).statusCode, 503);
    });

    test('more than 50 posts are checked in chunks that must all pass',
        () async {
      final many = [
        for (var i = 0; i < 51; i++)
          const PlatformDailyLimitCheckPost(platforms: ['YOUTUBE_SHORTS']),
      ];
      final passed = await preflight(
          many, [(200, {'status': 'ok'}), (200, {'status': 'ok'})]);
      expect(passed.result, isTrue);
      expect(passed.bodies.map((body) => (body['posts'] as List).length),
          [50, 1]);
      final refused = await preflight(many, [
        (200, {'status': 'ok'}),
        (409, {
          'status': 'error',
          'code': 'PLATFORM_DAILY_LIMIT_REACHED',
          'message': 'YouTube daily limit',
          'platform': 'YOUTUBE_SHORTS',
          'limit': 15,
        }),
      ]);
      expect((refused.result as ApiException).code,
          platformDailyLimitReachedCode);
    });

    test('a post request maps to the same check', () {
      final post = PlatformDailyLimitCheckPost.fromCreatePostRequest(
          CreatePostRequest(
        clientRequestId: 'request-1',
        caption: 'Caption',
        videoS3Key: 'uploads/clip.mp4',
        platforms: const ['TIKTOK', 'FACEBOOK_REELS'],
        platformSettings: const {
          'TIKTOK': {'publishMode': 'INBOX_DRAFT', 'title': 'x'},
        },
        scheduledAt: scheduled,
        accountSet: 3,
      ));
      expect(post.platforms, ['TIKTOK', 'FACEBOOK_REELS']);
      expect(post.scheduledAt, scheduled);
      expect(post.accountSet, 3);
      expect(post.tikTokInboxDraft, isTrue);
    });
  });

  group('PLATFORM_DAILY_LIMIT_REACHED', () {
    Future<ApiException> refusal(Map<String, Object?> body) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final serverTask = () async {
        final request = await server.first;
        await utf8.decoder.bind(request).join();
        request.response
          ..statusCode = HttpStatus.conflict
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(body));
        await request.response.close();
      }();
      try {
        final client = PostDeeApiClient(
          baseUrl: 'http://${server.address.address}:${server.port}',
          authTokenProvider: () async => 'owner-token',
        );
        try {
          await client.loadCurrentSubscription();
        } on ApiException catch (error) {
          await serverTask;
          return error;
        }
        fail('Expected an ApiException');
      } finally {
        await server.close(force: true);
      }
    }

    test('the refusal body is read into the exception', () async {
      final error = await refusal({
        'status': 'error',
        'code': 'PLATFORM_DAILY_LIMIT_REACHED',
        'message': 'TikTok allows 5 drafts per account in 24 hours',
        'platform': 'TIKTOK',
        'limit': 5,
        'accountSet': 2,
        'draft': true,
      });
      expect(error.statusCode, 409);
      expect(error.code, platformDailyLimitReachedCode);
      final details = error.platformDailyLimit!;
      expect(details.platform, 'TIKTOK');
      expect(details.limit, 5);
      expect(details.accountSet, 2);
      expect(details.draft, isTrue);
    });

    test('a refusal without details still reads, and other codes carry none',
        () async {
      final bare = await refusal({
        'status': 'error',
        'code': 'PLATFORM_DAILY_LIMIT_REACHED',
        'message': 'Daily limit',
        'limit': 'many',
      });
      expect(bare.platformDailyLimit, isNotNull);
      expect(bare.platformDailyLimit!.platform, isNull);
      expect(bare.platformDailyLimit!.limit, isNull);
      expect(bare.platformDailyLimit!.draft, isFalse);
      final other = await refusal({
        'status': 'error',
        'code': 'SOCIAL_ACCOUNT_LOCKED',
        'message': 'Locked',
        'platform': 'TIKTOK',
        'limit': 15,
      });
      expect(other.platformDailyLimit, isNull);
    });

    test('Thai and English name the platform and its limit', () {
      expect(apiErrorMessage(_refusal(_tiktokPosts), languageCode: 'th'),
          'TikTok โพสต์ได้วันละไม่เกิน 15 โพสต์ต่อบัญชี ตามที่ TikTok กำหนด ลองเลือกเวลาอื่น');
      expect(apiErrorMessage(_refusal(_tiktokPosts), languageCode: 'en'),
          'TikTok allows up to 15 posts per account each day. Choose another time.');
      expect(apiErrorMessage(_refusal(_tiktokDrafts), languageCode: 'th'),
          'TikTok รับร่างได้วันละไม่เกิน 5 คลิปต่อบัญชี ตามที่ TikTok กำหนด ลองเลือกเวลาอื่น');
      expect(apiErrorMessage(_refusal(_tiktokDrafts), languageCode: 'en'),
          'TikTok accepts up to 5 drafts per account each day. Choose another time.');
      expect(
          apiErrorMessage(
              _refusal(const PlatformDailyLimitDetails(
                  platform: 'YOUTUBE_SHORTS', limit: 15)),
              languageCode: 'th'),
          'YouTube Shorts โพสต์ได้วันละไม่เกิน 15 โพสต์ต่อบัญชี ตามที่ YouTube กำหนด ลองเลือกเวลาอื่น');
      expect(
          apiErrorMessage(
              _refusal(const PlatformDailyLimitDetails(
                  platform: 'FACEBOOK_REELS', limit: 30)),
              languageCode: 'en'),
          'Facebook Reels allows up to 30 posts per account each day. Choose another time.');
    });

    test('a missing limit or platform falls back without inventing numbers',
        () {
      expect(
          apiErrorMessage(
              _refusal(const PlatformDailyLimitDetails(
                  platform: 'INSTAGRAM_REELS')),
              languageCode: 'th'),
          'Instagram Reels โพสต์ครบจำนวนต่อวันของบัญชีนี้แล้ว ตามที่ Instagram กำหนด ลองเลือกเวลาอื่น');
      expect(apiErrorMessage(_refusal(null), languageCode: 'en'),
          'A selected channel has reached its daily post limit. Choose another time.');
      expect(
          apiErrorMessage(
              _refusal(const PlatformDailyLimitDetails(
                  platform: 'SHOPEE_VIDEO', limit: 9)),
              languageCode: 'th'),
          'ช่องทางที่เลือกโพสต์ครบจำนวนต่อวันแล้ว ลองเลือกเวลาอื่น');
    });

    test('Vietnamese and Filipino keep the platform and number', () {
      final vi = apiErrorMessage(_refusal(_tiktokPosts), languageCode: 'vi');
      final tl = apiErrorMessage(_refusal(_tiktokDrafts), languageCode: 'tl');
      expect(vi, contains('TikTok'));
      expect(vi, contains('15'));
      expect(vi, isNot(contains('allows')));
      expect(tl, contains('TikTok'));
      expect(tl, contains('5'));
      expect(tl, isNot(contains('accepts')));
    });

    test('a saved Thai message is shown again in the reader language', () {
      final thai = apiErrorMessage(_refusal(_tiktokPosts), languageCode: 'th');
      expect(localizeApiErrorMessage(thai, 'en'),
          'TikTok allows up to 15 posts per account each day. Choose another time.');
      expect(localizeApiErrorMessage(thai, 'vi'), isNot(thai));
      expect(localizeApiErrorMessage(thai, 'vi'), contains('15'));
      final english =
          apiErrorMessage(_refusal(_tiktokDrafts), languageCode: 'en');
      expect(localizeApiErrorMessage(english, 'th'),
          'TikTok รับร่างได้วันละไม่เกิน 5 คลิปต่อบัญชี ตามที่ TikTok กำหนด ลองเลือกเวลาอื่น');
    });

    test('create and reschedule refusals use the same message', () {
      for (final rescheduling in [false, true]) {
        expect(
            postScheduleApiErrorMessage(_refusal(_tiktokPosts),
                rescheduling: rescheduling),
            'TikTok โพสต์ได้วันละไม่เกิน 15 โพสต์ต่อบัญชี ตามที่ TikTok กำหนด ลองเลือกเวลาอื่น');
        expect(
            postScheduleApiErrorMessage(_refusal(_tiktokPosts),
                rescheduling: rescheduling, languageCode: 'en'),
            'TikTok allows up to 15 posts per account each day. Choose another time.');
      }
    });

    test('customer text never names a publishing or AI provider', () {
      for (final details in [_tiktokPosts, _tiktokDrafts, null]) {
        for (final language in ['th', 'en', 'vi', 'tl']) {
          final message =
              apiErrorMessage(_refusal(details), languageCode: language);
          for (final provider in ['PostProxy', 'PostPeer', 'Gemini']) {
            expect(message, isNot(contains(provider)));
          }
        }
      }
    });
  });
}
