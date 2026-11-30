import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/uploader_scroll_away_footer.dart';

/// The create-post Back/Next bar slides down off the screen while the seller
/// scrolls a step toward its end, comes back as soon as they scroll up, and
/// is always there at the end of the step.
void main() {
  const screen = Size(360, 640);
  const barHeight = 100.0;
  const rowHeight = 50.0;

  Finder key(String value) => find.byKey(ValueKey(value));

  Widget app(
    ScrollController controller, {
    int rows = 40,
    Object? resetKey,
    bool enabled = true,
    bool accessibleNavigation = false,
    bool innerScroll = false,
    VoidCallback? onNext,
  }) {
    return MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(accessibleNavigation: accessibleNavigation),
          child: Scaffold(
            body: UploaderScrollAwayFooter(
              scrollController: controller,
              resetKey: resetKey,
              enabled: enabled,
              body: ListView(
                key: const ValueKey('step'),
                controller: controller,
                children: [
                  if (innerScroll)
                    SizedBox(
                      height: 200,
                      child: ListView(
                        key: const ValueKey('inner'),
                        primary: false,
                        children: [
                          for (var i = 0; i < 20; i++)
                            SizedBox(height: rowHeight, child: Text('inner $i')),
                        ],
                      ),
                    ),
                  for (var i = 0; i < rows; i++)
                    SizedBox(
                        key: ValueKey('row-$i'),
                        height: rowHeight,
                        child: Text('row $i')),
                ],
              ),
              footer: SizedBox(
                key: const ValueKey('bar'),
                height: barHeight,
                child: Center(
                  child: TextButton(
                      key: const ValueKey('next'),
                      onPressed: onNext ?? () {},
                      child: const Text('Next')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<ScrollController> open(WidgetTester tester,
      {int rows = 40,
      bool enabled = true,
      bool accessibleNavigation = false,
      bool innerScroll = false,
      VoidCallback? onNext}) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(app(controller,
        rows: rows,
        enabled: enabled,
        accessibleNavigation: accessibleNavigation,
        innerScroll: innerScroll,
        onNext: onNext));
    await tester.pumpAndSettle();
    return controller;
  }

  /// How much of the bar is on screen.
  double barShown(WidgetTester tester) =>
      screen.height - tester.getTopLeft(key('bar')).dy;
  double stepHeight(WidgetTester tester) =>
      tester.getSize(key('step')).height;
  double rowTop(WidgetTester tester, int row) =>
      tester.getTopLeft(key('row-$row')).dy;

  /// Starts a drag on the step and moves past the touch slop, so later
  /// moves scroll the step by exactly the finger's distance.
  Future<TestGesture> grab(WidgetTester tester) async {
    final gesture = await tester.startGesture(const Offset(180, 300));
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    return gesture;
  }

  testWidgets('scrolling toward the end slides the bar down with the finger',
      (tester) async {
    await open(tester);
    expect(barShown(tester), barHeight);
    expect(stepHeight(tester), screen.height - barHeight);

    final gesture = await grab(tester);
    final rowBefore = rowTop(tester, 4);
    final barBefore = barShown(tester);
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();

    expect(rowTop(tester, 4), closeTo(rowBefore - 30, 0.01),
        reason: 'the content follows the finger one to one');
    expect(barShown(tester), closeTo(barBefore - 30, 0.01),
        reason: 'the bar slides down as far as the finger moved');
    expect(stepHeight(tester), closeTo(screen.height - barShown(tester), 0.01),
        reason: 'the step takes the room the bar gave up');

    await gesture.moveBy(const Offset(0, -150));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(barShown(tester), 0);
    expect(stepHeight(tester), screen.height);
    expect(key('next').hitTestable(), findsNothing,
        reason: 'a bar that slid away cannot be tapped');
  });

  testWidgets('letting go with less than half the bar hidden shows it again',
      (tester) async {
    await open(tester);
    final gesture = await grab(tester);
    // A slow move, so letting go does not fling the step.
    await gesture.moveBy(const Offset(0, -10),
        timeStamp: const Duration(seconds: 1));
    await tester.pump();
    expect(barShown(tester), lessThan(barHeight));
    expect(barShown(tester), greaterThan(barHeight / 2));
    await gesture.up(timeStamp: const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);
  });

  testWidgets('scrolling back up a little brings the bar back',
      (tester) async {
    var taps = 0;
    await open(tester, onNext: () => taps++);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barShown(tester), 0);

    final gesture = await tester.startGesture(const Offset(180, 300));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    final shownAfterSlop = barShown(tester);
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(barShown(tester), closeTo(shownAfterSlop + 40, 0.01),
        reason: 'the bar rises with the finger');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);

    await tester.tap(key('next'));
    expect(taps, 1);
  });

  testWidgets('the end of the step shows the bar with the last row above it',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barShown(tester), 0);

    await tester.fling(key('step'), const Offset(0, -600), 3000);
    await tester.pumpAndSettle();

    expect(barShown(tester), barHeight);
    expect(controller.offset, controller.position.maxScrollExtent);
    expect(tester.getBottomLeft(key('row-39')).dy,
        closeTo(screen.height - barHeight, 0.01),
        reason: 'the last row sits right above the bar');
  });

  testWidgets('the step moving by itself does not stop the bar half way',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();

    // A short push past the end, then let go: the bar settles into view.
    final gesture = await grab(tester);
    await gesture.moveBy(const Offset(0, -10),
        timeStamp: const Duration(seconds: 1));
    await tester.pump();
    await gesture.up(timeStamp: const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 40));
    expect(barShown(tester), lessThan(barHeight));

    // Meanwhile the step moves by itself, as it springs back to its end
    // when the header above settles on a phone.
    unawaited(controller.animateTo(controller.offset - 1,
        duration: const Duration(milliseconds: 50), curve: Curves.linear));
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);
  });

  testWidgets('pushing past the end lifts the bar together with the content',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barShown(tester), 0);
    // Scroll gently to the very end; the bar may come back part way.
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    final hiddenAtEnd = barHeight - barShown(tester);
    expect(hiddenAtEnd, greaterThan(0));

    final gesture = await grab(tester);
    final lastBottom = tester.getBottomLeft(key('row-39')).dy;
    final shown = barShown(tester);
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(barShown(tester), closeTo(math.min(barHeight, shown + 20), 0.01));
    expect(tester.getBottomLeft(key('row-39')).dy,
        closeTo(screen.height - barShown(tester), 0.01),
        reason: 'the last row rises with the bar');
    expect(lastBottom, greaterThanOrEqualTo(screen.height - shown - 0.01));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);
    expect(tester.getBottomLeft(key('row-39')).dy,
        closeTo(screen.height - barHeight, 0.01));
  });

  testWidgets('hiding the bar near the end never makes the step jump back',
      (tester) async {
    final controller = await open(tester);
    final max = controller.position.maxScrollExtent;
    controller.jumpTo(max - 40);
    await tester.pump();

    final gesture = await grab(tester);
    for (var i = 0; i < 6; i++) {
      final before = controller.offset;
      final rowBefore = rowTop(tester, 30);
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump();
      expect(controller.offset, greaterThanOrEqualTo(before),
          reason: 'the step only ever moves toward its end');
      expect(rowTop(tester, 30), lessThanOrEqualTo(rowBefore + 0.01));
      expect(controller.offset,
          lessThanOrEqualTo(controller.position.maxScrollExtent + 0.01));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight,
        reason: 'the step ended at its end, so the bar is back');
  });

  testWidgets('scrolls the app makes by itself leave the bar alone',
      (tester) async {
    final controller = await open(tester);
    controller.jumpTo(600);
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);
    unawaited(controller.animateTo(900,
        duration: const Duration(milliseconds: 300), curve: Curves.linear));
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);

    await tester.drag(key('step'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(barShown(tester), 0);
    // The app scrolls back a little by itself (bringing a field into view).
    controller.jumpTo(controller.offset - 100);
    await tester.pumpAndSettle();
    expect(barShown(tester), 0,
        reason: 'bringing something into view does not show the bar');
    unawaited(controller.animateTo(controller.offset + 50,
        duration: const Duration(milliseconds: 200), curve: Curves.linear));
    await tester.pumpAndSettle();
    expect(barShown(tester), 0, reason: 'an app scroll does not show it');

    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight,
        reason: 'the top of a step always shows the bar');
  });

  testWidgets('a step that cannot scroll never hides the bar',
      (tester) async {
    await open(tester, rows: 4);
    await tester.drag(key('step'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);
  });

  testWidgets('a new step shows the bar again', (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barShown(tester), 0);

    await tester.pumpWidget(app(controller, resetKey: 2));
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);
  });

  testWidgets('a turned-off bar or a screen reader keeps the bar in view',
      (tester) async {
    await open(tester, enabled: false);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);

    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(app(controller, accessibleNavigation: true));
    await tester.pumpAndSettle();
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);
  });

  testWidgets('turning the bar off while it is hidden shows it',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barShown(tester), 0);

    await tester.pumpWidget(app(controller, enabled: false));
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);
  });

  testWidgets('scroll views inside the step do not move the bar',
      (tester) async {
    await open(tester, innerScroll: true);
    await tester.drag(key('inner'), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(barShown(tester), barHeight);
  });

  testWidgets('a bar that slid away is not announced', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.semantics.byLabel('Next'), findsOne);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('Next'), findsNothing);
    await tester.drag(key('step'), const Offset(0, 150));
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('Next'), findsOne);
    semantics.dispose();
  });

  testWidgets('closing the screen without scrolling is clean', (tester) async {
    await open(tester);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
