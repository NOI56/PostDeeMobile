import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/auth/auth_session.dart';
import '../shared/postdee_line_breaks.dart';
import 'clip_split_localizations.dart';
import 'clip_split_plan.dart';
import 'post_video_immersive_frame.dart';
import 'post_video_seek_bar.dart';
import 'post_video_stall_watch.dart';

/// "ดูตัวอย่างตอนที่เลือก" on the clip split screen: one part of the clip in
/// the review preview's full-screen look, with the part's time range under
/// the title.
///
/// Like every clip viewer it plays during a call, explains a clip that
/// never starts, and has the seek bar along the bottom (owner, 2026-12-14).
/// The bar counts from the part's own start, as the part is posted.
class ClipSplitRangePreviewScreen extends StatefulWidget {
  const ClipSplitRangePreviewScreen(
      {super.key,
      required this.file,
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
  State<ClipSplitRangePreviewScreen> createState() =>
      _ClipSplitRangePreviewScreenState();
}

class _ClipSplitRangePreviewScreenState
    extends State<ClipSplitRangePreviewScreen> with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _loading = true;
  bool _failed = false;
  bool _ended = false;
  bool _commandPending = false;
  bool _foreground = true;
  bool _stalled = false;
  bool _seeking = false;
  bool _resumeAfterSeek = false;
  bool _dragSeekInFlight = false;
  Duration? _queuedDragSeek;
  late final _stallWatch = PostVideoStallWatch(onStalled: _onStalled);

  Duration get _start =>
      Duration(milliseconds: (widget.segment.startSeconds * 1000).round());
  Duration get _end =>
      Duration(milliseconds: (widget.segment.endSeconds * 1000).round());
  Duration get _length {
    final length = _end - _start;
    return length.isNegative ? Duration.zero : length;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PostDeeAuthSessionStore.instance.addListener(_sessionChanged);
    _foreground =
        postVideoStillOnScreen(WidgetsBinding.instance.lifecycleState);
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
    _stallWatch.stop();
    final controller = _controller;
    if (controller != null) unawaited(controller.pause().catchError((_) {}));
    if (mounted) {
      setState(() {
        _loading = false;
        _failed = true;
        _seeking = false;
      });
    }
  }

  void _checkEnd() {
    final controller = _controller;
    if (controller == null || !mounted || _ended || _seeking) return;
    if (controller.value.position >= _end) {
      _ended = true;
      unawaited(controller.pause().catchError((_) {}));
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = postVideoStillOnScreen(state);
    final controller = _controller;
    if (!_foreground && controller != null) {
      _stallWatch.stop();
      _resumeAfterSeek = false;
      unawaited(controller.pause().catchError((_) {}));
    }
    if (mounted) setState(() {});
  }

  bool get _canControl =>
      !_loading &&
      !_failed &&
      _controller != null &&
      _foreground &&
      widget.owner.isCurrent;

  Future<void> _togglePlayback() async {
    final controller = _controller;
    if (controller == null ||
        _commandPending ||
        !_foreground ||
        !widget.owner.isCurrent) {
      return;
    }
    setState(() {
      _commandPending = true;
      _stalled = false;
    });
    try {
      if (controller.value.isPlaying) {
        _stallWatch.stop();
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
        } else {
          _stallWatch.watch(controller,
              active: () =>
                  mounted &&
                  identical(_controller, controller) &&
                  widget.owner.isCurrent,
              holding: () => _seeking);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _commandPending = false);
    }
  }

  void _onStalled() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    unawaited(controller.pause().catchError((_) {}));
    setState(() => _stalled = true);
  }

  /// A drag or tap on the seek bar holds the part still while it moves.
  void _startSeek() {
    final controller = _controller;
    if (controller == null || !_canControl) return;
    _resumeAfterSeek = controller.value.isPlaying;
    _stallWatch.stop();
    if (_resumeAfterSeek) unawaited(controller.pause().catchError((_) {}));
    setState(() {
      _seeking = true;
      _stalled = false;
    });
  }

  Duration _inPart(Duration offset) {
    final clamped = offset.isNegative
        ? Duration.zero
        : offset > _length
            ? _length
            : offset;
    return _start + clamped;
  }

  /// One seek at a time while dragging; only the newest move runs next.
  void _seekTo(Duration offset) {
    final controller = _controller;
    if (controller == null || !_seeking || !_canControl) return;
    _queuedDragSeek = _inPart(offset);
    if (_dragSeekInFlight) return;
    _dragSeekInFlight = true;
    unawaited(() async {
      try {
        while (_queuedDragSeek != null &&
            _seeking &&
            identical(_controller, controller)) {
          final next = _queuedDragSeek!;
          _queuedDragSeek = null;
          await controller
              .seekTo(next)
              .timeout(const Duration(seconds: 5))
              .catchError((_) {});
        }
      } finally {
        _dragSeekInFlight = false;
        _queuedDragSeek = null;
      }
    }());
  }

  void _endSeek(Duration offset) {
    final controller = _controller;
    final resume = _resumeAfterSeek;
    final wasSeeking = _seeking;
    _resumeAfterSeek = false;
    setState(() => _seeking = false);
    if (!wasSeeking || controller == null || !_canControl) return;
    final target = _inPart(offset);
    _ended = target >= _end;
    unawaited(() async {
      await controller
          .seekTo(target)
          .timeout(const Duration(seconds: 5))
          .catchError((_) {});
      // Plays on from the new moment only if it was playing before the
      // drag and the part has not ended there.
      if (!resume ||
          !mounted ||
          !identical(_controller, controller) ||
          !_canControl ||
          _ended ||
          controller.value.isPlaying) {
        return;
      }
      await _togglePlayback();
    }());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance.removeListener(_sessionChanged);
    _stallWatch.stop();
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
    Widget frame(VideoPlayerValue? value) => PostVideoImmersiveFrame(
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
          playing: value?.isPlaying ?? false,
          enabled: ready &&
              !_commandPending &&
              _foreground &&
              widget.owner.isCurrent,
          playbackLabel: clipSplitText(
              context,
              value?.isPlaying ?? false ? 'หยุดตัวอย่าง' : 'เล่นตัวอย่าง',
              value?.isPlaying ?? false ? 'Pause preview' : 'Play this part'),
          onTogglePlayback: () => unawaited(_togglePlayback()),
          hasStartedPlayback: value?.isPlaying ?? false,
          message: _stalled
              ? clipSplitText(
                  context, postVideoStalledThai, postVideoStalledEnglish)
              : null,
          seeking: _seeking,
          seekBar: value == null
              ? null
              : PostVideoSeekBar(
                  position: value.position - _start,
                  duration: _length,
                  label: clipSplitText(context, 'เลื่อนเวลาคลิป', 'Seek video'),
                  onSeekStart: _startSeek,
                  onSeek: _seekTo,
                  onSeekEnd: _endSeek,
                ),
        );
    if (!ready) return frame(null);
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) => frame(value),
    );
  }
}
