import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import 'channel_trim.dart';
import 'clip_split_localizations.dart';
import 'clip_split_plan.dart';
import 'video_trim_localizations.dart';
import 'video_trim_screen.dart' show VideoTrimNudgeGroup;
import 'video_trim_strip.dart';

const _ticksPerSecond = 1000000;

// The source frame rate is not known here; 30 fps matches the trimmer.
const _frameTicks = _ticksPerSecond ~/ 30;

int _ticks(double seconds) => (seconds * _ticksPerSecond).round();

int _clampTicks(int value, int lowest, int highest) =>
    value < lowest ? lowest : (value > highest ? highest : value);

/// Opens [ClipSplitPartScreen]. Returns the plan with the new range, or null
/// when the seller closes it without saving.
Future<ClipSplitPlan?> showClipSplitPartScreen(
  BuildContext context, {
  required SocialPlatform platform,
  required int index,
  required ClipSplitSegment segment,
  required double sourceDurationSeconds,
  required double availableStartSeconds,
  required double availableEndSeconds,
  required double minimumDurationSeconds,
  required double maximumDurationSeconds,
  required bool shared,
  required AuthSessionBinding owner,
  required ClipSplitPlan Function(ClipSplitSegment segment) validate,
  required ValueListenable<List<Uint8List?>> frames,
  Future<void> Function(ClipSplitSegment segment)? onPreview,
}) =>
    Navigator.of(context).push<ClipSplitPlan>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ClipSplitPartScreen(
        platform: platform,
        index: index,
        segment: segment,
        sourceDurationSeconds: sourceDurationSeconds,
        availableStartSeconds: availableStartSeconds,
        availableEndSeconds: availableEndSeconds,
        minimumDurationSeconds: minimumDurationSeconds,
        maximumDurationSeconds: maximumDurationSeconds,
        shared: shared,
        owner: owner,
        validate: validate,
        frames: frames,
        onPreview: onPreview,
      ),
    ));

/// Moves one part of a split plan with the same frame strip and buttons as
/// "เลือกช่วงคลิป". A part stays between its neighbours and inside its
/// channel's length limits; an untouched end keeps its exact microseconds.
/// Nothing is cut or uploaded here.
class ClipSplitPartScreen extends StatefulWidget {
  const ClipSplitPartScreen({
    super.key,
    required this.platform,
    required this.index,
    required this.segment,
    required this.sourceDurationSeconds,
    required this.availableStartSeconds,
    required this.availableEndSeconds,
    required this.minimumDurationSeconds,
    required this.maximumDurationSeconds,
    required this.shared,
    required this.owner,
    required this.validate,
    required this.frames,
    this.onPreview,
  });

  final SocialPlatform platform;

  /// Zero-based part number.
  final int index;
  final ClipSplitSegment segment;
  final double sourceDurationSeconds;

  /// Where the previous part ends and the next one starts.
  final double availableStartSeconds;
  final double availableEndSeconds;
  final double minimumDurationSeconds;
  final double maximumDurationSeconds;

  /// The plan uses the same parts on every channel.
  final bool shared;
  final AuthSessionBinding owner;
  final ClipSplitPlan Function(ClipSplitSegment segment) validate;

  /// Stills across the whole clip, shared with the split screen.
  final ValueListenable<List<Uint8List?>> frames;
  final Future<void> Function(ClipSplitSegment segment)? onPreview;

  @override
  State<ClipSplitPartScreen> createState() => _ClipSplitPartScreenState();
}

class _ClipSplitPartScreenState extends State<ClipSplitPartScreen> {
  late int _start = _ticks(widget.segment.startSeconds);
  late int _end = _ticks(widget.segment.endSeconds);
  bool _previewing = false;
  ClipSplitPlanProblem? _problem;
  String? _previewError;

  int get _source => math.max(0, _ticks(widget.sourceDurationSeconds));
  int get _lower => math.max(0, _ticks(widget.availableStartSeconds));
  int get _upper => math.min(_source, _ticks(widget.availableEndSeconds));
  int get _minimum => math.max(1, _ticks(widget.minimumDurationSeconds));
  int get _maximum => _ticks(widget.maximumDurationSeconds);

  bool get _editable => widget.owner.isCurrent && !_previewing;

