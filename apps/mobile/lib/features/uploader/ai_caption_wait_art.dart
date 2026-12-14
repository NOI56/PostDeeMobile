import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_clip_art.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_spring_motion.dart';

/// Where a running AI caption is: the clip is being prepared and sent, or
/// the AI is writing.
enum AiCaptionWaitStage { preparing, writing }

/// What [AiCaptionWaitArt] draws at one moment of its loop.
///
/// The art is a pure function of the time since its stage began, so one
/// controller drives every part and tests read the same values the painter
/// draws.
@immutable
class AiCaptionWaitFrame {
  const AiCaptionWaitFrame({
    this.clipOpacity = 0,
    this.clipRise = 0,
    this.clipScale = 1,
    this.played = 0,
    this.playScale = 1,
    this.playOpacity = 1,
    this.lines = const [0, 0, 0, 0],
    this.barOpacity = 1,
    this.caretLine,
    this.caretOpacity = 0,
    this.shimmer,
  });

  /// The resting picture: four written lines, no clip, caret or shimmer.
  /// Shown when motion is not allowed.
  static const still = AiCaptionWaitFrame(lines: [1, 1, 1, 1]);

  /// The resting picture with [lineCount] written lines.
  static AiCaptionWaitFrame stillFor(int lineCount) => lineCount == 4
      ? still
      : AiCaptionWaitFrame(lines: List.filled(lineCount, 1.0));

  final double clipOpacity;

  /// How far below its place the clip is drawn, in logical pixels.
  final double clipRise;
  final double clipScale;

  /// Solid share of the clip's scrubber.
  final double played;
  final double playScale;
  final double playOpacity;

  /// How much of each of the four lines is written, from 0 to 1 of its
  /// target width ([AiCaptionWaitArt.lineWidths]).
  final List<double> lines;
  final double barOpacity;

  /// The line being written, which carries the caret, or null.
  final int? caretLine;
  final double caretOpacity;

  /// Progress of the shimmer band across the bars (0 to 1), or null.
  final double? shimmer;

  bool get showsClip => clipOpacity > 0;
  bool get showsCaret => caretLine != null && caretOpacity > 0;

  @override
  bool operator ==(Object other) =>
      other is AiCaptionWaitFrame &&
      other.clipOpacity == clipOpacity &&
      other.clipRise == clipRise &&
      other.clipScale == clipScale &&
      other.played == played &&
      other.playScale == playScale &&
      other.playOpacity == playOpacity &&
      _sameLines(other.lines, lines) &&
      other.barOpacity == barOpacity &&
      other.caretLine == caretLine &&
      other.caretOpacity == caretOpacity &&
      other.shimmer == shimmer;

  static bool _sameLines(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
      clipOpacity,
      clipRise,
      clipScale,
      played,
      playScale,
      playOpacity,
      Object.hashAll(lines),
      barOpacity,
      caretLine,
      caretOpacity,
      shimmer);
}

/// The picture shown in the empty caption field while the AI works.
///
/// [AiCaptionWaitStage.preparing] shows the seller's clip going through the
/// AI: it rises in, its play mark pops once, and its scrubber fills and
/// starts again for as long as the stage lasts. [AiCaptionWaitStage.writing]
/// lets the clip go and "writes" four skeleton lines on the field's own text
/// rows, led by a caret, then sweeps one shimmer across them, dims them and
/// writes again. It is an activity loop, not real progress.
///
/// Reduced motion, a muted ticker or [animate] set to false show the lines
/// at rest and schedule no frames. The size depends only on [lineHeight] and
/// [lineCount], so the loop never changes layout around it. It is hidden
/// from screen readers: the status line next to the button announces the
/// wait.
///
/// [lineCount] fits the art to a field with fewer text rows, such as a
/// separate caption's channel box (three rows); the clip then fits those
/// rows too. [delay] holds the whole loop back, so several boxes waiting
/// together start one after another.
class AiCaptionWaitArt extends StatefulWidget {
  const AiCaptionWaitArt({
    super.key,
    required this.stage,
    required this.lineHeight,
    this.animate = true,
    this.lineCount = 4,
    this.delay = Duration.zero,
  }) : assert(lineCount >= 1 && lineCount <= 4);

