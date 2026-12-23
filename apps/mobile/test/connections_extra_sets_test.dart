import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/store_extra_account_sets_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/platforms/account_set_picker.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';

import 'support/line_break_expectations.dart';
import 'support/web_composer_fakes.dart' show useWebLayout;

// Accounts ("บัญชี") on Connect channels: the selector and its "เลือกบัญชี"
// sheet with its last row (buy, manage at the maximum, plans for Basic), the
// usage line, the locked-account offer, the billing notices and the cleanup
// reason. With the extra-account fields absent nothing about buying shows.

const _owner = 'extra-sets-screen-owner';
const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

String _id(int boughtSets) => 'postdee_extra_sets_${boughtSets}_monthly';

SocialAccountSet _set(int number,
        {bool locked = false, bool withAccount = false}) =>
    SocialAccountSet(
      setNumber: number,
      locked: locked,
      primary: number == 1,
      connections: [
        for (final platform in _platforms)
          platform == 'TIKTOK' && withAccount
              ? SocialConnectionResult(
                  platform: platform,
                  connected: true,
                  connectionId: 'c$number',
                  displayName: '@shop_$number')
              : SocialConnectionResult(platform: platform, connected: false),
      ],
    );

/// [count] sets; sets above [limit] are locked. Extra-set fields are sent
/// only when [included] is given, as the API does while selling is on.
SocialConnectionList _sets(
  int count, {
  required int limit,
  int max = 3,
  int? included,
  int? bought,
  bool purchasable = false,
  Set<int> withAccounts = const {1},
  List<SocialAccountSetCleanupWarning> warnings = const [],
}) {
  final sets = [
    for (var n = 1; n <= count; n++)
      _set(n, locked: n > limit, withAccount: withAccounts.contains(n)),
  ];
  return SocialConnectionList(
    sets.first.connections,
    multiAccountEnabled: true,
    accountSetLimit: limit,
    accountSetMax: max,
    accountSets: sets,
    cleanupWarnings: warnings,
    accountSetIncluded: included,
    accountSetBought: bought,
    extraSetsPurchasable: purchasable,
  );
}

ExtraAccountSetsStatus _status({
  int included = 2,
  int paid = 0,
  int? counted,
  bool eligible = true,
  String reason = 'BASIC_PLAN',
  String subscriptionStatus = 'ACTIVE',
  bool willRenew = true,
  DateTime? periodEnd,
  int maxSets = 10,
  List<int>? listed,
  String? store,
}) {
  final bought = counted ?? paid;
  final maxBought = maxSets - included - bought;
  return ExtraAccountSetsStatus.fromJson({
    'status': 'ok',
    'enabled': true,
    'eligible': eligible,
    'ineligibleReason': eligible ? null : reason,
    'includedSets': included,
    'boughtSets': bought,
    'paidSets': paid,
    'accountSetLimit': included + bought,
    'maxSets': maxSets,
    'maxBoughtSets': maxBought,
    'subscription': paid == 0
        ? null
        : {
            'productId': _id(paid),
            'boughtSets': paid,
            'status': subscriptionStatus,
            'periodEnd':
                (periodEnd ?? DateTime.utc(2099, 1, 1)).toIso8601String(),
            'willRenew': willRenew,
            if (store != null) 'store': store,
          },
    // [listed] limits the quantities sent; an older server sends none at
    // the maximum.
    'products': [
      for (var n = 1; n <= 9 && included + n <= maxSets; n++)
        if (listed == null || listed.contains(n))
        {
          'productId': _id(n),
          'boughtSets': n,
          'totalSets': included + n,
          'current': n == paid,
        },
    ],
  });
}

class _Api extends PostDeeApiClient {
  _Api(this.connections, {this.extraSets});

  SocialConnectionList connections;
  SocialConnectionList? afterPurchase;
  ExtraAccountSetsStatus? extraSets;
  var listCalls = 0;
  var extraSetsCalls = 0;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async {
    listCalls++;
    return connections;
  }

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      connections;

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      const SubscriptionStatusResult(
          userId: _owner,
          plan: 'PRO',
          status: 'ACTIVE',
          canSchedule: true,
          canUseAiCaptions: true,
          canUseAnalytics: false,
          socialAccountSets: 2,
          socialAccountSetsByPlan: {
            'BASIC': 1,
            'STARTER': 1,
            'PRO': 2,
            'BUSINESS': 3
          });

  @override
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async {
    extraSetsCalls++;
    final status = extraSets;
    if (status == null) throw const ApiException('offline');
    return status;
  }
}

