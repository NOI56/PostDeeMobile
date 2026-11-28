import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/billing/store_extra_account_sets_service.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_success_mark.dart';

import 'support/line_break_expectations.dart';

// The moment extra accounts are bought on Connect channels: a change that
// starts now gets the success dialog; a change at the next renewal keeps the
// plain message.

const _owner = 'extra-sets-success-owner';
const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('extra-sets-success-capture');
const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

String _id(int boughtSets) => 'postdee_extra_sets_${boughtSets}_monthly';

SocialAccountSet _set(int number, {bool withAccount = false}) =>
    SocialAccountSet(
      setNumber: number,
      locked: false,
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

SocialConnectionList _sets(int limit, {required int bought}) {
  final sets = [for (var n = 1; n <= limit; n++) _set(n, withAccount: n == 1)];
  return SocialConnectionList(
    sets.first.connections,
    multiAccountEnabled: true,
    accountSetLimit: limit,
    accountSetMax: 10,
    accountSets: sets,
    accountSetIncluded: 2,
    accountSetBought: bought,
    extraSetsPurchasable: true,
  );
}

ExtraAccountSetsStatus _status({required int paid}) {
  const included = 2;
  return ExtraAccountSetsStatus.fromJson({
    'status': 'ok',
    'enabled': true,
    'eligible': true,
    'ineligibleReason': null,
    'includedSets': included,
    'boughtSets': paid,
    'paidSets': paid,
    'accountSetLimit': included + paid,
    'maxSets': 10,
    'maxBoughtSets': 10 - included - paid,
    'subscription': paid == 0
        ? null
        : {
            'productId': _id(paid),
            'boughtSets': paid,
            'status': 'ACTIVE',
            'periodEnd': DateTime.utc(2099, 1, 1).toIso8601String(),
            'willRenew': true,
          },
    'products': [
      for (var n = 1; n <= 8; n++)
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
  _Api(this.connections, this.extraSets);

  SocialConnectionList connections;
  ExtraAccountSetsStatus extraSets;
  var listCalls = 0;
  Completer<void>? listGate;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async {
    listCalls++;
    final gate = listGate;
    if (gate != null) await gate.future;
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
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async => extraSets;
}

class _Gateway
    implements RevenueCatBillingGateway, RevenueCatExtraAccountSetsGateway {
  _Gateway({this.active});

  final String? active;
  final bought = <String>[];
  SubscriptionChangeTiming timing = SubscriptionChangeTiming.immediate;
  Completer<void>? purchaseGate;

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
  Future<String?> loadActiveExtraAccountSetsProductId() async => active;
  @override
  Future<SubscriptionChangeTiming> purchaseExtraAccountSets(String productId,
      {required String? expectedCurrentProductId}) async {
    bought.add(productId);
    final gate = purchaseGate;
    if (gate != null) await gate.future;
    return timing;
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));
Finder get _dialog => _key('profile-extra-sets-success-dialog');
Finder get _mark => _key('profile-extra-sets-success-mark');

StoreExtraAccountSetsService _service(
        _Api api, _Gateway gateway, int paidAfter) =>
    StoreExtraAccountSetsService(
      gateway: gateway,
      billingEnabled: true,
      supportsPlatform: true,
      loadStatus: () async => api.extraSets,
      refreshStatus: () async => api.extraSets = _status(paid: paidAfter),
      preparePurchase: () async {},
      wait: (_) async {},
    );

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, _Api api,
    {required StoreExtraAccountSetsService service,
    bool dark = false,
    bool reduceMotion = false,
    Locale locale = const Locale('th')}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  addTearDown(() => AppTheme.applyThemeMode(ThemeMode.light));
  await tester.pumpWidget(RepaintBoundary(
    key: _captureKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: child!),
      home: ConnectionsScreen(
        apiClient: api,
        launchConnectUrl: (_) async => true,
        openPlans: (_) async {},
        extraAccountSetsService: service,
        launchStoreManagement: (_) async => true,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// Opens the purchase sheet from the account picker.
Future<void> _openPurchase(WidgetTester tester) async {
  await _tap(tester, _key('profile-account-set-selector'));
  await _tap(tester, _key('profile-account-set-add'));
  expect(_key('extra-account-sets-sheet'), findsOneWidget);
}

Future<void> _fonts(WidgetTester tester) => tester.runAsync(() async {
      final anuphan = FontLoader('Anuphan');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        anuphan.addFont(
            rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
      }
      await anuphan.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (_directory.isEmpty) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final output = Directory(_directory);
      await output.create(recursive: true);
      await File('${output.path}/$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: _owner, idToken: 'token')));
  tearDown(PostDeeAuthSessionStore.instance.clear);

  testWidgets(
      'accounts that start now get the success dialog, not a plain message',
      (tester) async {
    final api = _Api(_sets(4, bought: 2), _status(paid: 2));
    final gateway = _Gateway(active: _id(2));
    await _show(tester, api, service: _service(api, gateway, 3));
    expect(findDisplayText('ใช้อยู่ 1 จาก 4 บัญชี'), findsOneWidget);
    // Nothing moves on first build.
    expect(tester.binding.hasScheduledFrame, isFalse);

    await _openPurchase(tester);
    api.connections = _sets(5, bought: 3);
    final gate = api.listGate = Completer<void>();
    await tester.tap(_key('extra-account-sets-buy'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(gateway.bought, [_id(3)]);
    // The dialog is the one notice: the old sentence, with the mark, and no
    // plain message beside it.
    expect(_dialog, findsOneWidget);
    expect(find.descendant(of: _dialog, matching: find.byType(PostDeeSuccessMark)),
        findsOneWidget);
    expect(find.text('ตอนนี้มี 5 บัญชีแล้ว'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(
        tester.widget<Text>(find.text('ตอนนี้มี 5 บัญชีแล้ว')).textAlign,
        TextAlign.center);
    // The reload is still out (its spinner turns), so wait a fixed while.
    await tester.pump(const Duration(seconds: 1));

    // The account picker is replaced by the loading state while the
    // connections reload, so the new count simply shows once they are back.
    gate.complete();
    await tester.pumpAndSettle();
    expect(findDisplayText('ใช้อยู่ 1 จาก 5 บัญชี'), findsOneWidget);
    expect(_dialog, findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(api.listCalls, 2);

    await _tap(tester, _key('profile-extra-sets-success-ok'));
    expect(_dialog, findsNothing);
    expect(findDisplayText('ใช้อยู่ 1 จาก 5 บัญชี'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the dialog speaks English', (tester) async {
    final api = _Api(_sets(4, bought: 2), _status(paid: 2));
    final gateway = _Gateway(active: _id(2));
    await _show(tester, api,
        service: _service(api, gateway, 3), locale: const Locale('en'));
    await _openPurchase(tester);
    api.connections = _sets(5, bought: 3);
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(find.text('You now have 5 accounts.'), findsOneWidget);
    expect(
        find.descendant(
            of: _key('profile-extra-sets-success-ok'),
            matching: find.text('OK')),
        findsOneWidget);
  });

  testWidgets('a change at the next renewal keeps the plain message',
      (tester) async {
    final api = _Api(_sets(4, bought: 2), _status(paid: 2));
    final gateway = _Gateway(active: _id(2))
      ..timing = SubscriptionChangeTiming.nextRenewal;
    await _show(tester, api, service: _service(api, gateway, 2));
    await _openPurchase(tester);
    while (tester
            .widget<IconButton>(_key('extra-account-sets-decrease'))
            .onPressed !=
        null) {
      await _tap(tester, _key('extra-account-sets-decrease'));
    }
    expect(_key('extra-account-sets-next-renewal'), findsOneWidget);
    await _tap(tester, _key('extra-account-sets-buy'));
    expect(gateway.bought, [_id(1)]);
    expect(_dialog, findsNothing);
    expect(_mark, findsNothing);
    expect(find.text('จำนวนบัญชีใหม่จะเริ่มในรอบบิลถัดไป'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('reduced motion shows the settled dialog at once',
      (tester) async {
    final api = _Api(_sets(4, bought: 2), _status(paid: 2));
    final gateway = _Gateway(active: _id(2));
    await _show(tester, api,
        service: _service(api, gateway, 3), reduceMotion: true);
    await _openPurchase(tester);
    api.connections = _sets(5, bought: 3);
    await tester.tap(_key('extra-account-sets-buy'));
    await tester.pumpAndSettle();
    expect(_dialog, findsOneWidget);
    expect(_mark, findsOneWidget);
    expect(findDisplayText('ใช้อยู่ 1 จาก 5 บัญชี'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('no dialog for a purchase whose screen has changed account',
      (tester) async {
    final api = _Api(_sets(4, bought: 2), _status(paid: 2));
    final gateway = _Gateway(active: _id(2));
    await _show(tester, api, service: _service(api, gateway, 3));
    await _openPurchase(tester);
    api.connections = _sets(5, bought: 3);
    final gate = gateway.purchaseGate = Completer<void>();
    await tester.tap(_key('extra-account-sets-buy'));
    await tester.pump();
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'someone-else', idToken: 'other'));
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(_dialog, findsNothing);
    expect(find.text('ตอนนี้มี 5 บัญชีแล้ว'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('capture: the dialog with the mark (${dark ? 'dark' : 'light'})',
        (tester) async {
      if (_directory.isNotEmpty) await _fonts(tester);
      final api = _Api(_sets(4, bought: 2), _status(paid: 2));
      final gateway = _Gateway(active: _id(2));
      await _show(tester, api, service: _service(api, gateway, 3), dark: dark);
      await _openPurchase(tester);
      api.connections = _sets(5, bought: 3);
      await _tap(tester, _key('extra-account-sets-buy'));
      expect(_mark, findsOneWidget);
      await _capture(tester, 'dialog-mark-landed-${dark ? 'dark' : 'light'}');
    });
  }
}
