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
/// The bar works like the header above it. While the seller scrolls the step
/// toward its end, the bar shrinks with the finger to its small size: its
/// status line folds away and the buttons get a little shorter, so the step
/// gets more room while Back and Next stay on screen. Scrolling back toward
/// the start grows it again straight away. At the end of the step the bar
/// opens fully again, as if it were the step's last row: pushing past the
/// end grows it together with the content, and a scroll that stops at the
/// end opens it, so the status line is there where the seller finishes.
/// When the seller lets go half way, it settles on the nearer of the two
/// sizes.
///
/// Only the seller's own scrolling shrinks the bar. Scrolls the app makes by
/// itself (bringing a field into view, jumping to the top) leave it as it
/// is. The bar is always at full size at the top of a step, on a new step,
/// when the step cannot scroll, and while a screen reader is on.
class UploaderShrinkingFooter extends StatefulWidget {
  const UploaderShrinkingFooter({
    super.key,
    required this.body,
    required this.footer,
    required this.scrollController,
    this.resetKey,
    this.enabled = true,
  });

  /// The step. Only its scroll view that uses [scrollController] shrinks
  /// the bar; other scroll views inside it (or beside it) do not.
  final Widget body;

  /// The bar under the step. Its height must change evenly with the shrink
  /// amount, so the bar shrinks exactly as fast as the finger moves.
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
  /// How close to its end the step counts as being at the end.
  static const _endTolerance = 1.0;

  /// Scroll distance for a whole shrink until the bar has been measured part
  /// way, which happens on the first frame of the first scroll. It is longer
  /// than any real change in the bar's height, so that first frame never
  /// shrinks the bar faster than the finger moves.
  static const _defaultRange = 160.0;

  // Created up front: a lazy controller would first be made in dispose()
  // when the step was never scrolled, and a ticker cannot start there.
  late final AnimationController _settle;
  double _settleFrom = 0;
  double _settleTo = 0;

  /// How far the bar has shrunk: 0 is full size, 1 small.
  double _collapse = 0;

  /// The shrink amount the bar was last built and laid out with, and its
  /// measured sizes. The step's scroll metrics describe that layout, so a
  /// shrink that has not been laid out yet still has to come out of the
  /// room left.
  double _builtCollapse = 0;
  double _laidOutCollapse = 0;
  double? _laidOutHeight;
  double? _expandedHeight;

  /// How many pixels shorter the bar is when small.
  double _range = _defaultRange;

  /// While true, a growing bar keeps a step that is at its end at its end:
  /// the content rises with the bar, so the step's last row stays in view.
  bool _keepEnd = false;

