import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_spring_motion.dart';

/// Shown over the create-post screen the first time an account reaches the
/// caption step (owner decision 2026-11-22). It dims the screen and puts one
/// copy of the AI caption settings button over the real one, so the seller
/// sees where language and writing style are set. Since 2026-12-21 (Codex
/// review, owner go-ahead) it can also be closed like the long-clip guide:
/// "Got it" calls [onDismiss], so a seller who wants to type the caption is
/// not made to open the settings first. Back still leaves the step; the
/// guide then comes back on the next visit until the button or "Got it" has
/// been tapped once.
///
/// Fails open: while the real button is not on screen, nothing is drawn and
/// nothing is blocked.
///
/// Motion (owner decision 2026-11-28): when the guide first shows, the dim
/// fades in and the explanation fades in while lifting about 8 dp, and two
/// rings pulse outward around the button copy for as long as the guide waits
/// for that one tap. The copy takes taps from its first frame; the rings are
/// paint-only. With reduced motion everything shows settled and still.
class CaptionSettingsGuideLayer extends StatefulWidget {
  const CaptionSettingsGuideLayer({
    super.key,
    required this.link,
    required this.targetKey,
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.dismissLabel,
    required this.onOpenSettings,
    required this.onDismiss,
  });

  /// Linked to a [CompositedTransformTarget] around the real button, so the
  /// copy follows it through the step's entrance and any scroll.
  final LayerLink link;

  /// The real button's subtree, used to bring it into view and to place the
  /// explanation above or below it.
  final GlobalKey targetKey;
  final String title;
  final String message;
  final String buttonLabel;

  /// "Got it", already in the interface language.
  final String dismissLabel;
  final VoidCallback onOpenSettings;

  /// Closes the guide for good without opening the settings.
  final VoidCallback onDismiss;

  @override
  State<CaptionSettingsGuideLayer> createState() =>
      _CaptionSettingsGuideLayerState();
}

/// The scrim of the app's floating confirmation sheets.
const _scrim = Color(0x800A120E);
const _gap = AppTheme.spaceSm;
const _edge = AppTheme.spaceMd;

/// How far the explanation travels up into place as it fades in.
const _bubbleLift = 8.0;

/// The button copy's size, and so where the rings start.
const _buttonSize = 52.0;