  ClipSplitSegment get _segment => ClipSplitSegment(
      startSeconds: _start / _ticksPerSecond,
      endSeconds: _end / _ticksPerSecond);

  @override
  void initState() {
    super.initState();
    PostDeeAuthSessionStore.instance.addListener(_sessionChanged);
  }

  @override
  void dispose() {
    PostDeeAuthSessionStore.instance.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (mounted && !widget.owner.isCurrent) setState(() {});
  }

  // ---- Range bounds, in microseconds --------------------------------------

  (int, int)? _withStart(int target) {
    final lowest = math.max(_lower, _end - _maximum);
    final highest = _end - _minimum;
    if (lowest > highest) return null;
    return (_clampTicks(target, lowest, highest), _end);
  }

  (int, int)? _withEnd(int target) {
    final lowest = _start + _minimum;
    final highest = math.min(_upper, _start + _maximum);
    if (lowest > highest) return null;
    return (_start, _clampTicks(target, lowest, highest));
  }

  (int, int)? _movedTo(int target) {
    final length = _end - _start;
    final highest = _upper - length;
    if (_lower > highest) return null;
    final start = _clampTicks(target, _lower, highest);
    return (start, start + length);
  }

  (int, int)? _nudged(VideoTrimEdge edge, int steps) => switch (edge) {
        VideoTrimEdge.start => _withStart(_start + steps * _frameTicks),
        VideoTrimEdge.end => _withEnd(_end + steps * _frameTicks),
        VideoTrimEdge.window => _movedTo(_start + steps * _ticksPerSecond),
      };

  void _apply((int, int)? range) {
    if (!_editable || range == null) return;
    if (range.$1 == _start && range.$2 == _end) return;
    setState(() {
      _start = range.$1;
      _end = range.$2;
      _problem = null;
      _previewError = null;
    });
  }

  VoidCallback? _nudge(VideoTrimEdge edge, int steps) {
    if (!_editable) return null;
    final next = _nudged(edge, steps);
    if (next == null || (next.$1 == _start && next.$2 == _end)) return null;
    return () => _apply(next);
  }

  String _time(int ticks) => formatTrimTime(ticks / _ticksPerSecond);

  String _window((int, int)? range) => range == null
      ? '${_time(_start)}–${_time(_end)}'
      : '${_time(range.$1)}–${_time(range.$2)}';

  // ---- Actions ------------------------------------------------------------

  ClipSplitPlan? _validated() {
    try {
      return widget.validate(_segment);
    } on ClipSplitPlanException catch (error) {
      setState(() => _problem = error.problem);
      return null;
    }
  }

