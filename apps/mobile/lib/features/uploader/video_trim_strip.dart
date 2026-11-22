import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'channel_trim.dart';

/// Which part of the selection window a drag moves.
enum VideoTrimEdge { start, end, window }

/// Screen-reader text and actions for one draggable part of the window.
@immutable
class VideoTrimStripSemantics {
  const VideoTrimStripSemantics({
    required this.label,
    required this.value,
    this.onIncrease,
    this.onDecrease,
    this.increasedValue,
    this.decreasedValue,
  });

  final String label;
  final String value;

  /// The value after [onIncrease] / [onDecrease]; required with the action.
  final String? increasedValue;
  final String? decreasedValue;
  final VoidCallback? onIncrease;
  final VoidCallback? onDecrease;
}

/// A strip of stills across the whole clip with a draggable selection window.
///
/// The strip only reports where the seller is dragging to, in source seconds;
/// the owner clamps the value to the channel limits and passes the result
/// back as [range]. A handle that reaches a limit therefore stops there and
/// never pushes the other handle.
class VideoTrimStrip extends StatefulWidget {
  const VideoTrimStrip({
    super.key,
    required this.sourceDurationSeconds,
    required this.range,
    required this.frames,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onWindowMoved,
    required this.startSemantics,
    required this.endSemantics,
    required this.windowSemantics,
    this.enabled = true,
    this.onDragStarted,
    this.onDragEnded,
  });

  /// Frame strip height; the handles are as tall and 48 dp wide.
  static const height = 64.0;

  /// Room kept on each side of the strip so a handle at the very start or
  /// end of the clip keeps its whole touch target on screen.
  static const inset = 32.0;

  static const _handleTarget = 48.0;
  static const _handleOutside = 32.0;
  static const _gripWidth = 14.0;
  static const _frameBorder = 3.0;

  final double sourceDurationSeconds;
  final ChannelTrimRange range;

  /// One entry per still, in clip order; null draws a neutral placeholder
  /// (still loading, or the still could not be read).
  final List<Uint8List?> frames;

  /// Requested new start, in source seconds (not yet clamped).
  final ValueChanged<double> onStartChanged;

  /// Requested new end, in source seconds (not yet clamped).
  final ValueChanged<double> onEndChanged;

  /// Requested new start for the whole window; its length stays the same.
  final ValueChanged<double> onWindowMoved;

  final VideoTrimStripSemantics startSemantics;
  final VideoTrimStripSemantics endSemantics;
  final VideoTrimStripSemantics windowSemantics;
  final bool enabled;
  final ValueChanged<VideoTrimEdge>? onDragStarted;
  final ValueChanged<VideoTrimEdge>? onDragEnded;

  @override
  State<VideoTrimStrip> createState() => _VideoTrimStripState();
}

class _VideoTrimStripState extends State<VideoTrimStrip> {
  double _trackWidth = 1;
  VideoTrimEdge? _dragging;
  ChannelTrimRange? _dragOrigin;
  double _dragDistance = 0;

  double get _duration =>
      widget.sourceDurationSeconds > 0 ? widget.sourceDurationSeconds : 1;

  double _x(double seconds) =>
      VideoTrimStrip.inset +
      (seconds / _duration).clamp(0.0, 1.0) * _trackWidth;

  void _start(VideoTrimEdge edge) {
    if (!widget.enabled) return;
    _dragging = edge;
    _dragOrigin = widget.range;
    _dragDistance = 0;
    widget.onDragStarted?.call(edge);
  }

  void _update(VideoTrimEdge edge, DragUpdateDetails details) {
    final origin = _dragOrigin;
    if (!widget.enabled || _dragging != edge || origin == null) return;
    _dragDistance += details.delta.dx;
    final seconds = _dragDistance / _trackWidth * _duration;
    switch (edge) {
      case VideoTrimEdge.start:
        widget.onStartChanged(origin.startSeconds + seconds);
      case VideoTrimEdge.end:
        widget.onEndChanged(origin.endSeconds + seconds);
      case VideoTrimEdge.window:
        widget.onWindowMoved(origin.startSeconds + seconds);
    }
  }

  void _end(VideoTrimEdge edge) {
    if (_dragging != edge) return;
    _dragging = null;
    _dragOrigin = null;
    widget.onDragEnded?.call(edge);
  }