class _CaptionSettingsGuideLayerState extends State<CaptionSettingsGuideLayer>
    with TickerProviderStateMixin {
  final _contentKey = GlobalKey();
  late final AnimationController _entrance =
      AnimationController(vsync: this, duration: PostDeeMotion.stateChange);
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: PostDeeMotion.attentionPulse);
  late final Animation<double> _entranceCurve =
      CurvedAnimation(parent: _entrance, curve: PostDeeMotion.enter);
  bool _entered = false;
  bool _ready = false;
  bool _revealed = false;
  bool _bubbleAbove = false;
  double _bubbleMaxHeight = double.infinity;

  @override
  void initState() {
    super.initState();
    _scheduleCheck();
  }

  @override
  void didUpdateWidget(covariant CaptionSettingsGuideLayer oldWidget) {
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
    _pulse.dispose();
    super.dispose();
  }

  /// Plays the entrance once, the first time the guide is ready, and keeps the
  /// rings going only while the guide is drawn and motion is allowed.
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
    if (_ready && allowed) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else if (_pulse.isAnimating || _pulse.value != 0) {
      _pulse
        ..stop()
        ..value = 0;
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
    if (!_revealed) {
      // The barrier stops scrolling, so bring the button fully into view
      // first and measure again once the list has moved.
      _revealed = true;
      Scrollable.ensureVisible(target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      Scrollable.ensureVisible(target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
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
    // Laid out from the first frame so it can be measured, but drawn and
    // tappable only once the real button is known to be on screen.
    return SizedBox.expand(
      child: Offstage(
        offstage: !_ready,
        child: BlockSemantics(
          child: Material(
            type: MaterialType.transparency,
            child: LayoutBuilder(builder: (context, constraints) {
              final bubbleWidth = math.min(
                  340.0, math.max(0.0, constraints.maxWidth - 40));
              return Stack(children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _entranceCurve,
                    builder: (context, _) => ModalBarrier(
                      key: const ValueKey('caption-settings-guide-barrier'),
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
                      ? Alignment.topRight
                      : Alignment.bottomRight,
                  followerAnchor: _bubbleAbove
                      ? Alignment.bottomRight
                      : Alignment.topRight,
                  offset: Offset(0, _bubbleAbove ? -_gap : _gap),
                  child: SizedBox(
                    width: bubbleWidth,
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
                CompositedTransformFollower(
                  link: widget.link,
                  showWhenUnlinked: false,
                  targetAnchor: Alignment.center,
                  followerAnchor: Alignment.center,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: CustomPaint(
                            key: const ValueKey(
                                'caption-settings-guide-rings'),
                            painter: _GuideRingsPainter(
                                pulse: _pulse, entrance: _entranceCurve),
                          ),
                        ),
                      ),
                    ),
                    PostDeePressFeedback(
                      child: IconButton(
                        key: const ValueKey('caption-settings-guide-button'),
                        tooltip: widget.buttonLabel,
                        onPressed: _ready ? widget.onOpenSettings : null,
                        icon: const Icon(Icons.settings_outlined),
                        style: IconButton.styleFrom(
                          fixedSize: const Size.square(_buttonSize),
                          backgroundColor: AppTheme.glass,
                          foregroundColor: AppTheme.accentCyanInk,
                          side: const BorderSide(
                              color: AppTheme.selectedOutline, width: 2),
                        ),
                      ),
                    ),
                  ]),
                ),
              ]);
            }),
          ),
        ),
      ),
    );
  }

  Widget _bubble(BuildContext context) => Semantics(
        key: const ValueKey('caption-settings-guide-bubble'),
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
                    PostDeeBalancedWrap(child: Text(keepWordsTogether(widget.title),
                        key: const ValueKey('caption-settings-guide-title'),
                        style: AppTheme.bodyStrong)),
                    const SizedBox(height: AppTheme.spaceXs),
                    PostDeeBalancedWrap(child: Text(keepWordsTogether(widget.message),
                        key: const ValueKey('caption-settings-guide-message'),
                        style: AppTheme.bodyText
                            .copyWith(color: AppTheme.textSecondary))),
                    const SizedBox(height: AppTheme.spaceXs),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        key: const ValueKey('caption-settings-guide-dismiss'),
                        onPressed: _ready ? widget.onDismiss : null,
                        child: PostDeeBalancedWrap(
                            child: Text(widget.dismissLabel)),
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

/// Two rings, half a cycle apart, that start at the button copy's edge and
/// grow to about 1.5 times its size while fading out. Painted behind the
/// button and never hit-tested, so the button's size and target never change.
class _GuideRingsPainter extends CustomPainter {
  _GuideRingsPainter({required this.pulse, required this.entrance})
      : super(repaint: Listenable.merge([pulse, entrance]));

  final Animation<double> pulse;
  final Animation<double> entrance;

  static const _stroke = 2.0;
  static const _startOpacity = .8;
  static const _growth = .5;

  @override
  void paint(Canvas canvas, Size size) {
    if (!pulse.isAnimating) return;
    final center = size.center(Offset.zero);
    final edge = size.shortestSide / 2 + _stroke / 2;
    for (final offset in const [0.0, .5]) {
      final phase = Curves.easeOut.transform((pulse.value + offset) % 1);
      final opacity = _startOpacity * (1 - phase) * entrance.value;
      if (opacity <= 0) continue;
      canvas.drawCircle(
        center,
        edge * (1 + _growth * phase),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke
          ..color = AppTheme.accentCyan.withValues(alpha: opacity),
      );
    }
  }

  @override
  bool shouldRepaint(_GuideRingsPainter oldDelegate) =>
      oldDelegate.pulse != pulse || oldDelegate.entrance != entrance;
}
