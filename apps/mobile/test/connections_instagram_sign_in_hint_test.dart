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
const _threadsGuideThai =
    'บัญชี Instagram ต้องมีโปรไฟล์ Threads ถ้ายังไม่มี ให้เปิดแอป Threads เพื่อสร้างก่อน\n'
    'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram ซึ่งเป็นคนละรหัสกับ Facebook\n'
    'ถ้าเคยสมัคร Instagram ด้วย Facebook หรือจำรหัสไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้านั้นเพื่อตั้งรหัสก่อน';
// 2026-12-21: the hint after an attempt is one short line per check (owner:
// the earlier five long sentences took fifteen lines on a phone). The
// connect guide keeps its fuller sentences.
const _signInThai = 'ใช้รหัส Instagram ไม่ใช่ Facebook\n'
    'ไม่มีหรือลืมรหัส ให้กด "ลืมรหัสผ่าน"';
// 2026-12-16: on a phone Instagram's page can hand the seller to the
// Instagram app, so the phone app's hint also points to the website on a
// computer. The website itself does not say it.
const _computerThai =
    'ยังไม่ได้ ลองเชื่อมบนคอมพิวเตอร์ที่ postdee.app ด้วยบัญชีเดียวกัน';
const _instagramHintThaiWeb = 'ยังเชื่อม Instagram ไม่สำเร็จ\n'
    'ต้องเป็นบัญชีมืออาชีพ เปลี่ยนได้ฟรี\n'
    '$_signInThai';
const _instagramHintThai = '$_instagramHintThaiWeb\n$_computerThai';
const _threadsHintThai = 'ยังเชื่อม Threads ไม่สำเร็จ\n'
    'Instagram ต้องมีโปรไฟล์ Threads\n'
    '$_signInThai\n'
    '$_computerThai';
// 2026-12-16: Instagram's Connect asks the account type first instead of
// opening the guide; its sheet keeps the forgotten-password line.
const _instagramForgotThai =
    'จำรหัส Instagram ไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้าเข้าสู่ระบบเพื่อตั้งรหัสใหม่';
const _facebookHintThai = 'ยังเชื่อมผ่าน Facebook ไม่สำเร็จ\n'
    'บัญชีมืออาชีพต้องผูกกับเพจ Facebook\n'
    'ยังไม่ผูก ให้เชื่อมผ่าน Instagram\n'
    '$_computerThai';

/// The most lines the phone's Instagram hint may draw at 393 dp: six today,
/// against twelve before 2026-12-21.
const _maxHintLines = 6;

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
final _typeSheet = _key('connect-account-type-sheet');
final _typeSheetClose = _key('connect-account-type-close');
final _professional = _key('connect-account-type-professional');
final _forgotNote = _key('connect-account-type-forgot-password');

/// The tap that goes on from the sheet that opens before [platform]'s
/// connection page: the account type sheet's professional account or Page
/// for Instagram and Facebook, the guide's Continue for the rest.
Finder _continueFor(String platform) => switch (platform) {
      'INSTAGRAM_REELS' => _professional,
      'FACEBOOK_REELS' => _key('connect-account-type-page'),
      _ => _key('connect-guide-continue'),
    };

/// The close button of the sheet open for [platform].
Finder _closeFor(String platform) =>
    const {'INSTAGRAM_REELS', 'FACEBOOK_REELS'}.contains(platform)
        ? _typeSheetClose
        : _key('connect-guide-close');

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

