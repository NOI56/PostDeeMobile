import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/web/web_channels_page.dart';
import 'package:postdee_mobile/features/web/web_home_page.dart';
import 'package:postdee_mobile/features/web/web_posts_page.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/web_home_posts_harness.dart';

/// Home's connect buttons on the website (competitor study 2026-12-22, Home 3
/// and "12 งานแรก" 8): a button that names one channel opens the Channels
/// page and starts that channel's own connect, exactly as its card's button
/// there would, instead of leaving the member to find the card and press
/// connect again.
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';
final _now = DateTime(2026, 11, 29, 9);

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  /// What the Channels page reads.
  List<SocialConnectionResult> connections;
  final linkRequests = <String>[];
  final linkSets = <int?>[];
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
  Future<SocialConnectionsRefreshResult> refreshSocialConnectionsWithAttempt(
          {required String nonce}) async =>
      SocialConnectionsRefreshResult(
          connections: connections, connectAttemptConsumed: true);

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, int? setNumber}) async {
    linkRequests.add(platform);
    linkSets.add(setNumber);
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

class _RecordingUrlLauncher extends UrlLauncherPlatform {
  final launches = <String>[];

  @override
  get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add(url);
    return true;
  }
}

CalendarPostResult _post(String id) => CalendarPostResult(
      id: id,
      caption: 'Caption $id',
      videoS3Key: 'uploads/$id.mp4',
      platforms: const ['TIKTOK'],
      status: 'PUBLISHED',
      createdAt: _now.subtract(const Duration(days: 1)),
      publishedAt: _now.subtract(const Duration(days: 1)),
      userId: webTestOwner,
    );

const _connected = SocialConnectionResult(
    platform: 'TIKTOK', connected: true, displayName: '@minashop');

List<SocialConnectionResult> _withYouTubeOff() => const [
      _connected,
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(
          platform: 'INSTAGRAM_REELS', connected: true, displayName: 'mina'),
      SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: true, displayName: 'Mina'),
    ];

/// Home and the Channels page as the shell holds them: both built, one on
/// screen, and `open` switching between them.
class _Pages extends StatefulWidget {
  const _Pages({required this.api, required this.log});

  final _Api api;
  final WebScopeLog log;

  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  var destination = WebDestination.home;

  void open(WebDestination next) {
    widget.log.opened.add(next);
    setState(() => destination = next);
  }

  @override
  Widget build(BuildContext context) {
    final s = WebShellScope.of(context);
    return WebShellScope(
      destination: destination,
      wide: s.wide,
      ownerUserId: s.ownerUserId,
      displayName: s.displayName,
      email: s.email,
      subscription: s.subscription,
      calendarRefreshToken: s.calendarRefreshToken,
      linkSessionGeneration: s.linkSessionGeneration,
      composerOpen: s.composerOpen,
      connectionsOpen: s.connectionsOpen,
      isDeletingAccount: s.isDeletingAccount,
      languageController: s.languageController,
      themeController: s.themeController,
      loadSubscription: s.loadSubscription,
      loadRecentPosts: s.loadRecentPosts,
      loadHomeDrafts: s.loadHomeDrafts,
      loadHomeClipGroups: s.loadHomeClipGroups,
      loadHomeScheduledPosts: s.loadHomeScheduledPosts,
      loadScheduledPosts: s.loadScheduledPosts,
      loadCalendarPosts: s.loadCalendarPosts,
      loadSocialConnections: s.loadSocialConnections,
      phoneScreenKey: s.phoneScreenKey,
      open: open,
      openComposer: s.openComposer,
      resumeDraft: s.resumeDraft,
      postAgain: s.postAgain,
      openPostDetail: s.openPostDetail,
      openPostDetailById: s.openPostDetailById,
      openNotifications: s.openNotifications,
      openConnections: s.openConnections,
      openSupportChat: s.openSupportChat,
      openTemplates: s.openTemplates,
      pushPage: s.pushPage,
      refreshSubscription: s.refreshSubscription,
      deleteAccount: s.deleteAccount,
      signOut: s.signOut,
      sendEmailVerification: s.sendEmailVerification,
      refreshEmailVerification: s.refreshEmailVerification,
      runNativePhoneAuthOperation: s.runNativePhoneAuthOperation,
      child: IndexedStack(
        sizing: StackFit.expand,
        index: destination == WebDestination.channels ? 1 : 0,
        children: [
          WebHomePage(
            loadLinkProfile: () async => null,
            loadServiceStatus: () async => const [],
            now: () => _now,
          ),
          WebChannelsPage(apiClient: widget.api),
        ],
      ),
    );
  }
}

