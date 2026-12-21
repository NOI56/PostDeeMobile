import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/web/web_channels_page.dart';
import 'package:postdee_mobile/features/web/web_shell_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/test_publish_draft_store.dart';

// The website's Channels page (2026-11-29): Connect channels drawn as a
// browser page with account tabs and a grid of channel cards, on top of the
// phone screen's own state and flows.
const _owner = 'web-channels-owner';
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';
const _platforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

List<SocialConnectionResult> _connections({
  bool tikTok = true,
  bool instagramNeedsReconnect = false,
}) =>
    [
      SocialConnectionResult(
        platform: 'TIKTOK',
        connected: tikTok,
        displayName: tikTok ? '@minashop' : null,
        connectionId: tikTok ? 'tt-1' : null,
        connectedAt: tikTok ? DateTime(2026, 11, 12, 10) : null,
      ),
      const SocialConnectionResult(
          platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(
        platform: 'INSTAGRAM_REELS',
        connected: instagramNeedsReconnect,
        displayName: instagramNeedsReconnect ? 'mina.shop' : null,
        reconnectRequired: instagramNeedsReconnect,
      ),
      const SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: false),
    ];

SocialAccountSet _set(int number, {String? name, String? tikTokName}) =>
    SocialAccountSet(
      setNumber: number,
      name: name,
      locked: false,
      primary: number == 1,
      connections: [
        for (final platform in _platforms)
          platform == 'TIKTOK' && tikTokName != null
              ? SocialConnectionResult(
                  platform: platform,
                  connected: true,
                  connectionId: 'c$number',
                  displayName: tikTokName)
              : SocialConnectionResult(platform: platform, connected: false),
      ],
    );

