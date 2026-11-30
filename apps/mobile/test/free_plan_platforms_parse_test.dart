import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/plan_change_reconnect.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_presets.dart';

// Free plan on its own posting service (2026-12-01): the API adds
// `planLocked` and `reconnectReason` to connection entries,
// `freePlanPlatforms` to the billing status and the
// `403 PLAN_PLATFORM_NOT_INCLUDED` answer, all only while the switch is on.
// Without them everything reads exactly as before.

Map<String, Object?> _billing([Map<String, Object?> extra = const {}]) => {
      'userId': 'member-1',
      'plan': 'BASIC',
      'status': 'INACTIVE',
      'canSchedule': false,
      'canUseAiCaptions': false,
      'canUseAnalytics': false,
      ...extra,
    };

void main() {
  group('connection entries', () {
    test('without the new fields nothing is locked and no reason is read', () {
      final status = SocialConnectionResult.fromJson(const {
        'platform': 'INSTAGRAM_REELS',
        'connected': true,
        'reconnectRequired': true,
      });
      expect(status.planLocked, isFalse);
      expect(status.reconnectReason, isNull);
      expect(status.needsReconnect, isTrue);
      expect(status.needsPlanChangeReconnect, isFalse);
    });

    test('planLocked locks only on exactly true and blocks posting', () {
      final locked = SocialConnectionResult.fromJson(const {
        'platform': 'INSTAGRAM_REELS',
        'connected': true,
        'planLocked': true,
      });
      expect(locked.planLocked, isTrue);
      expect(locked.usable, isFalse);
      final notLocked = SocialConnectionResult.fromJson(const {
        'platform': 'INSTAGRAM_REELS',
        'connected': true,
        'planLocked': 'true',
      });
      expect(notLocked.planLocked, isFalse);
      expect(notLocked.usable, isTrue);
    });

    test('reads plan_changed and ignores malformed reasons', () {
      final changed = SocialConnectionResult.fromJson(const {
        'platform': 'TIKTOK',
        'connected': true,
        'reconnectRequired': true,
        'reconnectReason': 'plan_changed',
      });
      expect(changed.reconnectReason, socialReconnectReasonPlanChanged);
      expect(changed.needsPlanChangeReconnect, isTrue);
      for (final raw in <Object?>['Plan Changed', 42, '', '<b>x</b>']) {
        final status = SocialConnectionResult.fromJson({
          'platform': 'TIKTOK',
          'connected': true,
          'reconnectRequired': true,
          'reconnectReason': raw,
        });
        expect(status.reconnectReason, isNull, reason: '$raw');
      }
      // A reason without reconnectRequired asks for nothing.
      final stale = SocialConnectionResult.fromJson(const {
        'platform': 'TIKTOK',
        'connected': true,
        'reconnectReason': 'plan_changed',
      });
      expect(stale.needsPlanChangeReconnect, isFalse);
    });

    test('a plan-changed account in any account set is found', () {
      const changed = SocialConnectionResult(
          platform: 'TIKTOK',
          connected: true,
          reconnectRequired: true,
          reconnectReason: 'plan_changed');
      const plain = SocialConnectionResult(platform: 'TIKTOK', connected: true);
      expect(socialConnectionsNeedPlanChangeReconnect(const [plain]), isFalse);
      expect(socialConnectionsNeedPlanChangeReconnect(const [changed]), isTrue);
      final sets = SocialConnectionList(
        const [plain],
        multiAccountEnabled: true,
        accountSetLimit: 2,
        accountSets: const [
          SocialAccountSet(setNumber: 1, primary: true, connections: [plain]),
          SocialAccountSet(setNumber: 2, connections: [changed]),
        ],
      );
      expect(socialConnectionsNeedPlanChangeReconnect(sets), isTrue);
    });
  });

  group('billing status', () {
    test('freePlanPlatforms is null when the API does not send it', () {
      final status = SubscriptionStatusResult.fromJson(_billing());
      expect(status.freePlanPlatforms, isNull);
      expect(planChangeMayNeedReconnect(status, status), isFalse);
      expect(freePlanPlatformsList(status, (value) => value), isNull);
    });

    test('freePlanPlatforms keeps known platforms in order once', () {
      final status = SubscriptionStatusResult.fromJson(_billing({
        'freePlanPlatforms': [
          'TIKTOK',
          'YOUTUBE_SHORTS',
          'TIKTOK',
          'MYSPACE',
          7,
        ],
      }));
      expect(status.freePlanPlatforms, ['TIKTOK', 'YOUTUBE_SHORTS']);
      expect(planChangeMayNeedReconnect(null, status), isTrue);
      expect(
          freePlanPlatformsList(
              status,
              (value) => SocialPlatform.values
                  .firstWhere((platform) => platform.apiValue == value)
                  .label),
          'TikTok, YouTube Shorts');
    });

    test('a malformed freePlanPlatforms reads as absent', () {
      final status = SubscriptionStatusResult.fromJson(
          _billing({'freePlanPlatforms': 'TIKTOK'}));
      expect(status.freePlanPlatforms, isNull);
    });
  });

  group('PLAN_PLATFORM_NOT_INCLUDED', () {
    const error = ApiException('This platform needs a paid plan',
        statusCode: 403, code: planPlatformNotIncludedCode);

    test('names the paid plan in every interface language', () {
      expect(isPlanPlatformNotIncluded(error), isTrue);
      expect(apiErrorMessage(error, languageCode: 'th'),
          planPlatformNotIncludedMessage);
      expect(apiErrorMessage(error, languageCode: 'en'),
          planPlatformNotIncludedEnglishMessage);
      for (final code in ['vi', 'tl', 'ja']) {
        final text = apiErrorMessage(error, languageCode: code);
        expect(text, isNot(planPlatformNotIncludedEnglishMessage),
            reason: code);
        expect(text, isNot(contains('PostPeer')));
        expect(text, isNot(contains('PostProxy')));
      }
      // A message saved in Thai shows in the current language.
      expect(localizeApiErrorMessage(planPlatformNotIncludedMessage, 'en'),
          planPlatformNotIncludedEnglishMessage);
    });

    test('other refusals are not taken for it', () {
      expect(
          isPlanPlatformNotIncluded(
              const ApiException('x', statusCode: 403, code: 'FORBIDDEN')),
          isFalse);
      expect(isPlanPlatformNotIncluded(StateError('x')), isFalse);
    });
  });

  group('channel presets', () {
    const preset = ChannelPresetResult(id: 'p1', name: 'All', channels: [
      ChannelPresetChannel(platform: 'TIKTOK', settings: {}),
      ChannelPresetChannel(platform: 'INSTAGRAM_REELS', settings: {}),
    ]);
    const current = ChannelPresetAccountSet(accounts: {
      SocialPlatform.tiktok: null,
      SocialPlatform.instagramReels: null,
    });

    test('skips a locked channel with its own reason', () {
      final plan = planChannelPreset(preset,
          current: current,
          planLocked: const {SocialPlatform.instagramReels},
          videoTooLong: (_, __) => false);
      expect(plan.platforms, [SocialPlatform.tiktok]);
      expect(plan.skipped,
          {SocialPlatform.instagramReels: ChannelPresetSkipReason.planLocked});
    });

    test('nothing is skipped while no channel is locked', () {
      final plan = planChannelPreset(preset,
          current: current, videoTooLong: (_, __) => false);
      expect(plan.platforms,
          [SocialPlatform.tiktok, SocialPlatform.instagramReels]);
      expect(plan.skipped, isEmpty);
    });
  });
}
