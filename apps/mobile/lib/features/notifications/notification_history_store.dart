import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_session.dart';
import 'background_notification_inbox.dart';
import 'push_notification.dart';

/// The most notifications the phone keeps for one account.
const notificationHistoryMaxItems = 50;

/// How long the phone keeps a received notification.
const notificationHistoryMaxAge = Duration(days: 30);

/// One saved notification and whether the member has read it.
@immutable
class NotificationHistoryEntry {
  const NotificationHistoryEntry(this.notification, {this.read = false});

  final PostDeeNotification notification;
  final bool read;

  Map<String, Object?> toJson() => {
        'title': notification.title,
        'body': notification.body,
        // The moment in UTC (ending in Z): a phone time without an offset
        // would be read in whatever zone the phone is in later, so a trip
        // abroad would shift every saved notification.
        'receivedAt': notification.receivedAt.toUtc().toIso8601String(),
        if (notification.postId != null) 'postId': notification.postId,
        if (notification.type != null) 'type': notification.type,
        if (notification.messageId != null)
          'messageId': notification.messageId,
        'read': read,
      };

  static NotificationHistoryEntry? tryParse(Object? json) {
    if (json is! Map) return null;
    final title = json['title'];
    final body = json['body'];
    final receivedAt = json['receivedAt'];
    final postId = json['postId'];
    final type = json['type'];
    final messageId = json['messageId'];
    if (title is! String || body is! String || receivedAt is! String) {
      return null;
    }
    if ((postId != null && postId is! String) ||
        (type != null && type is! String) ||
        (messageId != null && messageId is! String)) {
      return null;
    }
    // Shown in the phone's current zone. A time saved by an earlier build
    // has no offset and reads as phone time, as it was written. Phone time
    // also matches the received notification still in memory, so a reload
    // does not list it twice.
    final time = DateTime.tryParse(receivedAt)?.toLocal();
    if (time == null) return null;
    return NotificationHistoryEntry(
      PostDeeNotification(
        title: title,
        body: body,
        receivedAt: time,
        postId: postId as String?,
        type: type as String?,
        messageId: messageId as String?,
      ),
      read: json['read'] == true,
    );
  }
}

/// Newest first, without notifications older than
/// [notificationHistoryMaxAge] and beyond [notificationHistoryMaxItems].
List<NotificationHistoryEntry> pruneNotificationHistory(
    Iterable<NotificationHistoryEntry> entries,
    {required DateTime now}) {
  final cutoff = now.subtract(notificationHistoryMaxAge);
  final kept = entries
      .where((entry) => !entry.notification.receivedAt.isBefore(cutoff))
      .toList()
    ..sort((a, b) =>
        b.notification.receivedAt.compareTo(a.notification.receivedAt));
  return kept.length > notificationHistoryMaxItems
      ? kept.sublist(0, notificationHistoryMaxItems)
      : kept;
}

/// The notifications this phone received for one signed-in account.
abstract interface class NotificationHistoryStore {
  Future<List<NotificationHistoryEntry>> load(String ownerUserId);
  Future<void> save(String ownerUserId, List<NotificationHistoryEntry> entries);
  Future<void> clearForDeletedAccount(String capturedOwnerUserId);
}

