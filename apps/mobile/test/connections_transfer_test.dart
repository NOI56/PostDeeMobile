import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'support/connect_guide.dart';

// 2026-11-12: a TikTok account saved under another PostDee member could not
// be connected. The owner chose "move it here after confirmation".
const _nonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';

const _transferable = ApiException(
  'This social account is already linked to another user.',
  statusCode: 409,
  code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
  transferAvailable: true,
);

const _connectedTikTok = SocialConnectionResult(
    platform: 'TIKTOK', connected: true, displayName: 'Welcome');

class _Api extends PostDeeApiClient {
  List<SocialConnectionResult> connections = const [];
  Object? attemptRefreshError = _transferable;
  Object? transferError;
  final attemptNonces = <String>[];
  final transferNonces = <String>[];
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
    if (attemptRefreshError != null) throw attemptRefreshError!;
    return SocialConnectionsRefreshResult(
        connections: connections, connectAttemptConsumed: true);
  }

  @override
  Future<SocialConnectionsRefreshResult> transferSocialConnection(
      {required String nonce}) async {
    transferNonces.add(nonce);
    if (transferError != null) throw transferError!;
    connections = const [_connectedTikTok];
    return const SocialConnectionsRefreshResult(
        connections: [_connectedTikTok], connectAttemptConsumed: true);
  }

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
          {String? returnTarget, int? setNumber}) async =>
      SocialConnectLinkResult(
          connectUrl: 'https://www.tiktok.com/v2/auth/authorize',
          nonce: _nonce,
          expiresAt: DateTime.now().add(const Duration(minutes: 10)));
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
      GlobalCupertinoLocalizations.delegate
    ],
    theme: AppTheme.light,
    home: ConnectionsScreen(
        apiClient: api, launchConnectUrl: (_) async => true),
  );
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

