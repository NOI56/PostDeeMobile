import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'postdee_motion.dart';

/// Makes a control sink under the finger, like pressing a real button,
/// without replacing its gesture, keyboard, semantics, layout, focus or hit
/// target. The sink is paint-only and uses the shared press tokens in
/// [PostDeeMotion].
///
/// Where it comes from:
///
/// * Buttons with no fill or border ([TextButton], plain [IconButton])
///   sink on their own through the app theme ([PostDeePressTheme]); this
///   also covers buttons the framework builds, such as dialog actions and
///   the app bar back button.
/// * Controls that paint their own surface ([FilledButton],
///   [OutlinedButton], filled icon buttons, chips, tappable cards) are
///   wrapped in this widget at the call site, so the whole surface sinks.
///
/// It never doubles up: the outermost feedback wins and every press
/// feedback inside it stands down. A control that cannot be pressed does
/// not sink, and callers never need to say so: a directly wrapped button,
/// chip or ink well is read for its callbacks, and a disabled themed button
/// deeper inside reports itself on pointer down. [enabled] stays available
/// to switch the sink off for other reasons, which also mutes everything
/// inside.
///
/// The press starts on the raw pointer down (no tap delay), a quick tap
/// still reaches the full dip, and moving past touch slop (a scroll) lets
/// go at once. Reduced motion, a muted ticker or a backgrounded app show no
/// scale at all.
class PostDeePressFeedback extends StatelessWidget {
  const PostDeePressFeedback({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  /// Whether [child] itself can be pressed, read from its callbacks.
  static bool _accepts(Widget child) => switch (child) {
        ButtonStyleButton(:final enabled) => enabled,
        IconButton(:final onPressed, :final onLongPress) =>
          onPressed != null || onLongPress != null,
        DisabledChipAttributes(:final isEnabled) => isEnabled,
        PopupMenuButton(:final enabled) => enabled,
        InkResponse(:final onTap, :final onLongPress, :final onDoubleTap) =>
          onTap != null || onLongPress != null || onDoubleTap != null,
        _ => true,
      };

  @override
  Widget build(BuildContext context) => _PressSink(
        role: _PressRole.wrapper,
        enabled: enabled,
        accepts: _accepts(child),
        transformKey: const ValueKey('postdee-press-transform'),
        child: child,
      );
}

/// Button-theme builders that give every Material button the shared press
/// behaviour without a wrapper at the call site. `AppTheme` installs them as
/// [ButtonStyle.backgroundBuilder].
///
/// A theme builder sits inside the button's [Material], so it can scale the
/// button's content but never the fill or border the [Material] paints.
abstract final class PostDeePressTheme {
  /// For buttons with no fill or border: the content sinks. Inside a
  /// [PostDeePressFeedback] it stands down and the wrapper sinks instead.
  static Widget sinkContent(
          BuildContext context, Set<WidgetState> states, Widget? child) =>
      _PressSink(
        role: _PressRole.button,
        enabled: true,
        accepts: !states.contains(WidgetState.disabled),
        transformKey: const ValueKey('postdee-press-content-transform'),
        child: child ?? const SizedBox.shrink(),
      );

  /// For buttons that paint a fill or border: nothing scales here (the
  /// call-site [PostDeePressFeedback] sinks the whole button), but a
  /// disabled button tells that wrapper not to sink.
  static Widget reportDisabled(
          BuildContext context, Set<WidgetState> states, Widget? child) =>
      _PressSink(
        role: _PressRole.probe,
        enabled: true,
        accepts: !states.contains(WidgetState.disabled),
        child: child ?? const SizedBox.shrink(),
      );
}

enum _PressRole { wrapper, button, probe }

/// Pointer-down events that landed on a control that cannot be pressed.
/// The hit-test path is dispatched deepest first, so a button marks the
/// event before the wrapper around it reads it.
final Expando<bool> _blockedPresses = Expando<bool>('postdee-blocked-press');

PointerEvent _rootEvent(PointerEvent event) => event.original ?? event;

/// Marks a press feedback's subtree, so feedback inside it stands down.
class _PressScope extends InheritedWidget {
  const _PressScope({required super.child});

  @override
  bool updateShouldNotify(_PressScope oldWidget) => false;
}

/// The one press implementation behind the wrapper and the theme builders.
class _PressSink extends StatefulWidget {
  const _PressSink({
    required this.role,
    required this.enabled,
    required this.accepts,
    required this.child,
    this.transformKey,
  });

  final _PressRole role;

  /// False switches motion off at once, for this subtree too.
  final bool enabled;

  /// False when the control cannot be pressed: no new press starts and a
  /// running one rises normally.
  final bool accepts;
  final Key? transformKey;
  final Widget child;

  @override
  State<_PressSink> createState() => _PressSinkState();
}

class _PressSinkState extends State<_PressSink>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _scale = ValueNotifier<double>(1);
  AnimationController? _controller;
  int? _pointer;
  Offset _origin = Offset.zero;
  double _slop = kTouchSlop;
  bool _releaseWhenDown = false;
  bool _observing = false;
  bool _standsDown = false;
  bool _reduceMotion = false;
  bool _tickerEnabled = true;
  int _serial = 0;

  bool get _sinks => widget.role != _PressRole.probe && !_standsDown;

  bool get _resumed {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  bool get _motionAllowed =>
      widget.enabled && _tickerEnabled && !_reduceMotion && _resumed;

  AnimationController get _ensureController {
    final existing = _controller;
    if (existing != null) return existing;
    final created = AnimationController(
      vsync: this,
      lowerBound: PostDeeMotion.pressScale,
      upperBound: 1,
      value: 1,
    );
    created.addListener(() => _scale.value = created.value);
    return _controller = created;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _standsDown =
        context.getElementForInheritedWidgetOfExactType<_PressScope>() != null;
    if (widget.role == _PressRole.probe) return;
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant _PressSink oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
    if (widget.accepts) return;
    // The control was just disabled, often by its own tap: rise normally.
    if (_pointer != null) {
      _release(_pointer!, immediate: true);
    } else if (_releaseWhenDown) {
      _rise();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _syncMotion();

  void _observe(bool observe) {
    if (observe == _observing) return;
    _observing = observe;
    if (observe) {
      WidgetsBinding.instance.addObserver(this);
    } else {
      WidgetsBinding.instance.removeObserver(this);
    }
  }

  void _syncMotion() {
    if (!_motionAllowed) _settle();
  }

  /// Finishes the visual at once. A muted ticker alone would keep a partial
  /// press and replay it on resume.
  void _settle() {
    _pointer = null;
    _releaseWhenDown = false;
    _serial++;
    _controller?.stop();
    _controller?.value = 1;
    _scale.value = 1;
    _observe(false);
  }

  void _down(PointerDownEvent event) {
    final root = _rootEvent(event);
    if (!widget.enabled || !widget.accepts) {
      // Whatever wraps this control must not sink for it either.
      _blockedPresses[root] = true;
      return;
    }
    if (!_sinks || !mounted || _pointer != null) return;
    if (_blockedPresses[root] ?? false) return;
    if (!_motionAllowed) return;
    _pointer = event.pointer;
    _origin = event.position;
    _slop = computeHitSlop(event.kind,
        context.getInheritedWidgetOfExactType<MediaQuery>()?.data.gestureSettings);
    _releaseWhenDown = false;
    _observe(true);
    final serial = ++_serial;
    _ensureController
        .animateTo(PostDeeMotion.pressScale,
            duration: PostDeeMotion.pressDown, curve: PostDeeMotion.press)
        .whenCompleteOrCancel(() {
      if (mounted && serial == _serial && _releaseWhenDown) _rise();
    });
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    // A scroll or drag starting on the control lets it go.
    if ((event.position - _origin).distance > _slop) {
      _release(event.pointer, immediate: true);
    }
  }

  void _release(int pointer, {bool immediate = false}) {
    if (!mounted || _pointer != pointer) return;
    _pointer = null;
    final controller = _controller;
    if (controller == null) return;
    if (!immediate &&
        widget.accepts &&
        controller.isAnimating &&
        controller.value > PostDeeMotion.pressScale) {
      // A quick tap: finish sinking first so the dip is visible.
      _releaseWhenDown = true;
      return;
    }
    _rise();
  }

  void _rise() {
    _releaseWhenDown = false;
    final controller = _controller;
    if (controller == null || !_motionAllowed) {
      _settle();
      return;
    }
    final serial = ++_serial;
    controller
        .animateTo(1, duration: PostDeeMotion.pressUp, curve: PostDeeMotion.press)
        .whenCompleteOrCancel(() {
      if (mounted && serial == _serial && _pointer == null) _observe(false);
    });
  }

  @override
  void dispose() {
    // Pointer release events can outlive a control removed while held.
    _pointer = null;
    _observe(false);
    _controller?.dispose();
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final probe = widget.role == _PressRole.probe;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: probe ? null : _move,
      onPointerUp: probe ? null : (event) => _release(event.pointer),
      onPointerCancel:
          probe ? null : (event) => _release(event.pointer, immediate: true),
      child: probe
          ? widget.child
          : ValueListenableBuilder<double>(
              valueListenable: _scale,
              child: _PressScope(child: widget.child),
              builder: (context, scale, child) => Transform.scale(
                key: widget.transformKey,
                scale: scale,
                transformHitTests: false,
                child: child,
              ),
            ),
    );
  }
}
