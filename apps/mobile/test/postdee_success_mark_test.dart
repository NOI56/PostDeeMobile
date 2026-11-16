import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_success_mark.dart';

const _markKey = ValueKey('success-mark-under-test');
const _checkKey = ValueKey('success-check-under-test');
final _mark = find.byKey(_markKey);

double _scale(WidgetTester tester) => tester
    .widget<Transform>(
        find.descendant(of: _mark, matching: find.byType(Transform)).first)
    .transform
    .entry(0, 0);

double _drawn(WidgetTester tester) =>
    tester.widget<Align>(find.byKey(_checkKey)).widthFactor!;

Widget _app({
  double size = 96,
  bool animate = true,
  bool reduceMotion = false,
}) =>
    MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: Scaffold(
            body: Center(
              child: PostDeeSuccessMark(
                key: _markKey,
                size: size,
                animate: animate,
                checkKey: _checkKey,
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('the circle lands and the check draws itself once',
      (tester) async {
    await tester.pumpWidget(_app());
    expect(_scale(tester), closeTo(.6, 1e-9));
    expect(_drawn(tester), 0);

    await tester.pump(const Duration(milliseconds: 100));
    expect(_scale(tester), greaterThan(.6));
    expect(_scale(tester), lessThan(1.1));
    // The check waits 150 ms before it starts to draw.
    expect(_drawn(tester), 0);

    await tester.pump(const Duration(milliseconds: 150));
    expect(_drawn(tester), greaterThan(0));
    expect(_drawn(tester), lessThan(1));

    await tester.pumpAndSettle();
    expect(_scale(tester), 1);
    expect(_drawn(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);

    // A rebuild with the same state does not replay it.
    await tester.pumpWidget(_app());
    expect(_scale(tester), 1);
    expect(_drawn(tester), 1);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final reduceMotion in [false, true]) {
    testWidgets(
        '${reduceMotion ? 'reduced motion' : 'animate: false'} is settled on '
        'the first frame', (tester) async {
      await tester.pumpWidget(
          _app(animate: reduceMotion, reduceMotion: reduceMotion));
      expect(_scale(tester), 1);
      expect(_drawn(tester), 1);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('turning reduced motion on mid-way settles it at once',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 200));
    expect(_scale(tester), lessThan(1.2));
    await tester.pumpWidget(_app(reduceMotion: true));
    expect(_scale(tester), 1);
    expect(_drawn(tester), 1);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final size in [96.0, 64.0, 24.0]) {
    testWidgets('a ${size.toInt()} px mark keeps its size and scales the check',
        (tester) async {
      await tester.pumpWidget(_app(size: size));
      final first = tester.getSize(_mark);
      expect(first, Size.square(size));
      await tester.pump(const Duration(milliseconds: 220));
      expect(tester.getSize(_mark), first);
      await tester.pumpAndSettle();
      expect(tester.getSize(_mark), first);
      final icon = tester.widget<Icon>(
          find.descendant(of: _mark, matching: find.byType(Icon)));
      expect(icon.icon, Icons.check_rounded);
      expect(icon.size, closeTo(size * 54 / 96, 1e-9));
      expect(icon.color, AppTheme.accentCyanInk);
      final circle = tester.widget<Container>(
          find.descendant(of: _mark, matching: find.byType(Container)).first);
      expect((circle.decoration! as BoxDecoration).color, AppTheme.mint);
    });
  }

  testWidgets('screen readers do not read the decorative mark',
      (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    // The whole mark, circle and check, sits under one ExcludeSemantics.
    expect(
        find.descendant(
            of: _mark,
            matching: find.ancestor(
                of: find.byKey(_checkKey),
                matching: find.byType(ExcludeSemantics))),
        findsOneWidget);
    final circle =
        find.descendant(of: _mark, matching: find.byType(Container)).first;
    expect(
        find.ancestor(of: circle, matching: find.byType(ExcludeSemantics)),
        findsWidgets);
  });

  testWidgets('nothing runs after the mark is removed', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
