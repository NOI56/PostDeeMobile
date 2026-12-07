import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_spring_motion.dart';
import 'uploader_localizations.dart';
import 'video_trim_localizations.dart';

/// Shown over the create-post screen the first time an account picks a clip
/// that is too long for a connected channel (owner decision 2026-12-06). It
/// dims the screen and draws a copy of the long-clip actions box over the
/// real one, with an explanation of both actions beside it. Unlike the
/// caption guide it can be closed: "Got it" calls [onDismiss], and the
/// copy's own actions run as the caller wires them.
///
/// Fails open: while the real box is not on screen, nothing is drawn and
/// nothing is blocked.
///
/// Motion: the dim fades in and the explanation fades in while lifting about
/// 8 dp, once. No loop. With reduced motion everything shows settled.
class LongClipGuideLayer extends StatefulWidget {
  const LongClipGuideLayer({
    super.key,
    required this.link,
    required this.targetKey,
    required this.actions,
    required this.onDismiss,
  });

  /// Linked to a [CompositedTransformTarget] around the real box, so the
  /// copy follows it through the step's entrance and any scroll.
  final LayerLink link;

  /// The real box's subtree, used to bring it into view, take its width and
  /// place the explanation above or below it.
  final GlobalKey targetKey;

  /// The copy drawn over the real box, normally
  /// `LongClipActions(guideCopy: true, ...)`.
  final Widget actions;

  /// "Got it".
  final VoidCallback onDismiss;

  @override
  State<LongClipGuideLayer> createState() => _LongClipGuideLayerState();
}

/// Kept between a revealed box and the bottom edge of the list, so the box
/// does not touch the Back/Next bar: the same gap as above the length card.
const _revealGap = AppTheme.spaceMd;

/// Where the list holding [target] must scroll so all of it is inside the
/// list's viewport with [_revealGap] below it (if it is taller, its top
/// wins; at the end of the list the gap can be smaller); null when it
/// already is or cannot be measured.
double? longClipRevealOffset(BuildContext target) {
  final box = target.findRenderObject();
  final scrollable = Scrollable.maybeOf(target);
  if (box == null || !box.attached || scrollable == null) return null;
  final viewport = RenderAbstractViewport.maybeOf(box);
  final position = scrollable.position;
  if (viewport == null ||
      !position.hasPixels ||
      !position.hasContentDimensions) {
    return null;
  }
  final topAtTop = viewport.getOffsetToReveal(box, 0).offset;
  final bottomAtBottom =
      viewport.getOffsetToReveal(box, 1).offset + _revealGap;
  final pixels = position.pixels;
  final wanted = bottomAtBottom <= topAtTop
      ? pixels.clamp(bottomAtBottom, topAtTop)
      : topAtTop;
  final offset =
      wanted.clamp(position.minScrollExtent, position.maxScrollExtent);
  return (offset - pixels).abs() < 0.5 ? null : offset;
}

/// Whether [position] is moving under the seller's own drag or fling, not
/// a scroll the app makes (those leave the direction idle).
bool longClipSellerScrolling(ScrollPosition position) =>
    position.userScrollDirection != ScrollDirection.idle;

/// The scrim of the app's floating confirmation sheets and the caption guide.
const _scrim = Color(0x800A120E);
const _gap = AppTheme.spaceSm;
const _edge = AppTheme.spaceMd;

/// How far the explanation travels up into place as it fades in.
const _bubbleLift = 8.0;

