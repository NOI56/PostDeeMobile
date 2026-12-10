import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Builds the header for a collapse amount from 0 (full size) to 1 (small).
typedef UploaderCollapsingHeaderBuilder = Widget Function(
    BuildContext context, double collapse);

/// The create-post header above a scrolling step.
///
/// Scrolling the step toward its end shrinks the header and lifts it a
/// little, so the step gets more room. Scrolling back toward the start grows
/// it again straight away, the way a feed header behaves. While the seller
/// drags, the step content follows the finger one to one: the header takes
/// the part of the drag it uses to shrink or grow. The fling after a drag
/// keeps the same rule, so the content glides on at the pace the finger
/// left it instead of speeding up while the header changes (a friend of the
/// owner found that speed-up not smooth, 2026-12-10).
///
/// When the seller lets go part way, the header finishes changing the way
/// they were scrolling: small after a scroll down, full size after a scroll
/// up. It never turns back by itself (the owner found a header that grew
/// back after a short scroll down bouncy, 2026-12-01), and a finger's wobble
/// as it lifts does not count as turning back. That finish starts from
/// rest, because the step has stopped by then.
///
/// A step that fits on screen once the header is small stops scrolling, so
/// its scroll view should accept drags anyway
/// ([AlwaysScrollableScrollPhysics]): pulling it down grows the header.
class UploaderCollapsingHeader extends StatefulWidget {
  const UploaderCollapsingHeader({
    super.key,
    required this.header,
    required this.body,
    required this.scrollController,
    this.resetKey,
    this.enabled = true,
  });

  final UploaderCollapsingHeaderBuilder header;

  /// The step. Its own vertical scroll view must use [scrollController];
  /// scroll views nested inside it do not move the header.
  final Widget body;
  final ScrollController scrollController;

  /// Whenever this changes (a new step), the header returns to full size.
  final Object? resetKey;

  /// When false the header always stays at full size.
  final bool enabled;

  @override
  State<UploaderCollapsingHeader> createState() =>
      _UploaderCollapsingHeaderState();
}

