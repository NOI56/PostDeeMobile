import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

// The website's Channels page after the competitor study (2026-12-22): the
// cards follow the one-filled-button rule, a channel that must be connected
// again comes first with a stronger edge, and "Can't connect?" opens three
// short tips.
const _owner = 'web-channels-polish-owner';

List<SocialConnectionResult> _connections({bool instagramNeedsReconnect = false}) => [
      SocialConnectionResult(
        platform: 'TIKTOK',
        connected: true,
        displayName: '@minashop',
        connectionId: 'tt-1',
        connectedAt: DateTime(2026, 11, 12, 10),
      ),
      const SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(
        platform: 'INSTAGRAM_REELS',
        connected: instagramNeedsReconnect,
        displayName: instagramNeedsReconnect ? 'mina.shop' : null,
        reconnectRequired: instagramNeedsReconnect,
      ),
      const SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
    ];

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  final List<SocialConnectionResult> connections;

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async =>
      connections;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      connections;

  @override
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async =>
      throw const ApiException('offline');

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

Future<void> _show(WidgetTester tester, _Api api,
    {Size size = const Size(1440, 900), Locale locale = const Locale('th')}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  AppTheme.applyThemeMode(ThemeMode.light);
  await tester.pumpWidget(MaterialApp(
    theme: PostDeeLayout.withWebPageFrames(AppTheme.light,
        background: () => AppTheme.screenBackground),
    locale: locale,
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Row(children: [
      const SizedBox(width: PostDeeWebMetrics.sidebarWidth),
      Expanded(
        child: PostDeeWebFrame(
          maxWidth: double.infinity,
          alignment: AlignmentDirectional.topStart,
          child: ConnectionsScreen(apiClient: api, webLayout: true),
        ),
      ),
    ]),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String value) => find.byKey(ValueKey(value));

Finder _inCard(String platform, Finder matching) => find.descendant(
    of: _key('web-channel-card-$platform'), matching: matching);

String _plain(String text) =>
    text
        .replaceAll(postDeeWordJoiner, '')
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u202F', ' ');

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

void main() {
  setUp(() {
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'token'));
    PostDeeLayout.debugIsWebOverride = true;
  });

  tearDown(() {
    PostDeeLayout.debugIsWebOverride = null;
    PostDeeAuthSessionStore.instance.clear();
  });

  testWidgets('connect buttons are outlined; the page has no filled button',
      (tester) async {
    await _show(tester, _Api(_connections()));
    for (final platform in ['YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS']) {
      final connect = _key('profile-platform-connect-$platform');
      expect(connect, findsOneWidget);
      expect(tester.widget(connect), isA<OutlinedButton>(), reason: platform);
      expect(_inCard(platform, find.byType(FilledButton)), findsNothing);
    }
    expect(find.byType(FilledButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a channel to connect again comes first with a warning edge and an '
      'outlined Reconnect', (tester) async {
    await _show(tester, _Api(_connections(instagramNeedsReconnect: true)));

    final instagram = tester.getRect(_key('web-channel-card-INSTAGRAM_REELS'));
    for (final platform in ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS']) {
      final other = tester.getRect(_key('web-channel-card-$platform'));
      expect(
          instagram.top < other.top ||
              (instagram.top == other.top && instagram.left < other.left),
          isTrue,
          reason: '$platform comes after Instagram');
    }
    // The status pill keeps its words.
    expect(_inCard('INSTAGRAM_REELS', find.text('ต้องเชื่อมต่ออีกครั้ง')),
        findsOneWidget);

    final edge = _key('web-channel-attention-INSTAGRAM_REELS');
    expect(edge, findsOneWidget);
    final border = (tester.widget<DecoratedBox>(edge).decoration as BoxDecoration)
        .border! as Border;
    expect(border.top.color, AppTheme.warning);
    expect(_key('web-channel-attention-TIKTOK'), findsNothing);
    expect(_key('web-channel-attention-YOUTUBE_SHORTS'), findsNothing);

    final reconnect = _key('profile-platform-reconnect-INSTAGRAM_REELS');
    expect(tester.widget(reconnect), isA<OutlinedButton>());
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('without a channel to reconnect the order stays the same',
      (tester) async {
    await _show(tester, _Api(_connections()));
    final tikTok = tester.getRect(_key('web-channel-card-TIKTOK'));
    final youTube = tester.getRect(_key('web-channel-card-YOUTUBE_SHORTS'));
    final instagram = tester.getRect(_key('web-channel-card-INSTAGRAM_REELS'));
    expect(youTube.top, tikTok.top);
    expect(youTube.left, greaterThan(tikTok.left));
    expect(instagram.top, greaterThan(tikTok.bottom));
    expect(find.byWidgetPredicate((widget) =>
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>).value.startsWith('web-channel-attention-')),
        findsNothing);
  });

  testWidgets("\"Can't connect?\" opens three tips in a centred dialog",
      (tester) async {
    await _show(tester, _Api(_connections()));
    final help = _key('web-channels-connect-help');
    expect(help, findsOneWidget);
    expect(tester.widget(help), isA<TextButton>());
    expect(find.descendant(of: help, matching: _textContaining('เชื่อมไม่ติด?')),
        findsOneWidget);

    await _tap(tester, help);
    expect(_key('postdee-web-sheet-dialog'), findsOneWidget);
    final sheet = _key('web-channels-connect-help-sheet');
    expect(sheet, findsOneWidget);
    for (final part in [
      'เข้าสู่ระบบบัญชีที่จะเชื่อมในแท็บอื่นของเบราว์เซอร์นี้ก่อน',
      'อนุญาตป๊อปอัปสำหรับเว็บนี้',
      'หน้าต่างส่วนตัว',
      'เริ่มใหม่ในแท็บเดียว',
    ]) {
      expect(find.descendant(of: sheet, matching: _textContaining(part)),
          findsOneWidget,
          reason: part);
    }
    for (var tip = 1; tip <= 3; tip++) {
      expect(_key('web-channels-connect-help-tip-$tip'), findsOneWidget);
    }
    await _tap(tester, _key('web-channels-connect-help-close'));
    expect(sheet, findsNothing);
  });

  testWidgets('the tips are in English too', (tester) async {
    await _show(tester, _Api(_connections()), locale: const Locale('en'));
    final help = _key('web-channels-connect-help');
    expect(find.descendant(of: help, matching: find.text("Can't connect?")),
        findsOneWidget);
    await _tap(tester, help);
    final sheet = _key('web-channels-connect-help-sheet');
    for (final part in [
      'in another tab of this browser',
      'allow pop-ups for this site',
      'private window',
      'Start again in one tab',
    ]) {
      expect(find.descendant(of: sheet, matching: _textContaining(part)),
          findsOneWidget,
          reason: part);
    }
  });

  for (final size in const [Size(1366, 768), Size(1280, 800), Size(1024, 768)]) {
    testWidgets('fits a ${size.width.toInt()} px window', (tester) async {
      await _show(tester, _Api(_connections(instagramNeedsReconnect: true)),
          size: size);
      expect(_key('web-channels-connect-help'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
