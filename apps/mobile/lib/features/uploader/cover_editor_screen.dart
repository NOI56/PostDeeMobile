import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/media/video_duration_probe.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'clip_edit_seek.dart';
import 'cover_editor_localizations.dart';
import 'cover_frame_stills.dart';
import 'cover_frame_strip.dart';
import 'cover_image_processor.dart';
import 'cover_profile_preview_screen.dart';
import 'cover_video_timeline.dart';
import 'picture_content_box.dart';
import 'picture_content_cover.dart';
import 'review_localizations.dart';
import 'video_strip_stills.dart';

class CoverEditorRequest {
  const CoverEditorRequest({
    required this.videoFile,
    required this.videoName,
    required this.platforms,
    this.initialResult,
    this.pictureAspectRatio,
    this.pictureContent,
  });

  final File videoFile;
  final String videoName;
  final List<SocialPlatform> platforms;
  final CoverEditorResult? initialResult;

  /// The clip's upright width divided by its height in square pixels, as
  /// the composer read it. Null when unknown; the picker then uses the
  /// player's size.
  final double? pictureAspectRatio;

  /// The wide picture between black bars the post fills the screen from,
  /// when it does: the preview shows the cover cut from it, as the send
  /// uploads it. The saved cover stays the whole frame's 9:16 cut, since
  /// the seller may switch back to the whole picture.
  final PictureContentBox? pictureContent;
}

typedef UploaderCoverEditorLauncher = Future<CoverEditorResult?> Function(
  BuildContext context,
  CoverEditorRequest request,
);

class CoverEditorScreen extends StatefulWidget {
  const CoverEditorScreen({
    super.key,
    required this.videoFile,
    required this.videoName,
    required this.platforms,
    this.initialResult,
    this.processCover,
    this.probeDuration,
    this.onSaved,
    this.pictureAspectRatio,
    this.readFrameStill,
    this.pictureContent,
  });

  final File videoFile;
  final String videoName;
  final List<SocialPlatform> platforms;
  final CoverEditorResult? initialResult;
  final CoverImageProcessor? processCover;
  final VideoDurationProbe? probeDuration;
  final ValueChanged<CoverEditorResult>? onSaved;

  /// See [CoverEditorRequest.pictureAspectRatio]. The player reports a clip
  /// stored in non-square pixels in its stored shape, which squeezed the
  /// picture here (owner, 2026-12-11: a landscape game clip stored 1080 x
  /// 2400 showed upright and narrow).
  final double? pictureAspectRatio;

  /// Reads the frame strip's stills; when null, [coverFrameStillReader]
  /// (the phone's own video pipeline, else FFmpeg).
  final CoverFrameStillReader? readFrameStill;

  /// See [CoverEditorRequest.pictureContent].
  final PictureContentBox? pictureContent;

  @override
  State<CoverEditorScreen> createState() => _CoverEditorScreenState();
}

/// Chooses the cover as one frame of the video. There is no cover text or
/// styling: most destinations cannot take a custom cover image (owner
/// decision 2026-11-14).
class _CoverEditorScreenState extends State<CoverEditorScreen> {
  static const _videoSourceId = 'cover-video';

  VideoPlayerController? _videoController;
  // One seek at a time, newest frame wins, so the picture follows the finger
  // on Android instead of waiting until it stops (owner, POCO, 2026-12-06).
  late final _seeks = ClipEditSeekQueue(
    playerFor: (_) {
      final controller = _videoController;
      return controller != null && controller.value.isInitialized
          ? controller
          : null;
    },
    isActive: () => mounted,
  );
  int _durationMs = 0;
  bool _videoReady = false;
  // The motion preview could not open; the preview offers a retry.
  bool _videoFailed = false;
  bool _isSaving = false;
  String? _errorMessage;
  late CoverDesign _design;
  // The frame strip's stills; a null one is still loading or failed.
  final _stills = List<Uint8List?>.filled(coverFrameStillCount, null);
  bool _stillsStarted = false;

  int get _maximumFrameTimeMs => maxSelectableCoverFrameTimeMs(_durationMs);

  @override
  void initState() {
    super.initState();
    // A cover saved by an earlier build may carry text and styling. Reopen
    // it on the same frame only; saving replaces it with a plain frame.
    _design = CoverDesign(
      coverFrameTimeMs: widget.initialResult?.design.coverFrameTimeMs ?? 0,
    );
    unawaited(_loadDuration());
    unawaited(_initializeVideo());
  }

