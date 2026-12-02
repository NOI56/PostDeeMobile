import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/notifications/notification_history_store.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 3, 12);

AuthSession _session(String owner) =>
    AuthSession.authenticated(userId: owner, idToken: 'token-$owner');

PostDeeNotification _notice(String title, DateTime receivedAt,
        {String? postId, String? type}) =>
    PostDeeNotification(
      title: title,
      body: '$title body',
      receivedAt: receivedAt,
      postId: postId,
      type: type,
    );

String _key(String owner) =>
    'postdee.notification_history.v1.${Uri.encodeComponent(owner)}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PostDeeAuthSessionStore sessions;
  late SharedPreferences preferences;
  late SharedPreferencesNotificationHistoryStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    sessions = PostDeeAuthSessionStore()..signIn(_session('seller/a'));
    store = SharedPreferencesNotificationHistoryStore(
      preferences: preferences,
      sessionStore: sessions,
      clock: () => _now,
    );
  });

  test('saves and loads notifications with read state, newest first',
      () async {
    final older = _notice('Older', _now.subtract(const Duration(hours: 5)),
        postId: 'post-1', type: 'publish_result');
    final newer = _notice('Newer', _now.subtract(const Duration(minutes: 1)),
        type: supportReplyPushType);
    final utc = _notice('Utc', _now.toUtc().subtract(const Duration(hours: 1)));

    await store.save('seller/a', [
      NotificationHistoryEntry(older, read: true),
      NotificationHistoryEntry(newer),
      NotificationHistoryEntry(utc),
    ]);

    expect(preferences.getString(_key('seller/a')), isNotNull);
    final loaded = await store.load('seller/a');
    expect(loaded.map((entry) => entry.notification.title).toList(),
        ['Newer', 'Utc', 'Older']);
    // Phone-time notifications read back as the very same value, so the
    // in-memory list and a reloaded copy are not shown twice.
    expect(loaded.first.notification, newer);
    expect(loaded.last.notification, older);
    // A UTC time reads back as the same moment, in phone time.
    expect(loaded[1].notification.receivedAt.isAtSameMomentAs(utc.receivedAt),
        isTrue);
    expect(loaded[1].notification.receivedAt.isUtc, isFalse);
    expect(loaded.map((entry) => entry.read).toList(), [false, false, true]);
    expect(loaded.last.notification.postId, 'post-1');
    expect(loaded.last.notification.type, 'publish_result');
  });

  test('saves the moment in UTC, so a trip to another time zone does not '
      'shift it', () async {
    final received = _now.subtract(const Duration(minutes: 30));
    await store.save('seller/a', [
      NotificationHistoryEntry(_notice('Trip', received)),
    ]);

    final stored = jsonDecode(preferences.getString(_key('seller/a'))!)
        as Map<String, Object?>;
    final saved = (stored['items'] as List).single as Map<String, Object?>;
    final text = saved['receivedAt'] as String;
    expect(text, endsWith('Z'),
        reason: 'A time without an offset is read in whatever zone the '
            'phone is in later.');
    expect(DateTime.parse(text).isAtSameMomentAs(received), isTrue);
    final loaded = await store.load('seller/a');
    expect(loaded.single.notification.receivedAt, received);
    expect(loaded.single.notification.receivedAt.isUtc, isFalse);
  });

  test('a time saved by an earlier build, without an offset, still loads '
      'as phone time', () async {
    final earlier = _now.subtract(const Duration(hours: 2));
    await preferences.setString(
        _key('seller/a'),
        jsonEncode({
          'version': 1,
          'items': [
            {
              'title': 'Old build',
              'body': 'Body',
              'receivedAt': earlier.toIso8601String(),
              'read': false,
            },
          ],
        }));
    expect(earlier.toIso8601String(), isNot(endsWith('Z')));

    final loaded = await store.load('seller/a');
    expect(loaded.single.notification.receivedAt, earlier);
  });

  test('keeps at most 50 notifications', () async {
    final entries = [
      for (var i = 0; i < 60; i++)
        NotificationHistoryEntry(
            _notice('n$i', _now.subtract(Duration(minutes: i)))),
    ];

    await store.save('seller/a', entries);

    final stored = jsonDecode(preferences.getString(_key('seller/a'))!)
        as Map<String, Object?>;
    expect((stored['items'] as List).length, notificationHistoryMaxItems);
    final loaded = await store.load('seller/a');
    expect(loaded, hasLength(50));
    expect(loaded.first.notification.title, 'n0');
    expect(loaded.last.notification.title, 'n49');
  });

  test('drops notifications older than 30 days on save and load', () async {
    final recent = _notice('Recent', _now.subtract(const Duration(days: 29)));
    final old = _notice('Old', _now.subtract(const Duration(days: 31)));
    await store.save('seller/a', [
      NotificationHistoryEntry(recent),
      NotificationHistoryEntry(old),
    ]);
    expect((await store.load('seller/a')).map((e) => e.notification),
        [recent]);

    // A copy saved earlier ages out when it is read later.
    final later = SharedPreferencesNotificationHistoryStore(
      preferences: preferences,
      sessionStore: sessions,
      clock: () => _now.add(const Duration(days: 2)),
    );
    expect(await later.load('seller/a'), isEmpty);
  });

  test('corrupt or unexpected saved data reads as empty', () async {
    for (final value in [
      '{not json',
      '[]',
      '{"version":1,"items":"nope"}',
      '{"version":2,"items":[]}',
    ]) {
      await preferences.setString(_key('seller/a'), value);
      expect(await store.load('seller/a'), isEmpty, reason: value);
    }

    await preferences.setString(
        _key('seller/a'),
        jsonEncode({
          'version': 1,
          'items': [
            {'title': 'Bad'},
            {
              'title': 'Good',
              'body': 'Body',
              'receivedAt': _now.toIso8601String(),
              'read': true,
            },
          ],
        }));
    final loaded = await store.load('seller/a');
    expect(loaded.single.notification.title, 'Good');
    expect(loaded.single.read, isTrue);
  });

  test('keeps each account separate and refuses another account', () async {
    await store.save('seller/a', [
      NotificationHistoryEntry(_notice('A', _now)),
    ]);

    expect(() => store.load('seller-b'),
        throwsA(isA<AuthSessionChangedException>()));
    expect(() => store.save('seller-b', const []),
        throwsA(isA<AuthSessionChangedException>()));

    sessions.signIn(_session('seller-b'));
    expect(await store.load('seller-b'), isEmpty);
    await store.save('seller-b', [
      NotificationHistoryEntry(_notice('B', _now)),
    ]);
    expect(() => store.load('seller/a'),
        throwsA(isA<AuthSessionChangedException>()));

    sessions.signIn(_session('seller/a'));
    expect((await store.load('seller/a')).single.notification.title, 'A');

    sessions.signOut();
    expect(() => store.load('seller/a'),
        throwsA(isA<AuthSessionChangedException>()));
  });

  test('clearForDeletedAccount removes only that account', () async {
    await store.save('seller/a', [
      NotificationHistoryEntry(_notice('A', _now)),
    ]);
    sessions.signIn(_session('seller-b'));
    await store.save('seller-b', [
      NotificationHistoryEntry(_notice('B', _now)),
    ]);
    // The deleted account's session is already gone.
    sessions.signOut();

    await store.clearForDeletedAccount('seller/a');

    expect(preferences.getString(_key('seller/a')), isNull);
    expect(preferences.getString(_key('seller-b')), isNotNull);
    expect(() => store.clearForDeletedAccount(' '), throwsArgumentError);
  });

  test('a save started before account deletion does not bring it back',
      () async {
    final save = store.save('seller/a', [
      NotificationHistoryEntry(_notice('A', _now)),
    ]);
    final deletion = store.clearForDeletedAccount('seller/a');

    await expectLater(save, throwsA(isA<AuthSessionChangedException>()));
    await deletion;
    expect(preferences.getString(_key('seller/a')), isNull);
  });
}