class _UploaderCollapsingHeaderState extends State<UploaderCollapsingHeader>
    with SingleTickerProviderStateMixin {
  /// Scroll distance for a full collapse until the header has been measured
  /// part way, which happens on the first frame of the first scroll. It is
  /// longer than any real header change, so that first frame never moves
  /// the header faster than the finger.
  static const _defaultRange = 200.0;

  /// How far the seller has to scroll back the other way before a release
  /// finishes the header that way instead, so the small wobble of a lifting
  /// finger never turns the header back.
  static const _turnDistance = 8.0;

  // Created up front: a lazy controller would first be made in dispose()
  // when the step was never scrolled, and a ticker cannot start there.
  late final AnimationController _settle;
  double _collapse = 0;
  double _settleFrom = 0;
  double _settleTo = 0;

  /// Which way a release finishes the header in this gesture: positive to
  /// small, negative to full size, 0 before the seller has moved.
  double _heading = 0;

  /// How far the seller has scrolled one way since the last change of
  /// direction: positive toward the step's end.
  double _travel = 0;

  /// The collapse the header was last built with, and its measured sizes.
  double _builtCollapse = 0;
  double? _laidOutHeight;
  double? _expandedHeight;
  double _range = _defaultRange;

  /// What the seller moved since the last frame: how far the content should
  /// move toward the end (the finger's move during a drag, the fling's own
  /// move after it), and how far the step actually scrolled. The next header
  /// layout uses both so the content moves exactly that far, wherever the
  /// header's change in height comes from.
  bool _frameHasMove = false;
  double _frameMove = 0;
  double _frameScroll = 0;
  DragUpdateDetails? _lastDrag;

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 200))
      ..addListener(_onSettleTick);
  }

  @override
  void didUpdateWidget(covariant UploaderCollapsingHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetKey != oldWidget.resetKey || !widget.enabled) {
      _settle.stop();
      _collapse = 0;
      _heading = 0;
      _travel = 0;
      _clearFrameMove();
    }
  }

  void _clearFrameMove() {
    _frameMove = 0;
    _frameScroll = 0;
  }

  /// [scrollDelta] is how far this event scrolled the step; an overscroll
  /// event that comes with the same finger move adds nothing to the finger.
  void _recordDrag(DragUpdateDetails details, double scrollDelta) {
    var move = 0.0;
    if (!identical(details, _lastDrag)) {
      _lastDrag = details;
      // The step scrolls downward, so a finger moving up moves the content
      // toward the end.
      move = -(details.primaryDelta ?? details.delta.dy);
    }
    _recordMove(move, scrollDelta);
  }

  void _recordMove(double move, double scrollDelta) {
    _frameMove += move;
    _frameScroll += scrollDelta;
    if (!_frameHasMove) {
      _frameHasMove = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _frameHasMove = false;
        _clearFrameMove();
      });
    }
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  bool get _motionAllowed =>
      TickerMode.valuesOf(context).enabled &&
      !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  void _setCollapse(double value) {
    final next = value.clamp(0.0, 1.0);
    if (next == _collapse) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // A scroll event raised while the step is being laid out (a fling
      // ending because the step changed size): change the header next frame.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _setCollapse(value);
      });
      return;
    }
    setState(() => _collapse = next);
  }

  /// Whether the current scroll comes from the seller's finger: a drag and
  /// the fling after it. Scrolling the app does by itself (bringing a field
  /// into view, jumping to the top of a step) leaves the header alone, so
  /// whatever it brought into view stays where it was put.
  bool _sellerScrolling = false;

  bool _onScroll(ScrollNotification notification) {
    if (!widget.enabled ||
        notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final metrics = notification.metrics;
    final atStart = metrics.pixels <= metrics.minScrollExtent;
    if (notification is ScrollStartNotification) {
      _sellerScrolling = notification.dragDetails != null;
      // Only the seller's finger takes over a settling header; a scroll the
      // step starts by itself (springing back after the header changed the
      // step's height) lets it finish.
      if (_sellerScrolling) {
        // Caught mid-way, the header keeps heading where it was going until
        // the finger moves.
        _heading = _settle.isAnimating ? _settleTo - _settleFrom : 0;
        _travel = 0;
        _settle.stop();
      }
    } else if (notification is ScrollUpdateNotification) {
      final drag = notification.dragDetails;
      final delta = notification.scrollDelta ?? 0;
      if (drag != null) {
        _sellerScrolling = true;
        _recordDrag(drag, delta);
      }
      if (drag == null && atStart) {
        // A fling or a jump that reaches the top shows the whole header.
        _settle.stop();
        _setCollapse(0);
      } else if (delta != 0 && _sellerScrolling) {
        // The fling after a drag moves the content at its own pace, like
        // the finger before it: the header's change comes out of the
        // scroll instead of being added to it.
        if (drag == null) _recordMove(delta, delta);
        _follow(delta);
        _setCollapse(_collapse + delta / _range);
      }
    } else if (notification is OverscrollNotification) {
      final drag = notification.dragDetails;
      if (drag != null) {
        _recordDrag(drag, 0);
        _follow(notification.overscroll);
      }
      // Pulling down at the top grows a small header before anything else.
      // Pushing past the end never shrinks it, so a short step keeps its
      // full header.
      if (drag != null && notification.overscroll < 0 && atStart) {
        _setCollapse(_collapse + notification.overscroll / _range);
      }
    } else if (notification is ScrollEndNotification) {
      if (_sellerScrolling) _settleAfterScroll();
      _sellerScrolling = false;
    }
    return false;
  }

  /// Tracks which way the seller is scrolling: [delta] is positive toward
  /// the step's end. The first move of a gesture sets the way; turning back
  /// takes [_turnDistance].
  void _follow(double delta) {
    if (delta == 0) return;
    if ((delta > 0) != (_travel > 0)) _travel = 0;
    _travel += delta;
    if (_heading == 0 || _travel.abs() >= _turnDistance) {
      _heading = _travel.sign;
    }
  }

  void _settleAfterScroll() {
    if (_collapse <= 0 || _collapse >= 1) return;
    // Finish the way the seller was scrolling; never turn back.
    _animateTo(_heading < 0 ? 0.0 : 1.0);
  }

  void _animateTo(double target) {
    if (!_motionAllowed) {
      _setCollapse(target);
      return;
    }
    _settleFrom = _collapse;
    _settleTo = target;
    _settle.forward(from: 0);
  }

  void _onSettleTick() {
    // A finish starts once the step has stopped (a release without a fling,
    // or the end of one), so it eases in from rest rather than jumping
    // straight to full speed.
    final eased = Curves.fastOutSlowIn.transform(_settle.value);
    _setCollapse(lerpDouble(_settleFrom, _settleTo, eased)!);
  }

  /// Runs during layout, before the step below is laid out.
  void _onHeaderLayout(double height) {
    final previous = _laidOutHeight;
    _laidOutHeight = height;
    if (_frameHasMove && previous != null && height != previous) {
      // The content moves by the step's scroll plus the header's shrink.
      // Scroll the step by whatever makes that equal the seller's move.
      final shrink = previous - height;
      _moveStepBy(_frameMove - _frameScroll - shrink);
      _clearFrameMove();
    }
    if (_builtCollapse == 0) {
      _expandedHeight = height;
    } else if (_builtCollapse >= 0.01 && _expandedHeight != null) {
      // The header shrinks evenly, so any partly small size tells how far
      // the seller has to scroll for the whole change: then the header
      // shrinks exactly as fast as the finger moves.
      final range = (_expandedHeight! - height) / _builtCollapse;
      if (range > 24) _range = range;
    }
  }

  /// Scrolls the step by [change] during layout, never above its top.
  void _moveStepBy(double change) {
    final controller = widget.scrollController;
    if (controller.positions.length != 1) return;
    final position = controller.position;
    if (!position.hasPixels || !position.hasContentDimensions) return;
    final target =
        math.max(position.minScrollExtent, position.pixels + change);
    final correction = target - position.pixels;
    if (correction != 0) position.correctBy(correction);
  }

  @override
  Widget build(BuildContext context) {
    _builtCollapse = widget.enabled ? _collapse : 0;
    return Column(children: [
      _HeaderHeightReporter(
        onLayout: _onHeaderLayout,
        child: widget.header(context, _builtCollapse),
      ),
      Expanded(
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.body,
        ),
      ),
    ]);
  }
}

