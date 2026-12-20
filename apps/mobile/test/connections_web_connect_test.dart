import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connect_guide_sheet.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/line_break_expectations.dart';

// Connecting a channel on the website (2026-11-29): the provider's page opens
// in a new tab only from the seller's own click, and coming back to this tab
// (or tapping "เชื่อมต่อเสร็จแล้ว") checks the attempt like the phone does.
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

List<SocialConnectionResult> _tikTokOn() => [
      const SocialConnectionResult(
          platform: 'TIKTOK', connected: true, displayName: '@shop'),
      for (final platform in _platforms.skip(1))
        SocialConnectionResult(platform: platform, connected: false),
    ];

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  List<SocialConnectionResult> connections;
  List<SocialConnectionResult>? afterAttempt;

  /// Whether a refresh with the nonce finishes the attempt. False answers
  /// like a seller who came back before finishing on the provider's page.
  bool consumesAttempt = true;
  final linkRequests = <String>[];
  final returnTargets = <String?>[];
  final attemptNonces = <String>[];
  var plainRefreshes = 0;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      connections;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async {
    plainRefreshes += 1;
    return connections;
  }

  @override
  Future<SocialConnectionsRefreshResult> refreshSocialConnectionsWithAttempt(
      {required String nonce}) async {
    attemptNonces.add(nonce);
    if (consumesAttempt) connections = afterAttempt ?? connections;
    return SocialConnectionsRefreshResult(
        connections: connections, connectAttemptConsumed: consumesAttempt);
  }

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, int? setNumber}) async {
    linkRequests.add(platform);
    returnTargets.add(returnTarget);
    return SocialConnectLinkResult(
        connectUrl: 'https://app.postproxy.dev/connect/$platform',
        nonce: _nonce,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)));
  }

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

/// Records what the web build asks the browser to open.
class _RecordingUrlLauncher extends UrlLauncherPlatform {
  final launches = <(String, LaunchOptions)>[];

  @override
  get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launches.add((url, options));
    return true;
  }
}

Widget _app(_Api api, {Locale locale = const Locale('th')}) {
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
    home: ConnectionsScreen(apiClient: api),
  );
}

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The order Flutter web reports switching to another tab and back: the
/// window blurs (inactive), the page hides (hidden), then it shows again
/// (inactive on the way up) and resumes.
Future<void> _switchTabAndBack(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

/// Connect, then go on from the sheet before the connection page (the
/// guide's Continue, or the account type sheet's professional account or
/// Page for Instagram and Facebook), which leaves the open step showing.
Future<void> _startConnect(WidgetTester tester, String platform) async {
  await _tap(tester, _key('profile-platform-connect-$platform'));
  await _tap(
      tester,
      switch (platform) {
        'INSTAGRAM_REELS' => _key('connect-account-type-professional'),
        'FACEBOOK_REELS' => _key('connect-account-type-page'),
        _ => _key('connect-guide-continue'),
      });
}

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

String _stepText(WidgetTester tester, int number) => _plain(tester
    .widget<Text>(find.descendant(
        of: _key('connect-guide-step-$number'), matching: find.byType(Text)).last)
    .data!);

/// A [Text] whose shown words contain [part], ignoring line-break joiners.
Finder _textContaining(String part) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '')
            .contains(part),
    description: 'text containing "$part"');

