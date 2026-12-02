import 'dart:async';

import 'background_notification_inbox.dart';
import 'firebase_push_messaging_gateway.dart';
import 'push_notification.dart';

/// Keeps a push that arrived while PostDee was in the background or closed,
/// so the in-app list shows it later even if the member never taps it.
/// Never throws: the phone has already shown the notification, and a failure
/// here only means the list misses it, as before.
Future<bool> recordBackgroundPushNotification(
  PushNotificationMessage message, {
  BackgroundNotificationInbox inbox = const BackgroundNotificationInbox(),
  DateTime Function() now = DateTime.now,
  Duration timeout = const Duration(seconds: 5),
}) async {
  final title = message.title.trim();
  final body = message.body.trim();
  if (title.isEmpty && body.isEmpty) return false;
  try {
    return await inbox
        .record(
          PostDeeNotification(
            title: title,
            body: body,
            receivedAt: now(),
            postId: message.postId,
            type: message.type,
            messageId: message.messageId,
          ),
          recipientUserId: message.userId,
        )
        .timeout(timeout);
  } catch (_) {
    return false;
  }
}
