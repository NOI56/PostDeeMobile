import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/line_break_expectations.dart';

// Notification audit 2026-12-22: coming back from TikTok's or Facebook's page
// without finishing said nothing, and a failed link hid every channel behind
// "could not check your channels".
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';

/// YouTube is connected from the start; [connected] is the channel an attempt
/// brought back.
List<SocialConnectionResult> _connections({String? connected}) => [
      for (final platform in const [
        'TIKTOK',
        'YOUTUBE_SHORTS',
        'INSTAGRAM_REELS',
        'FACEBOOK_REELS',
      ])
        SocialConnectionResult(
            platform: platform,
            connected: platform == 'YOUTUBE_SHORTS' || platform == connected,
            displayName: platform == 'YOUTUBE_SHORTS' || platform == connected
                ? 'My shop'
                : null),
    ];

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  List<SocialConnectionResult> connections;
  List<SocialConnectionResult>? afterAttempt;

  /// False answers like an attempt that found no new account.
  bool consumesAttempt = false;
  ApiException? attemptError;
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
    final error = attemptError;
    if (error != null) throw error;
    if (consumesAttempt) connections = afterAttempt ?? connections;
    return SocialConnectionsRefreshResult(
        connections: connections, connectAttemptConsumed: consumesAttempt);
  }

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
          {String? returnTarget, int? setNumber}) async =>
      SocialConnectLinkResult(
          connectUrl: 'https://app.postproxy.dev/connect/$platform',
          nonce: _nonce,
          expiresAt: DateTime.now().add(const Duration(minutes: 10)));

  @override
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async =>
      throw const ApiException('offline');

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

class _RecordingUrlLauncher extends UrlLauncherPlatform {
  final launches = <(String, PreferredLaunchMode)>[];
  bool opens = true;

  @override
  get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add((url, options.mode));
    return opens;
  }
}

Widget _app(_Api api,
    {Locale locale = const Locale('th'), bool webLayout = false}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  final screen = ConnectionsScreen(
    apiClient: api,
    webLayout: webLayout,
    launchConnectUrl: (_) async => true,
  );
  return MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: webLayout
        ? PostDeeLayout.withWebPageFrames(AppTheme.light,
            background: () => AppTheme.screenBackground)
        : AppTheme.light,
    home: webLayout
        ? PostDeeWebFrame(
            maxWidth: double.infinity,
            alignment: AlignmentDirectional.topStart,
            child: screen,
          )
        : screen,
  );
}

Finder _key(String value) => find.byKey(ValueKey(value));

final _notice = _key('profile-platforms-attempt-notice');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Open [platform]'s page through its guide, or Facebook's account type sheet
/// choosing a Page.
Future<void> _connect(WidgetTester tester, String platform) async {
  await _tap(tester, _key('profile-platform-connect-$platform'));
  await _tap(
      tester,
      platform == 'FACEBOOK_REELS'
          ? _key('connect-account-type-page')
          : _key('connect-guide-continue'));
}

/// Connect [platform], leave for its page and come back.
Future<void> _connectAndReturn(WidgetTester tester, String platform) async {
  await _connect(tester, platform);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await tester.pump();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  late UrlLauncherPlatform previousUrlLauncher;

  setUp(() {
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'owner-a', idToken: 'token'));
    previousUrlLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = _RecordingUrlLauncher();
    PostDeeLayout.debugIsWebOverride = false;
  });

  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    UrlLauncherPlatform.instance = previousUrlLauncher;
    PostDeeAuthSessionStore.instance.clear();
  });

  const linkFailed = ApiException('provider said no',
      statusCode: 502, code: 'SOCIAL_CONNECTION_FAILED');

  for (final (platform, label) in const [
    ('TIKTOK', 'TikTok'),
    ('FACEBOOK_REELS', 'Facebook Reels'),
  ]) {
    testWidgets('$label: coming back without finishing says so',
        (tester) async {
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      expect(_notice, findsNothing);

      await _connectAndReturn(tester, platform);

      expect(api.attemptNonces, [_nonce]);
      expect(_notice, findsOneWidget);
      expect(findDisplayText('ยังไม่ได้เชื่อม $label กดเชื่อมต่อเพื่อลองอีกครั้ง'),
          findsOneWidget);
      expect(_key('profile-platform-connect-$platform'), findsOneWidget);
      expect(_key('profile-platform-disconnect-YOUTUBE_SHORTS'), findsOneWidget);

      // Trying again starts clean.
      await _connect(tester, platform);
      expect(_notice, findsNothing);
    });

    testWidgets('$label: a failed link says so and keeps every channel',
        (tester) async {
      final api = _Api(_connections())..attemptError = linkFailed;
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _connectAndReturn(tester, platform);

      expect(findDisplayText('เชื่อม $label ไม่สำเร็จ กดเชื่อมต่อเพื่อลองอีกครั้ง'),
          findsOneWidget);
      expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsNothing);
      expect(_key('profile-platforms-retry'), findsNothing);
      expect(find.textContaining('provider said no'), findsNothing);
      expect(_key('profile-platform-connect-$platform'), findsOneWidget);
      expect(_key('profile-platform-disconnect-YOUTUBE_SHORTS'), findsOneWidget);

      // The attempt was kept, so a refresh can still finish it.
      api
        ..attemptError = null
        ..consumesAttempt = true
        ..afterAttempt = _connections(connected: platform);
      await _tap(tester, _key('profile-platforms-refresh'));
      expect(api.attemptNonces, [_nonce, _nonce]);
      expect(_notice, findsNothing);
      expect(_key('connections-connected-message-$platform'), findsOneWidget);
    });

    testWidgets('$label: a finished connect shows no notice', (tester) async {
      final api = _Api(_connections())
        ..consumesAttempt = true
        ..afterAttempt = _connections(connected: platform);
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _connectAndReturn(tester, platform);

      expect(_key('connections-connected-message-$platform'), findsOneWidget);
      expect(_notice, findsNothing);
    });
  }

  testWidgets('English', (tester) async {
    final api = _Api(_connections());
    await tester.pumpWidget(_app(api, locale: const Locale('en')));
    await tester.pumpAndSettle();
    await _connectAndReturn(tester, 'TIKTOK');
    expect(
        findDisplayText(
            'TikTok is not connected yet. Press Connect to try again.'),
        findsOneWidget);

    api.attemptError = linkFailed;
    await _connectAndReturn(tester, 'TIKTOK');
    expect(
        findDisplayText('Could not connect TikTok. Press Connect to try again.'),
        findsOneWidget);
  });

  testWidgets(
      'website: looking back at the tab says nothing; "Done" shows the notice',
      (tester) async {
    PostDeeLayout.debugIsWebOverride = true;
    final api = _Api(_connections());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _connect(tester, 'TIKTOK');
    await _tap(tester, _key('connect-web-open'));

    Future<void> switchTabAndBack() async {
      for (final state in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    await switchTabAndBack();
    expect(api.attemptNonces, [_nonce]);
    expect(_key('connections-web-waiting'), findsOneWidget);
    expect(_notice, findsNothing);

    await _tap(tester, _key('connections-web-done'));
    expect(_notice, findsOneWidget);
    await switchTabAndBack();
    expect(_notice, findsOneWidget);
  });
}
