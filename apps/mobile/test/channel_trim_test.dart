import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';

PlatformVideoDurationRule _rule(SocialPlatform platform) =>
    platformVideoDurationRule(platform)!;

void main() {
  group('automatic range', () {
    test('keeps the start of the clip under each limit', () {
      final facebook = automaticChannelTrimRange(
          sourceDurationSeconds: 252,
          rule: _rule(SocialPlatform.facebookReels));
      expect(facebook.startSeconds, 0);
      expect(facebook.endSeconds, 89.5);

      final shorts = automaticChannelTrimRange(
          sourceDurationSeconds: 252,
          rule: _rule(SocialPlatform.youtubeShorts));
      expect(shorts.endSeconds, 179.5);
      expect(
          validateChannelTrimRange(shorts,
              sourceDurationSeconds: 252,
              rule: _rule(SocialPlatform.youtubeShorts)),
          isNull);
    });

    test('a TikTok Direct Post account limit lowers the automatic end', () {
      final rule = platformVideoDurationRule(SocialPlatform.tiktok,
          tikTokMaxDurationSeconds: 60)!;
      expect(
          automaticChannelTrimRange(sourceDurationSeconds: 75, rule: rule)
              .endSeconds,
          59.5);
    });
  });

  group('needs trim', () {
    test('only when the clip is longer than the maximum', () {
      final facebook = _rule(SocialPlatform.facebookReels);
      expect(
          channelNeedsTrim(sourceDurationSeconds: 90, rule: facebook), isFalse);
      expect(channelNeedsTrim(sourceDurationSeconds: 90.01, rule: facebook),
          isTrue);
      expect(channelNeedsTrim(sourceDurationSeconds: null, rule: facebook),
          isFalse);
      expect(
          channelNeedsTrim(sourceDurationSeconds: double.nan, rule: facebook),
          isFalse);
      expect(channelNeedsTrim(sourceDurationSeconds: 900, rule: null), isFalse);
    });
  });

  group('validation', () {
    final facebook = _rule(SocialPlatform.facebookReels);

    test('rejects ranges outside the clip, too short or too long', () {
      expect(
          validateChannelTrimRange(
              const ChannelTrimRange(startSeconds: 200, endSeconds: 260),
              sourceDurationSeconds: 252,
              rule: facebook),
          ChannelTrimProblem.outsideSource);
      expect(
          validateChannelTrimRange(
              const ChannelTrimRange(startSeconds: 10, endSeconds: 12),
              sourceDurationSeconds: 252,
              rule: facebook),
          ChannelTrimProblem.tooShort);
      expect(
          validateChannelTrimRange(
              const ChannelTrimRange(startSeconds: 10, endSeconds: 100),
              sourceDurationSeconds: 252,
              rule: facebook),
          ChannelTrimProblem.tooLong);
      expect(
          validateChannelTrimRange(
              const ChannelTrimRange(startSeconds: 10, endSeconds: 99.5),
              sourceDurationSeconds: 252,
              rule: facebook),
          isNull);
      expect(
          validateChannelTrimRange(
              const ChannelTrimRange(startSeconds: 20, endSeconds: 10),
              sourceDurationSeconds: 252,
              rule: facebook),
          ChannelTrimProblem.invalid);
    });

    test('channels without a minimum still need one second', () {
      expect(
          validateChannelTrimRange(
              const ChannelTrimRange(startSeconds: 0, endSeconds: 0.5),
              sourceDurationSeconds: 700,
              rule: _rule(SocialPlatform.tiktok)),
          ChannelTrimProblem.tooShort);
    });
  });

  group('cover time', () {
    const range = ChannelTrimRange(startSeconds: 30, endSeconds: 60);

    test('moves into the part timeline', () {
      final result = trimmedCoverFrameTime(45000, range);
      expect(result.timeMs, 15000);
      expect(result.wasOutside, isFalse);
    });

    test('is kept inside the part when the chosen frame was cut', () {
      expect(trimmedCoverFrameTime(1000, range), (timeMs: 0, wasOutside: true));
      expect(trimmedCoverFrameTime(90000, range),
          (timeMs: 29999, wasOutside: true));
      expect(trimmedCoverFrameTime(null, range),
          (timeMs: null, wasOutside: false));
    });
  });

  group('plan', () {
    const source = 252.0;
    PlatformVideoDurationRule? ruleFor(SocialPlatform platform) =>
        platformVideoDurationRule(platform);

    test('round-trips through JSON and ignores damaged entries', () {
      final plan = const ChannelTrimPlan(sourceDurationSeconds: source)
          .withRange(
              SocialPlatform.facebookReels,
              ChannelTrimRange.snapped(
                  startSeconds: 12.3456789, endSeconds: 100))
          .withRange(SocialPlatform.youtubeShorts,
              const ChannelTrimRange(startSeconds: 0, endSeconds: 179.5));
      final decoded = ChannelTrimPlan.fromJson(
          jsonDecode(jsonEncode(plan.toJson())) as Object?);
      expect(decoded, plan);

      final damaged = ChannelTrimPlan.fromJson({
        'source': source,
        'ranges': {
          'FACEBOOK_REELS': {'start': 'x', 'end': 10},
          'SNAPCHAT': {'start': 0, 'end': 10},
          'YOUTUBE_SHORTS': {'start': 0, 'end': 179.5},
        },
      })!;
      expect(damaged.ranges.keys, [SocialPlatform.youtubeShorts]);
      expect(ChannelTrimPlan.fromJson('nope'), isNull);
    });

    test('drops every range when the clip changed', () {
      final plan = const ChannelTrimPlan(sourceDurationSeconds: source)
          .withRange(SocialPlatform.facebookReels,
              const ChannelTrimRange(startSeconds: 0, endSeconds: 89.5));
      final normalized =
          plan.normalizedFor(sourceDurationSeconds: 120, ruleFor: ruleFor);
      expect(normalized.isEmpty, isTrue);
      expect(normalized.sourceDurationSeconds, 120);
    });

    test('drops ranges for channels that now fit or became invalid', () {
      final plan = const ChannelTrimPlan(sourceDurationSeconds: source)
          .withRange(SocialPlatform.instagramReels,
              const ChannelTrimRange(startSeconds: 0, endSeconds: 60))
          .withRange(SocialPlatform.facebookReels,
              const ChannelTrimRange(startSeconds: 0, endSeconds: 120))
          .withRange(SocialPlatform.youtubeShorts,
              const ChannelTrimRange(startSeconds: 10, endSeconds: 100));
      final normalized =
          plan.normalizedFor(sourceDurationSeconds: source, ruleFor: ruleFor);
      expect(normalized.ranges.keys, [SocialPlatform.youtubeShorts]);
    });

    test('groups equal ranges so they share one cut file', () {
      const shared = ChannelTrimRange(startSeconds: 0, endSeconds: 89.5);
      final plan = const ChannelTrimPlan(sourceDurationSeconds: source)
          .withRange(SocialPlatform.facebookReels, shared)
          .withRange(SocialPlatform.youtubeShorts, shared)
          .withRange(SocialPlatform.tiktok,
              const ChannelTrimRange(startSeconds: 5, endSeconds: 60));
      final groups = plan.groupsFor({
        SocialPlatform.facebookReels,
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
      });
      expect(groups, hasLength(1));
      expect(groups.single.range, shared);
      expect(groups.single.platforms,
          {SocialPlatform.youtubeShorts, SocialPlatform.facebookReels});
    });
  });
}
