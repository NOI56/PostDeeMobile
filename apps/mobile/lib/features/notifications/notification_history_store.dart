import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_session.dart';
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
        // Kept as written so a local or UTC time reads back as the same value.
        'receivedAt': notification.receivedAt.toIso8601String(),
        if (notification.postId != null) 'postId': notification.postId,
        if (notification.type != null) 'type': notification.type,
        'read': read,
      };

  static NotificationHistoryEntry? tryParse(Object? json) {
    if (json is! Map) return null;
    final title = json['title'];
    final body = json['body'];
    final receivedAt = json['receivedAt'];
    final postId = json['postId'];
    final type = json['type'];
    if (title is! String || body is! String || receivedAt is! String) {
      return null;
    }
    if ((postId != null && postId is! String) ||
        (type != null && type is! String)) {
      return null;
    }
    final time = DateTime.tryParse(receivedAt);
    if (time == null) return null;
    return NotificationHistoryEntry(
      PostDeeNotification(
        title: title,
        body: body,
        receivedAt: time,
        postId: postId as String?,
        type: type as String?,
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
/// signed-in account's copy.
class SharedPreferencesNotificationHistoryStore
    implements NotificationHistoryStore {
  const SharedPreferencesNotificationHistoryStore({
    SharedPreferences? preferences,
    PostDeeAuthSessionStore? sessionStore,
    DateTime Function()? clock,
  })  : _preferences = preferences,
        _sessionStore = sessionStore,
        _clock = clock;

  final SharedPreferences? _preferences;
  final PostDeeAuthSessionStore? _sessionStore;
  final DateTime Function()? _clock;
  static int _deletionGeneration = 0;
  static final Map<String, Future<void>> _ownerTails = {};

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
      return pruneNotificationHistory(
          _decode(preferences.getString(_key(ownerUserId))),
          now: _now);
    });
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
      if (!await preferences.remove(_key(capturedOwnerUserId))) {
        throw StateError('Deleted account notifications could not be cleared');
      }
    });
  }
}
