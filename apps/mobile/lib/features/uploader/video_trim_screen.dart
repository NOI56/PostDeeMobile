import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/auth/auth_session.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import 'channel_trim.dart';
import 'platform_publish_preflight.dart';
import 'post_video_immersive_frame.dart' show postVideoStillOnScreen;
import 'video_scrubbing.dart';
import 'video_strip_stills.dart';
import 'video_trim_localizations.dart';
import 'video_trim_strip.dart';

/// Reads one still of [video] at [frameTimeMs]; null when it cannot.
typedef VideoTrimFrameSource = Future<Uint8List?> Function(
    File video, int frameTimeMs);

/// Pushes [VideoTrimScreen] as a full-screen route. Returns a range for EVERY
/// key of [rules] (each passes [validateChannelTrimRange]), or null when
/// closed without confirming.
Future<Map<SocialPlatform, ChannelTrimRange>?> showVideoTrimScreen(
  BuildContext context, {
  required File videoFile,
  required double sourceDurationSeconds,
  required Map<SocialPlatform, PlatformVideoDurationRule> rules,
  Map<SocialPlatform, ChannelTrimRange> initialRanges = const {},
  SocialPlatform? initialPlatform,
  double? frameRate,
  VideoTrimFrameSource? frameSource,
  AuthSessionBinding? ownerSession,
}) =>
    Navigator.of(context).push<Map<SocialPlatform, ChannelTrimRange>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VideoTrimScreen(
          videoFile: videoFile,
          sourceDurationSeconds: sourceDurationSeconds,
          rules: rules,
          initialRanges: initialRanges,
          initialPlatform: initialPlatform,
          frameRate: frameRate,
          frameSource: frameSource,
          ownerSession: ownerSession,
        ),
      ),
    );

/// Lets the seller choose which part of the clip each over-length channel
/// receives. Only ranges are chosen here: nothing is encoded or uploaded, and
/// the original clip is never changed.
class VideoTrimScreen extends StatefulWidget {
  const VideoTrimScreen({
    super.key,
    required this.videoFile,
    required this.sourceDurationSeconds,
    required this.rules,
    this.initialRanges = const {},
    this.initialPlatform,
    this.frameRate,
    this.frameSource,
    this.ownerSession,
  });

  final File videoFile;
  final double sourceDurationSeconds;

  /// The channels being trimmed (non-empty), with their duration rules.
  final Map<SocialPlatform, PlatformVideoDurationRule> rules;

  /// Ranges to start from; a missing or invalid one starts automatic.
  final Map<SocialPlatform, ChannelTrimRange> initialRanges;

  /// The channel shown first.
  final SocialPlatform? initialPlatform;

  /// Source frames per second; null uses 30.
  final double? frameRate;

  /// Stills for the strip; null reads them with FFmpeg.
  final VideoTrimFrameSource? frameSource;

  /// When this stops being current, the screen shows a notice and never
  /// returns ranges.
  final AuthSessionBinding? ownerSession;

  @override
  State<VideoTrimScreen> createState() => _VideoTrimScreenState();
}

const _microsecondsPerSecond = 1000000;
const _frameCount = 9;

/// Stills made at the same time. One at a time filled the strip slowly; three
/// leaves room for the preview and other video work running alongside.
const _frameLoadLanes = 3;
const _defaultFrameRate = 30.0;

int _us(double seconds) => (seconds * _microsecondsPerSecond).round();

int _clampUs(int value, int lowest, int highest) =>
    value < lowest ? lowest : (value > highest ? highest : value);

