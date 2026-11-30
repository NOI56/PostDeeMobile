import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/uploader_shrinking_footer.dart';

/// The create-post Back/Next bar shrinks as soon as the seller scrolls a
/// step toward its end and stays small, also at the end, until they scroll
/// back up. Its buttons never leave the screen.
void main() {
  const screen = Size(360, 640);
  // The test bar: a 60 px status line that folds away above 40 px of
  // buttons, so it is 100 px at full size and 40 px when small.
  const fullHeight = 100.0;
  const smallHeight = 40.0;
  const lineHeight = 60.0;
  const rowHeight = 50.0;
  const lastRow = 39;

  Finder key(String value) => find.byKey(ValueKey(value));

  Widget app(
    ScrollController controller, {
    int rows = 40,
    Object? resetKey,
    bool enabled = true,
    bool accessibleNavigation = false,
    bool innerScroll = false,
    VoidCallback? onNext,
    ScrollPhysics? physics,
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
                physics: physics,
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
      VoidCallback? onNext,
      ScrollPhysics? physics}) async {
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
        onNext: onNext,
        physics: physics));
    await tester.pumpAndSettle();
    return controller;
  }

  double barHeight(WidgetTester tester) => tester.getSize(key('bar')).height;
  double statusOpacity(WidgetTester tester) => tester
      .widget<Opacity>(find.ancestor(
          of: key('status'), matching: find.byType(Opacity)))
      .opacity;

  /// Holds a finger on the step and moves it 2 px at a time, slowly so
  /// letting go never flings, until the step has scrolled [distance] from
  /// where it was: positive toward its end.
  Future<TestGesture> scrollBy(WidgetTester tester, ScrollController controller,
      double distance, {TestGesture? gesture}) async {
    final finger =
        gesture ?? await tester.startGesture(const Offset(180, 300));
    final start = controller.offset;
    var time = const Duration(seconds: 1);
    for (var i = 0; i < 400; i++) {
      final moved = controller.offset - start;
      if (distance > 0 ? moved >= distance : moved <= distance) break;
      time += const Duration(milliseconds: 100);
      await finger.moveBy(Offset(0, distance > 0 ? -2 : 2), timeStamp: time);
      await tester.pump();
    }
    return finger;
  }

  /// Lets the bar finish its 200 ms change, without settling anything else.
  Future<void> settleBar(WidgetTester tester) =>
      tester.pump(const Duration(milliseconds: 250));

  testWidgets('a short scroll down shrinks the bar, and it stays small',
      (tester) async {
    var taps = 0;
    final controller = await open(tester, onNext: () => taps++);
    expect(barHeight(tester), fullHeight);

    final gesture = await scrollBy(tester, controller, 10);
    await settleBar(tester);
    expect(barHeight(tester), fullHeight,
        reason: 'a jitter of a few pixels does not change the bar');

    await scrollBy(tester, controller, 10, gesture: gesture);
    await tester.pump(const Duration(milliseconds: 100));
    expect(barHeight(tester), inExclusiveRange(smallHeight, fullHeight),
        reason: 'the bar shrinks smoothly rather than jumping');
    await settleBar(tester);
    expect(barHeight(tester), smallHeight);
    expect(statusOpacity(tester), 0);
    expect(tester.getBottomLeft(key('bar')).dy, screen.height,
        reason: 'the small bar still sits on the screen bottom');

    await gesture.up(timeStamp: const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight,
        reason: 'letting go never brings it back by itself');
    expect(key('next').hitTestable(), findsOneWidget,
        reason: 'the small bar keeps its buttons');
    await tester.tap(key('next'));
    expect(taps, 1);
  });

  testWidgets('scrolling back up a little grows the bar again',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);

    final gesture = await scrollBy(tester, controller, -10);
    await settleBar(tester);
    expect(barHeight(tester), smallHeight,
        reason: 'a jitter back does not change it');
    await scrollBy(tester, controller, -10, gesture: gesture);
    await settleBar(tester);
    expect(barHeight(tester), fullHeight);
    expect(statusOpacity(tester), 1);

    // And down again while the same finger is still on the step.
    await scrollBy(tester, controller, 20, gesture: gesture);
    await settleBar(tester);
    expect(barHeight(tester), smallHeight);
    await gesture.up(timeStamp: const Duration(minutes: 1));
    await tester.pumpAndSettle();
  });

  testWidgets('the end of the step keeps the small bar', (tester) async {
    final controller = await open(tester);
    await tester.fling(key('step'), const Offset(0, -600), 3000);
    await tester.pumpAndSettle();
    await tester.fling(key('step'), const Offset(0, -2000), 4000);
    await tester.pumpAndSettle();

    expect(controller.offset, controller.position.maxScrollExtent);
    expect(barHeight(tester), smallHeight);
    expect(tester.getBottomLeft(key('row-$lastRow')).dy,
        closeTo(screen.height - smallHeight, 0.01),
        reason: 'the last row sits right above the small bar');

    // Pushing on at the end does not grow it either.
    await tester.drag(key('step'), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);
  });

  testWidgets('shrinking near the end moves the step down with the bar',
      (tester) async {
    final controller = await open(tester);
    controller.jumpTo(controller.position.maxScrollExtent - 10);
    await tester.pump();
    expect(barHeight(tester), fullHeight);

    final gesture = await tester.startGesture(const Offset(180, 300));
    var time = const Duration(seconds: 1);
    for (var i = 0; i < 30; i++) {
      time += const Duration(milliseconds: 100);
      await gesture.moveBy(const Offset(0, -2), timeStamp: time);
      await tester.pump(const Duration(milliseconds: 16));
      expect(controller.offset,
          lessThanOrEqualTo(controller.position.maxScrollExtent + 0.01),
          reason: 'the step never lands past its end and springs back');
    }
    await gesture.up(timeStamp: time);
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);
    expect(controller.offset, controller.position.maxScrollExtent);
    expect(tester.getBottomLeft(key('row-$lastRow')).dy,
        closeTo(screen.height - smallHeight, 0.01));
  });

  testWidgets('a step bouncing back from past its end stays at its end',
      (tester) async {
    // iPhone scrolling overshoots the end and springs back. The bar shrinks
    // meanwhile; nudging the step then would keep the spring's speed and
    // fling it all the way up.
    final controller = await open(tester,
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()));
    controller.jumpTo(controller.position.maxScrollExtent - 20);
    await tester.pump();
    expect(barHeight(tester), fullHeight);

    await tester.fling(key('step'), const Offset(0, -300), 6000);
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);
    expect(controller.offset,
        moreOrLessEquals(controller.position.maxScrollExtent, epsilon: 0.5));
  });

  testWidgets('a step too short to keep scrolling keeps the full bar',
      (tester) async {
    // 600 px of rows in a 540 px step: it scrolls 60 px with the full bar,
    // but would fit in the 600 px above the small bar, and a step that
    // cannot scroll could not bring the bar back.
    await open(tester, rows: 12);
    await tester.drag(key('step'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);

    await open(tester, rows: 4);
    await tester.drag(key('step'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight);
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
    unawaited(controller.animateTo(controller.offset - 50,
        duration: const Duration(milliseconds: 200), curve: Curves.linear));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight,
        reason: 'an app scroll does not change it');

    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(barHeight(tester), fullHeight,
        reason: 'the top of a step always has the full bar');
  });

  testWidgets('a step that stops being scrollable grows the bar',
      (tester) async {
    final controller = await open(tester);
    await tester.drag(key('step'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(barHeight(tester), smallHeight);

    // The step's content shrinks to less than a screen (a list collapses).
    await tester.pumpWidget(app(controller, rows: 4));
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

  testWidgets('the status line folds evenly and has faded by half way',
      (tester) async {
    Future<void> show(double collapse) => tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: UploaderShrinkingFooterFold(
              collapse: collapse,
              child: const SizedBox(
                  key: ValueKey('status'), height: 60, width: 100),
            ),
          ),
        ));
    final fold = find.byType(UploaderShrinkingFooterFold);
    await show(0);
    expect(tester.getSize(fold).height, 60);
    expect(statusOpacity(tester), 1);
    await show(0.25);
    expect(tester.getSize(fold).height, 45);
    expect(statusOpacity(tester), 0.5);
    await show(0.5);
    expect(tester.getSize(fold).height, 30);
    expect(statusOpacity(tester), 0);
    await show(1);
    expect(tester.getSize(fold).height, 0);
  });

  testWidgets('closing the screen without scrolling is clean', (tester) async {
    await open(tester);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
