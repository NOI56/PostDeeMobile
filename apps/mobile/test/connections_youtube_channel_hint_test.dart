import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/youtube_channel_help.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/line_break_expectations.dart';

// Owner report 2026-12-06: a Google account without a YouTube channel can
// approve PostDee, but no YouTube account comes back and the screen said
// nothing. The guide now says a channel is needed, and Connect channels says
// so again, with YouTube's create-channel page, when a YouTube attempt ends
// without an account.
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';

const _hintThai =
    'ยังเชื่อม YouTube ไม่สำเร็จ ถ้าบัญชี Google ที่เลือกยังไม่มีช่อง YouTube ให้สร้างช่องก่อน แล้วกดเชื่อมต่ออีกครั้ง';
const _hintEnglish =
    'YouTube is not connected yet. If the Google account you chose has no YouTube channel, create one first, then connect again.';
const _guideNoteThai =
    'ต้องมีช่อง YouTube ก่อน ถ้าบัญชี Google ยังไม่มีช่อง ให้สร้างช่องใน YouTube ก่อนกดไปต่อ';

List<SocialConnectionResult> _connections({bool youTube = false}) => [
      const SocialConnectionResult(
          platform: 'TIKTOK', connected: true, displayName: 'Engkarat'),
      SocialConnectionResult(
          platform: 'YOUTUBE_SHORTS',
          connected: youTube,
          displayName: youTube ? 'My channel' : null),
      const SocialConnectionResult(
          platform: 'INSTAGRAM_REELS', connected: false),
      const SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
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

final _hint = _key('connections-youtube-channel-hint');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Connect [platform] through its guide (or Facebook's account type sheet,
/// choosing a Page), leave for its page and come back.
Future<void> _connectAndReturn(WidgetTester tester, String platform) async {
  await _tap(tester, _key('profile-platform-connect-$platform'));
  await _tap(
      tester,
      platform == 'FACEBOOK_REELS'
          ? _key('connect-account-type-page')
          : _key('connect-guide-continue'));
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await tester.pump();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  late UrlLauncherPlatform previousUrlLauncher;
  late _RecordingUrlLauncher urlLauncher;

  setUp(() {
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'owner-a', idToken: 'token'));
    previousUrlLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = urlLauncher = _RecordingUrlLauncher();
    PostDeeLayout.debugIsWebOverride = false;
  });

  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    UrlLauncherPlatform.instance = previousUrlLauncher;
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets('the YouTube guide says a channel is needed; others do not',
      (tester) async {
    await tester.pumpWidget(_app(_Api(_connections())));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
    expect(_key('connect-guide-youtube-channel-note'), findsOneWidget);
    expect(findDisplayText(_guideNoteThai), findsOneWidget);
    await _tap(tester, _key('connect-guide-close'));

    await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
    expect(_key('connect-guide-youtube-channel-note'), findsNothing);
  });

  testWidgets(
      'a YouTube attempt that brings back no account says to create a channel',
      (tester) async {
    final api = _Api(_connections());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'YOUTUBE_SHORTS');

    expect(api.attemptNonces, [_nonce]);
    expect(_hint, findsOneWidget);
    expect(findDisplayText(_hintThai), findsOneWidget);
    expect(find.text('สร้างช่อง YouTube'), findsOneWidget);
    // Only the attempt came back empty: the channels stay as they were.
    expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsNothing);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-connect-YOUTUBE_SHORTS'), findsOneWidget);
    expect(_key('connections-connected-message-YOUTUBE_SHORTS'), findsNothing);

    await _tap(tester, _key('connections-youtube-create-channel'));
    expect(urlLauncher.launches, [
      (youTubeCreateChannelUri.toString(), PreferredLaunchMode.inAppBrowserView)
    ]);
    expect(youTubeCreateChannelUri.toString(),
        'https://www.youtube.com/create_channel');

    // With a channel made, the same attempt can still finish, and the
    // hint goes away.
    api
      ..consumesAttempt = true
      ..afterAttempt = _connections(youTube: true);
    await _tap(tester, _key('profile-platforms-refresh'));
    expect(api.attemptNonces, [_nonce, _nonce]);
    expect(_hint, findsNothing);
    expect(_key('connections-connected-message-YOUTUBE_SHORTS'), findsOneWidget);
  });

  testWidgets('the next connect clears the hint', (tester) async {
    final api = _Api(_connections());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _connectAndReturn(tester, 'YOUTUBE_SHORTS');
    expect(_hint, findsOneWidget);

    await _tap(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
    await _tap(tester, _key('connect-guide-continue'));
    expect(_hint, findsNothing);
  });

  testWidgets('a connected YouTube attempt shows no hint', (tester) async {
    final api = _Api(_connections())
      ..consumesAttempt = true
      ..afterAttempt = _connections(youTube: true);
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'YOUTUBE_SHORTS');

    expect(_key('connections-connected-message-YOUTUBE_SHORTS'), findsOneWidget);
    expect(_hint, findsNothing);
  });

  testWidgets('other channels keep their quiet return', (tester) async {
    final api = _Api(_connections());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'FACEBOOK_REELS');

    expect(api.attemptNonces, [_nonce]);
    expect(_hint, findsNothing);
    expect(find.textContaining('YouTube ไม่สำเร็จ'), findsNothing);
  });

  testWidgets(
      'a failed YouTube link keeps the channels and the attempt, and shows the hint',
      (tester) async {
    final api = _Api(_connections())
      ..attemptError = const ApiException('provider said no',
          statusCode: 502, code: 'SOCIAL_CONNECTION_FAILED');
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'YOUTUBE_SHORTS');

    expect(_hint, findsOneWidget);
    expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsNothing);
    expect(_key('profile-platforms-retry'), findsNothing);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(find.textContaining('provider said no'), findsNothing);

    // The attempt was kept, so a later refresh can still finish it.
    api
      ..attemptError = null
      ..consumesAttempt = true
      ..afterAttempt = _connections(youTube: true);
    await _tap(tester, _key('profile-platforms-refresh'));
    expect(api.attemptNonces, [_nonce, _nonce]);
    expect(_hint, findsNothing);
    expect(_key('connections-connected-message-YOUTUBE_SHORTS'), findsOneWidget);
  });

  testWidgets('a failed link on another channel shows no YouTube hint',
      (tester) async {
    final api = _Api(_connections())
      ..attemptError = const ApiException('provider said no',
          statusCode: 502, code: 'SOCIAL_CONNECTION_FAILED');
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    // Instagram and Threads have their own hint
    // (connections_instagram_sign_in_hint_test.dart); Facebook and TikTok say
    // that connecting failed (connections_unfinished_connect_test.dart).
    await _connectAndReturn(tester, 'FACEBOOK_REELS');

    expect(_hint, findsNothing);
    expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsNothing);
  });

  testWidgets('says so when YouTube\'s page cannot open', (tester) async {
    urlLauncher.opens = false;
    await tester.pumpWidget(_app(_Api(_connections())));
    await tester.pumpAndSettle();
    await _connectAndReturn(tester, 'YOUTUBE_SHORTS');

    await _tap(tester, _key('connections-youtube-create-channel'));

    expect(find.text('เปิดหน้าสร้างช่อง YouTube ไม่ได้ กรุณาลองใหม่อีกครั้ง'),
        findsOneWidget);
  });

  testWidgets('English', (tester) async {
    await tester.pumpWidget(
        _app(_Api(_connections()), locale: const Locale('en')));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
    expect(
        findDisplayText(
            'You need a YouTube channel. If your Google account has no channel yet, create one on YouTube before you continue.'),
        findsOneWidget);
    await _tap(tester, _key('connect-guide-continue'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(findDisplayText(_hintEnglish), findsOneWidget);
    expect(find.text('Create a YouTube channel'), findsOneWidget);
  });

  group('website', () {
    setUp(() => PostDeeLayout.debugIsWebOverride = true);

    Future<void> openYouTubeTab(WidgetTester tester) async {
      await _tap(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
      await _tap(tester, _key('connect-guide-continue'));
      await _tap(tester, _key('connect-web-open'));
    }

    Future<void> switchTabAndBack(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    testWidgets('looking back at the tab says nothing; "Done" shows the hint',
        (tester) async {
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await openYouTubeTab(tester);

      // The seller may only have glanced back before finishing there.
      await switchTabAndBack(tester);
      expect(api.attemptNonces, [_nonce]);
      expect(_key('connections-web-waiting'), findsOneWidget);
      expect(_hint, findsNothing);

      await _tap(tester, _key('connections-web-done'));
      expect(api.attemptNonces, [_nonce, _nonce]);
      expect(_hint, findsOneWidget);

      // Coming back from another tab (for example after making a channel
      // there) keeps it while YouTube still has no account.
      await switchTabAndBack(tester);
      expect(api.attemptNonces, hasLength(3));
      expect(_hint, findsOneWidget);

      api
        ..consumesAttempt = true
        ..afterAttempt = _connections(youTube: true);
      await switchTabAndBack(tester);
      expect(_hint, findsNothing);
      expect(
          _key('connections-connected-message-YOUTUBE_SHORTS'), findsOneWidget);
    });

    testWidgets('the Channels page shows the hint and opens a new tab',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api, webLayout: true));
      await tester.pumpAndSettle();
      await openYouTubeTab(tester);

      await _tap(tester, _key('connections-web-done'));

      expect(_hint, findsOneWidget);
      urlLauncher.launches.clear();
      await _tap(tester, _key('connections-youtube-create-channel'));
      expect(urlLauncher.launches.single.$1,
          'https://www.youtube.com/create_channel');
    });
  });
}