  final AiCaptionWaitStage stage;

  /// Height of one text row of the field the art sits in.
  final double lineHeight;
  final bool animate;

  /// How many text rows the art writes on, from 1 to 4.
  final int lineCount;

  /// How long the loop waits before it starts.
  final Duration delay;

  /// Key of the clip; present only while the clip shows.
  static const clipKey = ValueKey('ai-caption-wait-clip');

  /// Key of the painted lines, caret and shimmer.
  static const linesKey = ValueKey('ai-caption-wait-lines');

  static const clipHeight = 64.0;

  /// How far apart the boxes of a split clip set start their loops.
  static const partStagger = Duration(milliseconds: 250);

  /// Target width of each line as a share of the text area.
  static const lineWidths = [0.92, 1.0, 0.78, 0.46];

  /// [lineWidths] for a field with [lineCount] rows: the last line is the
  /// short one, as at the end of a paragraph.
  static List<double> lineWidthsFor(int lineCount) => switch (lineCount) {
        >= 4 => lineWidths,
        3 => const [0.92, 1.0, 0.62],
        2 => const [0.92, 0.58],
        _ => const [0.7],
      };

  /// The clip's height: [clipHeight], or less when fewer than four rows are
  /// not that tall, so the clip stays on the field's text rows.
  static double clipHeightFor(double lineHeight, {int lineCount = 4}) =>
      lineCount >= 4
          ? clipHeight
          : math.min(clipHeight, lineCount * lineHeight);

  /// How long one scrubber fill takes in the preparing stage.
  static const fillDuration = Duration(milliseconds: _Timeline.fillMs);

  /// The preparing stage's first fill starts after the clip has risen in.
  static const fillStart = Duration(milliseconds: _Timeline.fillStartMs);

  /// One scrubber loop: fill, hold, drop back.
  static const preparingCycle = Duration(milliseconds: _Timeline.prepCycleMs);

  /// How long the clip takes to leave when the AI starts writing.
  static const clipExit = Duration(milliseconds: _Timeline.clipExitMs);

  /// When each line starts, counted from the start of a writing loop.
  static List<Duration> get lineStarts => [
        for (var i = 0; i < 4; i++)
          Duration(microseconds: (_Timeline.lineStartMs(i) * 1000).round()),
      ];

  /// When the four lines are written, counted from a writing loop's start.
  static Duration get linesWritten =>
      Duration(microseconds: (_Timeline.writtenMs * 1000).round());

  /// One writing loop: write, shimmer, dim.
  static Duration get writingCycle =>
      Duration(microseconds: (_Timeline.writeCycleMs * 1000).round());

  /// The art's height for a field whose text rows are [lineHeight] tall.
  static double heightFor(double lineHeight, {int lineCount = 4}) => math.max(
      clipHeightFor(lineHeight, lineCount: lineCount), lineCount * lineHeight);

  /// The frame [elapsed] after the stage began. [clipAtWriting] is what the
  /// clip showed when the writing stage took over, if it was showing.
  @visibleForTesting
  static AiCaptionWaitFrame frameAt(AiCaptionWaitStage stage, Duration elapsed,
          {AiCaptionWaitFrame? clipAtWriting, int lineCount = 4}) =>
      _Timeline.frame(
          stage, elapsed.inMicroseconds / 1000, clipAtWriting, lineCount);

  @override
  State<AiCaptionWaitArt> createState() => _AiCaptionWaitArtState();
}

