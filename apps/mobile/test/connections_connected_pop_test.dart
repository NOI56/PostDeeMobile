import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_spring_motion.dart';
import 'support/connect_guide.dart';

// Motion round 2, item 4: the check beside a channel pops in once when the
// seller's own connect (or account move) turns that row connected.
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';
const _platforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'];

const _tikTokOn = SocialConnectionResult(
    platform: 'TIKTOK', connected: true, displayName: '@shop');
const _tikTokOff = SocialConnectionResult(platform: 'TIKTOK', connected: false);

class _Api extends PostDeeApiClient {
  _Api(this.connections);

  List<SocialConnectionResult> connections;

  /// What the server answers once the seller's attempt is checked.
  List<SocialConnectionResult>? afterAttempt;
  Object? attemptError;
  final attemptNonces = <String>[];
  int plainRefreshes = 0;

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
    if (attemptError != null) throw attemptError!;
    connections = afterAttempt ?? connections;
    return SocialConnectionsRefreshResult(
        connections: connections, connectAttemptConsumed: true);
  }

  @override
  Future<SocialConnectionsRefreshResult> transferSocialConnection(
      {required String nonce}) async {
    connections = const [_tikTokOn];
    return const SocialConnectionsRefreshResult(
        connections: [_tikTokOn], connectAttemptConsumed: true);
  }

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
          {String? returnTarget, int? setNumber}) async =>
      SocialConnectLinkResult(
          // Trusted for every platform, so any row can start an attempt.
          connectUrl: 'https://app.postpeer.dev/connect/$platform',
          nonce: _nonce,
          expiresAt: DateTime.now().add(const Duration(minutes: 10)));

  @override
  Future<void> disconnectSocialConnection(String platform,
      {String? connectionId}) async {
    connections = [
      for (final c in connections)
        c.platform == platform
            ? SocialConnectionResult(platform: platform, connected: false)
            : c,
    ];
  }

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

Widget _app(_Api api, {bool reduceMotion = false}) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    locale: const Locale('th'),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: ConnectionsScreen(apiClient: api, launchConnectUrl: (_) async => true),
  );
}

Finder _key(String value) => find.byKey(ValueKey(value));
Finder _check(String platform) => _key('profile-platform-connected-$platform');

/// The scale the check is painted at: 1 unless a pop is moving it.
double _checkScale(WidgetTester tester, String platform) {
  final pop =
      find.ancestor(of: _check(platform), matching: find.byType(PostDeeSpringPop));
  if (pop.evaluate().isEmpty) return 1;
  final transform = tester.widget<Transform>(
      find.descendant(of: pop, matching: find.byType(Transform)).first);
  return transform.transform.entry(0, 0);
}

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

/// Taps refresh and pumps until the rows are back, returning the first frame.
Future<void> _refreshToFirstFrame(WidgetTester tester) async {
  await tester.tap(_key('profile-platforms-refresh'));
  await tester.pump();
  for (var i = 0; i < 10 && _key('profile-platforms-refresh').evaluate().isEmpty; i++) {
    await tester.pump();
  }
}

SocialConnectionList _sets(List<SocialAccountSet> sets) => SocialConnectionList(
      sets.first.connections,
      multiAccountEnabled: true,
      accountSetLimit: 2,
      accountSetMax: 3,
      accountSets: sets,
    );

