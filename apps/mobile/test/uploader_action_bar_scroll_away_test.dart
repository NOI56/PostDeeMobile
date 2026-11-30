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

/// On the create-post screen the Back/Next bar slides down off the screen
/// while the seller scrolls a step down, and is back as soon as they scroll
/// up or reach the end of the step.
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
      loadSocialConnections: () async => const [
        SocialConnectionResult(
            platform: 'TIKTOK', connected: true, externalAccountId: 'bar-tiktok')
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
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  /// How much of the Back/Next bar is on screen.
  double barShown(WidgetTester tester) =>
      screen.height - tester.getTopLeft(key('uploader-sticky-action-bar')).dy;
  double barHeight(WidgetTester tester) =>
      tester.getSize(key('uploader-sticky-action-bar')).height;

  testWidgets('scrolling a step down slides the bar away, up brings it back',
      (tester) async {
    await open(tester);
    final full = barHeight(tester);
    expect(barShown(tester), closeTo(full, 0.01));
    expect(key('uploader-wizard-next').hitTestable(), findsOneWidget);

    await tester.drag(uploaderMainScroll, const Offset(0, -160));
    await tester.pumpAndSettle();
    final position =
        tester.state<ScrollableState>(uploaderMainScroll).position;
    expect(position.pixels, lessThan(position.maxScrollExtent),
        reason: 'the test step still has content below');
    expect(barShown(tester), 0);
    expect(key('uploader-wizard-next').hitTestable(), findsNothing);

    await tester.drag(uploaderMainScroll, const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(barShown(tester), closeTo(full, 0.01));
    expect(key('uploader-wizard-next').hitTestable(), findsOneWidget);
  });

  testWidgets('the bar slides away while the header is still shrinking',
      (tester) async {
    await open(tester);
    final full = barHeight(tester);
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
    expect(barShown(tester), closeTo(full, 0.01));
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
    final shownMid = barShown(tester);
    expect(shownMid, lessThan(full - 20),
        reason: 'the bar slides down from the first part of the drag');

    // Back down while the header grows again: the bar comes back with it.
    await gesture.moveBy(const Offset(0, 50));
    await tester.pump();
    expect(barShown(tester), greaterThan(shownMid + 20));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(barShown(tester), closeTo(full, 0.01));
  });

  testWidgets('the end of a step always has the bar', (tester) async {
    await open(tester);
    final full = barHeight(tester);
    await tester.drag(uploaderMainScroll, const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(barShown(tester), 0);

    await tester.fling(uploaderMainScroll, const Offset(0, -2000), 4000);
    await tester.pumpAndSettle();
    final position =
        tester.state<ScrollableState>(uploaderMainScroll).position;
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.01));
    expect(barShown(tester), closeTo(full, 0.01));
    expect(key('uploader-wizard-next').hitTestable(), findsOneWidget);
  });
}