class _AiCaptionWaitArtState extends State<AiCaptionWaitArt>
    with SingleTickerProviderStateMixin {
  // Value: seconds since the current stage began.
  late final AnimationController _clock;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _clock = AnimationController.unbounded(vsync: this);
  }
  AiCaptionWaitFrame? _clipAtWriting;

  bool get _motionAllowed =>
      postDeeMotionAllowed(context, animate: widget.animate);

  double get _elapsedMs =>
      _clock.value * 1000 -
      widget.delay.inMicroseconds / Duration.microsecondsPerMillisecond;

  AiCaptionWaitFrame _frameNow(AiCaptionWaitStage stage) => _Timeline.frame(
      stage, _elapsedMs, _clipAtWriting, widget.lineCount);

  void _start() {
    _running = true;
    _clock.animateWith(_StageClock());
  }

  void _stop() {
    _running = false;
    _clock.stop();
    // A loop that starts again later begins its stage afresh.
    _clipAtWriting = null;
  }

  void _sync() {
    if (!_motionAllowed) {
      if (_running) _stop();
    } else if (!_running) {
      _start();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant AiCaptionWaitArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stage != oldWidget.stage && _motionAllowed) {
      final shown = _running ? _frameNow(oldWidget.stage) : null;
      _clipAtWriting = widget.stage == AiCaptionWaitStage.writing &&
              shown != null &&
              shown.showsClip
          ? shown
          : null;
      _start();
      return;
    }
    _sync();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  Widget _picture(AiCaptionWaitFrame frame) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            key: AiCaptionWaitArt.linesKey,
            painter: AiCaptionWaitPainter(
              frame: frame,
              lineHeight: widget.lineHeight,
              // Read at build time so a theme switch repaints in its palette.
              barColor: AppTheme.track,
              highlightColor: AppTheme.border,
              caretColor: AppTheme.accent,
            ),
          ),
        ),
        if (frame.showsClip)
          Positioned(
            left: 0,
            top: 0,
            child: Opacity(
              opacity: frame.clipOpacity.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, frame.clipRise),
                transformHitTests: false,
                child: Transform.scale(
                  scale: frame.clipScale,
                  transformHitTests: false,
                  child: PostDeeArtClip(
                    key: AiCaptionWaitArt.clipKey,
                    height: AiCaptionWaitArt.clipHeightFor(widget.lineHeight,
                        lineCount: widget.lineCount),
                    played: frame.played,
                    playScale: frame.playScale,
                    playOpacity: frame.playOpacity,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final animated = _motionAllowed && _running;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: double.infinity,
          height: AiCaptionWaitArt.heightFor(widget.lineHeight,
              lineCount: widget.lineCount),
          child: animated
              ? AnimatedBuilder(
                  animation: _clock,
                  builder: (context, _) => _picture(_frameNow(widget.stage)),
                )
              : _picture(AiCaptionWaitFrame.stillFor(widget.lineCount)),
        ),
      ),
    );
  }
}

/// Paints the skeleton lines, the caret and the shimmer of one
/// [AiCaptionWaitFrame]. Paint only: nothing here lays out.
class AiCaptionWaitPainter extends CustomPainter {
  AiCaptionWaitPainter({
    required this.frame,
    required this.lineHeight,
    required this.barColor,
    required this.highlightColor,
    required this.caretColor,
  });

  final AiCaptionWaitFrame frame;
  final double lineHeight;
  final Color barColor;
  final Color highlightColor;
  final Color caretColor;

  static const barHeight = 10.0;
  static const caretWidth = 2.0;
  static const caretHeight = 16.0;

  /// Gap between a line's growing end and the caret.
  static const caretGap = 3.0;

  /// Width of the shimmer band.
  static const bandWidth = 96.0;

  static List<double> _widths(AiCaptionWaitFrame frame) =>
      AiCaptionWaitArt.lineWidthsFor(frame.lines.length);

  /// The painted rectangle of line [index] at [frame] in an art [width]
  /// wide, or null while nothing of it is written.
  static Rect? lineRect(AiCaptionWaitFrame frame, int index, double width,
      double lineHeight) {
    final w = frame.lines[index] * _widths(frame)[index] * width;
    if (w <= 0) return null;
    final top = index * lineHeight + (lineHeight - barHeight) / 2;
    return Rect.fromLTWH(0, top, w, barHeight);
  }

