import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
