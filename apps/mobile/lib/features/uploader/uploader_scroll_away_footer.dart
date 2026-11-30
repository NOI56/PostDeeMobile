import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// A create-post step with its Back/Next bar underneath.
///
/// While the seller scrolls the step toward its end, the bar slides down off
/// the screen with the finger, so the step gets the whole height. Scrolling
/// back toward the start brings it up again straight away. At the end of the
/// step the bar comes back as if it were the step's last row: pushing past
/// the end lifts it into view together with the content, and a scroll that
/// stops at the end shows it, so Next is there where the seller finishes.
/// When the seller lets go with the bar part way, it settles on the nearer
/// of shown and hidden.
///
/// Only the seller's own scrolling hides the bar. Scrolls the app makes by
/// itself (bringing a field into view, jumping to the top) leave it where it
/// is. The bar is always shown at the top of a step, on a new step, when the
/// step cannot scroll, and while a screen reader is on.
class UploaderScrollAwayFooter extends StatefulWidget {
  const UploaderScrollAwayFooter({
    super.key,
    required this.body,
    required this.footer,
    required this.scrollController,
    this.resetKey,
    this.enabled = true,
  });

  /// The step. Only its scroll view that uses [scrollController] moves the
  /// bar; other scroll views inside it (or beside it) do not.
  final Widget body;

  /// The bar under the step.
  final Widget footer;
  final ScrollController scrollController;

  /// Whenever this changes (a new step), the bar is shown again.
  final Object? resetKey;

  /// When false the bar always stays in view.
  final bool enabled;

  @override
  State<UploaderScrollAwayFooter> createState() =>
      _UploaderScrollAwayFooterState();
}

class _UploaderScrollAwayFooterState extends State<UploaderScrollAwayFooter>
    with SingleTickerProviderStateMixin {
  /// How close to its end the step counts as being at the end.
  static const _endTolerance = 1.0;

  // Created up front: a lazy controller would first be made in dispose()
  // when the step was never scrolled, and a ticker cannot start there.
  late final AnimationController _settle;
  double _settleFrom = 0;
  double _settleTo = 0;

  /// How much of the bar is below the screen edge, in logical pixels.
  double _hidden = 0;

  /// The bar's full height and how much of it was hidden at the last
  /// layout. The step's scroll metrics describe that layout, so a hide that
  /// has not been laid out yet still has to come out of the room left.
  double? _fullHeight;
  double? _laidOutVisible;
  double _laidOutHidden = 0;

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
  void didUpdateWidget(covariant UploaderScrollAwayFooter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetKey != oldWidget.resetKey || !widget.enabled) {
      _showNow();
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

  void _showNow() {
    _settle.stop();
    _keepEnd = false;
    _sellerScrolling = false;
    _hidden = 0;
  }

  void _setHidden(double value) {
    final next = value.clamp(0.0, _fullHeight ?? double.infinity);
    if (next == _hidden) return;
    _hidden = next;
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
        // The top of a step, however it got there, shows the bar.
        _settle.stop();
        _setHidden(0);
      } else if (_sellerScrolling && delta != 0) {
        if (metrics.pixels > metrics.maxScrollExtent) {
          // Bouncing past the end: the content has already moved, so the
          // bar takes up that slack and the step stays at its end.
          _keepEnd = false;
          _setHidden(_hidden - (metrics.pixels - metrics.maxScrollExtent));
        } else if (delta > 0) {
          // Never hide more than the content left below the step's bottom
          // edge, so the taller step never has to jump back.
          final pending = math.max(0.0, _hidden - _laidOutHidden);
          final room = math.max(
              0.0, metrics.maxScrollExtent - metrics.pixels - pending);
          _setHidden(_hidden + math.min(delta, room));
        } else {
          _setHidden(_hidden + delta);
        }
      }
    } else if (notification is OverscrollNotification) {
      if (_sellerScrolling &&
          notification.overscroll > 0 &&
          metrics.pixels >= metrics.maxScrollExtent - _endTolerance &&
          _hidden > 0) {
        // Pushing past the end lifts the bar into view with the content.
        _keepEnd = true;
        _setHidden(_hidden - notification.overscroll);
      } else if (_sellerScrolling &&
          notification.overscroll < 0 &&
          _hidden > 0) {
        // Pulling down at the top while the header above grows back: the
        // seller is scrolling up, so the bar comes back too.
        _setHidden(_hidden + notification.overscroll);
      }
    } else if (notification is ScrollEndNotification) {
      if (_sellerScrolling) _settleBar(metrics);
      _sellerScrolling = false;
    }
    return false;
  }

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (!_active ||
        _hidden <= 0 ||
        !_fromStep(notification.context, notification.depth)) {
      return false;
    }
    final metrics = notification.metrics;
    // A step that got shorter than the screen cannot be scrolled to bring
    // the bar back, so show it. (Being at the top is not enough: while the
    // header above shrinks, the step stays at its top as the seller drags.)
    if (metrics.maxScrollExtent <= metrics.minScrollExtent) {
      _settle.stop();
      _keepEnd = false;
      _setHidden(0);
    }
    return false;
  }

  void _settleBar(ScrollMetrics metrics) {
    final full = _fullHeight;
    if (full == null || _hidden <= 0) return;
    final atEnd = metrics.pixels >= metrics.maxScrollExtent - _endTolerance;
    if (!atEnd && _hidden >= full) return;
    final room = math.max(0.0, metrics.maxScrollExtent - metrics.pixels);
    final hide = !atEnd && _hidden >= full / 2 && full - _hidden <= room;
    _animateTo(hide ? full : 0, keepEnd: atEnd);
  }

  void _animateTo(double target, {required bool keepEnd}) {
    _keepEnd = keepEnd;
    if (!_motionAllowed) {
      _setHidden(target);
      return;
    }
    _settleFrom = _hidden;
    _settleTo = target;
    _settle.forward(from: 0);
  }

  void _onSettleTick() {
    final eased = Curves.easeOutCubic.transform(_settle.value);
    _setHidden(lerpDouble(_settleFrom, _settleTo, eased)!);
  }

  /// Runs during layout, before the step above is laid out.
  void _onFooterLayout(double full, double visible) {
    _fullHeight = full;
    _laidOutHidden = full - visible;
    final previous = _laidOutVisible;
    _laidOutVisible = visible;
    if (_keepEnd && previous != null && visible > previous) {
      _keepStepAtEnd(visible - previous);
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
    final hidden = _active ? _hidden : 0.0;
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
      _ScrollAwayFooterBox(
        hidden: hidden,
        onLayout: _onFooterLayout,
        child: widget.footer,
      ),
    ]);
  }
}

