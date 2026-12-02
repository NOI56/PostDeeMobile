import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_session.dart';
import 'notification_history_store.dart';
import 'push_notification.dart';

/// Key-value storage that the push background isolate and the running app
/// both reach.
abstract interface class NotificationInboxStorage {
  Future<Set<String>> keys();
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

/// Uncached storage: a write made by the background isolate is visible to the
/// app at once, and the app's own cached preferences are never reloaded.
class SharedPreferencesAsyncInboxStorage implements NotificationInboxStorage {
  const SharedPreferencesAsyncInboxStorage();

  SharedPreferencesAsync get _preferences => SharedPreferencesAsync();

  @override
  Future<Set<String>> keys() => _preferences.getKeys();

  @override
  Future<String?> read(String key) => _preferences.getString(key);

  @override
  Future<void> write(String key, String value) =>
      _preferences.setString(key, value);

  @override
  Future<void> remove(String key) => _preferences.remove(key);
}

/// Notifications that arrived while PostDee was in the background or closed.
///
/// The push background handler runs in its own isolate and cannot touch the
/// app's list, so it writes each notification under its own key here; the
/// app moves them into the signed-in account's saved list the next time it
/// loads that list (start-up, sign-in, or coming back to the foreground).
/// One key per notification means the two isolates never rewrite the same
/// value. The handler stores a notification only when its `userId` matches
/// the account this phone is signed in to, which the app records here.
class BackgroundNotificationInbox {
  const BackgroundNotificationInbox(
      {this.storage = const SharedPreferencesAsyncInboxStorage()});

  /// The inbox the running app uses. Left null in widget tests and on the
  /// website, where nothing arrives in the background.
  static BackgroundNotificationInbox? enabled;

  final NotificationInboxStorage storage;

  static const signedInOwnerKey = 'postdee.notification_inbox.v1.owner';
  static const _entryPrefix = 'postdee.notification_inbox.v1/';

  // `/` is percent-encoded inside each part, so one owner's prefix never
  // matches another owner's keys.
  static String _ownerPrefix(String owner) =>
      '$_entryPrefix${Uri.encodeComponent(owner)}/';

  /// The account this phone is signed in to, as the app last recorded it.
  Future<String?> signedInOwner() async {
    final owner = (await storage.read(signedInOwnerKey))?.trim();
    return owner == null || owner.isEmpty ? null : owner;
  }

  /// Records the signed-in account, or forgets it with null (sign-out).
  Future<void> rememberSignedInOwner(String? owner) {
    final normalized = owner?.trim();
    return normalized == null || normalized.isEmpty
        ? storage.remove(signedInOwnerKey)
        : storage.write(signedInOwnerKey, normalized);
  }

  /// Keeps the recorded account in step with [sessions] until the returned
  /// callback is called. A start-up before the session is restored leaves
  /// the record alone; only a real sign-out clears it.
  VoidCallback trackSignedInOwner(PostDeeAuthSessionStore sessions) {
    String? last;
    var writes = Future<void>.value();
    void sync() {
      final session = sessions.session;
      final owner = session.isSignedIn ? session.stableUserId : null;
      if (owner == last) return;
      last = owner;
      // Writes run in order, so a quick sign-out and sign-in end on the
      // newer account.
      writes = writes
          .then((_) => rememberSignedInOwner(owner))
          .catchError((Object _) {});
    }

    sessions.addListener(sync);
    sync();
    return () => sessions.removeListener(sync);
  }

  /// Stores [notification] for [recipientUserId] if that is the signed-in
  /// account. Returns whether it was stored.
  Future<bool> record(PostDeeNotification notification,
      {required String? recipientUserId}) async {
    final recipient = recipientUserId?.trim();
    if (recipient == null || recipient.isEmpty) return false;
    final owner = await signedInOwner();
    if (owner == null || owner != recipient) return false;
    final messageId = notification.messageId?.trim();
    final name = messageId != null && messageId.isNotEmpty
        ? 'id-$messageId'
        : 'at-${notification.receivedAt.microsecondsSinceEpoch}';
    await storage.write(
        '${_ownerPrefix(owner)}${Uri.encodeComponent(name)}',
        jsonEncode({
          'version': 1,
          'owner': owner,
          'entry': NotificationHistoryEntry(notification).toJson(),
        }));
    await _keepNewest(owner);
    return true;
  }

  /// [owner]'s waiting notifications by storage key. Unreadable values are
  /// removed so they do not pile up.
  Future<Map<String, NotificationHistoryEntry>> entriesFor(String owner) async {
    final prefix = _ownerPrefix(owner);
    final entries = <String, NotificationHistoryEntry>{};
    for (final key in await storage.keys()) {
      if (!key.startsWith(prefix)) continue;
      final entry = _decode(await storage.read(key), owner);
      if (entry == null) {
        await storage.remove(key);
      } else {
        entries[key] = entry;
      }
    }
    return entries;
  }

  Future<void> removeKeys(Iterable<String> keys) async {
    for (final key in keys) {
      await storage.remove(key);
    }
  }

  /// Removes everything kept for a deleted account.
  Future<void> clearOwner(String owner) async {
    final prefix = _ownerPrefix(owner);
    for (final key in await storage.keys()) {
      if (key.startsWith(prefix)) await storage.remove(key);
    }
    if (await signedInOwner() == owner.trim()) {
      await storage.remove(signedInOwnerKey);
    }
  }

  /// A phone that stays closed for weeks keeps only what the list can show.
  Future<void> _keepNewest(String owner) async {
    final entries = (await entriesFor(owner)).entries.toList();
    if (entries.length <= notificationHistoryMaxItems) return;
    entries.sort((a, b) => b.value.notification.receivedAt
        .compareTo(a.value.notification.receivedAt));
    await removeKeys(
        entries.skip(notificationHistoryMaxItems).map((entry) => entry.key));
  }

  static NotificationHistoryEntry? _decode(String? value, String owner) {
    if (value == null) return null;
    try {
      final json = jsonDecode(value);
      if (json is! Map || json['version'] != 1 || json['owner'] != owner) {
        return null;
      }
      return NotificationHistoryEntry.tryParse(json['entry']);
    } on FormatException {
      return null;
    }
  }
}
