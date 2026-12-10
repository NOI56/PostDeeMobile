import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/monitoring/postdee_ad_measurement.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/age_confirmation/age_confirmation_gate.dart';
import 'package:postdee_mobile/features/age_confirmation/age_confirmation_store.dart';
import 'package:postdee_mobile/features/billing/store_purchase_ad_measurement.dart';

import 'support/revenuecat_change_sdk_fake.dart';

/// Every call the measurement sends to the Android side, in order.
class _Channel {
  _Channel({this.startResult = true});

  Object? startResult;
  Object? startError;
  Object? trackError;
  final calls = <(String, Map<String, Object?>)>[];

  Future<Object?> invoke(String method, Map<String, Object?> arguments) async {
    calls.add((method, arguments));
    if (method == 'start') {
      if (startError != null) throw startError!;
      return startResult;
    }
    if (trackError != null) throw trackError!;
    return true;
  }

  List<String> get methods => [for (final call in calls) call.$1];

  List<Map<String, Object?>> get tracked => [
        for (final call in calls)
          if (call.$1 == 'track') call.$2,
      ];
}

// A made-up App Secret in the shape Events Manager issues.
const _testSecret = 'TestSecret0123456789abcdefABCDEF';

PostDeeAdMeasurement _measurement(
  _Channel channel, {
  String tiktokAppId = '7300000000000000001',
  String tiktokAppSecret = _testSecret,
  bool isStagingBuild = false,
  bool isSupportedPlatform = true,
}) =>
    PostDeeAdMeasurement(
      tiktokAppId: tiktokAppId,
      tiktokAppSecret: tiktokAppSecret,
      isStagingBuild: isStagingBuild,
      isSupportedPlatform: isSupportedPlatform,
      invoke: channel.invoke,
    );

class _Store implements AgeConfirmationStore {
  final records = <String, AgeConfirmationRecord>{};

  @override
  Future<AgeConfirmationRecord?> load(String ownerUserId) async =>
      records[ownerUserId];

  @override
  Future<void> save(String ownerUserId, AgeConfirmationRecord record) async {
    records[ownerUserId] = record;
  }

  @override
  Future<void> clearForDeletedAccount(String ownerUserId) async {
    records.remove(ownerUserId);
  }
}

