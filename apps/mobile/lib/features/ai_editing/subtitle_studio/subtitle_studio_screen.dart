import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_theme.dart';
import '../ai_subtitle_frame_preview.dart';
import 'subtitle_draft_store.dart';
import 'subtitle_preview_overlay.dart';
import 'subtitle_project.dart';
import 'subtitle_studio_controller.dart';

typedef SubtitleVideoPreviewBuilder = Widget Function(
  BuildContext context,
  File sourceFile,
);

enum _SubtitleStyleSection { typeface, colors, effects }

enum _SubtitleSaveFailureAction { retry, discard }

bool shouldStopSubtitleCueReplay({
  required int? replayEndMs,
  required bool isPlaying,
  required int sourcePositionMs,
}) =>
    replayEndMs != null && isPlaying && sourcePositionMs >= replayEndMs;

Size subtitleStudioPreviewDisplaySize({
  required Size? verifiedDisplaySizeHint,
  required Size? playerDisplaySize,
}) =>
    _validSubtitleStudioPreviewSize(verifiedDisplaySizeHint) ??
    _validSubtitleStudioPreviewSize(playerDisplaySize) ??
    const Size(9, 16);

Size? _validSubtitleStudioPreviewSize(Size? size) {
  if (size == null ||
      !size.width.isFinite ||
      !size.height.isFinite ||
      size.width <= 0 ||
      size.height <= 0) {
    return null;
  }
  return size;
}

class SubtitleStudioScreen extends StatefulWidget {
  const SubtitleStudioScreen({
    super.key,
    required this.sourceFile,
    required this.initialProject,
    required this.draftStore,
    this.videoPreviewBuilder,
    this.previewDisplaySizeHint,
  });

  final File sourceFile;
  final SubtitleProject initialProject;
  final SubtitleDraftStore draftStore;
  final SubtitleVideoPreviewBuilder? videoPreviewBuilder;
  final Size? previewDisplaySizeHint;

  @override
  State<SubtitleStudioScreen> createState() => _SubtitleStudioScreenState();
}

class _SubtitleStudioScreenState extends State<SubtitleStudioScreen> {
  late final SubtitleStudioController _controller;
  final TextEditingController _cueTextController = TextEditingController();
  VideoPlayerController? _videoController;
  bool _videoReady = false;
  int _sourcePositionMs = 0;
  int? _replayCueEndMs;
  int _nextId = 1;
  String? _lastSelectedCueId;
  _SubtitleStyleSection _styleSection = _SubtitleStyleSection.typeface;
  bool _navigationPending = false;

  bool get _canLeaveStudio =>
      _controller.isInitialized && !_controller.isSaving && !_navigationPending;

  @override
  void initState() {
    super.initState();
    _controller = SubtitleStudioController(
      initialProject: widget.initialProject,
      draftStore: widget.draftStore,
      now: DateTime.now,
      idGenerator: () =>
          'cue-local-${DateTime.now().microsecondsSinceEpoch}-${_nextId++}',
    )..addListener(_onStudioChanged);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    await _controller.initialize();
    if (!mounted) return;
    _syncTextController();
    if (widget.videoPreviewBuilder == null) {
      final video = VideoPlayerController.file(widget.sourceFile);
      _videoController = video;
      video.addListener(_onVideoChanged);
      try {
        await video.initialize();
        final selectedCue = _controller.selectedCue;
        if (selectedCue != null) {
          await video.seekTo(
            Duration(milliseconds: selectedCue.sourceStartMs),
          );
          _sourcePositionMs = selectedCue.sourceStartMs;
        }
        if (mounted) setState(() => _videoReady = true);
      } catch (_) {
        if (mounted) setState(() => _videoReady = false);
      }
    }
  }

  void _onStudioChanged() {
    if (!mounted) return;
    _syncTextController();
    setState(() {});
  }

