import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/store_extra_account_sets_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/platforms/extra_account_sets_sheet.dart';

import 'support/line_break_expectations.dart';

String _id(int boughtSets) => 'postdee_extra_sets_${boughtSets}_monthly';

ExtraAccountSetsStatus _status(
        {int included = 2,
        int paid = 0,
        int? maxBought,
        bool eligible = true,
        String reason = 'BASIC_PLAN'}) =>
    ExtraAccountSetsStatus.fromJson({
      'status': 'ok',
      'enabled': true,
      'eligible': eligible,
      'ineligibleReason': eligible ? null : reason,
      'includedSets': included,
      'boughtSets': paid,
      'paidSets': paid,
      'accountSetLimit': included + paid,
      'maxSets': 10,
      'maxBoughtSets': maxBought ?? 10 - included,
      'subscription': paid == 0
          ? null
          : {
              'productId': _id(paid),
              'boughtSets': paid,
              'status': 'ACTIVE',
              'periodEnd': '2099-01-01T00:00:00.000Z',
              'willRenew': true,
            },
      'products': [
        for (var n = 1; n <= (maxBought ?? 10 - included); n++)
          {
            'productId': _id(n),
            'boughtSets': n,
            'totalSets': included + n,
            'current': n == paid,
          },
      ],
    });

/// `AT_MAXIMUM` as the server sends it from 2026-12-10: the quantities up
/// to the one paid for now ([listed]), so the member can lower it. An older
/// server sends none.
ExtraAccountSetsStatus _atMaximum(
        {required int included,
        required int paid,
        required int maxSets,
        required List<int> listed}) =>
    ExtraAccountSetsStatus.fromJson({
      'status': 'ok',
      'enabled': true,
      'eligible': false,
      'ineligibleReason': 'AT_MAXIMUM',
      'includedSets': included,
      'boughtSets': (maxSets - included).clamp(0, paid),
      'paidSets': paid,
      'accountSetLimit': included + (maxSets - included).clamp(0, paid),
      'maxSets': maxSets,
      'maxBoughtSets': 0,
      'subscription': {
        'productId': _id(paid),
        'boughtSets': paid,
        'status': 'ACTIVE',
        'periodEnd': '2099-01-01T00:00:00.000Z',
        'willRenew': true,
      },
      'products': [
        for (final n in listed)
          {
            'productId': _id(n),
            'boughtSets': n,
            'totalSets': included + n,
            'current': n == paid,
          },
      ],
    });

class _Gateway
    implements RevenueCatBillingGateway, RevenueCatExtraAccountSetsGateway {
  /// Store price strings by quantity; a missing quantity has no price.
  Map<int, String> prices = {for (var n = 1; n <= 9; n++) n: 'PRICE-$n'};

  /// Store numbers by quantity, for the per-account lines; none by default.
  Map<int, double> amounts = {};
  SubscriptionChangeTiming timing = SubscriptionChangeTiming.immediate;
  final bought = <String>[];

  /// Holds the store's answer while set.
  Completer<void>? purchaseGate;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [
        for (final id in ids)
          if (prices[int.parse(id.split('_')[3])] case final price?)
            StoreProductInfo(
                id: id,
                title: '',
                description: '',
                price: price,
                amount: amounts[int.parse(id.split('_')[3])],
                currencyCode: 'THB'),
      ];

  @override
  Future<void> buySubscription(String productId) async {}
  @override
  Future<void> restorePurchases() async {}
  @override
  Future<String?> loadActiveExtraAccountSetsProductId() async => null;

  @override
  Future<SubscriptionChangeTiming> purchaseExtraAccountSets(String productId,
      {required String? expectedCurrentProductId}) async {
    bought.add(productId);
    await purchaseGate?.future;
    return timing;
  }
}

class _Harness {
  _Harness(this.status);

  ExtraAccountSetsStatus status;
  ExtraAccountSetsStatus? afterRefresh;