class _HeaderHeightReporter extends SingleChildRenderObjectWidget {
  const _HeaderHeightReporter({required this.onLayout, super.child});

  final ValueChanged<double> onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeaderHeightReporter(onLayout);

  @override
  void updateRenderObject(
      BuildContext context, _RenderHeaderHeightReporter renderObject) {
    renderObject.onLayout = onLayout;
  }
}

class _RenderHeaderHeightReporter extends RenderProxyBox {
  _RenderHeaderHeightReporter(this.onLayout);

  ValueChanged<double> onLayout;

  @override
  void performLayout() {
    super.performLayout();
    onLayout(size.height);
  }
}

/// The header's title row and its draft buttons.
///
/// At full size the buttons sit under the title, right-aligned on one row,
/// or one per row when they do not fit side by side (large text). As
/// [collapse] grows they rise into the title row's far end, the title gives
/// them room, and the space below closes, so a small header is a single row.
/// The buttons stay the same widgets throughout, so they keep working, and
/// the header's height changes evenly even when the buttons stop needing
/// two rows part way.
class UploaderHeaderTitleActions extends MultiChildRenderObjectWidget {
  UploaderHeaderTitleActions({
    super.key,
    required this.collapse,
    required Widget title,
    required List<Widget> actions,
    this.gap = 8,
    this.spacing = 8,
  }) : super(children: [title, ...actions]);

  final double collapse;

  /// Space between the title row and the buttons at full size.
  final double gap;

  /// Space between two buttons on the same row.
  final double spacing;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeaderTitleActions(
          collapse: collapse,
          gap: gap,
          spacing: spacing,
          textDirection: Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderHeaderTitleActions)
      ..collapse = collapse
      ..gap = gap
      ..spacing = spacing
      ..textDirection = Directionality.of(context);
  }
}

class _TitleActionsParentData extends ContainerBoxParentData<RenderBox> {}

typedef _ChildSizer = Size Function(RenderBox child, BoxConstraints constraints);

class _TitleActionsLayout {
  const _TitleActionsLayout(
      this.size, this.titleOffset, this.actionOffsets, this.stacked,
      this.actionsHeight);

  final Size size;
  final Offset titleOffset;
  final List<Offset> actionOffsets;

  /// Whether the buttons need one row each at this width.
  final bool stacked;

  /// The buttons' own height at full size for this layout.
  final double actionsHeight;
}

class _RenderHeaderTitleActions extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _TitleActionsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _TitleActionsParentData> {
  _RenderHeaderTitleActions({
    required double collapse,
    required double gap,
    required double spacing,
    required TextDirection textDirection,
  })  : _collapse = collapse,
        _gap = gap,
        _spacing = spacing,
        _textDirection = textDirection;

