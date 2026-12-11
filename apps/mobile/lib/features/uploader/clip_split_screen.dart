import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/auth/auth_session.dart';
import '../../core/theme/app_theme.dart';
import '../calendar/calendar_legacy_cover_frame.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import 'clip_editor_screen.dart'
    show UploaderClipEditorLauncher, showClipEditor;
import 'clip_split_localizations.dart';
import 'clip_split_part_editor.dart';
import 'clip_split_part_screen.dart';
import 'clip_split_plan.dart';
import 'clip_split_timeline.dart';
import 'platform_publish_preflight.dart';
import 'post_video_immersive_frame.dart';
import 'video_picker_service.dart' show VideoMetadataReader;
import 'video_trim_screen.dart' show VideoTrimFrameSource;

/// Stills read across the whole clip, like the trimmer's strip.
const _stillCount = 9;

/// Chooses and reviews a local plan. One card shows what each channel gets;
/// tapping a split channel lists its parts. Confirmation returns the plan to
/// the uploader; this route never encodes, uploads, creates posts or changes
/// entitlements.
class ClipSplitScreen extends StatefulWidget {
  const ClipSplitScreen({
    super.key,
    required this.sourceDurationSeconds,
    required this.videoName,
    required this.initialPlatforms,
    this.videoFile,
    this.tikTokDirectPost = false,
    this.tikTokMaxDurationSeconds,
    this.availablePlatforms,
    this.previewSegment,
    this.ownerSession,
    this.frameSource,
    this.videoWidth,
    this.videoHeight,
    this.readVideoMetadata,
    this.openClipEditor,
  });

  final double sourceDurationSeconds;

  /// The picked file's name. Not shown: a camera file name is not a label.
  final String videoName;
  final Set<SocialPlatform> initialPlatforms;
  final File? videoFile;
  final bool tikTokDirectPost;
  final int? tikTokMaxDurationSeconds;
  final Set<SocialPlatform>? availablePlatforms;
  final Future<void> Function(ClipSplitSegment segment)? previewSegment;
  final AuthSessionBinding? ownerSession;

  /// Reads one still of [videoFile]; null uses FFmpeg. Without a video file no
  /// stills are read and the pictures stay plain.
  final VideoTrimFrameSource? frameSource;

  /// [videoFile]'s frame size when known, so the clip editor need not read
  /// it.
  final int? videoWidth;
  final int? videoHeight;
  final VideoMetadataReader? readVideoMetadata;

  /// Opens the clip editor on a part for "ปรับ"; null uses [showClipEditor].
  /// Without [videoFile] the part's own range screen opens instead.
  final UploaderClipEditorLauncher? openClipEditor;

  @override
  State<ClipSplitScreen> createState() => _ClipSplitScreenState();
}

class _ClipSplitScreenState extends State<ClipSplitScreen> {
  /// The clip's upright width over height from [ClipSplitScreen.videoWidth]
  /// and [ClipSplitScreen.videoHeight] (square pixels), or null.
  double? get _pictureAspectRatio {
    final width = widget.videoWidth;
    final height = widget.videoHeight;
    return width != null && height != null && width > 0 && height > 0
        ? width / height
        : null;
  }

  static const _platformOrder = [
    SocialPlatform.facebookReels,
    SocialPlatform.youtubeShorts,
    SocialPlatform.tiktok,
    SocialPlatform.instagramReels,
    SocialPlatform.threads,
  ];
  final _selected = <SocialPlatform>{};
  final _segmentOverrides = <SocialPlatform, List<ClipSplitSegment>>{};
  final _scrollController = ScrollController();

  /// Bumped on every change, so an open sheet rebuilds with the screen.
  final _revision = ValueNotifier<int>(0);
  final _frames = ValueNotifier<List<Uint8List?>>(
      List<Uint8List?>.filled(_stillCount, null));
  late final AuthSessionBinding _owner;
  ClipSplitMode _mode = ClipSplitMode.affectedChannels;
  bool _previewing = false;
  bool _ownerChanged = false;
  bool _disposed = false;
  String? _previewError;
  String? _rangeNotice;

  /// The last part removed in the open parts sheet, so it can be put back.
  _RemovedPart? _lastRemoval;

  /// Bumped when the parts change for any reason other than removing a part
  /// or undoing that, so only those two ease their rows in and out.
  int _partsMotionEpoch = 0;

  List<SocialPlatform> get _available => _platformOrder
      .where(
          (platform) => widget.availablePlatforms?.contains(platform) ?? true)
      .toList();

  bool get _unknownTikTokDirect =>
      widget.tikTokDirectPost &&
      (widget.tikTokMaxDurationSeconds == null ||
          widget.tikTokMaxDurationSeconds! <= 0);

  bool _canSelect(SocialPlatform platform) {
    if (platform == SocialPlatform.tiktok && _unknownTikTokDirect) return false;
    final rule = platformVideoDurationRule(platform);
    return rule != null &&
        widget.sourceDurationSeconds.isFinite &&
        widget.sourceDurationSeconds >= (rule.minimumSeconds ?? 0);
  }

  bool get _canPreview =>
      widget.videoFile != null || widget.previewSegment != null;

  @override
  void initState() {
    super.initState();
    _owner = widget.ownerSession ??
        PostDeeAuthSessionStore.instance.captureSession();
    _ownerChanged = !_owner.isCurrent;
    PostDeeAuthSessionStore.instance.addListener(_sessionChanged);
    _selected.addAll(widget.initialPlatforms.where(
        (platform) => _available.contains(platform) && _canSelect(platform)));
    if (!_ownerChanged) unawaited(_loadStills());
  }

  void _sessionChanged() {
    if (!mounted || _owner.isCurrent || _ownerChanged) return;
    // The stills belong to the account that opened the clip.
    _frames.value = List<Uint8List?>.filled(_stillCount, null);
    _update(() => _ownerChanged = true);
  }

