import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_spring_motion.dart';

/// Shown while the AI helper is writing its answer: three dots pulsing one
/// after another inside a bubble shaped like the helper's own. It is a real
/// wait, so it loops while it is on screen, on one clock of
/// [PostDeeMotion.typingPulse]. The bubble never changes size. Screen readers
/// hear [label] instead of the dots. Reduced motion or a muted ticker shows
/// three still dots and schedules no frames.
class SupportTypingIndicator extends StatefulWidget {
  const SupportTypingIndicator({super.key, required this.label});

  final String label;

  @override
  State<SupportTypingIndicator> createState() => _SupportTypingIndicatorState();
}

class _SupportTypingIndicatorState extends State<SupportTypingIndicator>
    with SingleTickerProviderStateMixin {
  static const _dot = 7.0;
  static const _gap = 5.0;
  static const _rise = 2.0;

  /// Each dot starts its pulse this far into the cycle after the one before.
  static const _stagger = .18;

  /// The share of the cycle one dot's pulse takes; the rest it rests.
  static const _pulseShare = .55;
  static const _restAlpha = .3;
  static const _stillAlpha = .6;

  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: PostDeeMotion.typingPulse);
  var _moving = false;

  void _sync() {
    _moving = postDeeMotionAllowed(context);
    if (_moving) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant SupportTypingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// How far dot [index] is through its pulse at [cycle], from 0 (resting)
  /// to 1 (strongest).
  static double _strength(int index, double cycle) {
    final phase = (cycle - index * _stagger) % 1;
    if (phase >= _pulseShare) return 0;
    return math.sin(math.pi * phase / _pulseShare);
  }

  Widget _dots(Color color) => AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < 3; index++) ...[
              if (index > 0) const SizedBox(width: _gap),
              _buildDot(index, color),
            ],
          ],
        ),
      );

  Widget _buildDot(int index, Color color) {
    final strength = _moving ? _strength(index, _pulse.value) : null;
    final alpha = strength == null
        ? _stillAlpha
        : _restAlpha + (1 - _restAlpha) * strength;
    return Transform.translate(
      key: ValueKey('support-bot-typing-dot-$index'),
      offset: Offset(0, -_rise * (strength ?? 0)),
      transformHitTests: false,
      child: SizedBox.square(
        dimension: _dot,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color.withValues(alpha: alpha),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The same row and bubble as the helper's replies.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceXs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label: widget.label,
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppTheme.sel,
                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  border: Border.all(color: AppTheme.borderSoft),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
                  // Room for the rise above the dots, so nothing moves the box.
                  child: SizedBox(
                    height: _dot + 2 * _rise,
                    child: Center(child: _dots(AppTheme.accentCyanInk)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fades a new chat message in while it rises about 8 px into place, once.
///
/// Whether it plays is read from [play] when the row is first built only:
/// a rebuild, a re-sort or a later [play] never replays or stops it, and a
/// row built again later (scrolled back into view) simply shows. Reduced
/// motion or a muted ticker shows the message at once. It only paints, so
/// the list's layout and scroll extent never change.
class SupportMessageEntrance extends StatefulWidget {
  const SupportMessageEntrance({
    super.key,
    required this.play,
    required this.child,
    this.onPlayed,
  });

  final bool play;
  final Widget child;

  /// Called once when a row that plays is first built, so its caller can
  /// forget the message and a later build of the row does not play again.
  final VoidCallback? onPlayed;

  @override
  State<SupportMessageEntrance> createState() => _SupportMessageEntranceState();
}

class _SupportMessageEntranceState extends State<SupportMessageEntrance>
    with SingleTickerProviderStateMixin {
  static const _rise = 8.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PostDeeMotion.stateChange,
    value: 1,
  );
  var _checked = false;

  @override
  void initState() {
    super.initState();
    if (widget.play) widget.onPlayed?.call();
  }

  void _settle() {
    _controller.stop();
    _controller.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final allowed = postDeeMotionAllowed(context);
    if (!_checked) {
      _checked = true;
      if (widget.play && allowed) _controller.forward(from: 0);
      return;
    }
    if (!allowed) _settle();
  }

  @override
  void didUpdateWidget(covariant SupportMessageEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!postDeeMotionAllowed(context)) _settle();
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
        builder: (context, child) {
          final shown = PostDeeMotion.enter.transform(_controller.value);
          return PostDeeFade(
            opacity: shown,
            child: Transform.translate(
              offset: Offset(0, _rise * (1 - shown)),
              transformHitTests: false,
              child: child,
            ),
          );
        },
      );
}
