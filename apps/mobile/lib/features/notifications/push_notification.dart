import 'package:flutter/foundation.dart';

/// The `type` the API puts in a push's data when the PostDee team has replied
/// in the member's support chat (see `supportReplyNotifier.ts`).
const supportReplyPushType = 'support_reply';

/// The `type` the API puts in a push's data when an account set's connected
/// accounts are about to be removed, or were removed, because the set was no
/// longer used (see `postProxyGroupCleanupNotifier.ts`).
const socialAccountSetCleanupPushType = 'social_account_set_cleanup';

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
  });

  final String title;
  final String body;
  final DateTime receivedAt;
  final String? postId;

  /// The push's data `type`, such as `publish_result` or `support_reply`.
  final String? type;

  /// A tap on this notification opens the support chat.
  bool get opensSupportChat => type == supportReplyPushType;

  /// A tap on this notification opens the Connect channels screen.
  bool get opensConnectChannels => type == socialAccountSetCleanupPushType;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PostDeeNotification &&
          title == other.title &&
          body == other.body &&
          postId == other.postId &&
          type == other.type &&
          receivedAt == other.receivedAt;

  @override
  int get hashCode => Object.hash(title, body, receivedAt, postId, type);
}

/// In-memory store of received notifications, newest first. The notifications
/// screen listens to this; the push messaging gateway feeds it. Kept in memory
/// only for now — there is no notification history endpoint yet.
class PostDeeNotificationCenter extends ChangeNotifier {
  PostDeeNotificationCenter();

  /// Shared instance used by the running app. Tests should inject their own.
  static final PostDeeNotificationCenter instance = PostDeeNotificationCenter();

  final List<PostDeeNotification> _items = <PostDeeNotification>[];
  final Set<PostDeeNotification> _readItems = <PostDeeNotification>{};

  // Notifications received after this moment count as unread. markAllRead()
  // advances the cursor instead of mutating the immutable items.
  DateTime _lastReadAt = DateTime.fromMillisecondsSinceEpoch(0);

  List<PostDeeNotification> get items => List.unmodifiable(_items);

  bool get isEmpty => _items.isEmpty;

  bool isUnread(PostDeeNotification notification) =>
      notification.receivedAt.isAfter(_lastReadAt) &&
      !_readItems.contains(notification);

  bool get hasUnread => _items.any(isUnread);

  void markRead(PostDeeNotification notification) {
    // A stale tap from a previous account must not affect the new history.
    if (!_items.contains(notification) || !isUnread(notification)) return;
    _readItems.add(notification);
    notifyListeners();
  }

  void markAllRead() {
    if (!hasUnread) {
      return;
    }

    _lastReadAt = DateTime.now();
    _readItems.addAll(_items);
    notifyListeners();
  }

  void add(PostDeeNotification notification) {
    _items.insert(0, notification);
    notifyListeners();
  }

  void clear() {
    if (_items.isEmpty) {
      return;
    }

    _items.clear();
    _readItems.clear();
    _lastReadAt = DateTime.fromMillisecondsSinceEpoch(0);
    notifyListeners();
  }
}