void main() {
  late UrlLauncherPlatform previousUrlLauncher;
  late _RecordingUrlLauncher urlLauncher;

  setUp(() {
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'owner-a', idToken: 'token'));
    previousUrlLauncher = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = urlLauncher = _RecordingUrlLauncher();
    PostDeeLayout.debugIsWebOverride = true;
  });

  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    UrlLauncherPlatform.instance = previousUrlLauncher;
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets('the link is made first; only the seller\'s tap opens the tab',
      (tester) async {
    final api = _Api(_allOff());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _startConnect(tester, 'TIKTOK');

    // The website has no app link to come back through.
    expect(api.linkRequests, ['TIKTOK']);
    expect(api.returnTargets, [null]);
    expect(_key('connect-web-open-sheet'), findsOneWidget);
    expect(find.text('เปิดหน้าเชื่อมต่อ'), findsOneWidget);
    expect(
        findDisplayText(
            'ทำขั้นตอนในแท็บใหม่ให้เสร็จ แล้วกลับมาที่แท็บนี้ ระบบจะตรวจการเชื่อมต่อให้เอง'),
        findsOneWidget);
    expect(urlLauncher.launches, isEmpty);

    await _tap(tester, _key('connect-web-open'));

    expect(urlLauncher.launches, hasLength(1));
    final (url, options) = urlLauncher.launches.single;
    expect(url, 'https://app.postproxy.dev/connect/TIKTOK');
    expect(options.webOnlyWindowName, '_blank');
    expect(_key('connect-web-open-sheet'), findsNothing);
    expect(_key('connections-web-waiting'), findsOneWidget);
    expect(findDisplayText('เชื่อมต่อเสร็จแล้ว'), findsOneWidget);
    // Opening the tab checks nothing yet.
    expect(api.attemptNonces, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('two open taps in one frame open only one connection tab',
      (tester) async {
    final api = _Api(_allOff());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _startConnect(tester, 'TIKTOK');
    final open = tester.widget<FilledButton>(_key('connect-web-open')).onPressed!;
    open();
    open();
    await tester.pumpAndSettle();
    expect(urlLauncher.launches, hasLength(1));
    expect(_key('connections-web-waiting'), findsOneWidget);
  });

  testWidgets('coming back to this tab checks the attempt once',
      (tester) async {
    final api = _Api(_allOff())..afterAttempt = _tikTokOn();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _startConnect(tester, 'TIKTOK');
    await _tap(tester, _key('connect-web-open'));

    await _switchTabAndBack(tester);

    expect(api.attemptNonces, [_nonce]);
    expect(_key('connections-connected-message-TIKTOK'), findsOneWidget);
    expect(_key('connections-web-waiting'), findsNothing);

    // The attempt is finished, so later tab switches check nothing more.
    await _switchTabAndBack(tester);
    expect(api.attemptNonces, [_nonce]);
  });

  testWidgets('coming back before finishing keeps waiting and checks again',
      (tester) async {
    final api = _Api(_allOff())
      ..consumesAttempt = false
      ..afterAttempt = _tikTokOn();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _startConnect(tester, 'TIKTOK');
    await _tap(tester, _key('connect-web-open'));

    await _switchTabAndBack(tester);
    expect(api.attemptNonces, [_nonce]);
    expect(_key('connections-web-waiting'), findsOneWidget);
    expect(_key('connections-connected-message-TIKTOK'), findsNothing);

    api.consumesAttempt = true;
    await _switchTabAndBack(tester);
    expect(api.attemptNonces, [_nonce, _nonce]);
    expect(_key('connections-web-waiting'), findsNothing);
    expect(_key('connections-connected-message-TIKTOK'), findsOneWidget);
  });

  testWidgets('"เชื่อมต่อเสร็จแล้ว" runs the same check without a tab event',
      (tester) async {
    final api = _Api(_allOff())..afterAttempt = _tikTokOn();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _startConnect(tester, 'TIKTOK');
    await _tap(tester, _key('connect-web-open'));

    await _tap(tester, _key('connections-web-done'));

    expect(api.attemptNonces, [_nonce]);
    expect(api.plainRefreshes, 0);
    expect(_key('connections-connected-message-TIKTOK'), findsOneWidget);
    expect(find.text('เชื่อม TikTok แล้ว'), findsOneWidget);
    expect(_key('connections-web-waiting'), findsNothing);
  });

  testWidgets('cancel ends the wait and nothing checks the attempt',
      (tester) async {
    final api = _Api(_allOff())..afterAttempt = _tikTokOn();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _startConnect(tester, 'TIKTOK');
    await _tap(tester, _key('connect-web-open'));

    await _tap(tester, _key('connections-web-cancel'));

    expect(_key('connections-web-waiting'), findsNothing);
    await _switchTabAndBack(tester);
    expect(api.attemptNonces, isEmpty);
    expect(_key('connections-connected-message-TIKTOK'), findsNothing);
  });

  testWidgets('closing the open step opens no tab and checks nothing',
      (tester) async {
    final api = _Api(_allOff());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _startConnect(tester, 'TIKTOK');

    await _tap(tester, _key('connect-web-open-close'));

    expect(_key('connect-web-open-sheet'), findsNothing);
    expect(_key('connections-web-waiting'), findsNothing);
    expect(urlLauncher.launches, isEmpty);
    await _switchTabAndBack(tester);
    expect(api.attemptNonces, isEmpty);
    // The rows stay usable: the next Connect opens the guide again.
    await _tap(tester, _key('profile-platform-connect-TIKTOK'));
    expect(_key('connect-guide-sheet'), findsOneWidget);
  });

  testWidgets('the guide says "this tab" on the web',
      (tester) async {
    final api = _Api(_allOff());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    // The security note names no app or tab on any platform since the
    // 2026-11-29 wording pass, so only the guide changes on the web.
    expect(_textContaining('ไม่เห็นรหัสผ่านของคุณ'), findsOneWidget);
    expect(_textContaining('กลับเข้า PostDee'), findsNothing);

    await _tap(tester, _key('profile-platform-connect-TIKTOK'));
    expect(_stepText(tester, 1), contains('แท็บใหม่'));
    expect(_stepText(tester, 3), contains('แท็บนี้'));
    expect(_stepText(tester, 3), isNot(contains('PostDee')));
  });

  testWidgets('phones keep the app wording and open no web step',
      (tester) async {
    PostDeeLayout.debugIsWebOverride = false;
    final api = _Api(_allOff());
    final launches = <Uri>[];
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
      home: ConnectionsScreen(
        apiClient: api,
        launchConnectUrl: (uri) async {
          launches.add(uri);
          return true;
        },
      ),
    ));
    await tester.pumpAndSettle();

    expect(_textContaining('ไม่เห็นรหัสผ่านของคุณ'), findsOneWidget);
    expect(_textContaining('แท็บ'), findsNothing);
    await _tap(tester, _key('profile-platform-connect-TIKTOK'));
    expect(_stepText(tester, 1), contains('หน้าเชื่อมต่อจะเปิดขึ้นมา'));
    expect(_stepText(tester, 1), isNot(contains('แท็บ')));
    expect(_stepText(tester, 3), contains('จะเปิดกลับมาเอง'));
    await _tap(tester, _key('connect-guide-continue'));
    expect(_key('connect-web-open-sheet'), findsNothing);
    expect(launches, hasLength(1));
    expect(_key('connections-web-waiting'), findsNothing);
  });

  testWidgets('the guide widget without an automatic return keeps the app line',
      (tester) async {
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
            platform: SocialPlatform.tiktok,
            returnsAutomatically: false,
            opensInBrowserTab: true),
      ),
    ));
    expect(_stepText(tester, 3), contains('กลับมาที่แท็บนี้'));
  });

  testWidgets('English, Vietnamese and Filipino carry the web steps',
      (tester) async {
    const expectations = {
      'en': (
        'Open the connection page',
        'Done connecting',
        'When you are done, come back to this tab'
      ),
      'vi': (
        'Mở trang kết nối',
        'Đã kết nối xong',
        'Khi xong, hãy quay lại thẻ này'
      ),
      'tl': (
        'Buksan ang connection page',
        'Tapos na ang pagkonekta',
        'Kapag tapos na, bumalik sa tab na ito'
      ),
    };
    for (final entry in expectations.entries) {
      final api = _Api(_allOff());
      await tester.pumpWidget(_app(api, locale: Locale(entry.key)));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-TIKTOK'));
      expect(_stepText(tester, 3), entry.value.$3, reason: entry.key);
      await _tap(tester, _key('connect-guide-continue'));
      expect(find.text(entry.value.$1), findsOneWidget, reason: entry.key);
      await _tap(tester, _key('connect-web-open'));
      expect(find.text(entry.value.$2), findsOneWidget, reason: entry.key);
      await _tap(tester, _key('connections-web-cancel'));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });

  test('every new web connect string has Vietnamese and Filipino copy', () {
    const english = [
      'A connection page opens in a new tab',
      'When you are done, come back to this tab',
      'Open the connection page',
      'Finish the steps in the new tab, then come back to this tab. PostDee checks the connection for you.',
      'Waiting for TikTok to connect',
      'Done connecting',
    ];
    for (final message in english) {
      for (final code in ['vi', 'tl']) {
        expect(translatePostDeeEnglish(code, message), isNot(message),
            reason: '$code: $message');
      }
    }
    expect(translatePostDeeEnglish('vi', 'Waiting for TikTok to connect'),
        contains('TikTok'));
    expect(translatePostDeeEnglish('tl', 'Waiting for TikTok to connect'),
        contains('TikTok'));
  });

  // 2026-12-16: Instagram and Facebook ask the account type before the
  // link is requested; the website's open step follows as before.
  for (final (platform, choice) in [
    ('INSTAGRAM_REELS', 'connect-account-type-professional'),
    ('FACEBOOK_REELS', 'connect-account-type-page'),
  ]) {
    testWidgets('$platform goes from its account type to the open step',
        (tester) async {
      final api = _Api(_allOff());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-$platform'));
      expect(_key('connect-account-type-sheet'), findsOneWidget);
      expect(_key('connect-guide-sheet'), findsNothing);
      await _tap(tester, _key(choice));
      expect(_key('connect-account-type-sheet'), findsNothing);
      expect(_key('connect-web-open-sheet'), findsOneWidget);
      await _tap(tester, _key('connect-web-open'));
      expect(_key('connections-web-waiting'), findsOneWidget);
    });
  }

  for (final scale in [1.3, 2.0]) {
    testWidgets('the open step and the wait fit 360 dp at ${scale}x text',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final api = _Api(_allOff());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await _startConnect(tester, 'INSTAGRAM_REELS');
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(_key('connect-web-open'));
      await tester.pumpAndSettle();
      expect(_key('connect-web-open').hitTestable(), findsOneWidget);
      await _tap(tester, _key('connect-web-open'));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(_key('connections-web-done'));
      await tester.pumpAndSettle();
      expect(_key('connections-web-done').hitTestable(), findsOneWidget);
      expect(_key('connections-web-cancel').hitTestable(), findsOneWidget);
    });
  }
}