  @override
  void dispose() {
    _disposed = true;
    PostDeeAuthSessionStore.instance.removeListener(_sessionChanged);
    _scrollController.dispose();
    _revision.dispose();
    _frames.dispose();
    super.dispose();
  }

  void _update(VoidCallback change) {
    setState(change);
    _revision.value++;
  }

  Future<void> _loadStills() async {
    final file = widget.videoFile;
    if (file == null) return;
    final source = widget.frameSource ??
        (File video, int frameTimeMs) => const FfmpegCalendarLegacyCoverFrame(
                outputWidth: 72, outputHeight: 128)
            .fromFile(video,
                frameTimeMs: frameTimeMs,
                isCurrent: () => !_disposed && _owner.isCurrent);
    final duration = widget.sourceDurationSeconds;
    if (!duration.isFinite || duration <= 0) return;
    final durationMs = (duration * 1000).floor();
    for (var index = 0; index < _stillCount; index++) {
      if (_disposed || _ownerChanged || !_owner.isCurrent) return;
      final timeMs = ((index + 0.5) / _stillCount * durationMs).round();
      Uint8List? bytes;
      try {
        bytes = await source(file, timeMs);
      } catch (_) {
        bytes = null;
      }
      if (_disposed || _ownerChanged || !_owner.isCurrent) return;
      if (bytes != null && bytes.isNotEmpty) {
        _frames.value = List<Uint8List?>.of(_frames.value)..[index] = bytes;
      }
    }
  }

  ClipSplitPlan _createPlan({
    Map<SocialPlatform, List<ClipSplitSegment>>? overrides,
    Set<SocialPlatform>? platforms,
    ClipSplitMode? mode,
  }) =>
      ClipSplitPlan.create(
        sourceDurationSeconds: widget.sourceDurationSeconds,
        platforms: platforms ?? _selected,
        mode: mode ?? _mode,
        tikTokDirectPost: widget.tikTokDirectPost,
        tikTokMaxDurationSeconds: widget.tikTokMaxDurationSeconds,
        segmentOverrides: overrides ?? _segmentOverrides,
      );

  ClipSplitPlan? _tryPlan() {
    try {
      return _createPlan();
    } on ClipSplitPlanException {
      return null;
    }
  }

  void _retainCompatibleRanges() {
    _rangeNotice = null;
    _segmentOverrides
        .removeWhere((platform, _) => !_selected.contains(platform));
    if (_segmentOverrides.isEmpty || _selected.isEmpty) return;
    final reset = <SocialPlatform>[];
    if (_mode == ClipSplitMode.sameParts) {
      try {
        final plan = _createPlan();
        for (final channel in plan.channelPlans) {
          _segmentOverrides[channel.platform] = channel.segments;
        }
      } on ClipSplitPlanException {
        reset.addAll(_selected);
        _segmentOverrides.clear();
      }
    } else {
      for (final platform in _segmentOverrides.keys.toList()) {
        try {
          _createPlan(platforms: {
            platform
          }, overrides: {
            platform: _segmentOverrides[platform]!,
          });
        } on ClipSplitPlanException {
          reset.add(platform);
          _segmentOverrides.remove(platform);
        }
      }
    }
    if (reset.isNotEmpty) {
      final names = reset.map((platform) => platform.label).join(' · ');
      _rangeNotice = clipSplitText(
          context,
          'คืนช่วงเวลาของ $names เป็นอัตโนมัติ เพราะวิธีแบ่งหรือข้อกำหนดเปลี่ยน กรุณาตรวจอีกครั้ง',
          '$names ranges were reset to automatic because the split mode or limits changed. Review them again.');
    }
  }

  int _ticks(double seconds) => (seconds * 1000000).round();

  bool _isFullVideo(ClipSplitChannelPlan channel) =>
      channel.segments.length == 1 &&
      _ticks(channel.segments.single.startSeconds) == 0 &&
      _ticks(channel.segments.single.endSeconds) ==
          _ticks(widget.sourceDurationSeconds);

  bool _hasGaps(ClipSplitChannelPlan channel) {
    var end = 0;
    for (final segment in channel.segments) {
      if (_ticks(segment.startSeconds) > end) return true;
      end = _ticks(segment.endSeconds);
    }
    return _ticks(widget.sourceDurationSeconds) > end;
  }

  bool get _locked => _previewing || _ownerChanged || !_owner.isCurrent;

  void _setSameParts(bool same) {
    if (_locked) return;
    _update(() {
      _mode = same ? ClipSplitMode.sameParts : ClipSplitMode.affectedChannels;
      _lastRemoval = null;
      _partsMotionEpoch++;
      _retainCompatibleRanges();
    });
  }

  void _setChannel(SocialPlatform platform, bool selected) {
    if (_locked) return;
    _update(() {
      selected ? _selected.add(platform) : _selected.remove(platform);
      _lastRemoval = null;
      _partsMotionEpoch++;
      _retainCompatibleRanges();
    });
  }

  void _resetRanges(SocialPlatform platform) {
    if (_locked) return;
    _update(() {
      // Shared parts belong to every channel at once.
      _mode == ClipSplitMode.sameParts
          ? _segmentOverrides.clear()
          : _segmentOverrides.remove(platform);
      _rangeNotice = null;
      _lastRemoval = null;
      _partsMotionEpoch++;
    });
  }

  /// Leaves one part out of the set. Its range is not cut, saved or posted,
  /// and the parts after it move up a number. A channel keeps at least one
  /// part; with shared parts the part leaves every channel.
  void _removePart(ClipSplitChannelPlan channel, int index) {
    if (_locked || channel.segments.length < 2) return;
    final segments = List<ClipSplitSegment>.of(channel.segments)
      ..removeAt(index);
    final shared = _mode == ClipSplitMode.sameParts;
    final overrides = {
      ..._segmentOverrides,
      if (shared)
        for (final platform in _selected) platform: segments
      else
        channel.platform: segments,
    };
    try {
      _createPlan(overrides: overrides);
    } on ClipSplitPlanException {
      return;
    }
    final previous = Map.of(_segmentOverrides);
    _update(() {
      _segmentOverrides
        ..clear()
        ..addAll(overrides);
      _rangeNotice = null;
      _lastRemoval =
          _RemovedPart(previous: previous, number: index + 1, shared: shared);
    });
  }

