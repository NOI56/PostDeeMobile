import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/uploader_collapsing_header.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart' show uploaderMainScroll;

/// The create-post header (title, draft buttons and step progress) shrinks
/// and lifts while the seller scrolls a step down. Scrolling back up moves
/// the step first: the header grows back only once the step is at its top
/// (owner, 2026-12-21). Letting go part way finishes the way the seller was
/// scrolling; the header never turns back by itself.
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
    // A new post opens on the channels step; these tests scroll the clip
    // step, which is tall enough to scroll before a clip is chosen.
    await tester.tap(find.byKey(const ValueKey('uploader-progress-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-step-video')), findsOneWidget);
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

  testWidgets('scrolling up mid-step keeps the header small', (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    await tester.drag(uploaderMainScroll, const Offset(0, -420));
    await tester.pumpAndSettle();
    final small = headerHeight(tester);
    expect(small, lessThan(expanded - 60));
    final scrolled = listOffset(tester);
    expect(scrolled, greaterThan(150));

    await tester.drag(uploaderMainScroll, const Offset(0, 70));
    await tester.pumpAndSettle();

    expect(headerHeight(tester), moreOrLessEquals(small, epsilon: 0.5),
        reason: 'the header waits until the step is back at its top');
    expect(listOffset(tester), moreOrLessEquals(scrolled - 70, epsilon: 1),
        reason: 'the whole scroll goes to the step');
  });

  testWidgets('scrolling back to the top brings the whole header back',
      (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    await tester.drag(uploaderMainScroll, const Offset(0, -420));
    await tester.pumpAndSettle();
    final small = headerHeight(tester);
    expect(small, lessThan(expanded - 60));

    // Exactly back to the top, then the finger lifts.
    await tester.drag(uploaderMainScroll, Offset(0, listOffset(tester)));
    await tester.pumpAndSettle();

    expect(listOffset(tester), 0);
    expect(headerHeight(tester), moreOrLessEquals(expanded, epsilon: 0.5));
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

  testWidgets('scrolling up mid-step moves only the step under the finger',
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

    expect(headerHeight(tester), moreOrLessEquals(startHeader, epsilon: 0.01),
        reason: 'the header does not grow before the step is at its top');
    expect(startOffset - listOffset(tester), moreOrLessEquals(40, epsilon: 1),
        reason: 'the step follows the finger');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(headerHeight(tester), moreOrLessEquals(startHeader, epsilon: 0.01),
        reason: 'letting go mid-step leaves the header small');
  });

  testWidgets('at the top, pulling on grows the header under the finger',
      (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    await tester.drag(uploaderMainScroll, const Offset(0, -420));
    await tester.pumpAndSettle();
    final small = headerHeight(tester);
    // Back up to 16 px short of the step's top: the header is still small.
    await tester.drag(uploaderMainScroll, Offset(0, listOffset(tester) - 16));
    await tester.pumpAndSettle();
    expect(headerHeight(tester), moreOrLessEquals(small, epsilon: 0.5));

    final anchor = key('uploader-step-video');
    final gesture =
        await tester.startGesture(tester.getCenter(uploaderMainScroll));
    // Past the touch slop, so every later move is a real drag.
    await gesture.moveBy(const Offset(0, 24));
    await tester.pump();
    final startY = tester.getTopLeft(anchor).dy;
    for (var move = 0; move < 6; move++) {
      await gesture.moveBy(const Offset(0, 8));
      await tester.pump();
    }

    expect(listOffset(tester), 0);
    expect(headerHeight(tester), greaterThan(small + 20),
        reason: 'once the step is at its top the pull grows the header');
    expect(tester.getTopLeft(anchor).dy,
        moreOrLessEquals(startY + 48, epsilon: 1),
        reason: 'the content follows the finger one to one throughout');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(headerHeight(tester), moreOrLessEquals(expanded, epsilon: 0.5));
  });

  /// Drags the step slowly (no fling) by [moves], then lets go, and returns
  /// the header's height at the moment the finger lifted.
  Future<double> slowDragThenLetGo(
      WidgetTester tester, List<double> moves) async {
    final gesture =
        await tester.startGesture(tester.getCenter(uploaderMainScroll));
    var time = const Duration(seconds: 1);
    for (final move in moves) {
      time += const Duration(milliseconds: 100);
      await gesture.moveBy(Offset(0, move), timeStamp: time);
      await tester.pump();
    }
    await gesture.up(timeStamp: time);
    await tester.pump();
    return headerHeight(tester);
  }

  /// Lets the header settle frame by frame and fails if it ever grows.
  Future<void> expectNeverGrows(WidgetTester tester) async {
    var previous = headerHeight(tester);
    for (var frame = 0; frame < 30; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final height = headerHeight(tester);
      expect(height, lessThanOrEqualTo(previous + 0.01),
          reason: 'the header must not grow back by itself (frame $frame)');
      previous = height;
    }
    await tester.pumpAndSettle();
  }

  testWidgets('letting go after a short scroll down finishes shrinking',
      (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    // Past the touch slop, then a little further: well under half way.
    final released = await slowDragThenLetGo(tester, [-24, -8, -8]);
    expect(released, inExclusiveRange(expanded - 60, expanded - 1),
        reason: 'the finger left the header part way');

    await expectNeverGrows(tester);
    expect(headerHeight(tester), lessThan(expanded - 60),
        reason: 'a scroll down ends with the small header');
  });

  testWidgets('a wobble as the finger lifts does not turn the header back',
      (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    await slowDragThenLetGo(tester, [-24, -8, -8, 3]);

    await expectNeverGrows(tester);
    expect(headerHeight(tester), lessThan(expanded - 60));
  });

  testWidgets('letting go while pulling at the top lets the header finish '
      'growing', (tester) async {
    await open(tester);
    final expanded = headerHeight(tester);
    await tester.drag(uploaderMainScroll, const Offset(0, -420));
    await tester.pumpAndSettle();
    final small = headerHeight(tester);
    expect(small, lessThan(expanded - 60));
    // Back up to just short of the step's top.
    await tester.drag(uploaderMainScroll, Offset(0, listOffset(tester) - 4));
    await tester.pumpAndSettle();
    expect(headerHeight(tester), moreOrLessEquals(small, epsilon: 0.5));

    final released =
        await slowDragThenLetGo(tester, [8, 8, 8, 8, 8, 8]);
    expect(released, inExclusiveRange(small, expanded));

    await tester.pump(const Duration(milliseconds: 100));
    expect(headerHeight(tester), greaterThan(released),
        reason: 'it keeps growing');
    await tester.pumpAndSettle();
    expect(headerHeight(tester), moreOrLessEquals(expanded, epsilon: 0.5));
  });

  testWidgets('the step takes a drag even when it fits on screen',
      (tester) async {
    await open(tester);
    final list = tester.widget<ListView>(key('uploader-scroll'));
    expect(list.physics, isA<AlwaysScrollableScrollPhysics>(),
        reason: 'a step that fits once the header is small must still take '
            'the pull down that grows the header back');
  });

  testWidgets('a step that fits once the header is small grows it back',
      (tester) async {
    tester.view.physicalSize = const Size(360, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    // A 100 px header that shrinks to 40 px above a step only 20 px taller
    // than the room it has at full size.
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: UploaderCollapsingHeader(
      scrollController: controller,
      header: (context, collapse) =>
          SizedBox(key: const ValueKey('short-header'), height: 100 - 60 * collapse),
      body: ListView(
        key: const ValueKey('short-step'),
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [SizedBox(height: 520)],
      ),
    ))));
    double height() => tester.getSize(key('short-header')).height;
    Future<void> slowly(List<double> moves) async {
      final gesture =
          await tester.startGesture(tester.getCenter(key('short-step')));
      var time = const Duration(seconds: 1);
      for (final move in moves) {
        time += const Duration(milliseconds: 100);
        await gesture.moveBy(Offset(0, move), timeStamp: time);
        await tester.pump();
      }
      await gesture.up(timeStamp: time);
      await tester.pumpAndSettle();
    }

    await slowly([-24, -8, -8, -8, -8]);
    expect(height(), moreOrLessEquals(40, epsilon: 0.5),
        reason: 'the scroll down ends with the small header');
    expect(controller.position.maxScrollExtent, 0,
        reason: 'the step now fits on screen');

    await slowly([24, 10, 10, 10, 10, 10, 10]);
    expect(height(), moreOrLessEquals(100, epsilon: 0.5),
        reason: 'pulling the step down still grows the header back');
    expect(tester.takeException(), isNull);
  });

  /// A 140 px header that shrinks to 60 px above a long step, for measuring
  /// how far the step content moves on screen in each frame.
  Future<ScrollController> openLongStep(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: UploaderCollapsingHeader(
      scrollController: controller,
      header: (context, collapse) => SizedBox(
          key: const ValueKey('long-header'), height: 140 - 80 * collapse),
      body: ListView(
        key: const ValueKey('long-step'),
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          for (var row = 0; row < 60; row++)
            SizedBox(height: 50, child: Text('row $row')),
        ],
      ),
    ))));
    return controller;
  }

  double longHeader(WidgetTester tester) =>
      tester.getSize(key('long-header')).height;

  /// Where the top of the step content is on screen.
  double contentTop(WidgetTester tester, ScrollController controller) =>
      longHeader(tester) - controller.position.pixels;

  /// Flicks the long step: the finger moves [step] px every 16 ms frame and
  /// lifts while still moving. Returns how far the content moved on screen
  /// in each of the next [frames] frames.
  Future<List<double>> flick(
      WidgetTester tester, ScrollController controller, double step,
      {int frames = 12}) async {
    final gesture = await tester.createGesture();
    var time = const Duration(seconds: 10);
    await gesture.down(tester.getCenter(key('long-step')), timeStamp: time);
    for (final move in [step * 1.25, step, step]) {
      time += const Duration(milliseconds: 16);
      await gesture.moveBy(Offset(0, move), timeStamp: time);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up(timeStamp: time);
    final moves = <double>[];
    var last = contentTop(tester, controller);
    for (var frame = 0; frame < frames; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = contentTop(tester, controller);
      moves.add(now - last);
      last = now;
    }
    return moves;
  }

  /// The content glides on after the finger lifts: never faster than the
  /// finger left it and never speeding up again.
  void expectGlide(List<double> moves, double fingerStep) {
    final speeds = [for (final move in moves) move.abs()];
    for (var frame = 0; frame < speeds.length; frame++) {
      expect(speeds[frame], lessThanOrEqualTo(fingerStep.abs() + 0.5),
          reason: 'frame $frame moved ${speeds[frame]} px, faster than the '
              'finger (${fingerStep.abs()} px a frame): $speeds');
      if (frame > 1) {
        expect(speeds[frame], lessThanOrEqualTo(speeds[frame - 1] + 0.5),
            reason: 'the content sped up again at frame $frame: $speeds');
      }
    }
    expect(speeds.reduce(math.max), greaterThan(fingerStep.abs() / 2),
        reason: 'the flick carried on after the finger lifted: $speeds');
  }

  testWidgets('a flick down glides on while the header shrinks',
      (tester) async {
    final controller = await openLongStep(tester);
    expect(longHeader(tester), 140);

    final moves = await flick(tester, controller, -16);

    expectGlide(moves, -16);
    await tester.pumpAndSettle();
    expect(longHeader(tester), moreOrLessEquals(60, epsilon: 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a flick back up mid-step glides on and keeps the header small',
      (tester) async {
    final controller = await openLongStep(tester);
    controller.jumpTo(900);
    await tester.drag(key('long-step'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(longHeader(tester), moreOrLessEquals(60, epsilon: 0.5));

    final moves = await flick(tester, controller, 16);

    expectGlide(moves, 16);
    await tester.pumpAndSettle();
    expect(longHeader(tester), moreOrLessEquals(60, epsilon: 0.5),
        reason: 'the header comes back only at the top of the step');
    expect(controller.position.pixels, greaterThan(600));
  });

  testWidgets('a flick back up that reaches the top carries on into the '
      'header', (tester) async {
    final controller = await openLongStep(tester);
    await tester.drag(key('long-step'), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(longHeader(tester), moreOrLessEquals(60, epsilon: 0.5));
    expect(controller.position.pixels, greaterThan(40));

    final moves = await flick(tester, controller, 16, frames: 30);

    // No jump and no stop at the top: the content keeps gliding down while
    // the header grows, slowing to a stop.
    expectGlide(moves, 16);
    expect(controller.position.pixels, 0);
    await tester.pumpAndSettle();
    expect(longHeader(tester), moreOrLessEquals(140, epsilon: 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a quick release while pulling at the top carries on',
      (tester) async {
    final controller = await openLongStep(tester);
    await tester.drag(key('long-step'), const Offset(0, -200));
    await tester.pumpAndSettle();
    // The app scrolling by itself leaves the header small, 10 px short of
    // the top.
    controller.jumpTo(10);
    await tester.pumpAndSettle();
    expect(longHeader(tester), moreOrLessEquals(60, epsilon: 0.5));

    // Up to the top and on into the header, lifting while still moving.
    final moves = await flick(tester, controller, 12, frames: 20);

    expectGlide(moves, 12);
    await tester.pumpAndSettle();
    expect(controller.position.pixels, 0);
    expect(longHeader(tester), moreOrLessEquals(140, epsilon: 0.5));
  });

  testWidgets('the finish after a slow release eases in from rest',
      (tester) async {
    final controller = await openLongStep(tester);
    final gesture = await tester.createGesture();
    var time = const Duration(seconds: 10);
    await gesture.down(tester.getCenter(key('long-step')), timeStamp: time);
    for (final move in [-24.0, -8.0, -8.0]) {
      time += const Duration(milliseconds: 100);
      await gesture.moveBy(Offset(0, move), timeStamp: time);
      await tester.pump();
    }
    // The finger rests before it lifts, so nothing is moving any more.
    time += const Duration(milliseconds: 300);
    await gesture.up(timeStamp: time);
    final released = longHeader(tester);
    expect(released, inExclusiveRange(61, 139),
        reason: 'the finger left the header part way');

    final moves = <double>[];
    var last = contentTop(tester, controller);
    for (var frame = 0; frame < 4; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = contentTop(tester, controller);
      moves.add((now - last).abs());
      last = now;
    }
    final remaining = released - 60;
    expect(moves.take(2).every((move) => move < remaining * 0.1), isTrue,
        reason: 'the header starts finishing gently, not at full speed: '
            '$moves of $remaining px');
    await tester.pumpAndSettle();
    expect(longHeader(tester), moreOrLessEquals(60, epsilon: 0.5));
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
