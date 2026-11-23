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
import 'package:postdee_mobile/features/platforms/connections_screen.dart';

import 'support/line_break_expectations.dart';

// Paid extra account sets on Connect channels: the "Add a set" chip, the
// summary line, the locked-set offer, the billing notices and the cleanup
// reason. With the new fields absent the screen stays exactly as before.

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
}) {
  final bought = counted ?? paid;
  final maxBought = 10 - included - bought;
  return ExtraAccountSetsStatus.fromJson({
    'status': 'ok',
    'enabled': true,
    'eligible': eligible,
    'ineligibleReason': eligible ? null : reason,
    'includedSets': included,
    'boughtSets': bought,
    'paidSets': paid,
    'accountSetLimit': included + bought,
    'maxSets': 10,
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
          },
    'products': [
      for (var n = 1; n <= 9 && included + n <= 10; n++)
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
      openPlans: (_) async {},
      extraAccountSetsService: service,
      launchStoreManagement: (uri) async {
        launched.add(uri);
        return true;
      },
    ),
  ));
  await tester.pumpAndSettle();
  return launched;
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: _owner, idToken: 'token')));
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('switched off, the screen and its requests stay as before',
      (tester) async {
    final api = _Api(_sets(3, limit: 2), extraSets: _status());
    await _show(tester, api);
    expect(_key('profile-account-set-3'), findsOneWidget);
    expect(_key('profile-account-set-add'), findsNothing);
    expect(_key('connections-extra-sets-summary'), findsNothing);
    expect(find.textContaining('ซื้อเพิ่ม'), findsNothing);
    // Nothing about bought sets is even asked for.
    expect(api.extraSetsCalls, 0);

    await _tap(tester, _key('profile-account-set-3'));
    expect(find.text('ใช้ได้ในแพ็กเกจ Business'), findsOneWidget);
    expect(
        find.text(
            'อัปเกรดเพื่อเชื่อมอีกชุด ทั้ง TikTok, YouTube, Instagram และ Facebook'),
        findsOneWidget);
    expect(tester.widget(_key('profile-account-set-plans')),
        isA<OutlinedButton>());
    expect(_key('profile-account-set-locked-add'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bought sets are summed up and another can be added',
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
    expect(findDisplayText('4 ชุด: ในแพ็กเกจ 2 + ซื้อเพิ่ม 2'), findsOneWidget);
    for (var n = 1; n <= 4; n++) {
      expect(_key('profile-account-set-locked-$n'), findsNothing);
    }
    expect(api.extraSetsCalls, 1);
    // Nothing to warn about while the add-on renews normally.
    expect(find.byKey(const ValueKey('connections-extra-sets-ending')),
        findsNothing);

    await _tap(tester, _key('profile-account-set-add'));
    expect(_key('extra-account-sets-sheet'), findsOneWidget);
    expect(_textIn(tester, _key('extra-account-sets-option-2')),
        contains('ใช้อยู่'));
    api.connections =
        _sets(5, limit: 5, max: 10, included: 2, bought: 3, purchasable: true);
    final calls = api.listCalls;
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(gateway.bought, [_id(3)]);
    expect(_key('extra-account-sets-sheet'), findsNothing);
    expect(find.text('ตอนนี้มี 5 ชุดแล้ว'), findsOneWidget);
    expect(api.listCalls, calls + 1);
    expect(_key('profile-account-set-5'), findsOneWidget);
    expect(findDisplayText('5 ชุด: ในแพ็กเกจ 2 + ซื้อเพิ่ม 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no summary while no bought set counts', (tester) async {
    final api = _Api(
        _sets(3, limit: 2, max: 10, included: 2, bought: 0, purchasable: true),
        extraSets: _status());
    await _show(tester, api);
    expect(_key('connections-extra-sets-summary'), findsNothing);
    expect(_key('profile-account-set-add'), findsOneWidget);
  });

  testWidgets('a locked set offers to add a set', (tester) async {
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

    // An empty set: adding a set is the card's button, plans the quiet one.
    await _tap(tester, _key('profile-account-set-3'));
    expect(find.text('ใช้ได้ในแพ็กเกจ Business'), findsOneWidget);
    expect(
        find.text(
            'เพิ่มชุดหรืออัปเกรดเพื่อเชื่อมอีกชุด ทั้ง TikTok, YouTube, Instagram และ Facebook'),
        findsOneWidget);
    expect(tester.widget(_key('profile-account-set-locked-add')),
        isA<OutlinedButton>());
    expect(tester.widget(_key('profile-account-set-plans')), isA<TextButton>());

    // A set holding accounts keeps "use this set instead" first.
    await _tap(tester, _key('profile-account-set-4'));
    expect(find.text('ชุดนี้เกินแพ็กเกจ'), findsOneWidget);
    expect(
        find.text(
            'บัญชีในชุดนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้จนกว่าจะเพิ่มชุด อัปเกรด หรือเลือกใช้ชุดนี้แทนชุดอื่น'),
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

  testWidgets('ten sets fit a small phone at 2x text', (tester) async {
    final api = _Api(
        _sets(10,
            limit: 10,
            max: 10,
            included: 3,
            bought: 7,
            withAccounts: {1, 10}),
        extraSets: _status(included: 3, paid: 7, eligible: false, reason: 'AT_MAXIMUM'));
    await _show(tester, api, textScale: 2, size: const Size(360, 780));
    expect(tester.takeException(), isNull);
    for (var n = 1; n <= 10; n++) {
      expect(_key('profile-account-set-$n'), findsOneWidget);
    }
    // At the most sets there is nothing to add.
    expect(_key('profile-account-set-add'), findsNothing);
    expect(_key('connections-extra-sets-summary'), findsOneWidget);
    await _tap(tester, _key('profile-account-set-10'));
    expect(find.text('@shop_10'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nine sets and the add chip fit at 2x text in English',
      (tester) async {
    final api = _Api(
        _sets(9, limit: 9, max: 10, included: 3, bought: 6, purchasable: true),
        extraSets: _status(included: 3, paid: 6));
    await _show(tester, api,
        locale: const Locale('en'),
        textScale: 2,
        size: const Size(360, 780));
    expect(find.text('Add a set'), findsOneWidget);
    expect(findDisplayText('9 sets: 3 in plan + 6 extra'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('billing notices', () {
    testWidgets('a failed payment points to the store', (tester) async {
      final api = _Api(
          _sets(4, limit: 4, max: 10, included: 2, bought: 2),
          extraSets: _status(paid: 2, subscriptionStatus: 'BILLING_ISSUE'));
      final launched = await _show(tester, api);
      final notice = _key('connections-extra-sets-billing-issue');
      expect(_textIn(tester, notice),
          contains('ร้านค้าเก็บเงินค่าชุดที่ซื้อเพิ่มไม่สำเร็จ'));
      await _tap(tester,
          find.descendant(of: notice, matching: find.byType(TextButton)));
      expect(launched.single.host, 'play.google.com');
    });

    testWidgets('an add-on that will not renew names its last day',
        (tester) async {
      final end = DateTime.now().toUtc().add(const Duration(days: 9));
      final api = _Api(_sets(4, limit: 4, max: 10, included: 2, bought: 2),
          extraSets: _status(paid: 2, willRenew: false, periodEnd: end));
      await _show(tester, api);
      expect(_textIn(tester, _key('connections-extra-sets-ending')),
          contains('ชุดที่ซื้อเพิ่มจะไม่ต่ออายุ ใช้ได้ถึง'));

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
          contains('เพราะชุดที่ซื้อเพิ่มสิ้นสุดแล้ว'));
    });

    testWidgets('paying on Basic says the sets cannot be used',
        (tester) async {
      final api = _Api(
          _sets(3, limit: 1, max: 10, included: 1, bought: 0),
          extraSets: _status(
              included: 1, paid: 2, counted: 0, eligible: false));
      await _show(tester, api);
      expect(_textIn(tester, _key('connections-extra-sets-paid-on-basic')),
          contains('คุณยังจ่ายค่าชุดที่ซื้อเพิ่ม 2 ชุด แต่แพ็กเกจ Basic'));
      expect(_key('connections-extra-sets-above-max'), findsNothing);
    });

    testWidgets('paying above the most sets says how many count',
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
      expect(_textIn(tester, _key('connections-extra-sets-above-max')),
          contains('คุณจ่ายค่าชุดที่ซื้อเพิ่ม 9 ชุด แต่ใช้ได้ 7 ชุด เพราะมีได้สูงสุด 10 ชุด'));
      expect(_key('connections-extra-sets-paid-on-basic'), findsNothing);
    });

    testWidgets('an unreadable billing answer adds no notice',
        (tester) async {
      final api = _Api(_sets(4, limit: 4, max: 10, included: 2, bought: 2));
      await _show(tester, api);
      expect(api.extraSetsCalls, 1);
      expect(find.byWidgetPredicate((widget) =>
          widget.key is ValueKey<String> &&
          (widget.key as ValueKey<String>)
              .value
              .startsWith('connections-extra-sets-') &&
          (widget.key as ValueKey<String>).value != 'connections-extra-sets-summary'),
          findsNothing);
      expect(_key('connections-extra-sets-summary'), findsOneWidget);
    });
  });

  for (final (code, words) in [
    ('th', 'เพราะชุดที่ซื้อเพิ่มสิ้นสุดแล้ว'),
    ('en', 'because the extra set you bought has ended'),
    ('vi', 'vì bộ bạn mua thêm đã kết thúc'),
    ('tl', 'dahil natapos na ang binili mong dagdag na set'),
  ]) {
    testWidgets('the ended extra set warning in $code', (tester) async {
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
      ('เพิ่มชุด', 'Add a set'),
      ('เพิ่มชุดเพื่อใช้บัญชีนี้', 'Add a set to use this account'),
      (
        'บัญชีในชุดนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้จนกว่าจะเพิ่มชุด อัปเกรด หรือเลือกใช้ชุดนี้แทนชุดอื่น',
        'Its accounts stay connected but cannot post until you add a set, upgrade or use this set instead of another.'
      ),
      (
        'เพิ่มชุดหรืออัปเกรดเพื่อเชื่อมอีกชุด ทั้ง TikTok, YouTube, Instagram และ Facebook',
        'Add a set or upgrade to connect another set of TikTok, YouTube, Instagram and Facebook.'
      ),
      (
        'ช่องทางใน บัญชี 4 จะถูกยกเลิกการเชื่อมต่อตั้งแต่ 26 พ.ย. 2026 เพราะชุดที่ซื้อเพิ่มสิ้นสุดแล้ว ซื้อชุดเพิ่มอีกครั้งเพื่อเก็บไว้',
        'Channels in Account 4 will be disconnected from 26 Nov 2026 because the extra set you bought has ended. Add the set again to keep them.'
      ),
      (
        'จำนวนชุดใหม่จะเริ่มในรอบบิลถัดไป',
        'The new number of sets starts at your next renewal.'
      ),
      ('ตอนนี้มี 5 ชุดแล้ว', 'You now have 5 sets.'),
      (
        'ร้านค้าเก็บเงินค่าชุดที่ซื้อเพิ่มไม่สำเร็จ กรุณาอัปเดตวิธีชำระเงินในร้านค้า เพื่อให้ชุดเหล่านี้ใช้ต่อได้',
        'The store could not take the payment for your extra sets. Update your payment method in the store to keep them.'
      ),
      (
        'คุณยังจ่ายค่าชุดที่ซื้อเพิ่ม 2 ชุด แต่แพ็กเกจ Basic ใช้ชุดเพิ่มไม่ได้ สมัครแพ็กเกจเพื่อใช้ต่อ หรือยกเลิกในร้านค้า',
        'You still pay for 2 extra sets, but the Basic plan cannot use them. Subscribe to a plan to use them, or cancel in the store.'
      ),
      (
        'คุณจ่ายค่าชุดที่ซื้อเพิ่ม 9 ชุด แต่ใช้ได้ 7 ชุด เพราะมีได้สูงสุด 10 ชุด ลดจำนวนได้ในร้านค้า',
        'You pay for 9 extra sets but can use 7, because the most is 10 sets. You can lower the number in the store.'
      ),
      (
        'ชุดที่ซื้อเพิ่มจะไม่ต่ออายุ ใช้ได้ถึง 12 ธ.ค. 2026',
        'Your extra sets will not renew. They stay available until 12 Dec 2026.'
      ),
      ('4 ชุด: ในแพ็กเกจ 2 + ซื้อเพิ่ม 2', '4 sets: 2 in plan + 2 extra'),
      (
        'เปิดหน้าจัดการการสมัครไม่ได้ กรุณาเปิดจากการตั้งค่าร้านค้า',
        'Could not open subscription management. Open it from your store settings.'
      ),
      ('เพิ่มชุดบัญชี', 'Add account sets'),
      (
        'แต่ละชุดเชื่อม TikTok, YouTube, Instagram และ Facebook ได้อย่างละ 1 บัญชี',
        'Each set connects one TikTok, YouTube, Instagram and Facebook account.'
      ),
      (
        'โหลดชุดบัญชีไม่สำเร็จ กรุณาลองใหม่',
        'Could not load account sets. Please try again.'
      ),
      (
        'ตัวเลือกนี้ซื้อไม่ได้แล้ว กรุณาเลือกใหม่',
        'This option is no longer available. Please choose again.'
      ),
      ('คุณใช้จำนวนชุดนี้อยู่แล้ว', 'You already have this number of sets.'),
      (
        'อุปกรณ์นี้ยังซื้อผ่านร้านค้าไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้า',
        'Store purchases are unavailable on this device. Check your store settings.'
      ),
      (
        'ยังโหลดราคาจากร้านค้าไม่ได้ กรุณาลองใหม่',
        'Could not load the store price. Please try again.'
      ),
      (
        'ข้อมูลในร้านค้ายังไม่ตรงกับ PostDee กรุณาตรวจสอบอีกครั้งก่อนซื้อ',
        'The store and PostDee do not match yet. Check again before buying.'
      ),
      (
        'มีการสมัครชุดบัญชีเพิ่มมากกว่า 1 รายการในร้านค้า กรุณายกเลิกรายการที่ไม่ใช้ในร้านค้าก่อน',
        'More than one extra set subscription is active in the store. Cancel the one you do not use in the store first.'
      ),
      ('กำลังเริ่มการซื้อ กรุณารอสักครู่', 'A purchase is starting. Please wait.'),
      (
        'ร้านค้ารับการซื้อแล้ว แต่ PostDee ยังยืนยันไม่เสร็จ กรุณาตรวจสอบอีกครั้งโดยไม่ต้องซื้อซ้ำ',
        'The store received your purchase, but PostDee has not confirmed it yet. Check again without buying again.'
      ),
      (
        'ยังซื้อชุดเพิ่มไม่ได้ตอนนี้ กรุณาลองใหม่ภายหลัง',
        'Extra sets cannot be bought right now. Please try again later.'
      ),
      (
        'บัญชีนี้กำลังถูกลบ จึงซื้อเพิ่มไม่ได้',
        'This account is being deleted, so nothing can be bought.'
      ),
      (
        'แพ็กเกจ Basic ซื้อชุดเพิ่มไม่ได้ สมัครแพ็กเกจก่อนแล้วกลับมาเพิ่มชุด',
        'The Basic plan cannot add sets. Subscribe to a plan first, then add sets.'
      ),
      (
        'ช่วงทดลองใช้ยังซื้อชุดเพิ่มไม่ได้ สมัครแพ็กเกจก่อนแล้วกลับมาเพิ่มชุด',
        'Sets cannot be added during a trial. Subscribe to a plan first, then add sets.'
      ),
      ('คุณมีครบ 10 ชุดแล้ว', 'You already have the most sets: 10.'),
      ('ซื้อเพิ่ม 1 ชุด', '1 extra set'),
      ('ซื้อเพิ่ม 3 ชุด', '3 extra sets'),
      ('กำลังโหลดชุดบัญชี', 'Loading account sets'),
      ('รวม 4 ชุด', 'Total 4 sets'),
      ('฿99/เดือน', '฿99/month'),
      ('ยังไม่มีราคาในร้านค้า', 'No store price yet'),
      ('ใช้อยู่', 'Current'),
      ('เริ่มในรอบบิลถัดไป', 'Starts at your next renewal'),
      ('ตรวจสอบอีกครั้ง', 'Check again'),
      (
        'โหลดราคาจากร้านค้าไม่ได้ กรุณาลองใหม่',
        'Could not load prices from the store. Please try again.'
      ),
      ('จัดการ', 'Manage'),
      ('สมัคร', 'Subscribe'),
      ('เปลี่ยนจำนวนชุด', 'Change number of sets'),
      (
        'ต่ออายุอัตโนมัติทุกเดือนจนกว่าจะยกเลิก ยกเลิกได้ทุกเมื่อในร้านค้า เพิ่มจำนวนมีผลทันทีและร้านค้าคิดเฉพาะส่วนต่าง ลดจำนวนจะเริ่มในรอบบิลถัดไป',
        'Renews every month until you cancel. Cancel any time in the store. More sets start now and the store charges only the difference; fewer sets start at your next renewal.'
      ),
      ('จัดการการสมัครในร้านค้า', 'Manage subscription in the store'),
    ];
    final providers = RegExp(r'postproxy|postpeer|revenuecat|gemini|openai',
        caseSensitive: false);

    test('every phrase exists in Thai, English, Vietnamese and Filipino', () {
      for (final (thai, english) in phrases) {
        expect(postDeeTextForLocale('th', thai, english), thai);
        expect(postDeeTextForLocale('en', thai, english), english);
        expect('$thai $english', isNot(matches(providers)));
        for (final code in ['vi', 'tl', 'fil']) {
          final translated = postDeeTextForLocale(code, thai, english);
          expect(translated, isNot(english), reason: '$code: $english');
          expect(translated, isNot(matches(providers)));
          expect(translated, isNotEmpty);
        }
      }
    });

    test('numbers, dates and prices are kept verbatim', () {
      expect(postDeeTextForLocale('vi', '', '4 sets: 2 in plan + 2 extra'),
          '4 bộ: 2 trong gói + 2 mua thêm');
      expect(postDeeTextForLocale('tl', '', 'You now have 7 sets.'),
          contains('7 set'));
      expect(
          postDeeTextForLocale('vi', '',
              'You pay for 9 extra sets but can use 7, because the most is 10 sets. You can lower the number in the store.'),
          allOf(contains('9'), contains('7'), contains('10')));
      expect(postDeeTextForLocale('tl', '', 'US\$1.99/month'), 'US\$1.99/buwan');
    });
  });
}
