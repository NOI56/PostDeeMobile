import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';

import 'onboarding_english_test.dart' show loadOnboardingEnglishFonts;
import 'support/connect_guide.dart';
import 'support/line_break_expectations.dart';

// Accounts saved through the earlier publishing service carry
// `reconnectRequired: true` (2026-11-24). Connect channels shows them as
// needing a new connection instead of connected, and reconnecting is the
// ordinary connect flow for that platform and account set.

const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';
const _platforms = {
  'TIKTOK': 'TikTok',
  'YOUTUBE_SHORTS': 'YouTube Shorts',
  'INSTAGRAM_REELS': 'Instagram Reels',
  'FACEBOOK_REELS': 'Facebook Reels',
};

const _thaiNote = 'ต้องเชื่อมต่อใหม่ก่อนโพสต์';
const _englishNote = 'Reconnect before posting';

SocialConnectionResult _legacy(String platform,
        {String? displayName, String? connectionId}) =>
    SocialConnectionResult(
        platform: platform,
        connected: true,
        displayName: displayName,
        connectionId: connectionId,
        reconnectRequired: true);

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  List<SocialConnectionResult> connections;

  /// What the server answers once the seller's attempt is checked.
  List<SocialConnectionResult>? afterAttempt;
  Future<SocialConnectLinkResult>? connectGate;
  final connects = <(String, int?)>[];
  final disconnects = <String>[];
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
    connects.add((platform, setNumber));
    final gate = connectGate;
    if (gate != null) return gate;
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
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

