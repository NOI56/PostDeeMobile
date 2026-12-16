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

import 'support/line_break_expectations.dart';

// Owner question 2026-12-13: Instagram and Threads feel hardest to connect.
// On Production every Instagram and Threads attempt from 2026-12-10 to
// 2026-12-13 stopped on Instagram's own pages and came back without an
// account, and Connect channels said nothing. The guide now says what those
// pages need (a professional Instagram account, a Threads profile, the
// Instagram password), and Connect channels says it again when an Instagram
// or Threads attempt ends without an account.
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';

// 2026-12-14: a tester signed in on Instagram's page through Facebook and
// the page stayed on Instagram's "redirecting you" spinner, so the Instagram
// lines say to use the Instagram username and password instead. Both
// channels then say the Instagram password is not the Facebook one and what
// to do without one (owner, 2026-12-14).
const _instagramGuideThai =
    'บัญชีส่วนตัวเชื่อมไม่ได้ เปลี่ยนเป็นบัญชีมืออาชีพได้ฟรีในการตั้งค่าของแอป Instagram\n'
    'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram ซึ่งเป็นคนละรหัสกับ Facebook อย่ากดปุ่ม Facebook เพราะหน้าอาจค้าง\n'
    'ถ้าเคยสมัคร Instagram ด้วย Facebook หรือจำรหัสไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้านั้นเพื่อตั้งรหัสก่อน';
const _threadsGuideThai =
    'บัญชี Instagram ต้องมีโปรไฟล์ Threads ถ้ายังไม่มี ให้เปิดแอป Threads เพื่อสร้างก่อน\n'
    'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram ซึ่งเป็นคนละรหัสกับ Facebook\n'
    'ถ้าเคยสมัคร Instagram ด้วย Facebook หรือจำรหัสไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้านั้นเพื่อตั้งรหัสก่อน';
// 2026-12-16: on a phone Instagram's page can hand the seller to the
// Instagram app, so the phone app's hint also points to the website on a
// computer. The website itself does not say it.
const _computerThai =
    'ถ้าเชื่อมบนมือถือไม่สำเร็จ ให้เข้าสู่ระบบบัญชี PostDee เดียวกันบนคอมพิวเตอร์ที่ postdee.app แล้วเชื่อมที่นั่น จากนั้นโพสต์จากมือถือได้ตามปกติ';
const _instagramHintThaiWeb = 'ยังเชื่อม Instagram ไม่สำเร็จ\n$_instagramGuideThai';
const _instagramHintThai = '$_instagramHintThaiWeb\n$_computerThai';
const _threadsHintThai =
    'ยังเชื่อม Threads ไม่สำเร็จ\n$_threadsGuideThai\n$_computerThai';
const _facebookHintThai = 'ยังเชื่อม Instagram ผ่าน Facebook ไม่สำเร็จ\n'
    'บัญชี Instagram ต้องเป็นบัญชีมืออาชีพที่ผูกกับเพจ Facebook ที่คุณดูแล ถ้ายังไม่ได้ผูก ให้เชื่อมด้วยชื่อผู้ใช้และรหัสผ่าน Instagram แทน\n'
    '$_computerThai';

