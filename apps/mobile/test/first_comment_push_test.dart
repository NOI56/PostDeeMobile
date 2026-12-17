import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/notifications/firebase_push_messaging_gateway.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';

// First comment checks (2026-12-18): the API pushes
// `first_comment_not_posted` or `first_comment_unconfirmed`, with the post id
// and platform in its data, when an automatic channel's first comment did
// not go up or was not found. Each opens the post's details, where the
// member can copy the comment, like a post result does.

class _Client implements FirebaseMessagingClient {
  // In-memory streams of a fake that lives for one test.
  // ignore: close_sinks
  final foreground = StreamController<PushNotificationMessage>.broadcast();
  // ignore: close_sinks
  final opened = StreamController<PushNotificationMessage>.broadcast();

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<String?> getToken() async => 'device-token';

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

const _types = [firstCommentNotPostedPushType, firstCommentUnconfirmedPushType];

PushNotificationMessage _push(String type,
        {String userId = 'owner', String? postId = 'post-1'}) =>
    PushNotificationMessage(
      title: 'First comment not posted on TikTok',
      body: 'Tap to open the post and copy it to paste it yourself.',
      postId: postId,
      userId: userId,
      type: type,
      messageId: 'message-$type-$userId',
    );

void main() {
  test('the push types match the API', () {
    expect(firstCommentNotPostedPushType, 'first_comment_not_posted');
    expect(firstCommentUnconfirmedPushType, 'first_comment_unconfirmed');
  });

  group('gateway', () {
    late _Client client;
    late PostDeeNotificationCenter center;
    late List<String> openedPosts;
    late List<String> openedReminders;
    late List<PushNotificationMessage> banners;
    late int otherOpens;

    Future<FirebasePushMessagingGateway> start() async {
      client = _Client();
      center = PostDeeNotificationCenter();
      openedPosts = [];
      openedReminders = [];
      banners = [];
      otherOpens = 0;
      final gateway = FirebasePushMessagingGateway(
        client: client,
        center: center,
        sessionStore: PostDeeAuthSessionStore(
            initialSession:
                const AuthSession(userId: 'owner', idToken: 'token')),
        onOpenPost: openedPosts.add,
        onOpenReminder: openedReminders.add,
        onOpenSupportChat: () => otherOpens += 1,
        onOpenConnectChannels: () => otherOpens += 1,
        onOpenAdminConsole: () => otherOpens += 1,
        onForegroundPostResult: banners.add,
        playSuccessSound: () {},
        playFailureSound: () {},
      );
      addTearDown(gateway.dispose);
      await gateway.start();
      return gateway;
    }

    for (final type in _types) {
      test('tapping $type opens the post\'s details', () async {
        await start();
        client.opened.add(_push(type));
        await Future<void>.delayed(Duration.zero);
        expect(openedPosts, ['post-1']);
        expect(openedReminders, isEmpty);
        expect(otherOpens, 0);
        final item = center.items.single;
        expect(item.type, type);
        expect(item.postId, 'post-1');
        expect(item.isFirstCommentResult, isTrue);
        expect(item.opensReminder, isFalse);
        expect(item.opensConnectChannels, isFalse);
        expect(item.opensSupportChat, isFalse);
        expect(center.isUnread(item), isFalse);
      });

      test('$type received while open lists it and drops a banner', () async {
        await start();
        client.foreground.add(_push(type));
        await Future<void>.delayed(Duration.zero);
        expect(openedPosts, isEmpty);
        expect(center.items.single.type, type);
        expect(center.isUnread(center.items.single), isTrue);
        expect(banners.single.postId, 'post-1');
        expect(banners.single.type, type);
        expect(banners.single.title, 'First comment not posted on TikTok');
      });

      test("another account's $type is ignored", () async {
        await start();
        client.opened.add(_push(type, userId: 'someone-else'));
        client.foreground.add(_push(type, userId: 'someone-else'));
        await Future<void>.delayed(Duration.zero);
        expect(openedPosts, isEmpty);
        expect(banners, isEmpty);
        expect(center.items, isEmpty);
      });
    }

    test('other types still do not count as a first comment result', () {
      for (final type in [
        null,
        'publish_result',
        postReminderPushType,
        supportReplyPushType,
        socialConnectionDisconnectedPushType,
      ]) {
        expect(
            PostDeeNotification(
                    title: 't',
                    body: 'b',
                    receivedAt: DateTime(2026, 12, 18),
                    postId: 'post-1',
                    type: type)
                .isFirstCommentResult,
            isFalse,
            reason: '$type');
      }
    });
  });

  group('notifications list', () {
    for (final type in _types) {
      testWidgets('$type opens its post and is marked read', (tester) async {
        final notice = PostDeeNotification(
            title: 'Check your first comment on Instagram',
            body: 'Tap to open the post.',
            receivedAt: DateTime.now(),
            postId: 'post-7',
            type: type);
        final center = PostDeeNotificationCenter()..add(notice);
        final openedPosts = <String>[];
        final openedReminders = <String>[];
        var otherOpens = 0;
        await tester.pumpWidget(MaterialApp(
            home: NotificationsScreen(
          center: center,
          onOpenPost: openedPosts.add,
          onOpenReminder: openedReminders.add,
          onOpenSupportChat: () => otherOpens += 1,
          onOpenConnectChannels: () => otherOpens += 1,
        )));
        await tester.tap(find.text('Check your first comment on Instagram'));
        await tester.pump();
        expect(openedPosts, ['post-7']);
        expect(openedReminders, isEmpty);
        expect(otherOpens, 0);
        expect(center.isUnread(notice), isFalse);
      });
    }

    test('not posted reads as a failure, not found as needing a look', () {
      PostDeeNotification push(String type) => PostDeeNotification(
          title: 'Anything',
          body: 'b',
          receivedAt: DateTime(2026, 12, 18),
          postId: 'p',
          type: type);
      expect(notificationToneFor(push(firstCommentNotPostedPushType)),
          NotificationTone.failure);
      expect(notificationToneFor(push(firstCommentUnconfirmedPushType)),
          NotificationTone.attention);
    });
  });
}