/// Keeps each account's notifications on this phone only (nothing goes to the
/// server), so the in-app list survives a restart. Reads and writes only the
/// signed-in account's copy. A load also brings in what the push background
/// handler kept in [BackgroundNotificationInbox]; the save that follows
/// removes those copies.
class SharedPreferencesNotificationHistoryStore
    implements NotificationHistoryStore {
  const SharedPreferencesNotificationHistoryStore({
    SharedPreferences? preferences,
    PostDeeAuthSessionStore? sessionStore,
    DateTime Function()? clock,
    BackgroundNotificationInbox? inbox,
  })  : _preferences = preferences,
        _sessionStore = sessionStore,
        _clock = clock,
        _inboxOverride = inbox;

  final SharedPreferences? _preferences;
  final PostDeeAuthSessionStore? _sessionStore;
  final DateTime Function()? _clock;
  final BackgroundNotificationInbox? _inboxOverride;
  static int _deletionGeneration = 0;
  static final Map<String, Future<void>> _ownerTails = {};
  // Background copies each owner's last load returned; removed once a save
  // has written them into the saved list.
  static final Map<String, Set<String>> _loadedInboxKeys = {};

  BackgroundNotificationInbox? get _inbox =>
      _inboxOverride ?? BackgroundNotificationInbox.enabled;

  DateTime get _now => (_clock ?? DateTime.now)();
  AuthSession get _session =>
      (_sessionStore ?? PostDeeAuthSessionStore.instance).session;
  String _key(String owner) =>
      'postdee.notification_history.v1.${Uri.encodeComponent(owner)}';
  Future<SharedPreferences> get _activePreferences async =>
      _preferences ?? await SharedPreferences.getInstance();

  void _requireOwner(String owner, int deletionGeneration) {
    if (owner.isEmpty ||
        !_session.isSignedIn ||
        _session.stableUserId != owner ||
        deletionGeneration != _deletionGeneration) {
      throw const AuthSessionChangedException();
    }
  }

  /// Runs reads and writes of one account in call order, so a load never
  /// reads around a save that started before it.
  Future<T> _serialize<T>(String owner, Future<T> Function() operation) {
    final previous = _ownerTails[owner] ?? Future<void>.value();
    final result = previous.then((_) => operation());
    final tail =
        result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _ownerTails[owner] = tail;
    return result.whenComplete(() {
      if (identical(_ownerTails[owner], tail)) _ownerTails.remove(owner);
    });
  }

  List<NotificationHistoryEntry> _decode(String? value) {
    if (value == null) return const [];
    try {
      final json = jsonDecode(value);
      if (json is! Map || json['version'] != 1) return const [];
      final items = json['items'];
      if (items is! List) return const [];
      return items
          .map(NotificationHistoryEntry.tryParse)
          .whereType<NotificationHistoryEntry>()
          .toList();
    } on FormatException {
      return const [];
    }
  }

  @override
  Future<List<NotificationHistoryEntry>> load(String ownerUserId) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final preferences = await _activePreferences;
    return _serialize(ownerUserId, () async {
      _requireOwner(ownerUserId, generation);
      final saved = _decode(preferences.getString(_key(ownerUserId)));
      final waiting = await _readInbox(ownerUserId);
      _requireOwner(ownerUserId, generation);
      if (waiting.isEmpty) {
        return pruneNotificationHistory(saved, now: _now);
      }
      _loadedInboxKeys[ownerUserId] = waiting.keys.toSet();
      final seenMessages = {
        for (final entry in saved)
          if (entry.notification.messageId != null)
            entry.notification.messageId,
      };
      return pruneNotificationHistory([
        ...saved,
        // A background copy of a push already in the list (tapped, or seen
        // while open) is dropped.
        for (final entry in waiting.values)
          if (seenMessages.add(entry.notification.messageId) ||
              entry.notification.messageId == null)
            entry,
      ], now: _now);
    });
  }

  /// A broken inbox must not hide the saved list, so it reads as empty.
  Future<Map<String, NotificationHistoryEntry>> _readInbox(
      String owner) async {
    final inbox = _inbox;
    if (inbox == null) return const {};
    try {
      return await inbox.entriesFor(owner);
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> save(
      String ownerUserId, List<NotificationHistoryEntry> entries) async {
    final generation = _deletionGeneration;
    _requireOwner(ownerUserId, generation);
    final value = jsonEncode({
      'version': 1,
      'items': [
        for (final entry in pruneNotificationHistory(entries, now: _now))
          entry.toJson(),
      ],
    });
    final preferences = await _activePreferences;
    await _serialize(ownerUserId, () async {
      _requireOwner(ownerUserId, generation);
      if (!await preferences.setString(_key(ownerUserId), value)) {
        throw StateError('Notification history could not be saved');
      }
      final absorbed = _loadedInboxKeys.remove(ownerUserId);
      if (absorbed != null) {
        try {
          await _inbox?.removeKeys(absorbed);
        } catch (_) {
          // Left in place, the copies load again and are dropped as
          // duplicates by their message id.
        }
      }
    });
  }

  /// Called only after account DELETE succeeds, with the owner captured before
  /// the request; the session may already be signed out by then.
  @override
  Future<void> clearForDeletedAccount(String capturedOwnerUserId) async {
    if (capturedOwnerUserId.trim().isEmpty) {
      throw ArgumentError.value(capturedOwnerUserId, 'capturedOwnerUserId');
    }
    _deletionGeneration++;
    final preferences = await _activePreferences;
    await _serialize(capturedOwnerUserId, () async {
      _loadedInboxKeys.remove(capturedOwnerUserId);
      if (!await preferences.remove(_key(capturedOwnerUserId))) {
        throw StateError('Deleted account notifications could not be cleared');
      }
      await _inbox?.clearOwner(capturedOwnerUserId);
    });
  }
}
