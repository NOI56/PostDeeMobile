import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'postdee_spring_motion.dart';

/// Durations and curves for continuity and state motion, so every screen
/// moves with the same feel. Motion explains where something went or what
/// changed; it never decorates an entrance.
///
/// Springs for small feedback moments live in [PostDeeSprings].
abstract final class PostDeeMotion {
  /// The incoming bottom tab fading in.
  static const Duration tabFade = Duration(milliseconds: 170);

  /// A routine state change arriving: a status word, a row collapsing.
  static const Duration stateChange = Duration(milliseconds: 200);

  /// The old state leaving, faster than the new one arrives, so the two
  /// overlap only briefly.
  static const Duration stateExit = Duration(milliseconds: 100);

  /// A list's content changing in place, such as a filter result.
  static const Duration contentFade = Duration(milliseconds: 150);

  /// The seller's clip travelling into a pushed screen.
  static const Duration sharedArrive = Duration(milliseconds: 330);

  /// The clip travelling back when that screen closes.
  static const Duration sharedReturn = Duration(milliseconds: 280);

  /// Decelerating curve for everything that arrives or moves.
  static const Curve enter = Curves.easeOutCubic;

  /// Curve for content that is leaving.
  static const Curve exit = Curves.easeOut;

  /// How far a pressed control sinks, like a real button under a finger.
  /// Every press sink in the app uses this through `PostDeePressFeedback`.
  static const double pressScale = .97;

  /// The control sinking once the finger lands.
  static const Duration pressDown = Duration(milliseconds: 110);

  /// The control rising again after the finger lifts.
  static const Duration pressUp = Duration(milliseconds: 160);

  /// Curve for both halves of a press.
  static const Curve press = Curves.easeOutCubic;
}

/// Paints [child] at [opacity] and, unlike [Opacity], adds no layer at all
/// when fully opaque or invisible, so a resting screen carries no leftover
/// opacity layer. Hit testing and semantics always pass through, so content
/// stays usable while it fades.
class PostDeeFade extends SingleChildRenderObjectWidget {
  const PostDeeFade({super.key, required this.opacity, super.child})
      : assert(opacity >= 0 && opacity <= 1);

  final double opacity;

  @override
  RenderPostDeeFade createRenderObject(BuildContext context) =>
      RenderPostDeeFade(opacity: opacity);

  @override
  void updateRenderObject(
          BuildContext context, RenderPostDeeFade renderObject) =>
      renderObject.opacity = opacity;
}

class RenderPostDeeFade extends RenderProxyBox {
  RenderPostDeeFade({required double opacity, RenderBox? child})
      : _opacity = opacity,
        _alpha = Color.getAlphaFromOpacity(opacity),
        super(child);

  double _opacity;
  int _alpha;

  double get opacity => _opacity;
  set opacity(double value) {
    if (value == _opacity) return;
    final didNeedCompositing = alwaysNeedsCompositing;
    _opacity = value;
    _alpha = Color.getAlphaFromOpacity(value);
    if (didNeedCompositing != alwaysNeedsCompositing) {
      markNeedsCompositingBitsUpdate();
    }
    markNeedsPaint();
  }

  /// Whether the fade is mid-way and paints through its own layer.
  bool get isFading => _alpha > 0 && _alpha < 255;

  @override
  bool get alwaysNeedsCompositing => child != null && isFading;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || _alpha == 0) {
      layer = null;
      return;
    }
    if (_alpha == 255) {
      layer = null;
      context.paintChild(child, offset);
      return;
    }
    layer = context.pushOpacity(offset, _alpha, super.paint,
        oldLayer: layer as OpacityLayer?);
  }
}

/// Fades [child] in whenever [index] changes, the way the bottom tabs move
/// from one to the next. The same [index] again does nothing. The child is
/// never rebuilt or re-keyed, it only paints at a lower opacity for
/// [PostDeeMotion.tabFade], and with reduced motion it changes at once.
class PostDeeFadeThrough extends StatefulWidget {
  const PostDeeFadeThrough({
    super.key,
    required this.index,
    required this.child,
    this.fadeKey,
  });

  final int index;
  final Widget child;

  /// Key for the [PostDeeFade] that paints the fade, for tests.
  final Key? fadeKey;

