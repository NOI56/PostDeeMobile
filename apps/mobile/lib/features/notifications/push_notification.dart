import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/auth/auth_session.dart';
import 'notification_history_store.dart';

/// The `type` the API puts in a push's data when the PostDee team has replied
/// in the member's support chat (see `supportReplyNotifier.ts`).
const supportReplyPushType = 'support_reply';

/// The `type` the API puts in a push's data when an account set's connected
/// accounts are about to be removed, or were removed, because the set was no
/// longer used (see `postProxyGroupCleanupNotifier.ts`).
const socialAccountSetCleanupPushType = 'social_account_set_cleanup';

/// The `type` the API puts in a push's data when one of the member's
/// connected channels lost its connection because the platform refused its
/// sign-in, so it must be connected again before it can post
/// (2026-12-15, see `socialConnectionDisconnectedNotifier.ts`).
const socialConnectionDisconnectedPushType = 'social_connection_disconnected';

/// The `type` the API puts in a push's data when one of the member's social
/// accounts was connected to another PostDee account, so it left this one
/// and its scheduled posts were cancelled (see
/// `socialConnectionMovedNotifier.ts`). The message says to connect it again
/// when the member did not do it, so a tap opens Connect channels.
const socialConnectionMovedPushType = 'social_connection_moved';

/// The `type` the API puts in a push's data when a capacity check reaches its
/// watch or problem level. Sent to administrators only (see
/// `supportTeamNotifier.ts`).
const teamCapacityAlertPushType = 'team_capacity_alert';

/// The `type` the API puts in a push's data when a reminder post is due:
/// the member posts it by hand to their Instagram personal account or
/// Facebook profile or group (reminder channels, 2026-12-16, see
/// `reminderNotifier.ts`). Its data also carries `postId` and `platforms`.
const postReminderPushType = 'post_reminder';

/// The `type` the API puts in a push's data when the first comment of an
/// automatic channel's post did not go up (first comment checks,
/// 2026-12-18). Its data also carries `postId` and `platform`; a tap opens
/// the post's details, where the member can copy the comment.
const firstCommentNotPostedPushType = 'first_comment_not_posted';

/// Like [firstCommentNotPostedPushType], when the first comment was not
/// found under the post by the time the server stopped checking.
const firstCommentUnconfirmedPushType = 'first_comment_unconfirmed';

/// A push notification the app has received (from FCM) and now shows in the
/// in-app notifications list.
@immutable
class PostDeeNotification {
  const PostDeeNotification({
    required this.title,
    required this.body,
    required this.receivedAt,
    this.postId,
    this.type,
    this.messageId,
  });

  final String title;
  final String body;
  final DateTime receivedAt;
  final String? postId;

  /// The push's data `type`, such as `publish_result` or `support_reply`.
  final String? type;

  /// The push service's id for the message. The same push can reach the app
  /// twice (kept in the background, then tapped), and this keeps one entry.
  /// Saved by builds from 2026-12-03; earlier entries have none.
  final String? messageId;

  /// A tap on this notification opens the support chat.
  bool get opensSupportChat => type == supportReplyPushType;

  /// A tap on this notification opens the Connect channels screen.
  bool get opensConnectChannels =>
      type == socialAccountSetCleanupPushType ||
      type == socialConnectionDisconnectedPushType ||
      type == socialConnectionMovedPushType;

  /// A tap on this notification opens the admin console in the browser.
  bool get opensAdminConsole => type == teamCapacityAlertPushType;

  /// A tap on this notification opens the screen where the member finishes
  /// the reminder post, not the post's details.
  bool get opensReminder =>
      type == postReminderPushType && (postId?.trim().isNotEmpty ?? false);

  /// A first comment result of a post: a tap opens the post's details, like
  /// a post result.
  bool get isFirstCommentResult =>
      type == firstCommentNotPostedPushType ||
      type == firstCommentUnconfirmedPushType;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PostDeeNotification &&
          title == other.title &&
          body == other.body &&
          postId == other.postId &&
          type == other.type &&
          messageId == other.messageId &&
          receivedAt == other.receivedAt;

  @override
  int get hashCode =>
      Object.hash(title, body, receivedAt, postId, type, messageId);
}

/// Received notifications, newest first. The notifications screen listens to
/// this; the push messaging gateway feeds it. Kept in memory unless
/// [attachHistory] is called (the running app does, at start-up): then each
/// signed-in account's list is also kept on this phone, so it survives a
/// restart (see [NotificationHistoryStore]).
class PostDeeNotificationCenter extends ChangeNotifier {
  PostDeeNotificationCenter();

  /// Shared instance used by the running app. Tests should inject their own.
  static final PostDeeNotificationCenter instance = PostDeeNotificationCenter();

  final List<PostDeeNotification> _items = <PostDeeNotification>[];
  final Set<PostDeeNotification> _readItems = <PostDeeNotification>{};

  // Notifications received after this moment count as unread. markAllRead()
  // advances the cursor instead of mutating the immutable items.
  DateTime _lastReadAt = DateTime.fromMillisecondsSinceEpoch(0);

  NotificationHistoryStore? _history;
  PostDeeAuthSessionStore? _historySessions;
  // Bumped on every reload, so a late load for an earlier account never lands.
  int _historyGeneration = 0;
  String? _historyOwner;
  bool _historyLoaded = false;

  List<PostDeeNotification> get items => List.unmodifiable(_items);

  bool get isEmpty => _items.isEmpty;