  void _syncTextController() {
    final cue = _controller.selectedCue;
    final selectedId = cue?.cueId;
    final text = cue == null ? '' : _controller.displayTextFor(cue);
    if (_lastSelectedCueId != selectedId || _cueTextController.text != text) {
      _lastSelectedCueId = selectedId;
      _cueTextController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  void _onVideoChanged() {
    final video = _videoController;
    if (!mounted || video == null || !video.value.isInitialized) return;
    final nextPosition = video.value.position.inMilliseconds;
    if (nextPosition == _sourcePositionMs) return;
    if (shouldStopSubtitleCueReplay(
      replayEndMs: _replayCueEndMs,
      isPlaying: video.value.isPlaying,
      sourcePositionMs: nextPosition,
    )) {
      _replayCueEndMs = null;
      unawaited(video.pause());
    }
    setState(() => _sourcePositionMs = nextPosition);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onStudioChanged)
      ..dispose();
    _cueTextController.dispose();
    final video = _videoController;
    if (video != null) {
      video.removeListener(_onVideoChanged);
      unawaited(video.dispose());
    }
    super.dispose();
  }

  Future<void> _selectCue(SubtitleCue cue) async {
    _replayCueEndMs = null;
    _controller.selectCue(cue.cueId);
    final video = _videoController;
    if (video != null && video.value.isInitialized) {
      await video.seekTo(Duration(milliseconds: cue.sourceStartMs));
    }
    if (mounted) setState(() => _sourcePositionMs = cue.sourceStartMs);
  }

  Future<void> _replaySelectedCue() async {
    final cue = _controller.selectedCue;
    final video = _videoController;
    if (cue == null || video == null || !video.value.isInitialized) return;
    await video.pause();
    _replayCueEndMs = cue.sourceEndMs;
    await video.seekTo(Duration(milliseconds: cue.sourceStartMs));
    await video.play();
  }

  Future<void> _togglePlayback() async {
    final video = _videoController;
    if (video == null || !video.value.isInitialized) return;
    _replayCueEndMs = null;
    if (video.value.isPlaying) {
      await video.pause();
    } else {
      await video.play();
    }
    if (mounted) setState(() {});
  }

  Future<void> _finish() async {
    if (!_canLeaveStudio) return;
    setState(() => _navigationPending = true);
    try {
      final project = await _controller.finish();
      if (mounted) Navigator.of(context).pop(project);
    } on SubtitleProjectValidationException catch (error) {
      _showMessage(error.message);
    } on SubtitleDraftSaveException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _navigationPending = false);
    }
  }

  Future<void> _close() async {
    if (!_canLeaveStudio) return;
    setState(() => _navigationPending = true);
    try {
      while (mounted) {
        final valid = await _controller.flushPendingText();
        if (valid) {
          if (mounted) Navigator.of(context).pop();
          return;
        }

        final message = _controller.validationMessage ??
            'กรุณาใส่ข้อความซับก่อนออกจากหน้านี้';
        if (!message.contains('บันทึกร่างไม่สำเร็จ')) {
          _showMessage(message);
          return;
        }

        final action = await _showSaveFailureDialog();
        if (!mounted) return;
        if (action == _SubtitleSaveFailureAction.retry) continue;
        if (action == _SubtitleSaveFailureAction.discard) {
          Navigator.of(context).pop();
        }
        return;
      }
    } finally {
      if (mounted) setState(() => _navigationPending = false);
    }
  }

  Future<_SubtitleSaveFailureAction?> _showSaveFailureDialog() {
    return showDialog<_SubtitleSaveFailureAction>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('บันทึกร่างไม่ได้'),
        content: const Text(
          'งานแก้ไขยังอยู่บนหน้าจอนี้ คุณสามารถลองบันทึกอีกครั้ง '
          'หรือออกโดยไม่บันทึกได้',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('อยู่แก้ต่อ'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              _SubtitleSaveFailureAction.retry,
            ),
            child: const Text('ลองบันทึกอีกครั้ง'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              _SubtitleSaveFailureAction.discard,
            ),
            child: const Text(
              'ออกโดยไม่บันทึก',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final usesCompactHeader =
        mediaQuery.size.height < 520 || mediaQuery.textScaler.scale(1) > 1.3;
    final usesCompactBody = mediaQuery.size.height < 520;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canLeaveStudio) unawaited(_close());
      },
      child: DefaultTabController(
        length: 2,
        child: Scaffold(
          key: const ValueKey('subtitle-studio-screen'),
          backgroundColor: AppTheme.pitchBlack,
          appBar: AppBar(
            backgroundColor: AppTheme.pitchBlack,
            foregroundColor: Colors.white,
            leading: IconButton(
              onPressed: _canLeaveStudio ? _close : null,
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'บันทึกร่างแล้วกลับ',
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'แต่งซับ',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                if (!usesCompactHeader)
                  const Text(
                    'แก้แล้วเห็นตัวอย่างทันที',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: Color(0xFF9DB0A6),
                    ),
                  ),
              ],
            ),
            actions: [
              IconButton(
                key: const ValueKey('subtitle-undo'),
                onPressed: _controller.canUndo ? _controller.undo : null,
                icon: const Icon(Icons.undo_rounded),
                tooltip: 'ย้อนกลับ',
              ),
              IconButton(
                key: const ValueKey('subtitle-redo'),
                onPressed: _controller.canRedo ? _controller.redo : null,
                icon: const Icon(Icons.redo_rounded),
                tooltip: 'ทำซ้ำ',
              ),
            ],
          ),
          body: !_controller.isInitialized
              ? const Center(child: CircularProgressIndicator())
              : LayoutBuilder(
                  key: const ValueKey('subtitle-studio-responsive-body'),
                  builder: (context, constraints) {
                    var compactPreviewHeight = constraints.maxHeight * 0.36;
                    if (compactPreviewHeight < 96) {
                      compactPreviewHeight = 96;
                    } else if (compactPreviewHeight > 160) {
                      compactPreviewHeight = 160;
                    }

                    return Column(
                      children: [
                        if (usesCompactBody)
                          SizedBox(
                            height: compactPreviewHeight,
                            child: _buildPreview(
                              compactHeight: compactPreviewHeight,
                            ),
                          )
                        else
                          _buildPreview(),
                        if (_controller.validationMessage != null)
                          _buildValidationBanner(
                            _controller.validationMessage!,
                            compact: usesCompactBody,
                          ),
                        const TabBar(
                          indicatorColor: AppTheme.accent,
                          labelColor: AppTheme.accent,
                          unselectedLabelColor: Color(0xFF91A399),
                          tabs: [
                            Tab(
                              key: ValueKey('subtitle-text-tab'),
                              icon: Icon(Icons.subtitles_outlined, size: 19),
                              text: 'ข้อความและเวลา',
                            ),
                            Tab(
                              key: ValueKey('subtitle-style-tab'),
                              icon: Icon(Icons.palette_outlined, size: 19),
                              text: 'รูปแบบซับ',
                            ),
                          ],
                        ),
                        Expanded(
                          child: TabBarView(
                            children: [
                              _buildTextEditor(),
                              _buildStyleEditor(),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: ElevatedButton.icon(
                key: const ValueKey('subtitle-finish'),
                onPressed: _canLeaveStudio ? _finish : null,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 52),
                  backgroundColor: AppTheme.accent,
                  foregroundColor: const Color(0xFF03251A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: Text(
                  _controller.isSaving || _navigationPending
                      ? 'กำลังบันทึก...'
                      : 'สร้างวิดีโอพร้อมซับ',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreview({double? compactHeight}) {
    final video = _videoController;
    final isPlaying = video?.value.isPlaying ?? false;
    final previewCue = _controller.previewCueAt(
      _sourcePositionMs,
      isPlaying: isPlaying,
    );
    final previewText =
        previewCue == null ? '' : _controller.displayTextFor(previewCue);
    final encodedSize = video?.value.size;
    final displaySize = subtitleStudioPreviewDisplaySize(
      verifiedDisplaySizeHint: widget.previewDisplaySizeHint,
      playerDisplaySize: _videoReady && video != null
          ? displayOrientedFrameSize(
              encodedSize ?? Size.zero,
              video.value.rotationCorrection,
            )
          : null,
    );
    final previewAspectRatio = displaySize.width / displaySize.height;

    return Container(
      color: const Color(0xFF08110E),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: compactHeight == null
                      ? 248
                      : compactHeight > 16
                          ? compactHeight - 16
                          : compactHeight,
                ),
                child: AspectRatio(
                  key: const ValueKey('subtitle-studio-preview-aspect'),
                  aspectRatio: previewAspectRatio,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (widget.videoPreviewBuilder case final builder?)
                          builder(context, widget.sourceFile)
                        else if (_videoReady && video != null)
                          VideoPlayer(video)
                        else
                          const ColoredBox(
                            color: Colors.black,
                            child: Center(
                              child: Icon(
                                Icons.movie_outlined,
                                color: Color(0xFF6C7D74),
                              ),
                            ),
                          ),
                        SubtitlePreviewOverlay(
                          text: previewText,
                          layoutTexts: [
                            for (final cue in _controller.project.cues)
                              _controller.displayTextFor(cue),
                          ],
                          style: _controller.project.defaultStyle,
                          onPositionChanged: (position) => _setStyle(
                            normalizedX: position.dx,
                            normalizedY: position.dy,
                          ),
                          currentPlaybackTimeMs: _sourcePositionMs,
                          cueStartMs: previewCue?.sourceStartMs,
                          cueEndMs: previewCue?.sourceEndMs,
                          words:
                              previewCue?.timingMode == SubtitleTimingMode.word
                                  ? previewCue!.words
                                  : const <SubtitleWord>[],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 118,
            child: SingleChildScrollView(
              key: compactHeight == null
                  ? null
                  : const ValueKey('subtitle-preview-controls-scroll'),
              physics: compactHeight == null
                  ? const NeverScrollableScrollPhysics()
                  : const ClampingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.filled(
                    key: const ValueKey('subtitle-playback'),
                    onPressed: video == null ? null : _togglePlayback,
                    icon: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${_formatTime(_sourcePositionMs)} / '
                    '${_formatTime(_controller.project.sourceDurationMs)}',
                    style: const TextStyle(
                      color: Color(0xFFB8C6BF),
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(height: 7),
                  OutlinedButton.icon(
                    onPressed: _replaySelectedCue,
                    // The studio is a fixed dark surface.
                    style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.transparent),
                    icon: const Icon(Icons.replay_rounded, size: 16),
                    label:
                        const Text('ฟังประโยค', style: TextStyle(fontSize: 10)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_controller.project.cues.length} ประโยค',
                    style: const TextStyle(
                      color: AppTheme.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextEditor() {
    final selected = _controller.selectedCue;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: [
        TextField(
          key: const ValueKey('subtitle-cue-text-field'),
          controller: _cueTextController,
          enabled: selected != null,
          minLines: 2,
          maxLines: 3,
          onChanged: _controller.stageSelectedCueText,
          style:
              const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          decoration: _inputDecoration('ข้อความซับที่เลือก'),
        ),
        const SizedBox(height: 10),
        if (selected != null) ...[
          Row(
            children: [
              Expanded(
                  child: _timingControl('เริ่ม', selected.sourceStartMs, true)),
              const SizedBox(width: 8),
              Expanded(
                  child: _timingControl('จบ', selected.sourceEndMs, false)),
            ],
          ),
          const SizedBox(height: 9),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _actionButton(
              key: 'subtitle-add-cue',
              icon: Icons.add_rounded,
              label: 'เพิ่ม',
              onTap: _controller.addCueAfterSelected,
            ),
            _actionButton(
              key: 'subtitle-split-cue',
              icon: Icons.call_split_rounded,
              label: 'แยก',
              onTap: _controller.splitSelectedCue,
            ),
            _actionButton(
              key: 'subtitle-merge-cue',
              icon: Icons.merge_rounded,
              label: 'รวมถัดไป',
              onTap: _controller.mergeSelectedWithNext,
            ),
            _actionButton(
              key: 'subtitle-delete-cue',
              icon: Icons.delete_outline_rounded,
              label: 'ลบ',
              onTap: _controller.deleteSelectedCue,
              destructive: true,
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'ประโยคทั้งหมด',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 7),
        for (var index = 0; index < _controller.project.cues.length; index++)
          _cueCard(index, _controller.project.cues[index]),
      ],
    );
  }

  Widget _timingControl(String label, int valueMs, bool isStart) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF13211B),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFF29443A)),
      ),
      child: Column(
        children: [
          Text('$label ${_formatTime(valueMs)}',
              style: const TextStyle(color: Colors.white, fontSize: 11)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => isStart
                    ? _controller.adjustSelectedTiming(startDeltaMs: -100)
                    : _controller.adjustSelectedTiming(endDeltaMs: -100),
                icon: const Icon(Icons.remove, size: 16),
              ),
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '0.1 วิ',
                    maxLines: 1,
                    style: TextStyle(
                      color: Color(0xFF91A399),
                      fontSize: 9,
                    ),
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => isStart
                    ? _controller.adjustSelectedTiming(startDeltaMs: 100)
                    : _controller.adjustSelectedTiming(endDeltaMs: 100),
                icon: const Icon(Icons.add, size: 16),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildValidationBanner(String message, {required bool compact}) {
    final banner = Container(
      key: const ValueKey('subtitle-validation-banner'),
      width: double.infinity,
      color: const Color(0xFF422006),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Text(
        message,
        style: const TextStyle(
          color: Color(0xFFFBBF24),
          fontSize: 11,
        ),
      ),
    );
    if (!compact) return banner;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 96),
      child: SingleChildScrollView(child: banner),
    );
  }

  Widget _actionButton({
    required String key,
    required IconData icon,
    required String label,
    required bool Function() onTap,
    bool destructive = false,
  }) {
    return OutlinedButton.icon(
      key: ValueKey(key),
      onPressed: () => onTap(),
      style: OutlinedButton.styleFrom(
        // The studio is a fixed dark surface.
        backgroundColor: Colors.transparent,
        foregroundColor:
            destructive ? const Color(0xFFFF8A80) : const Color(0xFFD7E4DD),
      ),
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 11)),
    );
  }

  Widget _cueCard(int index, SubtitleCue cue) {
    final selected = cue.cueId == _controller.selectedCueId;
    final removed = _controller.cueIsRemovedByCut(cue);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: selected ? const Color(0xFF123B2E) : const Color(0xFF121B17),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => _selectCue(cue),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor:
                      selected ? AppTheme.accent : const Color(0xFF26372F),
                  foregroundColor: selected
                      ? const Color(0xFF042419)
                      : const Color(0xFFB1C0B8),
                  child: Text('${index + 1}',
                      style: const TextStyle(fontSize: 10)),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _controller.displayTextFor(cue),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color:
                              removed ? const Color(0xFF78877F) : Colors.white,
                          fontSize: 12,
                          decoration:
                              removed ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${_formatTime(cue.sourceStartMs)} – '
                        '${_formatTime(cue.sourceEndMs)}'
                        '${removed ? '  • ถูกตัดออกจากคลิป' : ''}',
                        style: TextStyle(
                          color: removed
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFF81938A),
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    color: Color(0xFF6E8177), size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStyleEditor() {
    final style = _controller.project.defaultStyle;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: _styleSectionButton(
                  key: 'subtitle-style-section-typeface',
                  label: 'ตัวอักษร',
                  icon: Icons.text_fields_rounded,
                  section: _SubtitleStyleSection.typeface,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _styleSectionButton(
                  key: 'subtitle-style-section-colors',
                  label: 'สี',
                  icon: Icons.palette_outlined,
                  section: _SubtitleStyleSection.colors,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _styleSectionButton(
                  key: 'subtitle-style-section-effects',
                  label: 'เอฟเฟกต์',
                  icon: Icons.auto_awesome_outlined,
                  section: _SubtitleStyleSection.effects,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            key: ValueKey(_styleSection),
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
            children: switch (_styleSection) {
              _SubtitleStyleSection.typeface => _buildTypefaceControls(style),
              _SubtitleStyleSection.colors => _buildColorControls(style),
              _SubtitleStyleSection.effects => _buildEffectControls(style),
            },
          ),
        ),
      ],
    );
  }

  List<Widget> _buildTypefaceControls(SubtitleStyle style) => [
        _styleHeading('ฟอนต์'),
        Row(
          children: [
            Expanded(
              child: _choiceButton(
                key: 'subtitle-font-bai-jamjuree',
                label: 'Bai Jamjuree',
                selected: style.fontId == 'Bai Jamjuree',
                onTap: () => _setStyle(fontId: 'Bai Jamjuree'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _choiceButton(
                key: 'subtitle-font-prompt',
                label: 'Prompt',
                selected: style.fontId == 'Prompt',
                onTap: () => _setStyle(fontId: 'Prompt'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _choiceButton(
                key: 'subtitle-font-anuphan',
                label: 'Anuphan',
                selected: style.fontId == 'Anuphan',
                onTap: () => _setStyle(fontId: 'Anuphan'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _slider(
          label: 'ขนาด ${style.fontSize.round()}',
          value: style.fontSize,
          min: 14,
          max: 42,
          divisions: 28,
          onChanged: (value) => _setStyle(fontSize: value),
        ),
        _styleHeading('ตำแหน่ง'),
        Row(
          children: [
            for (final entry in const [
              (SubtitleAlignment.top, 'บน', 'subtitle-position-top'),
              (SubtitleAlignment.middle, 'กลาง', 'subtitle-position-middle'),
              (SubtitleAlignment.bottom, 'ล่าง', 'subtitle-position-bottom'),
            ]) ...[
              Expanded(
                child: _choiceButton(
                  key: entry.$3,
                  label: entry.$2,
                  selected: style.alignment == entry.$1,
                  onTap: () => _setStyle(alignment: entry.$1),
                ),
              ),
              if (entry.$1 != SubtitleAlignment.bottom)
                const SizedBox(width: 7),
            ],
          ],
        ),
      ];

  List<Widget> _buildColorControls(SubtitleStyle style) => [
        _styleHeading('สีข้อความ'),
        _colorRow(
          keyPrefix: 'subtitle-color-text',
          selected: style.textColor,
          values: const ['#FFFFFF', '#FFF45C', '#00E5A8', '#FF6B6B'],
          onChanged: (value) => _setStyle(textColor: value),
        ),
        const SizedBox(height: 16),
        _styleHeading('สีคำที่กำลังพูด'),
        const Text(
          'เปลี่ยนสีตามคำที่ได้ยิน เพื่อให้ซับตามเสียงชัดขึ้น',
          style: TextStyle(color: Color(0xFF91A399), fontSize: 10),
        ),
        const SizedBox(height: 8),
        _colorRow(
          keyPrefix: 'subtitle-color-active',
          selected: style.activeWordColor,
          values: const ['#00E5A8', '#FFF45C', '#FF6B6B', '#60A5FA'],
          onChanged: (value) => _setStyle(activeWordColor: value),
        ),
        const SizedBox(height: 16),
        _styleHeading('สีขอบ'),
        _colorRow(
          keyPrefix: 'subtitle-color-outline',
          selected: style.outlineColor,
          values: const ['#000000', '#FFFFFF', '#052E21', '#7C2D12'],
          onChanged: (value) => _setStyle(outlineColor: value),
        ),
        _slider(
          label: 'ความหนาขอบ ${style.outlineWidth.toStringAsFixed(1)}',
          value: style.outlineWidth,
          min: 0,
          max: 5,
          divisions: 10,
          onChanged: (value) => _setStyle(outlineWidth: value),
        ),
        _styleHeading('สีเงา'),
        _colorRow(
          keyPrefix: 'subtitle-color-shadow',
          selected: style.shadowColor,
          values: const ['#000000', '#FFFFFF', '#052E21', '#7C2D12'],
          onChanged: (value) => _setStyle(shadowColor: value),
        ),
        _slider(
          label: 'ระยะเงา ${style.shadowDepth.toStringAsFixed(1)}',
          value: style.shadowDepth,
          min: 0,
          max: 6,
          divisions: 12,
          onChanged: (value) => _setStyle(shadowDepth: value),
        ),
      ];

  List<Widget> _buildEffectControls(SubtitleStyle style) => [
        _styleHeading('การเคลื่อนไหวของซับ'),
        const Text(
          'เลือกแล้วกดฟังประโยค เพื่อดูเอฟเฟกต์ตามเวลาจริง',
          style: TextStyle(color: Color(0xFF91A399), fontSize: 10),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _choiceButton(
                key: 'subtitle-effect-none',
                label: 'ไม่มี',
                selected: style.animation == 'none',
                onTap: () => _setStyle(animation: 'none'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _choiceButton(
                key: 'subtitle-effect-pop',
                label: 'เด้ง',
                selected: style.animation == 'pop',
                onTap: () => _setStyle(animation: 'pop'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _choiceButton(
                key: 'subtitle-effect-fade',
                label: 'เฟด',
                selected: style.animation == 'fade',
                onTap: () => _setStyle(animation: 'fade'),
              ),
            ),
          ],
        ),
      ];

  Widget _styleSectionButton({
    required String key,
    required String label,
    required IconData icon,
    required _SubtitleStyleSection section,
  }) {
    final selected = _styleSection == section;
    return OutlinedButton.icon(
      key: ValueKey(key),
      onPressed: () {
        if (!selected) setState(() => _styleSection = section);
      },
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        backgroundColor:
            selected ? const Color(0xFF0F4D39) : const Color(0xFF101A16),
        foregroundColor: selected ? AppTheme.accent : const Color(0xFF9EB0A6),
        side: BorderSide(
          color: selected ? AppTheme.accent : const Color(0xFF30443A),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: Icon(icon, size: 16),
      label: Text(
        label,
        maxLines: 1,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _styleHeading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(
          text,
          style: const TextStyle(
            color: Color(0xFFDCE7E1),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _choiceButton({
    required String key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return OutlinedButton(
      key: ValueKey(key),
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor:
            selected ? const Color(0xFF0F4D39) : const Color(0xFF13211B),
        foregroundColor: selected ? AppTheme.accent : const Color(0xFFC5D2CB),
        side: BorderSide(
          color: selected ? AppTheme.accent : const Color(0xFF30443A),
        ),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }

  Widget _colorRow({
    required String keyPrefix,
    required String selected,
    required List<String> values,
    required ValueChanged<String> onChanged,
  }) {
    return Wrap(
      spacing: 10,
      children: [
        for (final value in values)
          InkWell(
            key: ValueKey(
              '$keyPrefix-${value.replaceFirst('#', '').toLowerCase()}',
            ),
            onTap: () => onChanged(value),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: subtitleColor(value),
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected == value
                      ? AppTheme.accent
                      : const Color(0xFF64766D),
                  width: selected == value ? 4 : 1,
                ),
              ),
              child: selected == value
                  ? Icon(
                      Icons.check_rounded,
                      color: value == '#000000'
                          ? Colors.white
                          : const Color(0xFF052E21),
                    )
                  : null,
            ),
          ),
      ],
    );
  }

  Widget _slider({
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Color(0xFFC8D5CE), fontSize: 11)),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            activeColor: AppTheme.accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  void _setStyle({
    String? fontId,
    double? fontSize,
    String? textColor,
    String? activeWordColor,
    String? outlineColor,
    double? outlineWidth,
    String? shadowColor,
    double? shadowDepth,
    SubtitleAlignment? alignment,
    double? normalizedX,
    double? normalizedY,
    int? maxLines,
    String? animation,
  }) {
    _controller.updateDefaultStyle(
      copySubtitleStyle(
        _controller.project.defaultStyle,
        fontId: fontId,
        fontSize: fontSize,
        textColor: textColor,
        activeWordColor: activeWordColor,
        outlineColor: outlineColor,
        outlineWidth: outlineWidth,
        shadowColor: shadowColor,
        shadowDepth: shadowDepth,
        alignment: alignment,
        normalizedX: normalizedX,
        normalizedY: normalizedY,
        maxLines: maxLines,
        animation: animation,
      ),
    );
  }

  InputDecoration _inputDecoration(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Color(0xFF91A399)),
        filled: true,
        fillColor: const Color(0xFF13211B),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF30443A)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.accent, width: 1.5),
        ),
      );

  String _formatTime(int milliseconds) {
    final totalSeconds = milliseconds ~/ 1000;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    final tenths = (milliseconds % 1000) ~/ 100;
    return '$minutes:${seconds.toString().padLeft(2, '0')}.$tenths';
  }
}