List<SocialConnectionResult> _connections(
        {bool instagram = false,
        bool threads = false,
        bool facebookLogin = false}) =>
    [
      const SocialConnectionResult(
          platform: 'TIKTOK', connected: true, displayName: 'Engkarat'),
      const SocialConnectionResult(
          platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(
          platform: 'INSTAGRAM_REELS',
          connected: instagram,
          displayName: instagram ? 'shop.ig' : null,
          facebookLoginAvailable: facebookLogin),
      const SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
      SocialConnectionResult(
          platform: 'THREADS',
          connected: threads,
          displayName: threads ? 'shop.threads' : null),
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

  /// The platforms a connection link was asked for, in order.
  final linkRequests = <String>[];

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, int? setNumber}) async {
    linkRequests.add(platform);
    return SocialConnectLinkResult(
        connectUrl: 'https://app.postproxy.dev/connect/$platform',
        nonce: _nonce,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)));
  }

  /// Instagram links asked for through Facebook sign-in, as their count.
  int facebookLinkRequests = 0;

  @override
  Future<SocialConnectLinkResult> createInstagramConnectionLinkThroughFacebook(
      {String? returnTarget, int? setNumber}) async {
    facebookLinkRequests++;
    return SocialConnectLinkResult(
        connectUrl: 'https://app.postproxy.dev/connect/facebook',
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

final _hint = _key('connections-instagram-sign-in-hint');
final _instagramGuideNote = _key('connect-guide-instagram-sign-in-note');
final _proCheckInHint = _key('connections-instagram-pro-check');

/// The message text of the notice found by [notice], not its icon.
Finder _messageOf(Finder notice) => find.descendant(
    of: notice,
    matching: find.byWidgetPredicate(
        (widget) => widget is Text && (widget.data ?? '').contains('Instagram')));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Connect [platform] through the guide, leave for its page and come back.
Future<void> _connectAndReturn(WidgetTester tester, String platform) async {
  await _tap(tester, _key('profile-platform-connect-$platform'));
  await _tap(tester, _key('connect-guide-continue'));
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await tester.pump();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'owner-a', idToken: 'token'));
    PostDeeLayout.debugIsWebOverride = false;
  });

  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets(
      'the Instagram and Threads guides say what their sign-in needs; others do not',
      (tester) async {
    await tester.pumpWidget(_app(_Api(_connections())));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
    expect(_instagramGuideNote, findsOneWidget);
    expect(findDisplayText(_instagramGuideThai), findsOneWidget);
    await _tap(tester, _key('connect-guide-close'));

    await _tap(tester, _key('profile-platform-connect-THREADS'));
    expect(_instagramGuideNote, findsOneWidget);
    expect(findDisplayText(_threadsGuideThai), findsOneWidget);
    await _tap(tester, _key('connect-guide-close'));

    for (final platform in ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS']) {
      final connect = _key('profile-platform-connect-$platform');
      if (connect.evaluate().isEmpty) continue;
      await _tap(tester, connect);
      expect(_instagramGuideNote, findsNothing, reason: platform);
      await _tap(tester, _key('connect-guide-close'));
    }
  });

  testWidgets(
      'an Instagram attempt that brings back no account says what to check',
      (tester) async {
    final api = _Api(_connections());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'INSTAGRAM_REELS');

    expect(api.attemptNonces, [_nonce]);
    expect(_hint, findsOneWidget);
    expect(findDisplayText(_instagramHintThai), findsOneWidget);
    // Only the attempt came back empty: the channels stay as they were.
    expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsNothing);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-connect-INSTAGRAM_REELS'), findsOneWidget);
    expect(_key('connections-youtube-channel-hint'), findsNothing);

    // After switching to a professional account the same attempt can still
    // finish, and the hint goes away.
    api
      ..consumesAttempt = true
      ..afterAttempt = _connections(instagram: true);
    await _tap(tester, _key('profile-platforms-refresh'));
    expect(api.attemptNonces, [_nonce, _nonce]);
    expect(_hint, findsNothing);
    expect(
        _key('connections-connected-message-INSTAGRAM_REELS'), findsOneWidget);
  });

  testWidgets('a Threads attempt that brings back no account says what to check',
      (tester) async {
    final api = _Api(_connections());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'THREADS');

    expect(_hint, findsOneWidget);
    expect(findDisplayText(_threadsHintThai), findsOneWidget);
    expect(findDisplayText(_instagramHintThai), findsNothing);
  });

  testWidgets('the next connect clears the hint', (tester) async {
    final api = _Api(_connections());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _connectAndReturn(tester, 'INSTAGRAM_REELS');
    expect(_hint, findsOneWidget);

    await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
    await _tap(tester, _key('connect-guide-continue'));
    expect(_hint, findsNothing);
  });

  testWidgets('a connected Instagram attempt shows no hint', (tester) async {
    final api = _Api(_connections())
      ..consumesAttempt = true
      ..afterAttempt = _connections(instagram: true);
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'INSTAGRAM_REELS');

    expect(
        _key('connections-connected-message-INSTAGRAM_REELS'), findsOneWidget);
    expect(_hint, findsNothing);
  });

  testWidgets('Facebook and TikTok keep their quiet return', (tester) async {
    final api = _Api(_connections()
        .map((c) => c.platform == 'TIKTOK'
            ? const SocialConnectionResult(platform: 'TIKTOK', connected: false)
            : c)
        .toList());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'FACEBOOK_REELS');
    expect(_hint, findsNothing);
    await _connectAndReturn(tester, 'TIKTOK');
    expect(_hint, findsNothing);
    expect(api.attemptNonces, hasLength(2));
  });

  testWidgets(
      'a failed Instagram link keeps the channels and the attempt, and shows the hint',
      (tester) async {
    final api = _Api(_connections())
      ..attemptError = const ApiException('provider said no',
          statusCode: 502, code: 'SOCIAL_CONNECTION_FAILED');
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'INSTAGRAM_REELS');

    expect(_hint, findsOneWidget);
    expect(findDisplayText(_instagramHintThai), findsOneWidget);
    expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsNothing);
    expect(_key('profile-platforms-retry'), findsNothing);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(find.textContaining('provider said no'), findsNothing);

    // The attempt was kept, so a later refresh can still finish it.
    api
      ..attemptError = null
      ..consumesAttempt = true
      ..afterAttempt = _connections(instagram: true);
    await _tap(tester, _key('profile-platforms-refresh'));
    expect(api.attemptNonces, [_nonce, _nonce]);
    expect(_hint, findsNothing);
    expect(
        _key('connections-connected-message-INSTAGRAM_REELS'), findsOneWidget);
  });

  testWidgets('a failed Threads link shows the Threads hint', (tester) async {
    final api = _Api(_connections())
      ..attemptError = const ApiException('provider said no',
          statusCode: 502, code: 'SOCIAL_CONNECTION_FAILED');
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'THREADS');

    expect(findDisplayText(_threadsHintThai), findsOneWidget);
    expect(_key('profile-platforms-retry'), findsNothing);
  });

  testWidgets('English', (tester) async {
    await tester.pumpWidget(
        _app(_Api(_connections()), locale: const Locale('en')));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
    expect(
        findDisplayText(
            "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.\n"
            "Sign in with your Instagram username and password, which is not your Facebook password. Don't use the Facebook button: the page can get stuck there.\n"
            'If you signed up for Instagram with Facebook or forgot the password, tap "Forgot password" on that page to set one first.'),
        findsOneWidget);
    await _tap(tester, _key('connect-guide-continue'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(
        findDisplayText('Instagram is not connected yet.\n'
            "A personal account cannot connect. You can switch to a professional account for free in the Instagram app's settings.\n"
            "Sign in with your Instagram username and password, which is not your Facebook password. Don't use the Facebook button: the page can get stuck there.\n"
            'If you signed up for Instagram with Facebook or forgot the password, tap "Forgot password" on that page to set one first.\n'
            'If connecting on your phone does not work, sign in to the same PostDee account on a computer at postdee.app and connect there. Then post from your phone as usual.'),
        findsOneWidget);
  });

  testWidgets('Japanese uses its own words, not English', (tester) async {
    await tester.pumpWidget(
        _app(_Api(_connections()), locale: const Locale('ja')));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester, 'THREADS');

    expect(_hint, findsOneWidget);
    expect(find.textContaining('Threads is not connected yet'), findsNothing);
    expect(find.textContaining('Threads'), findsWidgets);
  });

  testWidgets('the Instagram guide keeps "ครีเอเตอร์" on one line',
      (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // The app's own font, so the line breaks fall where a phone puts them.
    await tester.runAsync(() async {
      final fonts = FontLoader('Anuphan');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        fonts.addFont(
            rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
      }
      await fonts.load();
    });
    await tester.pumpWidget(_app(_Api(_connections())));
    await tester.pumpAndSettle();

    await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
    expectWordOnOneLine(
        tester,
        find.descendant(
            of: _key('connect-guide-step-2'),
            matching: find.byWidgetPredicate((widget) =>
                widget is Text && (widget.data ?? '').contains('Instagram'))),
        'ครีเอเตอร์');
  });

  for (final (width, scale) in [(393.0, 1.0), (360.0, 1.3)]) {
    testWidgets(
        'the Instagram sign-in lines keep their words whole at $width dp, ${scale}x text',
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
      await tester.pumpWidget(_app(_Api(_connections())));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      for (final word in ['มืออาชีพ', 'ชื่อผู้ใช้', 'รหัสผ่าน', 'Facebook']) {
        expectWordOnOneLine(tester, _messageOf(_instagramGuideNote), word);
      }
      await _tap(tester, _key('connect-guide-continue'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(_hint, findsOneWidget);
      for (final word in [
        'มืออาชีพ',
        'ชื่อผู้ใช้',
        'รหัสผ่าน',
        'Facebook',
        'จำรหัส',
        'ลืมรหัสผ่าน'
      ]) {
        expectWordOnOneLine(tester, _messageOf(_hint), word);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_app(_Api(_connections())));
    await tester.pumpAndSettle();
    await _tap(tester, _key('profile-platform-connect-THREADS'));
    expect(_instagramGuideNote, findsOneWidget);
    await _tap(tester, _key('connect-guide-continue'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(_hint, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('website', () {
    setUp(() => PostDeeLayout.debugIsWebOverride = true);

    Future<void> openInstagramTab(WidgetTester tester) async {
      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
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
      await openInstagramTab(tester);

      // The seller may only have glanced back before finishing there.
      await switchTabAndBack(tester);
      expect(api.attemptNonces, [_nonce]);
      expect(_hint, findsNothing);

      await _tap(tester, _key('connections-web-done'));
      expect(api.attemptNonces, [_nonce, _nonce]);
      expect(_hint, findsOneWidget);

      // Coming back from another tab keeps it while Instagram still has no
      // account.
      await switchTabAndBack(tester);
      expect(_hint, findsOneWidget);

      api
        ..consumesAttempt = true
        ..afterAttempt = _connections(instagram: true);
      await switchTabAndBack(tester);
      expect(_hint, findsNothing);
    });

    testWidgets('the Channels page shows the hint', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api, webLayout: true));
      await tester.pumpAndSettle();
      await openInstagramTab(tester);

      await _tap(tester, _key('connections-web-done'));

      expect(_hint, findsOneWidget);
      expect(findDisplayText(_instagramHintThaiWeb), findsOneWidget);
      expect(_proCheckInHint, findsOneWidget);
    });
  });

  // 2026-12-16: where the server allows it, Instagram can also be connected
  // by signing in through Facebook (an account linked to a Facebook Page).
  group('Facebook sign-in for Instagram', () {
    final facebookInGuide = _key('connect-guide-instagram-facebook-login');
    final facebookInHint = _key('connections-instagram-facebook-login');
    final instagramInHint = _key('connections-instagram-own-login');

    testWidgets('the guide offers it, and it asks for a Facebook link',
        (tester) async {
      final api = _Api(_connections(facebookLogin: true));
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(facebookInGuide, findsOneWidget);
      expect(
          findDisplayText(
              'ถ้าบัญชี Instagram ผูกกับเพจ Facebook ที่คุณดูแลอยู่แล้ว เชื่อมผ่าน Facebook แทนได้ โดยเข้าสู่ระบบด้วยบัญชี Facebook ของคุณ'),
          findsOneWidget);
      await _tap(tester, facebookInGuide);
      expect(_key('connect-guide-sheet'), findsNothing);
      expect(api.facebookLinkRequests, 1);
      expect(api.linkRequests, isEmpty);

      // The attempt comes back empty: the Facebook hint, and a way back to
      // Instagram's own sign-in, which opens the guide first.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(findDisplayText(_facebookHintThai), findsOneWidget);
      expect(facebookInHint, findsNothing);
      expect(_proCheckInHint, findsOneWidget);
      await _tap(tester, instagramInHint);
      await _tap(tester, _key('connect-guide-continue'));
      expect(api.linkRequests, ['INSTAGRAM_REELS']);
      expect(api.facebookLinkRequests, 1);
    });

    testWidgets(
        'the hint after an Instagram sign-in offers Facebook without the guide',
        (tester) async {
      final api = _Api(_connections(facebookLogin: true));
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await _connectAndReturn(tester, 'INSTAGRAM_REELS');
      expect(findDisplayText(_instagramHintThai), findsOneWidget);
      expect(instagramInHint, findsNothing);

      await _tap(tester, facebookInHint);
      expect(_key('connect-guide-sheet'), findsNothing);
      expect(api.facebookLinkRequests, 1);
      expect(_hint, findsNothing);
    });

    testWidgets('not offered where the server says nothing, nor for Threads',
        (tester) async {
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(facebookInGuide, findsNothing);
      await _tap(tester, _key('connect-guide-continue'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(_hint, findsOneWidget);
      expect(facebookInHint, findsNothing);

      api.connections = _connections(facebookLogin: true);
      await _tap(tester, _key('profile-platforms-refresh'));
      await _tap(tester, _key('profile-platform-connect-THREADS'));
      expect(facebookInGuide, findsNothing);
      await _tap(tester, _key('connect-guide-close'));
      expect(api.facebookLinkRequests, 0);
    });

    testWidgets('English and Japanese', (tester) async {
      await tester.pumpWidget(_app(_Api(_connections(facebookLogin: true)),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(findDisplayText('Connect through Facebook'), findsOneWidget);
      await _tap(tester, _key('connect-guide-close'));

      await tester.pumpWidget(_app(_Api(_connections(facebookLogin: true)),
          locale: const Locale('ja')));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(findDisplayText('Facebook経由で連携'), findsOneWidget);
    });
  });

  // Owner pick 2026-12-14 (option 3): both places that talk about Instagram's
  // professional account open the check that asks whether the profile shows
  // the professional dashboard, then shows how to switch or what else to try.
  group('professional-account check', () {
    final proCheckInGuide = _key('connect-guide-instagram-pro-check');
    final proGuide = _key('instagram-pro-guide');
    final connectGuide = _key('connect-guide-sheet');

    testWidgets('the Instagram guide opens it, and connecting there continues',
        (tester) async {
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(proCheckInGuide, findsOneWidget);
      expect(findDisplayText('ดูวิธีเปลี่ยนเป็นบัญชีมืออาชีพ'), findsOneWidget);
      await _tap(tester, proCheckInGuide);
      expect(proGuide, findsOneWidget);

      await _tap(tester, _key('instagram-pro-guide-professional'));
      await _tap(tester, _key('instagram-pro-guide-connect'));
      expect(proGuide, findsNothing);
      expect(connectGuide, findsNothing);
      expect(api.linkRequests, ['INSTAGRAM_REELS']);
    });

    testWidgets('closing it leaves the guide open and asks for nothing',
        (tester) async {
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      await _tap(tester, proCheckInGuide);
      await _tap(tester, _key('instagram-pro-guide-close'));
      expect(proGuide, findsNothing);
      expect(connectGuide, findsOneWidget);
      expect(api.linkRequests, isEmpty);
    });

    testWidgets('only the Instagram guide has it', (tester) async {
      await tester.pumpWidget(_app(_Api(_connections())));
      await tester.pumpAndSettle();

      for (final platform in [
        'THREADS',
        'TIKTOK',
        'YOUTUBE_SHORTS',
        'FACEBOOK_REELS'
      ]) {
        final connect = _key('profile-platform-connect-$platform');
        if (connect.evaluate().isEmpty) continue;
        await _tap(tester, connect);
        expect(proCheckInGuide, findsNothing, reason: platform);
        await _tap(tester, _key('connect-guide-close'));
      }
    });

    testWidgets(
        'the hint after an Instagram attempt opens it, and connecting there starts again',
        (tester) async {
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await _connectAndReturn(tester, 'INSTAGRAM_REELS');
      expect(_proCheckInHint, findsOneWidget);

      await _tap(tester, _proCheckInHint);
      await _tap(tester, _key('instagram-pro-guide-personal'));
      await _tap(tester, _key('instagram-pro-guide-connect'));
      expect(proGuide, findsNothing);
      // A new connect starts with its guide, like the channel's button.
      expect(connectGuide, findsOneWidget);
      await _tap(tester, _key('connect-guide-continue'));
      expect(api.linkRequests, ['INSTAGRAM_REELS', 'INSTAGRAM_REELS']);
    });

    testWidgets('the Threads hint has no check', (tester) async {
      await tester.pumpWidget(_app(_Api(_connections())));
      await tester.pumpAndSettle();
      await _connectAndReturn(tester, 'THREADS');
      expect(_hint, findsOneWidget);
      expect(_proCheckInHint, findsNothing);
    });
  });
}
