import 'dart:math' as math;

import 'package:flutter/material.dart';

/// `m:ss`, or `h:mm:ss` from one hour, for a clip's played time.
String formatPostVideoTime(Duration duration) {
  final total = duration.isNegative ? 0 : duration.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = (total % 60).toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${minutes.toString().padLeft(2, '0')}:$seconds'
      : '$minutes:$seconds';
}

/// The thin bar along the bottom of the full-screen preview: it shows how
/// far the clip has played, and a drag or a tap moves the clip to that
/// moment (owner request 2026-12-14). The played time sits on the left and
/// the clip's length on the right.
///
/// Seeking stays with the caller: [onSeekStart] once when a drag or a tap
/// begins, [onSeek] for every move, then [onSeekEnd] with the final moment.
/// Without [onSeek] the bar only shows progress.
class PostVideoSeekBar extends StatefulWidget {
  const PostVideoSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.label,
    this.onSeekStart,
    this.onSeek,
    this.onSeekEnd,
  });

  /// The space the bar takes above the system navigation inset.
  static const double height = 40;

  final Duration position;
  final Duration duration;

  /// Already localized; read by screen readers with the time.
  final String label;
  final VoidCallback? onSeekStart;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<Duration>? onSeekEnd;

  @override
  State<PostVideoSeekBar> createState() => _PostVideoSeekBarState();
}

class _PostVideoSeekBarState extends State<PostVideoSeekBar> {
  /// Where the finger is while dragging.
  double? _dragMs;

  /// Where the finger let go, kept until the clip reports a new position so
  /// the thumb does not spring back while the seek lands.
  double? _settleMs;

  bool get _enabled =>
      widget.onSeek != null && widget.duration > Duration.zero;

  @override
  void didUpdateWidget(PostVideoSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.position != oldWidget.position) _settleMs = null;
    if (!_enabled) {
      _dragMs = null;
      _settleMs = null;
    }
  }

  Duration _at(double milliseconds) =>
      Duration(milliseconds: milliseconds.round());

  @override
  Widget build(BuildContext context) {
    final maximum = math.max(0, widget.duration.inMilliseconds).toDouble();
    final value = (_dragMs ??
            _settleMs ??
            widget.position.inMilliseconds.toDouble())
        .clamp(0.0, maximum);
    final dragging = _dragMs != null;
    const timeStyle = TextStyle(
      color: Colors.white70,
      fontSize: 12,
      fontFeatures: [FontFeature.tabularFigures()],
      shadows: [Shadow(color: Colors.black54, blurRadius: 3)],
    );
    final enabled = _enabled;
    return SizedBox(
      height: PostVideoSeekBar.height,
      child: Row(children: [
        const SizedBox(width: 16),
        ExcludeSemantics(
          child: Text(formatPostVideoTime(_at(value)),
              key: const ValueKey('post-video-preview-seek-time'),
              style: timeStyle),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: dragging ? 4 : 2,
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white24,
              disabledActiveTrackColor: Colors.white38,
              disabledInactiveTrackColor: Colors.white12,
              thumbColor: Colors.white,
              disabledThumbColor: Colors.white38,
              overlayColor: Colors.white24,
              thumbShape: RoundSliderThumbShape(
                  enabledThumbRadius: dragging ? 8 : 5,
                  disabledThumbRadius: 4),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: MergeSemantics(
              child: Semantics(
              label: widget.label,
              child: Slider(
                key: const ValueKey('post-video-preview-seek'),
                value: value,
                max: maximum > 0 ? maximum : 1,
                semanticFormatterCallback: (milliseconds) =>
                    '${formatPostVideoTime(_at(milliseconds))} / '
                    '${formatPostVideoTime(widget.duration)}',
                onChangeStart: enabled
                    ? (milliseconds) {
                        setState(() {
                          _dragMs = milliseconds;
                          _settleMs = null;
                        });
                        widget.onSeekStart?.call();
                      }
                    : null,
                onChanged: enabled
                    ? (milliseconds) {
                        setState(() => _dragMs = milliseconds);
                        widget.onSeek!(_at(milliseconds));
                      }
                    : null,
                onChangeEnd: enabled
                    ? (milliseconds) {
                        setState(() {
                          _dragMs = null;
                          _settleMs = milliseconds;
                        });
                        widget.onSeekEnd?.call(_at(milliseconds));
                      }
                    : null,
              ),
            ),
            ),
          ),
        ),
        ExcludeSemantics(
          child: Text(formatPostVideoTime(widget.duration),
              key: const ValueKey('post-video-preview-seek-length'),
              style: timeStyle),
        ),
        const SizedBox(width: 16),
      ]),
    );
  }
}
