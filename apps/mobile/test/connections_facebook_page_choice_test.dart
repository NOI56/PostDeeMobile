import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';

import 'support/connect_guide.dart';
import 'support/line_break_expectations.dart';

// PostProxy switch, PR 2: a Facebook login that can post to several Pages
// asks the member which Page to use, and a connection still being read is
// checked again automatically.
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';

const _facebookOff =
    SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false);
const _facebookOn = SocialConnectionResult(
    platform: 'FACEBOOK_REELS', connected: true, displayName: 'Shop Two');

const _choiceRequired = ApiException(
  'Choose a Page',
  statusCode: 409,
  code: socialFacebookPageChoiceRequiredCode,
  facebookPages: [
    SocialFacebookPageOption(
        id: 'p1', name: 'Shop One', avatarUrl: 'https://cdn.example/p1.jpg'),
    SocialFacebookPageOption(id: 'p2', name: 'Shop Two'),
  ],
);

ApiException _pending([int? seconds = 2]) => ApiException('Still reading',
    statusCode: 409,
    code: socialConnectionPendingCode,
    retryAfterSeconds: seconds);

const _pageMissing = ApiException('No Page',
    statusCode: 409, code: socialFacebookPageMissingCode);

const _pageInvalid = ApiException('Bad Page',
    statusCode: 400, code: socialFacebookPageInvalidCode);

/// A successful attempt refresh in [_Api.attemptAnswers].
const _connected = 'connected';

class _Api extends PostDeeApiClient {
  List<SocialConnectionResult> connections = const [_facebookOff];

  /// Answers to attempt refreshes in order; the last one repeats.
  List<Object> attemptAnswers = const [_connected];
  final attemptNonces = <String>[];
  final chosen = <(String, String)>[];
  int plainRefreshes = 0;

  /// Thrown by the next Page choice only.
  Object? chooseError;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      connections;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async {
    plainRefreshes++;
    return connections;
  }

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
    chosen.add((nonce, pageId));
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
          {String? returnTarget, int? setNumber}) async =>
      SocialConnectLinkResult(
          connectUrl: 'https://app.postproxy.dev/connect/$platform',
          nonce: _nonce,
          expiresAt: DateTime.now().add(const Duration(minutes: 10)));

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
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
final _sheet = _key('facebook-page-choice-sheet');
final _refreshButton = _key('profile-platforms-refresh');
final _connectFacebook = _key('profile-platform-connect-FACEBOOK_REELS');
final _disconnectFacebook = _key('profile-platform-disconnect-FACEBOOK_REELS');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Taps a channel's Connect or Reconnect button and continues past the guide
/// that opens first, then settles like [_tap].
Future<void> _tapConnect(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await continueConnectGuide(tester);
  await tester.pumpAndSettle();
}

/// Starts a Facebook connect attempt past the guide and clears any note.
Future<void> _startFacebookAttempt(WidgetTester tester) async {
  await _tapConnect(tester, _connectFacebook);
  ScaffoldMessenger.of(tester.element(_refreshButton)).clearSnackBars();
  await tester.pumpAndSettle();
}

/// Taps refresh without settling, for answers that keep a spinner turning.
Future<void> _tapRefresh(WidgetTester tester) async {
  await tester.ensureVisible(_refreshButton);
  await tester.tap(_refreshButton);
  await tester.pump();
  await tester.pump();
}

