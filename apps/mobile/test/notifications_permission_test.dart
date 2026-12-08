import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/platform/notification_settings.dart';
import 'package:postdee_mobile/features/notifications/firebase_push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/notification_permission_state.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';

import 'support/line_break_expectations.dart';

// Launch audit 2026-12-08, B6: a member who tapped "Don't allow" was never
// told and never got a post result. The Notifications screen now says so and
// opens the phone's notification settings, and reads the setting again when
// the app comes back to the front.

class _Client implements FirebaseMessagingClient {
  _Client({this.allowed = false});

  bool allowed;
  Completer<bool>? prompt;
  var requests = 0;

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  Future<bool> requestPermission() {
    requests += 1;
    return prompt?.future ?? Future.value(allowed);
  }

  @override
  Future<String?> getToken() async => 'device-token';

  @override
  Future<void> deleteToken() async {}

  @override
  Future<PushNotificationMessage?> getInitialMessage() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Stream<PushNotificationMessage> get onForegroundMessage =>
      const Stream.empty();

  @override
  Stream<PushNotificationMessage> get onMessageOpenedApp =>
      const Stream.empty();
}

Finder _key(String key) => find.byKey(ValueKey(key));

const _titleThai = 'การแจ้งเตือนของ PostDee ปิดอยู่';
const _bodyThai = 'ผลการโพสต์จะไม่แจ้งมาที่เครื่องนี้ จนกว่าจะเปิดการแจ้งเตือน';

Widget _app(PostDeeNotificationPermission permission,
        {Locale? locale, Future<bool> Function()? open, double scale = 1}) =>
    MaterialApp(
      locale: locale,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: NotificationsScreen(
        center: PostDeeNotificationCenter(),
        permission: permission,
        openNotificationSettings: open ?? () async => true,
      ),
    );

