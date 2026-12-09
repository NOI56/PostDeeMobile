import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/web_composer_fakes.dart';

// Review 2026-12-10 (finding 3): on the website, typing while AI wrote the
// caption kept the seller's text but threw the paid AI answer away, so seeing
// it meant paying again; text written before pressing AI was replaced without
// a choice. The answer now stays on the page for that video and opens again
// in the phone's "choose a caption" sheet without another credit.

const _aiCaption = 'Fresh mango sticky rice, ready today\n\n#mango #dessert';

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late WebComposerHarness harness;

  setUp(() {
    gateway = FakeWebComposerGateway();
    picker = FakeWebVideoPicker();
    harness = WebComposerHarness(gateway, picker);
  });

  Future<void> open(WidgetTester tester, {String? caption}) async {
    useWebLayout();
    setWebScreen(tester, const Size(1280, 2600));
    await harness.pump(tester, initialCaption: caption);
    await pickWebVideo(tester, picker, webVideo(bytes: 5 * 1024 * 1024));
  }

  String captionText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const ValueKey('web-composer-caption')))
      .controller!
      .text;

  final reopen = find.byKey(const ValueKey('web-composer-ai-reopen-result'));
  final sheet = find.byKey(const ValueKey('uploader-shared-ai-preview'));

  testWidgets('typing while AI works keeps the paid answer for later',
      (tester) async {
    await open(tester);
    final gate = Completer<void>();
    gateway.captionGate = gate;
    await tester.tap(find.byKey(const ValueKey('web-composer-ai-caption')));
    await tester.pump();
    await tester.pump();
    await tester.enterText(
        find.byKey(const ValueKey('web-composer-caption')), 'My own words');
    gate.complete();
    await tester.pumpAndSettle();

    // The seller's words stay and nothing pops over their typing.
    expect(captionText(tester), 'My own words');
    expect(sheet, findsNothing);
    expect(
        find.text(
            'You edited the text while AI was working, so your text was kept.'),
        findsOneWidget);

    // The answer opens again without another AI request.
    await tapKey(tester, 'web-composer-ai-reopen-result');
    expect(sheet, findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text(_aiCaption)),
        findsOneWidget);
    await tapKey(tester, 'uploader-shared-ai-apply');
    expect(captionText(tester), _aiCaption);
    expect(gateway.captionRequests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('text written before AI is replaced only when chosen',
      (tester) async {
    await open(tester, caption: 'Mango sticky rice');
    await tapKey(tester, 'web-composer-ai-caption');

    // The answer opens as a choice, as on the phone.
    expect(sheet, findsOneWidget);
    expect(captionText(tester), 'Mango sticky rice');
    await tapKey(tester, 'uploader-shared-ai-close');
    expect(captionText(tester), 'Mango sticky rice');

    // Still there afterwards, for free.
    expect(reopen, findsOneWidget);
    await tapKey(tester, 'web-composer-ai-reopen-result');
    await tapKey(tester, 'uploader-shared-ai-apply');
    expect(captionText(tester), _aiCaption);
    expect(gateway.captionRequests, hasLength(1));
  });

  testWidgets('an empty caption is filled at once and can be reopened',
      (tester) async {
    await open(tester);
    await tapKey(tester, 'web-composer-ai-caption');
    expect(sheet, findsNothing);
    expect(captionText(tester), _aiCaption);
    expect(reopen, findsOneWidget);
  });

  testWidgets('another video or a new post forgets the answer',
      (tester) async {
    await open(tester);
    await tapKey(tester, 'web-composer-ai-caption');
    expect(reopen, findsOneWidget);

    await pickWebVideo(tester, picker, webVideo(name: 'other.mp4'));
    expect(reopen, findsNothing);

    // The caption already has text, so the new answer is offered as a choice.
    await tapKey(tester, 'web-composer-ai-caption');
    await tapKey(tester, 'uploader-shared-ai-apply');
    expect(reopen, findsOneWidget);
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    await tester.tap(submitButton());
    await tester.pumpAndSettle();
    await tapKey(tester, 'web-composer-new-post');
    expect(reopen, findsNothing);
  });
}
