import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_spring_motion.dart';

/// Remembers that the seller's finger just lifted on this channel tile, so
/// the tile's [UploaderChannelTileMark] can tell a selection made by that tap
/// from one that arrived another way (a preset, a restored draft).
///
/// It only listens: taps still reach the tile's own [InkWell] unchanged.
class UploaderChannelTapArea extends StatefulWidget {
  const UploaderChannelTapArea({super.key, required this.child});

  final Widget child;

  @override
  State<UploaderChannelTapArea> createState() => _UploaderChannelTapAreaState();
}

class _UploaderChannelTapAreaState extends State<UploaderChannelTapArea> {
  Offset? _downAt;
  bool _tapped = false;

  /// True once, in the frame that follows a tap on this tile.
  bool consumeTap() {
    final tapped = _tapped;
    _tapped = false;
    return tapped;
  }

  void _onUp(PointerUpEvent event) {
    final downAt = _downAt;
    _downAt = null;
    if (downAt == null || (event.position - downAt).distance > kTouchSlop) {
      return;
    }
    _tapped = true;
    // The tap's rebuild lands in the next frame; forget the tap after it,
    // so a later selection that did not come from this tap never pops.
    final binding = SchedulerBinding.instance;
    binding.addPostFrameCallback((_) => _tapped = false);
    binding.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) => _downAt = event.position,
        onPointerUp: _onUp,
        onPointerCancel: (_) => _downAt = null,
        child: widget.child,
      );
}

/// The selected / unselected mark at the end of a channel tile. A change
/// cross-fades the old mark out over [PostDeeMotion.stateExit] while the new
/// one fades in over [PostDeeMotion.stateChange]; when the seller's own tap
/// on the tile selected it, the new mark also pops once. The first build,
/// reduced motion and a muted ticker show the mark at once. It keeps one
/// fixed square, so the tile's layout and hit target never move.
class UploaderChannelTileMark extends StatefulWidget {
  const UploaderChannelTileMark({
    super.key,
    required this.icon,
    required this.color,
    required this.selected,
    required this.size,
    this.animate = true,
  });

  final IconData icon;
  final Color color;
  final bool selected;
  final double size;
  final bool animate;

  @override
  State<UploaderChannelTileMark> createState() =>
      _UploaderChannelTileMarkState();
}

class _UploaderChannelTileMarkState extends State<UploaderChannelTileMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PostDeeMotion.stateChange,
    value: 1,
  );
  IconData? _oldIcon;
  Color? _oldColor;
  var _pops = 0;
  var _popping = false;

  bool get _allowed => postDeeMotionAllowed(context, animate: widget.animate);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_allowed) _settle();
  }

  @override
  void didUpdateWidget(covariant UploaderChannelTileMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    final tapped = context
            .findAncestorStateOfType<_UploaderChannelTapAreaState>()
            ?.consumeTap() ??
        false;
    if (widget.icon == oldWidget.icon && widget.color == oldWidget.color) {
      if (!_allowed) _settle();
      return;
    }
    if (!_allowed) {
      _settle();
      return;
    }
    _oldIcon = oldWidget.icon;
    _oldColor = oldWidget.color;
    if (widget.selected && !oldWidget.selected && tapped) {
      _pops += 1;
      _popping = true;
    } else {
      _popping = false;
    }
    _controller.forward(from: 0).whenCompleteOrCancel(() {
      if (!mounted || _controller.value < 1) return;
      setState(() {
        _oldIcon = null;
        _oldColor = null;
      });
    });
  }

  void _settle() {
    _controller.stop();
    _controller.value = 1;
    _oldIcon = null;
    _oldColor = null;
    _popping = false;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // The leaving mark is painted as a glyph, not an [Icon], so it never
  // counts as the tile's current mark while it fades.
  Widget _glyph(IconData icon, Color color) => PostDeeBalancedWrap(child: Text.rich(
        TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            inherit: false,
            color: color,
            fontSize: widget.size,
            height: 1,
            fontFamily: icon.fontFamily,
            fontFamilyFallback: icon.fontFamilyFallback,
            package: icon.fontPackage,
          ),
        ),
        textDirection: TextDirection.ltr,
      ));

  @override
  Widget build(BuildContext context) {
    final current = PostDeeSpringPop(
      key: ValueKey(_pops),
      animate: _popping && _allowed,
      child: Icon(widget.icon, color: widget.color, size: widget.size),
    );
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        child: current,
        builder: (context, child) {
          final t = _controller.value;
          final exitShare = PostDeeMotion.stateExit.inMicroseconds /
              PostDeeMotion.stateChange.inMicroseconds;
          final oldIcon = _oldIcon;
          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              PostDeeFade(
                opacity: PostDeeMotion.enter.transform(t),
                child: child,
              ),
              if (oldIcon != null && t < 1)
                PostDeeFade(
                  opacity: 1 -
                      PostDeeMotion.exit
                          .transform((t / exitShare).clamp(0.0, 1.0)),
                  child: _glyph(oldIcon, _oldColor ?? widget.color),
                ),
            ],
          );
        },
      ),
    );
  }
}
