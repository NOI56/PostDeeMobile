import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'support/connect_guide.dart';
import 'support/line_break_expectations.dart';

const _attemptNonce = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDE';

SocialConnectLinkResult _connectLink(
        {String? nonce = _attemptNonce, DateTime? expiresAt}) =>
    SocialConnectLinkResult(
      connectUrl: 'https://www.tiktok.com/v2/auth/authorize',
      nonce: nonce,
      expiresAt: expiresAt ?? DateTime.now().add(const Duration(minutes: 15)),
    );

class _StatusApiClient extends PostDeeApiClient {
  _StatusApiClient(
      {required this.list,
      this.refresh,
      this.attemptRefresh,
      this.connect,
      this.disconnect});

  final Future<List<SocialConnectionResult>> Function() list;
  final Future<List<SocialConnectionResult>> Function()? refresh;
  final Future<SocialConnectionsRefreshResult> Function(String nonce)?
      attemptRefresh;
  final Future<SocialConnectLinkResult> Function(String? returnTarget)? connect;
  final Future<void> Function(String platform)? disconnect;

  @override
  Future<void> disconnectSocialConnection(String platform,
      {String? connectionId}) async {
    await disconnect?.call(platform);
  }

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() => list();

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() =>
      (refresh ?? list)();

  @override
  Future<SocialConnectionsRefreshResult> refreshSocialConnectionsWithAttempt({
    required String nonce,
  }) async =>
      attemptRefresh != null
          ? attemptRefresh!(nonce)
          : SocialConnectionsRefreshResult(
              connections: await (refresh ?? list)(),
              connectAttemptConsumed: true);

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(
    String platform, {
    String? returnTarget,
    int? setNumber,
  }) async =>
      connect == null ? _connectLink() : connect!(returnTarget);
}

