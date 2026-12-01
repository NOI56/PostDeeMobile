import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/billing/paywall_screen.dart';
import 'package:postdee_mobile/features/billing/store_subscription_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: 'paywall-user', idToken: 'dummy-paywall-token',
    ));
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  for (final operation in ['buy', 'restore', 'retry']) {
    testWidgets('$operation closes only its own progress route', (tester) async {
      tester.view.physicalSize = const Size(393, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final navigator = GlobalKey<NavigatorState>();
      final completion = Completer<StoreSubscriptionVerificationResult>();
      final service = _DeferredScreenBillingService(operation, completion);
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        home: PaywallScreen(service: service,
          loadSubscription: () async => _subscription(plan: 'BASIC')),
      ));
      await tester.pumpAndSettle();
      final action = operation == 'buy' ? find.text('สมัคร Pro')
          : operation == 'restore' ? find.text('กู้คืนการซื้อ')
          : find.byKey(const ValueKey('paywall-retry-purchase'));
      await tester.scrollUntilVisible(action, 250);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pump();
      unawaited(navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Unrelated route')),
      )));
      await tester.pump();
      completion.complete(_verifiedSubscription(
        const VerifyStorePurchaseRequest.android(
          productId: 'postdee_pro_monthly', purchaseToken: 'receipt',
        ), plan: 'PRO',
      ));
      await tester.pumpAndSettle();
      expect(find.text('Unrelated route'), findsOneWidget);
      expect(find.textContaining('กำลังเปิดหน้าชำระเงิน'), findsNothing);
      expect(find.textContaining('กำลังตรวจสอบกับร้านค้า'), findsNothing);
      expect(find.textContaining('กำลังตรวจสอบการซื้อ'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('retry handles session rejection and dismisses its progress route', (tester) async {
    final completion = Completer<StoreSubscriptionVerificationResult>();
    await tester.pumpWidget(MaterialApp(home: PaywallScreen(
      service: _DeferredScreenBillingService('retry', completion),
      loadSubscription: () async => _subscription(plan: 'BASIC'),
    )));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('paywall-retry-purchase')));
    await tester.tap(find.byKey(const ValueKey('paywall-retry-purchase')));
    await tester.pump();
    completion.completeError(const AuthSessionChangedException());
    await tester.pumpAndSettle();
    expect(find.text('บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง'), findsOneWidget);
    expect(find.text('กำลังตรวจสอบการซื้อ...'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account replacement suppresses an old purchase callback without popping a new route', (tester) async {
    tester.view.physicalSize = const Size(393, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final sessions = PostDeeAuthSessionStore(initialSession:
      const AuthSession(userId: 'paywall-user', idToken: 'owner-a'));
    final navigator = GlobalKey<NavigatorState>();
    final completion = Completer<StoreSubscriptionVerificationResult>();
    var subscribedCalls = 0;
    await tester.pumpWidget(MaterialApp(navigatorKey: navigator,
      home: PaywallScreen(
        sessionStore: sessions,
        service: _DeferredScreenBillingService('buy', completion),
        onSubscribed: (_) => subscribedCalls += 1,
        loadSubscription: () async => _subscription(plan: 'BASIC'),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('สมัคร Pro'));
    await tester.tap(find.text('สมัคร Pro'));
    await tester.pump();
    unawaited(navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('Next account route')),
    )));
    await tester.pump();
    sessions.signIn(const AuthSession(userId: 'next-owner', idToken: 'owner-b'));
    await tester.pump();
    completion.complete(_verifiedSubscription(
      const VerifyStorePurchaseRequest.android(
        productId: 'postdee_pro_monthly', purchaseToken: 'old-receipt',
      ), plan: 'PRO',
    ));
    await tester.pumpAndSettle();
    expect(subscribedCalls, 0);
    expect(find.text('Next account route'), findsOneWidget);
    expect(find.text('สมัคร Pro สำเร็จ'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('late subscription loading cannot display the previous account plan', (tester) async {
    final sessions = PostDeeAuthSessionStore(initialSession:
      const AuthSession(userId: 'paywall-user', idToken: 'owner-a'));
    final subscription = Completer<SubscriptionStatusResult>();
    await tester.pumpWidget(MaterialApp(home: PaywallScreen(
      sessionStore: sessions,
      service: StoreSubscriptionService(gateway: _FakeStoreBillingGateway(), useRevenueCat: false),
      loadSubscription: () => subscription.future,
    )));
    await tester.pump();
    sessions.signIn(const AuthSession(userId: 'next-owner', idToken: 'owner-b'));
    subscription.complete(_subscription(plan: 'PRO'));
    await tester.pumpAndSettle();
    expect(find.text('แพ็กเกจปัจจุบัน'), findsNothing);
    expect(find.text('บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง'), findsOneWidget);
  });

  testWidgets('unsupported preparation displays a Thai error before store purchase', (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = _FakeRevenueCatBillingGateway();
    var confirmationCalls = 0;
    await tester.pumpWidget(MaterialApp(home: PaywallScreen(
      service: StoreSubscriptionService(
        revenueCatGateway: gateway, useRevenueCat: true,
        prepareSubscriptionPurchase: () async => throw const ApiException(
          'Old protocol', code: 'PURCHASE_READINESS_UNSUPPORTED',
        ),
        loadSubscription: () async { confirmationCalls += 1; return _subscription(plan: 'PRO'); },
      ),
      loadSubscription: () async => _subscription(plan: 'BASIC'),
    )));
    await tester.pumpAndSettle();
    final subscribe = find.widgetWithText(FilledButton, 'สมัคร Pro');
    await tester.ensureVisible(subscribe);
    await tester.pumpAndSettle();
    expect(subscribe.hitTestable(), findsOneWidget);
    await tester.tap(subscribe);
    await tester.pumpAndSettle();
    expect(find.text('ตอนนี้ยังซื้อแพ็กเกจในแอปไม่ได้ กรุณาลองใหม่ภายหลัง'), findsOneWidget);
    expect(gateway.purchaseCalls, 0);
    expect(confirmationCalls, 0);
    expect(find.text('สมัคร Pro สำเร็จ'), findsNothing);
  });

  testWidgets('uses actual store prices instead of fixed Thai prices', (tester) async {
    tester.view.physicalSize = const Size(393, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: PaywallScreen(
      loadSubscription: () async => _subscription(plan: 'BASIC'),
      service: StoreSubscriptionService(gateway: _PricedStoreBillingGateway(),
        useRevenueCat: false))));
    await tester.pumpAndSettle();
    expect(find.text('€5.49/เดือน'), findsOneWidget);
    expect(find.text('€8.49/เดือน'), findsOneWidget);
    expect(find.text('199 ฿/เดือน'), findsNothing);
    expect(find.text('299 ฿/เดือน'), findsNothing);
  });

  testWidgets('shows each paid plan scheduling window', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: PaywallScreen(
            loadSubscription: () async => _subscription(plan: 'BASIC'))));
    await tester.pumpAndSettle();
    final starter = find.text('ตั้งเวลาล่วงหน้า 14 วัน');
    await tester.scrollUntilVisible(starter, 300,
        scrollable: find.byType(Scrollable).first);
    expect(starter, findsOneWidget);
    final pro = find.text('ตั้งเวลาล่วงหน้า 30 วัน');
    await tester.scrollUntilVisible(pro, 300,
        scrollable: find.byType(Scrollable).first);
    expect(pro, findsOneWidget);
    // Caption templates were retired from Create post, so no plan sells them.
    expect(find.textContaining('เทมเพลต', skipOffstage: false), findsNothing);
  });

  testWidgets('shows the shop-link allowance on the matching plan card',
      (tester) async {
    tester.view.physicalSize = const Size(393, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: PaywallScreen(
      loadSubscription: () async => _subscription(plan: 'BASIC'),
      service: StoreSubscriptionService(gateway: _PricedStoreBillingGateway(),
        useRevenueCat: false),
    )));
    await tester.pumpAndSettle();
    for (final entry in {'Basic': 2, 'Starter': 7, 'Pro': 20}.entries) {
      final allowance = find.text('หน้าลิงก์ร้าน: ใส่ได้ ${entry.value} ลิงก์');
      await tester.scrollUntilVisible(allowance, 250,
        scrollable: find.byType(Scrollable).first);
      final card = find.ancestor(of: allowance, matching: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_PlanCard')).first;
      expect(find.descendant(of: card, matching: find.text(entry.key)), findsOneWidget);
    }
    expect(find.text('€5.49/เดือน'), findsOneWidget);
    expect(find.text('€8.49/เดือน'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'default paywall service retains pending purchase across reopening',
      (tester) async {
    tester.view.physicalSize = const Size(393, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final sessionStore = PostDeeAuthSessionStore(
        initialSession: AuthSession.authenticated(
            userId: 'paywall-user', idToken: 'token'));
    final gateway = _FakeStoreBillingGateway();
    var backendAvailable = false;
    final cache = StoreSubscriptionSessionCache(
      sessionStore: sessionStore,
      createService: () => StoreSubscriptionService(
        gateway: gateway,
        useRevenueCat: false,
        loadPurchaseSubscription: () async => _subscription(plan: 'BASIC'),
        verifyPurchase: (request) async {
          if (!backendAvailable) {
            throw const ApiException('Unavailable', statusCode: 503);
          }
          return _verifiedSubscription(request, plan: 'PRO');
        },
      ),
    );
    addTearDown(cache.dispose);
    await expectLater(cache.service.startProSubscription(),
        throwsA(isA<StoreSubscriptionConfirmationPendingException>()));

    Future<void> openPaywall() async {
      await tester.pumpWidget(MaterialApp(
          home: PaywallScreen(
        sessionCache: cache,
        loadSubscription: () async => _subscription(plan: 'BASIC'),
      )));
      await tester.pumpAndSettle();
    }

    await openPaywall();
    expect(find.byKey(const ValueKey('paywall-purchase-awaiting-confirmation')),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await openPaywall();
    expect(find.byKey(const ValueKey('paywall-purchase-awaiting-confirmation')),
        findsOneWidget);
    backendAvailable = true;
    await tester.tap(find.byKey(const ValueKey('paywall-retry-purchase')));
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันการซื้อสำเร็จ'), findsOneWidget);
    expect(gateway.purchaseCalls, 1);
  });

  for (final textScale in [1.0, 2.0]) {
    testWidgets(
        'pending purchase safely rechecks without buying at ${textScale}x text',
        (tester) async {
      tester.view.physicalSize = const Size(393, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final gateway = _FakeStoreBillingGateway();
      var backendAvailable = false;
      var verifiedCallbacks = 0;
      var verifyCalls = 0;
      final service = StoreSubscriptionService(
        gateway: gateway,
        useRevenueCat: false,
        loadPurchaseSubscription: () async => _subscription(plan: 'BASIC'),
        verifyPurchase: (request) async {
          verifyCalls += 1;
          if (!backendAvailable) {
            throw const ApiException('Service Suspended', statusCode: 503);
          }
          return _verifiedSubscription(request, plan: 'PRO');
        },
      );
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: PaywallScreen(
          service: service,
          loadSubscription: () async => _subscription(plan: 'BASIC'),
          onSubscribed: (_) => verifiedCallbacks += 1,
        ),
      ));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('สมัคร Pro'), 400,
          scrollable: find.byType(Scrollable));
      await tester.ensureVisible(find.text('สมัคร Pro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('สมัคร Pro'));
      await tester.pumpAndSettle();

      tester.state<ScrollableState>(find.byType(Scrollable)).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('สมัครไม่สำเร็จ ลองใหม่อีกครั้ง'), findsNothing);
      expect(
          find.byKey(const ValueKey('paywall-purchase-awaiting-confirmation')),
          findsOneWidget);
      expect(verifiedCallbacks, 0);
      await tester.scrollUntilVisible(find.text('สมัคร Starter'), 400,
          scrollable: find.byType(Scrollable));
      expect(
          tester
              .widget<OutlinedButton>(
                  find.widgetWithText(OutlinedButton, 'สมัคร Starter'))
              .onPressed,
          isNull);
      await tester.scrollUntilVisible(find.text('สมัคร Pro'), 400,
          scrollable: find.byType(Scrollable));
      expect(
          tester
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'สมัคร Pro'))
              .onPressed,
          isNull);

      final retry = find.byKey(const ValueKey('paywall-retry-purchase'));
      await tester.scrollUntilVisible(retry, -400,
          scrollable: find.byType(Scrollable));
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(service.hasPendingConfirmation, isTrue);
      expect(verifiedCallbacks, 0);
      expect(gateway.purchaseCalls, 1);
      backendAvailable = true;
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text('ยืนยันการซื้อสำเร็จ'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('paywall-purchase-awaiting-confirmation')),
          findsNothing);
      expect(verifiedCallbacks, 1);
      expect(verifyCalls, 3);
      expect(gateway.purchaseCalls, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shows only paid benefits that are available now',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: PaywallScreen(
          loadSubscription: () async => const SubscriptionStatusResult(
            userId: 'basic-user',
            plan: 'BASIC',
            status: 'ACTIVE',
            canSchedule: false,
            canUseAiCaptions: false,
            canUseAnalytics: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The automatic watermark was retired by the owner on 2026-12-02.
    expect(find.text('ลายน้ำอัตโนมัติ'), findsNothing);
    expect(find.text('AI ตัดต่อ 200 นาที/เดือน'), findsNothing);
    expect(find.textContaining('ตัดคลิปเป็น EP'), findsNothing);
    expect(find.textContaining('เรดาร์แฮชแท็ก'), findsNothing);
    expect(find.textContaining('แจ้งเตือนไวรัล'), findsNothing);
    expect(find.textContaining('ทีมและผู้ช่วย'), findsNothing);
  });

  testWidgets('marks a verified plan as current immediately after purchase',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = StoreSubscriptionService(
      gateway: _FakeStoreBillingGateway(),
      useRevenueCat: false,
      loadPurchaseSubscription: () async => _subscription(plan: 'BASIC'),
      verifyPurchase: (request) async =>
          _verifiedSubscription(request, plan: 'PRO'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PaywallScreen(
          service: service,
          loadSubscription: () async => _subscription(plan: 'BASIC'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final subscribe = find.widgetWithText(FilledButton, 'สมัคร Pro');
    await tester.ensureVisible(subscribe);
    await tester.pumpAndSettle();
    expect(subscribe.hitTestable(), findsOneWidget);
    await tester.tap(subscribe);
    await tester.pumpAndSettle();

    expect(find.text('สมัคร Pro สำเร็จ'), findsOneWidget);
    await tester.tap(find.text('ตกลง'));
    await tester.pumpAndSettle();

    expect(find.text('สมัคร Pro'), findsNothing);
    expect(find.text('สมัคร Starter'), findsOneWidget);
  });

  testWidgets('restores a previous Pro purchase and refreshes the current plan',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final revenueCatGateway = _FakeRevenueCatBillingGateway();
    final service = StoreSubscriptionService(
      revenueCatGateway: revenueCatGateway,
      useRevenueCat: true,
      prepareSubscriptionPurchase: () async {},
      resyncRevenueCatSubscription: () async => 'PRO',
      loadSubscription: () async => _subscription(plan: 'PRO'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PaywallScreen(
          service: service,
          loadSubscription: () async => _subscription(plan: 'BASIC'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
        find.widgetWithText(OutlinedButton, 'กู้คืนการซื้อ'), 400,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'กู้คืนการซื้อ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('กู้คืนการซื้อ'));
    await tester.pumpAndSettle();

    expect(revenueCatGateway.restoreCalls, 1);
    expect(find.text('กู้คืนการซื้อสำเร็จ'), findsOneWidget);
    await tester.tap(find.text('ตกลง'));
    await tester.pumpAndSettle();
    expect(find.text('สมัคร Pro'), findsNothing);
  });

  testWidgets('disables purchases until the current plan is loaded',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final initialSubscription = Completer<SubscriptionStatusResult>();
    final service = StoreSubscriptionService(
      gateway: _FakeStoreBillingGateway(),
      useRevenueCat: false,
      loadPurchaseSubscription: () async => _subscription(plan: 'BASIC'),
      verifyPurchase: (request) async =>
          _verifiedSubscription(request, plan: 'PRO'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PaywallScreen(
          service: service,
          loadSubscription: () => initialSubscription.future,
        ),
      ),
    );
    await tester.pump();
    // Let price/add-on loading update the layout while the plan stays pending.
    await tester.pump();

    await tester.ensureVisible(find.text('สมัคร Pro'));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'สมัคร Pro'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('สมัคร Pro'));
    await tester.pump();
    expect(find.text('กำลังเปิดหน้าชำระเงิน...'), findsNothing);
    await tester.scrollUntilVisible(find.text('กำลังตรวจสอบแพ็กเกจปัจจุบัน...'), -250);
    expect(find.text('กำลังตรวจสอบแพ็กเกจปัจจุบัน...'), findsOneWidget);

    initialSubscription.complete(_subscription(plan: 'BASIC'));
    await tester.pumpAndSettle();

    expect(find.text('แพ็กเกจปัจจุบัน'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'สมัคร Pro'),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('blocks purchase after a plan error and still offers retry',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var loadCalls = 0;
    final service = StoreSubscriptionService(
      revenueCatGateway: _FakeRevenueCatBillingGateway(),
      useRevenueCat: true,
      prepareSubscriptionPurchase: () async {},
      loadSubscription: () async => _subscription(plan: 'PRO'),
      resyncRevenueCatSubscription: () async => 'PRO',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PaywallScreen(
          service: service,
          loadSubscription: () async {
            loadCalls += 1;
            if (loadCalls == 1) throw Exception('subscription unavailable');
            return _subscription(plan: 'BASIC');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'โหลดแพ็กเกจปัจจุบันไม่สำเร็จ กรุณาลองใหม่ก่อนสมัคร หรือกู้คืนการซื้อเดิม',
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('สมัคร Pro'));
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'สมัคร Pro'),
          )
          .onPressed,
      isNull,
    );
    await tester.scrollUntilVisible(find.text('กู้คืนการซื้อ'), 300,
        scrollable: find.byType(Scrollable));
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'กู้คืนการซื้อ'),
          )
          .onPressed,
      isNotNull,
    );

    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('paywall-retry-subscription')), -300,
        scrollable: find.byType(Scrollable));
    final retryButton =
        find.byKey(const ValueKey('paywall-retry-subscription'));
    await Scrollable.ensureVisible(
      tester.element(retryButton),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    expect(retryButton.hitTestable(), findsOneWidget);
    await tester.tap(retryButton);
    await tester.pumpAndSettle();

    expect(loadCalls, 2);
    expect(find.textContaining('โหลดแพ็กเกจปัจจุบันไม่สำเร็จ'), findsNothing);
    await tester.ensureVisible(find.text('สมัคร Pro'));
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'สมัคร Pro'),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets(
      'keeps loading error and retry states usable at 393dp with 200 percent text',
      (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final initialSubscription = Completer<SubscriptionStatusResult>();
    var loadCalls = 0;
    addTearDown(() {
      if (!initialSubscription.isCompleted) {
        initialSubscription.complete(_subscription(plan: 'BASIC'));
      }
    });

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: child!,
        ),
        home: PaywallScreen(
          loadSubscription: () {
            loadCalls += 1;
            return loadCalls == 1
                ? initialSubscription.future
                : Future.value(_subscription(plan: 'BASIC'));
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.text('กำลังตรวจสอบแพ็กเกจปัจจุบัน...'), findsOneWidget);
    expect(tester.takeException(), isNull);

    initialSubscription.completeError(Exception('subscription unavailable'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('โหลดแพ็กเกจปัจจุบันไม่สำเร็จ'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('สมัคร Pro'),
      300,
      scrollable: find.byType(Scrollable),
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'สมัคร Pro'),
          )
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('paywall-retry-subscription')),
      -300,
      scrollable: find.byType(Scrollable),
    );
    final retryButton = find.byKey(
      const ValueKey('paywall-retry-subscription'),
    );
    await tester.ensureVisible(retryButton);
    await tester.pumpAndSettle();
    await tester.tap(retryButton);
    await tester.pumpAndSettle();

    expect(loadCalls, 2);
    expect(find.text('แพ็กเกจปัจจุบัน'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blocks back navigation while a purchase is pending',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final purchase = Completer<StoreSubscriptionVerificationResult>();
    final service = StoreSubscriptionService(
      gateway: _FakeStoreBillingGateway(),
      useRevenueCat: false,
      loadPurchaseSubscription: () async => _subscription(plan: 'BASIC'),
      verifyPurchase: (_) => purchase.future,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PaywallScreen(
          service: service,
          loadSubscription: () async => _subscription(plan: 'BASIC'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final subscribe = find.widgetWithText(FilledButton, 'สมัคร Pro');
    await tester.ensureVisible(subscribe);
    await tester.pumpAndSettle();
    expect(subscribe.hitTestable(), findsOneWidget);
    await tester.tap(subscribe);
    await tester.pump();
    // The store returned the payment; only the receipt check is pending.
    expect(find.text('ชำระเงินแล้ว กำลังยืนยันแพ็กเกจ...'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('ชำระเงินแล้ว กำลังยืนยันแพ็กเกจ...'), findsOneWidget);

    purchase.complete(
      _verifiedSubscription(
        const VerifyStorePurchaseRequest.android(
          productId: 'postdee_pro_monthly',
          purchaseToken: 'pending-purchase-token',
        ),
        plan: 'PRO',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('สมัคร Pro สำเร็จ'), findsOneWidget);
  });

  group('progress text follows the purchase stage', () {
    Widget app(StoreSubscriptionService service,
            {String languageCode = 'th'}) =>
        MaterialApp(
          locale: Locale(languageCode),
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: PostDeeLocalizations.supportedLocales,
          home: PaywallScreen(
            service: service,
            loadSubscription: () async => _subscription(plan: 'BASIC'),
          ),
        );

    Future<void> tapAction(WidgetTester tester, Finder action) async {
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pump();
    }

    for (final english in [false, true]) {
      testWidgets(
          'purchase: opening, paid, then a do-not-buy-again note'
          '${english ? ' (English)' : ''}', (tester) async {
        tester.view.physicalSize = const Size(393, 1500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        String text(String thai, String inEnglish) =>
            english ? inEnglish : thai;
        final storeSheet = Completer<void>();
        final gateway = _StagedRevenueCatGateway(purchase: storeSheet.future);
        var planArrived = false;
        var resyncCalls = 0;
        final service = StoreSubscriptionService(
          revenueCatGateway: gateway,
          useRevenueCat: true,
          prepareSubscriptionPurchase: () async {},
          loadPurchaseSubscription: () async => _subscription(plan: 'BASIC'),
          loadSubscription: () async =>
              _subscription(plan: planArrived ? 'PRO' : 'BASIC'),
          resyncRevenueCatSubscription: () async {
            resyncCalls += 1;
            return 'BASIC';
          },
        );
        await tester.pumpWidget(app(service, languageCode: english ? 'en' : 'th'));
        await tester.pumpAndSettle();

        await tapAction(
            tester, find.text(text('สมัคร Pro', 'Subscribe Pro')));
        final opening = text('กำลังเปิดหน้าชำระเงิน...', 'Opening payment...');
        final paid = text('ชำระเงินแล้ว กำลังยืนยันแพ็กเกจ...',
            'Payment received. Confirming your plan...');
        final slow = text('อาจใช้เวลาสักครู่ ไม่ต้องกดซื้อซ้ำ',
            "This can take a moment. Please don't buy again.");
        expect(find.text(opening), findsOneWidget);
        expect(gateway.purchaseCalls, 1);

        // Back cannot close the dialog while the store sheet is open.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text(opening), findsOneWidget);

        storeSheet.complete();
        await tester.pump();
        expect(find.text(opening), findsNothing);
        expect(find.text(paid), findsOneWidget);
        expect(find.text(slow), findsNothing);
        // A purchase only polls; it never asks the server to resync.
        expect(resyncCalls, 0);

        await tester.pump(const Duration(seconds: 9));
        expect(find.text(paid), findsOneWidget);
        expect(find.text(slow), findsNothing);
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(paid), findsOneWidget);
        expect(find.text(slow), findsOneWidget);

        planArrived = true;
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text(paid), findsNothing);
        expect(find.text(slow), findsNothing);
        expect(find.text(text('สมัคร Pro สำเร็จ', 'Subscribed to Pro')),
            findsOneWidget);
        expect(gateway.purchaseCalls, 1);
        expect(resyncCalls, 0);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a quick confirmation never shows the note', (tester) async {
      tester.view.physicalSize = const Size(393, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = StoreSubscriptionService(
        revenueCatGateway: _StagedRevenueCatGateway(),
        useRevenueCat: true,
        prepareSubscriptionPurchase: () async {},
        loadPurchaseSubscription: () async => _subscription(plan: 'BASIC'),
        loadSubscription: () async => _subscription(plan: 'PRO'),
      );
      await tester.pumpWidget(app(service));
      await tester.pumpAndSettle();

      await tapAction(tester, find.text('สมัคร Pro'));
      await tester.pumpAndSettle();
      expect(find.text('สมัคร Pro สำเร็จ'), findsOneWidget);
      await tester.pump(const Duration(seconds: 11));
      expect(find.text('อาจใช้เวลาสักครู่ ไม่ต้องกดซื้อซ้ำ'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a canceled store sheet closes the dialog without a note',
        (tester) async {
      tester.view.physicalSize = const Size(393, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = StoreSubscriptionService(
        revenueCatGateway: _StagedRevenueCatGateway(
          purchaseError: const StoreSubscriptionPurchaseCancelledException(),
        ),
        useRevenueCat: true,
        prepareSubscriptionPurchase: () async {},
        loadPurchaseSubscription: () async => _subscription(plan: 'BASIC'),
        loadSubscription: () async => throw StateError('must not confirm'),
      );
      await tester.pumpWidget(app(service));
      await tester.pumpAndSettle();

      await tapAction(tester, find.text('สมัคร Pro'));
      await tester.pumpAndSettle();
      expect(find.text('กำลังเปิดหน้าชำระเงิน...'), findsNothing);
      expect(find.text('ชำระเงินแล้ว กำลังยืนยันแพ็กเกจ...'), findsNothing);
      await tester.pump(const Duration(seconds: 11));
      expect(find.text('อาจใช้เวลาสักครู่ ไม่ต้องกดซื้อซ้ำ'), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('restore: checking the store, then updating the plan',
        (tester) async {
      tester.view.physicalSize = const Size(393, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final storeRestore = Completer<void>();
      final resync = Completer<String>();
      final service = StoreSubscriptionService(
        revenueCatGateway:
            _StagedRevenueCatGateway(restore: storeRestore.future),
        useRevenueCat: true,
        loadSubscription: () async => _subscription(plan: 'PRO'),
        resyncRevenueCatSubscription: () => resync.future,
      );
      await tester.pumpWidget(app(service));
      await tester.pumpAndSettle();

      await tapAction(tester, find.text('กู้คืนการซื้อ'));
      expect(find.text('กำลังตรวจสอบกับร้านค้าแอป...'), findsOneWidget);

      storeRestore.complete();
      await tester.pump();
      expect(find.text('กำลังตรวจสอบกับร้านค้าแอป...'), findsNothing);
      expect(find.text('กำลังอัปเดตแพ็กเกจ...'), findsOneWidget);

      resync.complete('PRO');
      await tester.pumpAndSettle();
      expect(find.text('กำลังอัปเดตแพ็กเกจ...'), findsNothing);
      expect(find.text('กู้คืนการซื้อสำเร็จ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

/// A RevenueCat gateway whose store sheet and restore finish when the test
/// says so.
class _StagedRevenueCatGateway implements RevenueCatBillingGateway {
  _StagedRevenueCatGateway({this.purchase, this.purchaseError, this.restore});

  final Future<void>? purchase;
  final Object? purchaseError;
  final Future<void>? restore;
  var purchaseCalls = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds) async =>
      const [];

  @override
  Future<void> buySubscription(String productId) async {
    purchaseCalls += 1;
    await purchase;
    if (purchaseError case final error?) throw error;
  }

  @override
  Future<void> restorePurchases() async => restore;
}

StoreSubscriptionVerificationResult _verifiedSubscription(
  VerifyStorePurchaseRequest request, {
  required String plan,
}) =>
    StoreSubscriptionVerificationResult(
      purchase: StorePurchaseResult(
        provider: 'store',
        platform: request.platform,
        productId: request.productId,
        verifiedAt: DateTime.parse('2026-07-15T00:00:00.000Z'),
        purchaseToken: request.purchaseToken,
        transactionId: request.transactionId,
      ),
      subscription: _subscription(plan: plan),
    );

SubscriptionStatusResult _subscription({required String plan}) =>
    SubscriptionStatusResult(
      userId: 'paywall-user',
      plan: plan,
      status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: plan != 'BASIC',
      canUseAnalytics: plan == 'PRO',
    );

class _PricedStoreBillingGateway extends _FakeStoreBillingGateway {
  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds) async =>
      productIds.map((id) => StoreProductInfo(id: id, title: id, description: '',
        price: id.contains('starter') ? '€5.49' : '€8.49')).toList();
}

class _FakeStoreBillingGateway implements StoreBillingGateway {
  var purchaseCalls = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds) async =>
      const [];

  @override
  Future<StorePurchasePayload> buySubscription(String productId) async {
    purchaseCalls += 1;
    return StorePurchasePayload.android(
      productId: productId,
      purchaseToken: 'paywall-purchase-token',
    );
  }

  @override
  Future<StorePurchasePayload> restoreSubscription(String productId) async =>
      StorePurchasePayload.android(
        productId: productId,
        purchaseToken: 'paywall-restore-token',
      );
}

class _DeferredScreenBillingService extends StoreSubscriptionService {
  _DeferredScreenBillingService(this.operation, this.completion)
      : super(gateway: _FakeStoreBillingGateway(), useRevenueCat: false);
  final String operation;
  final Completer<StoreSubscriptionVerificationResult> completion;

  @override
  bool get supportsUnifiedRestore => true;
  @override
  bool get hasPendingConfirmation => operation == 'retry';
  @override
  Future<StoreSubscriptionVerificationResult> startProSubscription() => completion.future;
  @override
  Future<StoreSubscriptionVerificationResult> restoreSubscription() => completion.future;
  @override
  Future<StoreSubscriptionVerificationResult> retryPendingConfirmation() => completion.future;
}

class _FakeRevenueCatBillingGateway implements RevenueCatBillingGateway {
  var restoreCalls = 0;
  var purchaseCalls = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds) async =>
      const [];

  @override
  Future<void> buySubscription(String productId) async => purchaseCalls += 1;

  @override
  Future<void> restorePurchases() async => restoreCalls += 1;
}
