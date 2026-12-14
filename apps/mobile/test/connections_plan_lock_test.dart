import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/shared/postdee_toast.dart';

import 'support/connect_guide.dart';

// Free plan on its own posting service (2026-12-01): Instagram and Facebook
// read `planLocked` for a Basic member, and accounts saved through the other
// plan's service read `reconnectReason: plan_changed`. Connect channels shows
// a lock with the plans instead of Connect, the plan-change note, and, right
// after a purchase, a card explaining why channels are connected again.

const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  List<SocialConnectionResult> connections;
  Object? connectError;
  final connects = <String>[];
  var lists = 0;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async {
    lists += 1;
    return connections;
  }

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      connections;

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, int? setNumber}) async {
    connects.add(platform);
    final error = connectError;
    if (error != null) throw error;
    return SocialConnectLinkResult(
        connectUrl: 'https://app.postproxy.dev/connect/$platform',
        nonce: _nonce,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)));
  }

  @override
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async =>
      throw const ApiException('offline');

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

/// A Basic member's channels while the switch is on: TikTok connected
/// through the free plan's service, YouTube open, Instagram and Facebook
/// locked (Facebook still holds an account from a paid plan that ended).
List<SocialConnectionResult> _basicMember() => const [
      SocialConnectionResult(
          platform: 'TIKTOK',
          connected: true,
          displayName: '@shop',
          connectionId: 'tt-1'),
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(
          platform: 'INSTAGRAM_REELS', connected: false, planLocked: true),
      SocialConnectionResult(
          platform: 'FACEBOOK_REELS',
          connected: true,
          displayName: 'Shop Page',
          connectionId: 'fb-1',
          planLocked: true),
    ];

/// A member who just bought a plan: TikTok was saved through the free
/// plan's service and has to be connected again.
List<SocialConnectionResult> _afterUpgrade({String? reason = 'plan_changed'}) =>
    [
      SocialConnectionResult(
          platform: 'TIKTOK',
          connected: true,
          displayName: '@shop',
          connectionId: 'tt-1',
          reconnectRequired: true,
          reconnectReason: reason),
      const SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      const SocialConnectionResult(
          platform: 'INSTAGRAM_REELS', connected: false),
      const SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
    ];

Widget _app(Widget home, {Locale locale = const Locale('th')}) {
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
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: home,
  );
}

Finder _key(String value) => find.byKey(ValueKey(value));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

