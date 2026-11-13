import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'postdee_motion_tokens.dart';

/// Makes a control sink under the finger, like pressing a real button,
/// without replacing its gesture, keyboard, semantics, layout, focus or hit
/// target. The sink is paint-only and uses the shared press tokens in
/// [PostDeeMotion]: the control moves in by [PostDeeMotion.pressTravel]
/// along its longest side, so small controls sink deeper than wide ones
/// ([PostDeeMotion.pressDepthFor]). The depth is read from the laid-out size
/// when the finger lands; nothing is measured during build or at rest.
///
/// Where it comes from:
///
/// * Buttons with no fill or border ([TextButton], plain [IconButton])
///   sink on their own through the app theme ([PostDeePressTheme]); this
///   also covers buttons the framework builds, such as dialog actions and
///   the app bar back button. Their depth follows the button's own size.
/// * Controls that paint their own surface ([FilledButton],
///   [OutlinedButton], filled icon buttons, chips, tappable cards and rows)
///   are wrapped in this widget at the call site, so the whole surface sinks.
///
/// It never doubles up: one feedback sinks per press. Normally the
/// outermost wins and every feedback inside it stands down; when a separate
/// enabled tappable lies in between (a button on a tappable card or row),
/// the control under the finger sinks and the card does not. A control that cannot be pressed does
/// not sink, and callers never need to say so: a directly wrapped button,
/// chip or ink well is read for its callbacks, and a disabled themed button
/// deeper inside tells the feedback around it not to sink, unless an enabled
/// tappable (a card's ink well) sits in between and takes the tap. [enabled]
/// stays available to switch the sink off for other reasons, which also
/// mutes everything inside.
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
        ListTile(:final onTap, :final onLongPress, :final enabled) =>
          enabled && (onTap != null || onLongPress != null),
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
  /// For buttons with no fill or border: the content sinks, as deep as the
  /// button's own size gives. Inside a [PostDeePressFeedback] it stands down
  /// and the wrapper sinks instead.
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

/// Pointer-down events that landed on a control that cannot be pressed,
/// mapped to the one feedback that must not sink for them. The hit-test
/// path is dispatched deepest first, so the control marks the event before
/// the feedback around it reads it.
final Expando<Object> _blockedPresses = Expando<Object>('postdee-press-blocked');

PointerEvent _rootEvent(PointerEvent event) => event.original ?? event;

/// Whether [widget] is a tappable that would take a tap itself, so the
/// feedback around it should sink even when a disabled control inside it
/// was hit.
bool _isEnabledTappable(Widget widget) => switch (widget) {
      InkResponse(:final onTap, :final onLongPress, :final onDoubleTap) =>
        onTap != null || onLongPress != null || onDoubleTap != null,
      GestureDetector(:final onTap, :final onLongPress, :final onDoubleTap) =>
        onTap != null || onLongPress != null || onDoubleTap != null,
      _ => false,
    };

/// Marks a press feedback's subtree, so feedback inside it stands down.
class _PressScope extends InheritedWidget {
  const _PressScope({required this.owner, required super.child});

  final _PressSinkState owner;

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

  /// Press progress: 0 at rest, 1 fully sunk to [_depth].
  AnimationController? _controller;
  double _depth = PostDeeMotion.pressShallowest;
  int? _pointer;
  Offset _origin = Offset.zero;
  double _slop = kTouchSlop;
  bool _releaseWhenDown = false;
  bool _observing = false;
  bool _standsDown = false;
  bool _reduceMotion = false;
  bool _tickerEnabled = true;
  int _serial = 0;

  bool get _resumed {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  bool get _motionAllowed =>
      widget.enabled && _tickerEnabled && !_reduceMotion && _resumed;

  AnimationController get _ensureController {
    final existing = _controller;
    if (existing != null) return existing;
    final created = AnimationController(vsync: this);
    created.addListener(
        () => _scale.value = 1 - created.value * (1 - _depth));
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
    _controller?.value = 0;
    _scale.value = 1;
    _observe(false);
  }

  /// Finds the active feedback around this control, and whether an enabled
  /// tappable sits in between. Such a tappable (a card's or a row's ink
  /// well) is a separate control from this one: the finger is on this
  /// control, not on that one. Theme-level sinks start above their own
  /// button, so the button's own ink well does not count.
  (_PressSinkState?, bool) _surroundingFeedback() {
    _PressSinkState? owner;
    var crossesTappable = false;
    var insideOwnButton = widget.role != _PressRole.wrapper;
    context.visitAncestorElements((element) {
      final ancestor = element.widget;
      if (insideOwnButton) {
        if (ancestor is ButtonStyleButton) insideOwnButton = false;
        return true;
      }
      if (ancestor is _PressScope) {
        // Feedback that stands down is not the one that would sink.
        if (ancestor.owner._standsDown) return true;
        owner = ancestor.owner;
        return false;
      }
      if (_isEnabledTappable(ancestor)) crossesTappable = true;
      return true;
    });
    return (owner, crossesTappable);
  }

  void _down(PointerDownEvent event) {
    final root = _rootEvent(event);
    if (!widget.enabled || !widget.accepts) {
      // This control cannot be pressed: the feedback around it must not
      // sink either, unless a tappable in between takes the tap.
      final (owner, crossesTappable) = _surroundingFeedback();
      if (owner != null && !crossesTappable) _blockedPresses[root] = owner;
      return;
    }
    if (widget.role == _PressRole.probe || !mounted || _pointer != null) {
      return;
    }
    if (identical(_blockedPresses[root], this)) return;
    if (_standsDown) {
      // Normally the outer feedback is this control's own wrapper and sinks
      // for it. When a separate tappable lies in between (a button on a
      // card), this control is what the finger is on: it sinks, the outer
      // one does not.
      final (owner, crossesTappable) = _surroundingFeedback();
      if (owner == null || !crossesTappable) return;
      _blockedPresses[root] = owner;
    }
    if (!_motionAllowed) return;
    final box = context.findRenderObject();
    _depth = PostDeeMotion.pressDepthFor(
        box is RenderBox && box.hasSize ? box.size : Size.zero);
    _pointer = event.pointer;
    _origin = event.position;
    _slop = computeHitSlop(event.kind,
        context.getInheritedWidgetOfExactType<MediaQuery>()?.data.gestureSettings);
    _releaseWhenDown = false;
    _observe(true);
    final serial = ++_serial;
    _ensureController
        .animateTo(1, duration: PostDeeMotion.pressDown, curve: PostDeeMotion.press)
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
        controller.value < 1) {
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
        .animateTo(0, duration: PostDeeMotion.pressUp, curve: PostDeeMotion.press)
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
              child: _PressScope(owner: this, child: widget.child),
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
