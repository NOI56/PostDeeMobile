import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/notifications/notification_history_store.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:shared_preferences/shared_preferences.dart';

AuthSession _session(String owner) =>
    AuthSession.authenticated(userId: owner, idToken: 'token-$owner');

PostDeeNotification _notice(String title, {Duration ago = Duration.zero}) =>
    PostDeeNotification(
      title: title,
      body: '$title body',
      receivedAt: DateTime.now().subtract(ago),
    );

/// A store whose loads finish only when the test says so.
class _ControlledStore implements NotificationHistoryStore {
  final loads = <String, List<Completer<List<NotificationHistoryEntry>>>>{};
  final saves = <(String, List<NotificationHistoryEntry>)>[];

  @override
  Future<List<NotificationHistoryEntry>> load(String ownerUserId) {
    final completer = Completer<List<NotificationHistoryEntry>>();
    loads.putIfAbsent(ownerUserId, () => []).add(completer);
    return completer.future;
  }

  @override
  Future<void> save(
      String ownerUserId, List<NotificationHistoryEntry> entries) async {
    saves.add((ownerUserId, List.of(entries)));
  }

  @override
  Future<void> clearForDeletedAccount(String capturedOwnerUserId) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PostDeeAuthSessionStore sessions;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sessions = PostDeeAuthSessionStore()..signIn(_session('seller-a'));
  });

  SharedPreferencesNotificationHistoryStore phoneStore() =>
      SharedPreferencesNotificationHistoryStore(sessionStore: sessions);

  test('without attached history the center stays in memory only', () async {
    final center = PostDeeNotificationCenter()..add(_notice('Hello'));
    center.clear();
    await pumpEventQueue();

    expect(center.items, isEmpty);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getKeys(), isEmpty);
  });

  test('notifications and read state come back after a restart', () async {
    final first = PostDeeNotificationCenter()
      ..attachHistory(phoneStore(), sessionStore: sessions);
    await pumpEventQueue();
    final read = _notice('Read', ago: const Duration(minutes: 5));
    final unread = _notice('Unread');
    first
      ..add(read)
      ..add(unread)
      ..markRead(read);
    await pumpEventQueue();
    first.detachHistory();

    final restarted = PostDeeNotificationCenter()
      ..attachHistory(phoneStore(), sessionStore: sessions);
    await pumpEventQueue();

    expect(restarted.items, [unread, read]);
    expect(restarted.isUnread(unread), isTrue);
    expect(restarted.isUnread(read), isFalse);

    restarted.markAllRead();
    await pumpEventQueue();
    restarted.detachHistory();
    final again = PostDeeNotificationCenter()
      ..attachHistory(phoneStore(), sessionStore: sessions);
    await pumpEventQueue();
    expect(again.items, [unread, read]);
    expect(again.hasUnread, isFalse);
    again.detachHistory();
  });

  test('clear() forgets the list, then restores the signed-in history',
      () async {
    final center = PostDeeNotificationCenter()
      ..attachHistory(phoneStore(), sessionStore: sessions);
    await pumpEventQueue();
    final notice = _notice('Kept');
    center.add(notice);
    await pumpEventQueue();

    center.clear();
    expect(center.items, isEmpty);
    await pumpEventQueue();
    expect(center.items, [notice]);
    center.detachHistory();
  });

  test('a notification added while the history loads is kept and saved',
      () async {
    final store = _ControlledStore();
    final center = PostDeeNotificationCenter()
      ..attachHistory(store, sessionStore: sessions);
    final arrived = _notice('Arrived');
    center.add(arrived);
    // Nothing is written before the saved history is known.
    expect(store.saves, isEmpty);

    final savedRead = _notice('Saved read', ago: const Duration(hours: 1));
    final savedUnread = _notice('Saved unread', ago: const Duration(hours: 2));
    store.loads['seller-a']!.single.complete([
      NotificationHistoryEntry(arrived),
      NotificationHistoryEntry(savedRead, read: true),
      NotificationHistoryEntry(savedUnread),
    ]);
    await pumpEventQueue();

    expect(center.items, [arrived, savedRead, savedUnread]);
    expect(center.isUnread(savedRead), isFalse);
    expect(center.isUnread(savedUnread), isTrue);
    final saved = store.saves.last;
    expect(saved.$1, 'seller-a');
    expect(saved.$2.map((entry) => entry.notification),
        [arrived, savedRead, savedUnread]);
    expect(saved.$2.map((entry) => entry.read), [false, true, false]);
    center.detachHistory();
  });

  test('a late load for the previous account never lands', () async {
    final store = _ControlledStore();
    final center = PostDeeNotificationCenter()
      ..attachHistory(store, sessionStore: sessions);

    sessions.signIn(_session('seller-b'));
    center.clear();
    store.loads['seller-a']!.single
        .complete([NotificationHistoryEntry(_notice('A only'))]);
    await pumpEventQueue();
    expect(center.items, isEmpty);
    expect(store.saves.where((save) => save.$1 == 'seller-a'), isEmpty);

    final forB = _notice('B notice');
    store.loads['seller-b']!.last
        .complete([NotificationHistoryEntry(forB)]);
    await pumpEventQueue();
    expect(center.items, [forB]);
    expect(store.saves.every((save) => save.$1 == 'seller-b'), isTrue);
    center.detachHistory();
  });

  test('an account change reloads even without a clear() call', () async {
    final store = _ControlledStore();
    final center = PostDeeNotificationCenter()
      ..attachHistory(store, sessionStore: sessions);
    store.loads['seller-a']!.single
        .complete([NotificationHistoryEntry(_notice('A'))]);
    await pumpEventQueue();
    expect(center.items.single.title, 'A');

    sessions.signIn(_session('seller-b'));
    expect(center.items, isEmpty);
    store.loads['seller-b']!.single
        .complete([NotificationHistoryEntry(_notice('B'))]);
    await pumpEventQueue();
    expect(center.items.single.title, 'B');
    center.detachHistory();
  });

  test('signed out, nothing is loaded or saved', () async {
    sessions.signOut();
    final store = _ControlledStore();
    final center = PostDeeNotificationCenter()
      ..attachHistory(store, sessionStore: sessions);
    center.add(_notice('Signed out'));
    center.markAllRead();
    await pumpEventQueue();

    expect(store.loads, isEmpty);
    expect(store.saves, isEmpty);
    center.detachHistory();
  });

  test('keeps at most 50 notifications in the list', () async {
    final store = _ControlledStore();
    final center = PostDeeNotificationCenter()
      ..attachHistory(store, sessionStore: sessions);
    store.loads['seller-a']!.single.complete(const []);
    await pumpEventQueue();
    for (var i = 0; i < 55; i++) {
      center.add(_notice('n$i'));
    }
    await pumpEventQueue();

    expect(center.items, hasLength(notificationHistoryMaxItems));
    expect(center.items.first.title, 'n54');
    expect(store.saves.last.$2, hasLength(notificationHistoryMaxItems));
    center.detachHistory();
  });
}