  @override
  void dispose() {
    _seeks.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _loadDuration() async {
    final probe =
        widget.probeDuration ?? const FfprobeVideoDurationProbe().call;
    final seconds = await probe(widget.videoFile);
    if (!mounted || seconds == null || seconds <= 0) return;

    setState(() {
      _durationMs = (seconds * 1000).round();
      _design = _design.copyWith(
        coverFrameTimeMs: clampCoverFrameTimeMs(
          _design.coverFrameTimeMs,
          durationMs: _durationMs,
        ),
      );
    });
    _startStills();
  }

  /// Reads the strip's stills one at a time, once the clip's length is known
  /// and the player has opened (or failed), so the stills never hold up the
  /// picture above them.
  void _startStills() {
    if (_stillsStarted || _durationMs <= 0 || !(_videoReady || _videoFailed)) {
      return;
    }
    _stillsStarted = true;
    unawaited(_loadStills(
        coverFrameStillTimesMs(_durationMs, count: _stills.length)));
  }

  Future<void> _loadStills(List<int> timesMs) async {
    final read = widget.readFrameStill ??
        coverFrameStillReader(
            toleranceMs: stripStillToleranceMs(_durationMs, timesMs.length));
    // Spread across the strip first, a few at a time, so the phone's reader
    // and FFmpeg work side by side and every tile soon shows a near still.
    final order = spreadStillOrder(timesMs.length);
    var next = 0;
    Future<void> lane() async {
      while (next < order.length) {
        if (!mounted) return;
        final index = order[next++];
        Uint8List? bytes;
        try {
          bytes = await read(widget.videoFile, timesMs[index]);
        } catch (_) {
          bytes = null;
        }
        if (!mounted) return;
        if (bytes != null && bytes.isNotEmpty) {
          setState(() => _stills[index] = bytes);
        }
      }
    }

    await Future.wait([for (var count = 0; count < 3; count++) lane()]);
  }

  static const _previewUnavailableMessage =
      'ยังเล่นคลิปตัวอย่างไม่ได้ แต่ยังเลือกเฟรมและสร้างหน้าปกได้';

  Future<void> _initializeVideo() async {
    final previous = _videoController;
    final controller = VideoPlayerController.file(widget.videoFile);
    _videoController = controller;
    if (previous != null) unawaited(previous.dispose());
    try {
      await controller.initialize();
      await controller.setLooping(true);
      final controllerDurationMs = controller.value.duration.inMilliseconds;
      final effectiveDurationMs =
          controllerDurationMs > 0 ? controllerDurationMs : _durationMs;
      final frameTimeMs = clampCoverFrameTimeMs(
        _design.coverFrameTimeMs,
        durationMs: effectiveDurationMs,
      );
      if (frameTimeMs > 0) {
        await controller.seekTo(
          Duration(milliseconds: frameTimeMs),
        );
      }
      if (!mounted || !identical(_videoController, controller)) return;
      setState(() {
        _videoReady = true;
        if (controller.value.duration > Duration.zero) {
          _durationMs = controllerDurationMs;
        }
        _design = _design.copyWith(coverFrameTimeMs: frameTimeMs);
      });
    } catch (_) {
      if (mounted && identical(_videoController, controller)) {
        setState(() {
          _videoFailed = true;
          _errorMessage = _previewUnavailableMessage;
        });
      }
    }
    if (mounted && identical(_videoController, controller)) _startStills();
  }

  /// Opens the motion preview again after it failed. The chosen frame time
  /// stays as it is.
  void _retryVideo() {
    if (!_videoFailed) return;
    setState(() {
      _videoFailed = false;
      if (_errorMessage == _previewUnavailableMessage) _errorMessage = null;
    });
    unawaited(_initializeVideo());
  }

  /// [scrub] marks a frame of a drag still under way: the player's
  /// scrubbing mode shows it sooner; the drag's end lands on the exact frame.
  void _selectFrame(Duration position, {bool scrub = false}) {
    final milliseconds = clampCoverFrameTimeMs(
      position.inMilliseconds,
      durationMs: _durationMs,
    );
    setState(() {
      _design = _design.copyWith(coverFrameTimeMs: milliseconds);
    });
    _seeks.want(_videoSourceId, Duration(milliseconds: milliseconds),
        scrub: scrub);
    unawaited(_seeks.drain());
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final design = CoverDesign(
      coverFrameTimeMs: clampCoverFrameTimeMs(
        _design.coverFrameTimeMs,
        durationMs: _durationMs,
      ),
    );
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final processor = widget.processCover ?? FfmpegCoverImageProcessor().call;
      final result = await processor(
        CoverImageRequest(
          videoFile: widget.videoFile,
          fileName: widget.videoName,
          design: design,
          durationMs: _durationMs > 0 ? _durationMs : null,
        ),
      );
      if (!mounted) {
        await result.cleanupTemporaryFiles();
        return;
      }
      widget.onSaved?.call(result);
      final didPop = await Navigator.of(context).maybePop(result);
      if (!didPop && widget.onSaved == null) {
        await result.cleanupTemporaryFiles();
      }
    } on CoverImageException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'สร้างหน้าปกไม่สำเร็จ กรุณาลองใหม่';
        });
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const CoverEditorText('เลือกหน้าปก'),
      ),
      body: DecoratedBox(
        decoration: AppTheme.screenBackground,
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 116),
            children: [
              _buildPreview(),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: CoverEditorText(
                      'เลื่อนเลือกภาพจากคลิป',
                      key: const ValueKey('cover-frame-instruction'),
                      style: AppTheme.bodyStrong,
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceSm),
                  TextButton.icon(
                    key: const ValueKey('cover-profile-preview-button'),
                    // A finished save closes the top page, so none may open over
                    // the picker until then.
                    onPressed: _isSaving ? null : _openProfilePreview,
                    icon: const Icon(Icons.visibility_outlined, size: 20),
                    label: const CoverEditorText('พรีวิว'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ReviewVideoTimeline(
                stills: _stills,
                sliderKey: const ValueKey('cover-frame-slider'),
                positionLabel:
                    coverEditorText(context, 'ตำแหน่งวิดีโอ', 'Video position'),
                semanticValueFormatter: (elapsed, duration, remaining) =>
                    coverTimelineSemantics(
                        context, elapsed, duration, remaining),
                remainingLabelFormatter: (seconds) =>
                    coverRemainingTime(context, seconds),
                position: Duration(milliseconds: _design.coverFrameTimeMs),
                duration: Duration(milliseconds: _durationMs),
                maxPosition: Duration(milliseconds: _maximumFrameTimeMs),
                enabled: _durationMs > 0 && !_isSaving,
                onSeekStart: (position) {
                  unawaited(_videoController?.pause());
                  _selectFrame(position);
                },
                onSeekChanged: (position) =>
                    _selectFrame(position, scrub: true),
                onSeekEnd: _selectFrame,
              ),
              const SizedBox(height: 16),
              CoverPlatformCapabilityNotice(platforms: widget.platforms),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.statusWaitingBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: AppTheme.warning.withValues(alpha: 0.45)),
                  ),
                  child: CoverEditorText(
                    _errorMessage!,
                    style:
                        AppTheme.captionText.copyWith(color: AppTheme.warning),
                  ),
                ),
              ],
            ],
          ),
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: SizedBox(
              height: 52,
              child: PostDeePressFeedback(
                  child: FilledButton(
                key: const ValueKey('cover-save-button'),
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: AppTheme.spaceSm),
                          Flexible(
                              child: CoverEditorText('กำลังสร้างหน้าปก...')),
                        ],
                      )
                    : const CoverEditorText('ใช้หน้าปกนี้'),
              )),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreview() {
    final controller = _videoController;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: AspectRatio(
          aspectRatio: 9 / 16,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: ColoredBox(
              color: AppTheme.videoStage,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_videoReady && controller != null) ...[
                    _picture(controller,
                        key: const ValueKey('cover-preview-picture')),
                    ..._profileTrimBands(),
                  ] else
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            AppTheme.videoStageLoading,
                            AppTheme.videoStage,
                          ],
                        ),
                      ),
                      child: Center(
                        child: _videoFailed
                            ? _buildPreviewFailed()
                            : _buildPreviewLoading(),
                      ),
                    ),
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        child: PostDeeBalancedWrap(
                            child: Text(
                          formatReviewVideoClock(
                            Duration(
                              milliseconds: _design.coverFrameTimeMs,
                            ),
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: AppTheme.fontMicro,
                            fontWeight: FontWeight.w700,
                          ),
                        )),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The paused player at the chosen frame, filling its box from the middle
  /// as the saved cover does: the picture is laid out in its real shape (in
  /// square pixels) and the box cuts the sides or the top and bottom. With
  /// [CoverEditorScreen.pictureContent] the middle of that picture fills it
  /// instead, as the uploaded cover does.
  Widget _picture(VideoPlayerController controller, {Key? key}) {
    final content = widget.pictureContent;
    if (content != null) {
      return PictureContentCover(
        key: key,
        content: content,
        frameAspectRatio: _pictureAspectRatio(controller),
        child: VideoPlayer(controller),
      );
    }
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        key: key,
        width: 1000 * _pictureAspectRatio(controller),
        height: 1000,
        child: VideoPlayer(controller),
      ),
    );
  }

  double _pictureAspectRatio(VideoPlayerController controller) {
    final known = widget.pictureAspectRatio;
    if (known != null && known.isFinite && known > 0) return known;
    final size = controller.value.size;
    return size.width > 0 && size.height > 0
        ? size.width / size.height
        : 9 / 16;
  }

  /// A profile grid shows the cover without a little at the top and bottom.
  /// The picture dims those parts, as TikTok's own cover picker does, whatever
  /// the post's channels are (owner request 2026-12-19): hiding them and the
  /// preview without TikTok or Instagram looked like they had gone missing.
  List<Widget> _profileTrimBands() => [
        for (final top in const [true, false])
          IgnorePointer(
            child: ExcludeSemantics(
              child: Align(
                alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
                child: FractionallySizedBox(
                  key: ValueKey(top
                      ? 'cover-profile-trim-top'
                      : 'cover-profile-trim-bottom'),
                  widthFactor: 1,
                  heightFactor: coverProfileTileTrim,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.38),
                  ),
                ),
              ),
            ),
          ),
      ];

  /// Opens the profile grid preview with the chosen frame: the player when it
  /// opened, else the nearest strip still.
  Future<void> _openProfilePreview() async {
    final controller = _videoController;
    if (controller != null && controller.value.isInitialized) {
      unawaited(controller.pause());
    }
    final Widget cover;
    if (_videoReady && controller != null) {
      cover = _picture(controller);
    } else {
      final still = nearestCoverFrameStill(
        _stills,
        _durationMs > 0 ? _design.coverFrameTimeMs / _durationMs : 0,
      );
      cover = still == null
          ? ColoredBox(color: AppTheme.videoStage)
          : Image.memory(still, fit: BoxFit.cover, gaplessPlayback: true);
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CoverProfilePreviewScreen(cover: cover),
      ),
    );
  }

  /// Shown until the player has the first frame, so a large clip does not
  /// look stuck.
  Widget _buildPreviewLoading() => const Padding(
        key: ValueKey('cover-preview-loading'),
        padding: EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white70,
              ),
            ),
            SizedBox(height: 12),
            CoverEditorText(
              'กำลังโหลดวิดีโอ...',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white70,
                fontSize: AppTheme.fontCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  /// The preview could not open. The notice under the timeline explains it;
  /// here the member can try again.
  Widget _buildPreviewFailed() => Padding(
        key: const ValueKey('cover-preview-failed'),
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.video_file_outlined,
              size: 44,
              color: Colors.white54,
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const ValueKey('cover-preview-retry'),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _retryVideo,
              child: const CoverEditorText('ลองใหม่'),
            ),
          ],
        ),
      );
}

