import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/notifications/background_notification_inbox.dart';
import 'package:postdee_mobile/features/notifications/background_push_recorder.dart';
import 'package:postdee_mobile/features/notifications/firebase_push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/notification_history_store.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/main.dart' show postDeeFirebaseMessagingBackgroundHandler;
import 'package:shared_preferences/shared_preferences.dart';

/// Storage both "isolates" share in these tests.
class _MemoryStorage implements NotificationInboxStorage {
  final values = <String, String>{};
  bool failReads = false;

  @override
  Future<Set<String>> keys() async {
    if (failReads) throw StateError('storage unavailable');
    return values.keys.toSet();
  }

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('storage unavailable');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);

  Iterable<String> get entryKeys =>
      values.keys.where((key) => key != BackgroundNotificationInbox.signedInOwnerKey);
}

class _FakeMessagingClient implements FirebaseMessagingClient {
  // Closed by the test that uses them.
  // ignore: close_sinks
  final opened = StreamController<PushNotificationMessage>.broadcast();
  // ignore: close_sinks
  final foreground = StreamController<PushNotificationMessage>.broadcast();

  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<String?> getToken() async => null;
  @override
  Future<void> deleteToken() async {}
  @override
  Future<PushNotificationMessage?> getInitialMessage() async => null;
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
  @override
  Stream<PushNotificationMessage> get onForegroundMessage => foreground.stream;
  @override
  Stream<PushNotificationMessage> get onMessageOpenedApp => opened.stream;
}

AuthSession _session(String owner) =>
    AuthSession.authenticated(userId: owner, idToken: 'token-$owner');

