import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_system_bars.dart';

/// Wraps the app so a branded splash shows briefly at cold start, then fades to
/// [child]. The splash continues seamlessly from the white Android system splash
/// (same white background + brand mark) and adds a light band sweeping across
/// the mark from left to right while the app warms up.
///
/// When [holdWhile] is true the splash stays after [minimumDuration] until it
/// turns false, so a saved sign-in that is still restoring never shows the
/// login screen first. A hold that lasts past [slowNoticeDelay] shows one line
/// saying sign-in is still running; once [holdOverdue] turns true a button
/// calls [onStopWaiting], which ends the hold.
class PostDeeSplashGate extends StatefulWidget {
  const PostDeeSplashGate({
    required this.child,
    super.key,
    this.minimumDuration = const Duration(milliseconds: 1800),
    this.holdWhile,
    this.holdOverdue,
    this.onStopWaiting,
    this.slowNoticeDelay = const Duration(seconds: 5),
  });

  final Widget child;
  final Duration minimumDuration;
  final ValueListenable<bool>? holdWhile;
  final ValueListenable<bool>? holdOverdue;
  final VoidCallback? onStopWaiting;
  final Duration slowNoticeDelay;

  @override
  State<PostDeeSplashGate> createState() => _PostDeeSplashGateState();
}

class _PostDeeSplashGateState extends State<PostDeeSplashGate> {
  Timer? _timer;
  Timer? _slowNoticeTimer;
  bool _showSplash = true;
  bool _minimumElapsed = false;
  bool _slowNoticeDue = false;

  @override
  void initState() {
    super.initState();
    widget.holdWhile?.addListener(_updateSplash);
    widget.holdOverdue?.addListener(_handleOverdueChanged);
    _timer = Timer(widget.minimumDuration, () {
      _minimumElapsed = true;
      _updateSplash();
    });
    _slowNoticeTimer = Timer(widget.slowNoticeDelay, () {
      if (!mounted || !_showSplash) return;
      setState(() => _slowNoticeDue = true);
    });
  }

  @override
  void didUpdateWidget(PostDeeSplashGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.holdOverdue != widget.holdOverdue) {
      oldWidget.holdOverdue?.removeListener(_handleOverdueChanged);
      widget.holdOverdue?.addListener(_handleOverdueChanged);
    }
    if (oldWidget.holdWhile != widget.holdWhile) {
      oldWidget.holdWhile?.removeListener(_updateSplash);
      widget.holdWhile?.addListener(_updateSplash);
      _updateSplash();
    }
  }

  void _handleOverdueChanged() {
    if (mounted && _showSplash) setState(() {});
  }

  // Once the app is shown the splash never returns, even if a hold restarts.
  void _updateSplash() {
    if (!mounted || !_showSplash || !_minimumElapsed) return;
    if (widget.holdWhile?.value ?? false) return;
    setState(() => _showSplash = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _slowNoticeTimer?.cancel();
    widget.holdWhile?.removeListener(_updateSplash);
    widget.holdOverdue?.removeListener(_handleOverdueChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final holding = widget.holdWhile?.value ?? false;
    final overdue = holding &&
        widget.onStopWaiting != null &&
        (widget.holdOverdue?.value ?? false);
    final message = overdue
        ? postDeeText(
            context,
            'ยังเข้าสู่ระบบไม่เสร็จ รอต่อได้ หรือไปหน้าเข้าสู่ระบบ',
            'Still signing in. You can keep waiting or go to the sign-in screen.')
        : holding && _slowNoticeDue
            ? postDeeText(context, 'กำลังเข้าสู่ระบบ อินเทอร์เน็ตอาจช้า',
                'Signing in. The internet may be slow.')
            : null;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: _showSplash
          ? PostDeeSplashScreen(
              key: const ValueKey('postdee-splash'),
              message: message,
              actionLabel: overdue
                  ? postDeeText(context, 'ไปหน้าเข้าสู่ระบบ', 'Go to sign-in')
                  : null,
              onAction: overdue ? widget.onStopWaiting : null,
            )
          : KeyedSubtree(
              key: const ValueKey('postdee-app'),
              child: widget.child,
            ),
    );
  }
}

/// The branded loading look (white, brand mark with a light sweep). Also used
/// while a signed-in start waits on a short check, such as age confirmation.
/// An optional [message] (and a button for [onAction]) sits below the mark
/// without moving it.
class PostDeeSplashScreen extends StatefulWidget {
  const PostDeeSplashScreen({
    super.key,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<PostDeeSplashScreen> createState() => _SplashScreenState();
}

// Fixed colors: the splash is always white, whatever the app theme.
const _splashTextColor = Color(0xFF4B5563);
const _splashActionColor = Color(0xFF0E7A55);

class _SplashScreenState extends State<PostDeeSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final actionLabel = widget.actionLabel;
    final onAction = widget.onAction;
    // Match the white Android system splash and its colored brand mark for a
    // seamless hand-off regardless of the app's light/dark theme.
    return PostDeeSystemBars(
      navigationBarColor: Colors.white,
      lightBackground: true,
      child: ColoredBox(
      color: Colors.white,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: SizedBox(
              width: 176,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return ShaderMask(
                    blendMode: BlendMode.srcATop,
                    shaderCallback: (bounds) {
                      return LinearGradient(
                        // Slight diagonal so the streak reads like a glint of light.
                        begin: const Alignment(-1, -0.6),
                        end: const Alignment(1, 0.6),
                        colors: [
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: 1),
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: 0),
                        ],
                        stops: const [0.0, 0.40, 0.5, 0.60, 1.0],
                        transform: _SweepTransform(_controller.value),
                      ).createShader(bounds);
                    },
                    child: child,
                  );
                },
                child: Image.asset(
                  'assets/images/brand/postdee_mark.png',
                  key: const ValueKey('postdee-splash-mark'),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
          ),
          if (message != null)
            // Below the mark, so the mark never moves when the line appears.
            Align(
              alignment: const Alignment(0, 0.5),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    key: const ValueKey('postdee-splash-status'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _splashTextColor,
                          fontSize: AppTheme.fontLabel,
                          height: 1.45,
                        ),
                      ),
                      if (actionLabel != null && onAction != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: TextButton(
                            key: const ValueKey('postdee-splash-action'),
                            onPressed: onAction,
                            style: TextButton.styleFrom(
                              foregroundColor: _splashActionColor,
                              minimumSize: const Size(48, 48),
                            ),
                            child: Text(
                              actionLabel,
                              style: const TextStyle(
                                fontSize: AppTheme.fontBody,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ));
  }
}

/// Slides the highlight band from off the left edge to off the right edge as
/// [progress] goes 0 -> 1, so the sweep enters and exits cleanly each loop.
class _SweepTransform extends GradientTransform {
  const _SweepTransform(this.progress);

  final double progress;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * (progress * 2 - 1), 0, 0);
  }
}