class CoverPlatformCapabilityNotice extends StatelessWidget {
  const CoverPlatformCapabilityNotice({
    super.key,
    required this.platforms,
    this.compact = false,
  });

  final List<SocialPlatform> platforms;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final visiblePlatforms = platforms.isEmpty
        ? const [
            SocialPlatform.tiktok,
            SocialPlatform.youtubeShorts,
            SocialPlatform.instagramReels,
            SocialPlatform.facebookReels,
          ]
        : platforms;
    final messages = <String>[
      if (visiblePlatforms.contains(SocialPlatform.instagramReels))
        'Instagram Reels: ใช้เฟรมที่เลือกเป็นหน้าปก',
      if (visiblePlatforms.contains(SocialPlatform.facebookReels))
        'Facebook Reels: Facebook อาจใช้เฟรมอื่นเป็นหน้าปก',
      if (visiblePlatforms.contains(SocialPlatform.tiktok))
        'TikTok: โพสต์ตรงใช้เฟรมที่เลือก ถ้าส่งเป็นร่างใน TikTok ให้เลือกหน้าปกใน TikTok',
      if (visiblePlatforms.contains(SocialPlatform.youtubeShorts))
        'YouTube Shorts: เลือกหน้าปกในแอป YouTube',
      if (visiblePlatforms.contains(SocialPlatform.threads))
        'Threads: Threads เลือกหน้าปกจากคลิปเอง',
    ];

    return Container(
      key: const ValueKey('cover-platform-capability-notice'),
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppTheme.glassDeep
            : const Color(0xFFF2F8F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: Theme.of(context).brightness == Brightness.dark
                ? AppTheme.border
                : const Color(0xFFB9DCCB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReviewText(
            'หน้าปกบนแต่ละช่องทาง',
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: compact ? 11.5 : 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          for (final message in messages)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: PostDeeBalancedWrap(
                  child: Text(
                '• ${localizeReviewMessage(context, message)}',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: compact ? 10.5 : 11.5,
                  height: 1.35,
                ),
              )),
            ),
        ],
      ),
    );
  }
}
