import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/post_quota_strip.dart';

import 'support/web_composer_fakes.dart';

// Review 2026-12-10 (finding 5): after a post used the last credit,
// "สร้างโพสต์ใหม่" kept the page's old credit count, so the next clip uploaded
// in full before the server said the credits had run out. The page now reads
// the credits again after each post and right before it uploads.

// The page may keep words together with a line break, so match the start.
const _notEnough = 'Not enough post credits: this post needs 1,';

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;

  setUp(() {
    gateway = FakeWebComposerGateway();
    picker = FakeWebVideoPicker();
    harness = WebComposerHarness(gateway, picker);
  });

  Future<void> readyInstagramPost(WidgetTester tester) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester, initialCaption: 'Mango sticky rice');
    await pickWebVideo(tester, picker, webVideo());
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    expect(submitEnabled(tester), isTrue);
  }

  testWidgets('the next post after the last credit stops before uploading',
      (tester) async {
    gateway.subscription = webSubscription(availablePostUnits: 1);
    // The server uses the credit when it accepts the post.
    gateway.onPostAccepted =
        (_) => gateway.subscription = webSubscription(availablePostUnits: 0);
    await readyInstagramPost(tester);
    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    expect(gateway.posts, hasLength(1));

    await tapKey(tester, 'web-composer-new-post');
    await pickWebVideo(tester, picker, webVideo(name: 'second.mp4'));
    await tester.enterText(
        find.byKey(const ValueKey('web-composer-caption')), 'Second post');
    await tester.pumpAndSettle();
    // Instagram stays chosen for the new post.

    // Known before anything is sent: the button waits, the reason shows.
    expect(submitEnabled(tester), isFalse);
    expect(find.textContaining(_notEnough), findsOneWidget);
    expect(gateway.uploadRequests, hasLength(1));
    expect(gateway.posts, hasLength(1));
  });

  testWidgets('credits used elsewhere stop the post before the upload',
      (tester) async {
    await readyInstagramPost(tester);
    // The seller posted from the phone while this page was open.
    gateway.subscription = webSubscription(availablePostUnits: 0);
    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(gateway.uploadRequests, isEmpty);
    expect(gateway.posts, isEmpty);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('web-composer-submit-error')),
            matching: find.textContaining(_notEnough)),
        findsOneWidget);
    expect(submitEnabled(tester), isFalse);
  });

  // Full check 2026-12-23: reminder posts use no credit on Pro and Business,
  // but the page counted one per channel and stopped a member without any.
  group('reminder channels', () {
    Future<void> ready(WidgetTester tester,
        {required String plan,
        required int left,
        required List<String> channels}) async {
      gateway
        ..connections = [
          ...allWebConnections(),
          webConnection('FACEBOOK_GROUP'),
        ]
        ..subscription = webSubscription(plan: plan, availablePostUnits: left);
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      await harness.pump(tester, initialCaption: 'Mango sticky rice');
      await pickWebVideo(tester, picker, webVideo());
      for (final channel in channels) {
        await toggleChannel(tester, channel);
      }
    }

    String creditsUsed(WidgetTester tester) => tester
        .widgetList<Text>(find.descendant(
            of: find.byKey(const ValueKey('web-composer-summary-credits')),
            matching: find.byType(Text)))
        .last
        .data!;

    testWidgets('are free on Pro, also with no credits left', (tester) async {
      await ready(tester,
          plan: 'PRO', left: 0, channels: const ['FACEBOOK_GROUP']);
      expect(creditsUsed(tester), '0');
      expect(submitEnabled(tester), isTrue);
      expect(
          tester
              .widget<PostQuotaStrip>(find.byType(PostQuotaStrip))
              .reminderChannelsOnly,
          isTrue);
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(gateway.posts.single.platforms, ['FACEBOOK_GROUP']);
    });

    testWidgets('are free on Business beside a paid channel', (tester) async {
      await ready(tester,
          plan: 'BUSINESS',
          left: 1,
          channels: const ['INSTAGRAM_REELS', 'FACEBOOK_GROUP']);
      expect(creditsUsed(tester), '1');
      expect(submitEnabled(tester), isTrue);
    });

    testWidgets('use one credit each on Starter', (tester) async {
      await ready(tester,
          plan: 'STARTER', left: 0, channels: const ['FACEBOOK_GROUP']);
      expect(creditsUsed(tester), '1');
      expect(submitEnabled(tester), isFalse);
      expect(find.textContaining(_notEnough), findsOneWidget);
    });
  });

  testWidgets('a failed credit check still lets the server decide',
      (tester) async {
    await readyInstagramPost(tester);
    gateway.subscriptionError = Exception('offline');
    await tester.tap(submitButton());
    await tester.pumpAndSettle();

    expect(gateway.uploadRequests, hasLength(1));
    expect(gateway.posts, hasLength(1));
    expect(tester.takeException(), isNull);
  });
}