SocialConnectionList _twoSets() {
  final sets = [
    _set(1, tikTokName: '@main_shop'),
    _set(2, name: 'Branch', tikTokName: '@branch_shop'),
  ];
  return SocialConnectionList(
    sets.first.connections,
    multiAccountEnabled: true,
    accountSetLimit: 2,
    accountSetMax: 10,
    accountSets: sets,
    accountSetIncluded: 2,
    accountSetBought: 0,
    extraSetsPurchasable: true,
  );
}

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  List<SocialConnectionResult> connections;
  List<SocialConnectionResult>? afterAttempt;
  final linkRequests = <String>[];
  final disconnects = <String>[];

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      connections;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      connections;

  @override
  Future<SocialConnectionsRefreshResult> refreshSocialConnectionsWithAttempt(
      {required String nonce}) async {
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
  Future<void> disconnectSocialConnection(String platform,
      {String? connectionId}) async {
    disconnects.add(platform);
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

ThemeData get _theme => PostDeeLayout.withWebPageFrames(AppTheme.light,
    background: () => AppTheme.screenBackground);

MaterialApp _app(Widget home, {Locale locale = const Locale('th')}) =>
    MaterialApp(
      theme: _theme,
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

void _setScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _show(WidgetTester tester, _Api api,
    {Size size = const Size(1440, 900),
    Locale locale = const Locale('th')}) async {
  _setScreen(tester, size);
  AppTheme.applyThemeMode(ThemeMode.light);
  // The page as it sits beside the 248 px sidebar.
  await tester.pumpWidget(_app(
    Row(children: [
      const SizedBox(width: PostDeeWebMetrics.sidebarWidth),
      Expanded(
        child: PostDeeWebFrame(
          maxWidth: double.infinity,
          alignment: AlignmentDirectional.topStart,
          child: ConnectionsScreen(apiClient: api, webLayout: true),
        ),
      ),
    ]),
    locale: locale,
  ));
  await tester.pumpAndSettle();
}

Finder _key(String value) => find.byKey(ValueKey(value));

Finder _inCard(String platform, Finder matching) => find.descendant(
    of: _key('web-channel-card-$platform'), matching: matching);

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

/// A [Text] whose shown words contain [part], ignoring line-break joiners.
Finder _textContaining(String part) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '')
            .contains(part),
    description: 'text containing "$part"');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _switchTabAndBack(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  late UrlLauncherPlatform previousUrlLauncher;
  late _RecordingUrlLauncher urlLauncher;

  setUp(() {
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'token'));
    previousUrlLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = urlLauncher = _RecordingUrlLauncher();
    PostDeeLayout.debugIsWebOverride = true;
  });

  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    UrlLauncherPlatform.instance = previousUrlLauncher;
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets('four cards in a 2x2 grid with the actions of their status',
      (tester) async {
    await _show(tester, _Api(_connections()));

    expect(find.byKey(const ValueKey('web-page-header')), findsOneWidget);
    expect(_plain(tester.widget<Text>(_key('web-page-title')).data!), 'ช่องทาง');
    expect(_textContaining('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    // The phone screen's own title bar is not drawn.
    expect(find.byType(AppBar), findsNothing);
    for (final platform in _platforms) {
      expect(_key('web-channel-card-$platform'), findsOneWidget);
    }

    // Connected: account name, status, what it posts to with the date, and
    // only the red disconnect action.
    expect(_inCard('TIKTOK', find.text('@minashop')), findsOneWidget);
    expect(_inCard('TIKTOK', find.text('เชื่อมต่อแล้ว')), findsOneWidget);
    expect(
        _inCard('TIKTOK',
            _textContaining('โพสต์วิดีโอขึ้นบัญชี TikTok · เชื่อมเมื่อ 12 พ.ย. 2026')),
        findsOneWidget);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-connect-TIKTOK'), findsNothing);
    final disconnect = tester.widget<OutlinedButton>(
        _key('profile-platform-disconnect-TIKTOK'));
    expect(disconnect.style?.foregroundColor?.resolve({}), AppTheme.danger);

    // Not connected: one outlined "connect <channel>" button (the sidebar's
    // create is the page's one filled button), no account line.
    for (final (platform, label) in [
      ('YOUTUBE_SHORTS', 'เชื่อมต่อ YouTube Shorts'),
      ('INSTAGRAM_REELS', 'เชื่อมต่อ Instagram Reels'),
      ('FACEBOOK_REELS', 'เชื่อมต่อ Facebook Reels'),
    ]) {
      expect(_inCard(platform, find.text('ยังไม่ได้เชื่อม')), findsOneWidget);
      expect(_inCard(platform, find.byType(FilledButton)), findsNothing);
      expect(_inCard(platform, find.byType(OutlinedButton)), findsOneWidget);
      expect(_inCard(platform, find.text(label)), findsOneWidget);
      expect(_key('profile-platform-disconnect-$platform'), findsNothing);
    }
    expect(
        _inCard('FACEBOOK_REELS',
            find.text('โพสต์ Reels ลงเพจ Facebook ที่คุณดูแล')),
        findsOneWidget);

    // Two to a row: TikTok beside YouTube, Instagram below TikTok.
    final tikTok = tester.getRect(_key('web-channel-card-TIKTOK'));
    final youTube = tester.getRect(_key('web-channel-card-YOUTUBE_SHORTS'));
    final instagram =
        tester.getRect(_key('web-channel-card-INSTAGRAM_REELS'));
    expect(youTube.top, tikTok.top);
    expect(youTube.left, greaterThan(tikTok.right));
    expect(youTube.height, tikTok.height);
    expect(instagram.top, greaterThan(tikTok.bottom));
    expect(instagram.left, tikTok.left);

    // The security note says the page opens in a new tab.
    expect(
        find.descendant(
            of: _key('profile-social-oauth-security-note'),
            matching: _textContaining(
                'PostDee ไม่เห็นรหัสผ่านของคุณ หน้าเชื่อมต่อจะเปิดในแท็บใหม่')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a channel that must be connected again offers Reconnect',
      (tester) async {
    await _show(tester, _Api(_connections(instagramNeedsReconnect: true)));
    expect(_inCard('INSTAGRAM_REELS', find.text('ต้องเชื่อมต่ออีกครั้ง')),
        findsOneWidget);
    expect(_key('profile-platform-reconnect-required-INSTAGRAM_REELS'),
        findsOneWidget);
    expect(_key('profile-platform-reconnect-note-INSTAGRAM_REELS'),
        findsOneWidget);
    expect(_key('profile-platform-reconnect-INSTAGRAM_REELS'), findsOneWidget);
    expect(_key('profile-platform-disconnect-INSTAGRAM_REELS'), findsNothing);
    // It cannot post, so it is not counted.
    expect(_textContaining('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
  });

  testWidgets('disconnect asks first, as on the phone', (tester) async {
    final api = _Api(_connections());
    await _show(tester, api);
    await _tap(tester, _key('profile-platform-disconnect-TIKTOK'));
    expect(_key('disconnect-confirm'), findsOneWidget);
    api.connections = _connections(tikTok: false);
    await _tap(tester, _key('disconnect-confirm'));
    expect(api.disconnects, ['TIKTOK']);
    expect(_key('profile-platform-connect-TIKTOK'), findsOneWidget);
    expect(_textContaining('เชื่อมต่อแล้ว 0/4 ช่องทาง'), findsOneWidget);
  });

  testWidgets(
      'connect runs the guide, the new-tab step and waits in the card',
      (tester) async {
    final api = _Api(_connections(tikTok: false));
    await _show(tester, api);

    await _tap(tester, _key('profile-platform-connect-TIKTOK'));
    expect(_key('connect-guide-continue'), findsOneWidget);
    await _tap(tester, _key('connect-guide-continue'));
    expect(api.linkRequests, ['TIKTOK']);
    // The tab opens only from the seller's own tap on the open step.
    expect(_key('connect-web-open-sheet'), findsOneWidget);
    expect(urlLauncher.launches, isEmpty);
    await _tap(tester, _key('connect-web-open'));
    expect(urlLauncher.launches, ['https://app.postproxy.dev/connect/TIKTOK']);

    // The wait sits in the card being connected, in place of its button.
    expect(_inCard('TIKTOK', _key('connections-web-waiting')), findsOneWidget);
    expect(_inCard('TIKTOK', _key('connections-web-done')), findsOneWidget);
    expect(_key('profile-platform-connect-TIKTOK'), findsNothing);
    expect(_inCard('TIKTOK', find.byType(FilledButton)), findsOneWidget);

    api.afterAttempt = [
      const SocialConnectionResult(
          platform: 'TIKTOK', connected: true, displayName: '@new_shop'),
      for (final platform in _platforms.skip(1))
        SocialConnectionResult(platform: platform, connected: false),
    ];
    await _switchTabAndBack(tester);
    expect(_key('connections-web-waiting'), findsNothing);
    expect(_inCard('TIKTOK', find.text('@new_shop')), findsOneWidget);
    expect(_key('profile-platform-connected-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(_textContaining('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
  });

  testWidgets('Cancel on the wait forgets the attempt', (tester) async {
    final api = _Api(_connections(tikTok: false));
    await _show(tester, api);
    await _tap(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
    await _tap(tester, _key('connect-guide-continue'));
    await _tap(tester, _key('connect-web-open'));
    expect(_inCard('YOUTUBE_SHORTS', _key('connections-web-waiting')),
        findsOneWidget);
    await _tap(tester, _key('connections-web-cancel'));
    expect(_key('connections-web-waiting'), findsNothing);
    expect(_key('profile-platform-connect-YOUTUBE_SHORTS'), findsOneWidget);
  });

  testWidgets('account tabs switch the account and offer more accounts',
      (tester) async {
    await _show(tester, _Api(_twoSets()));
    expect(_key('web-channels-set-tab-1'), findsOneWidget);
    expect(_key('web-channels-set-tab-2'), findsOneWidget);
    expect(
        find.descendant(
            of: _key('web-channels-set-tab-2'),
            matching: _textContaining('Branch')),
        findsOneWidget);
    expect(_inCard('TIKTOK', find.text('@main_shop')), findsOneWidget);
    // The account sheet's last row, as a header action.
    expect(
        find.descendant(
            of: _key('web-channels-set-action'),
            matching: _textContaining('ซื้อบัญชีเพิ่ม')),
        findsOneWidget);
    expect(_key('profile-account-set-usage'), findsOneWidget);

    await _tap(tester, _key('web-channels-set-tab-2'));
    expect(_inCard('TIKTOK', find.text('@branch_shop')), findsOneWidget);
    expect(_inCard('TIKTOK', find.text('@main_shop')), findsNothing);
    final semantics = tester.ensureSemantics();
    expect(tester.getSemantics(_key('web-channels-set-tab-2')),
        isSemantics(isSelected: true));
    semantics.dispose();

    // Store purchases run only in the mobile app, so the website says where
    // to buy instead of opening a sheet that cannot load store prices.
    await _tap(tester, _key('web-channels-set-action'));
    expect(_key('extra-account-sets-sheet'), findsNothing);
    expect(_textContaining('ซื้อชุดบัญชีเพิ่มได้ในแอปมือถือ'), findsOneWidget);
  });

  testWidgets('a 1024 px window stacks the cards in one column',
      (tester) async {
    await _show(tester, _Api(_connections()), size: const Size(1024, 768));
    final tikTok = tester.getRect(_key('web-channel-card-TIKTOK'));
    final youTube = tester.getRect(_key('web-channel-card-YOUTUBE_SHORTS'));
    expect(youTube.top, greaterThan(tikTok.bottom));
    expect(youTube.left, tikTok.left);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English, Vietnamese and Filipino have their own words',
      (tester) async {
    for (final (code, connected, connect) in [
      ('en', 'Connected', 'Connect YouTube Shorts'),
      ('vi', 'Đã kết nối', 'Kết nối YouTube Shorts'),
      ('tl', 'Nakakonekta', 'Ikonekta ang YouTube Shorts'),
    ]) {
      await _show(tester, _Api(_connections()), locale: Locale(code));
      expect(_inCard('TIKTOK', find.text(connected)), findsOneWidget,
          reason: code);
      expect(_inCard('YOUTUBE_SHORTS', find.text(connect)), findsOneWidget,
          reason: code);
    }
  });

  testWidgets('the phone screen keeps its own layout', (tester) async {
    PostDeeLayout.debugIsWebOverride = false;
    _setScreen(tester, const Size(393, 1600));
    await tester.pumpWidget(_app(ConnectionsScreen(apiClient: _Api(_connections()))));
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('เชื่อมต่อช่องทาง'), findsOneWidget);
    expect(find.byKey(const ValueKey('web-page-header')), findsNothing);
    expect(_key('web-channel-card-TIKTOK'), findsNothing);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-connect-YOUTUBE_SHORTS'), findsOneWidget);
  });

  test('every new Channels line has Vietnamese and Filipino', () {
    final source =
        File('lib/features/platforms/connections_web_layout.dart')
            .readAsStringSync();
    _expectTranslated(source);
  });

  group('in the website shell', () {
    Future<void> pumpShell(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
      final language =
          PostDeeLanguageController(initialLocale: const Locale('en'));
      addTearDown(language.dispose);
      addTearDown(PostDeeNotificationCenter.instance.clear);
      _setScreen(tester, const Size(1280, 800));
      await tester.pumpWidget(_app(
        PostDeeShell(
          languageController: language,
          uploaderDraftStore: TestPublishDraftStore(ownerUserId: _owner),
          loadSubscription: () async => const SubscriptionStatusResult(
            userId: _owner,
            plan: 'BASIC',
            status: 'INACTIVE',
            canSchedule: false,
            canUseAiCaptions: false,
            canUseAnalytics: false,
          ),
          pickVideo: () async => null,
          loadRecentPosts: () async => const [],
          loadScheduledPosts: () async => const [],
          loadSocialConnections: () async => const [],
        ),
        locale: const Locale('en'),
      ));
      await tester.pumpAndSettle();
    }

    WebShellScope scope(WidgetTester tester) => tester
        .element(find.byKey(const ValueKey('web-destinations'),
            skipOffstage: false))
        .getInheritedWidgetOfExactType<WebShellScope>()!;

    testWidgets('the Channels destination draws the web page',
        (tester) async {
      await pumpShell(tester);
      await _tap(tester, _key('web-nav-channels'));
      expect(find.byType(WebChannelsPage), findsOneWidget);
      final screen =
          tester.widget<ConnectionsScreen>(find.byType(ConnectionsScreen));
      expect(screen.webLayout, isTrue);
      expect(_key('web-channels-grid'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('openConnections opens the Channels destination',
        (tester) async {
      await pumpShell(tester);
      expect(scope(tester).destination, WebDestination.home);
      scope(tester).openConnections();
      await tester.pumpAndSettle();
      expect(scope(tester).destination, WebDestination.channels);
      // A destination, not a page pushed over Home.
      expect(
          tester
              .widget<ConnectionsScreen>(find.byType(ConnectionsScreen))
              .webLayout,
          isTrue);
      expect(find.byType(ConnectionsScreen), findsOneWidget);

      // From another destination it switches there too.
      await _tap(tester, _key('web-nav-calendar'));
      expect(scope(tester).destination, WebDestination.calendar);
      scope(tester).openConnections();
      await tester.pumpAndSettle();
      expect(scope(tester).destination, WebDestination.channels);
    });
  });
}

/// Every `_text(context, 'ไทย', 'English')` line in [source] has a
/// Vietnamese and a Filipino catalog entry. Interpolations become a sample
/// value, as on screen.
void _expectTranslated(String source) {
  final call = RegExp(
      r"""_text\(\s*context\s*,\s*'((?:[^'\\]|\\.)*)'\s*,\s*'((?:[^'\\]|\\.)*)'\s*\)""");
  final interpolation = RegExp(r'\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*');
  final missing = <String>{};
  var found = 0;
  for (final match in call.allMatches(source)) {
    found++;
    final english =
        match[2]!.replaceAll(r"\'", "'").replaceAll(interpolation, '7');
    for (final code in ['vi', 'tl']) {
      if (!postDeeUiTranslations.containsKey(english) &&
          translatePostDeeEnglish(code, english) == english) {
        missing.add('$code: $english');
      }
    }
  }
  expect(found, greaterThan(10), reason: 'the scan found the copy');
  expect(missing, isEmpty);
}