  void _undoRemove() {
    final removal = _lastRemoval;
    if (_locked || removal == null) return;
    _update(() {
      _segmentOverrides
        ..clear()
        ..addAll(removal.previous);
      _rangeNotice = null;
      _lastRemoval = null;
    });
  }

  Future<void> _editRange(ClipSplitChannelPlan channel, int index) async {
    if (_locked || _isFullVideo(channel)) return;
    ClipSplitPlan validate(ClipSplitSegment segment) {
      final segments = List<ClipSplitSegment>.of(channel.segments)
        ..[index] = segment;
      return _createPlan(overrides: {
        ..._segmentOverrides,
        if (_mode == ClipSplitMode.sameParts)
          for (final platform in _selected) platform: segments
        else
          channel.platform: segments,
      });
    }

    final source = _ticks(widget.sourceDurationSeconds) / 1000000;
    final segment = channel.segments[index];
    final availableStart =
        index == 0 ? 0.0 : channel.segments[index - 1].endSeconds;
    final availableEnd = index + 1 < channel.segments.length
        ? channel.segments[index + 1].startSeconds
        : source;
    final shared = _mode == ClipSplitMode.sameParts;
    final video = widget.videoFile;
    // The clip editor, like "trim to fit" (owner request 2026-12-04); the
    // part's own range screen stays for a plan without its clip file.
    final plan = video != null
        ? await openClipSplitPartEditor(
            context,
            open: widget.openClipEditor ?? showClipEditor,
            videoFile: video,
            videoName: widget.videoName,
            videoWidth: widget.videoWidth,
            videoHeight: widget.videoHeight,
            sourceDurationSeconds: source,
            platforms: shared
                ? _platformOrder.where(_selected.contains).toList()
                : [channel.platform],
            segment: segment,
            availableStartSeconds: availableStart,
            availableEndSeconds: availableEnd,
            minimumDurationSeconds: channel.minimumDurationSeconds,
            maximumDurationSeconds: channel.maximumDurationSeconds,
            shared: shared,
            owner: _owner,
            validate: validate,
            frameSource: widget.frameSource,
            readVideoMetadata: widget.readVideoMetadata,
            poster: _stillAt(segment.startSeconds),
          )
        : await showClipSplitPartScreen(
            context,
            platform: channel.platform,
            index: index,
            segment: segment,
            sourceDurationSeconds: source,
            availableStartSeconds: availableStart,
            availableEndSeconds: availableEnd,
            minimumDurationSeconds: channel.minimumDurationSeconds,
            maximumDurationSeconds: channel.maximumDurationSeconds,
            shared: shared,
            owner: _owner,
            validate: validate,
            frames: _frames,
            onPreview: _canPreview ? _preview : null,
          );
    if (plan == null || !mounted || _ownerChanged || !_owner.isCurrent) return;
    _update(() {
      if (_mode == ClipSplitMode.sameParts) {
        for (final selected in plan.channelPlans) {
          _segmentOverrides[selected.platform] = selected.segments;
        }
      } else {
        _segmentOverrides[channel.platform] =
            plan.channelPlanFor(channel.platform).segments;
      }
      _rangeNotice = null;
      _lastRemoval = null;
      _partsMotionEpoch++;
    });
  }

  /// The loaded still nearest [seconds] of the clip, or null.
  Uint8List? _stillAt(double seconds) {
    final frames = _frames.value;
    final duration = widget.sourceDurationSeconds;
    if (frames.isEmpty || duration <= 0 || !_owner.isCurrent) return null;
    final index =
        (seconds / duration * frames.length).floor().clamp(0, frames.length - 1);
    return frames[index];
  }

