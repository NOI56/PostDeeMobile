import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connect_guide_sheet.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';

// Option A of the in-app connect work (owner, 2026-11-27): a guide sheet says
// what happens before the connection page opens, and the seller's own attempt
// ends with a "connected" message when they come back.
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';
const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

List<SocialConnectionResult> _allOff() => [
      for (final platform in _platforms)
        SocialConnectionResult(platform: platform, connected: false),
    ];

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  List<SocialConnectionResult> connections;
  List<SocialConnectionResult>? afterAttempt;
  final linkRequests = <String>[];
  final attemptNonces = <String>[];

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      connections;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      connections;

  @override
  Future<SocialConnectionsRefreshResult> refreshSocialConnectionsWithAttempt(
      {required String nonce}) async {
    attemptNonces.add(nonce);
    connections = afterAttempt ?? connections;
    return SocialConnectionsRefreshResult(
        connections: connections, connectAttemptConsumed: true);
  }

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, int? setNumber}) async {
    linkRequests.add(platform);
    return SocialConnectLinkResult(
        connectUrl: 'https://app.postproxy.dev/connect/$platform',
        nonce: _nonce,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)));
  }

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

Widget _app(_Api api,
    {Locale locale = const Locale('th'), List<Uri>? launches}) {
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
    home: ConnectionsScreen(
      apiClient: api,
      launchConnectUrl: (uri) async {
        launches?.add(uri);
        return true;
      },
    ),
  );
}

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The seller leaves for the connection page and comes back.
Future<void> _leaveAndReturn(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

String _stepText(WidgetTester tester, int number) => tester
    .widget<Text>(find.descendant(
        of: _key('connect-guide-step-$number'), matching: find.byType(Text)).last)
    .data!;

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-a', idToken: 'token')));
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('Connect shows the guide before any link is requested',
      (tester) async {
    final api = _Api(_allOff());
    final launches = <Uri>[];
    await tester.pumpWidget(_app(api, launches: launches));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-TIKTOK'));

    expect(_key('connect-guide-sheet'), findsOneWidget);
    expect(find.text('เชื่อมบัญชี TikTok'), findsOneWidget);
    expect(_stepText(tester, 1), contains('หน้าเชื่อมต่อจะเปิดขึ้นมา'));
    expect(_stepText(tester, 2), contains('TikTok'));
    // Android hands the seller back with the return link.
    expect(_stepText(tester, 3), contains('จะเปิดกลับมาเอง'));
    expect(api.linkRequests, isEmpty);
    expect(launches, isEmpty);

    await _tap(tester, _key('connect-guide-continue'));

    expect(_key('connect-guide-sheet'), findsNothing);
    expect(api.linkRequests, ['TIKTOK']);
    expect(launches.single.toString(),
        'https://app.postproxy.dev/connect/TIKTOK');
    // The guide already explained the page, so no second notice follows.
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('closing the guide starts nothing and leaves the rows usable',
      (tester) async {
    final api = _Api(_allOff());
    final launches = <Uri>[];
    await tester.pumpWidget(_app(api, launches: launches));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
    await _tap(tester, _key('connect-guide-close'));

    expect(_key('connect-guide-sheet'), findsNothing);
    expect(api.linkRequests, isEmpty);
    expect(launches, isEmpty);

    // A swipe-down dismissal behaves the same; the next tap opens the guide
    // again, so nothing was left busy.
    await _tap(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
    expect(_key('connect-guide-sheet'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(_key('connect-guide-sheet'), findsNothing);
    expect(api.linkRequests, isEmpty);

    // Leaving and coming back without an attempt refreshes nothing special.
    await _leaveAndReturn(tester);
    expect(api.attemptNonces, isEmpty);
  });

  testWidgets('each channel names what to do on its own page', (tester) async {
    final api = _Api(_allOff());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    final expected = {
      'YOUTUBE_SHORTS': 'บัญชี Google',
      'INSTAGRAM_REELS': 'บัญชีธุรกิจหรือครีเอเตอร์',
      'FACEBOOK_REELS': 'เลือกเพจ',
    };
    for (final entry in expected.entries) {
      await _tap(tester, _key('profile-platform-connect-${entry.key}'));
      expect(_stepText(tester, 2), contains(entry.value));
      await _tap(tester, _key('connect-guide-close'));
    }
    expect(api.linkRequests, isEmpty);
  });

  testWidgets('coming back connected says so once', (tester) async {
    final api = _Api(_allOff())
      ..afterAttempt = [
        const SocialConnectionResult(
            platform: 'TIKTOK', connected: true, displayName: '@shop'),
        for (final platform in _platforms.skip(1))
          SocialConnectionResult(platform: platform, connected: false),
      ];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-TIKTOK'));
    await _tap(tester, _key('connect-guide-continue'));
    await _leaveAndReturn(tester);

    expect(api.attemptNonces, [_nonce]);
    expect(_key('connections-connected-message-TIKTOK'), findsOneWidget);
    expect(find.text('เชื่อม TikTok แล้ว'), findsOneWidget);
  });

  testWidgets('coming back without connecting shows no connected message',
      (tester) async {
    final api = _Api(_allOff());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-TIKTOK'));
    await _tap(tester, _key('connect-guide-continue'));
    await _leaveAndReturn(tester);

    expect(api.attemptNonces, [_nonce]);
    expect(_key('connections-connected-message-TIKTOK'), findsNothing);
  });

  testWidgets('English, Vietnamese and Filipino carry the guide and message',
      (tester) async {
    const expectations = {
      'en': ('Connect your TikTok account', 'TikTok is now connected'),
      'vi': ('Kết nối tài khoản TikTok', 'Đã kết nối TikTok'),
      'tl': ('Ikonekta ang iyong TikTok account', 'Nakakonekta na ang TikTok'),
    };
    for (final entry in expectations.entries) {
      final api = _Api(_allOff())
        ..afterAttempt = [
          const SocialConnectionResult(platform: 'TIKTOK', connected: true),
          for (final platform in _platforms.skip(1))
            SocialConnectionResult(platform: platform, connected: false),
        ];
      await tester.pumpWidget(_app(api, locale: Locale(entry.key)));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-TIKTOK'));
      expect(find.text(entry.value.$1), findsOneWidget, reason: entry.key);
      await _tap(tester, _key('connect-guide-continue'));
      await _leaveAndReturn(tester);
      expect(find.text(entry.value.$2), findsOneWidget, reason: entry.key);
      ScaffoldMessenger.of(tester.element(find.byType(ConnectionsScreen)))
          .removeCurrentSnackBar();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('without an automatic return the last step asks to come back',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      AppTheme.applyThemeMode(ThemeMode.light);
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('th'),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.light,
        home: const Scaffold(
          body: ConnectGuideSheet(
              platform: SocialPlatform.tiktok, returnsAutomatically: false),
        ),
      ));
      expect(_stepText(tester, 3), contains('กลับมาที่ PostDee'));
      expect(_stepText(tester, 3), isNot(contains('เปิดกลับมาเอง')));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets('the guide fits a 360 dp phone at ${scale}x text',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final api = _Api(_allOff());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(_key('connect-guide-continue'));
      await tester.pumpAndSettle();
      expect(_key('connect-guide-continue').hitTestable(), findsOneWidget);
    });
  }
}