void main() {
  group('PostDeeAdMeasurement stays off', () {
    for (final (label, build) in <(String, PostDeeAdMeasurement Function(_Channel))>[
      ('without a TikTok App ID', (c) => _measurement(c, tiktokAppId: '')),
      ('with a malformed TikTok App ID',
          (c) => _measurement(c, tiktokAppId: 'abc-123')),
      ('without the TikTok App Secret',
          (c) => _measurement(c, tiktokAppSecret: '')),
      ('with a malformed TikTok App Secret',
          (c) => _measurement(c, tiktokAppSecret: 'short secret')),
      ('in Staging builds', (c) => _measurement(c, isStagingBuild: true)),
      ('off Android (iOS and the website)',
          (c) => _measurement(c, isSupportedPlatform: false)),
    ]) {
      test(label, () async {
        final channel = _Channel();
        final measurement = build(channel);
        expect(measurement.isEnabled, isFalse);
        await measurement.memberConfirmedAdult(newAccount: true);
        await measurement.logPurchase(
            productId: 'postdee_pro_monthly', price: 299, currencyCode: 'THB');
        expect(channel.calls, isEmpty);
      });
    }

    test('the app default has no TikTok App ID, so tests never reach Android',
        () {
      expect(PostDeeAdMeasurement.instance.isEnabled, isFalse);
    });
  });

  group('PostDeeAdMeasurement after the 18+ confirmation', () {
    test(
        'starts once per run with the TikTok App ID and App Secret and no '
        'account data',
        () async {
      final channel = _Channel();
      final measurement = _measurement(channel);
      await measurement.memberConfirmedAdult(newAccount: false);
      await measurement.memberConfirmedAdult(newAccount: false);
      expect(channel.methods, ['start']);
      expect(channel.calls.single.$2, {
        'tiktokAppId': '7300000000000000001',
        'tiktokAppSecret': _testSecret,
      });
    });

    test('a member who just confirmed is recorded as a sign-up', () async {
      final channel = _Channel();
      await _measurement(channel).memberConfirmedAdult(newAccount: true);
      expect(channel.methods, ['start', 'track']);
      expect(channel.tracked.single,
          {'name': 'Registration', 'properties': <String, Object?>{}});
    });

    test('a returning member is not recorded as a sign-up', () async {
      final channel = _Channel();
      await _measurement(channel).memberConfirmedAdult(newAccount: false);
      expect(channel.tracked, isEmpty);
    });

    test('sends nothing more when Android could not start the SDK', () async {
      final channel = _Channel(startResult: false);
      final measurement = _measurement(channel);
      await measurement.memberConfirmedAdult(newAccount: true);
      await measurement.logPurchase(
          productId: 'postdee_pro_monthly', price: 299, currencyCode: 'THB');
      expect(channel.methods, ['start']);
    });

    test('a failing start or event never reaches the member', () async {
      final failingStart = _Channel()..startError = StateError('no plugin');
      await _measurement(failingStart).memberConfirmedAdult(newAccount: true);
      expect(failingStart.methods, ['start']);

      final failingTrack = _Channel()..trackError = StateError('broken');
      final measurement = _measurement(failingTrack);
      await measurement.memberConfirmedAdult(newAccount: true);
      await measurement.logPurchase(
          productId: 'postdee_pro_monthly', price: 299, currencyCode: 'THB');
      expect(failingTrack.methods, ['start', 'track', 'track']);
    });
  });

  group('PostDeeAdMeasurement purchases', () {
    test('nothing is sent before measurement started', () async {
      final channel = _Channel();
      await _measurement(channel).logPurchase(
          productId: 'postdee_pro_monthly', price: 299, currencyCode: 'THB');
      expect(channel.calls, isEmpty);
    });

    test('sends the store price, currency and product only', () async {
      final channel = _Channel();
      final measurement = _measurement(channel);
      await measurement.memberConfirmedAdult(newAccount: false);
      await measurement.logPurchase(
          productId: 'postdee_starter_monthly',
          price: 249.004,
          currencyCode: 'usd');
      expect(channel.tracked.single, {
        'name': 'Purchase',
        'properties': {
          'content_type': 'subscription',
          'content_id': 'postdee_starter_monthly',
          'value': 249.0,
          'currency': 'USD',
        },
      });
    });

    test('drops a value it cannot trust instead of guessing', () async {
      final channel = _Channel();
      final measurement = _measurement(channel);
      await measurement.memberConfirmedAdult(newAccount: false);
      await measurement.logPurchase(
          productId: 'Some Product!', price: double.nan, currencyCode: 'BAHT');
      expect(channel.tracked.single, {
        'name': 'Purchase',
        'properties': {'content_type': 'subscription'},
      });
    });

    test('a Google Play product sends its product part, not the base plan',
        () async {
      final channel = _Channel();
      final measurement = _measurement(channel);
      await measurement.memberConfirmedAdult(newAccount: false);
      logStorePurchaseForAds(
        fakeStoreProduct('postdee_extra_sets_2_monthly',
            amount: 178, basePlan: 'monthly'),
        measurement: measurement,
      );
      await pumpEventQueue();
      expect(channel.tracked.single['properties'], {
        'content_type': 'subscription',
        'content_id': 'postdee_extra_sets_2_monthly',
        'value': 178.0,
        'currency': 'THB',
      });
    });
  });

  group('AgeConfirmationGate tells ad measurement about adult members', () {
    late _Store store;
    late List<bool> adultMembers;
    late bool serverConfirmed;

    setUp(() {
      store = _Store();
      adultMembers = [];
      serverConfirmed = false;
      PostDeeAuthSessionStore.instance.signIn(
          const AuthSession(userId: 'ads-owner-a', idToken: 'token-a'));
    });
    tearDown(PostDeeAuthSessionStore.instance.clear);

    AgeConfirmationGate gate() => AgeConfirmationGate(
          store: store,
          loadStatus: (_) async =>
              AgeConfirmationStatusResult(confirmed: serverConfirmed),
          sendConfirmation: (_) async =>
              const AgeConfirmationStatusResult(confirmed: true),
          onAdultMember: ({required bool newAccount}) =>
              adultMembers.add(newAccount),
        );

    AuthSessionBinding session() =>
        PostDeeAuthSessionStore.instance.captureSession();

    test('a member confirmed earlier passes as a returning member', () async {
      serverConfirmed = true;
      final decision = await gate().decide('ads-owner-a', session());
      expect(decision, AgeConfirmationDecision.confirmed);
      expect(adultMembers, [false]);
    });

    test('nothing starts while the age screen is still showing', () async {
      final decision = await gate().decide('ads-owner-a', session());
      expect(decision, AgeConfirmationDecision.required);
      expect(adultMembers, isEmpty);
    });

    test('confirming on the age screen counts as a new account', () async {
      await gate().confirm('ads-owner-a', session());
      expect(adultMembers, [true]);
    });
  });
}