/// Shows the top part of [child]: everything except the bottom [hidden]
/// pixels, which have slid below the screen edge. Only the shown part takes
/// space, paints and can be tapped.
class _ScrollAwayFooterBox extends SingleChildRenderObjectWidget {
  const _ScrollAwayFooterBox({
    required this.hidden,
    required this.onLayout,
    super.child,
  });

  final double hidden;

  /// Called during layout with the bar's full and shown heights.
  final void Function(double full, double visible) onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderScrollAwayFooterBox(hidden: hidden, onLayout: onLayout);

  @override
  void updateRenderObject(
      BuildContext context, _RenderScrollAwayFooterBox renderObject) {
    renderObject
      ..hidden = hidden
      ..onLayout = onLayout;
  }
}

class _RenderScrollAwayFooterBox extends RenderProxyBox {
  _RenderScrollAwayFooterBox({
    required double hidden,
    required this.onLayout,
  }) : _hidden = hidden;

  void Function(double full, double visible) onLayout;

  double _hidden;
  set hidden(double value) {
    if (value == _hidden) return;
    _hidden = value;
    markNeedsLayout();
    // The shown part, and whether there is one, decide what is announced.
    markNeedsSemanticsUpdate();
  }

  final _clipLayer = LayerHandle<ClipRectLayer>();

  bool get _clipped => child != null && size.height < child!.size.height;

  Size _shownSize(Size full) =>
      Size(full.width, full.height - _hidden.clamp(0.0, full.height));

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return constraints.constrain(_shownSize(child.getDryLayout(constraints)));
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      onLayout(0, 0);
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    size = constraints.constrain(_shownSize(child.size));
    onLayout(child.size.height, size.height);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) {
      _clipLayer.layer = null;
      return;
    }
    if (!_clipped) {
      _clipLayer.layer = null;
      super.paint(context, offset);
      return;
    }
    _clipLayer.layer = context.pushClipRect(
        needsCompositing, offset, Offset.zero & size, super.paint,
        oldLayer: _clipLayer.layer);
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) =>
      _clipped ? Offset.zero & size : null;

  @override
  Rect? describeSemanticsClip(RenderObject? child) =>
      _clipped ? Offset.zero & size : null;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    // A bar that has slid away completely is not announced.
    if (size.height > 0) super.visitChildrenForSemantics(visitor);
  }

  @override
  void dispose() {
    _clipLayer.layer = null;
    super.dispose();
  }
}