  Widget _draggable(VideoTrimEdge edge, {required Key key, Widget? child}) =>
      RawGestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        // The handles expose increase/decrease actions of their own.
        excludeFromSemantics: true,
        gestures: {
          HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<
              HorizontalDragGestureRecognizer>(
            () => HorizontalDragGestureRecognizer(),
            (recognizer) {
              recognizer
                ..dragStartBehavior = DragStartBehavior.down
                ..onStart = (_) {
                  _start(edge);
                }
                ..onUpdate = (details) {
                  _update(edge, details);
                }
                ..onEnd = (_) {
                  _end(edge);
                }
                ..onCancel = () {
                  _end(edge);
                };
            },
          ),
        },
        child: child,
      );

  Widget _semantics(VideoTrimStripSemantics semantics, Widget child) {
    final increase = widget.enabled && semantics.increasedValue != null
        ? semantics.onIncrease
        : null;
    final decrease = widget.enabled && semantics.decreasedValue != null
        ? semantics.onDecrease
        : null;
    return Semantics(
      container: true,
      slider: true,
      enabled: widget.enabled,
      label: semantics.label,
      value: semantics.value,
      onIncrease: increase,
      onDecrease: decrease,
      increasedValue: increase == null ? null : semantics.increasedValue,
      decreasedValue: decrease == null ? null : semantics.decreasedValue,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: VideoTrimStrip.height,
      child: LayoutBuilder(builder: (context, constraints) {
        _trackWidth =
            math.max(1, constraints.maxWidth - VideoTrimStrip.inset * 2);
        final startX = _x(widget.range.startSeconds);
        final endX = math.max(startX, _x(widget.range.endSeconds));
        const trackLeft = VideoTrimStrip.inset;
        final trackRight = trackLeft + _trackWidth;
        final dim = Colors.black.withValues(alpha: 0.55);
        final grip = widget.enabled ? AppTheme.accent : AppTheme.track;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: trackLeft,
              width: _trackWidth,
              top: 0,
              bottom: 0,
              child: ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  child: Row(
                    children: [
                      for (var i = 0; i < widget.frames.length; i++)
                        Expanded(
                            child:
                                _FrameTile(index: i, bytes: widget.frames[i])),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: trackLeft,
              width: math.max(0, startX - trackLeft),
              top: 0,
              bottom: 0,
              child: IgnorePointer(child: ColoredBox(color: dim)),
            ),
            Positioned(
              left: endX,
              width: math.max(0, trackRight - endX),
              top: 0,
              bottom: 0,
              child: IgnorePointer(child: ColoredBox(color: dim)),
            ),
            Positioned(
              left: startX,
              width: endX - startX,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.symmetric(
                      horizontal: BorderSide(
                          color: grip, width: VideoTrimStrip._frameBorder),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: startX,
              width: endX - startX,
              top: 0,
              bottom: 0,
              child: _semantics(
                widget.windowSemantics,
                _draggable(VideoTrimEdge.window,
                    key: const ValueKey('video-trim-window')),
              ),
            ),
            Positioned(
              left: startX - VideoTrimStrip._handleOutside,
              width: VideoTrimStrip._handleTarget,
              top: 0,
              bottom: 0,
              child: _semantics(
                widget.startSemantics,
                _draggable(
                  VideoTrimEdge.start,
                  key: const ValueKey('video-trim-handle-start'),
                  child: Padding(
                    padding: const EdgeInsets.only(
                        left: VideoTrimStrip._handleOutside -
                            VideoTrimStrip._gripWidth),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _Grip(color: grip, start: true),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: endX -
                  (VideoTrimStrip._handleTarget -
                      VideoTrimStrip._handleOutside),
              width: VideoTrimStrip._handleTarget,
              top: 0,
              bottom: 0,
              child: _semantics(
                widget.endSemantics,
                _draggable(
                  VideoTrimEdge.end,
                  key: const ValueKey('video-trim-handle-end'),
                  child: Padding(
                    padding: const EdgeInsets.only(
                        left: VideoTrimStrip._handleTarget -
                            VideoTrimStrip._handleOutside),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _Grip(color: grip, start: false),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

/// The visible part of a handle: a solid tab outside the window edge with a
/// short light grip line, like the trimmers sellers know from TikTok.
class _Grip extends StatelessWidget {
  const _Grip({required this.color, required this.start});

  final Color color;
  final bool start;

  @override
  Widget build(BuildContext context) {
    const radius = Radius.circular(AppTheme.radiusSm);
    return Container(
      width: VideoTrimStrip._gripWidth,
      height: VideoTrimStrip.height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: start
            ? const BorderRadius.horizontal(left: radius)
            : const BorderRadius.horizontal(right: radius),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 2,
        height: 18,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        ),
      ),
    );
  }
}

class _FrameTile extends StatelessWidget {
  const _FrameTile({required this.index, required this.bytes});

  final int index;
  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      key: ValueKey('video-trim-frame-placeholder-$index'),
      color: AppTheme.track,
      child: const SizedBox.expand(),
    );
    final bytes = this.bytes;
    if (bytes == null || bytes.isEmpty) return placeholder;
    return Image.memory(
      bytes,
      key: ValueKey('video-trim-frame-$index'),
      fit: BoxFit.cover,
      height: VideoTrimStrip.height,
      gaplessPlayback: true,
      filterQuality: FilterQuality.low,
      errorBuilder: (_, __, ___) => placeholder,
    );
  }
}
