import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/shared/postdee_spring_motion.dart';

Widget _host(
  Widget child, {
  bool reducedMotion = false,
  bool tickerEnabled = true,
}) =>
    // A bare host, so the only frames scheduled are the spring's own.
    MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: TickerMode(
        enabled: tickerEnabled,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: child),
        ),
      ),
    );

class _Probe {
  final values = <double>[];
  double get last => values.last;

  Widget spring({
    required double target,
    double? initial,
    double initialVelocity = 0,
    Duration delay = Duration.zero,
    bool animate = true,
    SpringDescription spring = PostDeeSprings.settle,
  }) =>
      PostDeeSpringValue(
        key: const ValueKey('probe'),
        target: target,
        initial: initial,
        initialVelocity: initialVelocity,
        delay: delay,
        animate: animate,
        spring: spring,
        builder: (context, value, child) {
          values.add(value);
          return const SizedBox.square(dimension: 20);
        },
      );
}

void main() {
  testWidgets('an entrance pops past its target and lands exactly on it',
      (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(_host(probe.spring(
        initial: .7,
        target: 1,
        initialVelocity: 6,
        spring: PostDeeSprings.pop)));
    expect(probe.values.first, .7);

    for (var frame = 0; frame < 30; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(probe.values.reduce((a, b) => a > b ? a : b), greaterThan(1),
        reason: 'The pop spring overshoots once, like the reference.');

    await tester.pumpAndSettle();
    expect(probe.last, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a new target springs from the value already on screen',
      (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(_host(probe.spring(target: 0)));
    expect(probe.last, 0);
    expect(tester.binding.hasScheduledFrame, isFalse,
        reason: 'Without an initial value nothing animates on mount.');

    await tester.pumpWidget(_host(probe.spring(target: 1)));
    await tester.pump(const Duration(milliseconds: 60));
    expect(probe.last, allOf(greaterThan(0), lessThan(1)));

    await tester.pumpAndSettle();
    expect(probe.last, 1);

    await tester.pumpWidget(_host(probe.spring(target: 0)));
    await tester.pump(const Duration(milliseconds: 60));
    expect(probe.last, allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    expect(probe.last, 0);
  });

  testWidgets('a delay holds the starting value before the spring runs',
      (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(_host(probe.spring(
        initial: 0,
        target: 1,
        delay: const Duration(milliseconds: 150),
        spring: PostDeeSprings.draw)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(probe.last, 0);
    await tester.pump(const Duration(milliseconds: 150));
    expect(probe.last, greaterThan(0));
    await tester.pumpAndSettle();
    expect(probe.last, 1);
  });

  for (final mode in ['reduced', 'ticker', 'animate']) {
    testWidgets('blocked motion ($mode) shows the target without frames',
        (tester) async {
      final probe = _Probe();
      Widget blocked(double target) => _host(
            probe.spring(
                initial: mode == 'animate' ? null : 0,
                target: target,
                animate: mode != 'animate'),
            reducedMotion: mode == 'reduced',
            tickerEnabled: mode != 'ticker',
          );
      await tester.pumpWidget(blocked(1));
      expect(probe.last, 1);
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(blocked(0));
      expect(probe.last, 0);
      await tester.pump(const Duration(milliseconds: 16));
      expect(probe.last, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('motion that becomes blocked mid-flight finishes at once',
      (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(_host(probe.spring(target: 0)));
    await tester.pumpWidget(_host(probe.spring(target: 1)));
    await tester.pump(const Duration(milliseconds: 40));
    expect(probe.last, lessThan(1));

    await tester.pumpWidget(
        _host(probe.spring(target: 1), reducedMotion: true));
    expect(probe.last, 1);
    // The tick that ran before this build may have asked for one more frame;
    // after it nothing else is scheduled.
    await tester.pump();
    expect(probe.last, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