Finder _text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') == value,
    description: 'text "$value"');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void _tallView(WidgetTester tester, {Size size = const Size(420, 1400)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-a', idToken: 'token')));
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.dark);
  });

  testWidgets(
      'a locked channel shows the lock and opens the plans instead of '
      'connecting', (tester) async {
    _tallView(tester);
    final api = _Api(_basicMember());
    var plansOpened = 0;
    await tester.pumpWidget(_app(ConnectionsScreen(
      apiClient: api,
      openPlans: (_) async => plansOpened += 1,
      launchConnectUrl: (_) async => true,
    )));
    await tester.pumpAndSettle();

    // Instagram: locked and not connected.
    expect(_key('profile-platform-plan-locked-INSTAGRAM_REELS'), findsOneWidget);
    expect(_key('profile-platform-plan-locked-note-INSTAGRAM_REELS'),
        findsOneWidget);
    expect(_text('ใช้ได้เมื่อสมัครแพ็กเกจ'), findsNWidgets(2));
    expect(_key('profile-platform-connect-INSTAGRAM_REELS'), findsNothing);
    final plans = _key('profile-platform-plan-locked-action-INSTAGRAM_REELS');
    expect(plans, findsOneWidget);
    expect(find.descendant(of: plans, matching: find.text('ดูแพ็กเกจ')),
        findsOneWidget);

    // Facebook: locked but still connected keeps its disconnect action and
    // is never offered a reconnect.
    expect(_key('profile-platform-plan-locked-FACEBOOK_REELS'), findsOneWidget);
    expect(_key('profile-platform-disconnect-FACEBOOK_REELS'), findsOneWidget);
    expect(_key('profile-platform-reconnect-FACEBOOK_REELS'), findsNothing);
    expect(find.text('Shop Page'), findsOneWidget);

    // TikTok and YouTube are untouched.
    expect(_key('profile-platform-plan-locked-TIKTOK'), findsNothing);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-connect-YOUTUBE_SHORTS'), findsOneWidget);
    // A locked Facebook account does not count as able to post.
    expect(_text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);

    final listsBefore = api.lists;
    await _tap(tester, plans);
    expect(plansOpened, 1);
    expect(api.connects, isEmpty);
    // No connect guide opened.
    expect(connectGuideContinue, findsNothing);
    // The channels are read again after the plans close.
    expect(api.lists, greaterThan(listsBefore));
    expect(tester.takeException(), isNull);
  });

  testWidgets('without the new fields every row behaves as before',
      (tester) async {
    _tallView(tester);
    final api = _Api(const [
      SocialConnectionResult(
          platform: 'TIKTOK', connected: true, displayName: '@shop'),
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: false),
      SocialConnectionResult(
          platform: 'FACEBOOK_REELS',
          connected: true,
          displayName: 'Old Page',
          reconnectRequired: true),
    ]);
    await tester.pumpWidget(_app(ConnectionsScreen(
        apiClient: api, showPlanChangeIntro: true)));
    await tester.pumpAndSettle();

    for (final platform in [
      'TIKTOK',
      'YOUTUBE_SHORTS',
      'INSTAGRAM_REELS',
      'FACEBOOK_REELS'
    ]) {
      expect(_key('profile-platform-plan-locked-$platform'), findsNothing);
      expect(_key('profile-platform-plan-locked-action-$platform'),
          findsNothing);
    }
    expect(_key('profile-platform-connect-INSTAGRAM_REELS'), findsOneWidget);
    expect(_key('profile-platform-reconnect-FACEBOOK_REELS'), findsOneWidget);
    // The reconnect note stays today's wording without a reason.
    expect(_text('ต้องเชื่อมต่อใหม่ก่อนโพสต์'), findsOneWidget);
    expect(_text('แพ็กเกจของคุณเปลี่ยนแล้ว เชื่อมต่ออีกครั้งเพื่อโพสต์ต่อ'),
        findsNothing);
    // No plan-changed account: no explanation card even when asked for.
    expect(_key('connections-plan-change-intro'), findsNothing);
  });

  testWidgets(
      'a plan-changed account says the plan changed and reconnects through '
      'the connect flow', (tester) async {
    _tallView(tester);
    final api = _Api(_afterUpgrade());
    await tester.pumpWidget(_app(ConnectionsScreen(
        apiClient: api, launchConnectUrl: (_) async => true)));
    await tester.pumpAndSettle();

    expect(_text('แพ็กเกจของคุณเปลี่ยนแล้ว เชื่อมต่ออีกครั้งเพื่อโพสต์ต่อ'),
        findsOneWidget);
    expect(_text('ต้องเชื่อมต่อใหม่ก่อนโพสต์'), findsNothing);
    // Not opened after a purchase: no card.
    expect(_key('connections-plan-change-intro'), findsNothing);
    final reconnect = _key('profile-platform-reconnect-TIKTOK');
    expect(reconnect, findsOneWidget);
    await tester.ensureVisible(reconnect);
    await tester.pumpAndSettle();
    await tester.tap(reconnect);
    await continueConnectGuide(tester);
    await tester.pumpAndSettle();
    expect(api.connects, ['TIKTOK']);
  });

  testWidgets(
      'a channel that lost its connection reads as reconnect, not a plan '
      'change (2026-12-15)', (tester) async {
    _tallView(tester);
    final api = _Api(_afterUpgrade(reason: 'disconnected'));
    await tester.pumpWidget(_app(ConnectionsScreen(
        apiClient: api, launchConnectUrl: (_) async => true)));
    await tester.pumpAndSettle();

    expect(_text('ต้องเชื่อมต่อใหม่ก่อนโพสต์'), findsOneWidget);
    expect(_text('แพ็กเกจของคุณเปลี่ยนแล้ว เชื่อมต่ออีกครั้งเพื่อโพสต์ต่อ'),
        findsNothing);
    expect(_key('profile-platform-reconnect-required-TIKTOK'), findsOneWidget);
    final reconnect = _key('profile-platform-reconnect-TIKTOK');
    await tester.ensureVisible(reconnect);
    await tester.pumpAndSettle();
    await tester.tap(reconnect);
    await continueConnectGuide(tester);
    await tester.pumpAndSettle();
    expect(api.connects, ['TIKTOK']);
  });

  testWidgets('opened after a purchase it explains at the top, in English too',
      (tester) async {
    _tallView(tester);
    final api = _Api(_afterUpgrade());
    await tester.pumpWidget(_app(
        ConnectionsScreen(apiClient: api, showPlanChangeIntro: true)));
    await tester.pumpAndSettle();

    final card = _key('connections-plan-change-intro');
    expect(card, findsOneWidget);
    expect(_text('เชื่อมช่องทางอีกครั้ง'), findsOneWidget);
    expect(
        _text(
            'แพ็กเกจใหม่ใช้ระบบส่งโพสต์ที่รองรับทุกช่องทาง เชื่อมช่องทางของคุณอีกครั้ง ใช้เวลาไม่กี่วินาที'),
        findsOneWidget);
    // The card sits above the channel list.
    expect(tester.getTopLeft(card).dy,
        lessThan(tester.getTopLeft(_key('profile-platform-reconnect-TIKTOK')).dy));

    // Once every account is connected again the card goes away.
    api.connections = const [
      SocialConnectionResult(
          platform: 'TIKTOK', connected: true, connectionId: 'tt-2'),
    ];
    await _tap(tester, _key('profile-platforms-refresh'));
    expect(card, findsNothing);

    await tester.pumpWidget(_app(
        ConnectionsScreen(
            key: const ValueKey('en'),
            apiClient: _Api(_afterUpgrade()),
            showPlanChangeIntro: true),
        locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(_text('Connect your channels again'), findsOneWidget);
    expect(
        _text(
            'Your new plan posts through a service that supports every channel. Connect your channels again. It only takes a few seconds.'),
        findsOneWidget);
    expect(_text('Your plan changed. Connect again to keep posting.'),
        findsOneWidget);
    for (final provider in ['PostPeer', 'PostProxy']) {
      expect(find.textContaining(provider), findsNothing);
    }
  });

  testWidgets('locked rows read in every interface language', (tester) async {
    _tallView(tester);
    for (final code in ['en', 'vi', 'tl']) {
      await tester.pumpWidget(_app(
          ConnectionsScreen(
              key: ValueKey(code), apiClient: _Api(_basicMember())),
          locale: Locale(code)));
      await tester.pumpAndSettle();
      final note = translatePostDeeEnglish(code, 'Available with a paid plan');
      final plans = translatePostDeeEnglish(code, 'See plans');
      if (code != 'en') {
        expect(note, isNot('Available with a paid plan'), reason: code);
      }
      expect(_text(note), findsNWidgets(2), reason: code);
      expect(
          find.descendant(
              of: _key('profile-platform-plan-locked-action-INSTAGRAM_REELS'),
              matching: find.text(plans)),
          findsOneWidget,
          reason: code);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a connect refused for the plan offers the plans',
      (tester) async {
    _tallView(tester);
    final api = _Api(const [
      SocialConnectionResult(platform: 'TIKTOK', connected: false),
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: false),
      SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
    ])
      ..connectError = const ApiException('This platform needs a paid plan',
          statusCode: 403, code: planPlatformNotIncludedCode);
    var plansOpened = 0;
    await tester.pumpWidget(_app(ConnectionsScreen(
        apiClient: api,
        openPlans: (_) async => plansOpened += 1,
        launchConnectUrl: (_) async => true)));
    await tester.pumpAndSettle();

    // The server now locks Instagram.
    api.connections = _basicMember();
    final connect = _key('profile-platform-connect-INSTAGRAM_REELS');
    await tester.ensureVisible(connect);
    await tester.pumpAndSettle();
    await tester.tap(connect);
    await continueConnectGuide(tester);
    await tester.pumpAndSettle();

    final refusal = _key('connections-plan-locked-refusal');
    expect(refusal, findsOneWidget);
    expect(
        find.descendant(
            of: refusal,
            matching: find.text('ช่องทางนี้ใช้ได้เมื่อสมัครแพ็กเกจ')),
        findsOneWidget);
    // The channels were read again, so the lock shows.
    expect(_key('profile-platform-plan-locked-action-INSTAGRAM_REELS'),
        findsOneWidget);
    await tester.tap(find.descendant(
        of: refusal, matching: find.byType(SnackBarAction)));
    await tester.pumpAndSettle();
    expect(plansOpened, 1);
  });

  testWidgets('the plan refusal toast leaves by itself when not used',
      (tester) async {
    _tallView(tester);
    final api = _Api(const [
      SocialConnectionResult(platform: 'TIKTOK', connected: false),
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: false),
      SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
    ])
      ..connectError = const ApiException('This platform needs a paid plan',
          statusCode: 403, code: planPlatformNotIncludedCode);
    await tester.pumpWidget(_app(ConnectionsScreen(
        apiClient: api,
        openPlans: (_) async {},
        launchConnectUrl: (_) async => true)));
    await tester.pumpAndSettle();

    api.connections = _basicMember();
    final connect = _key('profile-platform-connect-INSTAGRAM_REELS');
    await tester.ensureVisible(connect);
    await tester.pumpAndSettle();
    await tester.tap(connect);
    await continueConnectGuide(tester);
    await tester.pumpAndSettle();

    final refusal = _key('connections-plan-locked-refusal');
    expect(refusal, findsOneWidget);
    await tester.pump(postDeeActionToastDuration);
    await tester.pumpAndSettle();
    expect(refusal, findsNothing);
  });

  group('website', () {
    setUp(() => PostDeeLayout.debugIsWebOverride = true);
    tearDown(() => PostDeeLayout.debugIsWebOverride = null);

    testWidgets('a locked card shows the lock and the plans', (tester) async {
      _tallView(tester, size: const Size(1440, 1200));
      var plansOpened = 0;
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: _Api(_basicMember()),
          webLayout: true,
          openPlans: (_) async => plansOpened += 1)));
      await tester.pumpAndSettle();

      final card = _key('web-channel-card-INSTAGRAM_REELS');
      expect(
          find.descendant(
              of: card,
              matching: _key('profile-platform-plan-locked-INSTAGRAM_REELS')),
          findsOneWidget);
      expect(
          find.descendant(
              of: card, matching: _text('ใช้ได้เมื่อสมัครแพ็กเกจ')),
          findsOneWidget);
      expect(
          find.descendant(
              of: card,
              matching: _key('profile-platform-connect-INSTAGRAM_REELS')),
          findsNothing);
      await _tap(
          tester,
          find.descendant(
              of: card,
              matching: _key(
                  'profile-platform-plan-locked-action-INSTAGRAM_REELS')));
      expect(plansOpened, 1);
      expect(
          find.descendant(
              of: _key('web-channel-card-FACEBOOK_REELS'),
              matching: _key('profile-platform-disconnect-FACEBOOK_REELS')),
          findsOneWidget);
    });

    testWidgets('the plan-change card heads the page', (tester) async {
      _tallView(tester, size: const Size(1440, 1200));
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: _Api(_afterUpgrade()),
          webLayout: true,
          showPlanChangeIntro: true)));
      await tester.pumpAndSettle();
      expect(_key('connections-plan-change-intro'), findsOneWidget);
      expect(
          find.descendant(
              of: _key('web-channel-card-TIKTOK'),
              matching: _text(
                  'แพ็กเกจของคุณเปลี่ยนแล้ว เชื่อมต่ออีกครั้งเพื่อโพสต์ต่อ')),
          findsOneWidget);
    });
  });
}