  double _collapse;
  set collapse(double value) {
    if (value == _collapse) return;
    _collapse = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  /// The full-size arrangement, kept while the header is collapsing so the
  /// buttons' narrowing labels never make the full-size end of the motion
  /// jump from two rows to one.
  bool? _fullStacked;
  double? _fullActionsHeight;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TitleActionsParentData) {
      child.parentData = _TitleActionsParentData();
    }
  }

  _TitleActionsLayout _layout(BoxConstraints constraints, _ChildSizer sizer) {
    final title = firstChild!;
    final actions = <RenderBox>[];
    for (var child = childAfter(title); child != null;
        child = childAfter(child)) {
      actions.add(child);
    }
    final sizes = [
      for (final action in actions)
        sizer(action, BoxConstraints(maxWidth: constraints.maxWidth)),
    ];
    final rowWidth = sizes.fold<double>(0, (sum, size) => sum + size.width) +
        _spacing * math.max(0, sizes.length - 1);
    final lineHeight =
        sizes.fold<double>(0, (tallest, size) => math.max(tallest, size.height));
    final width =
        constraints.maxWidth.isFinite ? constraints.maxWidth : rowWidth;

    final fitsNow = rowWidth <= width;
    final stacked = _collapse == 0 ? !fitsNow : (_fullStacked ?? !fitsNow);
    final stackHeight =
        sizes.fold<double>(0, (sum, size) => sum + size.height);
    final actionsHeight = stacked ? stackHeight : lineHeight;
    final fullActionsHeight = _collapse == 0
        ? actionsHeight
        : math.max(_fullActionsHeight ?? 0, actionsHeight);

    final reserve = (rowWidth + _gap) * _collapse;
    final titleWidth = math.max(0.0, width - reserve);
    final titleSize = sizer(title, BoxConstraints.tightFor(width: titleWidth));
    final rowHeight = math.max(titleSize.height, lineHeight);
    final height = lerpDouble(
        titleSize.height + _gap + fullActionsHeight, rowHeight, _collapse)!;

    final ltr = _textDirection == TextDirection.ltr;
    double fromEnd(double end, double childWidth) =>
        ltr ? width - end - childWidth : end;
    // Small header: one row at the title row's end, vertically centered.
    final small = List<Offset>.filled(sizes.length, Offset.zero);
    var rowEnd = 0.0;
    for (var index = sizes.length - 1; index >= 0; index--) {
      final size = sizes[index];
      small[index] =
          Offset(fromEnd(rowEnd, size.width), (rowHeight - size.height) / 2);
      rowEnd += size.width + _spacing;
    }
    // Full size: the same row under the title, or one row per button in
    // reading order.
    final fullTop = titleSize.height + _gap;
    var stackTop = fullTop;
    final offsets = <Offset>[];
    for (var index = 0; index < sizes.length; index++) {
      final size = sizes[index];
      final Offset full;
      if (stacked) {
        full = Offset(fromEnd(0, size.width), stackTop);
        stackTop += size.height;
      } else {
        full = Offset(
            small[index].dx, fullTop + (lineHeight - size.height) / 2);
      }
      offsets.add(Offset.lerp(full, small[index], _collapse)!);
    }
    return _TitleActionsLayout(
      constraints.constrain(Size(width, height)),
      Offset(ltr ? 0 : width - titleWidth,
          lerpDouble(0, (rowHeight - titleSize.height) / 2, _collapse)!),
      offsets,
      stacked,
      actionsHeight,
    );
  }

  @override
  void performLayout() {
    final layout = _layout(constraints, (child, childConstraints) {
      child.layout(childConstraints, parentUsesSize: true);
      return child.size;
    });
    size = layout.size;
    var index = -1;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      (child.parentData! as _TitleActionsParentData).offset =
          index < 0 ? layout.titleOffset : layout.actionOffsets[index];
      index++;
    }
    if (_collapse == 0) {
      _fullStacked = layout.stacked;
      _fullActionsHeight = layout.actionsHeight;
    }
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _layout(constraints,
              (child, childConstraints) => child.getDryLayout(childConstraints))
          .size;

  @override
  double computeMinIntrinsicWidth(double height) {
    var widest = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      widest = math.max(widest, child.getMinIntrinsicWidth(double.infinity));
    }
    return widest;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final title = firstChild!;
    var row = 0.0;
    for (var child = childAfter(title); child != null;
        child = childAfter(child)) {
      row += child.getMaxIntrinsicWidth(double.infinity) + _spacing;
    }
    return math.max(
        title.getMaxIntrinsicWidth(double.infinity), math.max(0, row - _spacing));
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// A button label that narrows and fades away as the header collapses,
/// leaving only the button's icon. Screen readers still read it.
class UploaderCollapsingLabel extends StatelessWidget {
  const UploaderCollapsingLabel(
      {super.key, required this.collapse, required this.child});

  final double collapse;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (collapse <= 0) return child;
    // The label is gone by half way, so a narrowing label never shows a
    // word cut in two.
    return ClipRect(
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: (1 - collapse).clamp(0.0, 1.0),
        child: Opacity(
            opacity: (1 - collapse * 2).clamp(0.0, 1.0),
            alwaysIncludeSemantics: true,
            child: child),
      ),
    );
  }
}