  bool isUnread(PostDeeNotification notification) =>
      notification.receivedAt.isAfter(_lastReadAt) &&
      !_readItems.contains(notification);

  bool get hasUnread => _items.any(isUnread);

  /// Keeps the signed-in account's notifications in [store] and loads them
  /// now and whenever the signed-in account changes.
  void attachHistory(NotificationHistoryStore store,
      {PostDeeAuthSessionStore? sessionStore}) {
    detachHistory();
    _history = store;
    _historySessions = sessionStore ?? PostDeeAuthSessionStore.instance;
    _historySessions!.addListener(_handleHistorySessionChanged);
    _reloadHistory();
  }

  /// Back to a list kept in memory only; what is already shown stays.
  void detachHistory() {
    _historySessions?.removeListener(_handleHistorySessionChanged);
    _history = null;
    _historySessions = null;
    _historyGeneration += 1;
    _historyOwner = null;
    _historyLoaded = false;
  }

  void markRead(PostDeeNotification notification) {
    // A stale tap from a previous account must not affect the new history.
    if (!_items.contains(notification) || !isUnread(notification)) return;
    _readItems.add(notification);
    notifyListeners();
    _saveHistory();
  }

  void markAllRead() {
    if (!hasUnread) {
      return;
    }

    _lastReadAt = DateTime.now();
    _readItems.addAll(_items);
    notifyListeners();
    _saveHistory();
  }

  void add(PostDeeNotification notification) {
    if (_hasMessage(notification.messageId)) return;
    _items.insert(0, notification);
    if (_history != null) _trimToLimit();
    notifyListeners();
    _saveHistory();
  }

  /// A push the member opened from the phone's notification shade: in the
  /// list and already read, like a tap on it in the list (outside review
  /// 2026-12-10). The copy saved while the app was in the background is the
  /// same message and becomes read too.
  void addOpened(PostDeeNotification notification) {
    final messageId = notification.messageId;
    final shown = messageId == null
        ? null
        : _items.where((item) => item.messageId == messageId).firstOrNull;
    if (shown != null) {
      if (!isUnread(shown)) return;
      _readItems.add(shown);
    } else {
      _items.insert(0, notification);
      _readItems.add(notification);
      if (_history != null) _trimToLimit();
    }
    notifyListeners();
    _saveHistory();
  }

  /// Forgets the list shown now. Called when the signed-in account changes;
  /// with history attached, the now signed-in account's saved list follows.
  void clear() {
    final hadItems = _items.isNotEmpty;
    _items.clear();
    _readItems.clear();
    _lastReadAt = DateTime.fromMillisecondsSinceEpoch(0);
    _reloadHistory();
    if (hadItems) notifyListeners();
  }

  /// Loads the saved list again, which also brings in notifications that
  /// arrived while the app was in the background. Called when the app comes
  /// back to the foreground.
  void reloadSavedHistory() {
    if (_history == null || _signedInOwner == null) return;
    _reloadHistory();
  }

  bool _hasMessage(String? messageId) =>
      messageId != null &&
      _items.any((shown) => shown.messageId == messageId);

  String? get _signedInOwner {
    final session = _historySessions?.session;
    return session != null && session.isSignedIn ? session.stableUserId : null;
  }

  void _handleHistorySessionChanged() {
    if (_signedInOwner != _historyOwner) clear();
  }

  void _trimToLimit() {
    if (_items.length <= notificationHistoryMaxItems) return;
    _items.removeRange(notificationHistoryMaxItems, _items.length);
    _readItems.retainAll(_items);
  }

  void _reloadHistory() {
    final store = _history;
    if (store == null) return;
    final generation = ++_historyGeneration;
    final owner = _signedInOwner;
    _historyOwner = owner;
    _historyLoaded = false;
    if (owner != null) unawaited(_loadHistory(store, owner, generation));
  }

  bool _isCurrentHistory(String owner, int generation) =>
      generation == _historyGeneration &&
      _historyOwner == owner &&
      _signedInOwner == owner;

  Future<void> _loadHistory(
      NotificationHistoryStore store, String owner, int generation) async {
    final List<NotificationHistoryEntry> saved;
    try {
      saved = await store.load(owner);
    } catch (_) {
      // Leave the saved copy alone rather than overwrite it with a partial
      // list; this session's notifications stay in memory only.
      return;
    }
    if (!_isCurrentHistory(owner, generation)) return;
    _historyLoaded = true;
    // Notifications that arrived during the load stay, without duplicates.
    final shown = _items.toSet();
    for (final entry in saved) {
      final notification = entry.notification;
      // A push tapped while its background copy was loading keeps one entry.
      if (_hasMessage(notification.messageId) && !shown.contains(notification)) {
        continue;
      }
      if (shown.add(notification)) _items.add(notification);
      if (entry.read) _readItems.add(notification);
    }
    mergeSort(_items, compare: (a, b) => b.receivedAt.compareTo(a.receivedAt));
    _trimToLimit();
    notifyListeners();
    _saveHistory();
  }

  void _saveHistory() {
    final store = _history;
    final owner = _historyOwner;
    if (store == null ||
        owner == null ||
        !_historyLoaded ||
        _signedInOwner != owner) {
      return;
    }
    final entries = [
      for (final notification in _items)
        NotificationHistoryEntry(notification, read: !isUnread(notification)),
    ];
    unawaited(store
        .save(owner, entries)
        .then<void>((_) {}, onError: (Object _, StackTrace __) {}));
  }
}