class _LongClipGuideLayerState extends State<LongClipGuideLayer>
    with SingleTickerProviderStateMixin {
  final _contentKey = GlobalKey();
  late final AnimationController _entrance =
      AnimationController(vsync: this, duration: PostDeeMotion.stateChange);
  late final Animation<double> _entranceCurve =
      CurvedAnimation(parent: _entrance, curve: PostDeeMotion.enter);
  bool _entered = false;
  bool _ready = false;
  bool _bubbleAbove = false;
  double? _targetWidth;
  double _bubbleMaxHeight = double.infinity;

  @override
  void initState() {
    super.initState();
    _scheduleCheck();
  }

  @override
  void didUpdateWidget(covariant LongClipGuideLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleCheck();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  /// Plays the entrance once, the first time the guide is ready.
  void _syncMotion() {
    final allowed = postDeeMotionAllowed(context);
    if (_ready && !_entered) {
      _entered = true;
      if (allowed) {
        _entrance.forward(from: 0);
      } else {
        _entrance.value = 1;
      }
    } else if (!allowed && _entrance.isAnimating) {
      _entrance.value = 1;
    }
  }

  void _scheduleCheck() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _check())
      ..scheduleFrame();
  }

  void _check() {
    if (!mounted) return;
    final target = widget.targetKey.currentContext;
    final targetBox = target?.findRenderObject();
    final layerBox = context.findRenderObject();
    if (target == null ||
        targetBox is! RenderBox ||
        !targetBox.attached ||
        !targetBox.hasSize ||
        layerBox is! RenderBox ||
        !layerBox.hasSize) {
      if (_ready) {
        setState(() => _ready = false);
        _syncMotion();
      }
      return;
    }
    final width = targetBox.size.width;
    if (_targetWidth == null || (width - _targetWidth!).abs() > 0.5) {
      // The copy and the explanation take the box's width; measure the
      // explanation again once it is laid out at that width.
      setState(() => _targetWidth = width);
      _scheduleCheck();
      return;
    }
    // The barrier stops scrolling, so keep the box fully in view, also when
    // the step above it grows after the guide appeared (the post credits
    // arriving, 2026-12-06), and measure again once the list has moved.
    if (longClipRevealOffset(target) case final offset?) {
      Scrollable.of(target).position.jumpTo(offset);
      _scheduleCheck();
      return;
    }
    final topLeft = targetBox.localToGlobal(Offset.zero, ancestor: layerBox);
    final spaceAbove = topLeft.dy - _gap - _edge;
    final spaceBelow = layerBox.size.height -
        (topLeft.dy + targetBox.size.height) -
        _gap -
        _edge;
    final content = _contentKey.currentContext?.findRenderObject();
    // The content sits in a scroll view, so its size is its natural height.
    final natural = content is RenderBox && content.hasSize
        ? content.size.height + 2
        : 0.0;
    final above = natural > spaceBelow && spaceAbove > spaceBelow;
    final maxHeight = math.max(0.0, above ? spaceAbove : spaceBelow);
    if (!_ready ||
        above != _bubbleAbove ||
        (maxHeight - _bubbleMaxHeight).abs() > 0.5) {
      setState(() {
        _ready = true;
        _bubbleAbove = above;
        _bubbleMaxHeight = maxHeight;
      });
      _syncMotion();
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetWidth = _targetWidth;
    // Laid out from the first frame so it can be measured, but drawn and
    // tappable only once the real box is known to be on screen.
    return SizedBox.expand(
      child: Offstage(
        offstage: !_ready,
        child: BlockSemantics(
          child: Material(
            type: MaterialType.transparency,
            child: LayoutBuilder(builder: (context, constraints) {
              final width = math.max(
                  0.0, math.min(targetWidth ?? constraints.maxWidth,
                      constraints.maxWidth));
              return Stack(children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _entranceCurve,
                    builder: (context, _) => ModalBarrier(
                      key: const ValueKey('long-clip-guide-barrier'),
                      dismissible: false,
                      color: _scrim.withValues(
                          alpha: _scrim.a * _entranceCurve.value),
                    ),
                  ),
                ),
                CompositedTransformFollower(
                  link: widget.link,
                  showWhenUnlinked: false,
                  targetAnchor: _bubbleAbove
                      ? Alignment.topLeft
                      : Alignment.bottomLeft,
                  followerAnchor: _bubbleAbove
                      ? Alignment.bottomLeft
                      : Alignment.topLeft,
                  offset: Offset(0, _bubbleAbove ? -_gap : _gap),
                  child: SizedBox(
                    width: width,
                    child: AnimatedBuilder(
                      animation: _entranceCurve,
                      builder: (context, child) => Transform.translate(
                        offset: Offset(
                            0, _bubbleLift * (1 - _entranceCurve.value)),
                        child: PostDeeFade(
                          opacity: _entranceCurve.value,
                          child: child,
                        ),
                      ),
                      child: _bubble(context),
                    ),
                  ),
                ),
                // The copy sits exactly over the real box, at its width, and
                // takes taps from the first ready frame.
                if (targetWidth != null)
                  CompositedTransformFollower(
                    link: widget.link,
                    showWhenUnlinked: false,
                    child: SizedBox(width: width, child: widget.actions),
                  ),
              ]);
            }),
          ),
        ),
      ),
    );
  }

  Widget _option(BuildContext context, String name, String explanation) =>
      PostDeeBalancedWrap(child: Text.rich(
        TextSpan(children: [
          TextSpan(
            text: keepWordsTogether(name),
            style: AppTheme.bodyText.copyWith(
                fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
          ),
          const TextSpan(text: ' '),
          TextSpan(text: keepWordsTogether(explanation)),
        ]),
        style: AppTheme.bodyText.copyWith(color: AppTheme.textSecondary),
      ));

  Widget _bubble(BuildContext context) => Semantics(
        key: const ValueKey('long-clip-guide-bubble'),
        container: true,
        liveRegion: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: _bubbleMaxHeight),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: AppTheme.border),
            ),
            child: SingleChildScrollView(
              primary: false,
              child: Padding(
                key: _contentKey,
                padding: const EdgeInsets.all(AppTheme.spaceLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PostDeeBalancedWrap(child: Text(
                      keepWordsTogether(trimText(
                          context,
                          'คลิปยาวเกิน มี 2 ทางให้เลือก',
                          'Video too long? You have two options')),
                      key: const ValueKey('long-clip-guide-title'),
                      style: AppTheme.bodyStrong,
                    )),
                    const SizedBox(height: AppTheme.spaceSm),
                    _option(
                      context,
                      trimText(context, 'ตัดคลิปให้พอดี', 'Trim video to fit'),
                      trimText(
                          context,
                          'ตัดเหลือช่วงเดียวที่ยาวพอดีกับช่องทาง',
                          'Keeps one section that fits the channel.'),
                    ),
                    const SizedBox(height: AppTheme.spaceSm),
                    _option(
                      context,
                      uploaderText(
                          context, 'แบ่งเป็นหลายตอน', 'Split into parts'),
                      trimText(
                          context,
                          'แบ่งคลิปเป็นหลายคลิป แล้วตั้งโพสต์ครบทุกตอนในรอบเดียว',
                          'Cuts the video into parts and sets up a post for every part in one go.'),
                    ),
                    const SizedBox(height: AppTheme.spaceSm),
                    PostDeeBalancedWrap(child: Text(
                      keepWordsTogether(trimText(
                          context,
                          'ต้นฉบับยังอยู่เหมือนเดิม',
                          'Your original video stays as it is.')),
                      style: AppTheme.bodyText
                          .copyWith(color: AppTheme.textSecondary),
                    )),
                    const SizedBox(height: AppTheme.spaceXs),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        key: const ValueKey('long-clip-guide-dismiss'),
                        onPressed: widget.onDismiss,
                        child: PostDeeBalancedWrap(child: Text(
                            uploaderText(context, 'เข้าใจแล้ว', 'Got it'))),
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
