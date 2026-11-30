import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart' show uploaderMainScroll;

/// The create-post header (title, draft buttons and step progress) shrinks
/// and lifts while the seller scrolls a step down, and grows back as soon as
/// they scroll up, like a feed header.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester,
      {Size size = const Size(360, 640), double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final directory = Directory.systemTemp.createTempSync('postdee-header-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final video = File('${directory.path}/clip.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!),
        home: Scaffold(
            body: UploaderScreen(
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          fullScreen: true,
          draftStore: TestPublishDraftStore(),
          loadSocialConnections: () async => const [
            SocialConnectionResult(
                platform: 'TIKTOK',
                connected: true,
                externalAccountId: 'header-tiktok')
          ],
          pickVideo: () async => PickedVideoFile(
              name: 'clip.mp4',
              path: video.path,
              sizeBytes: 3,
              width: 1080,
              height: 1920),
          createUpload: (_) async =>
              throw StateError('Scrolling must not upload'),
          createPost: (_) async =>
              throw StateError('Scrolling must not publish'),
        ))));
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(ValueKey(value));
  double headerHeight(WidgetTester tester) =>
      tester.getSize(key('uploader-collapsing-header')).height;
  double listOffset(WidgetTester tester) =>
      tester.state<ScrollableState>(uploaderMainScroll).position.pixels;

  testWidgets('closing the screen without scrolling is clean', (tester) async {
    await open(tester);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolling down shrinks the header and lifts the draft buttons',
      (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    final titleRow = tester.getCenter(key('uploader-page-title')).dy;
    expect(tester.getCenter(key('uploader-save-draft-button')).dy,
        greaterThan(titleRow + 24),
        reason: 'the draft buttons start on their own row under the title');

    await tester.drag(uploaderMainScroll, const Offset(0, -320));
    await tester.pumpAndSettle();

    expect(headerHeight(tester), lessThan(expanded - 60));
    final compactTitle = tester.getCenter(key('uploader-page-title')).dy;
    for (final button in ['uploader-save-draft-button', 'uploader-open-drafts']) {
      expect(
          (tester.getCenter(key(button)).dy - compactTitle).abs(), lessThan(6),
          reason: '$button sits beside the title once the header is small');
      expect(key(button).hitTestable(), findsOneWidget);
    }
    for (var index = 0; index < 4; index++) {
      expect(key('uploader-progress-$index').hitTestable(), findsOneWidget);
    }
    expect(find.text('คลิป'), findsWidgets,
        reason: 'the small progress keeps its step names');
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolling up a little restores the full header mid-step',
      (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    await tester.drag(uploaderMainScroll, const Offset(0, -420));
    await tester.pumpAndSettle();
    expect(headerHeight(tester), lessThan(expanded - 60));
    final scrolled = listOffset(tester);
    expect(scrolled, greaterThan(150));

    await tester.drag(uploaderMainScroll, const Offset(0, 70));
    await tester.pumpAndSettle();

    expect(headerHeight(tester), moreOrLessEquals(expanded, epsilon: 0.5));
    expect(listOffset(tester), greaterThan(100),
        reason: 'the header grows back before the step reaches its top');
  });

  testWidgets('the step content follows the finger while the header shrinks',
      (tester) async {
    await open(tester);
    final anchor = key('uploader-step-video');
    final gesture =
        await tester.startGesture(tester.getCenter(uploaderMainScroll));
    // Past the touch slop, so every later move is a real drag.
    await gesture.moveBy(const Offset(0, -24));
    await tester.pump();
    final startY = tester.getTopLeft(anchor).dy;
    final startHeader = headerHeight(tester);

    for (var move = 0; move < 5; move++) {
      await gesture.moveBy(const Offset(0, -8));
      await tester.pump();
    }

    expect(headerHeight(tester), lessThan(startHeader - 20));
    expect(tester.getTopLeft(anchor).dy,
        moreOrLessEquals(startY - 40, epsilon: 1));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('scrolling up mid-step grows the header under the finger',
      (tester) async {
    await open(tester);
    await tester.drag(uploaderMainScroll, const Offset(0, -420));
    await tester.pumpAndSettle();
    final gesture =
        await tester.startGesture(tester.getCenter(uploaderMainScroll));
    await gesture.moveBy(const Offset(0, 24));
    await tester.pump();
    final startHeader = headerHeight(tester);
    final startOffset = listOffset(tester);

    for (var move = 0; move < 5; move++) {
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump();
    }

    final grown = headerHeight(tester) - startHeader;
    expect(grown, moreOrLessEquals(20, epsilon: 1),
        reason: 'the header grows back at half the pace of the finger');
    // The content moves down by the step's scroll plus the header's growth,
    // which together match the finger.
    expect(startOffset - listOffset(tester) + grown,
        moreOrLessEquals(40, epsilon: 1));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('letting go while the header grows lets it finish slowly',
      (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    await tester.drag(uploaderMainScroll, const Offset(0, -420));
    await tester.pumpAndSettle();
    final small = headerHeight(tester);
    expect(small, lessThan(expanded - 60));

    // A short, slow scroll up, then let go part way.
    final gesture =
        await tester.startGesture(tester.getCenter(uploaderMainScroll));
    var time = const Duration(seconds: 1);
    for (var move = 0; move < 6; move++) {
      time += const Duration(milliseconds: 100);
      await gesture.moveBy(const Offset(0, 8), timeStamp: time);
      await tester.pump();
    }
    await gesture.up(timeStamp: time);
    await tester.pump();
    final released = headerHeight(tester);
    expect(released, inExclusiveRange(small, expanded));

    await tester.pump(const Duration(milliseconds: 150));
    final early = headerHeight(tester);
    expect(early, greaterThan(released), reason: 'it keeps growing');
    expect(early, lessThan(expanded - 10),
        reason: 'it grows gently rather than jumping back');
    await tester.pump(const Duration(milliseconds: 150));
    expect(headerHeight(tester), lessThan(expanded - 0.5),
        reason: 'still on its way after 300 ms');
    await tester.pumpAndSettle();
    expect(headerHeight(tester), moreOrLessEquals(expanded, epsilon: 0.5));
  });

  testWidgets('scrolling the app does by itself leaves the header alone',
      (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    final position = tester.state<ScrollableState>(uploaderMainScroll).position;
    // Bringing a field into view must not move it again afterwards.
    position.jumpTo(300);
    await tester.pumpAndSettle();
    expect(headerHeight(tester), expanded);

    await tester.drag(uploaderMainScroll, const Offset(0, -200));
    await tester.pumpAndSettle();
    final small = headerHeight(tester);
    expect(small, lessThan(expanded - 60));
    position.jumpTo(position.pixels - 60);
    await tester.pumpAndSettle();
    expect(headerHeight(tester), small);

    // Jumping to the top of the step shows the whole header.
    position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(headerHeight(tester), moreOrLessEquals(expanded, epsilon: 0.5));
  });

  testWidgets('a short pull-down at the top grows a small header back',
      (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    await tester.drag(uploaderMainScroll, const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.drag(uploaderMainScroll, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(listOffset(tester), 0);
    expect(headerHeight(tester), moreOrLessEquals(expanded, epsilon: 0.5));
  });

  testWidgets('a new step opens with the full header', (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    final picker = key('uploader-video-preview-picker');
    await tester.scrollUntilVisible(picker, 180,
        scrollable: uploaderMainScroll);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.drag(uploaderMainScroll, const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(headerHeight(tester), lessThan(expanded - 60));

    await tester.tap(key('uploader-progress-1'));
    await tester.pumpAndSettle();

    expect(key('uploader-step-caption'), findsOneWidget);
    expect(headerHeight(tester), moreOrLessEquals(expanded, epsilon: 0.5));
  });

  testWidgets('320dp with large text stays usable while the header is small',
      (tester) async {
    await open(tester, size: const Size(320, 700), textScale: 2);
    await tester.drag(uploaderMainScroll, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(key('uploader-save-draft-button').hitTestable(), findsOneWidget);
    expect(key('uploader-open-drafts').hitTestable(), findsOneWidget);
    expect(key('uploader-progress-3').hitTestable(), findsOneWidget);
  });
}
