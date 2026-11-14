import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import 'postdee_shared_clip.dart';

/// Builds the paused player used for a post's still frame. Widget tests inject
/// a fake so they never create a real native player.
typedef PostVideoThumbnailControllerFactory = VideoPlayerController Function(
  Uri videoUrl,
);

/// A post's preview frame that fills its parent: the cover image when there
/// is one, otherwise one paused frame of the video, otherwise a quiet
/// placeholder. Shared by Home's latest posts and Post details.
///
/// Keys use [keyPrefix]: `<prefix>-cover-<id>`, `<prefix>-video-<id>` and
/// `<prefix>-placeholder-<id>`.
class PostVideoThumbnail extends StatelessWidget {
  const PostVideoThumbnail({
    super.key,
    required this.postId,
    required this.coverUrl,
    required this.videoUrl,
    required this.frameTimeMs,
    required this.isActive,
    required this.createController,
    this.keyPrefix = 'home-latest-post',
    this.coverCacheWidth = 144,
    this.showPlaceholderIcon = true,
  });

  final String postId;
  final Uri? coverUrl;
  final Uri? videoUrl;
  final int? frameTimeMs;
  final bool isActive;
  final PostVideoThumbnailControllerFactory? createController;
  final String keyPrefix;
  final int coverCacheWidth;

  /// Post details draws its own play button on top, so it hides this one.
  final bool showPlaceholderIcon;

  Widget _placeholder() => PostVideoThumbnailPlaceholder(
        key: ValueKey('$keyPrefix-placeholder-$postId'),
        showIcon: showPlaceholderIcon,
      );

  @override
  Widget build(BuildContext context) {
    final cover = coverUrl;
    // Inside a shared clip, tell its flight what this tile shows.
    PostDeeSharedClip.slotOf(context)
      ?..coverUrl = cover
      ..coverCacheWidth = coverCacheWidth
      ..placeholderIcon = showPlaceholderIcon;
    if (cover != null) {
      return Image.network(
        cover.toString(),
        key: ValueKey('$keyPrefix-cover-$postId'),
        fit: BoxFit.cover,
        cacheWidth: coverCacheWidth,
        excludeFromSemantics: true,
        frameBuilder: (context, child, frame, synchronouslyLoaded) =>
            synchronouslyLoaded || frame != null ? child : _placeholder(),
        errorBuilder: (context, error, stackTrace) => _placeholder(),
      );
    }
    return _PostVideoFrame(
      postId: postId,
      videoUrl: videoUrl,
      frameTimeMs: frameTimeMs,
      isActive: isActive,
      createController: createController,
      keyPrefix: keyPrefix,
      placeholder: _placeholder,
    );
  }
}

/// One post's still frame: the post id and the chosen frame time.
typedef _FrameKey = (String postId, int? frameTimeMs);

/// Every mounted [_PostVideoFrame], by the frame it shows, so a tile whose
/// own player is still loading can draw the same frame another tile already
/// has on screen (for example Post details' preview while Home's row, which
/// it grew out of, stays mounted underneath). Lookups ask each frame's own
/// readiness at that moment and never keep a controller.
class _ReadyPostFrames extends ChangeNotifier {
  _ReadyPostFrames._();

  static final instance = _ReadyPostFrames._();

  final _frames = <_FrameKey, List<_PostVideoFrameState>>{};

  void register(_FrameKey key, _PostVideoFrameState state) =>
      (_frames[key] ??= []).add(state);

  void unregister(_FrameKey key, _PostVideoFrameState state) {
    final states = _frames[key];
    if (states == null) return;
    states.remove(state);
    if (states.isEmpty) _frames.remove(key);
  }

  /// The ready paused player of another frame for [key], if any.
  VideoPlayerController? readyFor(
    _FrameKey key, {
    required _PostVideoFrameState except,
  }) {
    for (final state in _frames[key] ?? const <_PostVideoFrameState>[]) {
      if (identical(state, except)) continue;
      final controller = state._readyController();
      if (controller != null) return controller;
    }
    return null;
  }

  /// Called when a frame's own player became ready or stopped being ready.
  void readinessChanged() => notifyListeners();
}

class _PostVideoFrame extends StatefulWidget {
  const _PostVideoFrame({
    required this.postId,
    required this.videoUrl,
    required this.frameTimeMs,
    required this.isActive,
    required this.createController,
    required this.keyPrefix,
    required this.placeholder,
  });

  final String postId;
  final Uri? videoUrl;
  final int? frameTimeMs;
  final bool isActive;
  final PostVideoThumbnailControllerFactory? createController;
  final String keyPrefix;
  final Widget Function() placeholder;

  @override
  State<_PostVideoFrame> createState() => _PostVideoFrameState();
}