/// Snack bars queue, so wait for [text] to come up.
Future<void> _expectSnackBar(WidgetTester tester, String text) async {
  for (var i = 0; i < 20 && find.text(text).evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  expect(find.text(text), findsOneWidget);
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-a', idToken: 'token')));
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('lists the Pages, and picking one connects Facebook',
      (tester) async {
    final api = _Api()..attemptAnswers = const [_choiceRequired];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _startFacebookAttempt(tester);
    await _tap(tester, _refreshButton);

    expect(_sheet, findsOneWidget);
    expect(find.text('เลือกเพจ Facebook'), findsOneWidget);
    expect(
        findDisplayText('บัญชี Facebook นี้ดูแลหลายเพจ เลือกเพจที่จะให้ PostDee โพสต์'),
        findsOneWidget);
    expect(find.text('Shop One'), findsOneWidget);
    expect(find.text('Shop Two'), findsOneWidget);
    // A Page with a picture shows it; one without gets the plain placeholder.
    expect(_key('facebook-page-avatar-p1'), findsOneWidget);
    expect(_key('facebook-page-avatar-placeholder-p2'), findsOneWidget);
    // No spinner behind a list that is waiting for the member.
    expect(
        find.descendant(
            of: _connectFacebook, matching: find.byType(CircularProgressIndicator)),
        findsNothing);

    await _tap(tester, _key('facebook-page-option-p2'));

    expect(api.chosen, [(_nonce, 'p2')]);
    expect(_sheet, findsNothing);
    expect(_disconnectFacebook, findsOneWidget);
    expect(_key('profile-platform-connected-FACEBOOK_REELS'), findsOneWidget);
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);

    // The attempt is finished, so the next refresh is an ordinary one.
    await _tap(tester, _refreshButton);
    expect(api.attemptNonces, [_nonce]);
    expect(api.plainRefreshes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the list changes nothing and the next refresh offers it again',
      (tester) async {
    final api = _Api()..attemptAnswers = const [_choiceRequired];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _startFacebookAttempt(tester);
    await _tap(tester, _refreshButton);
    expect(_sheet, findsOneWidget);

    await _tap(tester, _key('facebook-page-choice-close'));

    expect(_sheet, findsNothing);
    expect(api.chosen, isEmpty);
    expect(_connectFacebook, findsOneWidget);
    expect(findDisplayText('เชื่อมต่อแล้ว 0/4 ช่องทาง'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    await _tap(tester, _refreshButton);
    expect(api.attemptNonces, [_nonce, _nonce]);
    expect(api.plainRefreshes, 0);
    expect(_sheet, findsOneWidget);
  });

  testWidgets('a Page the server refuses explains itself and offers the list again',
      (tester) async {
    final api = _Api()
      ..attemptAnswers = const [_choiceRequired]
      ..chooseError = _pageInvalid;
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _startFacebookAttempt(tester);
    await _tap(tester, _refreshButton);
    await _tap(tester, _key('facebook-page-option-p1'));

    await _expectSnackBar(tester, 'เลือกเพจนี้ไม่ได้ กรุณาเลือกใหม่');
    await tester.pumpAndSettle();
    // A fresh refresh with the same attempt reopened the list.
    expect(api.attemptNonces, [_nonce, _nonce]);
    expect(_sheet, findsOneWidget);

    await _tap(tester, _key('facebook-page-option-p2'));
    expect(api.chosen, [(_nonce, 'p1'), (_nonce, 'p2')]);
    expect(_disconnectFacebook, findsOneWidget);
  });

  testWidgets('a connection still being set up is checked again on its own',
      (tester) async {
    final api = _Api()..attemptAnswers = [_pending(1), _connected];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _startFacebookAttempt(tester);
    await _tapRefresh(tester);

    expect(api.attemptNonces, hasLength(1));
    expect(findDisplayText('กำลังตั้งค่าเพจ Facebook...'), findsOneWidget);
    expect(_key('profile-platforms-progress'), findsOneWidget);
    expect(_refreshButton, findsNothing);
    expect(find.byType(SnackBar), findsNothing);

    // One second is raised to the two-second minimum.
    await tester.pump(const Duration(milliseconds: 1500));
    expect(api.attemptNonces, hasLength(1));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(api.attemptNonces, [_nonce, _nonce]);
    expect(findDisplayText('กำลังตั้งค่าเพจ Facebook...'), findsNothing);
    expect(_disconnectFacebook, findsOneWidget);
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('another platform still being finished is not called a Facebook Page',
      (tester) async {
    final api = _Api()..attemptAnswers = [_pending(2)];
    await tester.pumpWidget(_app(api, locale: const Locale('en')));
    await tester.pumpAndSettle();

    await _tapConnect(tester, _key('profile-platform-connect-TIKTOK'));
    ScaffoldMessenger.of(tester.element(_refreshButton)).clearSnackBars();
    await tester.pumpAndSettle();
    await _tapRefresh(tester);

    expect(findDisplayText('Finishing the connection...'), findsOneWidget);
    expect(findDisplayText('Setting up your Facebook Page...'), findsNothing);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
    }
    await _expectSnackBar(tester,
        'The connection is not finished yet. Wait a moment, then tap refresh.');
    expect(find.textContaining('Facebook Page'), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('a long wait is capped at ten seconds and can lead to the Page list',
      (tester) async {
    final api = _Api()..attemptAnswers = [_pending(60), _choiceRequired];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _startFacebookAttempt(tester);
    await _tapRefresh(tester);

    await tester.pump(const Duration(milliseconds: 9900));
    expect(api.attemptNonces, hasLength(1));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(api.attemptNonces, hasLength(2));
    expect(_sheet, findsOneWidget);
  });

  testWidgets('after six automatic checks it asks the member to refresh',
      (tester) async {
    final api = _Api()..attemptAnswers = [_pending(2)];
    await tester.pumpWidget(_app(api, locale: const Locale('en')));
    await tester.pumpAndSettle();

    await _startFacebookAttempt(tester);
    await _tapRefresh(tester);
    expect(findDisplayText('Setting up your Facebook Page...'), findsOneWidget);

    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
    }
    await _expectSnackBar(tester,
        'Your Facebook Page is still being set up. Wait a moment, then tap refresh.');
    // The first check plus six automatic ones, and no more.
    expect(api.attemptNonces, hasLength(7));
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(api.attemptNonces, hasLength(7));
    expect(findDisplayText('Setting up your Facebook Page...'), findsNothing);
    expect(_refreshButton, findsOneWidget);

    // The attempt is kept, so the member's refresh can still finish it.
    api.attemptAnswers = const [_connected];
    await _tap(tester, _refreshButton);
    expect(api.attemptNonces, hasLength(8));
    expect(_disconnectFacebook, findsOneWidget);
  });

  testWidgets('leaving the screen stops the automatic checks', (tester) async {
    final api = _Api()..attemptAnswers = [_pending(2)];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _startFacebookAttempt(tester);
    await _tapRefresh(tester);
    expect(api.attemptNonces, hasLength(1));

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 30));
    expect(api.attemptNonces, hasLength(1));
  });

  for (final (locale, message) in [
    (
      const Locale('th'),
      'ไม่ได้แชร์เพจ Facebook ให้ PostDee กรุณากดเชื่อมต่ออีกครั้งแล้วเลือกเพจ'
    ),
    (
      const Locale('en'),
      'No Facebook Page was shared. Connect again and choose a Page.'
    ),
  ]) {
    testWidgets('no Page shared explains itself in ${locale.languageCode}',
        (tester) async {
      final api = _Api()..attemptAnswers = const [_pageMissing];
      await tester.pumpWidget(_app(api, locale: locale));
      await tester.pumpAndSettle();

      await _startFacebookAttempt(tester);
      await _tap(tester, _refreshButton);

      await _expectSnackBar(tester, message);
      // The channel list stays; the attempt is over.
      expect(_connectFacebook, findsOneWidget);
      expect(_key('profile-platforms-retry'), findsNothing);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await _tap(tester, _refreshButton);
      expect(api.attemptNonces, [_nonce]);
      expect(api.plainRefreshes, 1);
    });
  }

  testWidgets('a choice answer with no Pages reads as no Page shared',
      (tester) async {
    final api = _Api()
      ..attemptAnswers = const [
        ApiException('Choose',
            statusCode: 409, code: socialFacebookPageChoiceRequiredCode),
      ];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _startFacebookAttempt(tester);
    await _tap(tester, _refreshButton);

    expect(_sheet, findsNothing);
    await _expectSnackBar(tester,
        'ไม่ได้แชร์เพจ Facebook ให้ PostDee กรุณากดเชื่อมต่ออีกครั้งแล้วเลือกเพจ');
  });

  for (final (code, title) in [
    ('en', 'Choose a Facebook Page'),
    ('vi', 'Chọn Trang Facebook'),
    ('tl', 'Pumili ng Facebook Page'),
  ]) {
    testWidgets('the Page list speaks $code', (tester) async {
      final api = _Api()..attemptAnswers = const [_choiceRequired];
      await tester.pumpWidget(_app(api, locale: Locale(code)));
      await tester.pumpAndSettle();

      await _startFacebookAttempt(tester);
      await _tap(tester, _refreshButton);

      expect(find.text(title), findsOneWidget);
      // The member's own Page names are never translated.
      expect(find.text('Shop One'), findsOneWidget);
    });
  }

  test('new copy is translated for Vietnamese and Filipino', () {
    for (final english in [
      'Choose a Facebook Page',
      'This Facebook account manages several Pages. Choose the Page PostDee should post to.',
      'Setting up your Facebook Page...',
      'Your Facebook Page is still being set up. Wait a moment, then tap refresh.',
      'No Facebook Page was shared. Connect again and choose a Page.',
      'This Page cannot be used. Please choose again.',
      'Could not choose the Page. Please try again.',
      'Finishing the connection...',
      'The connection is not finished yet. Wait a moment, then tap refresh.',
    ]) {
      expect(postDeeUiTranslations.containsKey(english), isTrue,
          reason: english);
      expect(english.toLowerCase(), isNot(contains('post' 'proxy')));
      expect(english.toLowerCase(), isNot(contains('post' 'peer')));
    }
  });
}