  Future<void> _preview() async {
    final onPreview = widget.onPreview;
    if (onPreview == null || !_editable || _validated() == null) return;
    setState(() {
      _previewing = true;
      _previewError = null;
    });
    try {
      await onPreview(_segment);
    } catch (_) {
      if (mounted && widget.owner.isCurrent) {
        setState(() => _previewError = clipSplitText(
            context,
            'ยังเปิดตัวอย่างคลิปไม่ได้ ลองอีกครั้ง',
            'Could not open the video preview. Try again.'));
      }
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  void _save() {
    if (!_editable) return;
    final plan = _validated();
    if (plan != null && widget.owner.isCurrent) Navigator.pop(context, plan);
  }

  // ---- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final owned = widget.owner.isCurrent;
    final startLabel = trimText(context, 'จุดเริ่ม', 'Start point');
    final endLabel = trimText(context, 'จุดจบ', 'End point');
    final start = _time(_start);
    final end = _time(_end);
    final number = widget.index + 1;
    return PopScope(
      canPop: !_previewing,
      child: Scaffold(
        key: const ValueKey('clip-split-range-dialog'),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: 0,
          leading: IconButton(
            key: const ValueKey('clip-split-range-cancel'),
            tooltip: trimText(context, 'ปิด', 'Close'),
            icon: const Icon(Icons.close_rounded),
            onPressed: _previewing ? null : () => Navigator.of(context).pop(),
          ),
          title: Text(
            clipSplitText(
                context,
                'ปรับตอน $number · ${thaiChannelLabel(widget.platform)}',
                'Edit part $number · ${widget.platform.localizedLabel(postDeeLanguageCode(context))}'),
            style: AppTheme.sectionTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            key: const ValueKey('clip-split-range-scroll'),
            padding: AppTheme.screenPadding,
            children: [
              if (!owned) ...[
                PostDeeNotice(
                  key: const ValueKey('clip-split-range-error'),
                  message: clipSplitText(
                      context,
                      'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดคลิปอีกครั้ง',
                      'You switched PostDee accounts. Please reopen the video.'),
                ),
                const SizedBox(height: AppTheme.spaceLg),
              ] else ...[
                _still(context),
                const SizedBox(height: AppTheme.spaceLg),
              ],
              PostDeeBalancedWrap(child: Text(
                keepWordsTogether(trimText(context, 'เริ่ม $start · จบ $end',
                    'Start $start · End $end')),
                key: const ValueKey('clip-split-range-label'),
                style: AppTheme.bodyStrong,
              )),
              const SizedBox(height: AppTheme.spaceXs),
              PostDeeBalancedWrap(child: Text(
                keepWordsTogether(trimText(
                    context,
                    'ใช้ ${_time(_end - _start)} จากสูงสุด ${_time(_maximum)}',
                    'Using ${_time(_end - _start)} of ${_time(_maximum)} max')),
                style: AppTheme.captionText
                    .copyWith(color: AppTheme.textSecondary),
              )),
              const SizedBox(height: AppTheme.spaceMd),
              ValueListenableBuilder<List<Uint8List?>>(
                valueListenable: widget.frames,
                builder: (context, frames, _) => VideoTrimStrip(
                  key: const ValueKey('clip-split-range-strip'),
                  sourceDurationSeconds: widget.sourceDurationSeconds,
                  range: ChannelTrimRange(
                      startSeconds: _start / _ticksPerSecond,
                      endSeconds: _end / _ticksPerSecond),
                  frames: owned ? frames : List.filled(frames.length, null),
                  enabled: _editable,
                  onStartChanged: (seconds) =>
                      _apply(_withStart(_ticks(seconds))),
                  onEndChanged: (seconds) => _apply(_withEnd(_ticks(seconds))),
                  onWindowMoved: (seconds) => _apply(_movedTo(_ticks(seconds))),
                  startSemantics: VideoTrimStripSemantics(
                    label: startLabel,
                    value: start,
                    onIncrease: _nudge(VideoTrimEdge.start, 1),
                    onDecrease: _nudge(VideoTrimEdge.start, -1),
                    increasedValue:
                        _time(_nudged(VideoTrimEdge.start, 1)?.$1 ?? _start),
                    decreasedValue:
                        _time(_nudged(VideoTrimEdge.start, -1)?.$1 ?? _start),
                  ),
                  endSemantics: VideoTrimStripSemantics(
                    label: endLabel,
                    value: end,
                    onIncrease: _nudge(VideoTrimEdge.end, 1),
                    onDecrease: _nudge(VideoTrimEdge.end, -1),
                    increasedValue:
                        _time(_nudged(VideoTrimEdge.end, 1)?.$2 ?? _end),
                    decreasedValue:
                        _time(_nudged(VideoTrimEdge.end, -1)?.$2 ?? _end),
                  ),
                  windowSemantics: VideoTrimStripSemantics(
                    label: trimText(context, 'ช่วงที่เลือก', 'Selected section'),
                    value: _window(null),
                    onIncrease: _nudge(VideoTrimEdge.window, 1),
                    onDecrease: _nudge(VideoTrimEdge.window, -1),
                    increasedValue: _window(_nudged(VideoTrimEdge.window, 1)),
                    decreasedValue: _window(_nudged(VideoTrimEdge.window, -1)),
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.spaceSm),
              PostDeeBalancedWrap(child: Text(
                keepWordsTogether(clipSplitText(
                    context,
                    'เลื่อนได้ในช่วง ${_time(_lower)}–${_time(_upper)} ไม่ทับตอนอื่น',
                    'Moves within ${_time(_lower)}–${_time(_upper)} without overlapping other parts')),
                key: const ValueKey('clip-split-range-available'),
                style: AppTheme.captionText
                    .copyWith(color: AppTheme.textSecondary),
              )),
              const SizedBox(height: AppTheme.spaceLg),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: VideoTrimNudgeGroup(
                      label: startLabel,
                      earlierKey:
                          const ValueKey('clip-split-range-start-earlier'),
                      laterKey: const ValueKey('clip-split-range-start-later'),
                      earlierLabel: trimText(
                          context,
                          'เลื่อนจุดเริ่มถอยหลัง 1 เฟรม',
                          'Move start 1 frame earlier'),
                      laterLabel: trimText(
                          context,
                          'เลื่อนจุดเริ่มไปข้างหน้า 1 เฟรม',
                          'Move start 1 frame later'),
                      onEarlier: _nudge(VideoTrimEdge.start, -1),
                      onLater: _nudge(VideoTrimEdge.start, 1),
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceMd),
                  Expanded(
                    child: VideoTrimNudgeGroup(
                      label: endLabel,
                      earlierKey:
                          const ValueKey('clip-split-range-end-earlier'),
                      laterKey: const ValueKey('clip-split-range-end-later'),
                      earlierLabel: trimText(
                          context,
                          'เลื่อนจุดจบถอยหลัง 1 เฟรม',
                          'Move end 1 frame earlier'),
                      laterLabel: trimText(
                          context,
                          'เลื่อนจุดจบไปข้างหน้า 1 เฟรม',
                          'Move end 1 frame later'),
                      onEarlier: _nudge(VideoTrimEdge.end, -1),
                      onLater: _nudge(VideoTrimEdge.end, 1),
                    ),
                  ),
                ],
              ),
              if (widget.shared) ...[
                const SizedBox(height: AppTheme.spaceLg),
                PostDeeNotice(
                  subtle: true,
                  icon: Icons.info_outline_rounded,
                  message: keepWordsTogether(clipSplitText(
                      context,
                      'ใช้ช่วงเวลานี้กับทุกช่องทางที่เลือก',
                      'Apply this section to every selected channel.')),
                ),
              ],
              if (_problem != null && owned) ...[
                const SizedBox(height: AppTheme.spaceLg),
                PostDeeNotice(
                  key: const ValueKey('clip-split-range-error'),
                  message: keepWordsTogether(
                      clipSplitProblemText(context, _problem!)),
                ),
              ],
              if (_previewError != null) ...[
                const SizedBox(height: AppTheme.spaceLg),
                PostDeeNotice(message: keepWordsTogether(_previewError!)),
              ],
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                AppTheme.spaceSm, AppTheme.spaceLg, AppTheme.spaceLg),
            child: PostDeePressFeedback(
              child: FilledButton(
                key: const ValueKey('clip-split-range-save'),
                onPressed: _editable ? _save : null,
                child: PostDeeOneLine(
                    child:
                        Text(trimText(context, 'ใช้ช่วงนี้', 'Use this section'))),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The strip's still nearest the part's start, with a play button that
  /// opens the full-screen preview of exactly this part.
  Widget _still(BuildContext context) {
    final height =
        (MediaQuery.sizeOf(context).height * 0.3).clamp(140.0, 280.0);
    final duration = widget.sourceDurationSeconds;
    return Center(
      child: SizedBox(
        height: height,
        width: height * 9 / 16,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ValueListenableBuilder<List<Uint8List?>>(
                  valueListenable: widget.frames,
                  builder: (context, frames, _) {
                    if (frames.isEmpty || duration <= 0) {
                      return const SizedBox.shrink();
                    }
                    final position = (_start / _ticksPerSecond) / duration;
                    final index = (position * frames.length)
                        .floor()
                        .clamp(0, frames.length - 1);
                    final bytes = frames[index];
                    if (bytes == null) return const SizedBox.shrink();
                    return Image.memory(bytes,
                        fit: BoxFit.cover, gaplessPlayback: true);
                  },
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: AppTheme.spaceSm,
                  child: Center(
                    child: PostDeePressFeedback(
                      child: IconButton.filled(
                        key: const ValueKey('clip-split-range-preview'),
                        tooltip: clipSplitText(
                            context, 'ดูตัวอย่างตอนที่เลือก', 'Preview this part'),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.55),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor:
                              Colors.black.withValues(alpha: 0.35),
                          disabledForegroundColor:
                              Colors.white.withValues(alpha: 0.5),
                          minimumSize: const Size.square(48),
                        ),
                        onPressed: widget.onPreview != null && _editable
                            ? _preview
                            : null,
                        icon: const Icon(Icons.play_arrow_rounded),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
