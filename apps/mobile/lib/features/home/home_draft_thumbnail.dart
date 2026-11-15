import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import '../shared/post_thumbnail_store.dart';

typedef HomeDraftThumbnailControllerFactory = VideoPlayerController Function(
  File videoFile,
);

/// Displays the owner's saved cover or a paused local video frame. This does
/// not autoplay, fetch a network URL, or write an image back into the draft.
///
/// With an enabled [PostThumbnailStore] and no cover, it shows a small still
/// of the clip kept on the phone instead (made once, 1 s into the clip), so
/// the draft no longer opens a video player every time it is shown. The
/// paused frame stays as the fallback.
class HomeDraftThumbnail extends StatefulWidget {
  const HomeDraftThumbnail({
    super.key,
    required this.videoPath,
    this.coverPath,
    this.isActive = true,
    this.createController,
    this.thumbnailStore,
  });

  final String videoPath;
  final String? coverPath;
  final bool isActive;
  final HomeDraftThumbnailControllerFactory? createController;

  /// Defaults to [PostThumbnailStore.instance].
  final PostThumbnailStore? thumbnailStore;

  @override
  State<HomeDraftThumbnail> createState() => _HomeDraftThumbnailState();
}

class _HomeDraftThumbnailState extends State<HomeDraftThumbnail>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  int _generation = 0;
  bool _ready = false;
  bool _coverFailed = false;
  bool _foreground = true;

  // The clip's still kept on the phone, while there is no cover.
  Uint8List? _still;
  // No still can be had: show the paused frame instead.
  bool _stillFailed = false;
  int _stillGeneration = 0;

  // The still's name for each clip seen this session, so a draft that comes
  // back draws its still in its first frame.
  static final _stillKeysByPath = <String, String>{};

  bool get _hasCover =>
      !_coverFailed && (widget.coverPath?.isNotEmpty ?? false);

  PostThumbnailStore get _store =>
      widget.thumbnailStore ?? PostThumbnailStore.instance;

  bool get _wantsStill =>
      !_hasCover &&
      !_stillFailed &&
      widget.videoPath.isNotEmpty &&
      _store.isEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _startPicture();
  }

  @override
  void didUpdateWidget(covariant HomeDraftThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPath != widget.videoPath ||
        oldWidget.coverPath != widget.coverPath ||
        oldWidget.createController != widget.createController ||
        !identical(oldWidget.thumbnailStore, widget.thumbnailStore)) {
      _stopController();
      _coverFailed = false;
      _still = null;
      _stillFailed = false;
      _stillGeneration++;
      _startPicture();
    } else if (oldWidget.isActive != widget.isActive) {
      if (_wantsStill) {
        // A draft that waited while hidden makes its still now.
        if (_still == null && widget.isActive) _resolveStill();
      } else {
        _stopController();
        _startController();
      }
    }
  }

  void _startPicture() {
    if (_wantsStill) {
      _resolveStill();
    } else {
      _startController();
    }
  }

  void _resolveStill() {
    final generation = ++_stillGeneration;
    final known = _stillKeysByPath[widget.videoPath];
    if (known != null) _still ??= _store.peek(known);
    unawaited(_loadStill(generation));
  }

  Future<void> _loadStill(int generation) async {
    final store = _store;
    final path = widget.videoPath;
    final file = File(path);
    String? key;
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.notFound) {
        key = PostThumbnailKeys.forLocalVideo(
          path: path,
          length: stat.size,
          modifiedMs: stat.modified.millisecondsSinceEpoch,
        );
      }
    } catch (_) {
      key = null;
    }
    if (!mounted || generation != _stillGeneration) return;
    if (key == null) {
      _fallBackToFrame();
      return;
    }
    _stillKeysByPath[path] = key;
    var bytes = await store.read(key);
    if (bytes == null && widget.isActive) {
      bytes = await store.obtain(key, () => store.maker.fromLocalVideo(file));
    }
    if (!mounted || generation != _stillGeneration) return;
    if (bytes != null) {
      if (!identical(bytes, _still)) setState(() => _still = bytes);
      return;
    }
    // A hidden draft tries again once it is shown.
    if (!widget.isActive) return;
    _fallBackToFrame();
  }

  void _fallBackToFrame() {
    _stillGeneration++;
    _stillFailed = true;
    _still = null;
    _startController();
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextForeground = state == AppLifecycleState.resumed;
    if (_foreground == nextForeground) return;
    _foreground = nextForeground;
    _stopController();
    if (_foreground) _startController();
    if (mounted) setState(() {});
  }

  bool _isCurrent(VideoPlayerController controller, int generation) =>
      mounted &&
      widget.isActive &&
      _foreground &&
      generation == _generation &&
      identical(controller, _controller);

  void _startController() {
    if (_hasCover ||
        _wantsStill ||
        !widget.isActive ||
        !_foreground ||
        widget.videoPath.isEmpty) {
      return;
    }
    try {
      final file = File(widget.videoPath);
      final controller = widget.createController?.call(file) ??
          VideoPlayerController.file(file,
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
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
    await controller.seekTo(Duration.zero);
  }

  Future<void> _initialize(
      VideoPlayerController controller, int generation) async {
    try {
      await _prepareFrame(controller, generation)
          .timeout(const Duration(seconds: 5));
      if (_isCurrent(controller, generation)) setState(() => _ready = true);
    } catch (_) {
      if (_isCurrent(controller, generation)) {
        _stopController();
        setState(() {});
      }
    }
  }

  void _onControllerChanged() {
    if (_controller?.value.hasError != true) return;
    _stopController();
    if (mounted) setState(() {});
  }

  void _stopController() {
    _generation++;
    final previous = _controller;
    _controller = null;
    _ready = false;
    if (previous != null) {
      previous.removeListener(_onControllerChanged);
      unawaited(_disposeController(previous));
    }
  }

  Future<void> _disposeController(VideoPlayerController controller) async {
    try {
      await controller.dispose();
    } catch (_) {
      // A failed native decoder must not interrupt the rest of the Home page.
    }
  }

  Widget _placeholder() => ColoredBox(
        key: const ValueKey('home-draft-thumbnail-placeholder'),
        color: AppTheme.glassDeep,
        child: Center(
          child: Icon(Icons.video_file_outlined,
              size: 38, color: AppTheme.accentCyanInk),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_hasCover) {
      final generation = _generation;
      return Image.file(
        File(widget.coverPath!),
        key: const ValueKey('home-draft-cover'),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (context, error, stack) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || generation != _generation || _coverFailed) return;
            setState(() => _coverFailed = true);
            _startPicture();
          });
          return _placeholder();
        },
      );
    }
    final still = _still;
    if (still != null) {
      return Image.memory(
        still,
        key: const ValueKey('home-draft-still'),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        errorBuilder: (context, error, stack) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && identical(_still, still)) _fallBackToFrame();
          });
          return _placeholder();
        },
      );
    }
    final controller = _controller;
    final size = controller?.value.size ?? Size.zero;
    if (!_ready ||
        controller == null ||
        !controller.value.isInitialized ||
        size.width <= 0 ||
        size.height <= 0) {
      return _placeholder();
    }
    return SizedBox.expand(
      key: const ValueKey('home-draft-video-frame'),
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

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopController();
    super.dispose();
  }
}
