import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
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

  // The frame on screen now, so a shared clip's flight can show the same
  // paused player instead of creating another one.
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

  @override
  void initState() {
    super.initState();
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
      _sharedClipSlot?.detachVideo(_readyController);
      _sharedClipSlot = slot?..attachVideo(_readyController);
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
    if (oldWidget.videoUrl != widget.videoUrl ||
        oldWidget.frameTimeMs != widget.frameTimeMs ||
        oldWidget.isActive != widget.isActive ||
        oldWidget.createController != widget.createController) {
      _stopController();
      _startController();
    }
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
    _controller = null;
    _isReady = false;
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
    _sharedClipSlot?.detachVideo(_readyController);
    WidgetsBinding.instance.removeObserver(this);
    _stopController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final size = controller?.value.size ?? Size.zero;
    if (!_isReady ||
        controller == null ||
        !controller.value.isInitialized ||
        size.width <= 0 ||
        size.height <= 0) {
      return widget.placeholder();
    }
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
