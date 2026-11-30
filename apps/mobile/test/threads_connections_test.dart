import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';

import 'support/connect_guide.dart';
import 'support/line_break_expectations.dart';

// Threads on Connect channels (2026-12-01): the API lists THREADS only where
// it can post, and refuses a Threads connect with PLATFORM_NOT_AVAILABLE
// elsewhere.

class _ThreadsApiClient extends PostDeeApiClient {
  _ThreadsApiClient({required this.list, this.connectError});

  final List<SocialConnectionResult> list;
  final ApiException? connectError;
  final connectRequests = <String>[];

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async => list;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      list;

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(
    String platform, {
    String? returnTarget,
    int? setNumber,
  }) async {
    connectRequests.add(platform);
    if (connectError case final error?) throw error;
    return SocialConnectLinkResult(
      connectUrl: 'https://www.threads.com/oauth/authorize',
      nonce: 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE',
      expiresAt: DateTime.now().add(const Duration(minutes: 15)),
    );
  }
}

const _four = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'];

List<SocialConnectionResult> _entries(List<String> platforms,
        {Set<String> connected = const {}}) =>
    [
      for (final platform in platforms)
        SocialConnectionResult(
          platform: platform,
          connected: connected.contains(platform),
          displayName: connected.contains(platform) ? '@shop' : null,
          connectionId:
              connected.contains(platform) ? 'conn-$platform' : null,
        ),
    ];

Future<void> _open(WidgetTester tester, PostDeeApiClient client) async {
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: ConnectionsScreen(
      apiClient: client,
      launchConnectUrl: (_) async => true,
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    PostDeeAuthSessionStore.instance.clear();
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'owner-a', idToken: 'token'));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.clear());

  testWidgets('five rows when the API lists Threads', (tester) async {
    await _open(
        tester,
        _ThreadsApiClient(
            list: _entries([..._four, 'THREADS'], connected: {'THREADS'})));
    expect(find.text('Threads'), findsWidgets);
    expect(
        find.byKey(const ValueKey('profile-platform-unavailable-THREADS')),
        findsNothing);
    expect(findDisplayText('เชื่อมต่อแล้ว 1/5 ช่องทาง'), findsOneWidget);
    expect(find.text('@shop'), findsOneWidget);
  });

  testWidgets('Threads shows not available where the API leaves it out',
      (tester) async {
    final client = _ThreadsApiClient(list: _entries(_four));
    await _open(tester, client);
    final unavailable =
        find.byKey(const ValueKey('profile-platform-unavailable-THREADS'));
    expect(unavailable, findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(unavailable).onPressed, isNull);
    expect(find.text('ยังใช้ไม่ได้'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-platform-connect-THREADS')),
        findsNothing);
    // The count is out of the channels this server offers.
    expect(findDisplayText('เชื่อมต่อแล้ว 0/4 ช่องทาง'), findsOneWidget);
    for (final platform in _four) {
      expect(find.byKey(ValueKey('profile-platform-connect-$platform')),
          findsOneWidget);
    }
  });

  testWidgets('a refused Threads connect says Threads is not available yet',
      (tester) async {
    final client = _ThreadsApiClient(
      list: _entries([..._four, 'THREADS']),
      connectError: const ApiException('Threads is not available yet',
          statusCode: 409, code: 'PLATFORM_NOT_AVAILABLE'),
    );
    await _open(tester, client);
    final connect =
        find.byKey(const ValueKey('profile-platform-connect-THREADS'));
    await tester.ensureVisible(connect);
    await tester.pumpAndSettle();
    await tester.tap(connect);
    await continueConnectGuide(tester);
    await tester.pumpAndSettle();
    expect(client.connectRequests, ['THREADS']);
    expect(find.textContaining('Threads ยังใช้ไม่ได้'), findsWidgets);
  });
}