  @override
  State<PostDeeFadeThrough> createState() => _PostDeeFadeThroughState();
}

class _PostDeeFadeThroughState extends State<PostDeeFadeThrough>
    with SingleTickerProviderStateMixin {
  static const _floor = .2;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PostDeeMotion.tabFade,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!postDeeMotionAllowed(context)) _settle();
  }

  @override
  void didUpdateWidget(covariant PostDeeFadeThrough oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index == oldWidget.index) return;
    if (postDeeMotionAllowed(context)) {
      _controller.forward(from: 0);
    } else {
      _settle();
    }
  }

  void _settle() {
    _controller.stop();
    _controller.value = 1;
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
        builder: (context, child) => PostDeeFade(
          key: widget.fadeKey,
          // Starts at 20%, so the change never shows a blank frame.
          opacity: _floor + (1 - _floor) *
              PostDeeMotion.enter.transform(_controller.value),
          child: child,
        ),
      );
}

/// Fades a list's content in for [PostDeeMotion.contentFade] whenever
/// [trigger] changes after the first build, such as a new filter. Rows are
/// not rebuilt or re-keyed; only their paint opacity changes.
class PostDeeSliverContentFade extends StatefulWidget {
  const PostDeeSliverContentFade({
    super.key,
    required this.trigger,
    required this.sliver,
  });

  final Object? trigger;
  final Widget sliver;

  @override
  State<PostDeeSliverContentFade> createState() =>
      _PostDeeSliverContentFadeState();
}

class _PostDeeSliverContentFadeState extends State<PostDeeSliverContentFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PostDeeMotion.contentFade,
    value: 1,
  );
  late final Animation<double> _opacity =
      CurvedAnimation(parent: _controller, curve: PostDeeMotion.enter);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!postDeeMotionAllowed(context)) _settle();
  }

  @override
  void didUpdateWidget(covariant PostDeeSliverContentFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger == oldWidget.trigger) return;
    if (postDeeMotionAllowed(context)) {
      // Start partly visible: the list never blinks out between filters.
      _controller.forward(from: .25);
    } else {
      _settle();
    }
  }

  void _settle() {
    _controller.stop();
    _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SliverFadeTransition(opacity: _opacity, sliver: widget.sliver);
}

/// One row of a [PostDeeAnimatedRows] list: a current item, or one that has
/// just left and is collapsing ([leaving]).
class PostDeeRowSlot<T> {
  const PostDeeRowSlot._(this.item, this.id, this.presence, this.leaving);

  final T item;
  final Object id;

  /// 1 while the row is fully present; runs to 0 as it leaves and from 0
  /// as a returning row comes back.
  final Animation<double> presence;
  final bool leaving;
}

typedef PostDeeRowsBuilder<T> = Widget Function(
  BuildContext context,
  List<PostDeeRowSlot<T>> slots,
);

/// Lets a list's rows collapse when they leave and expand when they come
/// back, instead of vanishing or popping in. It only keeps a removed row on
/// screen for [PostDeeMotion.stateChange] while it collapses; when and how
/// the item is actually removed stays with the caller. The first build and
/// reduced motion show the list as it is. Wrap each row (and the divider
/// that goes with it) in [PostDeeRowPresence].
class PostDeeAnimatedRows<T> extends StatefulWidget {
  const PostDeeAnimatedRows({
    super.key,
    required this.items,
    required this.idOf,
    required this.builder,
  });

  final List<T> items;
  final Object Function(T item) idOf;
  final PostDeeRowsBuilder<T> builder;

  @override
  State<PostDeeAnimatedRows<T>> createState() => _PostDeeAnimatedRowsState<T>();
}

class _RowEntry<T> {
  _RowEntry(this.id, this.item);

  final Object id;
  T item;
  bool leaving = false;
}

