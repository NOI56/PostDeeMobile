import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'cover_frame_strip.dart';

String formatReviewVideoClock(Duration duration) {
  final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;

  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

int reviewVideoRemainingSeconds({
  required Duration position,
  required Duration duration,
}) {
  final totalSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  final elapsedSeconds = position.inSeconds.clamp(0, totalSeconds);
  final remainingSeconds = totalSeconds - elapsedSeconds;
  if (remainingSeconds > 0) {
    return remainingSeconds;
  }
  return position < duration ? 1 : 0;
}

class ReviewVideoTimeline extends StatelessWidget {
  const ReviewVideoTimeline({
    super.key,
    required this.position,
    required this.duration,
    required this.enabled,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
    this.maxPosition,
    this.sliderKey = const ValueKey('ai-review-seek-slider'),
    this.positionLabel = 'ตำแหน่งวิดีโอ',
    this.semanticValueFormatter,
    this.remainingLabelFormatter,
    this.stills,
  });

  final Duration position;
  final Duration duration;
  final bool enabled;
  final ValueChanged<Duration> onSeekStart;
  final ValueChanged<Duration> onSeekChanged;
  final ValueChanged<Duration> onSeekEnd;
  final Duration? maxPosition;
  final Key sliderKey;
  final String positionLabel;
  final String Function(String elapsed, String duration, int remainingSeconds)?
      semanticValueFormatter;
  final String Function(int seconds)? remainingLabelFormatter;

  /// With stills, the timeline is the cover picker's frame strip
  /// ([CoverFrameStripTrack]) instead of a bar with times under it: the same
  /// slider lies over the strip, unseen. A null still is one still loading.
  final List<Uint8List?>? stills;

  @override
  Widget build(BuildContext context) {
    final durationMilliseconds =
        duration.inMilliseconds < 0 ? 0 : duration.inMilliseconds;
    final maximumPositionMilliseconds =
        (maxPosition?.inMilliseconds ?? durationMilliseconds).clamp(
      0,
      durationMilliseconds,
    );
    final positionMilliseconds = position.inMilliseconds.clamp(
      0,
      maximumPositionMilliseconds,
    );
    final canSeek = enabled && maximumPositionMilliseconds > 0;
    final remainingSeconds = reviewVideoRemainingSeconds(
      position: position,
      duration: duration,
    );
    final elapsedLabel = formatReviewVideoClock(
      Duration(milliseconds: positionMilliseconds),
    );
    final durationLabel = formatReviewVideoClock(duration);

    Duration readSeekDuration(double value) => Duration(
          milliseconds: value.round().clamp(0, maximumPositionMilliseconds),
        );

    final slider = Slider(
      key: sliderKey,
      value: positionMilliseconds.toDouble(),
      min: 0,
      max: maximumPositionMilliseconds > 0
          ? maximumPositionMilliseconds.toDouble()
          : 1,
      onChangeStart:
          canSeek ? (value) => onSeekStart(readSeekDuration(value)) : null,
      onChanged:
          canSeek ? (value) => onSeekChanged(readSeekDuration(value)) : null,
      onChangeEnd:
          canSeek ? (value) => onSeekEnd(readSeekDuration(value)) : null,
      semanticFormatterCallback: (value) {
        final semanticPosition = readSeekDuration(value);
        final semanticElapsedLabel = formatReviewVideoClock(semanticPosition);
        final semanticRemainingSeconds = reviewVideoRemainingSeconds(
          position: semanticPosition,
          duration: duration,
        );
        return semanticValueFormatter?.call(semanticElapsedLabel, durationLabel,
                semanticRemainingSeconds) ??
            '$semanticElapsedLabel จาก $durationLabel '
                'เหลือ $semanticRemainingSeconds วินาที';
      },
    );
    Widget described(Widget child) => Semantics(
          label: positionLabel,
          value: semanticValueFormatter?.call(
                  elapsedLabel, durationLabel, remainingSeconds) ??
              '$elapsedLabel จาก $durationLabel เหลือ $remainingSeconds วินาที',
          child: child,
        );

    final strip = stills;
    if (strip != null) {
      return described(SizedBox(
        key: const ValueKey('cover-frame-strip'),
        height: coverFrameStripHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              child: CoverFrameStripTrack(
                stills: strip,
                fraction: maximumPositionMilliseconds > 0
                    ? positionMilliseconds / maximumPositionMilliseconds
                    : 0,
                stillFraction: durationMilliseconds > 0
                    ? positionMilliseconds / durationMilliseconds
                    : 0,
              ),
            ),
            SliderTheme(
                data: coverFrameStripSliderTheme(context), child: slider),
          ],
        ),
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        described(SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: AppTheme.accent,
            // borderSoft vanished on the light screen background.
            inactiveTrackColor: AppTheme.accent.withValues(alpha: 0.24),
            thumbColor: AppTheme.accent,
            overlayColor: AppTheme.accent.withValues(alpha: 0.14),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
          ),
          child: slider,
        )),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
          child: Row(
            children: [
              Expanded(
                child: PostDeeBalancedWrap(
                    child: Text(
                  '$elapsedLabel / $durationLabel',
                  key: const ValueKey('ai-review-time-elapsed-total'),
                  style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                )),
              ),
              const SizedBox(width: 12),
              PostDeeBalancedWrap(
                  child: Text(
                remainingLabelFormatter?.call(remainingSeconds) ??
                    'เหลือ $remainingSeconds วิ',
                key: const ValueKey('ai-review-time-remaining'),
                style: TextStyle(
                  fontSize: AppTheme.fontCaption,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accentCyanInk,
                ),
              )),
            ],
          ),
        ),
      ],
    );
  }
}
