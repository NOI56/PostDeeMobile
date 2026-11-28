import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import '../ai_editing/review_video_timeline.dart';
import '../ai_editing/video_duration_probe.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_press_feedback.dart';
import 'cover_editor_localizations.dart';
import 'cover_image_processor.dart';
import 'review_localizations.dart';

class CoverEditorRequest {
  const CoverEditorRequest({
    required this.videoFile,
    required this.videoName,
    required this.platforms,
    this.initialResult,
  });

  final File videoFile;
  final String videoName;
  final List<SocialPlatform> platforms;
  final CoverEditorResult? initialResult;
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
  });

  final File videoFile;
  final String videoName;
  final List<SocialPlatform> platforms;
  final CoverEditorResult? initialResult;
  final CoverImageProcessor? processCover;
  final VideoDurationProbe? probeDuration;
  final ValueChanged<CoverEditorResult>? onSaved;

  @override
  State<CoverEditorScreen> createState() => _CoverEditorScreenState();
}

/// Chooses the cover as one frame of the video. There is no cover text or
/// styling: most destinations cannot take a custom cover image (owner
/// decision 2026-11-14).
class _CoverEditorScreenState extends State<CoverEditorScreen> {
  VideoPlayerController? _videoController;
  Timer? _seekTimer;
  Duration? _pendingSeek;
  int _durationMs = 0;
  bool _videoReady = false;
  // The motion preview could not open; the preview offers a retry.
  bool _videoFailed = false;
  bool _isSaving = false;
  String? _errorMessage;
  late CoverDesign _design;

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
    _seekTimer?.cancel();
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
  }

  static const _previewUnavailableMessage =
      'ยังเปิดภาพเคลื่อนไหวไม่ได้ แต่ยังเลือกเวลาและสร้างหน้าปกได้';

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

  void _selectFrame(Duration position) {
    final milliseconds = clampCoverFrameTimeMs(
      position.inMilliseconds,
      durationMs: _durationMs,
    );
    setState(() {
      _design = _design.copyWith(coverFrameTimeMs: milliseconds);
    });
    _pendingSeek = Duration(milliseconds: milliseconds);
    _seekTimer ??= Timer(const Duration(milliseconds: 100), _runPendingSeek);
  }

  void _runPendingSeek() {
    _seekTimer = null;
    final controller = _videoController;
    final target = _pendingSeek;
    _pendingSeek = null;
    if (controller != null &&
        controller.value.isInitialized &&
        target != null) {
      unawaited(controller.seekTo(target));
    }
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
          _errorMessage = 'สร้างหน้าปกไม่สำเร็จ กรุณาลองใหม่อีกครั้ง';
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
        title: const CoverEditorText(
          'เลือกหน้าปก',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      body: DecoratedBox(
        decoration: AppTheme.screenBackground,
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 116),
            children: [
              _sectionLabel('เลือกเฟรมหน้าปกจากคลิป'),
              const SizedBox(height: 12),
              _buildPreview(),
              const SizedBox(height: 12),
              CoverEditorText(
                'เลื่อนเลือกภาพจากคลิป',
                key: const ValueKey('cover-frame-instruction'),
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              CoverEditorText(
                'ภาพตัวอย่างจะเปลี่ยนตามตำแหน่งเวลา แล้วใช้ภาพนั้นเป็นหน้าปก',
                style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 8),
              ReviewVideoTimeline(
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
                onSeekChanged: _selectFrame,
                onSeekEnd: (position) {
                  _selectFrame(position);
                  _runPendingSeek();
                },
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
                    style: TextStyle(
                      color: AppTheme.warning,
                      fontSize: 12,
                    ),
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
              child: PostDeePressFeedback(child: FilledButton.icon(
                key: const ValueKey('cover-save-button'),
                onPressed: _isSaving ? null : _save,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: CoverEditorText(
                  _isSaving ? 'กำลังสร้างหน้าปก...' : 'ใช้หน้าปกนี้',
                ),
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
              color: const Color(0xFF07120D),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_videoReady && controller != null)
                    FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: controller.value.size.width,
                        height: controller.value.size.height,
                        child: VideoPlayer(controller),
                      ),
                    )
                  else
                    DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF27483A), Color(0xFF07120D)],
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
                        child: Text(
                          formatReviewVideoClock(
                            Duration(
                              milliseconds: _design.coverFrameTimeMs,
                            ),
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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
            TextButton.icon(
              key: const ValueKey('cover-preview-retry'),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _retryVideo,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const CoverEditorText('ลองใหม่'),
            ),
          ],
        ),
      );

  Widget _sectionLabel(String label) => CoverEditorText(
        label,
        style: TextStyle(
          color: AppTheme.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w800,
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
        'Facebook Reels: การแสดงหน้าปกขึ้นอยู่กับ Facebook',
      if (visiblePlatforms.contains(SocialPlatform.tiktok))
        'TikTok: โพสต์ตรงใช้เฟรมที่เลือก ส่งเป็นร่างให้เลือกปกใน TikTok',
      if (visiblePlatforms.contains(SocialPlatform.youtubeShorts))
        'YouTube Shorts: เลือกหน้าปกในแอป YouTube',
    ];

    return Container(
      key: const ValueKey('cover-platform-capability-notice'),
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppTheme.glassDeep : const Color(0xFFF2F8F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).brightness == Brightness.dark
            ? AppTheme.border : const Color(0xFFB9DCCB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: AppTheme.accentCyanInk,
              ),
              const SizedBox(width: 7),
              ReviewText(
                'การรองรับหน้าปก',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: compact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          for (final message in messages)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                '• ${localizeReviewMessage(context, message)}',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: compact ? 10.5 : 11.5,
                  height: 1.35,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