class _PostVideoFrameState extends State<_PostVideoFrame>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _isReady = false;
  int _generation = 0;
  bool _foreground = true;
  PostDeeSharedClipSlot? _sharedClipSlot;
  late _FrameKey _frameKey;
  bool _rebuildScheduled = false;

  // This tile's own ready paused player. Only this one is ever lent to
  // another tile of the same frame.
  VideoPlayerController? _readyController() {
    final controller = _controller;
    if (!mounted || !_isReady || controller == null) return null;
    final value = controller.value;
    return value.isInitialized &&
            !value.hasError &&
            value.size.width > 0 &&
            value.size.height > 0
        ? controller
        : null;
  }

  // Another tile's ready frame of the same post and frame time. It is only
  // drawn: this state never commands, listens to or disposes it.
  VideoPlayerController? _borrowedController() =>
      _ReadyPostFrames.instance.readyFor(_frameKey, except: this);

  // The frame on screen now, so a shared clip's flight can show the same
  // paused player instead of creating another one.
  VideoPlayerController? _shownController() {
    if (!mounted) return null;
    return _readyController() ?? _borrowedController();
  }

  void _onReadyFramesChanged() {
    // With a frame of its own, another tile's frame is not drawn.
    if (!mounted || _readyController() != null) return;
    // A frame can stop while the tree is building or being finalized (a
    // lender's dispose), when setState is not allowed; rebuild after it.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_rebuildScheduled) return;
      _rebuildScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _rebuildScheduled = false;
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _frameKey = (widget.postId, widget.frameTimeMs);
    _ReadyPostFrames.instance
      ..register(_frameKey, this)
      ..addListener(_onReadyFramesChanged);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _startController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final slot = PostDeeSharedClip.slotOf(context);
    if (!identical(slot, _sharedClipSlot)) {
      _sharedClipSlot?.detachVideo(_shownController);
      _sharedClipSlot = slot?..attachVideo(_shownController);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    _stopController();
    if (_foreground) _startController();
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _PostVideoFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    final frameKey = (widget.postId, widget.frameTimeMs);
    final frameKeyChanged = frameKey != _frameKey;
    if (frameKeyChanged) {
      _ReadyPostFrames.instance
        ..unregister(_frameKey, this)
        ..register(frameKey, this);
      _frameKey = frameKey;
    }
    if (oldWidget.videoUrl != widget.videoUrl ||
        oldWidget.frameTimeMs != widget.frameTimeMs ||
        oldWidget.isActive != widget.isActive ||
        oldWidget.createController != widget.createController) {
      _stopController();
      _startController();
    }
    if (frameKeyChanged) _ReadyPostFrames.instance.readinessChanged();
  }

  bool _isCurrent(VideoPlayerController controller, int generation) =>
      mounted &&
      widget.isActive &&
      _foreground &&
      generation == _generation &&
      identical(controller, _controller);

  void _startController() {
    if (!widget.isActive || !_foreground || widget.videoUrl == null) return;
    try {
      // This uses the player's network stream without saving a local copy.
      // A cover skips the player entirely; the fallback never calls play().
      final controller = widget.createController?.call(widget.videoUrl!) ??
          VideoPlayerController.networkUrl(
            widget.videoUrl!,
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
      _controller = controller;
      controller.addListener(_onControllerChanged);
      unawaited(_initialize(controller, ++_generation));
    } catch (_) {
      _stopController();
    }
  }

  Future<void> _prepareFrame(
      VideoPlayerController controller, int generation) async {
    await controller.initialize();
    if (!_isCurrent(controller, generation)) return;
    await controller.setVolume(0);
    if (!_isCurrent(controller, generation)) return;
    await controller.pause();
    if (!_isCurrent(controller, generation)) return;
    final durationMs = controller.value.duration.inMilliseconds;
    // Without a chosen cover time, frame 0 is often black or a fade-in, so
    // take one a little way in: 1 s, or half of a shorter clip.
    final frameTimeMs = (widget.frameTimeMs ?? math.min(1000, durationMs ~/ 2))
        .clamp(0, durationMs > 0 ? durationMs - 1 : 0)
        .toInt();
    await controller.seekTo(Duration(milliseconds: frameTimeMs));
  }

  Future<void> _initialize(
      VideoPlayerController controller, int generation) async {
    try {
      await _prepareFrame(controller, generation)
          .timeout(const Duration(seconds: 8));
      if (_isCurrent(controller, generation)) {
        setState(() => _isReady = true);
        _ReadyPostFrames.instance.readinessChanged();
      }
    } catch (_) {
      if (_isCurrent(controller, generation)) {
        _stopController();
        if (mounted) setState(() {});
      }
    }
  }

  void _onControllerChanged() {
    if (_controller?.value.hasError == true) {
      _stopController();
      if (mounted) setState(() {});
    }
  }

  void _stopController() {
    _generation += 1;
    final previous = _controller;
    final wasReady = _isReady && previous != null;
    // Readiness is cleared before the player is disposed, so no tile can
    // borrow a player that is being disposed.
    _controller = null;
    _isReady = false;
    if (wasReady) _ReadyPostFrames.instance.readinessChanged();
    if (previous != null) {
      previous.removeListener(_onControllerChanged);
      unawaited(_disposeController(previous));
    }
  }

  Future<void> _disposeController(VideoPlayerController controller) async {
    try {
      await controller.dispose();
    } catch (_) {
      // A failed native player must not affect the rest of the screen.
    }
  }

  @override
  void dispose() {
    _sharedClipSlot?.detachVideo(_shownController);
    WidgetsBinding.instance.removeObserver(this);
    _ReadyPostFrames.instance
      ..removeListener(_onReadyFramesChanged)
      ..unregister(_frameKey, this);
    _stopController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A tile without its own frame yet draws a ready frame of the same post
    // from another tile, exactly as it would draw its own.
    final controller = _readyController() ?? _borrowedController();
    if (controller == null) return widget.placeholder();
    final size = controller.value.size;
    return SizedBox.expand(
      key: ValueKey('${widget.keyPrefix}-video-${widget.postId}'),
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}

/// The quiet tile shown until a frame is ready, on the theme's deep surface
/// so it is not a light tile in dark mode.
class PostVideoThumbnailPlaceholder extends StatelessWidget {
  const PostVideoThumbnailPlaceholder({super.key, this.showIcon = true});

  final bool showIcon;

  @override
  Widget build(BuildContext context) => Container(
        color: AppTheme.glassDeep,
        child: showIcon
            ? Icon(
                Icons.play_arrow_rounded,
                color: AppTheme.textMuted,
                size: 21,
              )
            : null,
      );
}
