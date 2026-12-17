import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

import 'support/web_composer_fakes.dart';

// The website's create-post page has the same first comment and note to
// self as the phone (reminder channels, 2026-12-17): shown while a reminder
// channel is chosen and sent only to the reminder post.

SocialConnectionResult _reminder(ReminderAccountKind kind) =>
    SocialConnectionResult(
      platform: kind.platform,
      connected: true,
      connectionId: 'rem-${kind.apiValue.toLowerCase()}',
      displayName: 'Me',
      deliveryMode: reminderDeliveryMode,
      accountKind: kind,
    );

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;
  final now = DateTime(2026, 12, 17, 10);

  setUp(() {
    gateway = FakeWebComposerGateway()
      ..connections = [
        ...allWebConnections(),
        _reminder(ReminderAccountKind.personal),
        _reminder(ReminderAccountKind.group),
      ];
    picker = FakeWebVideoPicker();
    harness = WebComposerHarness(gateway, picker);
  });

  Future<void> type(WidgetTester tester, String key, String text) async {
    await tester.ensureVisible(_key(key));
    await tester.pumpAndSettle();
    await tester.enterText(_key(key), text);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'the fields show only with a reminder channel and keep what was typed',
      (tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester, initialCaption: 'Mango', now: () => now);
    expect(_key('web-composer-reminder-texts'), findsNothing);

    await toggleChannel(tester, 'INSTAGRAM_PERSONAL');
    expect(_key('web-composer-reminder-texts'), findsOneWidget);
    expect(find.text('For reminder channels'), findsOneWidget);
    expect(find.text('First comment'), findsOneWidget);
    expect(find.text('Note to self'), findsOneWidget);
    expect(find.text('0/2200'), findsOneWidget);
    expect(find.text('0/1000'), findsOneWidget);
    await type(tester, 'web-composer-reminder-first-comment', 'Price 199');
    expect(find.text('9/2200'), findsOneWidget);

    await toggleChannel(tester, 'INSTAGRAM_PERSONAL');
    expect(_key('web-composer-reminder-texts'), findsNothing);
    await toggleChannel(tester, 'FACEBOOK_GROUP');
    expect(
        tester
            .widget<TextField>(_key('web-composer-reminder-first-comment'))
            .controller!
            .text,
        'Price 199');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a mixed send gives the trimmed texts to the reminder post only',
      (tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester, initialCaption: 'Mango', now: () => now);
    await pickWebVideo(tester, picker, webVideo());
    for (final code in const [
      'INSTAGRAM_REELS',
      'INSTAGRAM_PERSONAL',
      'FACEBOOK_GROUP',
    ]) {
      await toggleChannel(tester, code);
    }
    await type(tester, 'web-composer-reminder-first-comment', '  LINE @shop ');
    await type(tester, 'web-composer-reminder-note', ' Song A\n');

    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(gateway.posts, hasLength(2));
    final automatic = gateway.posts[0];
    final reminder = gateway.posts[1];
    expect(automatic.platformSettings, {
      'INSTAGRAM_REELS': {'shareToFeed': true},
    });
    expect(reminder.platformSettings, {
      'INSTAGRAM_PERSONAL': {'firstComment': 'LINE @shop', 'note': 'Song A'},
      'FACEBOOK_GROUP': {'firstComment': 'LINE @shop', 'note': 'Song A'},
    });
    expect(reminder.caption, 'Mango');
  });

  testWidgets('the texts are limited by String.length', (tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester, now: () => now);
    await toggleChannel(tester, 'INSTAGRAM_PERSONAL');
    await type(tester, 'web-composer-reminder-note', 'กิ' * 600);
    expect(
        tester
            .widget<TextField>(_key('web-composer-reminder-note'))
            .controller!
            .text
            .length,
        1000);
    expect(find.text('1000/1000'), findsOneWidget);
  });
}
