import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Builds the bar for a shrink amount from 0 (full size) to 1 (small).
typedef UploaderShrinkingFooterBuilder = Widget Function(
    BuildContext context, double collapse);

/// A create-post step with its Back/Next bar underneath.
///
/// The bar has two sizes. As soon as the seller scrolls a step toward its
/// end, it shrinks to its small size: its status line folds away and the
/// buttons get a little shorter, so the step gets more room while Back and
/// Next stay on screen. It stays small, also at the end of the step, until
/// the seller scrolls back toward the start; then it grows again straight
/// away. A short scroll is enough either way and the bar never stops half
/// way, so short scrolls back and forth never make it bounce.
///
/// Only the seller's own scrolling changes the bar. Scrolls the app makes by
/// itself (bringing a field into view, jumping to the top) leave it as it
/// is. The bar is at full size at the top of a step, on a new step, when the
/// step cannot scroll, and while a screen reader is on. A step too short to
/// keep scrolling once the bar is small keeps the full bar, so shrinking it
/// never leaves the seller without a way to scroll it back.
class UploaderShrinkingFooter extends StatefulWidget {
  const UploaderShrinkingFooter({
    super.key,
    required this.body,
    required this.footer,
    required this.scrollController,
    this.resetKey,
    this.enabled = true,
  });

  /// The step. Only its scroll view that uses [scrollController] changes
  /// the bar; other scroll views inside it (or beside it) do not.
  final Widget body;

  /// The bar under the step. Its height should change evenly with the
  /// shrink amount: that is how the bar learns how much shorter it gets.
  final UploaderShrinkingFooterBuilder footer;
  final ScrollController scrollController;

  /// Whenever this changes (a new step), the bar returns to full size.
  final Object? resetKey;

  /// When false the bar always stays at full size.
  final bool enabled;

  @override
  State<UploaderShrinkingFooter> createState() =>
      _UploaderShrinkingFooterState();
}