void main() {
  setUp(() => PostDeeAuthSessionStore.instance.clear());
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    PostDeeAuthSessionStore.instance.clear();
  });

  for (final action in ['connect', 'refresh']) {
    testWidgets(
        'social account ownership conflict on $action explains recovery in Thai',
        (tester) async {
      _signIn('owner-a');
      const conflict = ApiException(
        'Provider account private-external-id belongs to another user',
        statusCode: 409,
        code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
      );
      await tester.pumpWidget(MaterialApp(
        home: ConnectionsScreen(
          apiClient: _StatusApiClient(
            list: () async => const [],
            connect: (_) async => throw conflict,
            refresh: () async => throw conflict,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      if (action == 'connect') {
        await _tapConnect(tester);
      } else {
        await tester
            .tap(find.byKey(const ValueKey('profile-platforms-refresh')));
      }
      await tester.pumpAndSettle();

      expect(
        find.text(
            'บัญชีโซเชียลนี้เชื่อมกับบัญชี PostDee อื่นแล้ว ตัดการเชื่อมต่อจากบัญชีนั้นก่อน หรือเลือกบัญชีโซเชียลอื่น'),
        findsOneWidget,
      );
      expect(find.textContaining('private-external-id'), findsNothing);
      expect(
          find.textContaining('SOCIAL_ACCOUNT_ALREADY_LINKED'), findsNothing);
    });
  }

  for (final invalid in [
    'missing nonce',
    'invalid nonce',
    'expired',
    'missing expiry'
  ]) {
    testWidgets('does not launch OAuth with $invalid connect attempt',
        (tester) async {
      _signIn('owner-a');
      var launched = false;
      await tester.pumpWidget(MaterialApp(
          home: ConnectionsScreen(
        apiClient: _StatusApiClient(
          list: () async => const [],
          connect: (_) async => SocialConnectLinkResult(
            connectUrl: 'https://www.tiktok.com/v2/auth/authorize',
            nonce: invalid == 'missing nonce'
                ? null
                : invalid == 'invalid nonce'
                    ? 'unsafe'
                    : _attemptNonce,
            expiresAt: invalid == 'missing expiry'
                ? null
                : DateTime.now()
                    .add(Duration(minutes: invalid == 'expired' ? -1 : 15)),
          ),
        ),
        launchConnectUrl: (_) async {
          launched = true;
          return true;
        },
      )));
      await tester.pumpAndSettle();
      await _tapConnect(tester);
      await tester.pumpAndSettle();
      expect(launched, isFalse);
      expect(
          find.text(
              'เริ่มเชื่อมต่อไม่ได้ กรุณาลองใหม่ หรือติดต่อทีมงาน'),
          findsOneWidget);
    });
  }

  for (final trigger in ['manual', 'OAuth return']) {
    testWidgets(
        '$trigger refresh keeps pending nonce until completion is acknowledged',
        (tester) async {
      _signIn('owner-a');
      final nonces = <String>[];
      var ordinaryRefreshes = 0;
      await tester.pumpWidget(MaterialApp(
          home: ConnectionsScreen(
        apiClient: _StatusApiClient(
          list: () async => const [],
          refresh: () async {
            ordinaryRefreshes++;
            return const [];
          },
          attemptRefresh: (nonce) async {
            nonces.add(nonce);
            return SocialConnectionsRefreshResult(
                connections: const [],
                connectAttemptConsumed: nonces.length == 2);
          },
        ),
        launchConnectUrl: (_) async => true,
      )));
      await tester.pumpAndSettle();
      await _tapConnect(tester);
      await tester.pumpAndSettle();
      if (trigger == 'OAuth return') {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      } else {
        await tester
            .tap(find.byKey(const ValueKey('profile-platforms-refresh')));
      }
      await tester.pumpAndSettle();
      expect(nonces, [_attemptNonce]);
      expect(ordinaryRefreshes, 0);
      await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
      await tester.pumpAndSettle();
      expect(nonces, [_attemptNonce, _attemptNonce]);
      await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
      await tester.pumpAndSettle();
      expect(nonces, hasLength(2));
      expect(ordinaryRefreshes, 1);
    });
  }

  testWidgets('network failure keeps the same pending nonce for retry',
      (tester) async {
    _signIn('owner-a');
    final nonces = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: ConnectionsScreen(
      apiClient: _StatusApiClient(
        list: () async => const [],
        attemptRefresh: (nonce) async {
          nonces.add(nonce);
          if (nonces.length == 1) {
            throw const ApiException('network failed', statusCode: 503);
          }
          return const SocialConnectionsRefreshResult(
              connections: [], connectAttemptConsumed: true);
        },
      ),
      launchConnectUrl: (_) async => true,
    )));
    await tester.pumpAndSettle();
    await _tapConnect(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
    await tester.pumpAndSettle();
    expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-platforms-retry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
    await tester.pumpAndSettle();
    expect(nonces, [_attemptNonce, _attemptNonce]);
  });

  for (final code in [
    'SOCIAL_ACCOUNT_ALREADY_LINKED',
    'SOCIAL_CONNECTION_ATTEMPT_EXPIRED',
    'SOCIAL_CONNECTION_ATTEMPT_INVALID',
    'SOCIAL_CONNECTION_COMPLETION_AMBIGUOUS',
  ]) {
    testWidgets('$code clears the pending attempt and explains recovery',
        (tester) async {
      _signIn('owner-a');
      var attemptRefreshes = 0;
      var ordinaryRefreshes = 0;
      await tester.pumpWidget(MaterialApp(
          home: ConnectionsScreen(
        apiClient: _StatusApiClient(
          list: () async => const [],
          refresh: () async {
            ordinaryRefreshes++;
            return const [];
          },
          attemptRefresh: (_) async {
            attemptRefreshes++;
            throw ApiException('private-provider-details',
                statusCode: 409, code: code);
          },
        ),
        launchConnectUrl: (_) async => true,
      )));
      await tester.pumpAndSettle();
      await _tapConnect(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
      await tester.pumpAndSettle();
      expect(find.textContaining('private-provider-details'), findsNothing);
      // Only the attempt failed: the channels stay and need no retry.
      expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsNothing);
      expect(findDisplayText('เชื่อมต่อแล้ว 0/5 ช่องทาง'), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-platforms-retry')),
          findsNothing);
      expect(
          find.byKey(const ValueKey('profile-platform-status-unknown-TIKTOK')),
          findsNothing);
      expect(
          find.textContaining(code == 'SOCIAL_ACCOUNT_ALREADY_LINKED'
              ? 'บัญชีโซเชียลนี้เชื่อมกับบัญชี PostDee อื่นแล้ว'
              : code == 'SOCIAL_CONNECTION_COMPLETION_AMBIGUOUS'
                  ? 'พบหลายบัญชีที่เพิ่งเชื่อมต่อ'
                  : 'คำขอเชื่อมต่อหมดอายุหรือใช้ไปแล้ว'),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
      await tester.pumpAndSettle();
      expect(attemptRefreshes, 1);
      expect(ordinaryRefreshes, 1);
      // The next refresh clears the note.
      expect(find.byKey(const ValueKey('profile-platforms-attempt-notice')),
          findsNothing);
    });
  }

  testWidgets(
      'a failed connect attempt keeps the connected channels on screen',
      (tester) async {
    _signIn('owner-a');
    await tester.pumpWidget(MaterialApp(
        home: ConnectionsScreen(
      apiClient: _StatusApiClient(
        list: () async => const [
          SocialConnectionResult(
              platform: 'YOUTUBE_SHORTS',
              connected: true,
              displayName: 'Seller Channel'),
        ],
        attemptRefresh: (_) async => throw ApiException('Request failed',
            statusCode: 409,
            code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
            alreadyLinkedPlace:
                SocialAccountLinkedPlace.fromJson({'linkedTo': 'ELSEWHERE'})),
      ),
      launchConnectUrl: (_) async => true,
    )));
    await tester.pumpAndSettle();
    await _tapConnect(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
    await tester.pumpAndSettle();

    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(find.text('Seller Channel'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('profile-platform-disconnect-YOUTUBE_SHORTS')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('profile-platform-connect-TIKTOK')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('profile-platforms-retry')), findsNothing);
    expect(
        find.text(
            'บัญชีโซเชียลนี้เชื่อมอยู่ที่อื่นแล้ว (บัญชีอื่นของคุณ หรือบัญชี PostDee อื่น) ตัดการเชื่อมต่อที่นั่นก่อน หรือเลือกบัญชีโซเชียลอื่น หาไม่เจอให้ติดต่อทีมงาน'),
        findsOneWidget);
    expect(find.textContaining('PostDee อื่นแล้ว'), findsNothing);
  });

  testWidgets('names the own account set that already holds the account',
      (tester) async {
    _signIn('owner-a');
    await tester.pumpWidget(MaterialApp(
        home: ConnectionsScreen(
      apiClient: _StatusApiClient(
        list: () async => const [],
        attemptRefresh: (_) async => throw ApiException('Request failed',
            statusCode: 409,
            code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
            alreadyLinkedPlace: SocialAccountLinkedPlace.fromJson(
                {'linkedTo': 'OWN_SET', 'setNumber': 2})),
      ),
      launchConnectUrl: (_) async => true,
    )));
    await tester.pumpAndSettle();
    await _tapConnect(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
    await tester.pumpAndSettle();

    expect(
        find.text(
            'บัญชีโซเชียลนี้เชื่อมอยู่ใน บัญชี 2 ของคุณแล้ว และเชื่อมได้ทีละที่เท่านั้น ตัดการเชื่อมต่อจาก บัญชี 2 ก่อน หรือเลือกบัญชีโซเชียลอื่น'),
        findsOneWidget);
  });

  test('reads where an already-linked account is', () {
    expect(
        SocialAccountLinkedPlace.fromJson(
                {'linkedTo': 'OWN_SET', 'setNumber': 3})
            ?.setNumber,
        3);
    final elsewhere =
        SocialAccountLinkedPlace.fromJson({'linkedTo': 'ELSEWHERE'});
    expect(elsewhere, isNotNull);
    expect(elsewhere!.ownSet, isFalse);
    // A set number that cannot be one stays an unnamed place.
    expect(
        SocialAccountLinkedPlace.fromJson(
                {'linkedTo': 'OWN_SET', 'setNumber': '2'})
            ?.ownSet,
        isFalse);
    expect(SocialAccountLinkedPlace.fromJson(const {}), isNull);
    expect(SocialAccountLinkedPlace.fromJson({'linkedTo': 'SOMEWHERE_NEW'}),
        isNull);
  });

  testWidgets('owner change discards the nonce after a launched OAuth attempt',
      (tester) async {
    _signIn('owner-a');
    var attempts = 0;
    var ordinaryRefreshes = 0;
    await tester.pumpWidget(MaterialApp(
        home: ConnectionsScreen(
      apiClient: _StatusApiClient(
        list: () async => const [],
        refresh: () async {
          ordinaryRefreshes++;
          return const [];
        },
        attemptRefresh: (_) async {
          attempts++;
          return const SocialConnectionsRefreshResult(
              connections: [], connectAttemptConsumed: false);
        },
      ),
      launchConnectUrl: (_) async => true,
    )));
    await tester.pumpAndSettle();
    await _tapConnect(tester);
    await tester.pumpAndSettle();
    _signIn('owner-b');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
    await tester.pumpAndSettle();
    expect(attempts, 0);
    expect(ordinaryRefreshes, 1);
  });

  for (final action in ['cancel', 'confirm', 'owner-change']) {
    testWidgets('disconnect $action names the account and protects queued work',
        (tester) async {
      _signIn('owner-a');
      var disconnects = 0;
      await tester.pumpWidget(MaterialApp(home: ConnectionsScreen(
        apiClient: _StatusApiClient(list: () async => const [
          SocialConnectionResult(platform: 'TIKTOK', connected: true,
            displayName: '@mina'),
        ], disconnect: (_) async { disconnects++; }),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('profile-platform-disconnect-TIKTOK')));
      await tester.pumpAndSettle();
      expect(disconnects, 0);
      expect(find.text('ตัดการเชื่อมต่อ TikTok?'), findsOneWidget);
      expect(find.textContaining('@mina'), findsWidgets);
      // The breaker cut "เชื่อม|ต่อ" and "ไม่ถูก|ส่ง" on a phone (2026-12-23).
      expect(
          find.textContaining(
              'จะไม่ถูก$postDeeWordJoinerส่ง และได้เครดิตคืน ถ้าเชื่อม$postDeeWordJoinerต่อ'),
          findsOneWidget);
      if (action == 'owner-change') _signIn('owner-b');
      await tester.tap(find.byKey(ValueKey(action == 'cancel'
          ? 'disconnect-cancel' : 'disconnect-confirm')));
      await tester.pumpAndSettle();
      expect(disconnects, action == 'confirm' ? 1 : 0);
    });
  }

  testWidgets('connection actions announce their platform to a screen reader',
      (tester) async {
    _signIn('owner-a');
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(MaterialApp(home: ConnectionsScreen(
        apiClient: _StatusApiClient(list: () async => const [
          SocialConnectionResult(platform: 'TIKTOK', connected: true, displayName: '@mina'),
        ]),
      )));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('ตัดการเชื่อมต่อ TikTok @mina'), findsOneWidget);
      expect(find.bySemanticsLabel('เชื่อมต่อ YouTube Shorts'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('two connect taps before the next frame open only one guide',
      (tester) async {
    _signIn('owner-a');
    await tester.pumpWidget(MaterialApp(
      home: ConnectionsScreen(
        apiClient: _StatusApiClient(list: () async => const []),
      ),
    ));
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('profile-platform-connect-TIKTOK'));
    final tap = tester.widget<FilledButton>(action).onPressed!;
    tap();
    tap();
    await tester.pumpAndSettle();
    expect(connectGuideContinue, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('connect-guide-close')));
    await tester.pumpAndSettle();
    expect(connectGuideContinue, findsNothing);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(connectGuideContinue, findsOneWidget);
  });

  testWidgets('repeated Continue cannot dismiss the channels page too',
      (tester) async {
    _signIn('owner-a');
    var launches = 0;
    await tester.pumpWidget(MaterialApp(
      home: ConnectionsScreen(
        apiClient: _StatusApiClient(list: () async => const []),
        launchConnectUrl: (_) async {
          launches++;
          return false;
        },
      ),
    ));
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('profile-platform-connect-TIKTOK'));
    await tester.tap(action);
    await tester.pumpAndSettle();
    final go = tester.widget<FilledButton>(connectGuideContinue).onPressed!;
    go();
    go();
    await tester.pumpAndSettle();
    expect(launches, 1);
    expect(tester.widget<FilledButton>(action).onPressed, isNotNull);
  });

  testWidgets('pending connection keeps its button size and blocks repeat attempts',
      (tester) async {
    _signIn('owner-a');
    final link = Completer<SocialConnectLinkResult>();
    var attempts = 0;
    var launches = 0;
    var checks = 0;
    await tester.pumpWidget(MaterialApp(home: ConnectionsScreen(
      apiClient: _StatusApiClient(
        list: () async => const [],
        refresh: () async {
          checks++;
          return const [];
        },
        connect: (_) {
          attempts++;
          return link.future;
        },
      ),
      launchConnectUrl: (_) async {
        launches++;
        return true;
      },
    )));
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('profile-platform-connect-TIKTOK'));
    final originalSize = tester.getSize(action);
    final tapBeforeRebuild = tester.widget<FilledButton>(action).onPressed!;
    await tester.tap(action);
    await continueConnectGuide(tester);

    expect(tester.getSize(action), originalSize);
    expect(tester.widget<ButtonStyleButton>(action).onPressed, isNull);
    expect(find.descendant(of: action, matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);
    final otherAction = find.byKey(
        const ValueKey('profile-platform-connect-YOUTUBE_SHORTS'));
    expect(tester.widget<ButtonStyleButton>(otherAction).onPressed, isNull);
    await tester.tap(action);
    await tester.tap(otherAction);
    await tester.pump();
    expect(attempts, 1);
    expect(launches, 0);

    link.complete(_connectLink());
    // Android can accept the intent seconds before the tab actually appears.
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(launches, 1);
    expect(tester.getSize(action), originalSize);
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    expect(tester.widget<FilledButton>(otherAction).onPressed, isNull);
    expect(find.descendant(of: action, matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);
    tapBeforeRebuild();
    await tester.tap(action);
    await tester.pump();
    expect(connectGuideContinue, findsNothing);
    expect(attempts, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 20));
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    expect(checks, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(checks, 1);
    expect(launches, 1);
    expect(tester.widget<ButtonStyleButton>(action).onPressed, isNotNull);
    await _tapConnect(tester);
    await tester.pump();
    expect(launches, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(checks, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an accepted Android launch with no lifecycle signal allows retry',
      (tester) async {
    _signIn('owner-a');
    var launches = 0;
    await tester.pumpWidget(MaterialApp(
      home: ConnectionsScreen(
        apiClient: _StatusApiClient(list: () async => const []),
        launchConnectUrl: (_) async => ++launches == 1,
      ),
    ));
    await tester.pumpAndSettle();
    await _tapConnect(tester);
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
    await _tapConnect(tester);
    await tester.pumpAndSettle();
    expect(launches, 2);
    final action = find.byKey(const ValueKey('profile-platform-connect-TIKTOK'));
    expect(tester.widget<FilledButton>(action).onPressed, isNotNull);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('connect buttons fit 320dp at 2x text in ${mode.name} mode',
        (tester) async {
      _signIn('owner-a');
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      AppTheme.applyThemeMode(mode);
      addTearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));
      await tester.pumpWidget(MaterialApp(
        theme: mode == ThemeMode.light ? AppTheme.light : AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!),
        home: ConnectionsScreen(apiClient: _StatusApiClient(list: () async => const [])),
      ));
      await tester.pumpAndSettle();
      for (final platform in connectablePlatforms) {
        final action = find.byKey(
            ValueKey('profile-platform-connect-${platform.apiValue}'));
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        expect(tester.widget<ButtonStyleButton>(action).onPressed, isNotNull);
        final bounds = tester.getRect(action);
        expect(bounds.width, greaterThanOrEqualTo(48));
        expect(bounds.height, greaterThanOrEqualTo(48));
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(320));
        expect(find.descendant(of: action, matching: find.text('เชื่อมต่อ')),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('connected account and disconnect action fit 320dp at 2x text',
      (tester) async {
    _signIn('owner-a');
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
        child: child!),
      home: ConnectionsScreen(apiClient: _StatusApiClient(list: () async => const [
        SocialConnectionResult(platform: 'TIKTOK', connected: true, displayName: '@mina'),
      ])),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.renderObject<RenderParagraph>(find.text('@mina')).didExceedMaxLines, isFalse);
    final action = find.byKey(const ValueKey('profile-platform-disconnect-TIKTOK'));
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('ตัดการเชื่อมต่อ TikTok?'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byKey(const ValueKey('disconnect-confirm'))).height,
        greaterThanOrEqualTo(48));
    final cancel = find.byKey(const ValueKey('disconnect-cancel'));
    expect(tester.getSize(cancel).height, greaterThanOrEqualTo(48));
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('social return opt-in matches $platform', (tester) async {
      String? requestedTarget;
      var launched = false;
      await tester.pumpWidget(MaterialApp(
        home: ConnectionsScreen(
          apiClient: _StatusApiClient(
            list: () async => const [],
            connect: (returnTarget) async {
              requestedTarget = returnTarget;
              return _connectLink();
            },
          ),
          launchConnectUrl: (_) async {
            launched = true;
            return true;
          },
        ),
      ));
      await tester.pumpAndSettle();
      await _tapConnect(tester);
      await tester.pumpAndSettle();

      expect(launched, isTrue);
      expect(
        requestedTarget,
        platform == TargetPlatform.android ? 'android-staging' : 'ios-staging',
      );
    }, variant: TargetPlatformVariant.only(platform));
  }

  test('social return target follows the Android package of each build mode',
      () {
    // Release is the Production package (scheme postdee); debug and profile
    // are both the Staging package (scheme postdee-staging). Widget tests run
    // in debug mode, so the release/profile cases are checked directly here.
    expect(
      socialConnectReturnTarget(
          isWeb: false, platform: TargetPlatform.android, isReleaseMode: true),
      'android',
    );
    expect(
      socialConnectReturnTarget(
          isWeb: false, platform: TargetPlatform.android, isReleaseMode: false),
      'android-staging',
    );
    // The iPhone app's in-app sign-in sheet follows the same split.
    expect(
      socialConnectReturnTarget(
          isWeb: false, platform: TargetPlatform.iOS, isReleaseMode: true),
      'ios',
    );
    expect(
      socialConnectReturnTarget(
          isWeb: false, platform: TargetPlatform.iOS, isReleaseMode: false),
      'ios-staging',
    );
    for (final isReleaseMode in [true, false]) {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        expect(
          socialConnectReturnTarget(
              isWeb: true, platform: platform, isReleaseMode: isReleaseMode),
          isNull,
        );
      }
      for (final platform in [
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        expect(
          socialConnectReturnTarget(
              isWeb: false, platform: platform, isReleaseMode: isReleaseMode),
          isNull,
        );
      }
    }
  });

  for (final launched in [true, false]) {
    testWidgets(
        'return before launcher completion ${launched ? 'refreshes once' : 'does not refresh a failed launch'}',
        (tester) async {
      _signIn('owner-a');
      final launch = Completer<bool>();
      var refreshes = 0;
      await tester.pumpWidget(MaterialApp(
        home: ConnectionsScreen(
          apiClient: _StatusApiClient(
            list: () async => const [],
            refresh: () async {
              refreshes += 1;
              return const [
                SocialConnectionResult(
                    platform: 'TIKTOK', connected: true, displayName: '@seller'),
              ];
            },
          ),
          launchConnectUrl: (_) => launch.future,
        ),
      ));
      await tester.pumpAndSettle();
      await _tapConnect(tester);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(refreshes, 0);

      // Token rotation preserves the pending return for the same account.
      _signIn('owner-a', token: 'refreshed-token');
      launch.complete(launched);
      await tester.pumpAndSettle();
      expect(refreshes, launched ? 1 : 0);
      expect(find.text('@seller'), launched ? findsOneWidget : findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(refreshes, launched ? 1 : 0);
    });
  }

  for (final cancellation in ['owner change', 'screen closed']) {
    testWidgets('$cancellation cancels browser fallback after native app rejection',
        (tester) async {
      _signIn('owner-a');
      const channel = MethodChannel(
        'com.postdee.postdee_mobile/secure_custom_tabs',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final nativeResult = Completer<bool>();
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return call.method == 'launchApp' ? nativeResult.future : true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(MaterialApp(
        home: ConnectionsScreen(
          apiClient: _StatusApiClient(list: () async => const []),
        ),
      ));
      await tester.pumpAndSettle();
      await _tapConnect(tester);
      await tester.pump();
      expect(methods, ['launchApp']);
      if (cancellation == 'owner change') {
        _signIn('owner-b');
        await tester.pump();
      } else {
        await tester.pumpWidget(const SizedBox.shrink());
      }
      nativeResult.complete(false);
      await tester.pumpAndSettle();
      expect(methods, ['launchApp']);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('owner switch discards a pending OAuth link before browser launch',
      (tester) async {
    _signIn('owner-a');
    final link = Completer<SocialConnectLinkResult>();
    var launched = false;
    await tester.pumpWidget(MaterialApp(
      home: ConnectionsScreen(
        apiClient: _StatusApiClient(
          list: () async => const [],
          connect: (_) => link.future,
        ),
        launchConnectUrl: (_) async {
          launched = true;
          return true;
        },
      ),
    ));
    await tester.pumpAndSettle();
    await _tapConnect(tester);
    await tester.pump();
    _signIn('owner-b');
    await tester.pump();
    link.complete(_connectLink());
    await tester.pumpAndSettle();

    expect(launched, isFalse);
    expect(find.textContaining('เปิดหน้าล็อกอิน'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner switch ignores a late refresh and reloads current accounts',
      (tester) async {
    _signIn('owner-a');
    final refresh = Completer<List<SocialConnectionResult>>();
    final counts = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: ConnectionsScreen(
        apiClient: _StatusApiClient(
          list: () async => [
            SocialConnectionResult(
              platform: 'TIKTOK',
              connected: true,
              displayName: PostDeeAuthSessionStore.instance.session.stableUserId ==
                      'owner-a'
                  ? '@owner-a'
                  : '@owner-b',
            ),
          ],
          refresh: () => refresh.future,
        ),
        onConnectionsChanged: counts.add,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
    await tester.pump();
    _signIn('owner-b');
    await tester.pump();
    await tester.pump();
    refresh.complete(const [
      SocialConnectionResult(
          platform: 'TIKTOK', connected: true, displayName: '@old-refresh'),
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: true),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('@owner-b'), findsOneWidget);
    expect(find.text('@owner-a'), findsNothing);
    expect(find.text('@old-refresh'), findsNothing);
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(counts, [1, 1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner switch cancels a return waiting on browser completion',
      (tester) async {
    _signIn('owner-a');
    final launch = Completer<bool>();
    var refreshes = 0;
    await tester.pumpWidget(MaterialApp(
      home: ConnectionsScreen(
        apiClient: _StatusApiClient(
          list: () async => const [],
          refresh: () async {
            refreshes += 1;
            return const [];
          },
        ),
        launchConnectUrl: (_) => launch.future,
      ),
    ));
    await tester.pumpAndSettle();
    await _tapConnect(tester);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    _signIn('owner-b');
    await tester.pump();
    launch.complete(true);
    await tester.pumpAndSettle();
    expect(refreshes, 0);
    expect(find.textContaining('เปิดหน้าล็อกอิน'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final inlineCard in [false, true]) {
    testWidgets(
        '${inlineCard ? 'inline connection card' : 'connections page'} hides unavailable destinations while retaining connected accounts',
        (tester) async {
      final changes = <int>[];
      final client = _StatusApiClient(
        list: () async => const [
          SocialConnectionResult(
            platform: 'YOUTUBE_SHORTS',
            connected: true,
            displayName: '@seller',
          ),
          SocialConnectionResult(platform: 'SHOPEE_VIDEO', connected: true),
          SocialConnectionResult(platform: 'LAZADA_VIDEO', connected: true),
        ],
      );
      await tester.pumpWidget(MaterialApp(
        home: inlineCard
            ? Scaffold(
                body: ListView(children: [
                  ConnectedPlatformsCard(
                    apiClient: client,
                    onConnectionsChanged: changes.add,
                  ),
                ]),
              )
            : ConnectionsScreen(
                apiClient: client,
                onConnectionsChanged: changes.add,
              ),
      ));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Facebook Reels'), 250);
      await tester.pumpAndSettle();

      expect(find.text('TikTok'), findsOneWidget);
      expect(find.text('YouTube Shorts'), findsOneWidget);
      expect(find.text('Instagram Reels'), findsOneWidget);
      expect(find.text('Facebook Reels'), findsOneWidget);
      expect(
        tester
            .widgetList<SocialPlatformLogo>(find.byType(SocialPlatformLogo))
            .map((logo) => logo.platform),
        [
          SocialPlatform.tiktok,
          SocialPlatform.youtubeShorts,
          SocialPlatform.instagramReels,
          SocialPlatform.facebookReels,
          // Listed out by this server: shown as not available.
          SocialPlatform.threads,
        ],
      );
      expect(find.byKey(const ValueKey('profile-platform-unavailable-THREADS')),
          findsOneWidget);
      expect(find.text('Shopee Video'), findsNothing);
      expect(find.text('Lazada Video'), findsNothing);
      expect(find.text('เร็วๆ นี้'), findsNothing);
      expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
      expect(find.text('@seller'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('profile-platform-disconnect-YOUTUBE_SHORTS')),
        findsOneWidget,
      );
      expect(find.text('เชื่อมต่อ'), findsNWidgets(3));
      expect(changes, [1]);
    });
  }

  testWidgets('loading social status does not claim zero connected accounts',
      (tester) async {
    final result = Completer<List<SocialConnectionResult>>();
    await tester.pumpWidget(MaterialApp(
      home: ConnectionsScreen(
        apiClient: _StatusApiClient(list: () => result.future),
      ),
    ));
    await tester.pump();

    expect(findDisplayText('เชื่อมต่อแล้ว 0/5 ช่องทาง'), findsNothing);
    expect(findDisplayText('กำลังตรวจสอบช่องทาง...'), findsOneWidget);
    expect(find.text('เชื่อมต่อ'), findsNothing);

    result.complete(const []);
    await tester.pumpAndSettle();
    expect(findDisplayText('เชื่อมต่อแล้ว 0/5 ช่องทาง'), findsOneWidget);
  });

  testWidgets('failed status is unknown and retry confirms real accounts',
      (tester) async {
    var calls = 0;
    final changes = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: ConnectionsScreen(
        onConnectionsChanged: changes.add,
        apiClient: _StatusApiClient(list: () async {
          calls += 1;
          if (calls == 1) {
            throw const ApiException('Request failed', statusCode: 503);
          }
          return const [
            SocialConnectionResult(
              platform: 'TIKTOK',
              connected: true,
              displayName: '@seller',
            ),
          ];
        }),
      ),
    ));
    await tester.pumpAndSettle();

    expect(findDisplayText('เชื่อมต่อแล้ว 0/5 ช่องทาง'), findsNothing);
    expect(find.text('0/5'), findsNothing);
    expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsOneWidget);
    expect(find.text('เชื่อมต่อ'), findsNothing);
    expect(changes, isEmpty);
    expect(find.textContaining('Request failed'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('profile-platforms-retry')));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(changes, [1]);
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(find.text('@seller'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-platform-disconnect-TIKTOK')),
        findsOneWidget);
  });

  testWidgets('failed refresh hides stale account claims and locks mutations',
      (tester) async {
    final changes = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: ConnectionsScreen(
        onConnectionsChanged: changes.add,
        apiClient: _StatusApiClient(
          list: () async => const [
            SocialConnectionResult(
              platform: 'TIKTOK',
              connected: true,
              displayName: '@seller',
            ),
          ],
          refresh: () async =>
              throw const ApiException('Request failed', statusCode: 503),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-platforms-refresh')));
    await tester.pumpAndSettle();

    expect(findDisplayText('ตรวจสอบช่องทางไม่ได้'), findsOneWidget);
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsNothing);
    expect(find.text('@seller'), findsNothing);
    expect(find.byKey(const ValueKey('profile-platform-disconnect-TIKTOK')),
        findsNothing);
    expect(find.text('เชื่อมต่อ'), findsNothing);
    expect(changes, [1]);

    await tester.tap(find.byKey(const ValueKey('profile-platforms-retry')));
    await tester.pumpAndSettle();
    expect(findDisplayText('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
    expect(changes, [1, 1]);
  });
}

void _signIn(String owner, {String token = 'test-token'}) {
  PostDeeAuthSessionStore.instance.signIn(
    AuthSession(userId: owner, idToken: token),
  );
}

Future<void> _tapConnect(WidgetTester tester) async {
  final button =
      find.byKey(const ValueKey('profile-platform-connect-TIKTOK'));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  // The guide opens first; continuing it starts the link request.
  await continueConnectGuide(tester);
}
