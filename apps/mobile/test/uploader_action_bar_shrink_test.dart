import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_shrinking_footer.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart' show uploaderMainScroll;

/// On the create-post screen the Back/Next bar shrinks as soon as the seller
/// scrolls a step down: its status line folds away and Back and Next stay on
/// screen. It stays small, also at the end of the step, and grows back only
/// when they scroll up.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const screen = Size(360, 640);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final directory = Directory.systemTemp.createTempSync('postdee-bar-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final video = File('${directory.path}/clip.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: UploaderScreen(
      probePublishMedia: probeValidPublishMedia,
      loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
      fullScreen: true,
      draftStore: TestPublishDraftStore(),
      // Four connected channels make the first step (channels) long
      // enough to scroll on this screen once the header has shrunk.
      loadSocialConnections: () async => const [
        SocialConnectionResult(
            platform: 'TIKTOK', connected: true, externalAccountId: 'bar-tiktok'),
        SocialConnectionResult(
            platform: 'YOUTUBE_SHORTS',
            connected: true,
            externalAccountId: 'bar-youtube'),
        SocialConnectionResult(
            platform: 'INSTAGRAM_REELS',
            connected: true,
            externalAccountId: 'bar-instagram'),
        SocialConnectionResult(
            platform: 'FACEBOOK_REELS',
            connected: true,
            externalAccountId: 'bar-facebook'),
      ],
      pickVideo: () async => PickedVideoFile(
          name: 'clip.mp4',
          path: video.path,
          sizeBytes: 3,
          width: 1080,
          height: 1920),
      createUpload: (_) async => throw StateError('Scrolling must not upload'),
      createPost: (_) async => throw StateError('Scrolling must not publish'),
    ))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  double barHeight(WidgetTester tester) =>
      tester.getSize(key('uploader-sticky-action-bar')).height;
  Finder fold() => find.byType(UploaderShrinkingFooterFold);

  /// The small bar: its status line has folded away, the buttons are 4 px
  /// shorter and the padding around them 8 px less.
  double smallHeight(double full, double line) => full - line - 12;

  void expectSmall(WidgetTester tester, double full, double line) {
    expect(barHeight(tester), closeTo(smallHeight(full, line), 0.01));
    expect(tester.getBottomLeft(key('uploader-sticky-action-bar')).dy,
        screen.height, reason: 'the small bar stays on the screen bottom');
    expect(key('uploader-wizard-next').hitTestable(), findsOneWidget,
        reason: 'Next stays on screen');
    expect(
        tester
            .widget<Opacity>(find.descendant(
                of: fold(), matching: find.byType(Opacity)))
            .opacity,
        0);
  }

  testWidgets('scrolling a step down shrinks the bar, up grows it back',
      (tester) async {
    await open(tester);
    final full = barHeight(tester);
    final line = tester.getSize(fold()).height;
    expect(line, greaterThan(20), reason: 'the status line and its gap');
    expect(key('uploader-wizard-next').hitTestable(), findsOneWidget);

    await tester.drag(uploaderMainScroll, const Offset(0, -160));
    await tester.pumpAndSettle();
    final position =
        tester.state<ScrollableState>(uploaderMainScroll).position;
    expect(position.pixels, lessThan(position.maxScrollExtent),
        reason: 'the test step still has content below');
    expectSmall(tester, full, line);
    expect(
        tester.getSize(key('uploader-wizard-next')).height,
        closeTo(48, 0.01));

    await tester.drag(uploaderMainScroll, const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(barHeight(tester), closeTo(full, 0.01));
    expect(tester.getSize(key('uploader-wizard-next')).height,
        closeTo(52, 0.01));
  });

  testWidgets('the bar shrinks while the header is still shrinking',
      (tester) async {
    await open(tester);
    final full = barHeight(tester);
    final line = tester.getSize(fold()).height;
    final headerFull =
        tester.getSize(key('uploader-collapsing-header')).height;
    // A short scroll down and back lets the header measure how far it
    // shrinks, as it has on a phone after the first frames: from then on it
    // takes the whole drag and the step stays at its very top.
    await tester.drag(uploaderMainScroll, const Offset(0, -40));
    await tester.pumpAndSettle();
    await tester.drag(uploaderMainScroll, const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(tester.getSize(key('uploader-collapsing-header')).height,
        closeTo(headerFull, 0.01));
    expect(barHeight(tester), closeTo(full, 0.01));
    final gesture =
        await tester.startGesture(tester.getCenter(uploaderMainScroll));
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump();
    }

    expect(tester.getSize(key('uploader-collapsing-header')).height,
        lessThan(headerFull - 1),
        reason: 'the header is shrinking');
    await tester.pump(const Duration(milliseconds: 250));
    expectSmall(tester, full, line);

    // Back down while the header grows again: the bar grows too.
    await gesture.moveBy(const Offset(0, 50));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(barHeight(tester), closeTo(full, 0.01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(barHeight(tester), closeTo(full, 0.01));
  });

  testWidgets('the end of a step keeps the small bar', (tester) async {
    await open(tester);
    final full = barHeight(tester);
    final line = tester.getSize(fold()).height;
    await tester.drag(uploaderMainScroll, const Offset(0, -160));
    await tester.pumpAndSettle();
    expectSmall(tester, full, line);

    await tester.fling(uploaderMainScroll, const Offset(0, -2000), 4000);
    await tester.pumpAndSettle();
    final position =
        tester.state<ScrollableState>(uploaderMainScroll).position;
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.01));
    expectSmall(tester, full, line);

    // Scrolling back up a little brings the whole bar back.
    await tester.drag(uploaderMainScroll, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(barHeight(tester), closeTo(full, 0.01));
    expect(key('uploader-sticky-summary').hitTestable(), findsOneWidget);
  });
}