/// Home on screen, reading [home] for its channels card while the Channels
/// page reads [api].
Future<void> _pump(
  WidgetTester tester,
  _Api api, {
  WebScopeLog? log,
  List<SocialConnectionResult>? home,
  Locale locale = const Locale('en'),
}) async {
  useWebWindow(tester, const Size(1440, 900));
  await tester.pumpWidget(webScopeApp(
    _Pages(api: api, log: log ?? WebScopeLog()),
    log: WebScopeLog(),
    locale: locale,
    loadRecentPosts: () async => [_post('d1')],
    loadCalendarPosts: () async => [_post('d1')],
    loadSocialConnections: () async => home ?? api.connections,
  ));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

_PagesState _pages(WidgetTester tester) =>
    tester.state<_PagesState>(find.byType(_Pages));

Future<void> _goHome(WidgetTester tester) async {
  _pages(tester).open(WebDestination.home);
  await tester.pumpAndSettle();
}

/// Nothing started: no sheet before a connection page, no link asked for.
void _expectNothingStarted(_Api api) {
  expect(_key('connect-guide-sheet'), findsNothing);
  expect(_key('connect-account-type-sheet'), findsNothing);
  expect(_key('connect-web-open-sheet'), findsNothing);
  expect(api.linkRequests, isEmpty);
}

void main() {
  late UrlLauncherPlatform previousUrlLauncher;
  late _RecordingUrlLauncher urlLauncher;

  setUp(() {
    previousUrlLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = urlLauncher = _RecordingUrlLauncher();
  });

  tearDown(() {
    UrlLauncherPlatform.instance = previousUrlLauncher;
    debugResetWebChannelsConnectRequest();
    debugResetWebPostsStatusRequest();
  });

  testWidgets('Connect on a channel row opens Channels and starts that channel',
      (tester) async {
    final log = WebScopeLog();
    final api = _Api(_withYouTubeOff());
    await _pump(tester, api, log: log);
    expect(find.text('Connect'), findsOneWidget);

    await _tap(tester, _key('web-home-channel-action-YOUTUBE_SHORTS'));

    expect(log.opened, [WebDestination.channels]);
    expect(_key('web-channel-card-YOUTUBE_SHORTS'), findsOneWidget);
    // The same guide as the card's own "Connect YouTube Shorts".
    expect(_key('connect-guide-sheet'), findsOneWidget);
    expect(api.linkRequests, isEmpty);
    await _tap(tester, _key('connect-guide-continue'));
    expect(api.linkRequests, ['YOUTUBE_SHORTS']);
    // The website's own step: the tab opens only from the member's tap.
    expect(_key('connect-web-open-sheet'), findsOneWidget);
    expect(urlLauncher.launches, isEmpty);
    await _tap(tester, _key('connect-web-open'));
    expect(urlLauncher.launches,
        ['https://app.postproxy.dev/connect/YOUTUBE_SHORTS']);
    expect(
        find.descendant(
            of: _key('web-channel-card-YOUTUBE_SHORTS'),
            matching: _key('connections-web-waiting')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Connect uses the account Home shows, not the one Channels '
      'was left on', (tester) async {
    final api = _Api(SocialConnectionList(
      _withYouTubeOff(),
      multiAccountEnabled: true,
      accountSetLimit: 2,
      accountSets: [
        SocialAccountSet(
            setNumber: 1, primary: true, connections: _withYouTubeOff()),
        const SocialAccountSet(setNumber: 2, connections: [
          SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: true),
        ]),
      ],
    ));
    await _pump(tester, api);
    _pages(tester).open(WebDestination.channels);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Account 2').first);
    await _goHome(tester);

    await _tap(tester, _key('web-home-channel-action-YOUTUBE_SHORTS'));

    expect(_key('connect-guide-sheet'), findsOneWidget);
    await _tap(tester, _key('connect-guide-continue'));
    expect(api.linkRequests, ['YOUTUBE_SHORTS']);
    expect(api.linkSets, [1]);
  });

  testWidgets('Reconnect on a channel row reconnects that channel',
      (tester) async {
    final api = _Api(const [
      SocialConnectionResult(
          platform: 'TIKTOK',
          connected: true,
          displayName: '@minashop',
          reconnectRequired: true),
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: true),
    ]);
    await _pump(tester, api);

    await _tap(tester, _key('web-home-channel-action-TIKTOK'));

    expect(_key('profile-platform-reconnect-TIKTOK'), findsOneWidget);
    expect(_key('connect-guide-sheet'), findsOneWidget);
    await _tap(tester, _key('connect-guide-continue'));
    expect(api.linkRequests, ['TIKTOK']);
  });

  testWidgets('the strip reconnects the one channel it names',
      (tester) async {
    final log = WebScopeLog();
    final api = _Api(const [
      _connected,
      SocialConnectionResult(
          platform: 'INSTAGRAM_REELS',
          connected: true,
          displayName: 'mina.shop',
          reconnectRequired: true),
    ]);
    await _pump(tester, api, log: log);
    expect(_key('web-home-attention-reconnect'), findsOneWidget);

    await _tap(tester, _key('web-home-attention-reconnect-action'));

    expect(log.opened, [WebDestination.channels]);
    // Instagram asks which account it is first, as its card's Reconnect does.
    expect(_key('connect-account-type-sheet'), findsOneWidget);
    expect(_key('connect-guide-sheet'), findsNothing);
    expect(api.linkRequests, isEmpty);
    await _tap(tester, _key('connect-account-type-professional'));
    expect(api.linkRequests, ['INSTAGRAM_REELS']);
    expect(_key('connect-web-open-sheet'), findsOneWidget);
  });

  testWidgets('the strip opens the page only when it names several channels',
      (tester) async {
    final log = WebScopeLog();
    final api = _Api(const [
      SocialConnectionResult(
          platform: 'TIKTOK', connected: true, reconnectRequired: true),
      SocialConnectionResult(
          platform: 'INSTAGRAM_REELS',
          connected: true,
          reconnectRequired: true),
    ]);
    await _pump(tester, api, log: log);

    await _tap(tester, _key('web-home-attention-reconnect-action'));

    expect(log.opened, [WebDestination.channels]);
    expect(_key('web-channels-grid'), findsOneWidget);
    _expectNothingStarted(api);
  });

  testWidgets('Instagram asks the account type before anything else',
      (tester) async {
    final api = _Api(const [
      _connected,
      SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: false),
    ]);
    await _pump(tester, api);

    await _tap(tester, _key('web-home-channel-action-INSTAGRAM_REELS'));

    expect(_key('connect-account-type-sheet'), findsOneWidget);
    expect(_key('connect-account-type-professional'), findsOneWidget);
    expect(api.linkRequests, isEmpty);
    // Closing it leaves nothing behind, as on the card.
    await _tap(tester, _key('connect-account-type-close'));
    _expectNothingStarted(api);
    expect(_key('profile-platform-connect-INSTAGRAM_REELS'), findsOneWidget);
  });

  testWidgets('a channel connected meanwhile is left as it is',
      (tester) async {
    // Home still read YouTube as not connected; by the time the Channels
    // page reads, it is.
    final api = _Api(const [
      _connected,
      SocialConnectionResult(
          platform: 'YOUTUBE_SHORTS', connected: true, displayName: 'Mina TV'),
    ]);
    await _pump(tester, api, home: _withYouTubeOff());

    await _tap(tester, _key('web-home-channel-action-YOUTUBE_SHORTS'));

    expect(_key('profile-platform-disconnect-YOUTUBE_SHORTS'), findsOneWidget);
    _expectNothingStarted(api);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Manage on a locked channel only opens the page',
      (tester) async {
    final log = WebScopeLog();
    final api = _Api(const [
      _connected,
      SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: true, planLocked: true),
    ]);
    await _pump(tester, api, log: log);
    expect(
        find.descendant(
            of: _key('web-home-channel-action-FACEBOOK_REELS'),
            matching: find.text('Manage')),
        findsOneWidget);

    await _tap(tester, _key('web-home-channel-action-FACEBOOK_REELS'));

    expect(log.opened, [WebDestination.channels]);
    _expectNothingStarted(api);
  });

  testWidgets('a second visit reads the channels again, then connects',
      (tester) async {
    final api = _Api(_withYouTubeOff());
    await _pump(tester, api);
    await _tap(tester, _key('web-home-channel-action-YOUTUBE_SHORTS'));
    await _tap(tester, _key('connect-guide-close'));
    _expectNothingStarted(api);
    expect(api.lists, 1);

    // Meanwhile TikTok dropped out and must be connected again.
    api.connections = [
      const SocialConnectionResult(
          platform: 'TIKTOK', connected: true, reconnectRequired: true),
      ..._withYouTubeOff().skip(1),
    ];
    await _goHome(tester);
    await _tap(tester, _key('web-home-channel-action-TIKTOK'));

    expect(api.lists, 2);
    expect(_key('profile-platform-reconnect-TIKTOK'), findsOneWidget);
    expect(_key('connect-guide-sheet'), findsOneWidget);
    await _tap(tester, _key('connect-guide-continue'));
    expect(api.linkRequests, ['TIKTOK']);

    // Opening Channels from the sidebar later starts nothing again.
    await _tap(tester, _key('connect-web-open-close'));
    await _goHome(tester);
    _pages(tester).open(WebDestination.channels);
    await tester.pumpAndSettle();
    expect(api.linkRequests, ['TIKTOK']);
    expect(_key('connect-guide-sheet'), findsNothing);
  });

  testWidgets('Thai labels lead to the same connect', (tester) async {
    final api = _Api(_withYouTubeOff());
    await _pump(tester, api, locale: const Locale('th'));
    expect(
        find.descendant(
            of: _key('web-home-channel-action-YOUTUBE_SHORTS'),
            matching: find.text('เชื่อมต่อ')),
        findsOneWidget);
    await _tap(tester, _key('web-home-channel-action-YOUTUBE_SHORTS'));
    expect(_key('connect-guide-sheet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('the Channels screen with a connect request', () {
    MaterialApp app(Widget home) => MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: home,
        );

    setUp(() {
      PostDeeAuthSessionStore.instance
          .signIn(const AuthSession(userId: webTestOwner, idToken: 'token'));
    });

    tearDown(() {
      PostDeeLayout.debugIsWebOverride = null;
      PostDeeAuthSessionStore.instance.clear();
    });

    testWidgets('a channel the plan locks opens the plans, as its card does',
        (tester) async {
      PostDeeLayout.debugIsWebOverride = true;
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _Api(const [
        _connected,
        SocialConnectionResult(
            platform: 'INSTAGRAM_REELS', connected: false, planLocked: true),
      ]);
      var plansOpened = 0;
      await tester.pumpWidget(app(ConnectionsScreen(
        apiClient: api,
        webLayout: true,
        openPlans: (_) async => plansOpened++,
        connectRequest:
            ConnectionsConnectRequest(SocialPlatform.instagramReels),
      )));
      await tester.pumpAndSettle();
      expect(_key('profile-platform-plan-locked-action-INSTAGRAM_REELS'),
          findsOneWidget);
      expect(plansOpened, 1);
      _expectNothingStarted(api);
    });

    testWidgets('a failed first read starts nothing later', (tester) async {
      PostDeeLayout.debugIsWebOverride = true;
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _FailingOnceApi(_withYouTubeOff());
      await tester.pumpWidget(app(ConnectionsScreen(
        apiClient: api,
        webLayout: true,
        connectRequest:
            ConnectionsConnectRequest(SocialPlatform.youtubeShorts),
      )));
      await tester.pumpAndSettle();
      expect(_key('web-channels-status-error'), findsOneWidget);
      await _tap(tester, find.text('Try again'));
      expect(_key('profile-platform-connect-YOUTUBE_SHORTS'), findsOneWidget);
      _expectNothingStarted(api);
    });

    testWidgets('the phone screen without a request starts nothing',
        (tester) async {
      PostDeeLayout.debugIsWebOverride = false;
      tester.view.physicalSize = const Size(393, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _Api(_withYouTubeOff());
      await tester.pumpWidget(app(ConnectionsScreen(apiClient: api)));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      expect(_key('profile-platform-connect-YOUTUBE_SHORTS'), findsOneWidget);
      _expectNothingStarted(api);
    });
  });

  testWidgets('a narrow window keeps the phone Home and starts nothing',
      (tester) async {
    useWebWindow(tester, const Size(600, 900));
    final api = _Api(_withYouTubeOff());
    await tester.pumpWidget(webScopeApp(
      WebHomePage(
        loadLinkProfile: () async => null,
        loadServiceStatus: () async => const [],
        now: () => _now,
      ),
      log: WebScopeLog(),
      wide: false,
      loadRecentPosts: () async => [_post('d1')],
      loadCalendarPosts: () async => [_post('d1')],
      loadSocialConnections: () async => api.connections,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(_key('web-home-channel-action-YOUTUBE_SHORTS'), findsNothing);
    _expectNothingStarted(api);
  });
}

class _FailingOnceApi extends _Api {
  _FailingOnceApi(super.connections);

  var _failed = false;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async {
    if (!_failed) {
      _failed = true;
      throw const ApiException('offline');
    }
    return super.listSocialConnections();
  }
}
