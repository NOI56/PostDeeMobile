import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/uploader_shrinking_footer.dart';

/// The create-post Back/Next bar shrinks while the seller scrolls a step
/// toward its end, grows back as soon as they scroll up, and is at full size
/// at the end of the step. Its buttons never leave the screen.
void main() {
  const screen = Size(360, 640);
  // The test bar: a 60 px status line that folds away above 40 px of
  // buttons, so it is 100 px at full size and 40 px when small.
  const fullHeight = 100.0;
  const smallHeight = 40.0;
  const lineHeight = 60.0;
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
            body: UploaderShrinkingFooter(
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
              footer: (context, collapse) => Column(
                key: const ValueKey('bar'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  UploaderShrinkingFooterFold(
                    collapse: collapse,
                    child: const SizedBox(
                        key: ValueKey('status'),
                        height: lineHeight,
                        child: Text('Status')),
                  ),
                  SizedBox(
                    height: smallHeight,
                    child: Center(
                      child: TextButton(
                          key: const ValueKey('next'),
                          onPressed: onNext ?? () {},
                          child: const Text('Next')),
                    ),
                  ),
                ],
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

  double barHeight(WidgetTester tester) => tester.getSize(key('bar')).height;
  double stepHeight(WidgetTester tester) =>
      tester.getSize(key('step')).height;
  double rowTop(WidgetTester tester, int row) =>
      tester.getTopLeft(key('row-$row')).dy;
  double statusOpacity(WidgetTester tester) => tester
      .widget<Opacity>(find.ancestor(
          of: key('status'), matching: find.byType(Opacity)))
      .opacity;

  /// Starts a drag on the step and moves past the touch slop, so later
  /// moves scroll the step by exactly the finger's distance. The bar has
  /// measured how far it shrinks by then.
  Future<TestGesture> grab(WidgetTester tester) async {
    final gesture = await tester.startGesture(const Offset(180, 300));
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    return gesture;
  }

  testWidgets('scrolling toward the end shrinks the bar with the finger',
      (tester) async {
    var taps = 0;
    await open(tester, onNext: () => taps++);
    expect(barHeight(tester), fullHeight);
    expect(stepHeight(tester), screen.height - fullHeight);

    final gesture = await grab(tester);
    final rowBefore = rowTop(tester, 4);
    final barBefore = barHeight(tester);
    expect(barBefore, lessThan(fullHeight));
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();

    expect(rowTop(tester, 4), closeTo(rowBefore - 30, 0.01),
        reason: 'the content follows the finger one to one');
    expect(barHeight(tester), closeTo(barBefore - 30, 0.01),
        reason: 'the bar shrinks as far as the finger moved');
    expect(stepHeight(tester), closeTo(screen.height - barHeight(tester), 0.01),
        reason: 'the step takes the room the bar gave up');

    await gesture.moveBy(const Offset(0, -150));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);
    expect(stepHeight(tester), screen.height - smallHeight);
    expect(tester.getBottomLeft(key('bar')).dy, screen.height,
        reason: 'the small bar still sits on the screen bottom');
    expect(statusOpacity(tester), 0);

    expect(key('next').hitTestable(), findsOneWidget,
        reason: 'the small bar keeps its buttons');
    await tester.tap(key('next'));
    expect(taps, 1);
  });

  testWidgets('the status line folds evenly and has faded by half way',
      (tester) async {
    await open(tester);
    final gesture = await grab(tester);
    // A slow move, so letting go does not fling the step.
    await gesture.moveBy(const Offset(0, -6),
        timeStamp: const Duration(seconds: 1));
    await tester.pump();
    final shrunk = fullHeight - barHeight(tester);
    final collapse = shrunk / (fullHeight - smallHeight);
    expect(collapse, inExclusiveRange(0, 0.5));
    final fold = find.byType(UploaderShrinkingFooterFold);
    expect(tester.getSize(fold).height,
        closeTo(lineHeight * (1 - collapse), 0.01));
    expect(statusOpacity(tester), closeTo(1 - collapse * 2, 0.01));
    await gesture.up(timeStamp: const Duration(seconds: 1));
    await tester.pumpAndSettle();
  });

  testWidgets('letting go less than half way grows the bar back',
      (tester) async {
    await open(tester);
    final gesture = await grab(tester);
    // A slow move, so letting go does not fling the step.
    await gesture.moveBy(const Offset(0, -6),
        timeStamp: const Duration(seconds: 1));
    await tester.pump();
    expect(barHeight(tester), lessThan(fullHeight));
    expect(barHeight(tester),
        greaterThan((fullHeight + smallHeight) / 2));
    await gesture.up(timeStamp: const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
    expect(statusOpacity(tester), 1);
  });

  testWidgets('scrolling back up a little grows the bar back',
      (tester) async {
    var taps = 0;
    await open(tester, onNext: () => taps++);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);

    final gesture = await tester.startGesture(const Offset(180, 300));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    final heightAfterSlop = barHeight(tester);
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump();
    expect(barHeight(tester), closeTo(heightAfterSlop + 20, 0.01),
        reason: 'the bar grows with the finger');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);

    await tester.tap(key('next'));
    expect(taps, 1);
  });

  testWidgets('the end of the step opens the bar with the last row above it',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);

    await tester.fling(key('step'), const Offset(0, -600), 3000);
    await tester.pumpAndSettle();

    expect(barHeight(tester), fullHeight);
    expect(controller.offset, controller.position.maxScrollExtent);
    expect(tester.getBottomLeft(key('row-39')).dy,
        closeTo(screen.height - fullHeight, 0.01),
        reason: 'the last row sits right above the bar');
  });

  testWidgets('the step moving by itself does not stop the bar half way',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();

    // A short push past the end, then let go: the bar settles to full size.
    final gesture = await grab(tester);
    await gesture.moveBy(const Offset(0, -10),
        timeStamp: const Duration(seconds: 1));
    await tester.pump();
    await gesture.up(timeStamp: const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 40));
    expect(barHeight(tester), lessThan(fullHeight));

    // Meanwhile the step moves by itself, as it springs back to its end
    // when the header above settles on a phone.
    unawaited(controller.animateTo(controller.offset - 1,
        duration: const Duration(milliseconds: 50), curve: Curves.linear));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
  });

  testWidgets('pushing past the end grows the bar together with the content',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);
    // Scroll gently to the very end; the bar may grow part way.
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    expect(barHeight(tester), lessThan(fullHeight));

    final gesture = await grab(tester);
    final lastBottom = tester.getBottomLeft(key('row-39')).dy;
    final height = barHeight(tester);
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(barHeight(tester), closeTo(math.min(fullHeight, height + 20), 0.01));
    expect(tester.getBottomLeft(key('row-39')).dy,
        closeTo(screen.height - barHeight(tester), 0.01),
        reason: 'the last row rises with the bar');
    expect(lastBottom, greaterThanOrEqualTo(screen.height - height - 0.01));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
    expect(tester.getBottomLeft(key('row-39')).dy,
        closeTo(screen.height - fullHeight, 0.01));
  });

  testWidgets('shrinking the bar near the end never makes the step jump back',
      (tester) async {
    final controller = await open(tester);
    final max = controller.position.maxScrollExtent;
    controller.jumpTo(max - 30);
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
    expect(barHeight(tester), fullHeight,
        reason: 'the step ended at its end, so the bar is full size');
  });

  testWidgets('scrolls the app makes by itself leave the bar alone',
      (tester) async {
    final controller = await open(tester);
    controller.jumpTo(600);
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
    unawaited(controller.animateTo(900,
        duration: const Duration(milliseconds: 300), curve: Curves.linear));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);

    await tester.drag(key('step'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);
    // The app scrolls back a little by itself (bringing a field into view).
    controller.jumpTo(controller.offset - 100);
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight,
        reason: 'bringing something into view does not grow the bar');
    unawaited(controller.animateTo(controller.offset + 50,
        duration: const Duration(milliseconds: 200), curve: Curves.linear));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight,
        reason: 'an app scroll does not change it');

    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight,
        reason: 'the top of a step always has the full bar');
  });

  testWidgets('a step that cannot scroll never shrinks the bar',
      (tester) async {
    await open(tester, rows: 4);
    await tester.drag(key('step'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
  });

  testWidgets('a new step has the full bar again', (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);

    await tester.pumpWidget(app(controller, resetKey: 2));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
  });

  testWidgets('a turned-off bar or a screen reader keeps the full bar',
      (tester) async {
    await open(tester, enabled: false);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);

    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(app(controller, accessibleNavigation: true));
    await tester.pumpAndSettle();
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
  });

  testWidgets('turning the bar off while it is small grows it',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);

    await tester.pumpWidget(app(controller, enabled: false));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
  });

  testWidgets('scroll views inside the step do not change the bar',
      (tester) async {
    await open(tester, innerScroll: true);
    await tester.drag(key('inner'), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
  });

  testWidgets('the small bar still announces its button', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.semantics.byLabel('Next'), findsOne);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);
    expect(find.semantics.byLabel('Next'), findsOne);
    semantics.dispose();
  });

  testWidgets('closing the screen without scrolling is clean', (tester) async {
    await open(tester);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
