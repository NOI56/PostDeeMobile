import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/facebook_page_help.dart';
import 'package:postdee_mobile/features/platforms/youtube_channel_help.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support/connect_guide.dart';
import 'support/line_break_expectations.dart';

// Owner request 2026-12-15: PostDee posts only to a Facebook Page, so the
// Facebook connect sheet says a Page is needed, with a link to Facebook's
// page for creating one, and Connect channels says it again, with the same
// link, when an attempt shares no Page. The YouTube guide gets the same kind
// of link for creating a channel. Since 2026-12-16 Facebook's sheet is the
// account type sheet: a personal profile and a group "cannot post
// automatically", and it links to Facebook to create a Page.
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';

const _cannotPostThai = 'โพสต์อัตโนมัติไม่ได้ ใช้เพจแทนได้';
const _pageOnlyThai =
    'Facebook ไม่เปิดให้แอปอื่นโพสต์ลงโปรไฟล์ส่วนตัวหรือกลุ่ม สร้างเพจได้ฟรี ใช้เวลาไม่กี่นาที แล้วกลับมาเชื่อมเพจที่นี่';
const _hintThai =
    'ต้องมีเพจ Facebook ที่คุณดูแลอยู่ ถ้ายังไม่มี ให้สร้างเพจก่อน แล้วกดเชื่อมต่ออีกครั้งและเลือกเพจนั้น';
const _missingToastThai =
    'ไม่ได้แชร์เพจ Facebook ให้ PostDee กรุณากดเชื่อมต่ออีกครั้งแล้วเลือกเพจ';

const _facebookOff =
    SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false);
const _facebookOn = SocialConnectionResult(
    platform: 'FACEBOOK_REELS', connected: true, displayName: 'Shop Two');

const _pageMissing = ApiException('No Page',
    statusCode: 409, code: socialFacebookPageMissingCode);

const _choiceRequired = ApiException(
  'Choose a Page',
  statusCode: 409,
  code: socialFacebookPageChoiceRequiredCode,
  facebookPages: [SocialFacebookPageOption(id: 'p1', name: 'Shop One')],
);

class _Api extends PostDeeApiClient {
  List<SocialConnectionResult> connections = const [
    SocialConnectionResult(platform: 'TIKTOK', connected: false),
    SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
    _facebookOff,
  ];

  /// Answers to attempt refreshes in order; the last one repeats.
  List<Object> attemptAnswers = const [_pageMissing];
  final attemptNonces = <String>[];
  final linkRequests = <String>[];

  /// Thrown by the next Page choice only.
  Object? chooseError;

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
    final index = attemptNonces.length - 1;
    final answer = attemptAnswers[
        index < attemptAnswers.length ? index : attemptAnswers.length - 1];
    if (answer is ApiException) throw answer;
    connections = const [_facebookOn];
    return SocialConnectionsRefreshResult(
        connections: connections, connectAttemptConsumed: true);
  }

  @override
  Future<SocialConnectionsRefreshResult> chooseSocialFacebookPage(
      {required String nonce, required String pageId}) async {
    final error = chooseError;
    if (error != null) {
      chooseError = null;
      throw error;
    }
    connections = const [_facebookOn];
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
    home: ConnectionsScreen(apiClient: api, launchConnectUrl: (_) async => true),
  );
}

Finder _key(String value) => find.byKey(ValueKey(value));
final _refreshButton = _key('profile-platforms-refresh');
final _connectFacebook = _key('profile-platform-connect-FACEBOOK_REELS');
final _hint = _key('connections-facebook-page-hint');
final _hintButton = _key('connections-facebook-create-page');
final _sheetPage = _key('connect-account-type-page');
final _sheetProfile = _key('connect-account-type-profile');
final _sheetLink = _key('connect-account-type-create-page');
final _sheetClose = _key('connect-account-type-close');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Starts a Facebook attempt past the guide, then checks it once, as after
/// coming back from Facebook's pages.
Future<void> _connectAndCheck(WidgetTester tester) async {
  await tester.ensureVisible(_connectFacebook);
  await tester.pumpAndSettle();
  await tester.tap(_connectFacebook);
  await continueConnectGuide(tester);
  await tester.pumpAndSettle();
  ScaffoldMessenger.of(tester.element(_refreshButton)).clearSnackBars();
  await tester.pumpAndSettle();
  await _tap(tester, _refreshButton);
}

