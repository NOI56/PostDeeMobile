import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/connect_first_guide_store.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';

/// The channels step's "start here" bubble for a seller with nothing
/// connected yet (owner's pick 2026-12-21, option C): the status card turns
/// into a clear "Connect" button and, once per account on the device, a
/// bubble under it says what happens when it is tapped.
const _owner = 'connect-guide-seller';

const _tikTok = [
  SocialConnectionResult(
      platform: 'TIKTOK', connected: true, externalAccountId: 'tiktok-seller'),
];

SubscriptionStatusResult _plan() => SubscriptionStatusResult(
      userId: _owner,
      plan: 'BASIC',
      status: 'ACTIVE',
      monthlyPostLimit: 3,
      usedPostsThisMonth: 0,
      remainingPostsThisMonth: 3,
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
      phoneVerified: true,
      requiresPhoneVerification: false,
    );

class _MemoryGuideStore implements ConnectFirstGuideStore {
  final seen = <String>{};
  final marks = <String>[];

  /// Holds the answer back until completed.
  Completer<void>? gate;

  @override
  Future<bool> hasSeen(String ownerUserId) async {
    await gate?.future;
    return seen.contains(ownerUserId);
  }

  @override
  Future<void> markSeen(String ownerUserId) async {
    marks.add(ownerUserId);
    seen.add(ownerUserId);
  }
}

final _bubble = find.byKey(const ValueKey('uploader-connect-first-guide'));
final _dismiss =
    find.byKey(const ValueKey('uploader-connect-first-guide-dismiss'));
final _connectButton =
    find.byKey(const ValueKey('uploader-channel-status-connect'));
final _status = find.byKey(const ValueKey('uploader-channel-status'));

/// The bubble's sentence as the seller reads it, without the invisible
/// marks that keep words together.
String _body(WidgetTester tester) => tester
    .widget<Text>(
        find.byKey(const ValueKey('uploader-connect-first-guide-body')))
    .data!
    .replaceAll(postDeeWordJoiner, '')
    .replaceAll('\u00A0', ' ');