Widget _app(_Api api,
    {Locale locale = const Locale('th'),
    double scale = 1,
    bool dark = false,
    List<Uri>? launches,
    ValueChanged<int>? changed}) {
  AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
  return MaterialApp(
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
          disableAnimations: true, textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: ConnectionsScreen(
      apiClient: api,
      onConnectionsChanged: changed,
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

/// Taps a channel's Connect or Reconnect button and continues past the guide
/// that opens first, then settles like [_tap].
Future<void> _tapConnect(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await continueConnectGuide(tester);
  await tester.pumpAndSettle();
}

void _readable(WidgetTester tester, Finder label) {
  final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: label, matching: find.byType(RichText)).first);
  expect(paragraph.didExceedMaxLines, isFalse);
  expect(
      paragraph.size.height,
      greaterThanOrEqualTo(
          paragraph.getMinIntrinsicHeight(paragraph.size.width) - 0.5));
}

SocialAccountSet _set(int number, List<SocialConnectionResult> connections,
        {bool primary = false, bool locked = false}) =>
    SocialAccountSet(
        setNumber: number,
        primary: primary,
        locked: locked,
        connections: connections);

SocialConnectionList _sets(List<SocialAccountSet> sets, {int limit = 2}) =>
    SocialConnectionList(
      sets.first.connections,
      multiAccountEnabled: true,
      accountSetLimit: limit,
      accountSetMax: 3,
      accountSets: sets,
    );

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-a', idToken: 'token')));
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.dark);
  });

  testWidgets(
      'a reconnect-required row shows the warning, keeps the account and '
      'reconnects through the connect flow', (tester) async {
    final api = _Api([
      _legacy('TIKTOK', displayName: '@legacy_shop', connectionId: 'tt-old'),
      const SocialConnectionResult(
          platform: 'YOUTUBE_SHORTS',
          connected: true,
          displayName: 'Shop TV',
          connectionId: 'yt-new'),
    ])
      ..afterAttempt = const [
        SocialConnectionResult(
            platform: 'TIKTOK',
            connected: true,
            displayName: '@legacy_shop',
            connectionId: 'tt-new'),
        SocialConnectionResult(
            platform: 'YOUTUBE_SHORTS',
            connected: true,
            displayName: 'Shop TV',
            connectionId: 'yt-new'),
      ];
    final launches = <Uri>[];
    final counts = <int>[];
    await tester
        .pumpWidget(_app(api, launches: launches, changed: counts.add));
    await tester.pumpAndSettle();

    // The account stays named; the green check gives way to the warning.
    expect(find.text('TikTok'), findsOneWidget);
    expect(find.text('@legacy_shop'), findsOneWidget);
    expect(_key('profile-platform-connected-TIKTOK'), findsNothing);
    expect(_key('profile-platform-reconnect-required-TIKTOK'), findsOneWidget);
    final icon =
        tester.widget<Icon>(_key('profile-platform-reconnect-required-TIKTOK'));
    expect(icon.color, AppTheme.warning);
    expect(findDisplayText(_thaiNote), findsOneWidget);
    expect(
        tester
            .widget<Text>(find.byKey(
                const ValueKey('profile-platform-reconnect-note-TIKTOK')))
            .style
            ?.color,
        AppTheme.warning);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsNothing);
    final reconnect = _key('profile-platform-reconnect-TIKTOK');
    expect(find.descendant(of: reconnect, matching: find.text('เชื่อมต่อใหม่')),
        findsOneWidget);
    // It is the ordinary connect button, only named for reconnecting.
    expect(tester.widget(reconnect), isA<FilledButton>());

    // The other channel is untouched.
    expect(_key('profile-platform-connected-YOUTUBE_SHORTS'), findsOneWidget);
    expect(_key('profile-platform-disconnect-YOUTUBE_SHORTS'), findsOneWidget);
    expect(_key('profile-platform-reconnect-note-YOUTUBE_SHORTS'), findsNothing);

    // Only the channel that can post counts.
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(counts, [1]);

    await _tapConnect(tester, reconnect);
    expect(api.connects, [('TIKTOK', null)]);
    expect(launches.single.path, '/connect/TIKTOK');
    expect(api.disconnects, isEmpty);

    // Back from the connect page, the refreshed answer is a usable account.
    await _tap(tester, _key('profile-platforms-refresh'));
    expect(api.attemptNonces, [_nonce]);
    expect(_key('profile-platform-reconnect-required-TIKTOK'), findsNothing);
    expect(_key('profile-platform-reconnect-note-TIKTOK'), findsNothing);
    expect(_key('profile-platform-connected-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(findDisplayText('เชื่อมต่อแล้ว 2/4 ช่องทาง'), findsOneWidget);
    expect(counts.last, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reconnect names the account to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_app(_Api([
        _legacy('TIKTOK', displayName: '@legacy_shop'),
      ])));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('เชื่อมต่อใหม่ TikTok @legacy_shop'),
          findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a pending reconnect keeps its button and size', (tester) async {
    final gate = Completer<SocialConnectLinkResult>();
    final api = _Api([_legacy('TIKTOK', displayName: '@legacy_shop')])
      ..connectGate = gate.future;
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    final reconnect = _key('profile-platform-reconnect-TIKTOK');
    final size = tester.getSize(reconnect);
    await tester.tap(reconnect);
    await continueConnectGuide(tester);
    expect(reconnect, findsOneWidget);
    expect(tester.getSize(reconnect), size);
    expect(tester.widget<ButtonStyleButton>(reconnect).onPressed, isNull);
    expect(
        find.descendant(
            of: reconnect, matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);
    gate.complete(SocialConnectLinkResult(
        connectUrl: 'https://app.postproxy.dev/connect/TIKTOK',
        nonce: _nonce,
        expiresAt: DateTime.now().add(const Duration(minutes: 10))));
    await tester.pumpAndSettle();
    expect(api.connects, [('TIKTOK', null)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reconnect starts connect for the selected account set',
      (tester) async {
    final api = _Api(_sets([
      _set(
          1,
          const [
            SocialConnectionResult(
                platform: 'TIKTOK',
                connected: true,
                displayName: '@one',
                connectionId: 'tt-1'),
          ],
          primary: true),
      _set(2, [
        _legacy('TIKTOK', displayName: '@two_old', connectionId: 'tt-2'),
        _legacy('INSTAGRAM_REELS',
            displayName: '@two_ig_old', connectionId: 'ig-2'),
      ]),
    ]));
    final counts = <int>[];
    await tester.pumpWidget(_app(api, changed: counts.add));
    await tester.pumpAndSettle();
    // Set 1 shows its usable account as today.
    expect(_key('profile-platform-connected-TIKTOK'), findsOneWidget);
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    // TikTok can post from set 1; set 2's old accounts cannot.
    expect(counts, [1]);

    await _tap(tester, _key('profile-account-set-selector'));
    await _tap(tester, _key('profile-account-set-2'));
    expect(findDisplayText('เชื่อมต่อแล้ว 0/4 ช่องทาง'), findsOneWidget);
    expect(find.text('@two_old'), findsOneWidget);
    expect(_key('profile-platform-reconnect-note-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-reconnect-note-INSTAGRAM_REELS'),
        findsOneWidget);
    expect(_key('profile-platform-connected-TIKTOK'), findsNothing);

    await _tapConnect(tester, _key('profile-platform-reconnect-INSTAGRAM_REELS'));
    expect(api.connects, [('INSTAGRAM_REELS', 2)]);
    expect(api.disconnects, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a set over the plan keeps disconnect for an old account, because it '
      'takes no new connection', (tester) async {
    final api = _Api(_sets([
      _set(
          1,
          const [
            SocialConnectionResult(
                platform: 'TIKTOK', connected: true, connectionId: 'tt-1'),
          ],
          primary: true),
      _set(
          2,
          [_legacy('TIKTOK', displayName: '@locked_old', connectionId: 'tt-2')],
          locked: true),
    ], limit: 1));
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _tap(tester, _key('profile-account-set-selector'));
    await _tap(tester, _key('profile-account-set-2'));
    expect(_key('profile-platform-reconnect-note-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-reconnect-required-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-reconnect-TIKTOK'), findsNothing);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(api.connects, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an answer without reconnectRequired renders as before',
      (tester) async {
    final api = _Api([
      SocialConnectionResult.fromJson(const {
        'platform': 'TIKTOK',
        'connected': true,
        'displayName': '@shop',
        'connectionId': 'tt-1',
      }),
      SocialConnectionResult.fromJson(
          const {'platform': 'YOUTUBE_SHORTS', 'connected': false}),
    ]);
    final counts = <int>[];
    await tester.pumpWidget(_app(api, changed: counts.add));
    await tester.pumpAndSettle();
    expect(_key('profile-platform-connected-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-disconnect-TIKTOK'), findsOneWidget);
    expect(_key('profile-platform-connect-YOUTUBE_SHORTS'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-platform-reconnect-TIKTOK')),
        findsNothing);
    expect(findDisplayText(_thaiNote), findsNothing);
    expect(find.text('เชื่อมต่อใหม่'), findsNothing);
    expect(find.byIcon(Icons.error_rounded), findsNothing);
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(counts, [1]);
    expect(tester.takeException(), isNull);
  });

  test('the new copy is translated for Vietnamese and Filipino', () {
    for (final english in ['Reconnect', _englishNote]) {
      expect(postDeeUiTranslations.containsKey(english), isTrue,
          reason: english);
    }
    expect(translatePostDeeEnglish('vi', 'Reconnect'), 'Kết nối lại');
    expect(translatePostDeeEnglish('tl', 'Reconnect'), 'Ikonekta muli');
    expect(translatePostDeeEnglish('vi', _englishNote),
        'Cần kết nối lại trước khi đăng');
    expect(translatePostDeeEnglish('tl', _englishNote),
        'Ikonekta muli bago mag-post');
  });

  for (final code in ['vi', 'tl']) {
    testWidgets('$code shows the reconnect row in its own language',
        (tester) async {
      await tester.pumpWidget(_app(
          _Api([_legacy('TIKTOK', displayName: '@legacy_shop')]),
          locale: Locale(code)));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: _key('profile-platform-reconnect-TIKTOK'),
              matching: find.text(code == 'vi' ? 'Kết nối lại' : 'Ikonekta muli')),
          findsOneWidget);
      expect(
          findDisplayText(code == 'vi'
              ? 'Cần kết nối lại trước khi đăng'
              : 'Ikonekta muli bago mag-post'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final locale in const [Locale('th'), Locale('en')]) {
    for (final dark in [false, true]) {
      testWidgets(
          '${locale.languageCode} reconnect rows fit 360dp at 2x text '
          '${dark ? 'dark' : 'light'}', (tester) async {
        await tester.runAsync(loadOnboardingEnglishFonts);
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final thai = locale.languageCode == 'th';
        final api = _Api([
          for (final platform in _platforms.keys)
            _legacy(platform,
                displayName: '@seller_with_a_long_display_name_$platform'),
        ]);
        await tester
            .pumpWidget(_app(api, locale: locale, scale: 2, dark: dark));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _readable(
            tester,
            findDisplayText(
                thai ? 'เชื่อมต่อแล้ว 0/4 ช่องทาง' : 'Connected 0/4 channels'));
        for (final entry in _platforms.entries) {
          final action = _key('profile-platform-reconnect-${entry.key}');
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          _readable(tester, find.text(entry.value));
          expectWordOnOneLine(
              tester, find.text(entry.value), entry.value.split(' ').first);
          _readable(tester,
              find.text('@seller_with_a_long_display_name_${entry.key}'));
          final note = _key('profile-platform-reconnect-note-${entry.key}');
          _readable(tester, note);
          expectWordOnOneLine(tester, note, thai ? 'เชื่อมต่อ' : 'Reconnect');
          expectWordOnOneLine(tester, note, thai ? 'โพสต์' : 'posting');
          final label = find.descendant(
              of: action, matching: find.text(thai ? 'เชื่อมต่อใหม่' : 'Reconnect'));
          _readable(tester, label);
          expectSingleLine(tester, label);
          final bounds = tester.getRect(action);
          expect(bounds.left, greaterThanOrEqualTo(0));
          expect(bounds.right, lessThanOrEqualTo(360));
          expect(bounds.height, greaterThanOrEqualTo(48));
        }
        if (!thai) {
          for (final text in tester.widgetList<Text>(find.byType(Text))) {
            expect(text.data ?? text.textSpan?.toPlainText() ?? '',
                isNot(matches(RegExp(r'[฀-๿]'))));
          }
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