/// Snack bars queue, so wait for [text] to come up.
Future<void> _expectSnackBar(WidgetTester tester, String text) async {
  for (var i = 0; i < 20 && find.text(text).evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  expect(find.text(text), findsOneWidget);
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

  testWidgets(
      'the Facebook sheet says a Page is needed and opens Facebook to make one',
      (tester) async {
    final api = _Api();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _tap(tester, _connectFacebook);
    // A personal profile and a group cannot post; only a Page goes on.
    expect(_sheetPage, findsOneWidget);
    expect(_sheetProfile, findsOneWidget);
    expect(findDisplayText(_cannotPostThai), findsNWidgets(2));
    expect(findDisplayText('ยังไม่มีเพจ สร้างเพจ Facebook'), findsOneWidget);

    await _tap(tester, _sheetLink);
    expect(urlLauncher.launches, [
      (facebookCreatePageUri.toString(), PreferredLaunchMode.externalApplication)
    ]);
    expect(facebookCreatePageUri.toString(),
        'https://www.facebook.com/pages/create');
    // The sheet stays open and nothing was connected.
    expect(_sheetPage, findsOneWidget);
    expect(api.linkRequests, isEmpty);
    await _tap(tester, _sheetClose);

    // Other channels have no Page link.
    await _tap(tester, _key('profile-platform-connect-TIKTOK'));
    expect(_sheetLink, findsNothing);
    expect(findDisplayText(_cannotPostThai), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the YouTube guide links to YouTube to make a channel',
      (tester) async {
    await tester.pumpWidget(_app(_Api()));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
    expect(_key('connect-guide-youtube-channel-note'), findsOneWidget);
    await _tap(tester, _key('connect-guide-youtube-create-channel'));

    expect(urlLauncher.launches, [
      (youTubeCreateChannelUri.toString(), PreferredLaunchMode.inAppBrowserView)
    ]);
    expect(connectGuideContinue, findsOneWidget);
    expect(_sheetLink, findsNothing);
  });

  testWidgets('a sheet link that cannot open says so and keeps the sheet',
      (tester) async {
    urlLauncher.opens = false;
    await tester.pumpWidget(_app(_Api()));
    await tester.pumpAndSettle();

    await _tap(tester, _connectFacebook);
    await _tap(tester, _sheetLink);

    await _expectSnackBar(
        tester, 'เปิดหน้าสร้างเพจ Facebook ไม่ได้ กรุณาลองใหม่อีกครั้ง');
    expect(_sheetPage, findsOneWidget);
  });

  testWidgets(
      'an attempt that shares no Page says a Page is needed, with a way to make one',
      (tester) async {
    final api = _Api();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndCheck(tester);

    await _expectSnackBar(tester, _missingToastThai);
    expect(_hint, findsOneWidget);
    expect(findDisplayText(_hintThai), findsOneWidget);
    expect(find.text('สร้างเพจ Facebook'), findsOneWidget);

    await _tap(tester, _hintButton);
    expect(urlLauncher.launches, [
      (facebookCreatePageUri.toString(), PreferredLaunchMode.externalApplication)
    ]);

    // The next connect clears it.
    await tester.ensureVisible(_connectFacebook);
    await tester.pumpAndSettle();
    await tester.tap(_connectFacebook);
    await continueConnectGuide(tester);
    await tester.pumpAndSettle();
    expect(_hint, findsNothing);
    expect(api.linkRequests, ['FACEBOOK_REELS', 'FACEBOOK_REELS']);
  });

  testWidgets('a plain refresh clears it', (tester) async {
    await tester.pumpWidget(_app(_Api()));
    await tester.pumpAndSettle();
    await _connectAndCheck(tester);
    expect(_hint, findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await _tap(tester, _refreshButton);
    expect(_hint, findsNothing);
  });

  testWidgets('a chosen Page that turns out missing shows it too',
      (tester) async {
    final api = _Api()
      ..attemptAnswers = const [_choiceRequired]
      ..chooseError = _pageMissing;
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndCheck(tester);
    await _tap(tester, _key('facebook-page-option-p1'));

    expect(_hint, findsOneWidget);
    await _expectSnackBar(tester, _missingToastThai);
  });

  testWidgets('a Page that connects shows no hint', (tester) async {
    final api = _Api()..attemptAnswers = const [_choiceRequired];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndCheck(tester);
    await _tap(tester, _key('facebook-page-option-p1'));

    expect(_hint, findsNothing);
    expect(_key('profile-platform-disconnect-FACEBOOK_REELS'), findsOneWidget);
  });

  testWidgets('the hint button that cannot open says so', (tester) async {
    urlLauncher.opens = false;
    await tester.pumpWidget(_app(_Api()));
    await tester.pumpAndSettle();
    await _connectAndCheck(tester);
    ScaffoldMessenger.of(tester.element(_refreshButton)).clearSnackBars();
    await tester.pumpAndSettle();

    await _tap(tester, _hintButton);

    await _expectSnackBar(
        tester, 'เปิดหน้าสร้างเพจ Facebook ไม่ได้ กรุณาลองใหม่อีกครั้ง');
  });

  testWidgets('English', (tester) async {
    await tester.pumpWidget(_app(_Api(), locale: const Locale('en')));
    await tester.pumpAndSettle();

    await _tap(tester, _connectFacebook);
    expect(findDisplayText("Can't post automatically. Use a Page instead."),
        findsNWidgets(2));
    expect(findDisplayText('No Page yet? Create a Facebook Page'),
        findsOneWidget);
    await _tap(tester, _sheetClose);

    await _connectAndCheck(tester);
    expect(
        findDisplayText(
            'You need a Facebook Page that you manage. If you have none, create one first, then connect again and choose it.'),
        findsOneWidget);
  });

  testWidgets('Japanese uses its own words, not English', (tester) async {
    await tester.pumpWidget(_app(_Api(), locale: const Locale('ja')));
    await tester.pumpAndSettle();

    await _tap(tester, _connectFacebook);
    expect(_sheetLink, findsOneWidget);
    expect(find.textContaining("Can't post automatically"), findsNothing);
    expect(find.textContaining('Create a Facebook Page'), findsNothing);
  });

  for (final (width, scale) in [(393.0, 1.0), (360.0, 1.3), (320.0, 2.0)]) {
    testWidgets(
        'the Facebook lines keep their words whole and fit at $width dp, ${scale}x text',
        (tester) async {
      tester.view.physicalSize = Size(width, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.runAsync(() async {
        final fonts = FontLoader('Anuphan');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          fonts.addFont(
              rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
        }
        await fonts.load();
      });
      await tester.pumpWidget(_app(_Api()));
      await tester.pumpAndSettle();

      await _tap(tester, _connectFacebook);
      expect(tester.takeException(), isNull);
      await _tap(tester, _sheetProfile);
      for (final word in ['Facebook', 'โปรไฟล์', 'ส่วนตัว']) {
        expectWordOnOneLine(tester, findDisplayText(_pageOnlyThai), word);
      }
      expect(tester.takeException(), isNull);
      await _tap(tester, _sheetClose);

      await _connectAndCheck(tester);
      for (final word in ['Facebook', 'เชื่อมต่อ']) {
        expectWordOnOneLine(tester, findDisplayText(_hintThai), word);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