class _Gateway
    implements RevenueCatBillingGateway, RevenueCatExtraAccountSetsGateway {
  final bought = <String>[];

  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> ids) async => [
        for (final id in ids)
          StoreProductInfo(id: id, title: '', description: '', price: 'P'),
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
    return SubscriptionChangeTiming.immediate;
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

Future<List<Uri>> _show(
  WidgetTester tester,
  _Api api, {
  Locale locale = const Locale('th'),
  double textScale = 1,
  Size size = const Size(393, 1600),
  StoreExtraAccountSetsService? service,
  VoidCallback? openPlans,
  bool openExtraSets = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  AppTheme.applyThemeMode(ThemeMode.light);
  final launched = <Uri>[];
  await tester.pumpWidget(MaterialApp(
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
    home: ConnectionsScreen(
      apiClient: api,
      launchConnectUrl: (_) async => true,
      openPlans: (_) async => openPlans?.call(),
      extraAccountSetsService: service,
      launchStoreManagement: (uri) async {
        launched.add(uri);
        return true;
      },
      openExtraSetsOnStart: openExtraSets,
    ),
  ));
  await tester.pumpAndSettle();
  return launched;
}

Future<void> _openPicker(WidgetTester tester) =>
    _tap(tester, _key('profile-account-set-selector'));

/// Opens the account sheet and picks set [number].
Future<void> _chooseSet(WidgetTester tester, int number) async {
  await _openPicker(tester);
  await _tap(tester, _key('profile-account-set-$number'));
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: _owner, idToken: 'token')));
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('switched off, the screen and its requests stay as before',
      (tester) async {
    final api = _Api(_sets(3, limit: 2), extraSets: _status());
    await _show(tester, api);
    expect(_key('profile-account-set-selector'), findsOneWidget);
    expect(findDisplayText('ใช้อยู่ 1 จาก 2 บัญชี'), findsOneWidget);
    expect(find.textContaining('ซื้อเพิ่ม'), findsNothing);
    // Nothing about bought accounts is even asked for.
    expect(api.extraSetsCalls, 0);

    await _openPicker(tester);
    expect(_key('profile-account-set-3'), findsOneWidget);
    expect(_key('profile-account-set-locked-3'), findsOneWidget);
    // Nothing to buy, manage or subscribe to.
    for (final footer in ['add', 'manage', 'subscribe']) {
      expect(_key('profile-account-set-$footer'), findsNothing);
    }
    await _tap(tester, _key('profile-account-set-3'));
    // Plans no longer include more accounts, so no plan is named.
    expect(find.textContaining('ใช้ได้ในแพ็กเกจ'), findsNothing);
    expect(findDisplayText('บัญชีนี้ยังใช้ไม่ได้'), findsOneWidget);
    expect(tester.widget(_key('profile-account-set-plans')),
        isA<OutlinedButton>());
    expect(_key('profile-account-set-locked-add'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one account without accounts on sale shows no selector',
      (tester) async {
    // Multi-account on, extra-account fields absent: nothing to buy or join.
    final api = _Api(_sets(1, limit: 1, max: 10), extraSets: _status());
    await _show(tester, api);
    expect(_key('profile-account-set-selector'), findsNothing);
    expect(_key('profile-account-set-rename'), findsNothing);
    expect(_key('profile-account-set-usage'), findsNothing);
    expect(find.text('@shop_1'), findsOneWidget);
    expect(api.extraSetsCalls, 0);
  });

  // While accounts are on sale, one account that cannot buy still shows the
  // selector, so the member learns more accounts exist and how to get one.
  // Since 2026-12-09 the server says Basic and Starter may have 1 account
  // at most, which their one account already reaches: the plans row still
  // comes before "all accounts · manage purchase".
  for (final (name, reason, maxSets) in [
    ('Basic', 'BASIC_PLAN', 10),
    ('Basic with a maximum of 1', 'BASIC_PLAN', 1),
    // A trial of Starter: the plan in use cannot hold more accounts.
    ('a Starter trial', 'TRIAL_ONLY', 1),
    ('Starter', 'PLAN_LIMIT', 1),
  ]) {
    testWidgets('one account on $name shows the selector and the plans row',
        (tester) async {
      final api = _Api(
          _sets(1, limit: 1, max: 10, included: 1, bought: 0),
          extraSets: _status(
              included: 1, eligible: false, reason: reason, maxSets: maxSets));
      var plans = 0;
      await _show(tester, api, openPlans: () => plans++);
      expect(_key('profile-account-set-selector'), findsOneWidget);
      expect(_key('profile-account-set-rename'), findsOneWidget);
      expect(findDisplayText('ใช้อยู่ 1 จาก 1 บัญชี'), findsOneWidget);
      expect(find.text('@shop_1'), findsOneWidget);

      await _openPicker(tester);
      expect(find.text('เลือกบัญชี'), findsOneWidget);
      expect(_key('profile-account-set-1'), findsOneWidget);
      expect(_key('profile-account-set-2'), findsNothing);
      expect(_key('profile-account-set-add'), findsNothing);
      expect(_key('profile-account-set-manage'), findsNothing);
      expect(find.textContaining('ครบ 1 บัญชีแล้ว'), findsNothing);
      expect(findDisplayText('สมัคร Pro ขึ้นไปเพื่อซื้อบัญชีเพิ่ม'), findsOneWidget);
      await _tap(tester, _key('profile-account-set-subscribe'));
      expect(plans, 1);
      expect(tester.takeException(), isNull);
    });
  }

  // Owner 2026-12-13: a Business plan given from the admin console (not
  // bought in the store) read "สมัคร Pro ขึ้นไป…" although the member was on
  // Business. A plan in use that may hold more accounts, not paid for,
  // says to buy a plan first.
  for (final (name, maxSets) in [('Business', 6), ('Pro', 2)]) {
    testWidgets('one account on an unpaid $name says to buy a plan first',
        (tester) async {
      final api = _Api(
          _sets(1, limit: 1, max: 10, included: 1, bought: 0),
          extraSets: _status(
              included: 1,
              eligible: false,
              reason: 'TRIAL_ONLY',
              maxSets: maxSets));
      var plans = 0;
      await _show(tester, api, openPlans: () => plans++);
      await _openPicker(tester);
      expect(_key('profile-account-set-add'), findsNothing);
      expect(findDisplayText('สมัคร Pro ขึ้นไปเพื่อซื้อบัญชีเพิ่ม'), findsNothing);
      expect(
          find.descendant(
              of: _key('profile-account-set-subscribe'),
              matching:
                  findDisplayText('ซื้อแพ็กเกจก่อน แล้วซื้อบัญชีเพิ่มได้')),
          findsOneWidget);
      expect(
          find.descendant(
              of: _key('profile-account-set-subscribe'),
              matching: findDisplayText(
                  'แพ็กเกจที่ยังไม่ได้ชำระเงินซื้อบัญชีเพิ่มไม่ได้')),
          findsOneWidget);
      await _tap(tester, _key('profile-account-set-subscribe'));
      expect(plans, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Pro at its maximum of 2 accounts manages the purchase',
      (tester) async {
    final api = _Api(
        _sets(2, limit: 2, max: 10, included: 1, bought: 1),
        extraSets: _status(
            included: 1,
            paid: 1,
            eligible: false,
            reason: 'AT_MAXIMUM',
            maxSets: 2));
    final launched = await _show(tester, api);
    await _openPicker(tester);
    expect(_key('profile-account-set-add'), findsNothing);
    expect(_key('profile-account-set-subscribe'), findsNothing);
    expect(findDisplayText('ครบ 2 บัญชีแล้ว · จัดการการซื้อ'), findsOneWidget);
    await _tap(tester, _key('profile-account-set-manage'));
    expect(launched.single.host, 'play.google.com');
  });

  // Release review 2026-12-10: at the maximum the server lists the lower
  // quantities, and lowering happens in PostDee (Google Play can only
  // cancel), so the last row opens the extra-accounts sheet.
  testWidgets('Business at its maximum lowers the number from the last row',
      (tester) async {
    final api = _Api(
        _sets(6, limit: 6, max: 6, included: 1, bought: 5),
        extraSets: _status(
            included: 1,
            paid: 5,
            eligible: false,
            reason: 'AT_MAXIMUM',
            maxSets: 6));
    final service = StoreExtraAccountSetsService(
      gateway: _Gateway(),
      billingEnabled: true,
      supportsPlatform: true,
      loadStatus: () async => api.extraSets!,
      refreshStatus: () async => api.extraSets!,
      preparePurchase: () async {},
      wait: (_) async {},
    );
    final launched = await _show(tester, api, service: service);
    await _openPicker(tester);
    expect(findDisplayText('ครบ 6 บัญชีแล้ว · จัดการการซื้อ'), findsOneWidget);
    await _tap(tester, _key('profile-account-set-manage'));
    expect(launched, isEmpty);
    expect(_key('extra-account-sets-stepper'), findsOneWidget);
    expect(_textIn(tester, _key('extra-account-sets-quantity')), '5');
    // Nothing above what is paid for, so the stepper only goes down.
    expect(
        tester
            .widget<IconButton>(_key('extra-account-sets-increase'))
            .onPressed,
        isNull);
    expect(
        tester
            .widget<IconButton>(_key('extra-account-sets-decrease'))
            .onPressed,
        isNotNull);
  });

  testWidgets('one account still offers the plans when billing is unknown',
      (tester) async {
    // The billing answer failed, so its reason is unknown; below the most
    // accounts and unable to buy can only mean Basic or a trial.
    final api = _Api(_sets(1, limit: 1, max: 10, included: 1, bought: 0));
    var plans = 0;
    await _show(tester, api, openPlans: () => plans++);
    expect(api.extraSetsCalls, 1);
    expect(_key('profile-account-set-selector'), findsOneWidget);
    await _openPicker(tester);
    await _tap(tester, _key('profile-account-set-subscribe'));
    expect(plans, 1);
  });

  for (final (code, size, scale) in [
    ('th', const Size(320, 700), 2.0),
    ('en', const Size(360, 780), 2.0),
  ]) {
    testWidgets('one Basic account and its plans row fit in $code at ${scale}x',
        (tester) async {
      final api = _Api(
          _sets(1, limit: 1, max: 10, included: 1, bought: 0),
          extraSets: _status(included: 1, eligible: false));
      await _show(tester, api,
          locale: Locale(code), textScale: scale, size: size);
      expect(tester.takeException(), isNull);
      await _openPicker(tester);
      expect(tester.takeException(), isNull);
      if (code == 'en') {
        expect(findDisplayText('Subscribe to Pro or higher to buy more accounts'),
            findsOneWidget);
      }
      await tester.ensureVisible(_key('profile-account-set-subscribe'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('one account that can buy shows the selector and the buy row',
      (tester) async {
    final api = _Api(
        _sets(1, limit: 1, max: 10, included: 1, bought: 0, purchasable: true),
        extraSets: _status(included: 1));
    await _show(tester, api);
    expect(_key('profile-account-set-selector'), findsOneWidget);
    expect(_key('profile-account-set-rename'), findsOneWidget);
    expect(findDisplayText('ใช้อยู่ 1 จาก 1 บัญชี'), findsOneWidget);
    // The summary card is the only connection count; the selector shows
    // which channels are connected as logos instead.
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(_key('profile-account-set-selector-channel-on-TIKTOK'),
        findsOneWidget);
    expect(_key('profile-account-set-selector-channel-off-INSTAGRAM_REELS'),
        findsOneWidget);
    final semantics = tester.ensureSemantics();
    expect(
        tester.getSemantics(_key('profile-account-set-selector')).label,
        contains('เชื่อมต่อแล้ว TikTok'));
    semantics.dispose();
    await _openPicker(tester);
    expect(find.text('เลือกบัญชี'), findsOneWidget);
    expect(findDisplayText('ซื้อบัญชีเพิ่ม'), findsOneWidget);
    // The buy row says what an account holds (owner, 2026-12-13).
    expect(
        find.descendant(
            of: _key('profile-account-set-add'),
            matching:
                findDisplayText('แต่ละบัญชีมีช่องทางและปฏิทินโพสต์ของตัวเอง')),
        findsOneWidget);
    // The chosen account's row is tinted and the channels show which are on.
    expect(_key('account-set-1-channel-on-TIKTOK'), findsOneWidget);
    expect(_key('account-set-1-channel-off-YOUTUBE_SHORTS'), findsOneWidget);
    await _tap(tester, _key('profile-account-set-sheet-close'));
    expect(_key('profile-account-set-sheet'), findsNothing);
  });

  testWidgets('bought accounts are counted and another can be bought',
      (tester) async {
    final api = _Api(
        _sets(4, limit: 4, max: 10, included: 2, bought: 2, purchasable: true),
        extraSets: _status(paid: 2));
    final gateway = _Gateway();
    final service = StoreExtraAccountSetsService(
      gateway: gateway,
      billingEnabled: true,
      supportsPlatform: true,
      loadStatus: () async => api.extraSets!,
      refreshStatus: () async => api.extraSets = _status(paid: 3),
      preparePurchase: () async {},
      wait: (_) async {},
    );
    await _show(tester, api, service: service);
    expect(findDisplayText('ใช้อยู่ 1 จาก 4 บัญชี'), findsOneWidget);
    expect(api.extraSetsCalls, 1);
    // Nothing to warn about while the add-on renews normally.
    expect(find.byKey(const ValueKey('connections-extra-sets-ending')),
        findsNothing);

    await _openPicker(tester);
    for (var n = 1; n <= 4; n++) {
      expect(_key('profile-account-set-locked-$n'), findsNothing);
    }
    await _tap(tester, _key('profile-account-set-add'));
    expect(_key('profile-account-set-sheet'), findsNothing);
    expect(_key('extra-account-sets-sheet'), findsOneWidget);
    // The next quantity up is shown.
    expect(_textIn(tester, _key('extra-account-sets-quantity')), '3');
    api.connections =
        _sets(5, limit: 5, max: 10, included: 2, bought: 3, purchasable: true);
    final calls = api.listCalls;
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(gateway.bought, [_id(3)]);
    expect(_key('extra-account-sets-sheet'), findsNothing);
    expect(find.text('ตอนนี้มี 5 บัญชีแล้ว'), findsOneWidget);
    expect(api.listCalls, calls + 1);
    expect(findDisplayText('ใช้อยู่ 1 จาก 5 บัญชี'), findsOneWidget);
    // The result is a dialog with the success mark; OK closes it.
    await _tap(tester, _key('profile-extra-sets-success-ok'));
    await _openPicker(tester);
    expect(_key('profile-account-set-5'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Opened from the calendar's buy row (owner, 2026-12-13): the purchase
  // sheet opens by itself once the accounts show the member may buy, and
  // only once.
  testWidgets('opened to buy, the purchase sheet opens once the accounts load',
      (tester) async {
    final api = _Api(
        _sets(1, limit: 1, max: 10, included: 1, bought: 0, purchasable: true),
        extraSets: _status(included: 1));
    final service = StoreExtraAccountSetsService(
      gateway: _Gateway(),
      billingEnabled: true,
      supportsPlatform: true,
      loadStatus: () async => api.extraSets!,
      refreshStatus: () async => api.extraSets!,
      preparePurchase: () async {},
      wait: (_) async {},
    );
    await _show(tester, api, service: service, openExtraSets: true);
    expect(_key('extra-account-sets-sheet'), findsOneWidget);
    await _tap(tester, _key('extra-account-sets-close'));
    expect(_key('extra-account-sets-sheet'), findsNothing);
    // The screen itself stays, with the account selector.
    expect(_key('profile-account-set-selector'), findsOneWidget);
    // It opens once: the buy row in the account sheet is the way back.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(_key('extra-account-sets-sheet'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opened to buy by a member who cannot buy, the screen just shows',
      (tester) async {
    final api = _Api(
        _sets(1, limit: 1, max: 10, included: 1, bought: 0),
        extraSets: _status(included: 1, eligible: false));
    await _show(tester, api, openExtraSets: true);
    expect(_key('extra-account-sets-sheet'), findsNothing);
    expect(_key('profile-account-set-selector'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a set chosen in the sheet shows its channels', (tester) async {
    final api = _Api(
        _sets(3,
            limit: 3,
            max: 10,
            included: 1,
            bought: 2,
            purchasable: true,
            withAccounts: {1, 2}),
        extraSets: _status(included: 1, paid: 2));
    await _show(tester, api);
    expect(find.text('@shop_1'), findsOneWidget);
    await _chooseSet(tester, 2);
    expect(_key('profile-account-set-sheet'), findsNothing);
    expect(find.text('@shop_2'), findsOneWidget);
    expect(find.text('@shop_1'), findsNothing);
    expect(
        find.descendant(
            of: _key('profile-account-set-selector'),
            matching: find.text('บัญชี 2')),
        findsOneWidget);
    // Closing the sheet keeps the chosen set.
    await _openPicker(tester);
    await _tap(tester, _key('profile-account-set-sheet-close'));
    expect(find.text('@shop_2'), findsOneWidget);
  });

  testWidgets('a locked set offers to buy an account', (tester) async {
    final api = _Api(
        _sets(4,
            limit: 2,
            max: 10,
            included: 2,
            bought: 0,
            purchasable: true,
            withAccounts: {1, 4}),
        extraSets: _status());
    await _show(tester, api, service: StoreExtraAccountSetsService(
      billingEnabled: false,
      loadStatus: () async => api.extraSets!,
    ));

    // An empty set: buying is the card's button, plans the quiet one.
    await _chooseSet(tester, 3);
    expect(_key('profile-account-set-selected-locked'), findsOneWidget);
    expect(findDisplayText('ซื้อบัญชีเพิ่มเพื่อใช้บัญชีนี้'), findsOneWidget);
    expect(
        findDisplayText(
            'ซื้อบัญชีเพิ่มเพื่อเชื่อม TikTok, YouTube, Instagram, Facebook และ Threads อีกบัญชี'),
        findsOneWidget);
    expect(tester.widget(_key('profile-account-set-locked-add')),
        isA<OutlinedButton>());
    expect(tester.widget(_key('profile-account-set-plans')), isA<TextButton>());

    // A set holding accounts keeps "use this account instead" first.
    await _chooseSet(tester, 4);
    expect(findDisplayText('บัญชีนี้ล็อกอยู่ เพราะเกินจำนวนในแพ็กเกจ'), findsOneWidget);
    expect(
        findDisplayText(
            'ช่องทางในบัญชีนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้ และโพสต์ที่ตั้งเวลาไว้จะไม่ถูกส่ง จนกว่าจะซื้อบัญชีเพิ่ม หรือเลือกใช้บัญชีนี้แทนบัญชีอื่น'),
        findsOneWidget);
    expect(tester.widget(_key('profile-account-set-use')), isA<OutlinedButton>());
    expect(tester.widget(_key('profile-account-set-locked-add')),
        isA<TextButton>());
    expect(tester.widget(_key('profile-account-set-plans')), isA<TextButton>());

    await _tap(tester, _key('profile-account-set-locked-add'));
    expect(_key('extra-account-sets-sheet'), findsOneWidget);
    await _tap(tester, _key('extra-account-sets-close'));
    expect(_key('extra-account-sets-sheet'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ten sets fit a small phone at 2x text; the last row manages',
      (tester) async {
    final api = _Api(
        _sets(10,
            limit: 10,
            max: 10,
            included: 3,
            bought: 7,
            withAccounts: {1, 10}),
        // An older server lists nothing at the maximum: the row manages
        // the purchase in the store.
        extraSets: _status(
            included: 3,
            paid: 7,
            eligible: false,
            reason: 'AT_MAXIMUM',
            listed: const []));
    final launched =
        await _show(tester, api, textScale: 2, size: const Size(360, 780));
    expect(tester.takeException(), isNull);
    await _openPicker(tester);
    expect(tester.takeException(), isNull);
    for (var n = 1; n <= 10; n++) {
      expect(_key('profile-account-set-$n'), findsOneWidget);
    }
    // At the most accounts there is nothing to buy.
    expect(_key('profile-account-set-add'), findsNothing);
    expect(findDisplayText('ครบ 10 บัญชีแล้ว · จัดการการซื้อ'), findsOneWidget);
    await _tap(tester, _key('profile-account-set-10'));
    expect(find.text('@shop_10'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _openPicker(tester);
    await _tap(tester, _key('profile-account-set-manage'));
    expect(launched.single.host, 'play.google.com');
  });

  testWidgets('Basic is offered the plans as the last row', (tester) async {
    final api = _Api(
        _sets(2,
            limit: 1, max: 10, included: 1, bought: 0, withAccounts: {1, 2}),
        extraSets: _status(included: 1, eligible: false));
    var plans = 0;
    await _show(tester, api, openPlans: () => plans++);
    await _openPicker(tester);
    expect(_key('profile-account-set-add'), findsNothing);
    expect(findDisplayText('สมัคร Pro ขึ้นไปเพื่อซื้อบัญชีเพิ่ม'), findsOneWidget);
    await _tap(tester, _key('profile-account-set-subscribe'));
    expect(plans, 1);
  });

  testWidgets('a busy screen keeps the selector closed', (tester) async {
    final api = _Api(_sets(3, limit: 3, max: 10, included: 1, bought: 2),
        extraSets: _status(included: 1, paid: 2));
    await _show(tester, api);
    // The rename sheet marks the screen busy while it is open.
    await _tap(tester, _key('profile-account-set-rename'));
    expect(_key('account-set-rename-sheet'), findsOneWidget);
    final tile = tester.widget<AccountSetSelectorTile>(
        _key('profile-account-set-selector'));
    expect(tile.onTap, isNull);
  });

  for (final (code, size, scale) in [
    ('en', const Size(360, 780), 2.0),
    ('th', const Size(320, 700), 2.0),
    ('vi', const Size(320, 700), 1.5),
  ]) {
    testWidgets('nine sets and the buy row fit in $code at ${scale}x',
        (tester) async {
      final api = _Api(
          _sets(9,
              limit: 9, max: 10, included: 3, bought: 6, purchasable: true),
          extraSets: _status(included: 3, paid: 6));
      await _show(tester, api,
          locale: Locale(code), textScale: scale, size: size);
      expect(tester.takeException(), isNull);
      await _openPicker(tester);
      expect(tester.takeException(), isNull);
      if (code == 'en') {
        expect(findDisplayText('Buy more accounts'), findsOneWidget);
        expect(find.text('Choose account'), findsOneWidget);
      }
      await tester.ensureVisible(_key('profile-account-set-add'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  group('billing notices', () {
    testWidgets('a failed payment points to the store', (tester) async {
      final api = _Api(
          _sets(4, limit: 4, max: 10, included: 2, bought: 2),
          extraSets: _status(paid: 2, subscriptionStatus: 'BILLING_ISSUE'));
      final launched = await _show(tester, api);
      final notice = _key('connections-extra-sets-billing-issue');
      expect(_textIn(tester, notice),
          contains('ร้านค้าแอปเก็บเงินค่าบัญชีที่ซื้อเพิ่มไม่สำเร็จ'));
      await _tap(tester,
          find.descendant(of: notice, matching: find.byType(TextButton)));
      expect(launched.single.host, 'play.google.com');
    });

    // A browser on an iPhone says nothing about where the member paid, so
    // the website opens the store the server names, else Google Play.
    for (final (store, host) in const [
      (null, 'play.google.com'),
      ('PLAY_STORE', 'play.google.com'),
      ('APP_STORE', 'apps.apple.com'),
    ]) {
      testWidgets('the website on an iPhone manages a $store add-on on $host',
          (tester) async {
        useWebLayout();
        final api = _Api(_sets(4, limit: 4, max: 10, included: 2, bought: 2),
            extraSets: _status(
                paid: 2, subscriptionStatus: 'BILLING_ISSUE', store: store));
        final launched = await _show(tester, api);
        await _tap(
            tester,
            find.descendant(
                of: _key('connections-extra-sets-billing-issue'),
                matching: find.byType(TextButton)));
        expect(launched.single.host, host);
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
    }

    testWidgets('the iPhone app still opens Apple\'s own page',
        (tester) async {
      final api = _Api(_sets(4, limit: 4, max: 10, included: 2, bought: 2),
          extraSets: _status(paid: 2, subscriptionStatus: 'BILLING_ISSUE'));
      final launched = await _show(tester, api);
      await _tap(
          tester,
          find.descendant(
              of: _key('connections-extra-sets-billing-issue'),
              matching: find.byType(TextButton)));
      expect(launched.single.host, 'apps.apple.com');
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('an add-on that will not renew names its last day',
        (tester) async {
      final end = DateTime.now().toUtc().add(const Duration(days: 9));
      final api = _Api(_sets(4, limit: 4, max: 10, included: 2, bought: 2),
          extraSets: _status(paid: 2, willRenew: false, periodEnd: end));
      await _show(tester, api);
      expect(_textIn(tester, _key('connections-extra-sets-ending')),
          contains('บัญชีที่ซื้อเพิ่มจะไม่ต่ออายุ ใช้ได้ถึง'));

      // The cleanup warning already says it; one notice per situation.
      api.connections = _sets(4,
          limit: 4,
          max: 10,
          included: 2,
          bought: 2,
          warnings: [
            SocialAccountSetCleanupWarning(
                setNumber: 4,
                reason: SocialAccountSetCleanupReason.extraSetEnded,
                deleteAfter: end),
          ]);
      await tester.pumpWidget(const SizedBox.shrink());
      await _show(tester, api);
      expect(_key('connections-extra-sets-ending'), findsNothing);
      expect(_textIn(tester, _key('connections-cleanup-warning-0')),
          contains('เพราะบัญชีที่ซื้อเพิ่มสิ้นสุดแล้ว'));
    });

    testWidgets('paying on Basic says the accounts cannot be used',
        (tester) async {
      final api = _Api(
          _sets(3, limit: 1, max: 10, included: 1, bought: 0),
          extraSets: _status(
              included: 1, paid: 2, counted: 0, eligible: false));
      await _show(tester, api);
      expect(_textIn(tester, _key('connections-extra-sets-paid-on-basic')),
          contains('คุณยังจ่ายค่าบัญชีที่ซื้อเพิ่ม 2 บัญชี แต่แพ็กเกจ Basic'));
      expect(_textIn(tester, _key('connections-extra-sets-paid-on-basic')),
          contains('สมัคร Pro ขึ้นไปเพื่อใช้ต่อ'));
      expect(_key('connections-extra-sets-above-max'), findsNothing);
      expect(_key('connections-extra-sets-paid-on-plan-limit'), findsNothing);
    });

    testWidgets('paying on Starter says the accounts cannot be used',
        (tester) async {
      // Starter bought accounts before 2026-12-09; it can use none now, and
      // the store still charges until the member lowers or cancels it.
      final api = _Api(
          _sets(3, limit: 1, max: 10, included: 1, bought: 0),
          extraSets: _status(
              included: 1,
              paid: 2,
              counted: 0,
              eligible: false,
              reason: 'PLAN_LIMIT',
              maxSets: 1));
      final launched = await _show(tester, api);
      final notice = _key('connections-extra-sets-paid-on-plan-limit');
      expect(
          _textIn(tester, notice),
          contains(
              'คุณยังจ่ายค่าบัญชีที่ซื้อเพิ่ม 2 บัญชี แต่แพ็กเกจ Starter ใช้บัญชีที่ซื้อเพิ่มไม่ได้ อัปเกรดเป็น Pro ขึ้นไปเพื่อใช้ต่อ หรือยกเลิกในร้านค้าแอป'));
      expect(_key('connections-extra-sets-paid-on-basic'), findsNothing);
      expect(_key('connections-extra-sets-above-max'), findsNothing);
      await _tap(tester,
          find.descendant(of: notice, matching: find.byType(TextButton)));
      expect(launched.single.host, 'play.google.com');
    });

    testWidgets('paying above the most accounts says how many count',
        (tester) async {
      final api = _Api(
          _sets(10, limit: 10, max: 10, included: 3, bought: 7),
          extraSets: _status(
              included: 3,
              paid: 9,
              counted: 7,
              eligible: false,
              reason: 'AT_MAXIMUM'));
      await _show(tester, api);
      expect(
          _textIn(tester, _key('connections-extra-sets-above-max')),
          contains(
              'คุณจ่ายค่าบัญชีที่ซื้อเพิ่ม 9 บัญชี แต่ใช้ได้ 7 บัญชี เพราะมีได้สูงสุด 10 บัญชี'));
      expect(_key('connections-extra-sets-paid-on-basic'), findsNothing);
    });

    // Release review 2026-12-10: Google Play's subscription page can only
    // cancel, so the notice never says to lower the number there.
    testWidgets(
        'paying above the most accounts lowers the number in PostDee when '
        'lower quantities are listed', (tester) async {
      // Business with 5 bought moved to Pro (at most 1 bought): only 1 is
      // listed, below the 5 paid for.
      final api = _Api(
          _sets(2, limit: 2, max: 2, included: 1, bought: 1),
          extraSets: _status(
              included: 1,
              paid: 5,
              counted: 1,
              eligible: false,
              reason: 'AT_MAXIMUM',
              maxSets: 2));
      final gateway = _Gateway();
      final service = StoreExtraAccountSetsService(
        gateway: gateway,
        billingEnabled: true,
        supportsPlatform: true,
        loadStatus: () async => api.extraSets!,
        refreshStatus: () async => api.extraSets!,
        preparePurchase: () async {},
        wait: (_) async {},
      );
      final launched = await _show(tester, api, service: service);
      final notice = _key('connections-extra-sets-above-max');
      final text = _textIn(tester, notice);
      expect(
          text,
          contains(
              'คุณจ่ายค่าบัญชีที่ซื้อเพิ่ม 5 บัญชี แต่ใช้ได้ 1 บัญชี เพราะมีได้สูงสุด 2 บัญชี ลดจำนวนได้ใน PostDee โดยจะเริ่มในรอบบิลถัดไป'));
      expect(text, isNot(contains('ร้านค้าแอป')));
      expect(text, isNot(contains('Google Play')));
      await _tap(tester,
          find.descendant(of: notice, matching: find.byType(TextButton)));
      expect(launched, isEmpty);
      expect(_key('extra-account-sets-sheet'), findsOneWidget);
      expect(_key('extra-account-sets-stepper'), findsOneWidget);
      expect(_textIn(tester, _key('extra-account-sets-quantity')), '1');
    });

    testWidgets(
        'paying above the most accounts says where to cancel when nothing '
        'can be lowered', (tester) async {
      // An older server lists nothing at the maximum.
      final api = _Api(
          _sets(10, limit: 10, max: 10, included: 3, bought: 7),
          extraSets: _status(
              included: 3,
              paid: 9,
              counted: 7,
              eligible: false,
              reason: 'AT_MAXIMUM',
              listed: const []));
      final launched = await _show(tester, api);
      final notice = _key('connections-extra-sets-above-max');
      final text = _textIn(tester, notice);
      expect(
          text,
          contains(
              'หากไม่ต้องการจ่ายต่อ ยกเลิกการสมัครบัญชีที่ซื้อเพิ่มได้ในหน้าการสมัครของ Google Play'));
      expect(text, isNot(contains('ลดจำนวนได้')));
      await _tap(tester,
          find.descendant(of: notice, matching: find.byType(TextButton)));
      expect(launched.single.host, 'play.google.com');
    });

    testWidgets('the cancel notice names the store the accounts were bought in',
        (tester) async {
      final api = _Api(
          _sets(10, limit: 10, max: 10, included: 3, bought: 7),
          extraSets: _status(
              included: 3,
              paid: 9,
              counted: 7,
              eligible: false,
              reason: 'AT_MAXIMUM',
              listed: const [],
              store: 'APP_STORE'));
      await _show(tester, api);
      expect(_textIn(tester, _key('connections-extra-sets-above-max')),
          contains('ในหน้าการสมัครของ App Store'));
    });

    testWidgets('the cancel notice on an iPhone browser names Google Play',
        (tester) async {
      useWebLayout();
      final api = _Api(
          _sets(10, limit: 10, max: 10, included: 3, bought: 7),
          extraSets: _status(
              included: 3,
              paid: 9,
              counted: 7,
              eligible: false,
              reason: 'AT_MAXIMUM',
              listed: const []));
      await _show(tester, api);
      expect(_textIn(tester, _key('connections-extra-sets-above-max')),
          contains('ในหน้าการสมัครของ Google Play'));
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    for (final (code, lower, cancel) in [
      (
        'en',
        'Lower the number in PostDee; it changes at your next renewal.',
        'To stop paying, cancel the extra-accounts subscription in your Google Play subscriptions.'
      ),
      ('vi', 'Hãy giảm số lượng ngay trong PostDee', 'gói đăng ký Google Play'),
      ('tl', 'Bawasan ang bilang sa PostDee', 'subscription mo sa Google Play'),
      ('ja', 'PostDeeで数を減らせます', 'Google Playのサブスクリプション'),
      ('es', 'Reduce el número en PostDee', 'suscripciones de Google Play'),
      ('pt', 'Diminua o número na PostDee', 'assinaturas da Google Play'),
    ]) {
      testWidgets('the paying-above-the-most notice in $code', (tester) async {
        final lowerable = _Api(
            _sets(2, limit: 2, max: 2, included: 1, bought: 1),
            extraSets: _status(
                included: 1,
                paid: 5,
                counted: 1,
                eligible: false,
                reason: 'AT_MAXIMUM',
                maxSets: 2));
        await _show(tester, lowerable, locale: Locale(code));
        expect(_textIn(tester, _key('connections-extra-sets-above-max')),
            contains(lower));
        await tester.pumpWidget(const SizedBox.shrink());
        final cancelOnly = _Api(
            _sets(2, limit: 2, max: 2, included: 1, bought: 1),
            extraSets: _status(
                included: 1,
                paid: 5,
                counted: 1,
                eligible: false,
                reason: 'AT_MAXIMUM',
                maxSets: 2,
                listed: const []));
        await _show(tester, cancelOnly, locale: Locale(code));
        expect(_textIn(tester, _key('connections-extra-sets-above-max')),
            contains(cancel));
      });
    }

    testWidgets('an unreadable billing answer adds no notice',
        (tester) async {
      final api = _Api(_sets(4, limit: 4, max: 10, included: 2, bought: 2));
      await _show(tester, api);
      expect(api.extraSetsCalls, 1);
      expect(find.byWidgetPredicate((widget) =>
          widget.key is ValueKey<String> &&
          (widget.key as ValueKey<String>)
              .value
              .startsWith('connections-extra-sets-')),
          findsNothing);
      expect(_key('profile-account-set-usage'), findsOneWidget);
    });
  });

  for (final (code, words) in [
    ('th', 'เพราะบัญชีที่ซื้อเพิ่มสิ้นสุดแล้ว'),
    ('en', 'because the extra account you bought has ended'),
    ('vi', 'vì tài khoản bạn mua thêm đã kết thúc'),
    ('tl', 'dahil natapos na ang binili mong dagdag na account'),
  ]) {
    testWidgets('the ended extra account warning in $code', (tester) async {
      final api = _Api(_sets(3,
          limit: 2,
          warnings: [
            SocialAccountSetCleanupWarning(
                setNumber: 3,
                reason: SocialAccountSetCleanupReason.extraSetEnded,
                deleteAfter: DateTime.utc(2026, 11, 26, 12)),
          ]));
      // Wide: the channel rows already overflow at 393 dp in Vietnamese and
      // Filipino (older than extra sets, also on the plain screen).
      await _show(tester, api,
          locale: Locale(code), size: const Size(800, 1400));
      final text = _textIn(tester, _key('connections-cleanup-warning-0'));
      expect(text, contains(words));
      expect(text, isNot(matches(RegExp(
          r'postproxy|postpeer|revenuecat', caseSensitive: false))));
    });
  }

  group('copy', () {
    const phrases = <(String, String)>[
      ('เลือกบัญชี', 'Choose account'),
      ('เชื่อมต่อแล้ว 2/4 ช่องทาง', 'Connected 2/4 channels'),
      ('เปลี่ยน', 'Change'),
      ('เชื่อมต่อแล้ว TikTok, YouTube Shorts', 'Channels connected: TikTok, YouTube Shorts'),
      ('ยังไม่ได้เชื่อมช่องทาง', 'No channels connected yet'),
      (
        'เลือกได้เฉพาะบัญชีที่เชื่อมช่องทางแล้ว',
        'Only accounts with a connected channel can be chosen.'
      ),
      ('ใช้อยู่ 2 จาก 3 บัญชี', 'Using 2 of 3 accounts'),
      ('ซื้อบัญชีเพิ่ม', 'Buy more accounts'),
      ('ครบ 10 บัญชีแล้ว · จัดการการซื้อ', 'You have all 10 accounts · Manage purchase'),
      (
        'สมัคร Pro ขึ้นไปเพื่อซื้อบัญชีเพิ่ม',
        'Subscribe to Pro or higher to buy more accounts'
      ),
      (
        'บัญชีนี้ล็อกอยู่ เพราะเกินจำนวนในแพ็กเกจ',
        'This account is locked: your plan covers fewer accounts'
      ),
      ('ซื้อบัญชีเพิ่มเพื่อใช้บัญชีนี้', 'Buy another account to use this one'),
      ('บัญชีนี้ยังใช้ไม่ได้', 'This account cannot be used yet'),
      (
        'ช่องทางในบัญชีนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้ และโพสต์ที่ตั้งเวลาไว้จะไม่ถูกส่ง จนกว่าจะซื้อบัญชีเพิ่ม หรือเลือกใช้บัญชีนี้แทนบัญชีอื่น',
        'Its channels stay connected, but they cannot post and scheduled posts will not be sent until you buy another account or use this account instead of another.'
      ),
      (
        'ช่องทางในบัญชีนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้ และโพสต์ที่ตั้งเวลาไว้จะไม่ถูกส่ง จนกว่าจะเลือกใช้บัญชีนี้แทนบัญชีอื่น',
        'Its channels stay connected, but they cannot post and scheduled posts will not be sent until you use this account instead of another.'
      ),
      (
        'ซื้อบัญชีเพิ่มเพื่อเชื่อม TikTok, YouTube, Instagram, Facebook และ Threads อีกบัญชี',
        'Buy another account to connect another TikTok, YouTube, Instagram, Facebook and Threads.'
      ),
      (
        'บัญชีเพิ่มซื้อได้ในแพ็กเกจ Pro ขึ้นไป แต่ละบัญชีเชื่อม TikTok, YouTube, Instagram, Facebook และ Threads',
        'More accounts can be bought on Pro or higher. Each account connects TikTok, YouTube, Instagram, Facebook and Threads.'
      ),
      ('ใช้บัญชีนี้แทน', 'Use this account instead'),
      (
        'บัญชีนี้ล็อกอยู่ จึงเชื่อมช่องทางเพิ่มไม่ได้ เลือกใช้บัญชีนี้แทนบัญชีอื่นก่อน',
        'This account is locked, so you cannot connect channels to it. Use this account instead of another first.'
      ),
      (
        'ข้อมูลบนหน้านี้เก่าแล้ว กดรีเฟรชแล้วลองอีกครั้ง',
        'This list is out of date. Refresh and try again.'
      ),
      ('เลือกบัญชีที่จะพักไว้', 'Choose which account to pause'),
      (
        'บัญชีที่พักไว้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้ และโพสต์ที่ตั้งเวลาไว้จะไม่ถูกส่ง จนกว่าจะเลือกกลับมาใช้',
        'The paused account stays connected, but it cannot post and its scheduled posts will not be sent until you choose it again.'
      ),
      (
        'เปลี่ยนบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
        'Could not change the account. Please try again.'
      ),
      (
        'ช่องทางใน บัญชี 4 จะถูกตัดการเชื่อมต่อตั้งแต่ 26 พ.ย. 2026 เพราะเกินจำนวนที่แพ็กเกจปัจจุบันใช้ได้ ต่ออายุแพ็กเกจเพื่อเก็บไว้',
        'Channels in Account 4 will be disconnected on 26 Nov 2026 because this account is locked under your current plan. Renew your plan to keep them.'
      ),
      (
        'ช่องทางใน บัญชี 4 หลุดการเชื่อมต่อ และจะถูกนำออกตั้งแต่ 26 พ.ย. 2026 เชื่อมต่ออีกครั้งเพื่อเก็บไว้',
        'Channels in Account 4 lost their connection and will be removed on 26 Nov 2026. Reconnect them to keep them.'
      ),
      (
        'ช่องทางใน บัญชี 4 จะถูกตัดการเชื่อมต่อตั้งแต่ 26 พ.ย. 2026 เพราะบัญชีที่ซื้อเพิ่มสิ้นสุดแล้ว ซื้อบัญชีเพิ่มอีกครั้งเพื่อเก็บไว้',
        'Channels in Account 4 will be disconnected on 26 Nov 2026 because the extra account you bought has ended. Buy it again to keep them.'
      ),
      (
        'จำนวนบัญชีใหม่จะเริ่มในรอบบิลถัดไป',
        'The new number of accounts starts at your next renewal.'
      ),
      ('ตอนนี้มี 5 บัญชีแล้ว', 'You now have 5 accounts.'),
      (
        'ร้านค้าแอปเก็บเงินค่าบัญชีที่ซื้อเพิ่มไม่สำเร็จ กรุณาอัปเดตวิธีชำระเงินในร้านค้าแอป เพื่อให้บัญชีเหล่านี้ใช้ต่อได้',
        'The app store could not take the payment for your extra accounts. Update your payment method there to keep them.'
      ),
      (
        'คุณยังจ่ายค่าบัญชีที่ซื้อเพิ่ม 2 บัญชี แต่แพ็กเกจ Basic ใช้บัญชีที่ซื้อเพิ่มไม่ได้ สมัคร Pro ขึ้นไปเพื่อใช้ต่อ หรือยกเลิกในร้านค้าแอป',
        'You still pay for 2 extra accounts, but the Basic plan cannot use them. Subscribe to Pro or higher to use them, or cancel in the app store.'
      ),
      (
        'คุณยังจ่ายค่าบัญชีที่ซื้อเพิ่ม 2 บัญชี แต่แพ็กเกจ Starter ใช้บัญชีที่ซื้อเพิ่มไม่ได้ อัปเกรดเป็น Pro ขึ้นไปเพื่อใช้ต่อ หรือยกเลิกในร้านค้าแอป',
        'You still pay for 2 extra accounts, but the Starter plan cannot use them. Upgrade to Pro or higher to use them, or cancel in the app store.'
      ),
      (
        'คุณจ่ายค่าบัญชีที่ซื้อเพิ่ม 9 บัญชี แต่ใช้ได้ 7 บัญชี เพราะมีได้สูงสุด 10 บัญชี ลดจำนวนได้ใน PostDee โดยจะเริ่มในรอบบิลถัดไป',
        'You pay for 9 extra accounts but can use 7, because the maximum is 10 accounts. Lower the number in PostDee; it changes at your next renewal.'
      ),
      (
        'คุณจ่ายค่าบัญชีที่ซื้อเพิ่ม 9 บัญชี แต่ใช้ได้ 7 บัญชี เพราะมีได้สูงสุด 10 บัญชี หากไม่ต้องการจ่ายต่อ ยกเลิกการสมัครบัญชีที่ซื้อเพิ่มได้ในหน้าการสมัครของ Google Play',
        'You pay for 9 extra accounts but can use 7, because the maximum is 10 accounts. To stop paying, cancel the extra-accounts subscription in your Google Play subscriptions.'
      ),
      (
        'บัญชีที่ซื้อเพิ่มจะไม่ต่ออายุ ใช้ได้ถึง 12 ธ.ค. 2026',
        'Your extra accounts will not renew. They stay available until 12 Dec 2026.'
      ),
      (
        '4 บัญชี: มากับแพ็กเกจ 1 + ซื้อเพิ่ม 3',
        '4 accounts: 1 with your plan + 3 extra'
      ),
      (
        'เปิดหน้าจัดการแพ็กเกจที่สมัครไม่ได้ กรุณาเปิดจากการตั้งค่าร้านค้าแอป',
        'Could not open subscription management. Open it from your app store settings.'
      ),
      (
        'แต่ละบัญชีมีช่องทาง TikTok, YouTube, Instagram, Facebook และ Threads ได้อย่างละ 1 ช่องทาง',
        'Each account holds one TikTok, one YouTube, one Instagram, one Facebook and one Threads channel.'
      ),
      (
        'โหลดข้อมูลบัญชีไม่สำเร็จ กรุณาลองใหม่',
        'Could not load accounts. Please try again.'
      ),
      (
        'ตัวเลือกนี้ซื้อไม่ได้แล้ว กรุณาเลือกใหม่',
        'This option is no longer available. Please choose again.'
      ),
      (
        'คุณใช้จำนวนบัญชีนี้อยู่แล้ว',
        'You already have this number of accounts.'
      ),
      (
        'อุปกรณ์นี้ยังซื้อผ่านร้านค้าแอปไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป',
        'App store purchases are unavailable on this device. Check your app store settings.'
      ),
      (
        'ยังโหลดราคาไม่ได้ กรุณาลองใหม่',
        'Could not load the price. Please try again.'
      ),
      (
        'PostDee ยังไม่ได้รับข้อมูลการซื้อล่าสุด กด "ตรวจสอบอีกครั้ง" ก่อนซื้อ',
        'PostDee has not received your latest purchase details yet. Tap "Check again" before buying.'
      ),
      (
        'คุณกำลังจ่ายค่าบัญชีที่ซื้อเพิ่มมากกว่า 1 รายการ กรุณายกเลิกรายการที่ไม่ใช้ในร้านค้าแอปก่อน',
        'You are paying for more than one extra-accounts subscription. Cancel the one you do not use in the app store first.'
      ),
      ('กำลังเริ่มการซื้อ กรุณารอสักครู่', 'A purchase is starting. Please wait.'),
      (
        'ร้านค้าแอปรับการซื้อแล้ว แต่ PostDee ยังยืนยันไม่เสร็จ กรุณาตรวจสอบอีกครั้งโดยไม่ต้องซื้อซ้ำ',
        'The app store received your purchase, but PostDee has not confirmed it yet. Check again without buying again.'
      ),
      (
        'ยังซื้อบัญชีเพิ่มไม่ได้ตอนนี้ กรุณาลองใหม่ภายหลัง',
        'More accounts cannot be bought right now. Please try again later.'
      ),
      (
        'บัญชี PostDee นี้กำลังถูกลบ จึงซื้อเพิ่มไม่ได้',
        'This PostDee account is being deleted, so nothing can be bought.'
      ),
      (
        'แพ็กเกจ Basic ซื้อบัญชีเพิ่มไม่ได้ สมัคร Pro ขึ้นไปก่อน',
        'The Basic plan cannot buy more accounts. Subscribe to Pro or higher first.'
      ),
      (
        'แพ็กเกจที่ยังไม่ได้ชำระเงินซื้อบัญชีเพิ่มไม่ได้ สมัคร Pro ขึ้นไปก่อน',
        'A plan you have not paid for cannot buy more accounts. Subscribe to Pro or higher first.'
      ),
      (
        'แพ็กเกจ Starter ซื้อบัญชีเพิ่มไม่ได้ อัปเกรดเป็น Pro ขึ้นไปก่อน',
        'The Starter plan cannot buy more accounts. Upgrade to Pro or higher first.'
      ),
      ('ซื้อบัญชีเพิ่มไม่ได้', 'Cannot buy more accounts'),
      ('ซื้อบัญชีเพิ่มได้ 1 บัญชี', 'Buy up to 1 more account'),
      ('ซื้อบัญชีเพิ่มได้ 5 บัญชี', 'Buy up to 5 more accounts'),
      ('ครบจำนวนสูงสุด 10 บัญชีแล้ว', 'You have the maximum: 10 accounts.'),
      ('กำลังโหลดข้อมูลบัญชี', 'Loading accounts'),
      ('จำนวนที่ซื้อเพิ่ม', 'Extra accounts to buy'),
      ('ลดจำนวน', 'Fewer accounts'),
      ('เพิ่มจำนวน', 'More accounts'),
      ('ซื้อเพิ่ม 3 บัญชี', '3 extra accounts'),
      ('บัญชีที่ 1 (มากับแพ็กเกจ)', 'Account 1 (with your plan)'),
      ('บัญชีที่ 1–2 (มากับแพ็กเกจ)', 'Accounts 1–2 (with your plan)'),
      ('บัญชีที่ 2', 'Account 2'),
      ('บัญชีที่ 4–10 (7 × ฿79.00)', 'Accounts 4–10 (7 × ฿79.00)'),
      ('บัญชีที่ 4–10', 'Accounts 4–10'),
      ('รวม 4 บัญชี', 'Total 4 accounts'),
      ('฿99/เดือน', '฿99/month'),
      ('ยังโหลดราคาไม่ได้', 'Price not loaded'),
      ('ใช้อยู่', 'Current'),
      ('เริ่มในรอบบิลถัดไป', 'Starts at your next renewal'),
      ('ตรวจสอบอีกครั้ง', 'Check again'),
      (
        'โหลดราคาไม่ได้ กรุณาลองใหม่',
        'Could not load prices. Please try again.'
      ),
      ('จัดการ', 'Manage'),
      ('สมัคร', 'Subscribe'),
      ('เปลี่ยนจำนวนบัญชี', 'Change number of accounts'),
      (
        'ต่ออายุอัตโนมัติทุกเดือนจนกว่าคุณจะยกเลิก โดยยกเลิกได้ทุกเมื่อในร้านค้าแอป เพิ่มจำนวนมีผลทันทีและร้านค้าแอปคิดเฉพาะส่วนต่าง ลดจำนวนจะเริ่มในรอบบิลถัดไป',
        'Renews automatically every month until you cancel. Cancel any time in the app store. More accounts start now and the app store charges only the difference; fewer accounts start at your next renewal.'
      ),
      ('จัดการในร้านค้าแอป', 'Manage in the app store'),
      ('ซื้อบัญชีเพิ่ม (รายเดือน)', 'Buy more accounts (monthly)'),
    ];
    final providers = RegExp(r'postproxy|postpeer|revenuecat|gemini|openai',
        caseSensitive: false);

    test('every phrase exists in Thai, English, Vietnamese and Filipino', () {
      for (final (thai, english) in phrases) {
        expect(postDeeTextForLocale('th', thai, english), thai);
        expect(postDeeTextForLocale('en', thai, english), english);
        expect('$thai $english', isNot(matches(providers)));
        // Customer text says "account", never "set".
        expect(thai, isNot(contains('ชุด')));
        expect(english, isNot(matches(RegExp(r'\bsets?\b'))));
        for (final code in ['vi', 'tl', 'fil']) {
          final translated = postDeeTextForLocale(code, thai, english);
          if (english != 'Account 2' &&
              !english.startsWith('Account 1 ') &&
              !english.startsWith('Accounts ')) {
            // Filipino keeps the English word "account" in these labels.
            expect(translated, isNot(english), reason: '$code: $english');
          }
          expect(translated, isNot(matches(providers)));
          expect(translated, isNotEmpty);
          if (code == 'vi') {
            expect(translated, isNot(english), reason: 'vi: $english');
          }
        }
      }
    });

    test('numbers, dates and prices are kept verbatim', () {
      expect(
          postDeeTextForLocale('vi', '', '4 accounts: 1 with your plan + 3 extra'),
          '4 tài khoản: 1 kèm gói + 3 mua thêm');
      expect(postDeeTextForLocale('tl', '', 'You now have 7 accounts.'),
          contains('7 account'));
      expect(
          postDeeTextForLocale('vi', '',
              'You pay for 9 extra accounts but can use 7, because the maximum is 10 accounts. Lower the number in PostDee; it changes at your next renewal.'),
          allOf(contains('9'), contains('7'), contains('10')));
      expect(
          postDeeTextForLocale('ja', '',
              'You pay for 9 extra accounts but can use 7, because the maximum is 10 accounts. To stop paying, cancel the extra-accounts subscription in your App Store subscriptions.'),
          allOf(contains('9'), contains('7'), contains('10'),
              contains('App Store')));
      expect(postDeeTextForLocale('vi', '', 'Accounts 4–10 (7 × ฿79.00)'),
          'Tài khoản 4–10 (7 × ฿79.00)');
      expect(postDeeTextForLocale('tl', '', 'US\$1.99/month'), 'US\$1.99/buwan');
    });
  });
}
