import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/notifications/notifications_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';

Widget _app(Widget screen, String code) => MaterialApp(
      locale: Locale(code),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: screen,
    );

void main() {
  test(
      'old and revised Filipino notices keep their identity when switching language',
      () {
    const name = 'ร้าน “A” {days} & B';
    for (final platform in ['TikTok', 'YouTube', 'Instagram', 'Facebook']) {
      final prefix =
          'Ang $platform account mo "$name" ay nakakonekta na sa ibang PostDee account. ';
      final revised = (
        title: 'Nailipat ang $platform account',
        body: '${prefix}Nakansela ang mga naka-iskedyul mong $platform post. '
            'Kung hindi ikaw ang gumawa nito, ikonekta itong muli sa pahinang “Ikonekta ang mga channel”.',
      );
      final legacy = (
        title: revised.title,
        body: '${prefix}Nakansela ang mga naka-schedule mong $platform post. '
            'Kung hindi ikaw ang gumawa nito, ikonekta itong muli sa pahina ng Ikonekta ang mga channel.',
      );
      for (final received in [legacy, revised]) {
        for (final code in ['th', 'en', 'vi', 'tl', 'fil']) {
          final localized =
              socialConnectionMovedCopy(received, languageCode: code);
          expect(localized, isNotNull, reason: '$platform -> $code');
          expect(localized!.body, contains(name));
          if (code == 'tl' || code == 'fil') expect(localized, revised);
          expect(socialConnectionMovedCopy(localized, languageCode: 'tl'),
              revised);
        }
        expect(
            socialConnectionMovedCopy(
                (title: received.title, body: '${received.body} Customer text'),
                languageCode: 'vi'),
            isNull);
      }
    }
  });

  testWidgets(
      'Vietnamese and Filipino switches localize known push pairs and retain read identity',
      (tester) async {
    final received = PostDeeNotification(
      title: 'Đã gửi video',
      body:
          'Video của bạn đã được gửi đến các kênh đã chọn. Nhấn để xem kết quả.',
      postId: 'owner-post',
      receivedAt: DateTime.now().subtract(const Duration(minutes: 5)),
    );
    final center = PostDeeNotificationCenter()..add(received);
    String? opened;
    final screen = NotificationsScreen(
        key: const ValueKey('same-notifications'),
        center: center,
        onOpenPost: (id) => opened = id);
    for (final (code, title, heading, time) in [
      ('vi', 'Đã gửi video', 'Thông báo', '5 phút trước'),
      (
        'tl',
        'Naipadala ang video',
        'Mga notification',
        '5 minuto ang nakalipas'
      ),
      ('en', 'Video delivered', 'Notifications', '5 minutes ago'),
      ('th', 'ส่งคลิปสำเร็จ', 'การแจ้งเตือน', '5 นาทีก่อน'),
    ]) {
      await tester.pumpWidget(_app(screen, code));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.text(heading), findsWidgets);
      expect(find.text(time), findsOneWidget);
      expect(center.items.single, same(received));
      expect(center.isUnread(received), isTrue);
      expect(opened, isNull);
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text('ส่งคลิปสำเร็จ'));
    await tester.pump();
    expect(opened, 'owner-post');
    expect(center.isUnread(received), isFalse);
    expect(received.title, 'Đã gửi video');
  });

  for (final code in ['vi', 'tl']) {
    testWidgets('$code preserves unknown or mismatched provider/user copy',
        (tester) async {
      final center = PostDeeNotificationCenter()
        ..add(PostDeeNotification(
            title: 'Đã gửi video',
            body: 'ข้อความของผู้ใช้',
            receivedAt: DateTime.now()));
      await tester.pumpWidget(_app(NotificationsScreen(center: center), code));
      await tester.pumpAndSettle();
      expect(find.text('Đã gửi video'), findsOneWidget);
      expect(find.text('ข้อความของผู้ใช้'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test(
      'moved-account notices round trip in four languages without translating the account name',
      () {
    final source = (
      title: 'TikTok account moved',
      body:
          'Your TikTok account "ร้าน A & B" was connected to another PostDee account. '
          "Your scheduled TikTok posts were cancelled. If this wasn't you, reconnect it on the Connect channels page.",
    );
    for (final code in ['vi', 'tl']) {
      final localized = socialConnectionMovedCopy(source, languageCode: code)!;
      expect(localized.body, contains('"ร้าน A & B"'));
      expect(localized.title, isNot(source.title));
      expect(socialConnectionMovedCopy(localized, languageCode: 'en'), source);
      expect(
          socialConnectionMovedCopy(
              (title: localized.title, body: '${localized.body} '),
              languageCode: 'en'),
          isNull);
    }
  });
}