SocialAccountSet _set(int number, {required bool tikTok, bool primary = false}) =>
    SocialAccountSet(
      setNumber: number,
      primary: primary,
      connections: [
        for (final platform in _platforms)
          platform == 'TIKTOK'
              ? SocialConnectionResult(
                  platform: platform,
                  connected: tikTok,
                  connectionId: tikTok ? 'c$number' : null,
                  displayName: tikTok ? '@shop_$number' : null)
              : SocialConnectionResult(platform: platform, connected: false),
      ],
    );

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-a', idToken: 'token')));
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('a channel connected before the screen opens does not pop',
      (tester) async {
    await tester.pumpWidget(_app(_Api(const [_tikTokOn])));
    await tester.pump();
    expect(_check('TIKTOK'), findsOneWidget);
    expect(_checkScale(tester, 'TIKTOK'), 1);
    expect(find.byType(PostDeeSpringPop), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(PostDeeSpringPop), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the seller\'s own connect pops the check once', (tester) async {
    final api = _Api(const [_tikTokOff])..afterAttempt = const [_tikTokOn];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    expect(_check('TIKTOK'), findsNothing);

    await _tapConnect(tester, _key('profile-platform-connect-TIKTOK'));
    await _refreshToFirstFrame(tester);
    expect(api.attemptNonces, [_nonce]);
    expect(_check('TIKTOK'), findsOneWidget);
    final size = tester.getSize(_check('TIKTOK'));
    expect(_checkScale(tester, 'TIKTOK'), lessThan(1));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_checkScale(tester, 'TIKTOK'), isNot(1));
    expect(tester.getSize(_check('TIKTOK')), size);
    await tester.pumpAndSettle();
    expect(_checkScale(tester, 'TIKTOK'), 1);

    // An ordinary refresh afterwards neither replays nor animates it.
    await _refreshToFirstFrame(tester);
    expect(api.plainRefreshes, 1);
    expect(_check('TIKTOK'), findsOneWidget);
    expect(_checkScale(tester, 'TIKTOK'), 1);
    await tester.pumpAndSettle();
    expect(_checkScale(tester, 'TIKTOK'), 1);
  });

  testWidgets('a rebuild while it pops does not restart or cut it short',
      (tester) async {
    final api = _Api(const [_tikTokOff])..afterAttempt = const [_tikTokOn];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _tapConnect(tester, _key('profile-platform-connect-TIKTOK'));
    await _refreshToFirstFrame(tester);
    await tester.pump(const Duration(milliseconds: 30));
    final mid = _checkScale(tester, 'TIKTOK');
    expect(mid, isNot(1));
    // A new frame of the same state carries on from where it was.
    // ignore: invalid_use_of_protected_member
    tester.state<State>(find.byType(ConnectedPlatformsCard)).setState(() {});
    await tester.pump(const Duration(milliseconds: 16));
    final next = _checkScale(tester, 'TIKTOK');
    expect(next, isNot(1));
    expect(next, isNot(closeTo(.7, 1e-6)));
    await tester.pumpAndSettle();
    expect(_checkScale(tester, 'TIKTOK'), 1);
  });

  testWidgets('a plain refresh that finds a connected channel does not pop',
      (tester) async {
    final api = _Api(const [_tikTokOff]);
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    api.connections = const [_tikTokOn];
    await _refreshToFirstFrame(tester);
    expect(api.attemptNonces, isEmpty);
    expect(_check('TIKTOK'), findsOneWidget);
    expect(_checkScale(tester, 'TIKTOK'), 1);
    expect(find.byType(PostDeeSpringPop), findsNothing);
  });

  testWidgets('an attempt that leaves the channel connected as before does not pop',
      (tester) async {
    final api = _Api(const [_tikTokOn]);
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    // Connect another channel; TikTok was already connected.
    await _tapConnect(tester, _key('profile-platform-connect-YOUTUBE_SHORTS'));
    await _refreshToFirstFrame(tester);
    expect(api.attemptNonces, [_nonce]);
    expect(_checkScale(tester, 'TIKTOK'), 1);
    expect(find.byType(PostDeeSpringPop), findsNothing);
  });

  testWidgets('a confirmed move to this account pops the check',
      (tester) async {
    final api = _Api(const [_tikTokOff])
      ..attemptError = const ApiException('linked',
          statusCode: 409,
          code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
          transferAvailable: true);
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _tapConnect(tester, _key('profile-platform-connect-TIKTOK'));
    await _tap(tester, _key('profile-platforms-refresh'));
    expect(find.byKey(const ValueKey('transfer-confirm')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('transfer-confirm')));
    for (var i = 0; i < 10 && _check('TIKTOK').evaluate().isEmpty; i++) {
      await tester.pump();
    }
    expect(_check('TIKTOK'), findsOneWidget);
    expect(_checkScale(tester, 'TIKTOK'), lessThan(1));
    await tester.pumpAndSettle();
    expect(_checkScale(tester, 'TIKTOK'), 1);
  });

  testWidgets('disconnecting and a later plain refresh leave no stale pop',
      (tester) async {
    final api = _Api(const [_tikTokOff])..afterAttempt = const [_tikTokOn];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _tapConnect(tester, _key('profile-platform-connect-TIKTOK'));
    await _tap(tester, _key('profile-platforms-refresh'));
    expect(_checkScale(tester, 'TIKTOK'), 1);

    await _tap(tester, _key('profile-platform-disconnect-TIKTOK'));
    await _tap(tester, _key('disconnect-confirm'));
    expect(_check('TIKTOK'), findsNothing);

    api.connections = const [_tikTokOn];
    await _refreshToFirstFrame(tester);
    expect(_check('TIKTOK'), findsOneWidget);
    expect(_checkScale(tester, 'TIKTOK'), 1);
    expect(find.byType(PostDeeSpringPop), findsNothing);
  });

  testWidgets('switching account sets and back does not replay the pop',
      (tester) async {
    tester.view.physicalSize = const Size(393, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _Api(_sets([
      _set(1, tikTok: false, primary: true),
      _set(2, tikTok: true),
    ]))
      ..afterAttempt = _sets([
        _set(1, tikTok: true, primary: true),
        _set(2, tikTok: true),
      ]);
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    expect(_check('TIKTOK'), findsNothing);

    await _tapConnect(tester, _key('profile-platform-connect-TIKTOK'));
    await _refreshToFirstFrame(tester);
    expect(_checkScale(tester, 'TIKTOK'), lessThan(1));

    // Sets are chosen in the account sheet.
    await tester.tap(_key('profile-account-set-selector'));
    await tester.pumpAndSettle();
    await tester.tap(_key('profile-account-set-2'));
    await tester.pump();
    expect(find.text('@shop_2'), findsOneWidget);
    expect(_checkScale(tester, 'TIKTOK'), 1);
    await tester.pumpAndSettle();

    await tester.tap(_key('profile-account-set-selector'));
    await tester.pumpAndSettle();
    await tester.tap(_key('profile-account-set-1'));
    await tester.pump();
    expect(find.text('@shop_1'), findsOneWidget);
    expect(_checkScale(tester, 'TIKTOK'), 1);
    await tester.pumpAndSettle();
    expect(_checkScale(tester, 'TIKTOK'), 1);
  });

  testWidgets('reduced motion shows the check settled at once', (tester) async {
    final api = _Api(const [_tikTokOff])..afterAttempt = const [_tikTokOn];
    await tester.pumpWidget(_app(api, reduceMotion: true));
    await tester.pumpAndSettle();
    await _tapConnect(tester, _key('profile-platform-connect-TIKTOK'));
    await _refreshToFirstFrame(tester);
    expect(_check('TIKTOK'), findsOneWidget);
    expect(_checkScale(tester, 'TIKTOK'), 1);
  });

  testWidgets('nothing keeps running after the screen is removed',
      (tester) async {
    final api = _Api(const [_tikTokOff])..afterAttempt = const [_tikTokOn];
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await _tapConnect(tester, _key('profile-platform-connect-TIKTOK'));
    await _refreshToFirstFrame(tester);
    expect(_checkScale(tester, 'TIKTOK'), lessThan(1));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