  Future<void> _preview(ClipSplitSegment segment) async {
    if (_locked) return;
    _update(() {
      _previewing = true;
      _previewError = null;
    });
    try {
      if (widget.previewSegment != null) {
        await widget.previewSegment!(segment);
      } else if (widget.videoFile != null) {
        await Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => _ClipRangePreviewScreen(
              file: widget.videoFile!,
              segment: segment,
              owner: _owner,
              pictureAspectRatio: _pictureAspectRatio),
        ));
      }
    } catch (_) {
      if (mounted && _owner.isCurrent) {
        _update(() => _previewError = clipSplitText(
            context,
            'ยังเปิดตัวอย่างคลิปไม่ได้ ลองอีกครั้ง',
            'Could not open the video preview. Try again.'));
      }
    } finally {
      if (mounted) _update(() => _previewing = false);
    }
  }

  // ---- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    ClipSplitPlan? plan;
    ClipSplitPlanProblem? problem;
    try {
      plan = _createPlan();
    } on ClipSplitPlanException catch (error) {
      problem = error.problem;
    }
    final hasSplit =
        plan?.channelPlans.any((channel) => !_isFullVideo(channel)) ?? false;
    return Scaffold(
      appBar: AppBar(
        title:
            Text(clipSplitText(context, 'แบ่งคลิปเป็นตอน', 'Split into parts')),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          key: const ValueKey('clip-split-scroll'),
          controller: _scrollController,
          padding: AppTheme.screenPadding,
          children: [
            _sourceSummary(),
            if (_ownerChanged) ...[
              PostDeeNotice(
                  message: clipSplitText(
                      context,
                      'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดคลิปอีกครั้ง',
                      'You switched PostDee accounts. Please reopen the video.')),
              const SizedBox(height: AppTheme.spaceLg),
            ],
            _channelCard(plan),
            if (_selected.length > 1) ...[
              const SizedBox(height: AppTheme.spaceMd),
              _samePartsCard(plan),
            ],
            if (hasSplit) ...[
              const SizedBox(height: AppTheme.spaceMd),
              PostDeeNotice(
                subtle: true,
                icon: Icons.info_outline_rounded,
                message: keepWordsTogether(clipSplitText(
                    context,
                    'แตะช่องทางที่แบ่ง เพื่อดูตัวอย่าง ปรับ หรือลบแต่ละตอน',
                    'Tap a split channel to preview, adjust or remove its parts.')),
              ),
            ],
            if (_rangeNotice != null) ...[
              const SizedBox(height: AppTheme.spaceLg),
              PostDeeNotice(
                  key: const ValueKey('clip-split-ranges-reset-notice'),
                  message: keepWordsTogether(_rangeNotice!)),
            ],
            if (problem != null) ...[
              const SizedBox(height: AppTheme.spaceLg),
              PostDeeNotice(
                  key: const ValueKey('clip-split-problem'),
                  message: keepWordsTogether(
                      clipSplitProblemText(context, problem))),
            ],
            if (_previewError != null) ...[
              const SizedBox(height: AppTheme.spaceLg),
              PostDeeNotice(message: keepWordsTogether(_previewError!)),
            ],
          ],
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          border: Border(top: BorderSide(color: AppTheme.borderSoft)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spaceLg),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (plan != null) ...[
                Semantics(
                  liveRegion: true,
                  child: PostDeeBalancedWrap(child: Text(
                    keepWordsTogether(_costText(plan.totalPostUnits)),
                    key: const ValueKey('clip-split-total-units'),
                    textAlign: TextAlign.center,
                    style: AppTheme.labelText
                        .copyWith(color: AppTheme.textSecondary),
                  )),
                ),
                const SizedBox(height: AppTheme.spaceMd),
              ],
              SizedBox(
                width: double.infinity,
                child: PostDeePressFeedback(
                  child: FilledButton(
                    key: const ValueKey('clip-split-confirm'),
                    onPressed: plan == null || _locked
                        ? null
                        : () {
                            if (_owner.isCurrent) {
                              Navigator.of(context).pop(plan);
                            }
                          },
                    child: PostDeeOneLine(
                        child: Text(
                            clipSplitText(context, 'แบ่งคลิป', 'Split video'))),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  String _costText(int units) => units == 1
      ? clipSplitText(context, 'ถ้าโพสต์ครบทุกตอน ใช้รวม 1 เครดิตโพสต์',
          'Posting every part uses 1 post credit in total')
      : clipSplitText(context, 'ถ้าโพสต์ครบทุกตอน ใช้รวม $units เครดิตโพสต์',
          'Posting every part uses $units post credits in total');

  Widget _sourceSummary() {
    final duration = widget.sourceDurationSeconds;
    final known = duration.isFinite && duration > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
      child: Row(children: [
        ExcludeSemantics(
          child:
              _ClipStill(frames: _frames, position: 0, width: 40, height: 64),
        ),
        const SizedBox(width: AppTheme.spaceMd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PostDeeBalancedWrap(child: Text(
                known
                    ? clipSplitText(
                        context,
                        'คลิปยาว ${formatClipSplitTime(duration)} นาที',
                        'Video length ${formatClipSplitTime(duration)} min')
                    : clipSplitText(
                        context, 'ยังไม่ทราบความยาว', 'Length unavailable'),
                key: const ValueKey('clip-split-source-length'),
                style: AppTheme.bodyStrong,
              )),
              const SizedBox(height: AppTheme.spaceXs),
              PostDeeBalancedWrap(child: Text(
                keepWordsTogether(clipSplitText(
                    context,
                    'ต้นฉบับยังอยู่ครบ และยังไม่โพสต์จนกว่าคุณจะยืนยัน',
                    'Your original is kept · Nothing posts until you confirm')),
                style: AppTheme.captionText
                    .copyWith(color: AppTheme.textSecondary),
              )),
            ],
          ),
        ),
      ]),
    );
  }

  String _channelLimit(SocialPlatform platform) {
    if (platform == SocialPlatform.tiktok && _unknownTikTokDirect) {
      return clipSplitProblemText(
          context, ClipSplitPlanProblem.tikTokAccountRequired);
    }
    final rule = platformVideoDurationRule(platform,
        tikTokMaxDurationSeconds:
            widget.tikTokDirectPost ? widget.tikTokMaxDurationSeconds : null)!;
    if (widget.sourceDurationSeconds < (rule.minimumSeconds ?? 0)) {
      return clipSplitText(
          context,
          'ต้องยาวอย่างน้อย ${rule.minimumSeconds} วินาที',
          'At least ${rule.minimumSeconds} seconds required');
    }
    final maximum = formatClipSplitTime(rule.maximumSeconds.toDouble());
    if (platform == SocialPlatform.tiktok) {
      return widget.tikTokDirectPost
          ? clipSplitText(context, 'โพสต์ตรง · สูงสุด $maximum นาที',
              'Direct post · Up to $maximum min')
          : clipSplitText(context, 'ส่งไปร่างใน TikTok · สูงสุด $maximum นาที',
              'Send to TikTok drafts · Up to $maximum min');
    }
    return clipSplitText(context, 'สูงสุด $maximum นาที', 'Up to $maximum min');
  }

  // ---- Channel summary ----------------------------------------------------

  Widget _channelCard(ClipSplitPlan? plan) {
    // Channels the seller chose, plus a chosen one this set cannot include,
    // so its reason stays visible.
    final shown = _available
        .where((platform) =>
            _selected.contains(platform) ||
            (widget.initialPlatforms.contains(platform) &&
                !_canSelect(platform)))
        .toList();
    return PostDeeCard(
      key: const ValueKey('clip-split-channels-card'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceSm, vertical: AppTheme.spaceXs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: AppTheme.spaceSm),
            // The button drops under the label when large text needs room.
            child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  PostDeeBalancedWrap(child: Text(
                    keepWordsTogether(clipSplitText(context,
                        'แต่ละช่องทางจะได้', 'What each channel gets')),
                    style: AppTheme.labelText
                        .copyWith(color: AppTheme.textSecondary),
                  )),
                  TextButton(
                    key: const ValueKey('clip-split-edit-channels'),
                    onPressed: _locked ? null : _openChannels,
                    child: PostDeeOneLine(
                        child: Text(clipSplitText(
                            context, 'เลือกช่องทาง', 'Choose channels'))),
                  ),
                ]),
          ),
          for (var index = 0; index < shown.length; index++) ...[
            if (index > 0)
              Divider(
                  height: 1,
                  indent: AppTheme.spaceSm,
                  endIndent: AppTheme.spaceSm,
                  color: AppTheme.borderSoft),
            _channelRow(shown[index], plan),
          ],
        ],
      ),
    );
  }

  Widget _channelRow(SocialPlatform platform, ClipSplitPlan? plan) {
    final channel = _selected.contains(platform)
        ? plan?.channelPlans
            .where((channel) => channel.platform == platform)
            .firstOrNull
        : null;
    final included = _selected.contains(platform);
    final split = channel != null && !_isFullVideo(channel);
    final caption = split
        ? clipSplitText(
            context,
            'ตอนละไม่เกิน ${formatClipSplitTime(channel.maximumDurationSeconds)} นาที',
            'Up to ${formatClipSplitTime(channel.maximumDurationSeconds)} min per part')
        : _channelLimit(platform);
    final Widget? trailing = split
        ? Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: PostDeeBalancedWrap(child: Text(clipSplitPartsText(context, channel.segments.length),
                  style: AppTheme.bodyStrong
                      .copyWith(color: AppTheme.accentCyanInk))),
            ),
            Icon(Icons.chevron_right_rounded, color: AppTheme.accentCyanInk),
          ])
        : channel != null
            ? PostDeeBalancedWrap(child: Text(clipSplitText(context, 'คลิปเต็ม', 'Full video'),
                style:
                    AppTheme.labelText.copyWith(color: AppTheme.textSecondary)))
            : null;
    final content = Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceSm, vertical: AppTheme.spaceMd),
      child: LayoutBuilder(builder: (context, constraints) {
        // On a narrow phone or with large text the result moves under the
        // name, so the channel name keeps its full width.
        final beside = constraints.maxWidth >= 300 &&
            MediaQuery.textScalerOf(context).scale(14) <= 18;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              ExcludeSemantics(
                  child: Opacity(
                      opacity: included ? 1 : 0.5,
                      child: SocialPlatformLogo(platform: platform, size: 32))),
              const SizedBox(width: AppTheme.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PostDeeOneLine(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(platform.label,
                          style: AppTheme.bodyStrong.copyWith(
                              color: included
                                  ? AppTheme.textPrimary
                                  : AppTheme.textSecondary)),
                    ),
                    PostDeeBalancedWrap(child: Text(keepWordsTogether(caption),
                        style: AppTheme.captionText
                            .copyWith(color: AppTheme.textSecondary))),
                  ],
                ),
              ),
              if (trailing != null && beside) ...[
                const SizedBox(width: AppTheme.spaceSm),
                trailing,
              ],
            ]),
            if (trailing != null && !beside)
              Padding(
                padding: const EdgeInsets.only(
                    left: 32 + AppTheme.spaceMd, top: AppTheme.spaceXs),
                child: trailing,
              ),
            if (split) ...[
              const SizedBox(height: AppTheme.spaceSm),
              Padding(
                padding: const EdgeInsets.only(left: 32 + AppTheme.spaceMd),
                child: ClipSplitTimeline(
                  key: ValueKey('clip-split-timeline-${platform.apiValue}'),
                  sourceDurationSeconds: widget.sourceDurationSeconds,
                  segments: channel.segments,
                  compact: true,
                ),
              ),
            ],
          ],
        );
      }),
    );
    if (!split) {
      return KeyedSubtree(
          key: ValueKey('clip-split-channel-row-${platform.apiValue}'),
          child: content);
    }
    return PostDeePressFeedback(
      child: InkWell(
        key: ValueKey('clip-split-channel-row-${platform.apiValue}'),
        borderRadius: BorderRadius.circular(AppTheme.tileRadius),
        onTap: _ownerChanged ? null : () => _openParts(platform),
        child: content,
      ),
    );
  }

  Widget _samePartsCard(ClipSplitPlan? plan) {
    final same = _mode == ClipSplitMode.sameParts;
    ClipSplitPlan? shared = same ? plan : null;
    if (!same) {
      try {
        shared =
            _createPlan(mode: ClipSplitMode.sameParts, overrides: const {});
      } on ClipSplitPlanException {
        shared = null;
      }
    }
    final parts = shared?.channelPlans.firstOrNull?.segments.length;
    final subtitle = parts == null
        ? clipSplitProblemText(context, ClipSplitPlanProblem.noSharedRange)
        : parts == 1
            ? clipSplitText(context, 'ทุกช่องทางใช้คลิปเต็ม',
                'Every channel gets the full video')
            : clipSplitText(context, 'ทุกช่องทางแบ่ง $parts ตอนเท่ากัน',
                'Every channel gets the same $parts parts');
    return PostDeeCard(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceXs),
      child: SwitchListTile(
        key: const ValueKey('clip-split-same-parts'),
        contentPadding: EdgeInsets.zero,
        value: same,
        onChanged: _locked || (shared == null && !same) ? null : _setSameParts,
        title: PostDeeBalancedWrap(child: Text(
          keepWordsTogether(clipSplitText(context, 'ใช้ตอนเดียวกันทุกช่องทาง',
              'Use the same parts everywhere')),
          style: AppTheme.bodyStrong,
        )),
        subtitle: PostDeeBalancedWrap(child: Text(
          keepWordsTogether(subtitle),
          style: AppTheme.captionText.copyWith(color: AppTheme.textSecondary),
        )),
      ),
    );
  }

  // ---- Sheets -------------------------------------------------------------

  Future<void> _openChannels() => showPostDeeSheet<void>(
        context: context,
        builder: (sheetContext) => ValueListenableBuilder<int>(
          valueListenable: _revision,
          builder: (sheetContext, _, __) => SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PostDeeSheetHeader(
                    key: const ValueKey('clip-split-channels-sheet'),
                    title: clipSplitText(
                        context, 'เลือกช่องทาง', 'Choose channels'),
                    closeKey: const ValueKey('clip-split-channels-close'),
                    titleMaxLines: null,
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(AppTheme.spaceSm, 0,
                          AppTheme.spaceSm, AppTheme.spaceLg),
                      children: [
                        for (final platform in _available)
                          CheckboxListTile(
                            key: ValueKey(
                                'clip-split-channel-${platform.apiValue}'),
                            controlAffinity: ListTileControlAffinity.leading,
                            checkboxShape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppTheme.spaceXs)),
                            secondary: ExcludeSemantics(
                                child: SocialPlatformLogo(
                                    platform: platform, size: 28)),
                            value: _selected.contains(platform),
                            title: PostDeeOneLine(
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(platform.label)),
                            subtitle: PostDeeBalancedWrap(child: Text(
                                keepWordsTogether(_channelLimit(platform)))),
                            onChanged: !_canSelect(platform) || _locked
                                ? null
                                : (checked) =>
                                    _setChannel(platform, checked == true),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Future<void> _openParts(SocialPlatform platform) async {
    await showPostDeeSheet<void>(
      context: context,
      builder: (sheetContext) => ValueListenableBuilder<int>(
        valueListenable: _revision,
        builder: (sheetContext, _, __) {
          final channel = _tryPlan()
              ?.channelPlans
              .where((channel) => channel.platform == platform)
              .firstOrNull;
          if (channel == null || _isFullVideo(channel)) {
            return const SizedBox(height: AppTheme.spaceXl);
          }
          return _partsSheet(sheetContext, channel);
        },
      ),
    );
    // Undo belongs to the sheet the part was removed in. Reset ranges still
    // brings every removed part back.
    if (mounted && _lastRemoval != null) _update(() => _lastRemoval = null);
  }

  Widget _partsSheet(BuildContext sheetContext, ClipSplitChannelPlan channel) {
    final platform = channel.platform;
    final maximum = formatClipSplitTime(channel.maximumDurationSeconds);
    final edited = _mode == ClipSplitMode.sameParts
        ? _segmentOverrides.isNotEmpty
        : _segmentOverrides.containsKey(platform);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              key: const ValueKey('clip-split-parts-sheet'),
              leading: ExcludeSemantics(
                  child: SocialPlatformLogo(platform: platform, size: 28)),
              title:
                  '${platform.label} · ${clipSplitPartsText(context, channel.segments.length)}',
              subtitle: keepWordsTogether(clipSplitText(context,
                  'ตอนละไม่เกิน $maximum นาที', 'Up to $maximum min per part')),
              closeKey: const ValueKey('clip-split-parts-close'),
              titleMaxLines: null,
              subtitleMaxLines: null,
            ),
            // Above the list, so undo stays in sight after removing a part
            // further down.
            if (_lastRemoval != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, AppTheme.spaceSm, 0),
                child: _undoRow(_lastRemoval!),
              ),
            Flexible(
              child: ListView(
                key: const ValueKey('clip-split-parts-list'),
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(
                    20, 0, AppTheme.spaceSm, AppTheme.spaceLg),
                children: [
                  // A removed part collapses and one put back opens again;
                  // any other change to the parts redraws them at once.
                  PostDeeAnimatedRows<_PartSlot>(
                    key: ValueKey('clip-split-parts-motion-$_partsMotionEpoch'),
                    items: [
                      for (var index = 0;
                          index < channel.segments.length;
                          index++)
                        _PartSlot(channel.segments[index], index),
                    ],
                    idOf: (part) => (
                      _ticks(part.segment.startSeconds),
                      _ticks(part.segment.endSeconds),
                    ),
                    builder: (context, slots) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var position = 0;
                            position < slots.length;
                            position++)
                          PostDeeRowPresence.of(
                            slots[position],
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (position > 0)
                                  Divider(
                                      height: 1, color: AppTheme.borderSoft),
                                slots[position].leaving
                                    ? _partRow(channel,
                                        slots[position].item.index,
                                        leaving: slots[position].item.segment)
                                    : _partRow(
                                        channel, slots[position].item.index),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_hasGaps(channel)) ...[
                    const SizedBox(height: AppTheme.spaceSm),
                    PostDeeNotice(
                      subtle: true,
                      icon: Icons.info_outline_rounded,
                      message: keepWordsTogether(clipSplitText(
                          context,
                          'ช่วงที่เว้นไว้จะไม่รวมอยู่ในคลิปที่เตรียม',
                          'Skipped ranges will not be included in the prepared clips.')),
                    ),
                  ],
                  if (edited) ...[
                    const SizedBox(height: AppTheme.spaceSm),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        key: const ValueKey('clip-split-reset-ranges'),
                        onPressed:
                            _locked ? null : () => _resetRanges(platform),
                        child: PostDeeBalancedWrap(child: Text(clipSplitText(
                            context,
                            'คืนทุกตอนเป็นอัตโนมัติ',
                            'Reset all parts to automatic'))),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One part's row. A [leaving] row draws the part that was just removed
  /// while it collapses: it keeps its old number, has no keys and does
  /// nothing when tapped.
  Widget _partRow(ClipSplitChannelPlan channel, int index,
      {ClipSplitSegment? leaving}) {
    final segment = leaving ?? channel.segments[index];
    final current = leaving == null;
    final duration = widget.sourceDurationSeconds;
    final middle = (segment.startSeconds + segment.endSeconds) / 2;
    final range =
        '${formatClipSplitTime(segment.startSeconds)}–${formatClipSplitTime(segment.endSeconds)}';
    final length = formatClipSplitTime(segment.durationSeconds);
    final previewLabel =
        clipSplitText(context, 'ดูตัวอย่างตอนที่เลือก', 'Preview this part');
    final number = index + 1;
    // The last part stays: a channel that should get nothing is unticked
    // under "Choose channels" instead.
    final removable = !current || channel.segments.length > 1;
    final removeLabel = _mode == ClipSplitMode.sameParts
        ? clipSplitText(context, 'ลบตอน $number จากทุกช่องทาง',
            'Remove part $number from every channel')
        : clipSplitText(context, 'ลบตอน $number', 'Remove part $number');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceSm),
      child: LayoutBuilder(builder: (context, constraints) {
        // On a narrow phone or with large text the buttons move under the
        // time, so the time keeps the row's width.
        final beside = constraints.maxWidth >= (removable ? 340 : 300) &&
            MediaQuery.textScalerOf(context).scale(14) <= 18;
        // With large text the remove button wraps under Adjust.
        final actions =
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          TextButton(
            key: current ? ValueKey('clip-split-range-$index') : null,
            onPressed: _locked
                ? null
                : () {
                    if (current) _editRange(channel, index);
                  },
            child: PostDeeBalancedWrap(child: Text(clipSplitText(context, 'ปรับ', 'Adjust'))),
          ),
          if (removable)
            IconButton(
              key: current ? ValueKey('clip-split-remove-$index') : null,
              tooltip: removeLabel,
              color: AppTheme.textSecondary,
              onPressed: _locked
                  ? null
                  : () {
                      if (current) _removePart(channel, index);
                    },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ]);
        return Row(children: [
          _ClipStill(
            key: current ? ValueKey('clip-split-preview-$index') : null,
            frames: _frames,
            position: duration > 0 ? middle / duration : 0,
            width: 48,
            height: 72,
            tooltip: previewLabel,
            onTap: _locked || !_canPreview
                ? null
                : () {
                    if (current) _preview(segment);
                  },
          ),
          const SizedBox(width: AppTheme.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PostDeeBalancedWrap(child: Text(clipSplitText(context, 'ตอน $number', 'Part $number'),
                    style: AppTheme.bodyStrong)),
                PostDeeBalancedWrap(child: Text(
                  keepWordsTogether(clipSplitText(
                      context,
                      '$range · ยาว $length นาที',
                      '$range · $length min long')),
                  style: AppTheme.captionText
                      .copyWith(color: AppTheme.textSecondary),
                )),
                if (!beside) actions,
              ],
            ),
          ),
          if (beside) actions,
        ]);
      }),
    );
  }

  /// A quiet line like a subtle notice, with the way back.
  Widget _undoRow(_RemovedPart removal) => Padding(
        key: const ValueKey('clip-split-removed-part'),
        padding: const EdgeInsets.only(bottom: AppTheme.spaceXs),
        child: Semantics(
          liveRegion: true,
          child: Row(children: [
            Icon(Icons.delete_outline_rounded,
                color: AppTheme.textMuted, size: 18),
            const SizedBox(width: AppTheme.spaceSm),
            Expanded(
              child: PostDeeBalancedWrap(child: Text(
                keepWordsTogether(removal.shared
                    ? clipSplitText(
                        context,
                        'ลบตอน ${removal.number} จากทุกช่องทางแล้ว',
                        'Removed part ${removal.number} from every channel')
                    : clipSplitText(context, 'ลบตอน ${removal.number} แล้ว',
                        'Removed part ${removal.number}')),
                style: AppTheme.labelText,
              )),
            ),
            const SizedBox(width: AppTheme.spaceSm),
            TextButton(
              key: const ValueKey('clip-split-undo-remove'),
              onPressed: _locked ? null : _undoRemove,
              child: PostDeeBalancedWrap(child: Text(clipSplitText(context, 'เลิกทำ', 'Undo'))),
            ),
          ]),
        ),
      );
}

