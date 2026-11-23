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

class _Gateway
    implements RevenueCatBillingGateway, RevenueCatExtraAccountSetsGateway {
  /// Store price strings by quantity; a missing quantity has no price.
  Map<int, String> prices = {for (var n = 1; n <= 9; n++) n: 'PRICE-$n'};
  SubscriptionChangeTiming timing = SubscriptionChangeTiming.immediate;
  final bought = <String>[];

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [
        for (final id in ids)
          if (prices[int.parse(id.split('_')[3])] case final price?)
            StoreProductInfo(id: id, title: '', description: '', price: price),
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
    return timing;
  }
}

class _Harness {
  _Harness(this.status);

  ExtraAccountSetsStatus status;
  ExtraAccountSetsStatus? afterRefresh;
  final gateway = _Gateway();
  final launched = <Uri>[];
  late final service = StoreExtraAccountSetsService(
    gateway: gateway,
    billingEnabled: true,
    supportsPlatform: true,
    loadStatus: () async => status,
    refreshStatus: () async => status = afterRefresh ?? status,
    preparePurchase: () async {},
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

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'sheet-owner', idToken: 'token')));
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('options come from the server and prices only from the store',
      (tester) async {
    final h = _Harness(_status(paid: 2, maxBought: 3))
      ..gateway.prices = {1: 'THB 99.00', 2: 'THB 188.00'};
    await h.open(tester);

    expect(find.text('เพิ่มชุดบัญชี'), findsOneWidget);
    for (final n in [1, 2, 3]) {
      expect(_key('extra-account-sets-option-$n'), findsOneWidget);
    }
    expect(_key('extra-account-sets-option-4'), findsNothing);
    expect(_textIn(tester, _key('extra-account-sets-option-1')),
        allOf(contains('ซื้อเพิ่ม 1 ชุด'), contains('รวม 3 ชุด'),
            contains('THB 99.00/เดือน'), contains('เริ่มในรอบบิลถัดไป')));
    // The current quantity is marked and cannot be bought again.
    expect(_textIn(tester, _key('extra-account-sets-option-2')),
        allOf(contains('ใช้อยู่'), contains('THB 188.00/เดือน')));
    // No store price: shown as such and not selectable.
    expect(_textIn(tester, _key('extra-account-sets-option-3')),
        contains('ยังไม่มีราคาในร้านค้า'));
    // No amount is written by the app itself.
    expect(find.textContaining('฿'), findsNothing);
    expect(_key('extra-account-sets-summary'), findsOneWidget);
    expect(findDisplayText('4 ชุด: ในแพ็กเกจ 2 + ซื้อเพิ่ม 2'), findsOneWidget);

    final buy = _key('extra-account-sets-buy');
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
    await _tap(tester, _key('extra-account-sets-option-3'));
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);
    await _tap(tester, _key('extra-account-sets-option-2'));
    expect(tester.widget<FilledButton>(buy).onPressed, isNull);

    await _tap(tester, _key('extra-account-sets-option-1'));
    expect(find.text('เปลี่ยนจำนวนชุด'), findsOneWidget);
    h.gateway.timing = SubscriptionChangeTiming.nextRenewal;
    await _tap(tester, buy);
    expect(h.gateway.bought, [_id(1)]);
    expect(h.closed, isTrue);
    expect(h.result?.timing, SubscriptionChangeTiming.nextRenewal);
    expect(h.result?.boughtSets, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a first purchase picks one set and closes when it counts',
      (tester) async {
    final h = _Harness(_status())..afterRefresh = _status(paid: 1);
    await h.open(tester);
    expect(_key('extra-account-sets-summary'), findsNothing);
    // The fewest sets with a price is chosen already.
    expect(
        tester
            .widget<Semantics>(find
                .descendant(
                    of: _key('extra-account-sets-option-1'),
                    matching: find.byType(Semantics))
                .first)
            .properties
            .selected,
        isTrue);
    expect(find.text('สมัคร'), findsOneWidget);
    expect(_textIn(tester, _key('extra-account-sets-terms')),
        contains('ต่ออายุอัตโนมัติทุกเดือนจนกว่าจะยกเลิก'));
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(h.gateway.bought, [_id(1)]);
    expect(h.result?.timing, SubscriptionChangeTiming.immediate);
    expect(h.result?.status.accountSetLimit, 3);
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
    expect(tester.widget<FilledButton>(_key('extra-account-sets-buy')).onPressed,
        isNull);
    expect(tester
        .widget<InkWell>(find.descendant(
            of: _key('extra-account-sets-option-2'),
            matching: find.byType(InkWell)))
        .onTap, isNull);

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
    ('BASIC_PLAN', 'แพ็กเกจ Basic ซื้อชุดเพิ่มไม่ได้'),
    ('TRIAL_ONLY', 'ช่วงทดลองใช้ยังซื้อชุดเพิ่มไม่ได้'),
    ('AT_MAXIMUM', 'คุณมีครบ 10 ชุดแล้ว'),
  ]) {
    testWidgets('$reason explains why nothing is on sale', (tester) async {
      final h = _Harness(_status(eligible: false, reason: reason));
      await h.open(tester);
      expect(_textIn(tester, _key('extra-account-sets-ineligible')),
          contains(thai));
      expect(_key('extra-account-sets-buy'), findsNothing);
      expect(_key('extra-account-sets-option-1'), findsNothing);
      expect(_key('extra-account-sets-manage'), findsOneWidget);
    });
  }

  for (final (code, title, perMonth, subscribe) in [
    ('en', 'Add account sets', 'PRICE-1/month', 'Subscribe'),
    ('vi', 'Thêm bộ tài khoản', 'PRICE-1/tháng', 'Đăng ký'),
    ('tl', 'Magdagdag ng account set', 'PRICE-1/buwan', 'Mag-subscribe'),
  ]) {
    testWidgets('$code copy', (tester) async {
      final h = _Harness(_status());
      await h.open(tester, locale: Locale(code));
      expect(find.text(title), findsOneWidget);
      expect(_textIn(tester, _key('extra-account-sets-option-1')),
          contains(perMonth));
      expect(find.text(subscribe), findsOneWidget);
      final all = _textIn(tester, _key('extra-account-sets-sheet'));
      expect(all, isNot(matches(RegExp(
          r'postproxy|postpeer|revenuecat|google play|app store',
          caseSensitive: false))));
      if (code != 'en') {
        expect(all, isNot(contains('Renews every month')));
        expect(all, isNot(contains('extra set')));
      }
    });
  }

  testWidgets('nine options fit a small phone at 2x text', (tester) async {
    final h = _Harness(_status(included: 1, paid: 4));
    await h.open(tester, textScale: 2, size: const Size(360, 780));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(_key('extra-account-sets-option-9'));
    await tester.pumpAndSettle();
    await _tap(tester, _key('extra-account-sets-option-9'));
    await tester.ensureVisible(_key('extra-account-sets-buy'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(_key('extra-account-sets-buy')).onPressed,
        isNotNull);
    expect(tester.takeException(), isNull);
  });
}
