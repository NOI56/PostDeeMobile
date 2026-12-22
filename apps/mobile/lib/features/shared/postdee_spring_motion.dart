import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// Springs for small moments of feedback, as stiffness and damping with a
/// mass of 1. The values come from the DesignBookmark motion tokens the
/// owner picked as a reference, so a check, a line or an icon lands the
/// same way the reference components do.
abstract final class PostDeeSprings {
  /// Landing on a value with one small overshoot.
  static const settle = SpringDescription(mass: 1, stiffness: 280, damping: 22);

  /// Larger moves, such as a line filling toward the current step.
  static const soft = SpringDescription(mass: 1, stiffness: 260, damping: 24);

  /// A notice card dropping into place from the top of the screen.
  static const drop = SpringDescription(mass: 1, stiffness: 210, damping: 22);

  /// An icon popping in when it is selected or finished.
  static const pop = SpringDescription(mass: 1, stiffness: 520, damping: 16);

  /// A check mark drawing itself.
  static const draw = SpringDescription(mass: 1, stiffness: 120, damping: 20);
}

/// Whether decorative motion may run at [context].
bool postDeeMotionAllowed(BuildContext context, {bool animate = true}) =>
    animate &&
    TickerMode.valuesOf(context).enabled &&
    !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);

typedef PostDeeSpringBuilder = Widget Function(
  BuildContext context,
  double value,
  Widget? child,
);

/// Builds with a value that springs toward [target].
///
/// With [initial] the value starts there on mount and springs in, otherwise
/// it starts at [target]. A later [target] springs from the value on screen.
/// Reduced motion, a muted ticker or [animate] set to false show [target]
/// at once and schedule no frames. At rest the value is exactly [target].
class PostDeeSpringValue extends StatefulWidget {
  const PostDeeSpringValue({
    super.key,
    required this.target,
    required this.builder,
    this.initial,
    this.initialVelocity = 0,
    this.delay = Duration.zero,
    this.spring = PostDeeSprings.settle,
    this.animate = true,
    this.child,
  });

  final double target;
  final double? initial;

  /// Velocity of the entrance, in value units per second.
  final double initialVelocity;

  /// How long the entrance holds [initial] before it moves.
  final Duration delay;
  final SpringDescription spring;
  final bool animate;
  final PostDeeSpringBuilder builder;
  final Widget? child;

  @override
  State<PostDeeSpringValue> createState() => _PostDeeSpringValueState();
}

class _PostDeeSpringValueState extends State<PostDeeSpringValue>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController.unbounded(vsync: this, value: widget.target);
  bool _entranceChecked = false;

  bool get _motionAllowed =>
      postDeeMotionAllowed(context, animate: widget.animate);

  double _shown(double restingTarget) =>
      _controller.isAnimating ? _controller.value : restingTarget;

  void _springTo(
    double target, {
    required double from,
    required double velocity,
    Duration delay = Duration.zero,
  }) {
    final spring = SpringSimulation(widget.spring, from, target, velocity);
    final holdSeconds = delay.inMicroseconds / Duration.microsecondsPerSecond;
    _controller.animateWith(holdSeconds > 0
        ? _HeldSimulation(holdSeconds: holdSeconds, start: from, then: spring)
        : spring);
  }

  void _finish() {
    _controller.stop();
    _controller.value = widget.target;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_entranceChecked) {
      _entranceChecked = true;
      final initial = widget.initial;
      if (initial != null && initial != widget.target && _motionAllowed) {
        _springTo(widget.target,
            from: initial,
            velocity: widget.initialVelocity,
            delay: widget.delay);
        return;
      }
    }
    if (!_motionAllowed) _finish();
  }

  @override
  void didUpdateWidget(covariant PostDeeSpringValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_motionAllowed) {
      _finish();
    } else if (widget.target != oldWidget.target) {
      final velocity = _controller.isAnimating ? _controller.velocity : 0.0;
      _springTo(widget.target,
          from: _shown(oldWidget.target), velocity: velocity);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) =>
            widget.builder(context, _shown(widget.target), child),
      );
}

/// Pops [child] in with one small overshoot when it first appears, the way
/// a finished step or a copied check lands in the reference components.
class PostDeeSpringPop extends StatelessWidget {
  const PostDeeSpringPop({
    super.key,
    required this.child,
    this.animate = true,
    this.from = .7,
  });

  final Widget child;
  final bool animate;
  final double from;

  @override
  Widget build(BuildContext context) => PostDeeSpringValue(
        initial: from,
        target: 1,
        initialVelocity: 6,
        spring: PostDeeSprings.pop,
        animate: animate,
        builder: (context, scale, child) => Transform.scale(
          scale: scale,
          transformHitTests: false,
          child: child,
        ),
        child: child,
      );
}

/// Holds [start] for [holdSeconds], then runs [then].
class _HeldSimulation extends Simulation {
  _HeldSimulation({
    required this.holdSeconds,
    required this.start,
    required this.then,
  });

  final double holdSeconds;
  final double start;
  final Simulation then;

  @override
  double x(double time) =>
      time < holdSeconds ? start : then.x(time - holdSeconds);

  @override
  double dx(double time) => time < holdSeconds ? 0 : then.dx(time - holdSeconds);

  @override
  bool isDone(double time) =>
      time >= holdSeconds && then.isDone(time - holdSeconds);
}