void main() {
  late _MemoryGuideStore guides;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    final previousStore = debugConnectFirstGuideStoreOverride;
    guides = _MemoryGuideStore();
    debugConnectFirstGuideStoreOverride = guides;
    addTearDown(() => debugConnectFirstGuideStoreOverride = previousStore);
  });

  Future<void> pump(
    WidgetTester tester, {
    UploaderConnectionsLoader? loadConnections,
    Locale locale = const Locale('th'),
    double width = 430,
    double textScale = 1,
    bool settle = true,
  }) async {
    await tester.binding.setSurfaceSize(Size(width, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        locale: locale,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate
        ],
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!),
        home: Scaffold(
            body: UploaderScreen(
          draftStore: TestPublishDraftStore(ownerUserId: _owner),
          enableRevenueCatBilling: false,
          loadSubscription: () async => _plan(),
          loadPostQuota: () async => _plan(),
          loadSocialConnections: loadConnections ?? () async => const [],
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
        ))));
    if (settle) await tester.pumpAndSettle();
  }

  testWidgets(
      'a new account with nothing connected gets a Connect button and the '
      'start-here bubble under it', (tester) async {
    await pump(tester);
    expect(find.byKey(const ValueKey('uploader-step-platforms')),
        findsOneWidget);
    expect(find.text('ยังไม่ได้เชื่อมต่อช่องทาง'), findsOneWidget);
    expect(_connectButton.hitTestable(), findsOneWidget);
    expect(find.descendant(of: _connectButton, matching: find.text('เชื่อมต่อ')),
        findsOneWidget);
    expect(_bubble, findsOneWidget);
    expect(
        find.descendant(
            of: _bubble, matching: findDisplayText('เริ่มตรงนี้ก่อน')),
        findsOneWidget);
    expect(_body(tester), contains('“เชื่อมต่อ”'));
    expect(_body(tester), contains('เข้าสู่ระบบและกดอนุญาต'));
    // The bubble sits right under the card it points at.
    expect(tester.getTopLeft(_bubble).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(_status).dy));
    // Showing it is not the same as reading it.
    expect(guides.marks, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Got it" closes the bubble for good on this device',
      (tester) async {
    await pump(tester);
    await tester.tap(_dismiss);
    await tester.pumpAndSettle();
    expect(_bubble, findsNothing);
    expect(guides.marks, [_owner]);
    // The card keeps its Connect button.
    expect(_connectButton, findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester);
    expect(_bubble, findsNothing);
    expect(_connectButton, findsOneWidget);
  });

  testWidgets('the Connect button opens Connect channels and ends the guide',
      (tester) async {
    await pump(tester);
    await tester.tap(_connectButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ConnectionsScreen), findsOneWidget);
    expect(guides.marks, [_owner]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a tap anywhere on the card still opens Connect channels',
      (tester) async {
    await pump(tester);
    await tester.tap(find.text('ยังไม่ได้เชื่อมต่อช่องทาง'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ConnectionsScreen), findsOneWidget);
    expect(guides.marks, [_owner]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('screen readers hear the card once, as one button',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    expect(
        tester.getSemantics(_status),
        matchesSemantics(
            label: 'ยังไม่ได้เชื่อมต่อช่องทาง',
            hint: 'เชื่อมต่อบัญชีโซเชียลก่อนเริ่มโพสต์',
            isButton: true,
            hasTapAction: true));
    semantics.dispose();
  });

  testWidgets('an account that has seen it gets only the button',
      (tester) async {
    guides.seen.add(_owner);
    await pump(tester);
    expect(_connectButton, findsOneWidget);
    expect(_bubble, findsNothing);
  });

  testWidgets('waits for the seen answer instead of flashing the bubble',
      (tester) async {
    guides
      ..seen.add(_owner)
      ..gate = Completer<void>();
    await pump(tester, settle: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_bubble, findsNothing);
    guides.gate!.complete();
    await tester.pumpAndSettle();
    expect(_bubble, findsNothing);
  });

  testWidgets('a connected channel means no bubble and no Connect button',
      (tester) async {
    await pump(tester, loadConnections: () async => _tikTok);
    expect(_bubble, findsNothing);
    expect(_connectButton, findsNothing);
    expect(guides.marks, isEmpty);
  });

  testWidgets('a failed channel check is not a reason to guide',
      (tester) async {
    await pump(tester,
        loadConnections: () async => throw StateError('offline'));
    expect(_bubble, findsNothing);
    expect(_connectButton, findsNothing);
    expect(find.byKey(const ValueKey('uploader-retry-connections')),
        findsOneWidget);
  });

  testWidgets('a signed-out screen never guides', (tester) async {
    PostDeeAuthSessionStore.instance.clear();
    await pump(tester);
    expect(_bubble, findsNothing);
  });

  for (final (code, title, button, gotIt) in const [
    ('en', 'Start here', 'Connect', 'Got it'),
    ('vi', 'Bắt đầu từ đây', 'Kết nối', 'Đã hiểu'),
    ('tl', 'Magsimula rito', 'Ikonekta', 'OK'),
    ('ja', 'まずはここから', '連携する', '了解'),
    ('es', 'Empieza aquí', 'Conectar', 'Entendido'),
    ('pt', 'Comece aqui', 'Conectar', 'Entendi'),
  ]) {
    testWidgets('reads in $code', (tester) async {
      await pump(tester, locale: Locale(code));
      expect(find.descendant(of: _bubble, matching: findDisplayText(title)),
          findsOneWidget);
      expect(
          find.descendant(of: _connectButton, matching: find.text(button)),
          findsOneWidget);
      expect(find.descendant(of: _dismiss, matching: find.text(gotIt)),
          findsOneWidget);
      // The body names the button by its own label in that language.
      expect(_body(tester), contains(button));
      expect(_body(tester), isNot(contains('เชื่อม')));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('fits a narrow screen with large text', (tester) async {
    await pump(tester, width: 320, textScale: 2);
    expect(_connectButton.hitTestable(), findsOneWidget);
    await tester.ensureVisible(_dismiss);
    await tester.pumpAndSettle();
    expect(_dismiss.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
