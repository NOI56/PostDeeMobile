import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_schedule_plan.dart';

void main() {
  final noon = DateTime.utc(2026, 11, 15, 5);
  final evening = DateTime.utc(2026, 11, 15, 11, 30);

  List<SocialPlatform> order(List<PlatformSchedulePart> parts) =>
      parts.map((part) => part.platform).toList();

  group('ordering', () {
    test('puts post-now channels first, then the earliest time', () {
      final plan = PlatformSchedulePlan(times: {
        SocialPlatform.facebookReels: evening,
        SocialPlatform.instagramReels: null,
        SocialPlatform.tiktok: noon,
        SocialPlatform.youtubeShorts: null,
      });

      final parts = plan.pendingParts(const [
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
      ]);

      expect(order(parts), [
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.tiktok,
        SocialPlatform.facebookReels,
      ]);
      expect(parts[0].scheduledAt, isNull);
      expect(parts[2].scheduledAt, noon);
      expect(parts[3].scheduledAt, evening);
    });

    test('breaks ties between equal times by SocialPlatform.values order', () {
      final plan = PlatformSchedulePlan(times: {
        SocialPlatform.facebookReels: noon,
        SocialPlatform.instagramReels: noon,
        SocialPlatform.youtubeShorts: noon,
        SocialPlatform.tiktok: noon,
      });
      const shuffled = [
        SocialPlatform.facebookReels,
        SocialPlatform.tiktok,
        SocialPlatform.instagramReels,
        SocialPlatform.youtubeShorts,
      ];

      expect(order(plan.pendingParts(shuffled)), [
        SocialPlatform.tiktok,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
        SocialPlatform.facebookReels,
      ]);
      expect(order(plan.pendingParts(shuffled.reversed)),
          order(plan.pendingParts(shuffled)));
    });

    test('compares instants, not the time zone a time was given in', () {
      final plan = PlatformSchedulePlan(times: {
        SocialPlatform.tiktok: evening.toLocal(),
        SocialPlatform.youtubeShorts: noon,
      });

      expect(
          order(plan.pendingParts(
              const [SocialPlatform.tiktok, SocialPlatform.youtubeShorts])),
          [SocialPlatform.youtubeShorts, SocialPlatform.tiktok]);
    });

    test('lists each selected channel once', () {
      final plan = PlatformSchedulePlan(times: {SocialPlatform.tiktok: noon});

      expect(
          order(plan.allParts(const [
            SocialPlatform.tiktok,
            SocialPlatform.tiktok,
          ])),
          [SocialPlatform.tiktok]);
    });

    test('treats a selected channel without a stored time as post now', () {
      final plan = PlatformSchedulePlan(times: {SocialPlatform.tiktok: noon});

      final parts = plan.pendingParts(
          const [SocialPlatform.tiktok, SocialPlatform.facebookReels]);

      expect(
          order(parts), [SocialPlatform.facebookReels, SocialPlatform.tiktok]);
      expect(parts.first.scheduledAt, isNull);
    });
  });

  group('accepted channels', () {
    final plan = PlatformSchedulePlan(
      times: {
        SocialPlatform.tiktok: null,
        SocialPlatform.youtubeShorts: evening,
        SocialPlatform.instagramReels: noon,
      },
      acceptedPostIds: const {SocialPlatform.tiktok: 'post_tiktok'},
      submissionStarted: true,
    );
    const selected = [
      SocialPlatform.tiktok,
      SocialPlatform.youtubeShorts,
      SocialPlatform.instagramReels,
    ];

    test('are left out of pending parts', () {
      expect(order(plan.pendingParts(selected)),
          [SocialPlatform.instagramReels, SocialPlatform.youtubeShorts]);
    });

    test('are kept in all parts with the same ordering', () {
      expect(order(plan.allParts(selected)), [
        SocialPlatform.tiktok,
        SocialPlatform.instagramReels,
        SocialPlatform.youtubeShorts,
      ]);
    });

    test('are reported by hasAccepted and isAccepted', () {
      expect(plan.hasAccepted, isTrue);
      expect(plan.isAccepted(SocialPlatform.tiktok), isTrue);
      expect(plan.isAccepted(SocialPlatform.youtubeShorts), isFalse);
      expect(const PlatformSchedulePlan().hasAccepted, isFalse);
    });

    test('withAccepted records the accepted post id', () {
      final next =
          plan.withAccepted(SocialPlatform.instagramReels, 'post_instagram');

      expect(next.acceptedPostIds, {
        SocialPlatform.tiktok: 'post_tiktok',
        SocialPlatform.instagramReels: 'post_instagram',
      });
      expect(
          order(next.pendingParts(selected)), [SocialPlatform.youtubeShorts]);
      expect(next.submissionStarted, isTrue);
      expect(next.times, plan.times);
      // The original value is not changed.
      expect(plan.isAccepted(SocialPlatform.instagramReels), isFalse);
    });

    test('withAccepted refuses an empty post id', () {
      expect(() => plan.withAccepted(SocialPlatform.youtubeShorts, ''),
          throwsArgumentError);
    });
  });

  test('markStarted sets only the started flag', () {
    final plan = PlatformSchedulePlan(times: {SocialPlatform.tiktok: noon});

    final started = plan.markStarted();

    expect(started.submissionStarted, isTrue);
    expect(started.times, plan.times);
    expect(started.acceptedPostIds, isEmpty);
    expect(plan.submissionStarted, isFalse);
  });

  test('timeFor returns the stored UTC time or null', () {
    final plan = PlatformSchedulePlan(times: {
      SocialPlatform.tiktok: noon.toLocal(),
      SocialPlatform.youtubeShorts: null,
    });

    expect(plan.timeFor(SocialPlatform.tiktok), noon);
    expect(plan.timeFor(SocialPlatform.tiktok)!.isUtc, isTrue);
    expect(plan.timeFor(SocialPlatform.youtubeShorts), isNull);
    expect(plan.timeFor(SocialPlatform.facebookReels), isNull);
  });

  group('withTime', () {
    test('converts a local time to UTC', () {
      final local = DateTime(2026, 11, 15, 18, 30);

      final plan =
          const PlatformSchedulePlan().withTime(SocialPlatform.tiktok, local);

      final stored = plan.timeFor(SocialPlatform.tiktok)!;
      expect(stored.isUtc, isTrue);
      expect(stored, local.toUtc());
      expect(stored.isAtSameMomentAs(local), isTrue);
    });

    test('null means post now and replaces an earlier time', () {
      final plan = PlatformSchedulePlan(times: {SocialPlatform.tiktok: noon})
          .withTime(SocialPlatform.tiktok, null);

      expect(plan.times.containsKey(SocialPlatform.tiktok), isTrue);
      expect(plan.timeFor(SocialPlatform.tiktok), isNull);
    });

    test('keeps accepted entries and the started flag', () {
      final plan = const PlatformSchedulePlan(
        acceptedPostIds: {SocialPlatform.tiktok: 'post_1'},
        submissionStarted: true,
      ).withTime(SocialPlatform.youtubeShorts, evening);

      expect(plan.acceptedPostIds, {SocialPlatform.tiktok: 'post_1'});
      expect(plan.submissionStarted, isTrue);
    });
  });

  group('normalizedFor', () {
    test('seeds new channels with the fallback and drops unselected ones', () {
      final plan = PlatformSchedulePlan(times: {
        SocialPlatform.tiktok: noon,
        SocialPlatform.facebookReels: evening,
      });
      final fallback = DateTime(2026, 11, 16, 9);

      final normalized = plan.normalizedFor(
        const [SocialPlatform.tiktok, SocialPlatform.youtubeShorts],
        fallback: fallback,
      );

      expect(normalized.times, {
        SocialPlatform.tiktok: noon,
        SocialPlatform.youtubeShorts: fallback.toUtc(),
      });
      expect(normalized.timeFor(SocialPlatform.youtubeShorts)!.isUtc, isTrue);
    });

    test('seeds new channels with post now when there is no fallback', () {
      final normalized = const PlatformSchedulePlan()
          .normalizedFor(const [SocialPlatform.instagramReels]);

      expect(normalized.times, {SocialPlatform.instagramReels: null});
    });

    test('keeps a channel stored as post now instead of seeding it', () {
      final normalized =
          const PlatformSchedulePlan(times: {SocialPlatform.tiktok: null})
              .normalizedFor(const [SocialPlatform.tiktok], fallback: evening);

      expect(normalized.times, {SocialPlatform.tiktok: null});
    });

    test('keeps accepted entries and the started flag', () {
      final plan = PlatformSchedulePlan(
        times: {SocialPlatform.tiktok: noon},
        acceptedPostIds: const {SocialPlatform.facebookReels: 'post_fb'},
        submissionStarted: true,
      );

      final normalized =
          plan.normalizedFor(const [SocialPlatform.tiktok], fallback: evening);

      expect(normalized.acceptedPostIds,
          {SocialPlatform.facebookReels: 'post_fb'});
      expect(normalized.submissionStarted, isTrue);
      expect(normalized.times, {SocialPlatform.tiktok: noon});
    });

    test('is stable when applied twice', () {
      final plan = PlatformSchedulePlan(times: {SocialPlatform.tiktok: noon});
      const selected = [SocialPlatform.tiktok, SocialPlatform.youtubeShorts];

      final once = plan.normalizedFor(selected, fallback: evening);

      expect(once.normalizedFor(selected, fallback: noon), once);
    });
  });

  test('forNewAttempt keeps only pending channels and clears progress', () {
    final plan = PlatformSchedulePlan(
      times: {
        SocialPlatform.tiktok: null,
        SocialPlatform.youtubeShorts: evening,
        SocialPlatform.instagramReels: noon,
        SocialPlatform.facebookReels: noon,
      },
      acceptedPostIds: const {SocialPlatform.tiktok: 'post_tiktok'},
      submissionStarted: true,
    );

    final fresh = plan.forNewAttempt(const [
      SocialPlatform.tiktok,
      SocialPlatform.youtubeShorts,
      SocialPlatform.instagramReels,
    ]);

    expect(fresh.times, {
      SocialPlatform.youtubeShorts: evening,
      SocialPlatform.instagramReels: noon,
    });
    expect(fresh.acceptedPostIds, isEmpty);
    expect(fresh.hasAccepted, isFalse);
    expect(fresh.submissionStarted, isFalse);
  });

  group('value equality', () {
    test('equal content is equal regardless of map order or time zone', () {
      final a = PlatformSchedulePlan(
        times: {
          SocialPlatform.tiktok: noon,
          SocialPlatform.youtubeShorts: null
        },
        acceptedPostIds: const {SocialPlatform.tiktok: 'post_1'},
        submissionStarted: true,
      );
      final b = PlatformSchedulePlan(
        times: {
          SocialPlatform.youtubeShorts: null,
          SocialPlatform.tiktok: noon.toLocal(),
        },
        acceptedPostIds: const {SocialPlatform.tiktok: 'post_1'},
        submissionStarted: true,
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('a different time, accepted id or flag is not equal', () {
      final base = PlatformSchedulePlan(times: {SocialPlatform.tiktok: noon});

      expect(base, isNot(base.withTime(SocialPlatform.tiktok, evening)));
      expect(base, isNot(base.withTime(SocialPlatform.tiktok, null)));
      expect(base, isNot(base.withAccepted(SocialPlatform.tiktok, 'post_1')));
      expect(base, isNot(base.markStarted()));
    });

    test('parts compare by value', () {
      expect(
          PlatformSchedulePart(
              platform: SocialPlatform.tiktok, scheduledAt: noon),
          PlatformSchedulePart(
              platform: SocialPlatform.tiktok, scheduledAt: noon));
      expect(
          PlatformSchedulePart(
                  platform: SocialPlatform.tiktok, scheduledAt: noon)
              .hashCode,
          PlatformSchedulePart(
                  platform: SocialPlatform.tiktok, scheduledAt: noon)
              .hashCode);
      expect(
          const PlatformSchedulePart(platform: SocialPlatform.tiktok),
          isNot(PlatformSchedulePart(
              platform: SocialPlatform.tiktok, scheduledAt: noon)));
    });
  });

  group('JSON', () {
    final plan = PlatformSchedulePlan(
      times: {
        SocialPlatform.tiktok: null,
        SocialPlatform.facebookReels: noon,
      },
      acceptedPostIds: const {SocialPlatform.tiktok: 'post_tiktok'},
      submissionStarted: true,
    );

    test('writes channel api values and UTC ISO times', () {
      expect(plan.toJson(), {
        'times': {'TIKTOK': null, 'FACEBOOK_REELS': '2026-11-15T05:00:00.000Z'},
        'accepted': {'TIKTOK': 'post_tiktok'},
        'started': true,
      });
    });

    test('round trips through a JSON string', () {
      final decoded = jsonDecode(jsonEncode(plan.toJson()));

      expect(PlatformSchedulePlan.fromJson(decoded), plan);
      expect(
          PlatformSchedulePlan.fromJson(
              jsonDecode(jsonEncode(const PlatformSchedulePlan().toJson()))),
          const PlatformSchedulePlan());
    });

    test('keeps microseconds and reads times back as UTC', () {
      final precise = PlatformSchedulePlan(times: {
        SocialPlatform.tiktok: DateTime.utc(2026, 11, 15, 5, 0, 0, 1, 2)
      });

      final restored = PlatformSchedulePlan.fromJson(
          jsonDecode(jsonEncode(precise.toJson())))!;

      expect(restored, precise);
      expect(restored.timeFor(SocialPlatform.tiktok)!.isUtc, isTrue);
    });

    test('returns null when absent or not a map', () {
      for (final value in <Object?>[
        null,
        'plan',
        3,
        true,
        const ['TIKTOK']
      ]) {
        expect(PlatformSchedulePlan.fromJson(value), isNull, reason: '$value');
      }
    });

    test('skips unknown channels and malformed entries without throwing', () {
      final restored = PlatformSchedulePlan.fromJson({
        'times': {
          'TIKTOK': '2026-11-15T05:00:00.000Z',
          'YOUTUBE_SHORTS': null,
          'MYSPACE': '2026-11-15T05:00:00.000Z',
          'INSTAGRAM_REELS': 42,
          'FACEBOOK_REELS': 'not a time',
          'SHOPEE_VIDEO': const {'at': 'x'},
        },
        'accepted': {
          'TIKTOK': 'post_tiktok',
          'YOUTUBE_SHORTS': 7,
          'INSTAGRAM_REELS': '',
          'FACEBOOK_REELS': null,
          'MYSPACE': 'post_unknown',
        },
        'started': 'yes',
      });

      expect(restored, isNotNull);
      expect(restored!.times, {
        SocialPlatform.tiktok: noon,
        SocialPlatform.youtubeShorts: null,
      });
      expect(restored.acceptedPostIds, {SocialPlatform.tiktok: 'post_tiktok'});
      expect(restored.submissionStarted, isFalse);
    });

    test('treats a malformed section as empty', () {
      final restored = PlatformSchedulePlan.fromJson(<String, Object?>{
        'times': 'TIKTOK',
        'accepted': const ['post_1'],
        'started': true,
      });

      expect(restored, const PlatformSchedulePlan(submissionStarted: true));
      expect(PlatformSchedulePlan.fromJson(<String, Object?>{}),
          const PlatformSchedulePlan());
    });

    test('accepts maps with non-string keys by skipping those keys', () {
      final restored = PlatformSchedulePlan.fromJson(<Object?, Object?>{
        'times': <Object?, Object?>{1: null, 'TIKTOK': null},
        'accepted': <Object?, Object?>{null: 'post_x'},
      });

      expect(restored!.times, {SocialPlatform.tiktok: null});
      expect(restored.acceptedPostIds, isEmpty);
    });
  });

  group('separateScheduleRequestId', () {
    final base = 'submit_${List.filled(64, 'a').join()}';
    final allowed = RegExp(r'^[A-Za-z0-9._:-]{1,128}$');

    test('appends the channel api value to the draft request id', () {
      expect(separateScheduleRequestId(base, SocialPlatform.tiktok),
          '$base:TIKTOK');
      expect(separateScheduleRequestId(base, SocialPlatform.facebookReels),
          '$base:FACEBOOK_REELS');
    });

    test('gives every channel its own id', () {
      final ids = SocialPlatform.values
          .map((platform) => separateScheduleRequestId(base, platform))
          .toSet();

      expect(ids, hasLength(SocialPlatform.values.length));
    });

    test('stays within the server request id rules for every channel', () {
      final longest = SocialPlatform.values
          .reduce((a, b) => a.apiValue.length >= b.apiValue.length ? a : b);
      expect(base, hasLength(71));

      for (final platform in SocialPlatform.values) {
        final id = separateScheduleRequestId(base, platform);
        expect(id.length, lessThanOrEqualTo(128), reason: platform.apiValue);
        expect(allowed.hasMatch(id), isTrue, reason: id);
      }
      expect(separateScheduleRequestId(base, longest).length,
          lessThanOrEqualTo(128));
    });
  });
}