// Snack bars queue, so wait for the expected text to come up.
Future<void> _expectSnackBar(WidgetTester tester, String text) async {
  for (var i = 0; i < 20 && find.text(text).evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  expect(find.text(text), findsOneWidget);
  await tester.pump(const Duration(seconds: 10));
  await tester.pumpAndSettle();
}

Future<void> _connectAndReturn(WidgetTester tester) async {
  await _tapConnect(
      tester, find.byKey(const ValueKey('profile-platform-connect-TIKTOK')));
  await _tap(tester, find.byKey(const ValueKey('profile-platforms-refresh')));
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-b', idToken: 'token')));
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('asks in Thai and moves the account here after confirmation',
      (tester) async {
    final api = _Api();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester);

    expect(find.text('ย้าย TikTok มาที่บัญชี PostDee นี้?'), findsOneWidget);
    expect(
        find.text(
            'บัญชี TikTok นี้เชื่อมกับบัญชี PostDee อื่นอยู่ ถ้าย้ายมาที่นี่ บัญชีเดิมจะโพสต์ลงช่องทางนี้ไม่ได้ และโพสต์ TikTok ที่ตั้งเวลาไว้ในบัญชีเดิมจะถูกยกเลิก'),
        findsOneWidget);
    expect(find.textContaining('กรุณาตัดการเชื่อมต่อจากบัญชีเดิมก่อน'), findsNothing);

    await _tap(tester, find.byKey(const ValueKey('transfer-confirm')));

    expect(api.transferNonces, [_nonce]);
    expect(find.byKey(const ValueKey('profile-platform-disconnect-TIKTOK')),
        findsOneWidget);
    await _expectSnackBar(tester, 'ย้าย TikTok มาที่บัญชี PostDee นี้แล้ว');
    expect(find.byKey(const ValueKey('profile-platform-disconnect-TIKTOK')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('asks in English, and Cancel moves nothing and drops the attempt',
      (tester) async {
    final api = _Api();
    await tester.pumpWidget(_app(api, locale: const Locale('en')));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester);
    expect(find.text('Move TikTok to this PostDee account?'), findsOneWidget);
    expect(find.text('Move here'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('transfer-cancel')));
    expect(api.transferNonces, isEmpty);
    expect(find.byKey(const ValueKey('profile-platform-connect-TIKTOK')),
        findsOneWidget);

    // The nonce is gone, so the next refresh is an ordinary one.
    await _tap(tester, find.byKey(const ValueKey('profile-platforms-refresh')));
    expect(api.attemptNonces, [_nonce]);
    expect(api.plainRefreshes, 1);
  });

  testWidgets('keeps the old guidance when the API offers no transfer',
      (tester) async {
    final api = _Api()
      ..attemptRefreshError = const ApiException('linked',
          statusCode: 409, code: 'SOCIAL_ACCOUNT_ALREADY_LINKED');
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();

    await _connectAndReturn(tester);

    expect(find.text('ย้าย TikTok มาที่บัญชี PostDee นี้?'), findsNothing);
    expect(
        find.text(
            'บัญชีโซเชียลนี้เชื่อมกับบัญชี PostDee อื่นแล้ว ตัดการเชื่อมต่อจากบัญชีนั้นก่อน หรือเลือกบัญชีโซเชียลอื่น'),
        findsOneWidget);
  });

  for (final (code, thai, english) in [
    (
      'SOCIAL_CONNECTION_TRANSFER_CHANGED',
      'ข้อมูลการเชื่อมต่อเปลี่ยนไป กรุณากดเชื่อมต่อใหม่',
      'The connection changed. Please connect again.'
    ),
    (
      'SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE',
      'ย้ายบัญชีนี้มาที่นี่ไม่ได้ กรุณาติดต่อทีมงาน',
      'This account cannot be moved here. Please contact support.'
    ),
  ]) {
    for (final locale in const [Locale('th'), Locale('en')]) {
      testWidgets('$code explains itself in ${locale.languageCode}',
          (tester) async {
        final api = _Api()
          ..transferError = ApiException('raw server text', statusCode: 409, code: code);
        await tester.pumpWidget(_app(api, locale: locale));
        await tester.pumpAndSettle();

        await _connectAndReturn(tester);
        await _tap(tester, find.byKey(const ValueKey('transfer-confirm')));

        await _expectSnackBar(tester, locale.languageCode == 'th' ? thai : english);
        expect(find.textContaining('raw server text'), findsNothing);
      });
    }
  }

  testWidgets('shows when a platform moved to another PostDee account',
      (tester) async {
    final api = _Api()
      ..connections = [
        SocialConnectionResult(
            platform: 'TIKTOK',
            connected: false,
            movedAwayAt: DateTime.utc(2026, 11, 12, 9, 17)),
      ];
    await tester.pumpWidget(_app(api, locale: const Locale('en')));
    await tester.pumpAndSettle();

    final line = find.byKey(const ValueKey('profile-platform-moved-TIKTOK'));
    expect(line, findsOneWidget);
    // Shared app date format; 09:17 UTC is 12 Nov in every UTC-9..UTC+14 zone.
    final local = DateTime.utc(2026, 11, 12, 9, 17).toLocal();
    expect(tester.widget<Text>(line).data,
        'Moved to another PostDee account on ${local.day} Nov 2026');

    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(line).data,
        'ย้ายไปบัญชี PostDee อื่นเมื่อ ${local.day} พ.ย. 2026');
  });

  test('parses movedAway only for a platform that is not connected', () {
    final moved = SocialConnectionResult.fromJson({
      'platform': 'TIKTOK',
      'connected': false,
      'movedAway': {'movedAt': '2026-11-12T09:17:04.000Z', 'displayName': 'Welcome'},
    });
    expect(moved.movedAwayAt, DateTime.utc(2026, 11, 12, 9, 17, 4));
    expect(moved.movedAwayDisplayName, 'Welcome');

    final connected = SocialConnectionResult.fromJson({
      'platform': 'TIKTOK',
      'connected': true,
      'movedAway': {'movedAt': '2026-11-12T09:17:04.000Z'},
    });
    expect(connected.movedAwayAt, isNull);
    expect(SocialConnectionResult.fromJson({'platform': 'TIKTOK', 'connected': false}).movedAwayAt,
        isNull);
  });

  test('translates the moved push between Thai and English', () {
    const thai = (
      title: 'ย้ายบัญชี TikTok ไปแล้ว',
      body:
          'บัญชี TikTok "Welcome" ถูกเชื่อมกับบัญชี PostDee อื่นแล้ว โพสต์ TikTok ที่ตั้งเวลาไว้ถูกยกเลิก หากไม่ได้ทำเอง ให้เชื่อมต่อใหม่ในหน้าเชื่อมต่อช่องทาง'
    );
    const english = (
      title: 'TikTok account moved',
      body:
          'Your TikTok account "Welcome" was connected to another PostDee account. Your scheduled TikTok posts were cancelled. If this wasn\'t you, reconnect it on the Connect channels page.'
    );
    expect(socialConnectionMovedCopy(thai, languageCode: 'en'), english);
    expect(socialConnectionMovedCopy(english, languageCode: 'th'), thai);
    expect(socialConnectionMovedCopy(thai, languageCode: 'th'), thai);

    const nameless = (
      title: 'YouTube account moved',
      body:
          'Your YouTube account was connected to another PostDee account. Your scheduled YouTube posts were cancelled. If this wasn\'t you, reconnect it on the Connect channels page.'
    );
    expect(socialConnectionMovedCopy(nameless, languageCode: 'th')?.body,
        'บัญชี YouTube ถูกเชื่อมกับบัญชี PostDee อื่นแล้ว โพสต์ YouTube ที่ตั้งเวลาไว้ถูกยกเลิก หากไม่ได้ทำเอง ให้เชื่อมต่อใหม่ในหน้าเชื่อมต่อช่องทาง');
    expect(
        socialConnectionMovedCopy((title: 'Video delivered', body: 'x'),
            languageCode: 'th'),
        isNull);
  });
}
