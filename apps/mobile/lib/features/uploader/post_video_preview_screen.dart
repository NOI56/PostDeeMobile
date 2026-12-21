import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/auth/auth_session.dart';
import '../../core/monitoring/postdee_handled_problems.dart';
import '../shared/postdee_press_feedback.dart';
import 'picture_content_box.dart';
import 'picture_content_cover.dart';
import 'post_video_immersive_frame.dart';
import 'post_video_preview_light_copy.dart';
import 'post_video_preview_problem.dart';
import 'post_video_seek_bar.dart';
import 'post_video_stall_watch.dart';
import 'preview_video_decoder.dart';
import 'publish_post_preview.dart';
import 'video_hdr_probe.dart';
import 'video_preview_localizations.dart';

/// What the preview asks its caller to do after it closes.
enum PostVideoPreviewAction {
  /// The scissors in the top-right corner: open the clip editor.
  editClip,
}

/// Plays a local clip or a temporary owned-post URL without uploading media.
///
/// Every entry point (the composer's "watch clip", the review preview, a clip
/// set part and a sent post) shows the same full-screen review look. The
/// route pops [PostVideoPreviewAction.editClip] when the scissors are tapped,
/// else nothing.
class PostVideoPreviewScreen extends StatefulWidget {
  const PostVideoPreviewScreen({
    super.key,
    required this.videoFile,
    required this.videoName,
    this.controllerFactory,
    this.postPreview,
    this.ownerSession,
    this.probeHdr,
    this.offerClipEdit = false,
    this.fillsScreen = false,
    this.pictureAspectRatio,
    this.fillContent,
    this.videoEngineFree,
    this.makeLightCopy,
  })  : assert(videoFile != null),
        videoUrl = null,
        networkControllerFactory = null;

  /// The caller obtains this temporary URL through an authenticated owned-post
  /// read. Network playback is revoked when that sign-in lifetime ends.
  const PostVideoPreviewScreen.network({
    super.key,
    required this.videoUrl,
    required this.videoName,
    this.networkControllerFactory,
    this.postPreview,
  })  : assert(videoUrl != null),
        videoFile = null,
        controllerFactory = null,
        ownerSession = null,
        probeHdr = null,
        offerClipEdit = false,
        fillsScreen = false,
        pictureAspectRatio = null,
        fillContent = null,
        videoEngineFree = null,
        makeLightCopy = null;

  final File? videoFile;
  final Uri? videoUrl;
  final String videoName;
  final PublishPostPreviewData? postPreview;
  // Capture at the caller before navigation so a delayed route cannot bind
  // an old account's caption and clip to a new sign-in lifetime.
  final AuthSessionBinding? ownerSession;
  final VideoPlayerController Function(File)? controllerFactory;
  final VideoPlayerController Function(Uri)? networkControllerFactory;

  /// Decides whether a local clip is HDR (defaults to [probeVideoIsHdr]).
  /// Not used when [controllerFactory] supplies the player.
  final VideoHdrProbe? probeHdr;

  /// Shows the scissors in the top-right corner (owner request 2026-12-02),
  /// so a clip of any length can be edited from the composer's preview.
  final bool offerClipEdit;

  /// The seller chose to fill the screen with this landscape clip: it plays
  /// in a 9:16 frame filled by its middle, as it will be posted.
  final bool fillsScreen;

  /// With [fillsScreen], the picture between black bars baked into the
  /// clip's frame ([widePictureInBars]): the middle of that picture fills
  /// the frame instead of the whole frame's.
  final PictureContentBox? fillContent;

  /// The clip's upright width / height in square pixels, when the caller
  /// already knows it. The player reports a clip with non-square pixels in
  /// its stored shape (a 400:81 clip stored 1080 x 2400), which would show
  /// a landscape clip squeezed upright; this shape shows it as it is posted
  /// from the first frame.
  final double? pictureAspectRatio;

  /// Completes once other video work the caller had running (the
  /// composer's files made ahead of a send) has stopped. A local clip opens
  /// after it, or after a few seconds at most: an older Samsung could not
  /// open the clip while a render held the phone's video engine (owner
  /// report 2026-12-18).
  final Future<void>? videoEngineFree;

  /// Makes a small copy to show when this phone cannot play a local clip
  /// (defaults to [PreviewLightCopies.make] on Android, unless
  /// [controllerFactory] supplies the player).
  final PreviewLightCopyMaker? makeLightCopy;

  @override
  State<PostVideoPreviewScreen> createState() => _PostVideoPreviewScreenState();
}