/// A part as the parts list draws it: its range and its place in the list.
class _PartSlot {
  const _PartSlot(this.segment, this.index);

  final ClipSplitSegment segment;
  final int index;
}

class _RemovedPart {
  const _RemovedPart(
      {required this.previous, required this.number, required this.shared});

  /// The ranges before the removal; empty means every part was automatic.
  final Map<SocialPlatform, List<ClipSplitSegment>> previous;
  final int number;
  final bool shared;
}

/// A still from the clip at [position] (0–1 of its length), or a plain mint
/// tile while none is ready. With [onTap] it shows a play badge and opens the
/// part's preview.
class _ClipStill extends StatelessWidget {
  const _ClipStill({
    super.key,
    required this.frames,
    required this.position,
    required this.width,
    required this.height,
    this.tooltip,
    this.onTap,
  });

  final ValueListenable<List<Uint8List?>> frames;
  final double position;
  final double width;
  final double height;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final picture = ValueListenableBuilder<List<Uint8List?>>(
      valueListenable: frames,
      builder: (context, frames, _) {
        Uint8List? bytes;
        if (frames.isNotEmpty) {
          final index =
              (position * frames.length).floor().clamp(0, frames.length - 1);
          bytes = frames[index];
        }
        return Stack(fit: StackFit.expand, children: [
          if (bytes != null)
            Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true)
          else if (tooltip == null)
            Icon(Icons.movie_outlined,
                color: AppTheme.accentCyanInk, size: width / 2),
          if (tooltip != null)
            Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: bytes != null
                      ? Colors.black.withValues(alpha: 0.45)
                      : AppTheme.accentCyanInk,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppTheme.spaceXs),
                  child: Icon(Icons.play_arrow_rounded,
                      size: 18,
                      color: onTap == null
                          ? AppTheme.onDarkPrimary.withValues(alpha: 0.5)
                          : AppTheme.onDarkPrimary),
                ),
              ),
            ),
        ]);
      },
    );
    final tile = Material(
      color: AppTheme.mint,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      clipBehavior: Clip.antiAlias,
      child: tooltip == null
          ? SizedBox(width: width, height: height, child: picture)
          : InkWell(
              onTap: onTap,
              child: SizedBox(width: width, height: height, child: picture),
            ),
    );
    if (tooltip == null) return tile;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: tooltip,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip!,
        child: PostDeePressFeedback(child: tile),
      ),
    );
  }
}