  /// The painted caret rectangle at [frame], or null without a caret.
  static Rect? caretRect(
      AiCaptionWaitFrame frame, double width, double lineHeight) {
    final line = frame.caretLine;
    if (line == null || frame.caretOpacity <= 0) return null;
    final end = frame.lines[line] * _widths(frame)[line] * width;
    final left = math.min(end + caretGap, width - caretWidth);
    final top = line * lineHeight + (lineHeight - caretHeight) / 2;
    return Rect.fromLTWH(left, top, caretWidth, caretHeight);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final barPaint = Paint()
      ..color = barColor.withValues(alpha: barColor.a * frame.barOpacity);
    final shimmer = frame.shimmer;
    Paint? bandPaint;
    Rect? band;
    if (shimmer != null) {
      final left = -bandWidth + shimmer * (size.width + bandWidth);
      band = Rect.fromLTWH(left, 0, bandWidth, size.height);
      bandPaint = Paint()
        ..shader = LinearGradient(
          colors: [barColor, highlightColor, barColor],
        ).createShader(band);
    }
    for (var i = 0; i < frame.lines.length; i++) {
      final rect = lineRect(frame, i, size.width, lineHeight);
      if (rect == null) continue;
      final pill =
          RRect.fromRectAndRadius(rect, const Radius.circular(barHeight / 2));
      canvas.drawRRect(pill, barPaint);
      if (band != null && bandPaint != null && band.overlaps(rect)) {
        canvas
          ..save()
          ..clipRRect(pill)
          ..drawRect(band, bandPaint)
          ..restore();
      }
    }
    final caret = caretRect(frame, size.width, lineHeight);
    if (caret != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(caret, const Radius.circular(caretWidth / 2)),
        Paint()
          ..color = caretColor.withValues(
              alpha: caretColor.a * frame.caretOpacity.clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant AiCaptionWaitPainter oldDelegate) =>
      oldDelegate.frame != frame ||
      oldDelegate.lineHeight != lineHeight ||
      oldDelegate.barColor != barColor ||
      oldDelegate.highlightColor != highlightColor ||
      oldDelegate.caretColor != caretColor;
}

/// A clock that never stops: x is the time since it started, in seconds.
class _StageClock extends Simulation {
  @override
  double x(double time) => time;

  @override
  double dx(double time) => 1;

  @override
  bool isDone(double time) => false;
}

/// The wait's timeline, in milliseconds since the stage began. The timings
/// follow the motion sample the owner approved (sample 1, variant A).
abstract final class _Timeline {
  // Preparing: the clip rises in, its play mark pops, the scrubber loops.
  static const clipDelayMs = 100;
  static final entranceMs = _ms(PostDeeMotion.stateChange);
  static const playDelayMs = 160;
  static final playFadeMs = _ms(PostDeeMotion.stateExit);
  static const fillStartMs = 300;
  static const fillMs = 1300;
  static const holdMs = 300;
  static const dropMs = 150;
  static const prepCycleMs = fillMs + holdMs + dropMs;
  static const clipRiseFrom = 8.0;
  static const playScaleFrom = 0.6;

  /// Gentle ease-in-out for the scrubber, as in the shared clip art.
  static const fillCurve = Cubic(0.45, 0, 0.55, 1);

  // Writing: the clip leaves, then the lines (four, or the field's rows) are
  // written in a loop.
  static const clipExitMs = 150;
  static const clipExitScale = 0.85;
  static const lineMs = 520.0;

  /// The next line starts when the previous one is this far through.
  static const lineNext = 0.85;
  static const shimmerMs = 900.0;
  static const dimMs = 300.0;
  static const dimTo = 0.4;
  static final caretFadeMs = _ms(PostDeeMotion.stateExit);

  static double lineStartMs(int index) => index * lineNext * lineMs;
  static double get writtenMs => writtenMsFor(4);
  static double get writeCycleMs => writeCycleMsFor(4);

  /// When [lineCount] lines are written, from a writing loop's start.
  static double writtenMsFor(int lineCount) =>
      lineStartMs(lineCount - 1) + lineMs;
  static double writeCycleMsFor(int lineCount) =>
      writtenMsFor(lineCount) + shimmerMs + dimMs;

  static double _ms(Duration duration) =>
      duration.inMicroseconds / Duration.microsecondsPerMillisecond;

  static double _unit(double value) => value.clamp(0.0, 1.0);

  static AiCaptionWaitFrame frame(AiCaptionWaitStage stage, double ms,
          AiCaptionWaitFrame? clipAtWriting, [int lineCount = 4]) =>
      stage == AiCaptionWaitStage.preparing
          ? preparing(ms, lineCount)
          : writing(ms, clipAtWriting, lineCount);

  static AiCaptionWaitFrame preparing(double ms, [int lineCount = 4]) {
    final rise = PostDeeMotion.enter.transform(
        _unit((ms - clipDelayMs) / entranceMs));
    final playSeconds = (ms - playDelayMs) / 1000;
    final double playScale;
    if (playSeconds <= 0) {
      playScale = playScaleFrom;
    } else {
      final spring =
          SpringSimulation(PostDeeSprings.pop, playScaleFrom, 1, 0);
      playScale = spring.isDone(playSeconds) ? 1 : spring.x(playSeconds);
    }
    final playOpacity = PostDeeMotion.enter
        .transform(_unit((ms - playDelayMs) / playFadeMs));
    final double played;
    if (ms < fillStartMs) {
      played = 0;
    } else {
      final loop = (ms - fillStartMs) % prepCycleMs;
      if (loop < fillMs) {
        played = fillCurve.transform(loop / fillMs);
      } else if (loop < fillMs + holdMs) {
        played = 1;
      } else {
        // The shared clip has no opacity for its played part, so the part
        // runs back quickly instead of fading.
        played = 1 -
            PostDeeMotion.exit
                .transform(_unit((loop - fillMs - holdMs) / dropMs));
      }
    }
    return AiCaptionWaitFrame(
      clipOpacity: rise,
      clipRise: clipRiseFrom * (1 - rise),
      played: played,
      playScale: playScale,
      playOpacity: playOpacity,
      lines: lineCount == 4 ? const [0, 0, 0, 0] : List.filled(lineCount, 0.0),
    );
  }

  static AiCaptionWaitFrame writing(
      double ms, AiCaptionWaitFrame? clipAtWriting, [int lineCount = 4]) {
    var clipOpacity = 0.0;
    var clipScale = 1.0;
    final clip = clipAtWriting;
    if (clip != null && ms < clipExitMs) {
      final leave = PostDeeMotion.exit.transform(_unit(ms / clipExitMs));
      clipOpacity = clip.clipOpacity * (1 - leave);
      clipScale = clip.clipScale + (clipExitScale - clip.clipScale) * leave;
    }
    final lines = List.filled(lineCount, 0.0);
    int? caretLine;
    var caretOpacity = 0.0;
    double? shimmer;
    var barOpacity = 1.0;
    if (ms >= clipExitMs) {
      final writtenMs = writtenMsFor(lineCount);
      final loop = (ms - clipExitMs) % writeCycleMsFor(lineCount);
      for (var i = 0; i < lineCount; i++) {
        final start = lineStartMs(i);
        if (loop >= start) {
          lines[i] =
              PostDeeMotion.enter.transform(_unit((loop - start) / lineMs));
          if (loop < writtenMs) caretLine = i;
        }
      }
      if (loop < writtenMs) {
        caretOpacity = 1;
      } else if (loop < writtenMs + caretFadeMs) {
        caretLine = lineCount - 1;
        caretOpacity = 1 - _unit((loop - writtenMs) / caretFadeMs);
      }
      if (loop >= writtenMs && loop < writtenMs + shimmerMs) {
        shimmer = (loop - writtenMs) / shimmerMs;
      }
      if (loop >= writtenMs + shimmerMs) {
        barOpacity = 1 -
            (1 - dimTo) *
                PostDeeMotion.enter
                    .transform(_unit((loop - writtenMs - shimmerMs) / dimMs));
      }
    }
    return AiCaptionWaitFrame(
      clipOpacity: clipOpacity,
      clipRise: clip?.clipRise ?? 0,
      clipScale: clipScale,
      played: clip?.played ?? 0,
      playScale: clip?.playScale ?? 1,
      playOpacity: clip?.playOpacity ?? 1,
      lines: lines,
      barOpacity: barOpacity,
      caretLine: caretOpacity > 0 ? caretLine : null,
      caretOpacity: caretOpacity,
      shimmer: shimmer,
    );
  }
}

/// Places [AiCaptionWaitArt] over a caption [field]'s text area while
/// [stage] is set, without changing the field's size or catching taps.
///
/// The art is aligned with the field's first text row: the overlay measures
/// the field's editable text after layout (only while the art is wanted)
/// and uses its offset, width, line height and rows: the art writes as many
/// lines as the text area has rows, up to four, so it never runs past the
/// field's text. When [stage] becomes null the art fades out
/// ([PostDeeMotion.stateExit]), at once when motion is not allowed.
class AiCaptionWaitOverlay extends StatefulWidget {
  const AiCaptionWaitOverlay({
    super.key,
    required this.field,
    this.stage,
    this.animate = true,
    this.delay = Duration.zero,
  });

  final Widget field;

  /// The wait stage while the art should show, or null to hide it.
  final AiCaptionWaitStage? stage;
  final bool animate;

  /// Passed to [AiCaptionWaitArt.delay].
  final Duration delay;

  /// Key of the art while it shows (or fades out).
  static const artKey = ValueKey('uploader-ai-caption-wait-art');

  @override
  State<AiCaptionWaitOverlay> createState() => _AiCaptionWaitOverlayState();
}

typedef _ArtSlot = ({
  double left,
  double top,
  double width,
  double lineHeight,
  int rows,
});

class _AiCaptionWaitOverlayState extends State<AiCaptionWaitOverlay> {
  _ArtSlot? _slot;
  bool _measureScheduled = false;

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    // A post-frame callback requests no frame of its own.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (mounted && widget.stage != null) _measure();
    });
  }

  static RenderEditable? _findEditable(RenderObject node) {
    if (node is RenderEditable) return node;
    RenderEditable? found;
    node.visitChildren((child) => found ??= _findEditable(child));
    return found;
  }

  void _measure() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final editable = _findEditable(box);
    if (editable == null || !editable.hasSize || !editable.attached) return;
    final origin = editable.localToGlobal(Offset.zero, ancestor: box);
    final lineHeight = editable.preferredLineHeight;
    final slot = (
      left: origin.dx,
      top: origin.dy,
      width: editable.size.width,
      lineHeight: lineHeight,
      rows: lineHeight <= 0
          ? 4
          : (editable.size.height / lineHeight).round().clamp(1, 4),
    );
    if (slot != _slot) setState(() => _slot = slot);
  }

  @override
  Widget build(BuildContext context) {
    final stage = widget.stage;
    if (stage != null) _scheduleMeasure();
    final slot = _slot;
    final motion = postDeeMotionAllowed(context, animate: widget.animate);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.field,
        if (slot != null)
          Positioned(
            left: slot.left,
            top: slot.top,
            width: slot.width,
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: motion ? PostDeeMotion.stateChange : Duration.zero,
                reverseDuration:
                    motion ? PostDeeMotion.stateExit : Duration.zero,
                switchInCurve: PostDeeMotion.enter,
                switchOutCurve: PostDeeMotion.exit,
                layoutBuilder: (current, previous) => Stack(
                  alignment: AlignmentDirectional.topStart,
                  children: [...previous, if (current != null) current],
                ),
                child: stage == null
                    ? const SizedBox.shrink()
                    : AiCaptionWaitArt(
                        key: AiCaptionWaitOverlay.artKey,
                        stage: stage,
                        lineHeight: slot.lineHeight,
                        lineCount: slot.rows,
                        delay: widget.delay,
                        animate: widget.animate,
                      ),
              ),
            ),
          ),
      ],
    );
  }
}