class _PostVideoPreviewScreenState extends State<PostVideoPreviewScreen>
    with WidgetsBindingObserver {
  static const _initializationTimeout = Duration(seconds: 15);
  static const _commandTimeout = Duration(seconds: 5);
  static const _hdrProbeTimeout = Duration(seconds: 3);
  static const _videoEngineWait = Duration(seconds: 8);
  static const _secondTryDelay = Duration(milliseconds: 800);

  /// Keeps the failure text clear of the post mock-up's side icons (44 wide,
  /// 12 from the edge).
  static const _failureSideInset = 68.0;
  final _releasedControllers = Set<VideoPlayerController>.identity();
  VideoPlayerController? _controller;
  Completer<void>? _initializationGate;
  Timer? _initializationTimer;
  int _initializationVersion = 0;
  int _playbackVersion = 0;
  bool _loading = true;
  bool _foreground = true;
  bool _commandPending = false;
  String? _errorMessage;
  String? _playbackMessage;
  late final _stallWatch = PostVideoStallWatch(onStalled: _onStalled);
  bool _seeking = false;
  bool _resumeAfterSeek = false;
  bool _dragSeekInFlight = false;
  Duration? _queuedDragSeek;
  AuthSessionBinding? _ownerBinding;
  bool _accessRevoked = false;
  final _sessions = PostDeeAuthSessionStore.instance;

  // A local clip that does not open is tried once more by itself, since a
  // phone's video engine may still be busy or briefly refuse a player.
  bool _secondTryUsed = false;
  Timer? _secondTryTimer;

  /// Set when a platform view could not open the clip: later tries use the
  /// texture view (an HDR clip then looks pale but plays).
  bool _textureOnly = false;

  /// The small copy shown instead of a clip this phone cannot play, the
  /// share of it made so far (null while none is being made), and what stops
  /// the work. One copy is tried per clip.
  File? _lightCopy;
  bool _lightCopyTried = false;
  int? _lightCopyPercent;
  Completer<void>? _lightCopyCancel;

  /// The failure the copy stands in for, reported once it is known whether
  /// the copy could be shown.
  PostDeeHandledProblem Function({required bool shownAsCopy})? _copiedProblem;

  // What an error report says about the latest try.
  bool _videoEngineWaited = false;
  PreviewVideoEngine _videoEngine = PreviewVideoEngine.none;
  int _openAttempts = 0;
  VideoViewType? _lastViewType;
  bool? _lastHdr;
  bool _problemReported = false;

  bool get _requiresOwnerBinding =>
      widget.videoUrl != null ||
      widget.postPreview != null ||
      widget.ownerSession != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        postVideoStillOnScreen(WidgetsBinding.instance.lifecycleState);
    if (_requiresOwnerBinding) {
      _ownerBinding = widget.ownerSession ?? _sessions.captureSession();
      _sessions.addListener(_onSessionChanged);
      _accessRevoked = !_ownerBinding!.isCurrent ||
          (widget.videoUrl != null &&
              (!_sessions.session.isSignedIn ||
                  _sessions.session.stableUserId == null));
    }
    unawaited(_initialize());
  }

  @override
  void didUpdateWidget(PostVideoPreviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previouslyBound = oldWidget.videoUrl != null ||
        oldWidget.postPreview != null ||
        oldWidget.ownerSession != null;
    if (previouslyBound && !_requiresOwnerBinding) {
      _sessions.removeListener(_onSessionChanged);
      _ownerBinding = null;
    }
    if (!previouslyBound && _requiresOwnerBinding) {
      _ownerBinding = widget.ownerSession ?? _sessions.captureSession();
      _sessions.addListener(_onSessionChanged);
    }
    if (_requiresOwnerBinding &&
        (_ownerBinding?.isCurrent == false ||
            widget.ownerSession?.isCurrent == false ||
            (widget.videoUrl != null &&
                (!_sessions.session.isSignedIn ||
                    _sessions.session.stableUserId == null)))) {
      _revokeAccess();
    }
    if (oldWidget.videoFile?.path != widget.videoFile?.path ||
        oldWidget.videoUrl != widget.videoUrl ||
        oldWidget.controllerFactory != widget.controllerFactory ||
        oldWidget.networkControllerFactory != widget.networkControllerFactory) {
      // Another clip gets its own second try and view check.
      _secondTryUsed = false;
      _textureOnly = false;
      _restartInitialization();
    }
  }

  void _onSessionChanged() {
    if (_ownerBinding?.isCurrent != false || _accessRevoked || !mounted) return;
    _revokeAccess();
  }

  void _revokeAccess() {
    if (_accessRevoked || !mounted) return;
    _accessRevoked = true;
    _initializationVersion++;
    _cancelInitialization();
    _cancelSecondTry();
    _cancelLightCopy();
    final controller = _controller;
    _controller = null;
    if (controller != null) _releaseController(controller);
    setState(() {
      _loading = false;
      _seeking = false;
      _errorMessage = 'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดคลิปอีกครั้ง';
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = postVideoStillOnScreen(state);
    if (!_foreground) _pauseCurrent();
    if (mounted) setState(() {});
  }

  bool _isCurrent(VideoPlayerController controller, int version) =>
      mounted &&
      version == _initializationVersion &&
      identical(_controller, controller);

  Future<void> _initialize() async {
    final version = ++_initializationVersion;
    VideoPlayerController? controller;
    try {
      if (_accessRevoked || _ownerBinding?.isCurrent == false) {
        throw StateError('Preview access ended');
      }
      final videoUrl = widget.videoUrl;
      if (videoUrl != null) {
        if (!const {'http', 'https'}.contains(videoUrl.scheme) ||
            videoUrl.host.isEmpty ||
            videoUrl.userInfo.isNotEmpty) {
          throw StateError('Preview URL is unavailable');
        }
        controller = widget.networkControllerFactory?.call(videoUrl) ??
            VideoPlayerController.networkUrl(videoUrl,
                videoPlayerOptions:
                    VideoPlayerOptions(allowBackgroundPlayback: true));
      } else {
        final videoFile = _lightCopy ?? widget.videoFile;
        if (videoFile == null) {
          throw StateError('Preview source is unavailable');
        }
        await _waitForVideoEngine();
        if (!mounted || version != _initializationVersion) return;
        if (_accessRevoked || _ownerBinding?.isCurrent == false) {
          throw StateError('Preview access ended');
        }
        final controllerFactory = widget.controllerFactory;
        if (controllerFactory != null) {
          _lastViewType = null;
          controller = controllerFactory(videoFile);
        } else {
          final viewType = await _localViewType(videoFile);
          _lastViewType = viewType;
          // The screen may have closed, restarted or lost its owner while
          // the clip was being checked: never create a player for it then.
          if (!mounted || version != _initializationVersion) return;
          if (_accessRevoked || _ownerBinding?.isCurrent == false) {
            throw StateError('Preview access ended');
          }
          controller = VideoPlayerController.file(
            videoFile,
            viewType: viewType,
            // This screen owns lifecycle pausing, so returning to the app
            // cannot trigger the plugin's automatic playback resume.
            videoPlayerOptions: VideoPlayerOptions(
              allowBackgroundPlayback: true,
            ),
          );
        }
      }
      _controller = controller;
      _openAttempts++;
      final initializationGate = Completer<void>();
      _initializationGate = initializationGate;
      final initializationTimer = Timer(_initializationTimeout, () {
        if (!initializationGate.isCompleted) {
          initializationGate
              .completeError(TimeoutException('Video open timed out'));
        }
      });
      _initializationTimer = initializationTimer;
      unawaited(controller.initialize().then((_) {
        if (!initializationGate.isCompleted) initializationGate.complete();
      }, onError: (Object error, StackTrace stack) {
        if (!initializationGate.isCompleted) {
          initializationGate.completeError(error, stack);
        }
      }));
      try {
        await initializationGate.future;
      } finally {
        initializationTimer.cancel();
        if (identical(_initializationGate, initializationGate)) {
          _initializationGate = null;
          _initializationTimer = null;
        }
      }
      if (!_isCurrent(controller, version)) {
        _releaseController(controller);
        return;
      }
      if (controller.value.hasError || !controller.value.isInitialized) {
        throw StateError('The local clip could not be initialized');
      }
      if (await _showSmoothCopyInstead(controller, version)) return;
      if (!_isCurrent(controller, version)) {
        _releaseController(controller);
        return;
      }
      controller.addListener(_onVideoChanged);
      setState(() => _loading = false);
      // A copy made only for smoothness stands in for no failure.
      if (_lightCopy != null && _copiedProblem != null) {
        _reportProblem(PreviewProblemStage.open, null, shownAsCopy: true);
      }
    } catch (error) {
      if (version == _initializationVersion) _cancelInitialization();
      if (controller != null && !_isCurrent(controller, version)) {
        _releaseController(controller);
        return;
      }
      if (mounted && version == _initializationVersion) {
        _controller = null;
        if (controller != null) _releaseController(controller);
        if (_reopenAfterSmoothCopyFailure() ||
            _showLightCopyInstead(version, PreviewProblemStage.open, error) ||
            _tryAgainBySelf(version)) {
          return;
        }
        _reportProblem(PreviewProblemStage.open, error);
        setState(() {
          _loading = false;
          _errorMessage = 'ยังเปิดคลิปไม่ได้';
        });
      }
      if (controller != null) _releaseController(controller);
    }
  }

  /// Waits, once per screen, for the caller's other video work to stop.
  Future<void> _waitForVideoEngine() async {
    final videoEngineFree = widget.videoEngineFree;
    if (videoEngineFree == null || _videoEngineWaited) return;
    var stopped = true;
    try {
      await videoEngineFree.timeout(_videoEngineWait, onTimeout: () {
        stopped = false;
      });
    } catch (_) {
      // The other work failed while stopping; the engine is free either way.
    }
    // Set only now: a restart during the wait waits as well.
    _videoEngineWaited = true;
    _videoEngine =
        stopped ? PreviewVideoEngine.free : PreviewVideoEngine.busy;
  }

  /// Schedules the one try a local clip gets by itself after its first
  /// failure, keeping the loading state meanwhile. False when the failure
  /// should show: an online preview, a second failure or a pressed retry
  /// after it, or a preview whose owner changed.
  bool _tryAgainBySelf(int version) {
    if (_secondTryUsed ||
        widget.videoFile == null ||
        _accessRevoked ||
        _ownerBinding?.isCurrent == false) {
      return false;
    }
    _secondTryUsed = true;
    if (_lastViewType == VideoViewType.platformView) _textureOnly = true;
    _cancelSecondTry();
    _secondTryTimer = Timer(_secondTryDelay, () {
      _secondTryTimer = null;
      if (!mounted || version != _initializationVersion || _accessRevoked) {
        return;
      }
      unawaited(_initialize());
    });
    return true;
  }

  void _cancelSecondTry() {
    _secondTryTimer?.cancel();
    _secondTryTimer = null;
  }

  PreviewLightCopyMaker? get _lightCopyMaker =>
      widget.makeLightCopy ??
      (widget.controllerFactory == null && !kIsWeb && Platform.isAndroid
          ? PreviewLightCopies.instance.make
          : null);

  /// Reports a local clip that Android's software decoder plays because the
  /// phone's chip would not. True when it would stutter and a small copy is
  /// being made to show instead.
  Future<bool> _showSmoothCopyInstead(
      VideoPlayerController controller, int version) async {
    final readDecoder = previewVideoDecoderReader;
    if (readDecoder == null || widget.videoFile == null || _lightCopyTried) {
      return false;
    }
    final decoder = await readDecoder(controller);
    if (decoder == null ||
        !decoder.standsInForChip ||
        !_isCurrent(controller, version)) {
      return false;
    }
    final clip = controller.value;
    final copied = previewWouldStutter(decoder, clip) &&
        _showLightCopyInstead(version, PreviewProblemStage.open, null,
            clipPlays: true);
    if (copied) {
      _controller = null;
      _releaseController(controller);
    }
    unawaited(PostDeeHandledProblems.report(
        previewSoftwareDecoderProblem(decoder, clip, copied: copied)));
    return copied;
  }

  /// Makes a small copy of a local clip this phone cannot play and opens
  /// that. Right away when the phone says the clip is beyond it (4K or
  /// 10-bit on an older phone), after the second try otherwise. False when
  /// the failure should take its usual path. With [clipPlays] the clip did
  /// open, only not smoothly: it is shown as it is when no copy can be made.
  bool _showLightCopyInstead(
      int version, PreviewProblemStage stage, Object? error,
      {bool clipPlays = false}) {
    final source = widget.videoFile;
    final makeLightCopy = _lightCopyMaker;
    // A clip that failed to open in a platform view may still open in a
    // texture, which is far quicker than a copy.
    final textureUntried = stage == PreviewProblemStage.open &&
        _lastViewType == VideoViewType.platformView;
    if (source == null ||
        makeLightCopy == null ||
        _lightCopyTried ||
        error is FileSystemException ||
        _accessRevoked ||
        _ownerBinding?.isCurrent == false ||
        !(clipPlays ||
            _secondTryUsed ||
            (previewPlayerRefusesClip(error) && !textureUntried))) {
      return false;
    }
    _lightCopyTried = true;
    if (!clipPlays) {
      _secondTryUsed = true;
      _copiedProblem = _problemFor(stage, error);
    }
    _cancelSecondTry();
    final cancel = _lightCopyCancel = Completer<void>();
    setState(() {
      _loading = true;
      _errorMessage = null;
      _lightCopyPercent = 0;
    });
    unawaited(() async {
      final copy = await makeLightCopy(
        source,
        onProgress: (share) {
          final percent = (share * 100).floor().clamp(0, 99);
          if (!mounted ||
              !identical(_lightCopyCancel, cancel) ||
              percent == _lightCopyPercent) {
            return;
          }
          setState(() => _lightCopyPercent = percent);
        },
        cancelled: cancel.future,
      );
      if (!mounted ||
          !identical(_lightCopyCancel, cancel) ||
          version != _initializationVersion) {
        return;
      }
      _lightCopyCancel = null;
      if (copy == null && clipPlays) {
        setState(() => _lightCopyPercent = null);
        await _initialize();
        return;
      }
      if (copy == null) _reportProblem(stage, error);
      setState(() {
        _lightCopyPercent = null;
        if (copy == null) {
          _loading = false;
          _errorMessage = 'ยังเปิดคลิปไม่ได้';
        }
      });
      if (copy == null) return;
      _lightCopy = copy;
      await _initialize();
    }());
    return true;
  }

  /// Only a copy made for smoothness has a playable original. Keep
  /// _lightCopyTried set so reopening it cannot request another copy.
  bool _reopenAfterSmoothCopyFailure() {
    if (_lightCopy == null || _copiedProblem != null) return false;
    _lightCopy = null;
    _stopStallWatch();
    setState(() {
      _loading = true;
      _commandPending = false;
      _seeking = false;
      _playbackMessage = null;
    });
    unawaited(_initialize());
    return true;
  }

  /// A copy is being made only so a clip that plays shows smoothly; the
  /// seller may watch the clip itself instead.
  bool get _copyingForSmoothness =>
      _lightCopyPercent != null && _copiedProblem == null;

  /// Opens the clip itself, stutter and all, instead of waiting for its
  /// smooth copy. _lightCopyTried stays set, so no copy is made again.
  void _watchOriginalNow() {
    if (!mounted || !_copyingForSmoothness) return;
    _cancelLightCopy();
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    unawaited(_initialize());
  }

  void _cancelLightCopy() {
    final cancel = _lightCopyCancel;
    _lightCopyCancel = null;
    _lightCopyPercent = null;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
  }

  /// Tells the error reports, once per screen, that a local clip could not
  /// be shown on this phone.
  void _reportProblem(PreviewProblemStage stage, Object? error,
      {bool shownAsCopy = false}) {
    // A changed account is not the phone's problem.
    if (widget.videoFile == null ||
        _problemReported ||
        _accessRevoked ||
        _ownerBinding?.isCurrent == false) {
      return;
    }
    _problemReported = true;
    final problem = _copiedProblem ?? _problemFor(stage, error);
    unawaited(
        PostDeeHandledProblems.report(problem(shownAsCopy: shownAsCopy)));
  }

  /// What the latest try failed with, kept as it is now.
  PostDeeHandledProblem Function({required bool shownAsCopy}) _problemFor(
      PreviewProblemStage stage, Object? error) {
    final attempts = _openAttempts;
    final view = _lastViewType;
    final hdr = _lastHdr;
    final videoEngine = _videoEngine;
    return ({required shownAsCopy}) => previewOpenProblem(
          stage: stage,
          attempts: attempts,
          error: error,
          view: view,
          hdr: hdr,
          videoEngine: videoEngine,
          shownAsCopy: shownAsCopy,
        );
  }

  /// The view a local clip plays in.
  ///
  /// A Flutter texture has no HDR-to-SDR conversion, so an HDR (PQ or HLG)
  /// clip drawn through one looks pale and washed out. A platform view is
  /// an Android SurfaceView, where Android shows HDR itself. video_player
  /// does not recommend platform views for general use on Android
  /// (flutter/flutter#164899), so only HDR clips use one, and only here: a
  /// full-screen preview that never scrolls. Everything else, iOS and
  /// network playback keep the texture view; a failed or slow check counts
  /// as SDR.
  Future<VideoViewType> _localViewType(File videoFile) async {
    // The SDR copy uses a texture without changing the original's HDR view.
    if (defaultTargetPlatform != TargetPlatform.android ||
        _textureOnly ||
        _lightCopy != null) {
      return VideoViewType.textureView;
    }
    try {
      final isHdr = await (widget.probeHdr ?? probeVideoIsHdr)(videoFile)
          .timeout(_hdrProbeTimeout);
      _lastHdr = isHdr;
      return isHdr ? VideoViewType.platformView : VideoViewType.textureView;
    } catch (_) {
      return VideoViewType.textureView;
    }
  }

  void _onVideoChanged() {
    final controller = _controller;
    if (!mounted || controller == null || _loading) return;
    if (controller.value.hasError) {
      final error = controller.value.errorDescription;
      final version = ++_initializationVersion;
      _controller = null;
      _releaseController(controller);
      if (_reopenAfterSmoothCopyFailure()) return;
      if (_showLightCopyInstead(version, PreviewProblemStage.playing, error)) {
        _commandPending = false;
        _seeking = false;
        return;
      }
      _reportProblem(PreviewProblemStage.playing, error);
      setState(() {
        _commandPending = false;
        _seeking = false;
        _errorMessage = 'ยังเปิดคลิปไม่ได้';
      });
      return;
    }
    setState(() {});
  }

  void _restartInitialization() {
    if (_accessRevoked || _ownerBinding?.isCurrent == false) return;
    _initializationVersion++;
    _cancelInitialization();
    _cancelSecondTry();
    _cancelLightCopy();
    // Starts over with the clip itself. A copy already made is used again.
    _lightCopy = null;
    _lightCopyTried = false;
    _copiedProblem = null;
    final previous = _controller;
    _controller = null;
    if (previous != null) _releaseController(previous);
    setState(() {
      _loading = true;
      _errorMessage = null;
      _playbackMessage = null;
      _commandPending = false;
      _seeking = false;
    });
    unawaited(_initialize());
  }

  void _cancelInitialization() {
    _initializationTimer?.cancel();
    _initializationTimer = null;
    final gate = _initializationGate;
    _initializationGate = null;
    if (gate != null && !gate.isCompleted) gate.complete();
  }

  Future<void> _pauseSafely(VideoPlayerController controller) async {
    try {
      if (controller.value.isInitialized) {
        await controller.pause().timeout(_commandTimeout);
      }
    } catch (_) {
      // Exiting or backgrounding must still release an unresponsive player.
    }
  }

  void _pauseCurrent() {
    // A pending play continuation stays cancelled even if the app resumes
    // before its native seek request completes.
    _playbackVersion++;
    _stopStallWatch();
    _resumeAfterSeek = false;
    final controller = _controller;
    if (controller != null) unawaited(_pauseSafely(controller));
  }

  void _releaseController(VideoPlayerController controller) {
    if (!_releasedControllers.add(controller)) return;
    controller.removeListener(_onVideoChanged);
    unawaited(() async {
      await _pauseSafely(controller);
      try {
        await controller.dispose();
      } catch (_) {
        // Native resources may already be gone after a decoder failure.
      }
    }());
  }

  Future<void> _runCommand(
    Future<void> Function(
            VideoPlayerController controller, bool Function() isActive)
        command,
  ) async {
    final controller = _controller;
    final version = _initializationVersion;
    final playbackVersion = _playbackVersion;
    if (controller == null || _loading || _commandPending || !_foreground) {
      return;
    }
    setState(() {
      _commandPending = true;
      _playbackMessage = null;
    });
    var active = true;
    bool isActive() =>
        active &&
        playbackVersion == _playbackVersion &&
        _foreground &&
        _isCurrent(controller, version);
    try {
      await command(controller, isActive).timeout(_commandTimeout);
      if (!isActive()) {
        await _pauseSafely(controller);
      }
    } catch (_) {
      // Future.timeout does not cancel the native command. Invalidate its
      // continuation before pausing so a late result cannot start playback.
      active = false;
      if (_isCurrent(controller, version)) {
        await _pauseSafely(controller);
      }
      if (_isCurrent(controller, version)) {
        setState(() {
          _playbackMessage = 'ยังเล่นคลิปไม่ได้ ลองอีกครั้ง';
        });
      }
    } finally {
      active = false;
      if (_isCurrent(controller, version)) {
        setState(() => _commandPending = false);
      }
    }
  }

  void _togglePlayback() {
    unawaited(_runCommand((controller, isActive) async {
      if (controller.value.isPlaying) {
        _stopStallWatch();
        await controller.pause();
      } else {
        if (controller.value.position >= controller.value.duration) {
          await controller.seekTo(Duration.zero);
        }
        if (isActive()) {
          await _playWatched(controller, isActive);
        }
      }
    }));
  }

  Future<void> _playWatched(
      VideoPlayerController controller, bool Function() isActive) async {
    await controller.play();
    if (isActive()) _watchForStall(controller);
  }

  /// A clip the player says is playing but that never moves is paused with
  /// an explanation instead of looking frozen ([PostVideoStallWatch]).
  void _watchForStall(VideoPlayerController controller) {
    final version = _initializationVersion;
    _stallWatch.watch(controller,
        active: () => _isCurrent(controller, version),
        holding: () => _seeking);
  }

  void _onStalled() {
    if (!mounted) return;
    _pauseCurrent();
    setState(() => _playbackMessage = postVideoStalledThai);
  }

  void _stopStallWatch() => _stallWatch.stop();

  bool get _canSeek =>
      !_loading &&
      _controller != null &&
      _errorMessage == null &&
      _foreground &&
      !_accessRevoked;

  /// A drag or tap on the seek bar holds the clip still while it moves.
  void _startSeek() {
    final controller = _controller;
    if (controller == null || !_canSeek) return;
    final resume = controller.value.isPlaying;
    _pauseCurrent();
    _resumeAfterSeek = resume;
    setState(() {
      _seeking = true;
      _playbackMessage = null;
    });
  }

  /// One seek at a time while dragging; later moves wait and only the
  /// newest one runs, so a slow phone is not flooded with seeks.
  void _seekTo(Duration position) {
    final controller = _controller;
    if (controller == null || !_seeking || !_canSeek) return;
    _queuedDragSeek = position;
    if (_dragSeekInFlight) return;
    _dragSeekInFlight = true;
    unawaited(() async {
      try {
        while (_queuedDragSeek != null &&
            _seeking &&
            identical(_controller, controller)) {
          final next = _queuedDragSeek!;
          _queuedDragSeek = null;
          await _seekSafely(controller, next);
        }
      } finally {
        _dragSeekInFlight = false;
        _queuedDragSeek = null;
      }
    }());
  }

  void _endSeek(Duration position) {
    final controller = _controller;
    final resume = _resumeAfterSeek;
    final wasSeeking = _seeking;
    _resumeAfterSeek = false;
    setState(() => _seeking = false);
    if (!wasSeeking || controller == null || !_canSeek) return;
    final version = _initializationVersion;
    final playbackVersion = _playbackVersion;
    unawaited(() async {
      await _seekSafely(controller, position);
      // Plays on from the new moment only if it was playing before the
      // drag, nothing paused it since and the clip has not ended there.
      if (!resume ||
          playbackVersion != _playbackVersion ||
          !_isCurrent(controller, version) ||
          controller.value.position >= controller.value.duration) {
        return;
      }
      await _runCommand(_playWatched);
    }());
  }

  Future<void> _seekSafely(
      VideoPlayerController controller, Duration position) async {
    try {
      await controller.seekTo(position).timeout(_commandTimeout);
    } catch (_) {
      // The bar keeps working; the next move or a tap on play retries.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessions.removeListener(_onSessionChanged);
    _stopStallWatch();
    _initializationVersion++;
    _cancelInitialization();
    _cancelSecondTry();
    _cancelLightCopy();
    final controller = _controller;
    _controller = null;
    if (controller != null) _releaseController(controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_accessRevoked) {
      return Scaffold(
          appBar: AppBar(title: const VideoPreviewText('พรีวิว')),
          body: const Center(
              child: Padding(
                  padding: EdgeInsets.all(24),
                  child: VideoPreviewText(
                      'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดคลิปอีกครั้ง',
                      textAlign: TextAlign.center))));
    }
    final controller = _controller;
    final ready = !_loading && controller != null && _errorMessage == null;
    final playing = controller?.value.isPlaying ?? false;
    final playbackMessage = _playbackMessage;
    return PopScope<void>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _pauseCurrent();
      },
      child: PostVideoImmersiveFrame(
        title: localizeVideoPreviewMessage(context, 'พรีวิว'),
        preview: widget.postPreview ?? PostVideoImmersiveFrame.clipOnly,
        video: _buildVideo(controller),
        ready: ready,
        playing: playing,
        enabled: ready && !_commandPending && _foreground,
        playbackLabel: localizeVideoPreviewMessage(
            context, playing ? 'หยุดคลิป' : 'เล่นคลิป'),
        onTogglePlayback: _togglePlayback,
        hasStartedPlayback: controller != null &&
            (playing || controller.value.position > Duration.zero),
        onShowCover: _pauseCurrent,
        message: playbackMessage == null
            ? null
            : localizeVideoPreviewMessage(context, playbackMessage),
        seeking: _seeking,
        // Its callbacks stay set while it shows, so a drag that ends after
        // the app left the screen still clears the seeking state.
        seekBar: controller != null && ready
            ? PostVideoSeekBar(
                position: controller.value.position,
                duration: controller.value.duration,
                label: localizeVideoPreviewMessage(context, 'เลื่อนเวลาคลิป'),
                onSeekStart: _startSeek,
                onSeek: _seekTo,
                onSeekEnd: _endSeek,
              )
            : null,
        trailing: widget.offerClipEdit
            ? IconButton(
                key: const ValueKey('post-video-preview-edit-clip'),
                tooltip: localizeVideoPreviewMessage(context, 'ตัดต่อคลิป'),
                color: Colors.white,
                icon: const Icon(Icons.content_cut_rounded, size: 26),
                // Closing pauses the clip (PopScope above); the caller opens
                // the editor once this route is gone.
                onPressed: () => Navigator.of(context)
                    .pop(PostVideoPreviewAction.editClip),
              )
            : null,
      ),
    );
  }

  Widget _buildVideo(VideoPlayerController? controller) {
    if (_errorMessage != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: _failureSideInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_off_outlined,
                  size: 48, color: Colors.white70),
              const SizedBox(height: 16),
              VideoPreviewText(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              VideoPreviewText(
                widget.videoUrl != null
                    ? 'กลับไปตรวจสถานะเพื่อเปิดตัวอย่างล่าสุด'
                    : 'ลองเปิดอีกครั้ง หรือกลับไปเลือกคลิปอื่น',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (!_accessRevoked)
                PostDeePressFeedback(
                    child: OutlinedButton(
                  key: const ValueKey('post-video-preview-retry'),
                  onPressed: _restartInitialization,
                  // Sits on the black immersive preview: the app's own
                  // outlined button colours would be dark on black.
                  style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70)),
                  child: const VideoPreviewText('ลองอีกครั้ง'),
                )),
            ],
          ),
        ),
      );
    }
    if (_loading || controller == null) {
      final animate = _foreground &&
          TickerMode.valuesOf(context).enabled &&
          !MediaQuery.disableAnimationsOf(context);
      final copyPercent = _lightCopyPercent;
      final smooth = _copyingForSmoothness;
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: _failureSideInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 36,
                height: 36,
                child: animate
                    ? const CircularProgressIndicator()
                    : const Icon(Icons.hourglass_empty, size: 28),
              ),
              const SizedBox(height: 16),
              if (copyPercent == null)
                const VideoPreviewText('กำลังเปิดคลิป…')
              else ...[
                Text('$copyPercent%',
                    key: const ValueKey('post-video-preview-copy-percent')),
                const SizedBox(height: 8),
                VideoPreviewText(
                  // The clip itself plays here, only not smoothly.
                  smooth
                      ? 'คลิปนี้อาจกระตุกบนมือถือเครื่องนี้ กำลังเตรียมตัวอย่างที่เล่นลื่นกว่า'
                      : 'มือถือเครื่องนี้เล่นคลิปนี้โดยตรงไม่ได้ กำลังเตรียมตัวอย่างให้ดู',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const VideoPreviewText(
                  'คลิปที่จะโพสต์ไม่เปลี่ยน',
                  textAlign: TextAlign.center,
                ),
                if (smooth) ...[
                  const SizedBox(height: 16),
                  PostDeePressFeedback(
                      child: OutlinedButton(
                    key: const ValueKey('post-video-preview-watch-original'),
                    onPressed: _watchOriginalNow,
                    // White on the black preview, like the retry button.
                    style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white70)),
                    child: const VideoPreviewText('ดูคลิปเดิมเลย'),
                  )),
                ],
              ],
            ],
          ),
        ),
      );
    }
    final known = widget.pictureAspectRatio;
    final aspectRatio = known != null && known.isFinite && known > 0
        ? known
        : controller.value.aspectRatio;
    final validAspect = aspectRatio.isFinite && aspectRatio > 0;
    final player = VideoPlayer(
      controller,
      key: const ValueKey('post-video-preview-player'),
    );
    if (widget.fillsScreen && validAspect) {
      // The middle of the picture fills a 9:16 frame, as the posted file.
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: AspectRatio(
            key: const ValueKey('post-video-preview-filled'),
            aspectRatio: 9 / 16,
            child: widget.fillContent != null
                ? PictureContentCover(
                    content: widget.fillContent!,
                    frameAspectRatio: aspectRatio,
                    child: player)
                : ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: 1000 * aspectRatio,
                        height: 1000,
                        child: player,
                      ),
                    ),
                  ),
          ),
        ),
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: validAspect ? aspectRatio : 9 / 16,
          child: player,
        ),
      ),
    );
  }
}