/// Connect [platform] through its guide or account type sheet, leave for
/// its page and come back.
Future<void> _connectAndReturn(WidgetTester tester, String platform) async {
  await _tap(tester, _key('profile-platform-connect-$platform'));
  await _tap(tester, _continueFor(platform));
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
      'the Instagram and Threads sheets say what their sign-in needs; others do not',
      (tester) async {
    await tester.pumpWidget(_app(_Api(_connections())));
    await tester.pumpAndSettle();

    // Instagram asks the account type (2026-12-16): personal cannot connect,
    // and a forgotten password is reset on the sign-in page.
    await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
    expect(_typeSheet, findsOneWidget);
    expect(_instagramGuideNote, findsNothing);
    expect(findDisplayText('ยังเชื่อมไม่ได้ เปลี่ยนเป็นมืออาชีพได้ฟรี'),
        findsOneWidget);
    expect(_forgotNote, findsOneWidget);
    expect(findDisplayText(_instagramForgotThai), findsOneWidget);
    await _tap(tester, _typeSheetClose);

    await _tap(tester, _key('profile-platform-connect-THREADS'));
    expect(_instagramGuideNote, findsOneWidget);
    expect(findDisplayText(_threadsGuideThai), findsOneWidget);
    await _tap(tester, _key('connect-guide-close'));

    for (final platform in ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS']) {
      final connect = _key('profile-platform-connect-$platform');
      if (connect.evaluate().isEmpty) continue;
      await _tap(tester, connect);
      expect(_instagramGuideNote, findsNothing, reason: platform);
      expect(_forgotNote, findsNothing, reason: platform);
      await _tap(tester, _closeFor(platform));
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
    await _tap(tester, _professional);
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

  // Since 2026-12-22 the return says the channel is not connected yet, without
  // this hint (connections_unfinished_connect_test.dart).
  testWidgets('Facebook and TikTok never show this hint', (tester) async {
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
            "Can't connect yet. Switching to professional is free."),
        findsOneWidget);
    expect(
        findDisplayText(
            'Forgot your Instagram password? Tap "Forgot password" on the sign-in page to set a new one.'),
        findsOneWidget);
    await _tap(tester, _professional);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(
        findDisplayText('Instagram is not connected yet.\n'
            'Professional accounts only, free to switch.\n'
            'Use your Instagram password, not your Facebook one.\n'
            'No password, or forgot it? Tap "Forgot password" there.\n'
            'Still not working? Connect on a computer at postdee.app with the same account.'),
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

  testWidgets('the Instagram sheet keeps "ครีเอเตอร์" on one line',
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
            of: _professional,
            matching: findDisplayText('บัญชีธุรกิจหรือครีเอเตอร์')),
        'ครีเอเตอร์');
  });

  for (final (width, scale) in [(393.0, 1.0), (393.0, 1.3), (360.0, 1.3)]) {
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
      await _tap(tester, _key('connect-account-type-details'));
      expectWordOnOneLine(tester,
          findDisplayText('ยังเชื่อมไม่ได้ เปลี่ยนเป็นมืออาชีพได้ฟรี'), 'มืออาชีพ');
      for (final word in ['ชื่อผู้ใช้', 'รหัสผ่าน', 'Instagram']) {
        expectWordOnOneLine(
            tester,
            findDisplayText(
                'เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram แล้วกดอนุญาต'),
            word);
      }
      for (final word in ['Instagram', 'ลืมรหัสผ่าน']) {
        expectWordOnOneLine(tester, _messageOf(_forgotNote), word);
      }
      await _tap(tester, _professional);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(_hint, findsOneWidget);
      for (final word in [
        'มืออาชีพ',
        'รหัสผ่าน',
        'Facebook',
        'ลืมรหัสผ่าน',
        'คอมพิวเตอร์',
        'บัญชีเดียวกัน',
        'postdee.app',
      ]) {
        expectWordOnOneLine(tester, _messageOf(_hint), word);
      }
      // No line of the short hint leaves a word alone (owner, 2026-12-06).
      expectNoShortLastLine(tester, _messageOf(_hint),
          width: tester
              .getSize(find
                  .ancestor(
                      of: _messageOf(_hint), matching: find.byType(Expanded))
                  .first)
              .width);
      expect(tester.takeException(), isNull);
    });
  }

  // Owner, 2026-12-06 and 2026-12-21: none of the short hints leaves a word
  // alone on a line, in Thai or English, at the sizes a phone uses.
  for (final (width, scale) in [(393.0, 1.0), (393.0, 1.3), (360.0, 1.3)]) {
    testWidgets(
        'the short hints leave no word alone at $width dp, ${scale}x text',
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

      Future<void> check(Locale locale, String platform,
          {bool throughFacebook = false}) async {
        // A fresh screen for every attempt.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
            _app(_Api(_connections(facebookLogin: true)), locale: locale));
        await tester.pumpAndSettle();
        await _tap(tester, _key('profile-platform-connect-$platform'));
        await _tap(
            tester,
            throughFacebook
                ? _key('connect-account-type-through-facebook')
                : _continueFor(platform));
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        final reason = '$locale $platform'
            '${throughFacebook ? ' through Facebook' : ''}';
        expect(_hint, findsOneWidget, reason: reason);
        expectNoShortLastLine(tester, _messageOf(_hint),
            width: tester
                .getSize(find
                    .ancestor(
                        of: _messageOf(_hint),
                        matching: find.byType(Expanded))
                    .first)
                .width);
      }

      for (final locale in const [Locale('th'), Locale('en')]) {
        await check(locale, 'INSTAGRAM_REELS');
        await check(locale, 'INSTAGRAM_REELS', throughFacebook: true);
        await check(locale, 'THREADS');
      }
      expect(tester.takeException(), isNull);
    });
  }

  // Owner, 2026-12-21: the hint read as a wall of text, about fifteen lines
  // on a phone. Each check now takes one short line.
  testWidgets('the Instagram hint stays short on a phone', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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

    await _connectAndReturn(tester, 'INSTAGRAM_REELS');

    expect(findDisplayText(_instagramHintThai), findsOneWidget);
    final lines = drawnLines(tester, _messageOf(_hint));
    expect(lines.length, lessThanOrEqualTo(_maxHintLines),
        reason: 'the hint drew ${lines.length} lines');
  });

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
      await _tap(tester, _professional);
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
    final facebookInSheet = _key('connect-account-type-through-facebook');
    final facebookInHint = _key('connections-instagram-facebook-login');
    final instagramInHint = _key('connections-instagram-own-login');

    testWidgets('the account type sheet offers it, and it asks for a Facebook link',
        (tester) async {
      final api = _Api(_connections(facebookLogin: true));
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(facebookInSheet, findsOneWidget);
      expect(findDisplayText('หรือเชื่อมด้วยวิธีอื่น'), findsOneWidget);
      expect(
          find.descendant(
              of: facebookInSheet,
              matching:
                  findDisplayText('สำหรับ Instagram ที่ผูกกับเพจ Facebook')),
          findsOneWidget);
      await _tap(tester, facebookInSheet);
      expect(_typeSheet, findsNothing);
      expect(api.facebookLinkRequests, 1);
      expect(api.linkRequests, isEmpty);

      // The attempt comes back empty: the Facebook hint, and a way back to
      // Instagram's own sign-in. That button already says how to sign in,
      // so it goes straight to it without asking the account type again.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(findDisplayText(_facebookHintThai), findsOneWidget);
      expect(facebookInHint, findsNothing);
      expect(_proCheckInHint, findsOneWidget);
      await _tap(tester, instagramInHint);
      expect(_typeSheet, findsNothing);
      expect(_key('connect-guide-sheet'), findsNothing);
      expect(api.linkRequests, ['INSTAGRAM_REELS']);
      expect(api.facebookLinkRequests, 1);
    });

    testWidgets(
        'the hint after an Instagram sign-in offers Facebook without a sheet',
        (tester) async {
      final api = _Api(_connections(facebookLogin: true));
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();
      await _connectAndReturn(tester, 'INSTAGRAM_REELS');
      expect(findDisplayText(_instagramHintThai), findsOneWidget);
      expect(instagramInHint, findsNothing);

      await _tap(tester, facebookInHint);
      expect(_key('connect-guide-sheet'), findsNothing);
      expect(_typeSheet, findsNothing);
      expect(api.facebookLinkRequests, 1);
      expect(_hint, findsNothing);
    });

    testWidgets('not offered where the server says nothing, nor for Threads',
        (tester) async {
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(facebookInSheet, findsNothing);
      expect(findDisplayText('หรือเชื่อมด้วยวิธีอื่น'), findsNothing);
      await _tap(tester, _professional);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(_hint, findsOneWidget);
      expect(facebookInHint, findsNothing);

      api.connections = _connections(facebookLogin: true);
      await _tap(tester, _key('profile-platforms-refresh'));
      await _tap(tester, _key('profile-platform-connect-THREADS'));
      expect(_key('connect-guide-sheet'), findsOneWidget);
      expect(_typeSheet, findsNothing);
      expect(facebookInSheet, findsNothing);
      await _tap(tester, _key('connect-guide-close'));
      expect(api.facebookLinkRequests, 0);
    });

    testWidgets('English and Japanese', (tester) async {
      await tester.pumpWidget(_app(_Api(_connections(facebookLogin: true)),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(findDisplayText('Through Facebook'), findsOneWidget);
      await _tap(tester, _typeSheetClose);

      await tester.pumpWidget(_app(_Api(_connections(facebookLogin: true)),
          locale: const Locale('ja')));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(findDisplayText('Facebook経由'), findsOneWidget);
      expect(find.text('Through Facebook'), findsNothing);
    });
  });

  // Owner pick 2026-12-14 (option 3): both places that talk about Instagram's
  // professional account open the check that asks whether the profile shows
  // the professional dashboard, then shows how to switch or what else to try.
  group('professional-account check', () {
    // Since 2026-12-16 the Instagram account type sheet opens it from
    // "ดูประเภทบัญชีของฉันได้จากที่ไหน", and its personal row opens the steps.
    final proCheckInSheet = _key('connect-account-type-where');
    final proGuide = _key('instagram-pro-guide');
    final connectGuide = _key('connect-guide-sheet');

    testWidgets('the Instagram sheet opens it, and connecting there continues',
        (tester) async {
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(proCheckInSheet, findsOneWidget);
      expect(findDisplayText('ดูประเภทบัญชีของฉันได้จากที่ไหน'), findsOneWidget);
      await _tap(tester, proCheckInSheet);
      expect(proGuide, findsOneWidget);

      await _tap(tester, _key('instagram-pro-guide-professional'));
      await _tap(tester, _key('instagram-pro-guide-connect'));
      expect(proGuide, findsNothing);
      expect(_typeSheet, findsNothing);
      expect(connectGuide, findsNothing);
      expect(api.linkRequests, ['INSTAGRAM_REELS']);
    });

    testWidgets('closing it leaves the sheet open and asks for nothing',
        (tester) async {
      final api = _Api(_connections());
      await tester.pumpWidget(_app(api));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      await _tap(tester, proCheckInSheet);
      await _tap(tester, _key('instagram-pro-guide-close'));
      expect(proGuide, findsNothing);
      expect(_typeSheet, findsOneWidget);
      expect(api.linkRequests, isEmpty);
    });

    testWidgets('only the Instagram sheet has it', (tester) async {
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
        expect(proCheckInSheet, findsNothing, reason: platform);
        expect(_key('connect-account-type-personal'), findsNothing,
            reason: platform);
        await _tap(tester, _closeFor(platform));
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
      // The check settled the account type, so the new connect goes
      // straight to Instagram's own sign-in (2026-12-16).
      expect(_typeSheet, findsNothing);
      expect(connectGuide, findsNothing);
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