  /// Whether the current scroll comes from the seller's finger: a drag and
  /// the fling after it.
  bool _sellerScrolling = false;
  bool _buildScheduled = false;

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 200))
      ..addListener(_onSettleTick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _keepEnd = false;
      });
  }

  @override
  void didUpdateWidget(covariant UploaderShrinkingFooter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetKey != oldWidget.resetKey || !widget.enabled) {
      _settle.stop();
      _keepEnd = false;
      _sellerScrolling = false;
      _collapse = 0;
    }
  }

  @override
  void dispose() {
    _settle.dispose();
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

  /// Changes the bar's height by [pixels]: positive shrinks it.
  void _shrinkBy(double pixels) => _setCollapse(_collapse + pixels / _range);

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
      // Only the seller's finger takes over a settling bar. A scroll the
      // step starts by itself, such as springing back to its end while the
      // header above settles, lets the bar finish.
      if (_sellerScrolling) {
        _settle.stop();
        _keepEnd = false;
      }
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (notification.dragDetails != null) _sellerScrolling = true;
      if (metrics.pixels <= metrics.minScrollExtent) {
        // The top of a step, however it got there, has the full bar.
        _settle.stop();
        _setCollapse(0);
      } else if (_sellerScrolling && delta != 0) {
        if (metrics.pixels > metrics.maxScrollExtent) {
          // Bouncing past the end: the content has already moved, so the
          // bar takes up that slack and the step stays at its end.
          _keepEnd = false;
          _shrinkBy(-(metrics.pixels - metrics.maxScrollExtent));
        } else if (delta > 0) {
          // Never shrink by more than the content left below the step's
          // bottom edge, so the taller step never has to jump back.
          final pending =
              math.max(0.0, (_collapse - _laidOutCollapse) * _range);
          final room = math.max(
              0.0, metrics.maxScrollExtent - metrics.pixels - pending);
          _shrinkBy(math.min(delta, room));
        } else {
          _shrinkBy(delta);
        }
      }
    } else if (notification is OverscrollNotification) {
      if (_sellerScrolling &&
          notification.overscroll > 0 &&
          metrics.pixels >= metrics.maxScrollExtent - _endTolerance &&
          _collapse > 0) {
        // Pushing past the end grows the bar with the content.
        _keepEnd = true;
        _shrinkBy(-notification.overscroll);
      } else if (_sellerScrolling &&
          notification.overscroll < 0 &&
          _collapse > 0) {
        // Pulling down at the top while the header above grows back: the
        // seller is scrolling up, so the bar grows too.
        _shrinkBy(notification.overscroll);
      }
    } else if (notification is ScrollEndNotification) {
      if (_sellerScrolling) _settleBar(metrics);
      _sellerScrolling = false;
    }
    return false;
  }

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (!_active ||
        _collapse <= 0 ||
        !_fromStep(notification.context, notification.depth)) {
      return false;
    }
    final metrics = notification.metrics;
    // A step that got shorter than the screen cannot be scrolled to grow
    // the bar again, so grow it. (Being at the top is not enough: while the
    // header above shrinks, the step stays at its top as the seller drags.)
    if (metrics.maxScrollExtent <= metrics.minScrollExtent) {
      _settle.stop();
      _keepEnd = false;
      _setCollapse(0);
    }
    return false;
  }

  void _settleBar(ScrollMetrics metrics) {
    if (_collapse <= 0) return;
    final atEnd = metrics.pixels >= metrics.maxScrollExtent - _endTolerance;
    if (!atEnd && _collapse >= 1) return;
    final room = math.max(0.0, metrics.maxScrollExtent - metrics.pixels);
    final shrink =
        !atEnd && _collapse >= 0.5 && (1 - _collapse) * _range <= room;
    _animateTo(shrink ? 1 : 0, keepEnd: atEnd);
  }

  void _animateTo(double target, {required bool keepEnd}) {
    _keepEnd = keepEnd;
    if (!_motionAllowed) {
      _setCollapse(target);
      return;
    }
    _settleFrom = _collapse;
    _settleTo = target;
    _settle.forward(from: 0);
  }

  void _onSettleTick() {
    final eased = Curves.easeOutCubic.transform(_settle.value);
    _setCollapse(lerpDouble(_settleFrom, _settleTo, eased)!);
  }

  /// Runs during layout, before the step above is laid out.
  void _onFooterLayout(double height) {
    final previous = _laidOutHeight;
    _laidOutHeight = height;
    _laidOutCollapse = _builtCollapse;
    if (_builtCollapse == 0) {
      _expandedHeight = height;
    } else if (_builtCollapse >= 0.01 && _expandedHeight != null) {
      // The bar shrinks evenly, so any part way size tells how much shorter
      // it gets: from then on it shrinks exactly as fast as the finger.
      final range = (_expandedHeight! - height) / _builtCollapse;
      if (range > 1) _range = range;
    }
    if (_keepEnd && previous != null && height > previous) {
      _keepStepAtEnd(height - previous);
    }
  }

  /// The bar grew by [grow] and the step shrank by the same amount. If the
  /// step was at its end, scroll it on by [grow] so it still is.
  void _keepStepAtEnd(double grow) {
    final controller = widget.scrollController;
    if (controller.positions.length != 1) return;
    final position = controller.position;
    if (!position.hasPixels ||
        !position.hasContentDimensions ||
        position.maxScrollExtent <= position.minScrollExtent ||
        position.pixels < position.maxScrollExtent - _endTolerance) {
      return;
    }
    position.correctBy(grow);
  }

  @override
  Widget build(BuildContext context) {
    _builtCollapse = _active ? _collapse : 0;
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
