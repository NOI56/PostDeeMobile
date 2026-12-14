import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';

import 'support/line_break_expectations.dart';

void main() {
  testWidgets('opening one notification marks only that item as read',
      (tester) async {
    final read = PostDeeNotification(
        title: 'First result',
        body: 'Open this',
        receivedAt: DateTime.now(),
        postId: 'first');
    final unread = PostDeeNotification(
        title: 'Second result',
        body: 'Keep this unread',
        receivedAt: DateTime.now(),
        postId: 'second');
    final center = PostDeeNotificationCenter()
      ..add(read)
      ..add(unread);
    await tester.pumpWidget(MaterialApp(
        home: NotificationsScreen(center: center, onOpenPost: (_) {})));
    await tester.tap(find.text('First result'));
    await tester.pump();
    expect(center.isUnread(read), isFalse);
    expect(center.isUnread(unread), isTrue);
    expect(center.hasUnread, isTrue);
  });

  testWidgets('empty notification history offers the actual post history',
      (tester) async {
    var opened = false;
    await tester.pumpWidget(MaterialApp(
        home: NotificationsScreen(
            center: PostDeeNotificationCenter(),
            onOpenPost: (_) {},
            onOpenAllPosts: () => opened = true)));
    await tester.tap(find.byKey(const ValueKey('notifications-open-posts')));
    expect(opened, isTrue);
  });

  testWidgets('notification tap opens its post', (tester) async {
    String? openedPost;
    final center = PostDeeNotificationCenter()
      ..add(PostDeeNotification(
          title: 'Done',
          body: 'Tap',
          receivedAt: DateTime.now(),
          postId: 'post-1'));
    await tester.pumpWidget(MaterialApp(
        home: NotificationsScreen(
      center: center,
      onOpenPost: (id) => openedPost = id,
    )));
    await tester.tap(find.text('Done'));
    expect(openedPost, 'post-1');
  });

  testWidgets('a team reply opens the support chat and is marked read',
      (tester) async {
    final reply = PostDeeNotification(
        title: 'The PostDee team replied',
        body: 'Tap to read the reply in your support chat.',
        receivedAt: DateTime.now(),
        type: supportReplyPushType);
    final plain = PostDeeNotification(
        title: 'Plain notice', body: 'Nothing to open', receivedAt: DateTime.now());
    final center = PostDeeNotificationCenter()
      ..add(plain)
      ..add(reply);
    var chatOpens = 0;
    final openedPosts = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: NotificationsScreen(
      center: center,
      onOpenPost: openedPosts.add,
      onOpenSupportChat: () => chatOpens += 1,
    )));

    await tester.tap(find.text('ทีมงาน PostDee ตอบกลับแล้ว'));
    await tester.pump();
    expect(chatOpens, 1);
    expect(openedPosts, isEmpty);
    expect(center.isUnread(reply), isFalse);
    expect(center.isUnread(plain), isTrue);

    // A notice with neither a post nor a chat stays a plain row.
    await tester.tap(find.text('Plain notice'));
    await tester.pump();
    expect(chatOpens, 1);
    expect(center.isUnread(plain), isTrue);
  });

  testWidgets('an account-set cleanup notice opens Connect channels',
      (tester) async {
    final notice = PostDeeNotification(
        title: 'ช่องทางใน บัญชี 2 จะถูกยกเลิกการเชื่อมต่อ',
        body: 'ต่ออายุแพ็กเกจเพื่อเก็บไว้',
        receivedAt: DateTime.now(),
        type: socialAccountSetCleanupPushType);
    final center = PostDeeNotificationCenter()..add(notice);
    var connectionOpens = 0;
    var chatOpens = 0;
    await tester.pumpWidget(MaterialApp(
        home: NotificationsScreen(
      center: center,
      onOpenPost: (_) {},
      onOpenSupportChat: () => chatOpens += 1,
      onOpenConnectChannels: () => connectionOpens += 1,
    )));

    await tester.tap(find.text('ช่องทางใน บัญชี 2 จะถูกยกเลิกการเชื่อมต่อ'));
    await tester.pump();
    expect(connectionOpens, 1);
    expect(chatOpens, 0);
    expect(center.isUnread(notice), isFalse);
  });

  testWidgets('a channel-disconnected notice opens Connect channels',
      (tester) async {
    final notice = PostDeeNotification(
        title: 'Instagram หลุดการเชื่อมต่อ',
        body: 'บัญชี Instagram หลุดการเชื่อมต่อ '
            'กดเพื่อเชื่อมต่อใหม่ให้โพสต์ที่ตั้งเวลาไว้ส่งออกตามเวลา',
        receivedAt: DateTime.now(),
        type: socialConnectionDisconnectedPushType);
    final center = PostDeeNotificationCenter()..add(notice);
    var connectionOpens = 0;
    var chatOpens = 0;
    await tester.pumpWidget(MaterialApp(
        home: NotificationsScreen(
      center: center,
      onOpenPost: (_) {},
      onOpenSupportChat: () => chatOpens += 1,
      onOpenConnectChannels: () => connectionOpens += 1,
    )));

    await tester.tap(find.text('Instagram หลุดการเชื่อมต่อ'));
    await tester.pump();
    expect(connectionOpens, 1);
    expect(chatOpens, 0);
    expect(center.isUnread(notice), isFalse);
  });

  testWidgets('a capacity alert opens the admin console', (tester) async {
    final alert = PostDeeNotification(
        title: 'Starter sales near the limit',
        body: '45 of 50 sold',
        receivedAt: DateTime.now(),
        type: teamCapacityAlertPushType);
    final center = PostDeeNotificationCenter()..add(alert);
    var adminOpens = 0;
    var connectionOpens = 0;
    var chatOpens = 0;
    await tester.pumpWidget(MaterialApp(
        home: NotificationsScreen(
      center: center,
      onOpenPost: (_) {},
      onOpenSupportChat: () => chatOpens += 1,
      onOpenConnectChannels: () => connectionOpens += 1,
      onOpenAdminConsole: () => adminOpens += 1,
    )));

    await tester.tap(find.text('Starter sales near the limit'));
    await tester.pump();
    expect(adminOpens, 1);
    expect(connectionOpens, 0);
    expect(chatOpens, 0);
    expect(center.isUnread(alert), isFalse);
  });

  testWidgets('a capacity alert is not tappable without an admin console to open',
      (tester) async {
    final center = PostDeeNotificationCenter()
      ..add(PostDeeNotification(
          title: 'Starter sales near the limit',
          body: '45 of 50 sold',
          receivedAt: DateTime.now(),
          type: teamCapacityAlertPushType));
    await tester.pumpWidget(MaterialApp(
        home: NotificationsScreen(center: center, onOpenPost: (_) {})));
    final tile = find.ancestor(
        of: find.text('Starter sales near the limit'),
        matching: find.byType(InkWell));
    expect(tester.widget<InkWell>(tile.first).onTap, isNull);
  });

  testWidgets('a team reply is not tappable without a chat to open',
      (tester) async {
    final center = PostDeeNotificationCenter()
      ..add(PostDeeNotification(
          title: 'The PostDee team replied',
          body: 'Tap to read the reply in your support chat.',
          receivedAt: DateTime.now(),
          type: supportReplyPushType));
    await tester.pumpWidget(MaterialApp(
        home: NotificationsScreen(center: center, onOpenPost: (_) {})));
    final tile = find.ancestor(
        of: find.text('ทีมงาน PostDee ตอบกลับแล้ว'),
        matching: find.byType(InkWell));
    expect(tester.widget<InkWell>(tile.first).onTap, isNull);
  });

  testWidgets('shows an empty state instead of sample notifications by default',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(center: PostDeeNotificationCenter()),
      ),
    );

    expect(findDisplayText('แสดงแจ้งเตือนที่เครื่องนี้ได้รับในช่วง 30 วันล่าสุด'),
        findsOneWidget);
    expect(
      find.text('ผลการส่งโพสต์ที่เครื่องนี้ได้รับจะแสดงที่นี่'),
      findsOneWidget,
    );
    expect(find.textContaining('คลิปมาแรง'), findsNothing);
    expect(find.textContaining('คิวตั้งเวลา'), findsNothing);
    // Owner decision 2026-12-01: the empty state is text only.
    expect(find.text('ไม่มีการแจ้งเตือน'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_off_outlined), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    expect(find.byIcon(Icons.trending_up), findsNothing);
    expect(find.byIcon(Icons.schedule), findsNothing);
  });

  testWidgets('shows notifications received from the center', (tester) async {
    final center = PostDeeNotificationCenter()
      ..add(PostDeeNotification(
        title: 'โพสต์เผยแพร่แล้ว',
        body: 'ลงครบทุกแพลตฟอร์ม',
        receivedAt: DateTime.now(),
      ));

    await tester.pumpWidget(
      MaterialApp(home: NotificationsScreen(center: center)),
    );

    expect(find.text('โพสต์เผยแพร่แล้ว'), findsOneWidget);
    expect(find.text('ลงครบทุกแพลตฟอร์ม'), findsOneWidget);
    expect(findDisplayText('แสดงแจ้งเตือนที่เครื่องนี้ได้รับในช่วง 30 วันล่าสุด'),
        findsOneWidget);
    expect(find.byIcon(Icons.notifications_off_outlined), findsNothing);
  });

  testWidgets('updates live when a new notification arrives', (tester) async {
    final center = PostDeeNotificationCenter();

    await tester.pumpWidget(
      MaterialApp(home: NotificationsScreen(center: center)),
    );

    expect(find.text('ไม่มีการแจ้งเตือน'), findsOneWidget);

    center.add(PostDeeNotification(
      title: 'คลิปมาแรง',
      body: 'ยอดวิวกำลังพุ่ง',
      receivedAt: DateTime.now(),
    ));
    await tester.pump();

    expect(find.text('คลิปมาแรง'), findsOneWidget);
    expect(find.text('ไม่มีการแจ้งเตือน'), findsNothing);
  });

  group('rows read as sent, needs a look, failed or news (C6)', () {
    PostDeeNotification push(String title,
            {String body = 'Tap for details.', String? type}) =>
        PostDeeNotification(
            title: title,
            body: body,
            receivedAt: DateTime.now(),
            postId: type == null ? 'post-1' : null,
            type: type ?? 'publish_result');

    test('post results follow their title in any language', () {
      expect(notificationToneFor(push('ส่งคลิปสำเร็จ')),
          NotificationTone.success);
      expect(notificationToneFor(push('Video delivered')),
          NotificationTone.success);
      expect(notificationToneFor(push('Đã gửi video')),
          NotificationTone.success);
      expect(notificationToneFor(push('ส่งคลิปสำเร็จบางช่องทาง')),
          NotificationTone.attention);
      expect(notificationToneFor(push('ยังยืนยันผลโพสต์ไม่ได้')),
          NotificationTone.attention);
      expect(notificationToneFor(push('Video delivery failed')),
          NotificationTone.failure);
      expect(notificationToneFor(push('動画の配信に失敗しました')),
          NotificationTone.failure);
      expect(notificationToneFor(push('Something new')),
          NotificationTone.info);
    });

    test('other kinds follow their type', () {
      expect(
          notificationToneFor(
              push('The PostDee team replied', type: supportReplyPushType)),
          NotificationTone.info);
      expect(
          notificationToneFor(push('Accounts will be removed',
              type: socialAccountSetCleanupPushType)),
          NotificationTone.attention);
      expect(
          notificationToneFor(push('Instagram disconnected',
              type: socialConnectionDisconnectedPushType)),
          NotificationTone.attention);
    });

    testWidgets('each row shows its own icon, without a tinted tile',
        (tester) async {
      final center = PostDeeNotificationCenter()
        ..add(push('ส่งคลิปไม่สำเร็จ'))
        ..add(push('ส่งคลิปสำเร็จ'));
      await tester.pumpWidget(MaterialApp(
          home: NotificationsScreen(center: center, onOpenPost: (_) {})));
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none), findsNothing);
      // The 30-day hint is text only.
      expect(find.byIcon(Icons.phone_android_rounded), findsNothing);
    });
  });
}