void main() {
  tearDown(() => PostDeeLayout.debugIsWebOverride = null);

  group('permission state', () {
    test('stays unknown and silent until a gateway reports', () async {
      final permission = PostDeeNotificationPermission();
      await permission.refresh();
      expect(permission.state, NotificationPermissionState.unknown);
      expect(permission.isBlocked, isFalse);
    });

    test('an open prompt hides "blocked" and a read meanwhile is ignored',
        () async {
      final permission = PostDeeNotificationPermission();
      var allowed = false;
      permission.attach(read: () async => allowed);
      permission.report(false);
      expect(permission.isBlocked, isTrue);

      permission.promptStarted();
      expect(permission.isBlocked, isFalse);
      await permission.refresh();
      expect(permission.isBlocked, isFalse);

      permission.promptFinished(false);
      expect(permission.isBlocked, isTrue);

      allowed = true;
      await permission.refresh();
      expect(permission.state, NotificationPermissionState.allowed);
      expect(permission.isBlocked, isFalse);
    });

    test('a read that started before a prompt does not overrule its answer',
        () async {
      final permission = PostDeeNotificationPermission();
      final slowRead = Completer<bool>();
      permission.attach(read: () => slowRead.future);
      final refresh = permission.refresh();
      permission.promptStarted();
      permission.promptFinished(true);
      slowRead.complete(false);
      await refresh;
      expect(permission.state, NotificationPermissionState.allowed);
    });

    test('detach forgets only the reader that is still attached', () async {
      final permission = PostDeeNotificationPermission();
      Future<bool> first() async => false;
      Future<bool> second() async => true;
      permission.attach(read: first);
      permission.attach(read: second);
      permission.detach(first);
      await permission.refresh();
      expect(permission.state, NotificationPermissionState.allowed);
      permission.detach(second);
      permission.report(false);
      await permission.refresh();
      expect(permission.state, NotificationPermissionState.blocked);
    });
  });

  group('push gateway', () {
    test('a "Don\'t allow" answer marks notifications blocked', () async {
      final sessions = PostDeeAuthSessionStore(
          initialSession: const AuthSession(userId: 'owner', idToken: 't'));
      final client = _Client()..prompt = Completer<bool>();
      final permission = PostDeeNotificationPermission();
      final gateway = FirebasePushMessagingGateway(
          client: client,
          sessionStore: sessions,
          center: PostDeeNotificationCenter(),
          permission: permission,
          registerToken: (_, __) async {});
      addTearDown(gateway.dispose);

      final bell = gateway.initialize();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(client.requests, 1);
      // The system prompt is open: no card yet.
      expect(permission.isBlocked, isFalse);

      client.prompt!.complete(false);
      await bell;
      expect(permission.isBlocked, isTrue);
    });

    test('turning notifications on in Settings registers the phone at once',
        () async {
      final sessions = PostDeeAuthSessionStore(
          initialSession: const AuthSession(userId: 'owner', idToken: 't'));
      final client = _Client();
      final permission = PostDeeNotificationPermission();
      final registered = <String>[];
      final gateway = FirebasePushMessagingGateway(
          client: client,
          sessionStore: sessions,
          center: PostDeeNotificationCenter(),
          permission: permission,
          registerToken: (token, _) async => registered.add(token));
      addTearDown(gateway.dispose);

      await gateway.initialize();
      expect(permission.isBlocked, isTrue);
      expect(registered, isEmpty);

      client.allowed = true;
      await permission.refresh();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(permission.isBlocked, isFalse);
      expect(registered, ['device-token']);
    });

    test('a disposed gateway no longer answers rechecks', () async {
      final permission = PostDeeNotificationPermission();
      final gateway = FirebasePushMessagingGateway(
          client: _Client(allowed: true),
          sessionStore: PostDeeAuthSessionStore(),
          center: PostDeeNotificationCenter(),
          permission: permission);
      await gateway.start();
      expect(permission.state, NotificationPermissionState.allowed);
      await gateway.dispose();
      permission.report(false);
      await permission.refresh();
      expect(permission.state, NotificationPermissionState.blocked);
    });
  });

  test('opening Settings never throws', () async {
    final previous = PostDeeNotificationSettings.opener;
    addTearDown(() => PostDeeNotificationSettings.opener = previous);
    PostDeeNotificationSettings.opener =
        () async => throw StateError('no settings page');
    expect(await PostDeeNotificationSettings.open(), isFalse);
    PostDeeNotificationSettings.opener = () async => true;
    expect(await PostDeeNotificationSettings.open(), isTrue);
  });

  group('Notifications screen', () {
    testWidgets('says results will not arrive and opens Settings',
        (tester) async {
      final permission = PostDeeNotificationPermission()..report(false);
      var opens = 0;
      await tester.pumpWidget(_app(permission,
          locale: const Locale('th'), open: () async {
        opens += 1;
        return true;
      }));
      await tester.pumpAndSettle();

      expect(_key('notifications-blocked-card'), findsOneWidget);
      expect(findDisplayText(_titleThai), findsOneWidget);
      expect(findDisplayText(_bodyThai), findsOneWidget);
      await tester.tap(_key('notifications-open-settings'));
      await tester.pumpAndSettle();
      expect(opens, 1);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('English copy, and a toast when Settings cannot open',
        (tester) async {
      final permission = PostDeeNotificationPermission()..report(false);
      await tester.pumpWidget(_app(permission,
          locale: const Locale('en'), open: () async => false));
      await tester.pumpAndSettle();

      expect(findDisplayText('PostDee notifications are off'), findsOneWidget);
      expect(
          findDisplayText(
              'Post results will not reach this phone until you turn them on.'),
          findsOneWidget);
      await tester.tap(_key('notifications-open-settings'));
      await tester.pump();
      expect(
          findDisplayText(
              "Could not open Settings. Turn on PostDee notifications in your phone's settings."),
          findsOneWidget);
    });

    testWidgets('no card while allowed or unknown', (tester) async {
      await tester.pumpWidget(_app(PostDeeNotificationPermission()));
      await tester.pumpAndSettle();
      expect(_key('notifications-blocked-card'), findsNothing);

      await tester.pumpWidget(
          _app(PostDeeNotificationPermission()..report(true)));
      await tester.pumpAndSettle();
      expect(_key('notifications-blocked-card'), findsNothing);
    });

    testWidgets('the website shows nothing new', (tester) async {
      PostDeeLayout.debugIsWebOverride = true;
      await tester.pumpWidget(
          _app(PostDeeNotificationPermission()..report(false)));
      await tester.pumpAndSettle();
      expect(_key('notifications-blocked-card'), findsNothing);
    });

    testWidgets('coming back from Settings with notifications on hides it',
        (tester) async {
      var allowed = false;
      final permission = PostDeeNotificationPermission()
        ..attach(read: () async => allowed)
        ..report(false);
      await tester.pumpWidget(_app(permission));
      await tester.pumpAndSettle();
      expect(_key('notifications-blocked-card'), findsOneWidget);

      allowed = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(_key('notifications-blocked-card'), findsNothing);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final permission = PostDeeNotificationPermission()..report(false);
      await tester.pumpWidget(
          _app(permission, locale: const Locale('th'), scale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_key('notifications-open-settings'), findsOneWidget);
    });
  });
}