class _UploaderShrinkingFooterState extends State<UploaderShrinkingFooter>
    with SingleTickerProviderStateMixin {
  /// How far the seller has to scroll one way before the bar changes size,
  /// so a finger's jitter never flips it.
  static const _switchDistance = 16.0;

  /// How much shorter the small bar is until it has been measured: a little
  /// more than the real bar's change (about 41 px at normal text size).
  static const _defaultRange = 64.0;

  /// How much scrolling a step must keep once the bar is small, however
  /// small the header above gets. A shorter step keeps the full bar, because
  /// a step that can no longer scroll brings the bar back.
  static const _minScrollLeft = 48.0;

  /// The height of the step and the bar together, from the last layout.
  double? _totalHeight;

  // Created up front: a lazy controller would first be made in dispose()
  // when the step was never scrolled, and a ticker cannot start there.
  late final AnimationController _motion;
  double _from = 0;
  double _to = 0;

  /// How far the bar has shrunk: 0 is full size, 1 small. [_target] is the
  /// size it is on its way to.
  double _collapse = 0;
  double _target = 0;

  /// How far the seller has scrolled in one direction since it last
  /// changed: positive toward the step's end.
  double _travel = 0;

  /// The shrink amount the bar was last built with, and its measured sizes.
  double _builtCollapse = 0;
  double? _laidOutHeight;
  double? _expandedHeight;

  /// How many pixels shorter the bar is when small.
  double _range = _defaultRange;

  /// Whether the current scroll comes from the seller's finger: a drag and
  /// the fling after it.
  bool _sellerScrolling = false;
  bool _buildScheduled = false;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 200))
      ..addListener(_onMotionTick);
  }

  @override
  void didUpdateWidget(covariant UploaderShrinkingFooter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetKey != oldWidget.resetKey || !widget.enabled) {
      _motion.stop();
      _sellerScrolling = false;
      _travel = 0;
      _target = 0;
      _collapse = 0;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  bool get _active =>
      widget.enabled &&
      !(MediaQuery.maybeAccessibleNavigationOf(context) ?? false);

  bool get _motionAllowed =>
      TickerMode.valuesOf(context).enabled &&
      !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  void _setCollapse(double value) {
    final next = value.clamp(0.0, 1.0);
    if (next == _collapse) return;
    _collapse = next;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // A scroll event raised while the step is being laid out (a fling
      // ending because the step changed size): rebuild next frame.
      if (_buildScheduled) return;
      _buildScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _buildScheduled = false;
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  /// Sends the bar to full size (0) or small (1).
  void _moveTo(double target) {
    if (_target == target) return;
    _target = target;
    if (!_motionAllowed) {
      _motion.stop();
      _setCollapse(target);
      return;
    }
    _from = _collapse;
    _to = target;
    _motion.forward(from: 0);
  }

  void _onMotionTick() {
    final eased = Curves.easeOutCubic.transform(_motion.value);
    _setCollapse(lerpDouble(_from, _to, eased)!);
  }

  /// Whether [notification] comes from the step's own scroll view.
  bool _fromStep(BuildContext source, int depth) {
    if (depth != 0) return false;
    for (final position in widget.scrollController.positions) {
      if (identical(position.context.notificationContext, source)) {
        return true;
      }
    }
    return false;
  }

  bool _onScroll(ScrollNotification notification) {
    if (!_active ||
        notification.metrics.axis != Axis.vertical ||
        notification.context == null ||
        !_fromStep(notification.context!, notification.depth)) {
      return false;
    }
    final metrics = notification.metrics;
    if (notification is ScrollStartNotification) {
      _sellerScrolling = notification.dragDetails != null;
      _travel = 0;
    } else if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null) _sellerScrolling = true;
      if (metrics.pixels <= metrics.minScrollExtent) {
        // The top of a step, however it got there, has the full bar.
        _travel = 0;
        _moveTo(0);
      } else if (_sellerScrolling) {
        final delta = notification.scrollDelta ?? 0;
        // Springing back from past the end (an iPhone bounce, or the step
        // settling after the header above moved it) is not the seller
        // scrolling up.
        final fromPastEnd = metrics.pixels - delta > metrics.maxScrollExtent;
        if (delta > 0 || !fromPastEnd) _follow(delta, metrics);
      }
    } else if (notification is OverscrollNotification) {
      // Pushing on at the end still counts as scrolling down; pulling down
      // at the top (while the header above grows back) as scrolling up.
      if (_sellerScrolling) _follow(notification.overscroll, metrics);
    } else if (notification is ScrollEndNotification) {
      _sellerScrolling = false;
      _travel = 0;
    }
    return false;
  }

  void _follow(double delta, ScrollMetrics metrics) {
    if (delta == 0) return;
    if ((delta > 0) != (_travel > 0)) _travel = 0;
    _travel += delta;
    if (_travel >= _switchDistance) {
      if (_target != 1 && _canShrink(metrics)) _moveTo(1);
    } else if (_travel <= -_switchDistance) {
      _moveTo(0);
    }
  }

  /// Whether the step can still scroll with the small bar, even once the
  /// header above (which this bar does not know) has shrunk away entirely:
  /// its content must be taller than all the room above the small bar.
  bool _canShrink(ScrollMetrics metrics) {
    final total = _totalHeight;
    final expanded = _expandedHeight;
    if (total == null || expanded == null || !total.isFinite) return false;
    final content = metrics.maxScrollExtent -
        metrics.minScrollExtent +
        metrics.viewportDimension;
    final roomAboveSmallBar = total - (expanded - _range);
    return content - roomAboveSmallBar >= _minScrollLeft;
  }

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (!_active ||
        _target <= 0 ||
        !_fromStep(notification.context, notification.depth)) {
      return false;
    }
    final metrics = notification.metrics;
    // A step that got shorter than the screen cannot be scrolled to grow
    // the bar again, so grow it. (Being at the top is not enough: while the
    // header above shrinks, the step stays at its top as the seller drags.)
    if (metrics.maxScrollExtent <= metrics.minScrollExtent) {
      _travel = 0;
      _moveTo(0);
    }
    return false;
  }

  /// Runs during layout, before the step above is laid out.
  void _onFooterLayout(double height) {
    final previous = _laidOutHeight;
    _laidOutHeight = height;
    if (_builtCollapse == 0) {
      _expandedHeight = height;
    } else if (_builtCollapse >= 0.01 && _expandedHeight != null) {
      // The bar shrinks evenly, so any part way size tells how much shorter
      // the small bar is.
      final range = (_expandedHeight! - height) / _builtCollapse;
      if (range > 1) _range = range;
    }
    if (previous != null && height < previous) {
      _keepStepInRange(previous - height);
    }
  }

  /// The bar got [shrink] pixels shorter, so the step gets that much taller
  /// and can scroll that much less. A step near its end moves down with the
  /// bar instead of landing past its new end and springing back.
  void _keepStepInRange(double shrink) {
    final controller = widget.scrollController;
    if (controller.positions.length != 1) return;
    final position = controller.position;
    if (!position.hasPixels || !position.hasContentDimensions) return;
    // A step already past its end is springing back by itself and settles
    // at the new end. Moving it would keep the spring's speed and fling it
    // the other way, up to its top.
    if (position.pixels > position.maxScrollExtent) return;
    final newEnd = math.max(
        position.minScrollExtent, position.maxScrollExtent - shrink);
    if (position.pixels > newEnd) position.correctBy(newEnd - position.pixels);
  }

  @override
  Widget build(BuildContext context) {
    _builtCollapse = _active ? _collapse : 0;
    return LayoutBuilder(builder: (context, constraints) {
      _totalHeight = constraints.maxHeight;
      return _buildColumn(context);
    });
  }

  Widget _buildColumn(BuildContext context) {
    return Column(children: [
      Expanded(
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: _onMetrics,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.body,
          ),
        ),
      ),
      _FooterHeightReporter(
        onLayout: _onFooterLayout,
        child: widget.footer(context, _builtCollapse),
      ),
    ]);
  }
}

class _FooterHeightReporter extends SingleChildRenderObjectWidget {
  const _FooterHeightReporter({required this.onLayout, super.child});

  final ValueChanged<double> onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFooterHeightReporter(onLayout);

  @override
  void updateRenderObject(
      BuildContext context, _RenderFooterHeightReporter renderObject) {
    renderObject.onLayout = onLayout;
  }
}

class _RenderFooterHeightReporter extends RenderProxyBox {
  _RenderFooterHeightReporter(this.onLayout);

  ValueChanged<double> onLayout;

  @override
  void performLayout() {
    super.performLayout();
    onLayout(size.height);
  }
}

/// A part of the bar that folds away as the bar shrinks: its height closes
/// evenly from the bottom up and it has faded out by half way, so a closing
/// line never shows text cut in two. Screen readers still read it.
class UploaderShrinkingFooterFold extends StatelessWidget {
  const UploaderShrinkingFooterFold(
      {super.key, required this.collapse, required this.child});

  final double collapse;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final open = (1 - collapse).clamp(0.0, 1.0);
    // Always the same widgets, so the line keeps its state while it folds.
    return ClipRect(
      clipBehavior: open < 1 ? Clip.hardEdge : Clip.none,
      child: Align(
        alignment: AlignmentDirectional.topStart,
        heightFactor: open,
        child: Opacity(
          opacity: (1 - collapse * 2).clamp(0.0, 1.0),
          alwaysIncludeSemantics: true,
          child: child,
        ),
      ),
    );
  }
}