PushNotificationMessage _push(String title,
        {String? userId = 'seller-a', String? messageId, String? postId}) =>
    PushNotificationMessage(
      title: title,
      body: '$title body',
      userId: userId,
      messageId: messageId,
      postId: postId,
      type: 'publish_result',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MemoryStorage storage;
  late BackgroundNotificationInbox inbox;
  late PostDeeAuthSessionStore sessions;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    storage = _MemoryStorage();
    inbox = BackgroundNotificationInbox(storage: storage);
    sessions = PostDeeAuthSessionStore();
  });

  SharedPreferencesNotificationHistoryStore phoneStore() =>
      SharedPreferencesNotificationHistoryStore(
          sessionStore: sessions, inbox: inbox);

  group('signed-in account record', () {
    test('follows sign-in, account switch and sign-out', () async {
      final stop = inbox.trackSignedInOwner(sessions);
      sessions.signIn(_session('seller-a'));
      await pumpEventQueue();
      expect(await inbox.signedInOwner(), 'seller-a');

      sessions.signIn(_session('seller-b'));
      await pumpEventQueue();
      expect(await inbox.signedInOwner(), 'seller-b');

      sessions.signOut();
      await pumpEventQueue();
      expect(await inbox.signedInOwner(), isNull);
      stop();
    });

    test('a start-up before the session is restored keeps the record',
        () async {
      await inbox.rememberSignedInOwner('seller-a');
      final stop = inbox.trackSignedInOwner(sessions);
      await pumpEventQueue();
      expect(await inbox.signedInOwner(), 'seller-a');
      stop();
    });
  });

  group('background handler', () {
    test('keeps a push only for the signed-in account', () async {
      await inbox.rememberSignedInOwner('seller-a');

      expect(
          await recordBackgroundPushNotification(_push('Mine', messageId: 'm1'),
              inbox: inbox),
          isTrue);
      expect(
          await recordBackgroundPushNotification(
              _push('Other account', userId: 'seller-b', messageId: 'm2'),
              inbox: inbox),
          isFalse);
      expect(
          await recordBackgroundPushNotification(
              _push('No recipient', userId: null, messageId: 'm3'),
              inbox: inbox),
          isFalse);
      expect(
          await recordBackgroundPushNotification(
              const PushNotificationMessage(
                  title: ' ', body: '', userId: 'seller-a', messageId: 'm4'),
              inbox: inbox),
          isFalse);

      final kept = await inbox.entriesFor('seller-a');
      expect(kept.values.map((entry) => entry.notification.title), ['Mine']);
      expect(kept.values.single.notification.messageId, 'm1');
      expect(await inbox.entriesFor('seller-b'), isEmpty);
    });

    test('keeps nothing while no account is recorded (signed out)', () async {
      expect(
          await recordBackgroundPushNotification(_push('Late', messageId: 'm1'),
              inbox: inbox),
          isFalse);
      expect(storage.values, isEmpty);
    });

    test('never throws when storage fails', () async {
      storage.failReads = true;
      expect(
          await recordBackgroundPushNotification(_push('Lost', messageId: 'm1'),
              inbox: inbox),
          isFalse);
    });

    test('the same push delivered twice is kept once', () async {
      await inbox.rememberSignedInOwner('seller-a');
      await recordBackgroundPushNotification(_push('Twice', messageId: 'm1'),
          inbox: inbox);
      await recordBackgroundPushNotification(_push('Twice', messageId: 'm1'),
          inbox: inbox);
      expect(storage.entryKeys, hasLength(1));
    });

    test('a phone closed for weeks keeps only the newest pushes', () async {
      await inbox.rememberSignedInOwner('seller-a');
      final start = DateTime(2026, 12, 1);
      for (var index = 0; index < notificationHistoryMaxItems + 5; index++) {
        await recordBackgroundPushNotification(
            _push('Push $index', messageId: 'm$index'),
            inbox: inbox,
            now: () => start.add(Duration(minutes: index)));
      }
      final kept = await inbox.entriesFor('seller-a');
      expect(kept, hasLength(notificationHistoryMaxItems));
      expect(kept.values.map((entry) => entry.notification.title),
          isNot(contains('Push 0')));
    });

    test('the entry point maps the push and does not throw without storage',
        () async {
      // No platform storage in tests: the handler swallows the failure.
      await expectLater(
          postDeeFirebaseMessagingBackgroundHandler(const RemoteMessage(
            messageId: 'm1',
            data: {'userId': 'seller-a', 'type': 'publish_result'},
            notification: RemoteNotification(title: 'Posted', body: 'Done'),
          )),
          completes);
    });

    test('the push id is read from the FCM message', () {
      final message = pushNotificationMessageFromRemote(const RemoteMessage(
          messageId: '0:123%abc', data: {'userId': 'seller-a'}));
      expect(message.messageId, '0:123%abc');
    });
  });

  group('saved list', () {
    test('a load brings in background pushes and the save removes the copies',
        () async {
      sessions.signIn(_session('seller-a'));
      await inbox.rememberSignedInOwner('seller-a');
      await recordBackgroundPushNotification(_push('Night', messageId: 'm1'),
          inbox: inbox);

      final center = PostDeeNotificationCenter()
        ..attachHistory(phoneStore(), sessionStore: sessions);
      await pumpEventQueue();

      expect(center.items.map((item) => item.title), ['Night']);
      expect(center.hasUnread, isTrue);
      expect(storage.entryKeys, isEmpty);

      // Still there after a restart, now from the saved list.
      center.detachHistory();
      final restarted = PostDeeNotificationCenter()
        ..attachHistory(phoneStore(), sessionStore: sessions);
      await pumpEventQueue();
      expect(restarted.items.map((item) => item.title), ['Night']);
      restarted.detachHistory();
    });

    test('coming back to the app picks up pushes that arrived meanwhile',
        () async {
      sessions.signIn(_session('seller-a'));
      await inbox.rememberSignedInOwner('seller-a');
      final center = PostDeeNotificationCenter()
        ..attachHistory(phoneStore(), sessionStore: sessions);
      await pumpEventQueue();
      expect(center.items, isEmpty);

      await recordBackgroundPushNotification(_push('Later', messageId: 'm1'),
          inbox: inbox);
      center.reloadSavedHistory();
      await pumpEventQueue();

      expect(center.items.map((item) => item.title), ['Later']);
      center.detachHistory();
    });

    test('another account never sees the waiting pushes', () async {
      await inbox.rememberSignedInOwner('seller-a');
      await recordBackgroundPushNotification(_push('For A', messageId: 'm1'),
          inbox: inbox);

      sessions.signIn(_session('seller-b'));
      final center = PostDeeNotificationCenter()
        ..attachHistory(phoneStore(), sessionStore: sessions);
      await pumpEventQueue();

      expect(center.items, isEmpty);
      expect(await inbox.entriesFor('seller-a'), hasLength(1));
      center.detachHistory();
    });

    test('a tapped push that was also kept in the background shows once',
        () async {
      sessions.signIn(_session('seller-a'));
      await inbox.rememberSignedInOwner('seller-a');
      await recordBackgroundPushNotification(
          _push('Posted', messageId: 'm1', postId: 'post-1'),
          inbox: inbox);
      final center = PostDeeNotificationCenter()
        ..attachHistory(phoneStore(), sessionStore: sessions);
      final client = _FakeMessagingClient();
      final openedPosts = <String>[];
      final gateway = FirebasePushMessagingGateway(
        client: client,
        center: center,
        sessionStore: sessions,
        onOpenPost: openedPosts.add,
        playSuccessSound: () {},
        playFailureSound: () {},
      );
      await gateway.start();
      await pumpEventQueue();

      client.opened.add(_push('Posted', messageId: 'm1', postId: 'post-1'));
      await pumpEventQueue();

      expect(center.items.map((item) => item.title), ['Posted']);
      expect(openedPosts, ['post-1']);

      // The other order: tapped first, background copy loaded afterwards.
      client.opened.add(_push('Second', messageId: 'm2'));
      await recordBackgroundPushNotification(_push('Second', messageId: 'm2'),
          inbox: inbox);
      center.reloadSavedHistory();
      await pumpEventQueue();
      expect(center.items.map((item) => item.title), ['Second', 'Posted']);

      await gateway.dispose();
      await client.opened.close();
      await client.foreground.close();
      center.detachHistory();
    });

    test('a broken inbox does not hide the saved list', () async {
      sessions.signIn(_session('seller-a'));
      final saved = PostDeeNotification(
          title: 'Saved', body: 'b', receivedAt: DateTime.now(), messageId: 'm0');
      await phoneStore().save('seller-a', [NotificationHistoryEntry(saved)]);
      storage.failReads = true;

      expect((await phoneStore().load('seller-a')).single.notification, saved);
    });

    test('account deletion removes waiting pushes and the account record',
        () async {
      await inbox.rememberSignedInOwner('seller-a');
      await recordBackgroundPushNotification(_push('For A', messageId: 'm1'),
          inbox: inbox);
      await inbox.rememberSignedInOwner('seller-b');
      await recordBackgroundPushNotification(
          _push('For B', userId: 'seller-b', messageId: 'm2'),
          inbox: inbox);
      await inbox.rememberSignedInOwner('seller-a');

      await phoneStore().clearForDeletedAccount('seller-a');

      expect(await inbox.entriesFor('seller-a'), isEmpty);
      expect(await inbox.signedInOwner(), isNull);
      expect(await inbox.entriesFor('seller-b'), hasLength(1));
    });
  });

  group('saved entry format', () {
    test('keeps the message id and still reads entries saved without one', () {
      final entry = NotificationHistoryEntry(PostDeeNotification(
          title: 't', body: 'b', receivedAt: DateTime(2026, 12, 3), messageId: 'm1'));
      final json = jsonDecode(jsonEncode(entry.toJson()));
      expect(NotificationHistoryEntry.tryParse(json)!.notification.messageId,
          'm1');

      final older = NotificationHistoryEntry.tryParse({
        'title': 't',
        'body': 'b',
        'receivedAt': DateTime(2026, 12, 3).toIso8601String(),
        'read': true,
      });
      expect(older!.notification.messageId, isNull);
      expect(older.read, isTrue);

      expect(
          NotificationHistoryEntry.tryParse({
            'title': 't',
            'body': 'b',
            'receivedAt': DateTime(2026, 12, 3).toIso8601String(),
            'messageId': 42,
          }),
          isNull);
    });
  });
}
