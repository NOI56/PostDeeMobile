import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/captions/caption_tier_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _quotaJson({Object? captionTiers}) => {
      'plan': 'STARTER',
      'quota': {'limit': 50, 'usedThisMonth': 1, 'remainingThisMonth': 49, 'addonRemaining': 0,
        'availableGenerations': 49},
      if (captionTiers != null) 'captionTiers': captionTiers,
    };

Map<String, Object?> _resultJson([Map<String, Object?> extra = const {}]) => {
      'caption': 'แคปชั่น', 'captionOptions': <String>[], 'hooks': <String>[], 'hashtags': <String>[],
      'seoKeywords': <String>[], 'searchTitle': 'แคปชั่น',
      'source': {'videoS3Key': 'uploads/u/clip.mp4', 'mode': 'AUDIO_WITH_FRAMES', 'selectedFrameCount': 2},
      'quota': {'limit': 50, 'usedThisMonth': 3, 'remainingThisMonth': 47, 'requestedCredits': 4,
        'chargedCredits': 2},
      ...extra,
    };

void main() {
  group('caption tiers in the API client', () {
    test('advertises generation pricing only for a complete supported server quote', () {
      final json = _quotaJson(captionTiers: [
        {'id': 'standard', 'creditsPerGeneration': 1, 'enabled': true},
        {'id': 'smart', 'creditsPerGeneration': 2, 'enabled': true},
      ])..['captionPricingModel'] = 'per_generation';
      final quota = CaptionQuotaResult.fromJson(json);
      expect(quota.perGenerationPricing, isTrue);
      expect(quota.smartTierEnabled, isTrue);
      expect(captionCreditsPerGeneration(captionTierStandard), 1);
      expect(captionCreditsPerGeneration(captionTierSmart), 2);
      expect(CaptionQuotaResult.fromJson(_quotaJson()).perGenerationPricing, isFalse);
      for (final model in [null, 'per_channel', 'unknown']) {
        expect(CaptionQuotaResult.fromJson({...json, 'captionPricingModel': model})
            .perGenerationPricing, isFalse);
      }
      final malformed = {...json, 'captionTiers': [
        {'id': 'standard', 'creditsPerGeneration': 4, 'enabled': true},
        {'id': 'smart', 'creditsPerGeneration': 2, 'enabled': true},
      ]};
      expect(CaptionQuotaResult.fromJson(malformed).perGenerationPricing, isFalse);
    });

    test('generation pricing requests confirm exactly one current tier price', () {
      const request = GenerateRealClipCaptionRequest(
        videoS3Key: 'uploads/u/clip.mp4',
        platforms: ['TIKTOK', 'FACEBOOK_REELS'],
        expectedCredits: 2,
        captionTier: captionTierSmart,
        pricingModel: captionPricingPerGeneration,
      );
      expect(request.toJson(), containsPair('pricingModel', 'per_generation'));
      expect(request.toJson(), containsPair('expectedCredits', 2));
      expect(const GenerateRealClipCaptionRequest(videoS3Key: 'uploads/u/clip.mp4')
          .toJson().containsKey('pricingModel'), isFalse);
    });

    test('Smart is enabled only when the server advertises it with the 2-credit price', () {
      expect(CaptionQuotaResult.fromJson(_quotaJson()).smartTierEnabled, isFalse);
      expect(CaptionQuotaResult.fromJson(_quotaJson(captionTiers: [
        {'id': 'standard', 'creditsPerChannel': 1, 'enabled': true},
        {'id': 'smart', 'creditsPerChannel': 2, 'enabled': true},
      ])).smartTierEnabled, isTrue);
      for (final tiers in [
        [{'id': 'smart', 'creditsPerChannel': 2, 'enabled': false}],
        [{'id': 'smart', 'creditsPerChannel': 3, 'enabled': true}],
        'smart',
        [null, 4],
      ]) {
        expect(CaptionQuotaResult.fromJson(_quotaJson(captionTiers: tiers)).smartTierEnabled, isFalse,
            reason: '$tiers');
      }
    });

    test('Standard requests keep the original payload; Smart sends its tier', () {
      const standard = GenerateRealClipCaptionRequest(videoS3Key: 'uploads/u/clip.mp4', expectedCredits: 1,
          clientTimeout: Duration(seconds: 20));
      expect(standard.toJson().containsKey('captionTier'), isFalse);
      expect(standard.toJson().containsKey('clientTimeout'), isFalse);
      const smart = GenerateRealClipCaptionRequest(videoS3Key: 'uploads/u/clip.mp4', expectedCredits: 2,
          captionTier: captionTierSmart);
      expect(smart.toJson(), containsPair('captionTier', 'smart'));
      expect(smart.toJson(), containsPair('expectedCredits', 2));
      expect(captionCreditsPerGeneration(captionTierStandard), 1);
      expect(captionCreditsPerGeneration(captionTierSmart), 2);
    });

    test('tells the server how long the app still waits, so it stops first', () {
      const waiting = GenerateRealClipCaptionRequest(videoS3Key: 'uploads/u/clip.mp4',
          clientTimeout: Duration(milliseconds: 12345));
      expect(waiting.toJson(), containsPair('clientTimeoutMs', 12345));
      for (final timeout in [null, Duration.zero, const Duration(milliseconds: -5)]) {
        expect(GenerateRealClipCaptionRequest(videoS3Key: 'uploads/u/clip.mp4', clientTimeout: timeout)
            .toJson().containsKey('clientTimeoutMs'), isFalse, reason: '$timeout');
      }
    });

    test('reads the requested tier, who answered and the charged credits', () {
      final result = RealClipCaptionResult.fromJson(
          _resultJson({'captionTier': 'smart', 'answeredBy': 'backup'}));
      expect(result.captionTier, 'smart');
      expect(result.answeredBy, 'backup');
      expect(result.smartAnsweredByBackup, isTrue);
      expect(result.quota.requestedCredits, 4);
      expect(result.quota.chargedCredits, 2);
    });

    test('older responses without the new fields still parse', () {
      final json = _resultJson();
      (json['quota'] as Map).remove('requestedCredits');
      (json['quota'] as Map).remove('chargedCredits');
      final result = RealClipCaptionResult.fromJson(json);
      expect(result.captionTier, isNull);
      expect(result.answeredBy, isNull);
      expect(result.smartAnsweredByBackup, isFalse);
      expect(result.quota.chargedCredits, isNull);
    });
  });

  group('caption tier store', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      final sessions = PostDeeAuthSessionStore.instance;
      final previous = sessions.session;
      sessions.signIn(AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
      addTearDown(() => previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    });

    test('first use is Standard and a saved Smart choice is remembered per account', () async {
      const store = SharedPreferencesCaptionTierStore();
      expect(await store.load('owner-a'), captionTierStandard);
      await store.save('owner-a', captionTierSmart);
      expect(await store.load('owner-a'), captionTierSmart);
      await store.save('owner-a', captionTierStandard);
      expect(await store.load('owner-a'), captionTierStandard);
    });

    test('an unknown stored value falls back to Standard', () async {
      SharedPreferences.setMockInitialValues({'postdee.caption_tier.v1.owner-a': 'turbo'});
      expect(await const SharedPreferencesCaptionTierStore().load('owner-a'), captionTierStandard);
    });

    test('another account cannot read or write this choice', () async {
      const store = SharedPreferencesCaptionTierStore();
      await expectLater(store.load('owner-b'), throwsA(isA<AuthSessionChangedException>()));
      await expectLater(store.save('owner-b', captionTierSmart), throwsA(isA<AuthSessionChangedException>()));
    });

    test('account deletion removes the stored choice', () async {
      const store = SharedPreferencesCaptionTierStore();
      await store.save('owner-a', captionTierSmart);
      await store.clearForDeletedAccount('owner-a');
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString('postdee.caption_tier.v1.owner-a'), isNull);
    });
  });
}