class _ClipRangePreviewScreen extends StatefulWidget {
  const _ClipRangePreviewScreen(
      {required this.file,
      required this.segment,
      required this.owner,
      this.pictureAspectRatio});
  final File file;
  final ClipSplitSegment segment;
  final AuthSessionBinding owner;

  /// The clip's upright shape in square pixels when known. The player
  /// reports a clip stored in non-square pixels in its stored shape, which
  /// squeezed it here (owner, 2026-12-12).
  final double? pictureAspectRatio;
  @override
  State<_ClipRangePreviewScreen> createState() =>
      _ClipRangePreviewScreenState();
}

class _ClipRangePreviewScreenState extends State<_ClipRangePreviewScreen>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _loading = true;
  bool _failed = false;
  bool _ended = false;
  bool _commandPending = false;
  bool _foreground = true;

  Duration get _start =>
      Duration(milliseconds: (widget.segment.startSeconds * 1000).round());
  Duration get _end =>
      Duration(milliseconds: (widget.segment.endSeconds * 1000).round());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PostDeeAuthSessionStore.instance.addListener(_sessionChanged);
    _foreground = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (widget.owner.isCurrent) {
      unawaited(_initialize());
    } else {
      _loading = false;
      _failed = true;
    }
  }

  Future<void> _initialize() async {
    final controller = VideoPlayerController.file(widget.file);
    _controller = controller;
    try {
      await controller.initialize().timeout(const Duration(seconds: 15));
      if (!mounted ||
          !widget.owner.isCurrent ||
          !identical(_controller, controller)) {
        return;
      }
      await controller.seekTo(_start).timeout(const Duration(seconds: 5));
      if (!mounted || !widget.owner.isCurrent) return;
      controller.addListener(_checkEnd);
      setState(() => _loading = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  void _sessionChanged() {
    if (widget.owner.isCurrent) return;
    final controller = _controller;
    if (controller != null) unawaited(controller.pause().catchError((_) {}));
    if (mounted) {
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _checkEnd() {
    final controller = _controller;
    if (controller == null || !mounted || _ended) return;
    if (controller.value.position >= _end) {
      _ended = true;
      unawaited(controller.pause().catchError((_) {}));
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    final controller = _controller;
    if (!_foreground && controller != null) {
      unawaited(controller.pause().catchError((_) {}));
    }
    if (mounted) setState(() {});
  }

  Future<void> _togglePlayback() async {
    final controller = _controller;
    if (controller == null ||
        _commandPending ||
        !_foreground ||
        !widget.owner.isCurrent) {
      return;
    }
    setState(() => _commandPending = true);
    try {
      if (controller.value.isPlaying) {
        await controller.pause().timeout(const Duration(seconds: 5));
      } else {
        if (_ended || controller.value.position >= _end) {
          await controller.seekTo(_start).timeout(const Duration(seconds: 5));
        }
        if (!mounted || !_foreground || !widget.owner.isCurrent) return;
        _ended = false;
        await controller.play().timeout(const Duration(seconds: 5));
        if (!mounted ||
            !_foreground ||
            !widget.owner.isCurrent ||
            _ended ||
            controller.value.position >= _end) {
          await controller.pause().timeout(const Duration(seconds: 5));
        }
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _commandPending = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance.removeListener(_sessionChanged);
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_checkEnd);
    if (controller != null) unawaited(controller.dispose().catchError((_) {}));
    super.dispose();
  }

  // Same full-screen look as the review preview; the part's time range sits
  // under the title.
  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = !_loading && !_failed && controller != null;
    Widget frame(bool playing) => PostVideoImmersiveFrame(
          title:
              clipSplitText(context, 'ดูตัวอย่างตอนที่เลือก', 'Preview this part'),
          subtitle:
              '${formatClipSplitTime(widget.segment.startSeconds)}–${formatClipSplitTime(widget.segment.endSeconds)}',
          preview: PostVideoImmersiveFrame.clipOnly,
          video: _loading
              ? const Center(child: CircularProgressIndicator())
              : _failed || controller == null
                  ? Center(
                      child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: PostDeeBalancedWrap(child: Text(
                          clipSplitText(
                              context,
                              'ยังเปิดตัวอย่างคลิปไม่ได้ กรุณากลับไปลองใหม่',
                              'Could not open this preview. Go back and try again.'),
                          textAlign: TextAlign.center)),
                    ))
                  : ColoredBox(
                      color: Colors.black,
                      child: Center(
                          child: AspectRatio(
                              aspectRatio: widget.pictureAspectRatio ??
                                  controller.value.aspectRatio,
                              child: VideoPlayer(controller)))),
          ready: ready,
          playing: playing,
          enabled: ready &&
              !_commandPending &&
              _foreground &&
              widget.owner.isCurrent,
          playbackLabel: clipSplitText(
              context,
              playing ? 'หยุดตัวอย่าง' : 'เล่นตอนนี้',
              playing ? 'Pause preview' : 'Play this part'),
          onTogglePlayback: () => unawaited(_togglePlayback()),
          hasStartedPlayback: playing,
        );
    if (!ready) return frame(false);
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) => frame(value.isPlaying),
    );
  }
}