class _VideoTrimScreenState extends State<VideoTrimScreen>
    with WidgetsBindingObserver {
  late final AuthSessionBinding _owner;
  late final List<SocialPlatform> _channels;
  final _ranges = <SocialPlatform, ChannelTrimRange>{};
  late SocialPlatform _active;
  bool _samePart = false;
  bool _ownerChanged = false;
  bool _disposed = false;
  String? _rangeProblem;

  late List<Uint8List?> _frames;

  VideoPlayerController? _controller;
  Timer? _initializeTimeout;
  bool _previewLoading = true;
  bool _previewFailed = false;
  bool _commandPending = false;
  bool _seekBusy = false;
  Duration? _pendingSeek;
  bool _pendingScrub = false;

  // The player's scrubbing mode while a handle is dragged (see
  // video_scrubbing.dart); off for the last seek and before playing.
  final _scrubbing = VideoScrubbingMode();

  // ---- Range bounds, in microseconds -------------------------------------

  int get _sourceUs => math.max(0, _us(widget.sourceDurationSeconds));

  int get _frameUs {
    final rate = widget.frameRate;
    final fps =
        rate != null && rate.isFinite && rate > 0 ? rate : _defaultFrameRate;
    return math.max(1, (_microsecondsPerSecond / fps).round());
  }

  Iterable<PlatformVideoDurationRule> get _activeRules => _samePart
      ? _channels.map((platform) => widget.rules[platform]!)
      : [widget.rules[_active]!];

  int _maxUsFor(Iterable<PlatformVideoDurationRule> rules) => math.min(
      _sourceUs,
      rules
          .map((rule) => _us(channelTrimMaximumSeconds(rule)))
          .reduce(math.min));

  int _minUsFor(Iterable<PlatformVideoDurationRule> rules) => rules
      .map((rule) => _us(channelTrimMinimumSeconds(rule)))
      .reduce(math.max);

  int get _maxUs => _maxUsFor(_activeRules);

  int get _minUs => math.min(_minUsFor(_activeRules), _maxUs);

  bool get _canShare {
    final all = _channels.map((platform) => widget.rules[platform]!);
    return _minUsFor(all) <= _maxUsFor(all);
  }

  bool get _editable => !_ownerChanged;

  ChannelTrimRange get _range => _ranges[_active]!;

  ChannelTrimRange _make(int startUs, int endUs) => ChannelTrimRange.snapped(
        startSeconds: startUs / _microsecondsPerSecond,
        endSeconds: endUs / _microsecondsPerSecond,
      );

  /// [range] moved and resized as little as possible to fit [minUs]–[maxUs].
  ChannelTrimRange _fit(ChannelTrimRange range, int minUs, int maxUs) {
    final length =
        _clampUs(_us(range.endSeconds) - _us(range.startSeconds), minUs, maxUs);
    final start =
        _clampUs(_us(range.startSeconds), 0, math.max(0, _sourceUs - length));
    return _make(start, start + length);
  }

  ChannelTrimRange _withStart(int targetUs) {
    final end = _us(_range.endSeconds);
    final lowest = math.max(0, end - _maxUs);
    final highest = end - _minUs;
    if (lowest > highest) return _range;
    return _make(_clampUs(targetUs, lowest, highest), end);
  }

  ChannelTrimRange _withEnd(int targetUs) {
    final start = _us(_range.startSeconds);
    final lowest = start + _minUs;
    final highest = math.min(_sourceUs, start + _maxUs);
    if (lowest > highest) return _range;
    return _make(start, _clampUs(targetUs, lowest, highest));
  }

  ChannelTrimRange _movedTo(int targetStartUs) {
    final start = _us(_range.startSeconds);
    final length = _us(_range.endSeconds) - start;
    final next = _clampUs(targetStartUs, 0, math.max(0, _sourceUs - length));
    return _make(next, next + length);
  }

  // ---- Lifecycle ----------------------------------------------------------

  @override
  void initState() {
    super.initState();
    _owner = widget.ownerSession ??
        PostDeeAuthSessionStore.instance.captureSession();
    _ownerChanged = !_owner.isCurrent;
    PostDeeAuthSessionStore.instance.addListener(_sessionChanged);
    WidgetsBinding.instance.addObserver(this);

    _channels = [
      for (final platform in SocialPlatform.values)
        if (widget.rules.containsKey(platform)) platform,
    ];
    assert(_channels.isNotEmpty, 'VideoTrimScreen needs at least one rule');
    final initial = widget.initialPlatform;
    _active = initial != null && _channels.contains(initial)
        ? initial
        : _channels.first;
    for (final platform in _channels) {
      final rule = widget.rules[platform]!;
      final given = widget.initialRanges[platform];
      _ranges[platform] = given != null &&
              validateChannelTrimRange(given,
                      sourceDurationSeconds: widget.sourceDurationSeconds,
                      rule: rule) ==
                  null
          ? given
          : automaticChannelTrimRange(
              sourceDurationSeconds: widget.sourceDurationSeconds, rule: rule);
    }
    _samePart = _channels.length > 1 &&
        _canShare &&
        _channels.every((platform) => _ranges[platform] == _range);

    _frames = List<Uint8List?>.filled(_frameCount, null);
    if (_ownerChanged) {
      _previewLoading = false;
      _previewFailed = true;
    } else {
      unawaited(_initializePreview());
      unawaited(_loadFrames());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance.removeListener(_sessionChanged);
    _initializeTimeout?.cancel();
    _initializeTimeout = null;
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_videoChanged);
    if (controller != null) unawaited(controller.dispose().catchError((_) {}));
    super.dispose();
  }

  void _sessionChanged() {
    if (_disposed || _owner.isCurrent || _ownerChanged) return;
    _pausePreview();
    setState(() {
      _ownerChanged = true;
      // The stills and the picture belong to the account that opened them.
      _frames = List<Uint8List?>.filled(_frameCount, null);
      _previewFailed = true;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A window on top (a call, a chat bubble) is not leaving the app.
    if (!postVideoStillOnScreen(state)) _pausePreview();
  }

  // ---- Frame strip --------------------------------------------------------

  Future<void> _loadFrames() async {
    final durationMs =
        math.max(0, (widget.sourceDurationSeconds * 1000).floor());
    final source = widget.frameSource ??
        (File video, int frameTimeMs) => readStripStill(video, frameTimeMs,
            toleranceMs: stripStillToleranceMs(durationMs, _frameCount),
            isCurrent: () => !_disposed && _owner.isCurrent);
    // Spread across the strip first, so every part soon has a near still.
    final order = spreadStillOrder(_frameCount);
    var next = 0;

    // Each lane takes the next still in turn; every still lands in its own
    // slot however the lanes finish, and a failed one stays a placeholder.
    Future<void> lane() async {
      while (next < _frameCount) {
        if (_disposed || !_owner.isCurrent || _ownerChanged) return;
        final i = order[next++];
        final timeMs = ((i + 0.5) / _frameCount * durationMs).round();
        Uint8List? bytes;
        try {
          bytes = await source(widget.videoFile, timeMs);
        } catch (_) {
          bytes = null;
        }
        if (_disposed || !_owner.isCurrent || _ownerChanged) return;
        if (bytes != null && bytes.isNotEmpty) {
          setState(() => _frames[i] = bytes);
        }
      }
    }

    await Future.wait([
      for (var count = 0; count < _frameLoadLanes; count++) lane(),
    ]);
  }

  // ---- Preview ------------------------------------------------------------

  Future<void> _initializePreview() async {
    final controller = VideoPlayerController.file(widget.videoFile);
    _controller = controller;
    _initializeTimeout = Timer(const Duration(seconds: 15), () {
      _initializeTimeout = null;
      if (!_disposed && identical(_controller, controller) && _previewLoading) {
        setState(() {
          _previewLoading = false;
          _previewFailed = true;
        });
      }
    });
    try {
      await controller.initialize();
      if (_disposed || !identical(_controller, controller)) return;
      if (!_owner.isCurrent || !_previewLoading) return;
      await controller.seekTo(_toDuration(_range.startSeconds));
      if (_disposed || !identical(_controller, controller)) return;
      controller.addListener(_videoChanged);
      _initializeTimeout?.cancel();
      _initializeTimeout = null;
      setState(() => _previewLoading = false);
    } catch (_) {
      _initializeTimeout?.cancel();
      _initializeTimeout = null;
      if (!_disposed) {
        setState(() {
          _previewLoading = false;
          _previewFailed = true;
        });
      }
    }
  }

  bool get _previewReady =>
      !_previewLoading && !_previewFailed && _controller != null;

  Duration _toDuration(double seconds) =>
      Duration(microseconds: math.max(0, _us(seconds)));

  void _videoChanged() {
    final controller = _controller;
    if (controller == null || _disposed) return;
    final value = controller.value;
    if (value.hasError) {
      if (!_previewFailed) setState(() => _previewFailed = true);
      return;
    }
    if (!value.isPlaying || _seekBusy || _commandPending) return;
    final start = _toDuration(_range.startSeconds);
    final end = _toDuration(_range.endSeconds);
    // Only the chosen part plays, round and round.
    if (value.position >= end ||
        value.position < start - const Duration(milliseconds: 250)) {
      _requestSeek(start);
    }
  }

  void _requestSeek(Duration target, {bool scrub = false}) {
    if (!_previewReady) return;
    _pendingSeek = target;
    _pendingScrub = scrub;
    if (_seekBusy) return;
    unawaited(_drainSeeks());
  }

  // Seeks are coalesced so a fast drag never queues up stale positions.
  Future<void> _drainSeeks() async {
    _seekBusy = true;
    try {
      while (_pendingSeek != null) {
        final controller = _controller;
        if (controller == null || _disposed) break;
        final target = _pendingSeek!;
        final scrub = _pendingScrub;
        _pendingSeek = null;
        await _scrubbing.scrubWith(scrub ? controller : null);
        await controller.seekTo(target);
      }
    } catch (_) {
      // A failed seek leaves the last picture; the trimmer still works.
    } finally {
      _seekBusy = false;
      _pendingSeek = null;
    }
  }

  void _pausePreview() {
    final controller = _controller;
    if (controller == null || !controller.value.isPlaying) return;
    unawaited(controller.pause().catchError((_) {}));
  }

  Future<void> _togglePlayback() async {
    final controller = _controller;
    if (controller == null ||
        !_previewReady ||
        _commandPending ||
        _ownerChanged ||
        !_owner.isCurrent) {
      return;
    }
    setState(() => _commandPending = true);
    try {
      if (controller.value.isPlaying) {
        await controller.pause();
      } else {
        final start = _toDuration(_range.startSeconds);
        final end = _toDuration(_range.endSeconds);
        final position = controller.value.position;
        if (position < start ||
            position >= end - const Duration(milliseconds: 100)) {
          await controller.seekTo(start);
        }
        // Scrubbing mode skips the sound: off before playing.
        await _scrubbing.stop();
        if (_disposed || _ownerChanged || !_owner.isCurrent) return;
        await controller.play();
        if (_disposed || _ownerChanged || !_owner.isCurrent) {
          await controller.pause();
        }
      }
    } catch (_) {
      if (!_disposed) setState(() => _previewFailed = true);
    } finally {
      if (!_disposed) setState(() => _commandPending = false);
    }
  }

  /// Shows the frame at the edge the seller is working on; [scrub] while a
  /// handle is still being dragged.
  void _showEdge(VideoTrimEdge edge, {bool scrub = false}) {
    _pausePreview();
    final range = _range;
    final seconds = switch (edge) {
      VideoTrimEdge.end => math.max(range.startSeconds,
          range.endSeconds - _frameUs / _microsecondsPerSecond),
      _ => range.startSeconds,
    };
    _requestSeek(_toDuration(seconds), scrub: scrub);
  }

  // ---- Editing ------------------------------------------------------------

  void _apply(ChannelTrimRange range, VideoTrimEdge edge,
      {bool scrub = false}) {
    if (!_editable || range == _range) return;
    setState(() {
      _rangeProblem = null;
      if (_samePart) {
        for (final platform in _channels) {
          _ranges[platform] = range;
        }
      } else {
        _ranges[_active] = range;
      }
    });
    _showEdge(edge, scrub: scrub);
  }

  void _dragEnded(VideoTrimEdge edge) {
    // After moving the end, the preview goes back to the part's start.
    _showEdge(edge == VideoTrimEdge.end ? VideoTrimEdge.start : edge);
  }

  ChannelTrimRange _nudged(VideoTrimEdge edge, int frames) => switch (edge) {
        VideoTrimEdge.start =>
          _withStart(_us(_range.startSeconds) + frames * _frameUs),
        VideoTrimEdge.end =>
          _withEnd(_us(_range.endSeconds) + frames * _frameUs),
        VideoTrimEdge.window =>
          _movedTo(_us(_range.startSeconds) + frames * _microsecondsPerSecond),
      };

  VoidCallback? _nudge(VideoTrimEdge edge, int frames) {
    if (!_editable) return null;
    final next = _nudged(edge, frames);
    if (next == _range) return null;
    return () => _apply(_nudged(edge, frames), edge);
  }

  void _setSamePart(bool value) {
    if (!_editable || value == _samePart) return;
    if (value && !_canShare) return;
    setState(() {
      _rangeProblem = null;
      _samePart = value;
      if (value) {
        final shared = _fit(_range, _minUs, _maxUs);
        for (final platform in _channels) {
          _ranges[platform] = shared;
        }
      }
    });
    _showEdge(VideoTrimEdge.start);
  }

  void _selectChannel(SocialPlatform platform) {
    if (platform == _active) return;
    setState(() {
      _active = platform;
      _rangeProblem = null;
    });
    _showEdge(VideoTrimEdge.start);
  }

  void _confirm() {
    if (_ownerChanged || !_owner.isCurrent) return;
    final result = <SocialPlatform, ChannelTrimRange>{};
    for (final platform in _channels) {
      final range = _ranges[platform]!;
      if (validateChannelTrimRange(range,
              sourceDurationSeconds: widget.sourceDurationSeconds,
              rule: widget.rules[platform]!) !=
          null) {
        setState(() {
          _samePart = false;
          _active = platform;
          _rangeProblem = trimText(
              context,
              'ช่วงนี้ยังใช้กับ ${thaiChannelLabel(platform)} ไม่ได้ ลองปรับอีกครั้ง',
              'This section does not fit ${platform.localizedLabel(postDeeLanguageCode(context))} yet. Adjust it and try again.');
        });
        return;
      }
      result[platform] = range;
    }
    _pausePreview();
    Navigator.of(context).pop(result);
  }

  // ---- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final start = formatTrimTime(range.startSeconds);
    final end = formatTrimTime(range.endSeconds);
    final length = formatTrimTime(range.durationSeconds);
    final limit = formatTrimTime(_maxUs / _microsecondsPerSecond);
    final startLabel = trimText(context, 'จุดเริ่ม', 'Start point');
    final endLabel = trimText(context, 'จุดจบ', 'End point');

    return Scaffold(
      key: const ValueKey('video-trim-screen'),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        leading: IconButton(
          key: const ValueKey('video-trim-close'),
          tooltip: trimText(context, 'ปิด', 'Close'),
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          trimText(context, 'เลือกช่วงคลิป', 'Choose video section'),
          style: AppTheme.sectionTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          key: const ValueKey('video-trim-scroll'),
          padding: AppTheme.screenPadding,
          children: [
            if (_ownerChanged) ...[
              PostDeeNotice(
                key: const ValueKey('video-trim-owner-changed'),
                message: trimText(
                    context,
                    'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดคลิปอีกครั้ง',
                    'You switched PostDee accounts. Please reopen the video.'),
              ),
              const SizedBox(height: AppTheme.spaceLg),
            ],
            if (!_ownerChanged) ...[
              _preview(context),
              const SizedBox(height: AppTheme.spaceLg),
            ],
            if (_channels.length > 1) ...[
              _sameSwitch(context),
              if (!_samePart) ...[
                const SizedBox(height: AppTheme.spaceSm),
                _channelChips(),
              ],
              const SizedBox(height: AppTheme.spaceMd),
            ],
            PostDeeBalancedWrap(child: Text(
              keepWordsTogether(trimText(context, 'เริ่ม $start · จบ $end',
                  'Start $start · End $end')),
              key: const ValueKey('video-trim-range-label'),
              style: AppTheme.bodyStrong,
            )),
            const SizedBox(height: AppTheme.spaceXs),
            PostDeeBalancedWrap(child: Text(
              keepWordsTogether(trimText(
                  context,
                  'ใช้ $length จากสูงสุด $limit',
                  'Using $length of $limit max')),
              key: const ValueKey('video-trim-length-label'),
              style:
                  AppTheme.captionText.copyWith(color: AppTheme.textSecondary),
            )),
            const SizedBox(height: AppTheme.spaceMd),
            VideoTrimStrip(
              sourceDurationSeconds: widget.sourceDurationSeconds,
              range: range,
              frames: _frames,
              enabled: _editable,
              onStartChanged: (seconds) => _apply(
                  _withStart(_us(seconds)), VideoTrimEdge.start,
                  scrub: true),
              onEndChanged: (seconds) => _apply(
                  _withEnd(_us(seconds)), VideoTrimEdge.end,
                  scrub: true),
              onWindowMoved: (seconds) => _apply(
                  _movedTo(_us(seconds)), VideoTrimEdge.window,
                  scrub: true),
              onDragStarted: (_) => _pausePreview(),
              onDragEnded: _dragEnded,
              startSemantics: VideoTrimStripSemantics(
                label: startLabel,
                value: start,
                onIncrease: _nudge(VideoTrimEdge.start, 1),
                onDecrease: _nudge(VideoTrimEdge.start, -1),
                increasedValue: formatTrimTime(
                    _nudged(VideoTrimEdge.start, 1).startSeconds),
                decreasedValue: formatTrimTime(
                    _nudged(VideoTrimEdge.start, -1).startSeconds),
              ),
              endSemantics: VideoTrimStripSemantics(
                label: endLabel,
                value: end,
                onIncrease: _nudge(VideoTrimEdge.end, 1),
                onDecrease: _nudge(VideoTrimEdge.end, -1),
                increasedValue:
                    formatTrimTime(_nudged(VideoTrimEdge.end, 1).endSeconds),
                decreasedValue:
                    formatTrimTime(_nudged(VideoTrimEdge.end, -1).endSeconds),
              ),
              windowSemantics: VideoTrimStripSemantics(
                label: trimText(context, 'ช่วงที่เลือก', 'Selected section'),
                value: _windowValue(range),
                onIncrease: _nudge(VideoTrimEdge.window, 1),
                onDecrease: _nudge(VideoTrimEdge.window, -1),
                increasedValue: _windowValue(_nudged(VideoTrimEdge.window, 1)),
                decreasedValue: _windowValue(_nudged(VideoTrimEdge.window, -1)),
              ),
            ),
            const SizedBox(height: AppTheme.spaceLg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: VideoTrimNudgeGroup(
                    label: startLabel,
                    earlierKey: const ValueKey('video-trim-start-earlier'),
                    laterKey: const ValueKey('video-trim-start-later'),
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
                    earlierKey: const ValueKey('video-trim-end-earlier'),
                    laterKey: const ValueKey('video-trim-end-later'),
                    earlierLabel: trimText(context, 'เลื่อนจุดจบถอยหลัง 1 เฟรม',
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
            if (_rangeProblem != null) ...[
              const SizedBox(height: AppTheme.spaceLg),
              PostDeeNotice(
                key: const ValueKey('video-trim-range-problem'),
                message: keepWordsTogether(_rangeProblem!),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg, AppTheme.spaceSm,
              AppTheme.spaceLg, AppTheme.spaceLg),
          child: PostDeePressFeedback(
            child: FilledButton(
              key: const ValueKey('video-trim-confirm'),
              onPressed: _ownerChanged ? null : _confirm,
              child: PostDeeOneLine(
                  child:
                      Text(trimText(context, 'ใช้ช่วงนี้', 'Use this section'))),
            ),
          ),
        ),
      ),
    );
  }

  String _windowValue(ChannelTrimRange range) =>
      '${formatTrimTime(range.startSeconds)}–${formatTrimTime(range.endSeconds)}';

  Widget _preview(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final height = (screenHeight * 0.34).clamp(160.0, 320.0);
    final controller = _controller;
    if (_previewFailed || (controller == null && !_previewLoading)) {
      return PostDeeNotice(
        key: const ValueKey('video-trim-preview-failed'),
        subtle: true,
        icon: Icons.videocam_off_outlined,
        message: keepWordsTogether(trimText(
            context,
            'ยังเปิดตัวอย่างคลิปไม่ได้ เลือกช่วงจากภาพด้านล่างได้เลย',
            'Could not open the preview. You can still choose the section from the frames below.')),
      );
    }
    final player = _previewReady ? controller : null;
    Widget box(bool playing) => Center(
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
                    if (player != null)
                      Center(
                        child: AspectRatio(
                          aspectRatio: player.value.aspectRatio > 0
                              ? player.value.aspectRatio
                              : 9 / 16,
                          child: VideoPlayer(player),
                        ),
                      )
                    else
                      const Center(
                          child: SizedBox.square(
                              dimension: 24,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2))),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: AppTheme.spaceSm,
                      child: Center(
                        child: PostDeePressFeedback(
                          child: IconButton.filled(
                            key: const ValueKey('video-trim-play'),
                            tooltip: trimText(
                                context,
                                playing ? 'หยุดตัวอย่าง' : 'เล่นช่วงนี้',
                                playing ? 'Pause preview' : 'Play this section'),
                            style: IconButton.styleFrom(
                              backgroundColor:
                                  Colors.black.withValues(alpha: 0.55),
                              foregroundColor: Colors.white,
                              disabledBackgroundColor:
                                  Colors.black.withValues(alpha: 0.35),
                              disabledForegroundColor:
                                  Colors.white.withValues(alpha: 0.5),
                              minimumSize: const Size.square(48),
                            ),
                            onPressed:
                                player != null && !_commandPending && _editable
                                    ? () => unawaited(_togglePlayback())
                                    : null,
                            icon: Icon(playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded),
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
    if (player == null) return box(false);
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: player,
      builder: (context, value, _) => box(value.isPlaying),
    );
  }

  Widget _sameSwitch(BuildContext context) => SwitchListTile(
        key: const ValueKey('video-trim-same-range'),
        contentPadding: EdgeInsets.zero,
        value: _samePart,
        onChanged: _editable && (_canShare || _samePart) ? _setSamePart : null,
        title: PostDeeBalancedWrap(child: Text(
          keepWordsTogether(trimText(context, 'ใช้ช่วงเดียวกันทุกช่องทาง',
              'Use the same section for every channel')),
          style: AppTheme.bodyText,
        )),
        subtitle: _canShare
            ? null
            : Text(
                keepWordsTogether(trimText(
                    context,
                    'ช่องทางเหล่านี้ใช้ช่วงเดียวกันไม่ได้',
                    'These channels cannot share one section.')),
                style: AppTheme.captionText
                    .copyWith(color: AppTheme.textSecondary),
              ),
      );

  Widget _channelChips() => Wrap(
        spacing: AppTheme.spaceSm,
        runSpacing: AppTheme.spaceSm,
        children: [
          for (final platform in _channels)
            PostDeePressFeedback(
              child: ChoiceChip(
                key: ValueKey('video-trim-channel-${platform.apiValue}'),
                selected: platform == _active,
                onSelected: (_) => _selectChannel(platform),
                avatar: SocialPlatformLogo(
                    platform: platform, size: 20, flat: true),
                label: PostDeeOneLine(child: Text(platform.localizedLabel(postDeeLanguageCode(context)))),
                showCheckmark: false,
              ),
            ),
        ],
      );
}

/// A label over two round buttons that move one edge a step at a time; also
/// used by the clip split part picker.
class VideoTrimNudgeGroup extends StatelessWidget {
  const VideoTrimNudgeGroup({
    super.key,
    required this.label,
    required this.earlierKey,
    required this.laterKey,
    required this.earlierLabel,
    required this.laterLabel,
    required this.onEarlier,
    required this.onLater,
  });

  final String label;
  final Key earlierKey;
  final Key laterKey;
  final String earlierLabel;
  final String laterLabel;
  final VoidCallback? onEarlier;
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) {
    Widget button(
            Key key, String tooltip, IconData icon, VoidCallback? onTap) =>
        PostDeePressFeedback(
          child: IconButton.outlined(
            key: key,
            tooltip: tooltip,
            constraints: const BoxConstraints(
                minWidth: kMinInteractiveDimension,
                minHeight: kMinInteractiveDimension),
            onPressed: onTap,
            icon: Icon(icon),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeOneLine(
          child: Text(label,
              style:
                  AppTheme.labelText.copyWith(color: AppTheme.textSecondary)),
        ),
        const SizedBox(height: AppTheme.spaceXs),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            button(earlierKey, earlierLabel, Icons.chevron_left_rounded,
                onEarlier),
            const SizedBox(width: AppTheme.spaceSm),
            button(laterKey, laterLabel, Icons.chevron_right_rounded, onLater),
          ],
        ),
      ],
    );
  }
}