class _PostDeeAnimatedRowsState<T> extends State<PostDeeAnimatedRows<T>>
    with TickerProviderStateMixin {
  late List<_RowEntry<T>> _entries = [
    for (final item in widget.items) _RowEntry(widget.idOf(item), item),
  ];
  final _motion = <Object, AnimationController>{};

  @override
  void didUpdateWidget(covariant PostDeeAnimatedRows<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final allowed = postDeeMotionAllowed(context);
    final current = {for (final item in widget.items) widget.idOf(item): item};
    final known = {for (final entry in _entries) entry.id: entry};
    final next = <_RowEntry<T>>[
      for (final MapEntry(key: id, value: item) in current.entries)
        (known[id] ?? _RowEntry(id, item))..item = item,
    ];
    // Rows that left stay where they were, after the row that came before.
    for (var index = 0; index < _entries.length; index++) {
      final entry = _entries[index];
      if (current.containsKey(entry.id)) continue;
      if (!allowed) {
        _drop(entry.id);
        continue;
      }
      var at = 0;
      for (var before = index - 1; before >= 0; before--) {
        final found = next.indexWhere((e) => e.id == _entries[before].id);
        if (found >= 0) {
          at = found + 1;
          break;
        }
      }
      next.insert(at, entry);
      if (!entry.leaving) _leave(entry);
    }
    for (final entry in next) {
      final wasKnown = known.containsKey(entry.id);
      if (!current.containsKey(entry.id)) continue;
      if (entry.leaving) {
        // It came back before it finished leaving: expand it again.
        entry.leaving = false;
        _enter(entry);
      } else if (!wasKnown && allowed) {
        _enter(entry);
      } else if (!allowed) {
        _drop(entry.id);
      }
    }
    _entries = next;
  }

  AnimationController _controllerFor(Object id, double value) =>
      _motion[id] ??= AnimationController(
        vsync: this,
        duration: PostDeeMotion.stateChange,
        value: value,
      );

  void _leave(_RowEntry<T> entry) {
    entry.leaving = true;
    final controller = _controllerFor(entry.id, 1);
    controller.reverse().whenCompleteOrCancel(() {
      if (!mounted || !entry.leaving || controller.value > 0) return;
      setState(() {
        _entries.remove(entry);
        _drop(entry.id);
      });
    });
  }

  void _enter(_RowEntry<T> entry) {
    final controller = _controllerFor(entry.id, 0);
    controller.forward().whenCompleteOrCancel(() {
      if (!mounted || entry.leaving || controller.value < 1) return;
      setState(() => _drop(entry.id));
    });
  }

  void _drop(Object id) => _motion.remove(id)?.dispose();

  @override
  void dispose() {
    for (final controller in _motion.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (postDeeMotionAllowed(context)) return;
    // Motion was switched off mid-way: finish every row at once.
    _entries = [
      for (final entry in _entries)
        if (!entry.leaving) entry,
    ];
    for (final id in _motion.keys.toList()) {
      _drop(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(context, [
      for (final entry in _entries)
        PostDeeRowSlot<T>._(
          entry.item,
          entry.id,
          _motion[entry.id] ?? kAlwaysCompleteAnimation,
          entry.leaving,
        ),
    ]);
  }
}

/// Collapses or expands [child] with its [slot]: the height closes while
/// the content fades a little ahead of it. A leaving row no longer takes
/// taps or appears to screen readers. At rest it adds no clip and no layer.
class PostDeeRowPresence extends StatelessWidget {
  const PostDeeRowPresence({
    super.key,
    required this.presence,
    required this.leaving,
    required this.child,
  });

  PostDeeRowPresence.of(PostDeeRowSlot<Object?> slot,
      {Key? key, required Widget child})
      : this(
            key: key,
            presence: slot.presence,
            leaving: slot.leaving,
            child: child);

  final Animation<double> presence;
  final bool leaving;
  final Widget child;

  static const _fade = Interval(.2, 1);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: presence,
        child: IgnorePointer(
          ignoring: leaving,
          child: ExcludeSemantics(excluding: leaving, child: child),
        ),
        builder: (context, child) {
          // Leaving runs the same decelerating curve backwards in time.
          final shown = leaving
              ? PostDeeMotion.enter.flipped.transform(presence.value)
              : PostDeeMotion.enter.transform(presence.value);
          return ClipRect(
            clipBehavior: shown < 1 ? Clip.hardEdge : Clip.none,
            child: Align(
              alignment: AlignmentDirectional.topStart,
              heightFactor: shown,
              child: PostDeeFade(opacity: _fade.transform(shown), child: child),
            ),
          );
        },
      );
}