  /// Holds every refresh while set.
  Completer<void>? refreshGate;

  /// Purchase readiness; ready by default.
  Future<void> Function() prepare = () async {};
  final gateway = _Gateway();
  final launched = <Uri>[];
  late final service = StoreExtraAccountSetsService(
    gateway: gateway,
    billingEnabled: true,
    supportsPlatform: true,
    loadStatus: () async => status,
    refreshStatus: () async {
      await refreshGate?.future;
      return status = afterRefresh ?? status;
    },
    preparePurchase: () => prepare(),
    wait: (_) async {},
    confirmationAttempts: 2,
  );
  ExtraAccountSetsPurchaseResult? result;
  var closed = false;

  Widget app({Locale locale = const Locale('th'), double textScale = 1}) {
    AppTheme.applyThemeMode(ThemeMode.light);
    return MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              key: const ValueKey('open'),
              onPressed: () async {
                result = await showExtraAccountSetsSheet(
                    context: context,
                    service: service,
                    launchStoreManagement: (uri) async {
                      launched.add(uri);
                      return true;
                    });
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> open(WidgetTester tester,
      {Locale locale = const Locale('th'),
      double textScale = 1,
      Size size = const Size(393, 1600)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(locale: locale, textScale: textScale));
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

String _textIn(WidgetTester tester, Finder finder) => tester
    .widgetList<Text>(find.descendant(
        of: finder, matching: find.byType(Text), matchRoot: true))
    .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
    .join(' ')
    .replaceAll('⁠', '')
    .replaceAll(' ', ' ');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

FilledButton _buyButton(WidgetTester tester) =>
    tester.widget<FilledButton>(_key('extra-account-sets-buy'));

IconButton _stepButton(WidgetTester tester, String which) =>
    tester.widget<IconButton>(_key('extra-account-sets-$which'));

Future<void> _stepTo(WidgetTester tester, int target) async {
  for (var guard = 0; guard < 12; guard++) {
    final now = int.parse(_textIn(tester, _key('extra-account-sets-quantity')));
    if (now == target) return;
    await _tap(tester,
        _key(now < target ? 'extra-account-sets-increase' : 'extra-account-sets-decrease'));
  }
  fail('could not step to $target');
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'sheet-owner', idToken: 'token')));
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('the stepper walks what is on sale; prices only from the store',
      (tester) async {
    final h = _Harness(_status(paid: 2, maxBought: 3))
      ..gateway.prices = {1: 'THB 99.00', 2: 'THB 188.00'};
    await h.open(tester);

    expect(find.text('ซื้อบัญชีเพิ่ม (รายเดือน)'), findsOneWidget);
    expect(_key('extra-account-sets-summary'), findsOneWidget);
    expect(findDisplayText('4 บัญชี: มากับแพ็กเกจ 2 + ซื้อเพิ่ม 2'),
        findsOneWidget);
    // Nothing above the current quantity has a price, so the current one
    // shows, marked, and cannot be bought again.
    expect(_textIn(tester, _key('extra-account-sets-quantity')), '2');
    expect(_key('extra-account-sets-current'), findsOneWidget);
    expect(_textIn(tester, _key('extra-account-sets-breakdown-included')),
        'บัญชีที่ 1–2 (มากับแพ็กเกจ) 0');
    expect(_textIn(tester, _key('extra-account-sets-breakdown-3')),
        'บัญชีที่ 3 THB 99.00');
    // Without the store's numbers a line shows no amount of its own.
    expect(_textIn(tester, _key('extra-account-sets-breakdown-4')), 'บัญชีที่ 4');
    expect(_textIn(tester, _key('extra-account-sets-total')),
        'รวม 4 บัญชี THB 188.00/เดือน');
    expect(_buyButton(tester).onPressed, isNull);

    // No store price: shown as such and not buyable; the top is reached.
    await _tap(tester, _key('extra-account-sets-increase'));
    expect(_textIn(tester, _key('extra-account-sets-total')),
        contains('ยังโหลดราคาไม่ได้'));
    expect(_buyButton(tester).onPressed, isNull);
    expect(_stepButton(tester, 'increase').onPressed, isNull);
    // No amount is written by the app itself.
    expect(find.textContaining('฿'), findsNothing);

    await _stepTo(tester, 1);
    expect(_stepButton(tester, 'decrease').onPressed, isNull);
    expect(_key('extra-account-sets-next-renewal'), findsOneWidget);
    expect(_textIn(tester, _key('extra-account-sets-total')),
        'รวม 3 บัญชี THB 99.00/เดือน');
    expect(find.text('เปลี่ยนจำนวนบัญชี'), findsOneWidget);
    h.gateway.timing = SubscriptionChangeTiming.nextRenewal;
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(h.gateway.bought, [_id(1)]);
    expect(h.closed, isTrue);
    expect(h.result?.timing, SubscriptionChangeTiming.nextRenewal);
    expect(h.result?.boughtSets, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the breakdown uses each quantity\'s store price',
      (tester) async {
    const totals = [99.0, 188.0, 267.0, 346.0, 425.0, 504.0, 583.0, 662.0, 741.0];
    final h = _Harness(_status(included: 1))
      ..gateway.prices = {
        for (var n = 1; n <= 9; n++) n: '฿${totals[n - 1].toStringAsFixed(2)}'
      }
      ..gateway.amounts = {for (var n = 1; n <= 9; n++) n: totals[n - 1]};
    await h.open(tester);
    expect(_textIn(tester, _key('extra-account-sets-quantity')), '1');
    expect(_textIn(tester, _key('extra-account-sets-breakdown-included')),
        'บัญชีที่ 1 (มากับแพ็กเกจ) 0');
    expect(_textIn(tester, _key('extra-account-sets-breakdown-2')),
        'บัญชีที่ 2 ฿99.00');
    expect(_textIn(tester, _key('extra-account-sets-total')),
        'รวม 2 บัญชี ฿99.00/เดือน');

    await _stepTo(tester, 3);
    expect(_textIn(tester, _key('extra-account-sets-breakdown-3')),
        'บัญชีที่ 3 ฿89.00');
    expect(_textIn(tester, _key('extra-account-sets-breakdown-4')),
        'บัญชีที่ 4 ฿79.00');

    await _stepTo(tester, 9);
    expect(_textIn(tester, _key('extra-account-sets-breakdown-4')),
        'บัญชีที่ 4–10 (7 × ฿79.00) ฿553.00');
    expect(_textIn(tester, _key('extra-account-sets-total')),
        'รวม 10 บัญชี ฿741.00/เดือน');
    // At ten accounts "+" stops and says so.
    expect(_stepButton(tester, 'increase').onPressed, isNull);
    expect(_textIn(tester, _key('extra-account-sets-at-max')),
        'ครบจำนวนสูงสุด 10 บัญชีแล้ว');
    expect(_buyButton(tester).onPressed, isNotNull);
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(h.gateway.bought, [_id(9)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a first purchase picks one account and closes when it counts',
      (tester) async {
    final h = _Harness(_status())..afterRefresh = _status(paid: 1);
    await h.open(tester);
    expect(_key('extra-account-sets-summary'), findsNothing);
    // The fewest accounts with a price is chosen already.
    expect(_textIn(tester, _key('extra-account-sets-quantity')), '1');
    expect(_stepButton(tester, 'decrease').onPressed, isNull);
    expect(find.text('สมัคร'), findsOneWidget);
    expect(_textIn(tester, _key('extra-account-sets-terms')),
        contains('ต่ออายุอัตโนมัติทุกเดือนจนกว่าคุณจะยกเลิก'));
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(h.gateway.bought, [_id(1)]);
    expect(h.result?.timing, SubscriptionChangeTiming.immediate);
    expect(h.result?.status.accountSetLimit, 3);
  });

  testWidgets('a purchase says what it is doing while PostDee confirms it',
      (tester) async {
    final h = _Harness(_status())..afterRefresh = _status(paid: 1);
    final store = h.gateway.purchaseGate = Completer<void>();
    final refresh = h.refreshGate = Completer<void>();
    await h.open(tester);
    expect(_key('extra-account-sets-progress'), findsNothing);
    final buy = _key('extra-account-sets-buy');
    await tester.ensureVisible(buy);
    await tester.pumpAndSettle();
    await tester.tap(buy);
    await tester.pump();
    await tester.pump();
    expect(_textIn(tester, _key('extra-account-sets-progress')),
        'กำลังเปิดหน้าชำระเงิน...');
    expect(_buyButton(tester).onPressed, isNull);

    store.complete();
    await tester.pump();
    await tester.pump();
    expect(_textIn(tester, _key('extra-account-sets-progress')),
        'ชำระเงินแล้ว กำลังยืนยันบัญชีที่ซื้อ...');
    // The running purchase is not shown as an unfinished one.
    expect(_key('extra-account-sets-pending'), findsNothing);
    expect(_buyButton(tester).onPressed, isNull);

    await tester.pump(const Duration(seconds: 9));
    expect(find.textContaining('ไม่ต้องกดซื้อซ้ำ'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(_textIn(tester, _key('extra-account-sets-progress')),
        contains('อาจใช้เวลาสักครู่ ไม่ต้องกดซื้อซ้ำ'));

    refresh.complete();
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
    expect(h.result?.boughtSets, 1);
    expect(h.gateway.bought, [_id(1)]);
  });

  testWidgets('English progress names a lower quantity as a change',
      (tester) async {
    final h = _Harness(_status(paid: 3));
    h.gateway.timing = SubscriptionChangeTiming.nextRenewal;
    final refresh = h.refreshGate = Completer<void>();
    await h.open(tester, locale: const Locale('en'));
    await _stepTo(tester, 1);
    final buy = _key('extra-account-sets-buy');
    await tester.ensureVisible(buy);
    await tester.pumpAndSettle();
    await tester.tap(buy);
    await tester.pump();
    await tester.pump();
    expect(_textIn(tester, _key('extra-account-sets-progress')),
        'Confirming your account change...');
    expect(find.textContaining('Payment received'), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    expect(_textIn(tester, _key('extra-account-sets-progress')),
        contains("This can take a moment. Please don't buy again."));
    refresh.complete();
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
    expect(h.result?.timing, SubscriptionChangeTiming.nextRenewal);
  });

  testWidgets('English opening text, and an unconfirmed purchase ends it',
      (tester) async {
    final h = _Harness(_status());
    final store = h.gateway.purchaseGate = Completer<void>();
    final refresh = h.refreshGate = Completer<void>();
    await h.open(tester, locale: const Locale('en'));
    final buy = _key('extra-account-sets-buy');
    await tester.ensureVisible(buy);
    await tester.pumpAndSettle();
    await tester.tap(buy);
    await tester.pump();
    await tester.pump();
    expect(_textIn(tester, _key('extra-account-sets-progress')),
        'Opening payment...');
    store.complete();
    await tester.pump();
    await tester.pump();
    expect(_textIn(tester, _key('extra-account-sets-progress')),
        'Payment received. Confirming your accounts...');
    // PostDee never counts the sets in this check.
    refresh.complete();
    await tester.pumpAndSettle();
    expect(h.closed, isFalse);
    expect(_key('extra-account-sets-progress'), findsNothing);
    expect(_key('extra-account-sets-pending'), findsOneWidget);
    expect(_buyButton(tester).onPressed, isNull);
  });

  testWidgets('an unconfirmed purchase offers a check, never a second buy',
      (tester) async {
    final h = _Harness(_status());
    await h.open(tester);
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(h.closed, isFalse);
    expect(_key('extra-account-sets-pending'), findsOneWidget);
    // One notice for one situation.
    expect(_key('extra-account-sets-message'), findsNothing);
    expect(_buyButton(tester).onPressed, isNull);
    expect(_stepButton(tester, 'increase').onPressed, isNull);
    expect(_stepButton(tester, 'decrease').onPressed, isNull);

    // Closing and opening again still shows the unfinished purchase.
    await _tap(tester, _key('extra-account-sets-close'));
    expect(h.closed, isTrue);
    h.closed = false;
    await _tap(tester, _key('open'));
    expect(_key('extra-account-sets-pending'), findsOneWidget);

    await _tap(tester, _key('extra-account-sets-check-again'));
    expect(_key('extra-account-sets-pending'), findsOneWidget);
    expect(h.closed, isFalse);
    h.afterRefresh = _status(paid: 1);
    await _tap(tester, _key('extra-account-sets-check-again'));
    expect(h.closed, isTrue);
    expect(h.result?.boughtSets, 1);
    expect(h.gateway.bought, [_id(1)]);
  });

  testWidgets('the store management link opens the device store',
      (tester) async {
    final h = _Harness(_status());
    await h.open(tester);
    await _tap(tester, _key('extra-account-sets-manage'));
    expect(h.launched.single.host, 'play.google.com');
    expect(storeSubscriptionManagementUri(TargetPlatform.iOS).host,
        'apps.apple.com');
  });

  for (final (reason, thai) in [
    ('BASIC_PLAN', 'แพ็กเกจ Basic ซื้อบัญชีเพิ่มไม่ได้ สมัคร Pro ขึ้นไปก่อน'),
    (
      'TRIAL_ONLY',
      'แพ็กเกจที่ยังไม่ได้ชำระเงินซื้อบัญชีเพิ่มไม่ได้ สมัคร Pro ขึ้นไปก่อน'
    ),
    // Starter cannot buy extra accounts since 2026-12-09.
    ('PLAN_LIMIT', 'แพ็กเกจ Starter ซื้อบัญชีเพิ่มไม่ได้ อัปเกรดเป็น Pro ขึ้นไปก่อน'),
    ('AT_MAXIMUM', 'ครบจำนวนสูงสุด 10 บัญชีแล้ว'),
  ]) {
    testWidgets('$reason explains why nothing is on sale', (tester) async {
      final h = _Harness(_status(eligible: false, reason: reason));
      await h.open(tester);
      expect(_textIn(tester, _key('extra-account-sets-ineligible')),
          contains(thai));
      expect(_key('extra-account-sets-buy'), findsNothing);
      expect(_key('extra-account-sets-stepper'), findsNothing);
      expect(_key('extra-account-sets-manage'), findsOneWidget);
    });
  }

  // Release review 2026-12-10: Google Play's subscription page can only
  // cancel, so a member at the maximum lowers the number here.
  testWidgets('at the maximum the stepper only lowers and buys the lower one',
      (tester) async {
    final h = _Harness(_atMaximum(
        included: 1, paid: 5, maxSets: 6, listed: [1, 2, 3, 4, 5]));
    await h.open(tester);

    expect(_key('extra-account-sets-ineligible'), findsNothing);
    expect(_key('extra-account-sets-stepper'), findsOneWidget);
    expect(_textIn(tester, _key('extra-account-sets-quantity')), '5');
    expect(_key('extra-account-sets-current'), findsOneWidget);
    expect(_textIn(tester, _key('extra-account-sets-at-max')),
        'ครบจำนวนสูงสุด 6 บัญชีแล้ว');
    expect(_stepButton(tester, 'increase').onPressed, isNull);
    expect(_stepButton(tester, 'decrease').onPressed, isNotNull);
    expect(_buyButton(tester).onPressed, isNull);

    await _tap(tester, _key('extra-account-sets-decrease'));
    expect(_textIn(tester, _key('extra-account-sets-quantity')), '4');
    expect(_key('extra-account-sets-next-renewal'), findsOneWidget);
    // The note stays: buying more is still not possible.
    expect(_key('extra-account-sets-at-max'), findsOneWidget);
    expect(_stepButton(tester, 'increase').onPressed, isNotNull);
    expect(find.text('เปลี่ยนจำนวนบัญชี'), findsOneWidget);
    expect(_buyButton(tester).onPressed, isNotNull);

    h.gateway.timing = SubscriptionChangeTiming.nextRenewal;
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(h.gateway.bought, [_id(4)]);
    expect(h.result?.timing, SubscriptionChangeTiming.nextRenewal);
    expect(h.result?.boughtSets, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a plan with a lower cap lowers to the one listed quantity',
      (tester) async {
    // Business with 5 bought moved to Pro (at most 1 bought).
    final h = _Harness(
        _atMaximum(included: 1, paid: 5, maxSets: 2, listed: [1]));
    await h.open(tester);

    expect(_textIn(tester, _key('extra-account-sets-quantity')), '1');
    expect(_stepButton(tester, 'increase').onPressed, isNull);
    expect(_stepButton(tester, 'decrease').onPressed, isNull);
    expect(_key('extra-account-sets-next-renewal'), findsOneWidget);
    expect(_key('extra-account-sets-at-max'), findsOneWidget);
    // A change of the paid quantity, not a new subscription.
    expect(find.text('เปลี่ยนจำนวนบัญชี'), findsOneWidget);
    expect(find.text('สมัคร'), findsNothing);

    h.gateway.timing = SubscriptionChangeTiming.nextRenewal;
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(h.gateway.bought, [_id(1)]);
    expect(h.result?.boughtSets, 1);
  });

  testWidgets('at the maximum a listed quantity above the paid one is dropped',
      (tester) async {
    final h = _Harness(
        _atMaximum(included: 1, paid: 3, maxSets: 6, listed: [1, 2, 3, 4, 5]));
    await h.open(tester);
    expect(_textIn(tester, _key('extra-account-sets-quantity')), '3');
    expect(_stepButton(tester, 'increase').onPressed, isNull);
  });

  for (final listed in [<int>[], <int>[5]]) {
    testWidgets(
        'at the maximum with ${listed.isEmpty ? 'nothing' : 'only the current'} '
        'listed nothing changes', (tester) async {
      // An older server lists nothing; only the current one leaves nothing
      // to lower.
      final h = _Harness(
          _atMaximum(included: 1, paid: 5, maxSets: 6, listed: listed));
      await h.open(tester);
      expect(_textIn(tester, _key('extra-account-sets-ineligible')),
          contains('ครบจำนวนสูงสุด 6 บัญชีแล้ว'));
      expect(_key('extra-account-sets-stepper'), findsNothing);
      expect(_key('extra-account-sets-buy'), findsNothing);
      expect(_key('extra-account-sets-manage'), findsOneWidget);
    });
  }

  for (final (code, label) in [
    ('th', 'ปิดขายบัญชีเพิ่มชั่วคราว'),
    ('en', 'Extra accounts paused for now'),
    ('vi', 'Tạm ngừng mua thêm tài khoản'),
    ('tl', 'Nakahinto muna ang dagdag na account'),
  ]) {
    testWidgets('paused sales show a label in place of the buy button ($code)',
        (tester) async {
      final h = _Harness(_status(eligible: false, reason: 'SALES_CLOSED'));
      await h.open(tester, locale: Locale(code));
      final paused = _key('extra-account-sets-paused-label');
      expect(tester.widget<FilledButton>(paused).onPressed, isNull);
      expect(_textIn(tester, paused), label);
      expect(_key('extra-account-sets-buy'), findsNothing);
      expect(_key('extra-account-sets-stepper'), findsNothing);
      expect(_key('extra-account-sets-ineligible'), findsNothing);
      expect(_key('extra-account-sets-manage'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (code, message) in [
    ('th', 'ตอนนี้ปิดขายบัญชีเพิ่มชั่วคราว ยังไม่ได้ตัดเงิน'),
    ('en', 'Extra accounts are paused for now. You have not been charged.'),
  ]) {
    testWidgets('a pause at tap time says nothing was charged ($code)',
        (tester) async {
      final h = _Harness(_status());
      h.prepare = () async {
        h.status = _status(eligible: false, reason: 'SALES_CLOSED');
        throw const ApiException('Paused',
            statusCode: 409, code: 'PLAN_SALES_CLOSED');
      };
      await h.open(tester, locale: Locale(code));
      await _tap(tester, _key('extra-account-sets-buy'));
      expect(h.gateway.bought, isEmpty);
      expect(h.closed, isFalse);
      expect(_textIn(tester, _key('extra-account-sets-message')), message);
      expect(
          tester
              .widget<FilledButton>(_key('extra-account-sets-paused-label'))
              .onPressed,
          isNull);
      expect(_key('extra-account-sets-buy'), findsNothing);
    });
  }

  for (final (code, title, perMonth, subscribe) in [
    ('en', 'Buy more accounts (monthly)', 'PRICE-1/month', 'Subscribe'),
    ('vi', 'Mua thêm tài khoản (theo tháng)', 'PRICE-1/tháng', 'Đăng ký'),
    ('tl', 'Bumili ng dagdag na account (buwanan)', 'PRICE-1/buwan', 'Mag-subscribe'),
  ]) {
    testWidgets('$code copy', (tester) async {
      final h = _Harness(_status());
      await h.open(tester, locale: Locale(code));
      expect(find.text(title), findsOneWidget);
      expect(_textIn(tester, _key('extra-account-sets-total')),
          contains(perMonth));
      expect(find.text(subscribe), findsOneWidget);
      final all = _textIn(tester, _key('extra-account-sets-sheet'));
      expect(all, isNot(matches(RegExp(
          r'postproxy|postpeer|revenuecat|google play',
          caseSensitive: false))));
      expect(all, isNot(contains('App Store')));
      expect(all, isNot(matches(RegExp(r'\bsets?\b'))));
      if (code != 'en') {
        expect(all, isNot(contains('Renews every month')));
        expect(all, isNot(contains('extra account')));
        expect(all, isNot(contains('Total ')));
      }
    });
  }

  for (final (size, scale) in [
    (const Size(360, 780), 2.0),
    (const Size(320, 640), 2.0),
  ]) {
    testWidgets('nine accounts fit ${size.width.round()} dp at ${scale}x text',
        (tester) async {
      final h = _Harness(_status(included: 1, paid: 4));
      await h.open(tester, textScale: scale, size: size);
      expect(tester.takeException(), isNull);
      await _stepTo(tester, 9);
      expect(_key('extra-account-sets-at-max'), findsOneWidget);
      await tester.ensureVisible(_key('extra-account-sets-buy'));
      await tester.pumpAndSettle();
      expect(_buyButton(tester).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    });
  }

  group('formatStorePriceLike', () {
    test('keeps the store\'s symbol, separators and decimals', () {
      expect(formatStorePriceLike('฿99.00', 89), '฿89.00');
      expect(formatStorePriceLike('THB 99.00', 553), 'THB 553.00');
      expect(formatStorePriceLike('Rp 15.000', 13500), 'Rp 13.500');
      expect(formatStorePriceLike('99,00 €', 89), '89,00 €');
      expect(formatStorePriceLike('US\$1.99', 1.5), 'US\$1.50');
      expect(formatStorePriceLike('₫1,234', 2345), '₫2,345');
      expect(formatStorePriceLike('฿1,234.50', 1000), '฿1,000.00');
    });

    test('gives nothing without a number or a positive amount', () {
      expect(formatStorePriceLike('Free', 1), isNull);
      expect(formatStorePriceLike('฿99.00', 0), isNull);
      expect(formatStorePriceLike('฿99.00', -5), isNull);
    });
  });
}
