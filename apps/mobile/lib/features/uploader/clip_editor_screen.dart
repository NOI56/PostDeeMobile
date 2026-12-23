import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:video_player/video_player.dart';

import '../../core/auth/auth_session.dart';
import '../../core/platform/postdee_screen_awake.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice_card.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_status_sheet.dart';
import '../shared/postdee_system_bars.dart';
import 'channel_trim.dart';
import 'clip_crop_screen.dart';
import 'clip_edit_export.dart';
import 'clip_edit_playback.dart';
import 'clip_edit_playhead.dart';
import 'clip_edit_project.dart';
import 'clip_edit_seek.dart';
import 'clip_edit_stage.dart';
import 'clip_edit_style.dart';
import 'clip_editor_part.dart';
import 'device_storage_full.dart';
import 'post_video_immersive_frame.dart' show postVideoStillOnScreen;
import 'video_picker_service.dart';
import 'video_trim_localizations.dart';
import 'video_strip_stills.dart';
import 'video_trim_screen.dart' show VideoTrimFrameSource;

export 'clip_editor_part.dart' show ClipEditorPart;

/// The most video files one edit can hold.
const clipEditorMaxSources = 10;

typedef ClipCropLauncher = Future<ClipEditCrop?> Function(
    BuildContext context, ClipCropRequest request);
typedef ClipEditorPlayerFactory = VideoPlayerController Function(File file);
typedef UploaderClipEditorLauncher = Future<ClipEditorResult?> Function(
    BuildContext context, ClipEditorRequest request);

class ClipEditorRequest {
  const ClipEditorRequest({
    required this.video,
    this.durationSeconds,
    this.pickVideo,
    this.readVideoMetadata,
    this.frameSource,
    this.exportClip,
    this.openCrop,
    this.createPlayer,
    this.ownerSession,
    this.poster,
    this.section,
  });

  /// The clip now in the composer.
  final PickedVideoFile video;

  /// [video]'s length when already known; null reads it.
  final double? durationSeconds;

  /// Picks another clip to add at the end; null hides adding.
  final Future<PickedVideoFile?> Function()? pickVideo;
  final VideoMetadataReader? readVideoMetadata;

  /// Stills for the strip; null reads them with FFmpeg.
  final VideoTrimFrameSource? frameSource;
  final ClipEditExporter? exportClip;
  final ClipCropLauncher? openCrop;
  final ClipEditorPlayerFactory? createPlayer;

  /// When this stops being current, the editor closes without a result.
  final AuthSessionBinding? ownerSession;

  /// A still of [video] the composer already has (the picker's thumbnail or
  /// the clip's poster). It fills the preview and the strip until the
  /// player and the editor's own stills are ready, so the editor never
  /// opens blank (Pixel_8, 2026-11-29: 3-5 s of empty preview).
  final ImageProvider? poster;

  /// Set when the editor chooses the part of the clip that channels too
  /// long for the whole clip receive; null for a plain edit.
  final ClipEditorSection? section;
}

/// The editor in place of "เลือกช่วงคลิป" (owner decision 2026-11-30). A
/// plain trim (one piece of the clip, no crop) comes back as
/// [ClipEditorResult.section], which only [channels] receive. A split,
/// delete, crop or added clip makes one new file that replaces the clip on
/// every channel, after the seller agrees to that.
class ClipEditorSection {
  const ClipEditorSection({
    required this.channels,
    required this.initialRange,
    required this.minimumSeconds,
    required this.maximumSeconds,
    this.part,
  });

  /// The channel names shown with the limit, such as "Facebook Reels".
  final List<String> channels;

  /// The part the editor opens with; kept inside the clip.
  final ChannelTrimRange initialRange;

  /// The shortest and longest edit every channel in [channels] takes.
  final double minimumSeconds;
  final double maximumSeconds;

  /// Set when the editor adjusts one part of a split clip.
  final ClipEditorPart? part;
}

/// The clip to use after the editor: [video] is the original when nothing
/// changed ([edited] false), else the new file the editor made.
class ClipEditorResult {
  const ClipEditorResult({
    required this.video,
    required this.edited,
    this.cleanup,
    this.section,
  });

  final PickedVideoFile video;
  final bool edited;

  /// With [ClipEditorRequest.section]: the plain part of the original clip
  /// the seller chose ([edited] is false and [video] is the original).
  final ChannelTrimRange? section;

  /// Deletes the edited file's working folder once nothing uses it.
  final Future<void> Function()? cleanup;
}

/// Opens the clip editor as a full-screen route.
Future<ClipEditorResult?> showClipEditor(
  BuildContext context,
  ClipEditorRequest request,
) =>
    Navigator.of(context).push<ClipEditorResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ClipEditorScreen(request: request),
      ),
    );

/// Where each piece sits on the scrolling strip. The strip's x = 0 is time
/// 0; pieces are [gap] apart.
class ClipEditTimelineLayout {
  ClipEditTimelineLayout(
    this.project, {
    required this.pixelsPerSecond,
    this.gap = 3,
  }) {
    var left = 0.0;
    for (final piece in project.pieces) {
      _lefts.add(left);
      left += piece.durationSeconds * pixelsPerSecond + gap;
    }
    contentWidth = math.max(0, left - gap);
  }

  final ClipEditProject project;
  final double pixelsPerSecond;
  final double gap;
  final _lefts = <double>[];
  late final double contentWidth;

  double leftOf(int index) => _lefts[index];

  double widthOf(int index) =>
      project.pieces[index].durationSeconds * pixelsPerSecond;

  /// The strip x of timeline [seconds].
  double offsetOf(double seconds) {
    final position = project.positionAt(seconds);
    return leftOf(position.index) + position.offsetSeconds * pixelsPerSecond;
  }

  /// The timeline time at strip [offset]; a gap belongs to the piece before.
  double timeAt(double offset) {
    final last = project.pieces.length - 1;
    for (var i = 0; i <= last; i++) {
      final end = leftOf(i) + widthOf(i) + (i < last ? gap : 0);
      if (offset < end || i == last) {
        final inside = ((offset - leftOf(i)) / pixelsPerSecond)
            .clamp(0.0, project.pieces[i].durationSeconds)
            .toDouble();
        return project.startOf(i) + inside;
      }
    }
    return 0;
  }
}

class ClipEditorScreen extends StatefulWidget {
  const ClipEditorScreen({super.key, required this.request});

  final ClipEditorRequest request;

  @override
  State<ClipEditorScreen> createState() => _ClipEditorScreenState();
}

const _stripHeight = 52.0;
const _tileWidth = 40.0;
const _handleWidth = 16.0;
const _frameBorder = 4.0;
const _frameLoadLanes = 3;
const _toastDuration = Duration(milliseconds: 1600);

/// The id of the clip the editor opened with.
const _firstSourceId = 's0';

/// One microsecond, like the channel range check.
const _lengthTolerance = 0.000001;

class _ClipEditorScreenState extends State<ClipEditorScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AuthSessionBinding _owner;
  ClipEditHistory? _history;
  String? _loadError;
  bool _disposed = false;

  // Selection and the play line.
  String? _selectedPieceId;
  double _time = 0;

  // A trim in progress is shown from here and recorded when it ends.
  ClipEditProject? _dragProject;
  ClipEditProject? _dragOrigin;
  double _dragDistance = 0;
  double _dragScrollOrigin = 0;

  // The strip.
  final _scroll = ScrollController();

  // While playing, the play line runs on between the player's reports every
  // frame (see [ClipEditPlayheadGlide]); [_clockTick] redraws the clock alone
  // (a counter: the time itself may come back to a value it had before).
  final _playhead = ClipEditPlayheadGlide();
  Duration _glideElapsed = Duration.zero;
  Ticker? _glideTicker; // made on the first play
  final _clockTick = ValueNotifier<int>(0);
  double? _pixelsPerSecond;
  bool _userScrolling = false;

  // Stills per source, evenly spaced across the source.
  final _stills = <String, List<Uint8List?>>{};
  final _stillQueue = <(String, int)>[];
  int _stillLanes = 0;

  // Players per source; the newest few are kept.
  final _players = <String, VideoPlayerController>{};
  final _playerReady = <String>{};
  final _playerFailed = <String>{};
  final _playerOrder = <String>[];
  final _playerLoads = <String, Future<VideoPlayerController?>>{};
  bool _playing = false;
  String? _activePieceId;
  String? _activeSourceId;
  late final _seeks = ClipEditSeekQueue(
    playerFor: (sourceId) =>
        _playerReady.contains(sourceId) ? _players[sourceId] : null,
    isActive: () => _current,
  );

  // While the edit plays, the player of the next piece that does not carry
  // straight on waits at its start, paused (see clip_edit_playback.dart).
  late final _spares = ClipEditSparePlayers(
    create: _request.createPlayer ?? VideoPlayerController.file,
    isActive: () => _current,
    onTick: _playerTick,
  );
  ({String pieceId, VideoPlayerController player})? _waiting;
  int _waitGeneration = 0;

  // The piece playing is about to start on while its player still opens; a
  // newer start, a jump or a pause replaces the one before it.
  String? _startingPieceId;
  int _startGeneration = 0;

  bool _adding = false;
  String? _toast;
  bool _toastWarning = false;
  Timer? _toastTimer;

  /// The edit the seller agreed to use on every channel, so "Try again"
  /// after a failed export does not ask twice.
  ClipEditProject? _everyChannelAgreed;

  // Export. A new export or a cancel moves the generation on, so a late
  // result from an earlier export is ignored.
  bool _exporting = false;
  bool _exportFailed = false;

  /// The failed export ran out of phone space (launch audit B11).
  bool _exportStorageFull = false;
  double _exportProgress = 0;
  int _exportGeneration = 0;

  ClipEditProject get _project => _dragProject ?? _history!.current;

  ClipEditorRequest get _request => widget.request;

  ClipEditorSection? get _section => _request.section;

  ClipEditorPart? get _part => _request.section?.part;

  @override
  void initState() {
    super.initState();
    _owner = _request.ownerSession ??
        PostDeeAuthSessionStore.instance.captureSession();
    PostDeeAuthSessionStore.instance.addListener(_sessionChanged);
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_scrolled);
    unawaited(_start());
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance.removeListener(_sessionChanged);
    _toastTimer?.cancel();
    _glideTicker?.dispose();
    _clockTick.dispose();
    _scroll.dispose();
    _seeks.dispose();
    _spares.dropAll();
    for (final controller in _players.values) {
      unawaited(controller.dispose().catchError((_) {}));
    }
    _players.clear();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A call's floating window taking focus is not leaving the editor.
    if (!postVideoStillOnScreen(state)) _pause();
  }

  void _sessionChanged() {
    if (_disposed || _owner.isCurrent) return;
    _pause();
    _exportGeneration++;
    if (!mounted) return;
    // Another account signed in: leave without a result. A crop screen on
    // top closes itself the same way.
    final route = ModalRoute.of(context);
    if (route == null) return;
    final navigator = Navigator.of(context);
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  bool get _current => !_disposed && mounted && _owner.isCurrent;

  // ---- Start ----------------------------------------------------------------

  Future<void> _start() async {
    final video = _request.video;
    var duration = _request.durationSeconds ?? video.durationSeconds;
    var width = video.width;
    var height = video.height;
    if (duration == null || duration <= 0 || width == null || height == null) {
      final metadata = await _readMetadata(video.path);
      if (!mounted || !_current) return;
      duration = (duration != null && duration > 0)
          ? duration
          : metadata?.durationSeconds;
      width ??= metadata?.width;
      height ??= metadata?.height;
    }
    if (duration == null || !duration.isFinite || duration <= 0) {
      setState(() => _loadError = 'duration');
      return;
    }
    final source = ClipEditSource(
      id: _firstSourceId,
      path: video.path,
      name: video.name,
      sizeBytes: video.sizeBytes,
      durationSeconds: duration,
      width: width,
      height: height,
    );
    _knownSources[source.id] = source;
    var project = ClipEditProject.single(source);
    final section = _section;
    if (section != null) {
      // Open on the part the channels get now, selected so its edges can be
      // dragged straight away.
      final start =
          section.initialRange.startSeconds.clamp(0.0, duration).toDouble();
      final end =
          section.initialRange.endSeconds.clamp(start, duration).toDouble();
      // A part keeps its range however short, so it stays between the
      // parts beside it.
      if (end - start >= clipEditMinPieceSeconds ||
          (section.part != null && end > start)) {
        project = ClipEditProject(
          sources: project.sources,
          pieces: [
            project.pieces.single
                .copyWith(startSeconds: start, endSeconds: end),
          ],
          nextId: project.nextId,
        );
      }
    }
    setState(() {
      _history = ClipEditHistory(project);
      if (section != null) _selectedPieceId = project.pieces.single.id;
    });
    _queueStills(source);
    unawaited(_showFrameAt(0));
  }

  Future<VideoDimensions?> _readMetadata(String path) async {
    final read =
        _request.readVideoMetadata ?? const FfmpegVideoMetadataReader().call;
    try {
      return await read(path);
    } catch (_) {
      return null;
    }
  }

  // ---- Stills ---------------------------------------------------------------

  static int _stillCount(ClipEditSource source) =>
      (source.durationSeconds / 3).ceil().clamp(4, 24);

  double _stillTime(ClipEditSource source, int index) =>
      (index + 0.5) / _stillCount(source) * source.durationSeconds;

  void _queueStills(ClipEditSource source) {
    if (_stills.containsKey(source.id)) return;
    final count = _stillCount(source);
    _stills[source.id] = List<Uint8List?>.filled(count, null);
    // Spread across the strip first; tiles show the nearest loaded still.
    for (final i in spreadStillOrder(count)) {
      _stillQueue.add((source.id, i));
    }
    while (_stillLanes < _frameLoadLanes) {
      _stillLanes++;
      unawaited(_stillLane());
    }
  }

  Future<Uint8List?> _readStill(ClipEditSource source, int frameTimeMs) {
    final injected = _request.frameSource;
    if (injected != null) return injected(File(source.path), frameTimeMs);
    return readStripStill(File(source.path), frameTimeMs,
        toleranceMs: stripStillToleranceMs(
            (source.durationSeconds * 1000).round(), _stillCount(source)),
        isCurrent: () => _current);
  }

  Future<void> _stillLane() async {
    try {
      while (_stillQueue.isNotEmpty && _current) {
        final (sourceId, index) = _stillQueue.removeAt(0);
        final source = _history?.current.sources
                .where((source) => source.id == sourceId)
                .firstOrNull ??
            _knownSources[sourceId];
        if (source == null) continue;
        Uint8List? bytes;
        try {
          bytes = await _readStill(
              source, (_stillTime(source, index) * 1000).round());
        } catch (_) {
          bytes = null;
        }
        if (!mounted || !_current) return;
        final list = _stills[sourceId];
        if (bytes != null && bytes.isNotEmpty && list != null) {
          setState(() => list[index] = bytes);
        }
      }
    } finally {
      _stillLanes--;
    }
  }

  /// Every source the editor has seen, including ones undo removed.
  final _knownSources = <String, ClipEditSource>{};

  Uint8List? _stillNear(ClipEditSource source, double sourceSeconds) {
    final list = _stills[source.id];
    if (list == null || list.isEmpty) return null;
    final count = list.length;
    final wanted = (sourceSeconds / source.durationSeconds * count - 0.5)
        .round()
        .clamp(0, count - 1);
    // The nearest still that has loaded.
    for (var step = 0; step < count; step++) {
      for (final index in [wanted - step, wanted + step]) {
        if (index >= 0 && index < count && list[index] != null) {
          return list[index];
        }
      }
    }
    return null;
  }

  // ---- Players --------------------------------------------------------------

  Future<VideoPlayerController?> _player(ClipEditSource source) {
    final existing = _players[source.id];
    if (existing != null && _playerReady.contains(source.id)) {
      _touchPlayer(source.id);
      return Future.value(existing);
    }
    if (_playerFailed.contains(source.id)) return Future.value();
    // The block body matters: an arrow would hand whenComplete the removed
    // load itself to wait for, and the load would never finish.
    return _playerLoads[source.id] ??= _loadPlayer(source).whenComplete(() {
      _playerLoads.remove(source.id);
    });
  }

  Future<VideoPlayerController?> _loadPlayer(ClipEditSource source) async {
    final create = _request.createPlayer ?? VideoPlayerController.file;
    VideoPlayerController controller;
    try {
      controller = create(File(source.path));
    } catch (_) {
      _playerFailed.add(source.id);
      return null;
    }
    _players[source.id] = controller;
    _touchPlayer(source.id);
    try {
      await controller.initialize().timeout(const Duration(seconds: 15));
    } catch (_) {
      if (!_disposed && identical(_players[source.id], controller)) {
        _players.remove(source.id);
        _playerFailed.add(source.id);
        unawaited(controller.dispose().catchError((_) {}));
        if (mounted) setState(() {});
      }
      return null;
    }
    if (_disposed || !identical(_players[source.id], controller)) {
      return null;
    }
    controller.addListener(() => _playerTick(source.id));
    _playerReady.add(source.id);
    if (mounted) setState(() {});
    return controller;
  }

  void _touchPlayer(String sourceId) {
    _playerOrder
      ..remove(sourceId)
      ..add(sourceId);
    while (_playerOrder.length > 3) {
      // The oldest player that is not the one on screen.
      final oldest = _playerOrder.firstWhere(
          (id) => id != _activeSourceId && id != sourceId,
          orElse: () => '');
      if (oldest.isEmpty) break;
      _playerOrder.remove(oldest);
      final controller = _players.remove(oldest);
      _playerReady.remove(oldest);
      _spares.drop(oldest);
      if (controller != null) {
        unawaited(controller.dispose().catchError((_) {}));
      }
    }
  }

  void _playerTick(String sourceId) {
    if (!_playing || sourceId != _activeSourceId || !_current) return;
    if (_startingPieceId != null) return;
    final controller = _players[sourceId];
    if (controller == null) return;
    final project = _history!.current;
    final index = project.indexOfPiece(_activePieceId ?? '');
    if (index < 0) {
      _pause();
      return;
    }
    final value = controller.value;
    final position =
        value.position.inMicroseconds / Duration.microsecondsPerSecond;
    final sourceEnded = value.isCompleted ||
        (!value.isPlaying &&
            position >= value.duration.inMicroseconds / 1e6 - 0.1);
    if (!_moveOn(project, index, sourceEnded ? double.infinity : position)) {
      final playing = project.indexOfPiece(_activePieceId!);
      final piece = project.pieces[playing];
      if (position >= piece.startSeconds - 0.25) {
        _time = _playhead.report(
            project.startOf(playing) +
                (position - piece.startSeconds)
                    .clamp(0.0, piece.durationSeconds)
                    .toDouble(),
            _now);
      }
    }
    _followTime();
    setState(() {});
  }

  /// Moves playing on once the playing clip is at [sourceSeconds]: into the
  /// next piece when it carries straight on, over to the next piece's
  /// waiting player (or a seek) when it does not, or to a stop at the end.
  /// Returns false while playing stays in the same clip's run of pieces.
  bool _moveOn(ClipEditProject project, int index, double sourceSeconds) {
    final step = clipEditPlayStep(project, index, sourceSeconds);
    if (step.end) {
      _playhead.reset();
      _time = project.durationSeconds;
      _pause();
      return true;
    }
    if (step.jump) {
      _jumpTo(project, step.index);
      return true;
    }
    if (step.index != index) _activePieceId = project.pieces[step.index].id;
    return false;
  }

  /// Plays piece [index] from its start: on its player waiting there when it
  /// is ready, which then shows at once; otherwise by a seek.
  void _jumpTo(ClipEditProject project, int index) {
    final piece = project.pieces[index];
    final source = project.sourceOf(piece);
    final waiting = _waiting;
    _waiting = null;
    _waitGeneration++;
    _startGeneration++;
    _playhead.reset();
    _time = project.startOf(index);
    final player = waiting?.player;
    final own = _players[source.id];
    final ready = waiting != null &&
        player != null &&
        own != null &&
        waiting.pieceId == piece.id &&
        player.value.isInitialized &&
        (identical(own, player) || _spares.holds(source.id, player));
    final previous = _players[_activeSourceId ?? ''];
    if (!ready) {
      unawaited(_startPieceAt(_time));
      if (!_playerReady.contains(source.id)) {
        // The next clip still opens: nothing past the seam is shown or heard
        // meanwhile.
        unawaited(previous?.pause().catchError((_) {}));
      }
      return;
    }
    if (!identical(own, player)) {
      // The clip's spare player takes over; its own player becomes the
      // spare, for the clip's next cut-out part.
      _spares.swap(source.id, own);
      _players[source.id] = player;
    }
    _activePieceId = piece.id;
    _activeSourceId = source.id;
    unawaited(player.play().catchError((_) {
      if (_current && identical(_players[_activeSourceId], player)) _pause();
    }));
    if (previous != null && !identical(previous, player)) {
      unawaited(previous.pause().catchError((_) {}));
    }
    unawaited(_waitAtNextPiece());
  }

  /// Gets the player of the next piece that playing cannot reach by playing
  /// on ready at that piece's start, paused, with its picture drawn: the
  /// clip's spare player when the piece is in the clip playing, or the
  /// other clip's own player.
  Future<void> _waitAtNextPiece() async {
    final generation = ++_waitGeneration;
    _waiting = null;
    final project = _history!.current;
    final index = project.indexOfPiece(_activePieceId ?? '');
    if (index < 0) return;
    final next = clipEditNextJump(project, index);
    if (next == null) return;
    final piece = project.pieces[next];
    final source = project.sourceOf(piece);
    bool stale() => generation != _waitGeneration || !_playing || !_current;
    final player = source.id == _activeSourceId
        ? await _spares.spareFor(source)
        : await _player(source);
    if (player == null || stale() || player.value.isPlaying) return;
    try {
      await clipEditSeekAndShow(player, _duration(piece.startSeconds),
          startGrace: clipEditSeekStartGrace);
    } catch (_) {
      return;
    }
    if (stale()) return;
    // A spare is checked once it has drawn a picture, when the phone has
    // surely picked its decoder.
    if (_spares.holds(source.id, player) &&
        !await _spares.confirm(source.id, player, main: _players[source.id])) {
      return;
    }
    if (stale()) return;
    _waiting = (pieceId: piece.id, player: player);
  }

  /// The glide's clock: the time of the latest frame since playing began.
  double get _now =>
      _glideElapsed.inMicroseconds / Duration.microsecondsPerSecond;

  /// Moves the play line on by this frame's share between two reports.
  void _glideFrame() {
    final history = _history;
    if (!_playing || _userScrolling || history == null || !_current) return;
    if (_startingPieceId != null) return;
    final project = history.current;
    var index = project.indexOfPiece(_activePieceId ?? '');
    if (index < 0) return;
    // Where the player is at this frame by its last report: playing moves on
    // at a seam on the frame it is due, not at the report after it. Not while
    // the player is fetching its picture: it is not moving then.
    final ahead = (_players[_activeSourceId ?? '']?.value.isBuffering ?? true)
        ? null
        : _playhead.ahead(_now);
    var entered = false;
    if (ahead != null) {
      final piece = project.pieces[index];
      if (_moveOn(project, index,
          piece.startSeconds + ahead - project.startOf(index))) {
        _followTime();
        if (mounted && !_disposed) setState(() {});
        return;
      }
      final playing = project.indexOfPiece(_activePieceId!);
      entered = playing != index;
      index = playing;
    }
    final start = project.startOf(index);
    final shown = _playhead.at(_now,
        limit: start + project.pieces[index].durationSeconds);
    if (shown == null || (shown == _time && !entered)) return;
    _time = entered ? math.max(shown, start) : shown;
    _followTime();
    if (entered) {
      // The piece played into may have a crop of its own: draw it now.
      setState(() {});
    } else {
      _clockTick.value++;
    }
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      _pause();
      return;
    }
    final project = _history!.current;
    if (_time >= project.durationSeconds - 0.05) _time = 0;
    setState(() => _playing = true);
    _playhead.reset();
    // The ticker's clock starts again from zero with it.
    _glideElapsed = Duration.zero;
    final glide = _glideTicker ??= createTicker((elapsed) {
      _glideElapsed = elapsed;
      _glideFrame();
    });
    if (!glide.isActive) unawaited(glide.start());
    // Scrubbing mode skips the sound: off before playing.
    await _seeks.stopScrubbing();
    if (!_current || !_playing) return;
    await _startPieceAt(_time);
  }

  Future<void> _startPieceAt(double time) async {
    final project = _history!.current;
    final position = project.positionAt(time);
    final piece = project.pieces[position.index];
    final source = project.sourceOf(piece);
    final start = ++_startGeneration;
    bool stale() => start != _startGeneration || !_playing || !_current;
    _startingPieceId = piece.id;
    final controller = await _player(source);
    if (stale()) return;
    if (controller == null) {
      _pause();
      return;
    }
    for (final entry in _players.entries) {
      if (entry.key != source.id && entry.value.value.isPlaying) {
        unawaited(entry.value.pause().catchError((_) {}));
      }
    }
    for (final spare in _spares.players) {
      if (spare.value.isPlaying) unawaited(spare.pause().catchError((_) {}));
    }
    _activePieceId = piece.id;
    _activeSourceId = source.id;
    try {
      await controller
          .seekTo(_duration(piece.startSeconds + position.offsetSeconds));
      if (stale()) return;
      // Only now does the player stand in this piece. Android reports
      // "buffering" before the seek is done, still at the old place; at the
      // clip's end that read as this piece having ended.
      _startingPieceId = null;
      await controller.play();
    } catch (_) {
      if (!stale()) _pause();
      return;
    }
    if (!stale()) unawaited(_waitAtNextPiece());
  }

  void _pause() {
    _playing = false;
    _playhead.reset();
    _waiting = null;
    _waitGeneration++;
    _startingPieceId = null;
    _startGeneration++;
    if (!_disposed && (_glideTicker?.isActive ?? false)) _glideTicker!.stop();
    for (final controller in _players.values) {
      if (controller.value.isPlaying) {
        unawaited(controller.pause().catchError((_) {}));
      }
    }
    // Spare players are only for playing on: they go when it stops.
    _spares.dropAll();
    if (mounted && !_disposed) setState(() {});
  }

  static Duration _duration(double seconds) => Duration(
      microseconds:
          (math.max(0, seconds) * Duration.microsecondsPerSecond).round());

  /// Shows the picture at timeline [time] without playing. [scrub] marks a
  /// picture of a drag still under way (see [ClipEditSeekQueue]).
  Future<void> _showFrameAt(double time, {bool scrub = false}) async {
    final project = _history?.current;
    if (project == null) return;
    final position = project.positionAt(time);
    final piece = project.pieces[position.index];
    final source = project.sourceOf(piece);
    _activeSourceId = source.id;
    _activePieceId = piece.id;
    _seeks.want(
        source.id, _duration(piece.startSeconds + position.offsetSeconds),
        scrub: scrub);
    final controller = await _player(source);
    if (controller == null || !_current) return;
    await _seeks.drain();
  }

  /// Shows a trim handle's edge while it is dragged.
  void _showSourceTime(ClipEditPiece piece, double sourceSeconds) {
    final source = _project.sourceOf(piece);
    _activeSourceId = source.id;
    _seeks.want(source.id, _duration(sourceSeconds), scrub: true);
    unawaited(() async {
      final controller = await _player(source);
      if (controller == null || !_current) return;
      await _seeks.drain();
    }());
  }

  // ---- Strip scrolling ------------------------------------------------------

  ClipEditTimelineLayout _layout(ClipEditProject project) =>
      ClipEditTimelineLayout(project, pixelsPerSecond: _pixelsPerSecond ?? 10);

  void _followTime() {
    if (!_scroll.hasClients || _userScrolling) return;
    final target = _layout(_history!.current).offsetOf(_time);
    final max = _scroll.position.maxScrollExtent;
    _scroll.jumpTo(target.clamp(0.0, max).toDouble());
  }

  void _jumpAfterLayout(double offset) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients || _disposed) return;
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo(offset.clamp(0.0, max).toDouble());
    });
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _userScrolling = true;
      _pause();
    } else if (notification is ScrollEndNotification) {
      if (_userScrolling) {
        _userScrolling = false;
        unawaited(_showFrameAt(_time));
      }
    }
    return false;
  }

  void _scrolled() {
    if (!_userScrolling || _history == null || _dragProject != null) return;
    final time = _layout(_project).timeAt(_scroll.offset);
    if (time == _time) return;
    // Redraw the whole screen only when more than the clock changes, so the
    // strip keeps up with the finger.
    final look = _timeLook();
    _time = time;
    if (_timeLook() == look) {
      _clockTick.value++;
    } else {
      setState(() {});
    }
    unawaited(_showFrameAt(time, scrub: true));
  }

  /// What the screen shows from the play line, besides the clock: the piece
  /// under it, whether it can be split there, and the still shown while the
  /// piece's player loads.
  Object _timeLook() {
    final project = _project;
    final position = project.positionAt(_time);
    final source = project.sourceOf(project.pieces[position.index]);
    final ready = _playerReady.contains(source.id);
    return (position.index, _canSplit, ready ? null : _time);
  }

  // ---- Editing --------------------------------------------------------------

  int get _selectedIndex =>
      _selectedPieceId == null ? -1 : _project.indexOfPiece(_selectedPieceId!);

  void _commit(ClipEditProject next,
      {String? select, bool clearSelection = false}) {
    _history!.push(next);
    for (final source in next.sources) {
      _knownSources[source.id] = source;
    }
    setState(() {
      if (clearSelection) _selectedPieceId = null;
      if (select != null) _selectedPieceId = select;
      if (_selectedPieceId != null &&
          next.indexOfPiece(_selectedPieceId!) < 0) {
        _selectedPieceId = null;
      }
      _time = _time.clamp(0.0, next.durationSeconds).toDouble();
    });
  }

  void _showToast(String message, {bool warning = false}) {
    _toastTimer?.cancel();
    setState(() {
      _toast = message;
      _toastWarning = warning;
    });
    _toastTimer = Timer(_toastDuration, () {
      if (mounted) setState(() => _toast = null);
    });
  }

  void _select(String pieceId) {
    _pause();
    setState(
        () => _selectedPieceId = _selectedPieceId == pieceId ? null : pieceId);
  }

  void _deselect() => setState(() => _selectedPieceId = null);

  /// The play line sits on the selected piece, far enough from its edges.
  bool get _canSplit {
    final index = _selectedIndex;
    if (index < 0) return false;
    final project = _project;
    final start = project.startOf(index);
    final inside = _time - start;
    final duration = project.pieces[index].durationSeconds;
    return inside >= clipEditMinPieceSeconds &&
        duration - inside >= clipEditMinPieceSeconds;
  }

  void _split() {
    if (!_canSplit) return;
    _pause();
    final next = _history!.current.splitAt(_time);
    if (next == null) {
      _showToast(clipEditText(context, 'ตำแหน่งนี้ชิดขอบคลิปเกินไป แยกไม่ได้',
          "Too close to the clip's edge to split"),
          warning: true);
      return;
    }
    final index = next.positionAt(_time).index;
    _commit(next, select: next.pieces[index].id);
    _showToast(clipEditText(context, 'แยกคลิปแล้ว', 'Clip split'));
  }

  void _delete() {
    final index = _selectedIndex;
    if (index < 0 || _project.pieces.length < 2) return;
    _pause();
    final project = _history!.current;
    final start = project.startOf(index);
    final next = project.remove(index);
    _commit(next, clearSelection: true);
    _time = start.clamp(0.0, next.durationSeconds).toDouble();
    _jumpAfterLayout(_layout(next).offsetOf(_time));
    unawaited(_showFrameAt(_time));
    _showToast(clipEditText(context, 'ลบคลิปแล้ว', 'Clip deleted'));
  }

  Future<void> _crop() async {
    final index = _selectedIndex;
    if (index < 0 || _part != null) return;
    _pause();
    final project = _history!.current;
    final piece = project.pieces[index];
    var source = project.sourceOf(piece);
    if (!source.hasSize) {
      final metadata = await _readMetadata(source.path);
      if (!mounted || !_current) return;
      if (metadata == null || metadata.width < 1 || metadata.height < 1) {
        _showToast(clipEditText(context, 'อ่านขนาดคลิปไม่ได้ ครอบตัดไม่ได้',
            'Could not read the clip size, so it cannot be cropped'),
          warning: true);
        return;
      }
      source = ClipEditSource(
        id: source.id,
        path: source.path,
        name: source.name,
        sizeBytes: source.sizeBytes,
        durationSeconds: source.durationSeconds,
        width: metadata.width,
        height: metadata.height,
      );
    }
    final start = project.startOf(index);
    final inside = (_time - start).clamp(0.0, piece.durationSeconds);
    final number = index + 1;
    if (!mounted) return;
    final open = _request.openCrop ?? showClipCropScreen;
    final crop = await open(
      context,
      ClipCropRequest(
        videoFile: File(source.path),
        sourceWidth: source.width!,
        sourceHeight: source.height!,
        frameSeconds: piece.startSeconds + inside,
        initialCrop: piece.crop,
        title: clipEditText(
            context, 'ครอบตัด · คลิป $number', 'Crop · clip $number'),
        frameSource: null,
      ),
    );
    if (crop == null || !mounted || !_current) return;
    final current = _history!.current;
    final currentIndex = current.indexOfPiece(piece.id);
    if (currentIndex < 0) return;
    var next = current;
    if (!current.sourceOf(piece).hasSize) {
      // Remember the size read for this crop.
      next = ClipEditProject(
        sources: [
          for (final item in current.sources)
            item.id == source.id ? source : item,
        ],
        pieces: current.pieces,
        nextId: current.nextId,
      );
    }
    next = next.withCrop(currentIndex, crop);
    if (next == current) return;
    _commit(next);
    _showToast(crop.isFull
        ? clipEditText(context, 'ใช้ภาพเต็มแล้ว', 'Full frame restored')
        : clipEditText(context, 'ครอบตัดแล้ว', 'Crop applied'));
  }

  Future<void> _add() async {
    final pick = _request.pickVideo;
    if (pick == null || _adding) return;
    if (_project.sources.length >= clipEditorMaxSources) {
      _showToast(clipEditText(
          context,
          'เพิ่มได้สูงสุด $clipEditorMaxSources คลิป',
          'You can add up to $clipEditorMaxSources clips'),
          warning: true);
      return;
    }
    _pause();
    setState(() => _adding = true);
    PickedVideoFile? video;
    try {
      video = await pick();
    } catch (error) {
      video = null;
      if (mounted && _current) {
        _showToast(isDeviceStorageFull(error)
            ? clipEditText(context, deviceStorageFullMessage,
                deviceStorageFullEnglishMessage)
            : clipEditText(context, 'เพิ่มคลิปไม่สำเร็จ ลองเลือกคลิปอื่น',
                'Could not add the clip. Try another clip.'),
            warning: true);
      }
    }
    if (!mounted || !_current) return;
    if (video == null) {
      setState(() => _adding = false);
      return;
    }
    var duration = video.durationSeconds;
    var width = video.width;
    var height = video.height;
    if (duration == null || duration <= 0 || width == null || height == null) {
      final metadata = await _readMetadata(video.path);
      if (!mounted || !_current) return;
      duration = (duration != null && duration > 0)
          ? duration
          : metadata?.durationSeconds;
      width ??= metadata?.width;
      height ??= metadata?.height;
    }
    if (duration == null ||
        !duration.isFinite ||
        duration < clipEditMinPieceSeconds) {
      setState(() => _adding = false);
      _showToast(clipEditText(context, 'เพิ่มคลิปไม่สำเร็จ ลองเลือกคลิปอื่น',
          'Could not add the clip. Try another clip.'),
            warning: true);
      return;
    }
    final project = _history!.current;
    final next = project.addSource(ClipEditSource(
      id: '',
      path: video.path,
      name: video.name,
      sizeBytes: video.sizeBytes,
      durationSeconds: duration,
      width: width,
      height: height,
    ));
    _commit(next, clearSelection: true);
    setState(() => _adding = false);
    _queueStills(next.sources.last);
    _time = next.startOf(next.pieces.length - 1);
    _jumpAfterLayout(_layout(next).offsetOf(_time));
    unawaited(_showFrameAt(_time));
    _showToast(clipEditText(context, 'เพิ่มคลิปแล้ว', 'Clip added'));
  }

  void _undo() {
    _pause();
    final project = _history!.undo();
    if (project != null) _restored(project);
  }

  void _redo() {
    _pause();
    final project = _history!.redo();
    if (project != null) _restored(project);
  }

  void _restored(ClipEditProject project) {
    for (final source in project.sources) {
      _queueStills(source);
    }
    setState(() {
      if (_selectedPieceId != null &&
          project.indexOfPiece(_selectedPieceId!) < 0) {
        _selectedPieceId = null;
      }
      _time = _time.clamp(0.0, project.durationSeconds).toDouble();
    });
    _jumpAfterLayout(_layout(project).offsetOf(_time));
    unawaited(_showFrameAt(_time));
  }

  // ---- Trim handles ---------------------------------------------------------

  void _trimStarted(bool start) {
    _pause();
    _dragOrigin = _history!.current;
    _dragProject = _dragOrigin;
    _dragDistance = 0;
    _dragScrollOrigin = _scroll.hasClients ? _scroll.offset : 0;
  }

  void _trimUpdated(bool start, double dx) {
    final origin = _dragOrigin;
    final index = _selectedIndex;
    final pixels = _pixelsPerSecond;
    if (origin == null || index < 0 || pixels == null) return;
    _dragDistance += dx;
    final piece = origin.pieces[index];
    final seconds = _dragDistance / pixels;
    final next = _trimmed(origin, index,
        start: start,
        seconds: (start ? piece.startSeconds : piece.endSeconds) + seconds);
    final changed = next.pieces[index];
    double scrollTarget = _dragScrollOrigin;
    if (start) {
      // Keep the piece's end still on screen: the strip moves with the start.
      final grown = (piece.startSeconds - changed.startSeconds) * pixels;
      scrollTarget = _dragScrollOrigin + grown;
    }
    setState(() {
      _dragProject = next;
      _time = _layout(next).timeAt(scrollTarget);
    });
    _jumpAfterLayout(scrollTarget);
    _showSourceTime(
        changed,
        start
            ? changed.startSeconds
            : math.max(changed.startSeconds, changed.endSeconds - 0.04));
  }

  void _trimEnded() {
    final next = _dragProject;
    _dragProject = null;
    _dragOrigin = null;
    if (next != null) _commit(next);
    unawaited(_showFrameAt(_time));
  }

  /// [project] with an edge of piece [index] moved to [seconds]; a part
  /// stays between the parts beside it.
  ClipEditProject _trimmed(ClipEditProject project, int index,
      {required bool start, required double seconds}) {
    final part = _part;
    if (part != null) {
      return part.trim(project, index, start: start, seconds: seconds);
    }
    return start
        ? project.trimStart(index, seconds)
        : project.trimEnd(index, seconds);
  }

  void _nudgeTrim(bool start, double seconds) {
    final index = _selectedIndex;
    if (index < 0) return;
    _pause();
    final project = _history!.current;
    final piece = project.pieces[index];
    final next = _trimmed(project, index,
        start: start,
        seconds: (start ? piece.startSeconds : piece.endSeconds) + seconds);
    if (next == project) return;
    _commit(next);
    _jumpAfterLayout(_layout(next).offsetOf(_time));
  }

  // ---- Leaving --------------------------------------------------------------

  Future<void> _close() async {
    if (_exporting) return;
    _pause();
    final history = _history;
    // A section starts as a part of the clip, so any change counts.
    final changed = history != null &&
        history.changed &&
        (_section != null || !history.current.isOriginal);
    if (changed) {
      PostDeeStatusSheetData sheet(BuildContext context) =>
          PostDeeStatusSheetData(
            icon: Icons.delete_outline_rounded,
            iconColor: AppTheme.danger,
            iconTint: AppTheme.statusProblemBackground,
            title: clipEditText(
                context, 'ทิ้งการตัดต่อนี้ไหม', 'Discard these edits?'),
            body: clipEditText(
                context, 'คลิปจะกลับเป็นแบบเดิม', 'The clip stays as it was.'),
            primaryLabel: clipEditText(context, 'ทิ้ง', 'Discard'),
            secondaryLabel: clipEditText(context, 'แก้ไขต่อ', 'Keep editing'),
            destructive: true,
            primaryKey: const ValueKey('clip-editor-discard'),
            secondaryKey: const ValueKey('clip-editor-keep-editing'),
          );
      final discard = await showPostDeeStatusSheet(context,
          data: sheet(context),
          localizeData: (sheetContext, _) => sheet(sheetContext));
      if (discard != true || !_current) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _done() async {
    final history = _history;
    if (history == null || _exporting) return;
    _pause();
    final project = history.current;
    final section = _section;
    if (section != null) {
      final problem = _sectionProblem(context, project, toast: true);
      if (problem != null) {
        _showToast(problem, warning: true);
        return;
      }
      final range = _plainSection(project);
      if (range != null) {
        final refused = _part?.check?.call(context, range);
        if (refused != null) {
          _showToast(refused, warning: true);
          return;
        }
        Navigator.of(context).pop(ClipEditorResult(
            video: _request.video, edited: false, section: range));
        return;
      }
      // A split set cuts each part from the original clip, so a part is one
      // piece of it and is never exported.
      if (_part != null) {
        _showToast(ClipEditorPart.onePieceText(context), warning: true);
        return;
      }
      if (!identical(_everyChannelAgreed, project)) {
        if (!await _agreeToEveryChannel(section) || !_current) return;
        _everyChannelAgreed = project;
      }
    } else if (project.isOriginal) {
      Navigator.of(context)
          .pop(ClipEditorResult(video: _request.video, edited: false));
      return;
    }
    final generation = ++_exportGeneration;
    bool stale() =>
        generation != _exportGeneration || _disposed || !_owner.isCurrent;
    setState(() {
      _exporting = true;
      _exportFailed = false;
      _exportStorageFull = false;
      _exportProgress = 0;
    });
    final export = _request.exportClip ?? FfmpegClipEditExporter().call;
    // Making the new file can take minutes. A screen that turns off sends
    // the app to the background, where some phones stop the render (B12).
    final screenHold = PostDeeScreenAwake.hold();
    try {
      final result = await export(ClipEditExportRequest(
        project: project,
        isCancelled: stale,
        onProgress: (fraction) {
          if (stale() || !mounted) return;
          setState(() => _exportProgress = fraction.clamp(0.0, 1.0));
        },
      ));
      if (stale() || !mounted) {
        unawaited(result.cleanupTemporaryFiles().catchError((_) {}));
        return;
      }
      Navigator.of(context).pop(ClipEditorResult(
        video: PickedVideoFile(
          name: result.fileName,
          path: result.file.path,
          sizeBytes: result.sizeBytes,
          width: result.width,
          height: result.height,
          durationSeconds: result.durationSeconds,
        ),
        edited: true,
        cleanup: result.cleanupTemporaryFiles,
      ));
    } on ClipEditExportException catch (error) {
      if (stale() || !mounted) return;
      setState(() {
        _exportFailed = !error.isCancelled;
        _exportStorageFull = error.isStorageFull;
        _exporting = _exportFailed;
      });
    } catch (error) {
      if (stale() || !mounted) return;
      setState(() {
        _exportFailed = true;
        _exportStorageFull = isDeviceStorageFull(error);
      });
    } finally {
      screenHold.release();
    }
  }

  /// The plain part [project] keeps of the clip the editor opened with, or
  /// null once it was split apart, cropped or given another clip.
  ChannelTrimRange? _plainSection(ClipEditProject project) {
    if (project.sources.length != 1 || project.pieces.length != 1) return null;
    final piece = project.pieces.single;
    if (piece.sourceId != _firstSourceId || piece.effectiveCrop != null) {
      return null;
    }
    return ChannelTrimRange.snapped(
        startSeconds: piece.startSeconds, endSeconds: piece.endSeconds);
  }

  /// Why [project] is too long or too short for the section's channels, or
  /// null. [toast] words it as what to do next.
  String? _sectionProblem(BuildContext context, ClipEditProject project,
      {bool toast = false}) {
    final section = _section;
    if (section == null) return null;
    final length = project.durationSeconds;
    if (length > section.maximumSeconds + _lengthTolerance) {
      // Tenths up, so a few hundredths over never reads as 0:00.0.
      final over = formatTrimTime(
          ((length - section.maximumSeconds) * 10 - 0.000001).ceil() / 10);
      final channels = joinTrimChannelNames(section.channels);
      final limit = formatTrimTime(section.maximumSeconds);
      return toast
          ? clipEditText(context, 'ยาวเกินไป $over ตัดออกอีกหน่อย',
              '$over too long. Trim a little more.')
          : clipEditText(
              context,
              'ยาวเกินไป $over · $channels รับได้ไม่เกิน $limit',
              '$over too long · $channels takes up to $limit');
    }
    if (length + _lengthTolerance < section.minimumSeconds) {
      final minimum = formatTrimTime(section.minimumSeconds);
      return toast
          ? clipEditText(context, 'สั้นเกินไป ต้องยาวอย่างน้อย $minimum',
              'Too short. It needs at least $minimum.')
          : clipEditText(context, 'สั้นเกินไป · ต้องยาวอย่างน้อย $minimum',
              'Too short · needs at least $minimum');
    }
    return null;
  }

  /// Asks before a split, delete, crop or added clip replaces the clip on
  /// every channel, not only the section's channels.
  Future<bool> _agreeToEveryChannel(ClipEditorSection section) async {
    final channels = joinTrimChannelNames(section.channels);
    PostDeeStatusSheetData sheet(BuildContext context) =>
        PostDeeStatusSheetData(
          icon: Icons.content_cut_rounded,
          iconColor: AppTheme.accentCyanInk,
          iconTint: AppTheme.mint,
          title: clipEditText(context, 'ใช้คลิปนี้กับทุกช่องทางไหม',
              'Use this clip on every channel?'),
          body: keepWordsTogether(clipEditText(
              context,
              'การแยก ลบ ครอบตัด หรือเพิ่มคลิปจะได้คลิปใหม่ ซึ่งจะแทนคลิปเดิมในทุกช่องทางของโพสต์นี้ ไม่ใช่เฉพาะ $channels',
              'Splitting, deleting, cropping or adding clips makes a new clip. It replaces the original on every channel in this post, not only $channels.')),
          primaryLabel:
              clipEditText(context, 'ใช้กับทุกช่องทาง', 'Use on every channel'),
          secondaryLabel: clipEditText(context, 'แก้ไขต่อ', 'Keep editing'),
          primaryKey: const ValueKey('clip-editor-every-channel-confirm'),
          secondaryKey: const ValueKey('clip-editor-every-channel-cancel'),
        );
    final agreed = await showPostDeeStatusSheet(context,
        data: sheet(context),
        localizeData: (sheetContext, _) => sheet(sheetContext));
    return agreed == true;
  }

  void _cancelExport() {
    _exportGeneration++;
    setState(() {
      _exporting = false;
      _exportFailed = false;
    });
  }

  // ---- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    return Theme(
      data: ClipEditStyle.theme(base),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_exporting) {
            if (!_exportFailed) _cancelExport();
            return;
          }
          unawaited(_close());
        },
        child: PostDeeSystemBars(
            navigationBarColor: ClipEditStyle.background,
            child: Scaffold(
              key: const ValueKey('clip-editor-screen'),
              backgroundColor: ClipEditStyle.background,
              body: SafeArea(
                child: Stack(
                  children: [
                    Positioned.fill(child: _body(context)),
                    if (_exporting)
                      Positioned.fill(child: _exportOverlay(context)),
                  ],
                ),
              ),
            )),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_loadError != null) {
      return _message(
        context,
        clipEditText(context, 'อ่านความยาวคลิปไม่ได้ ลองเลือกคลิปใหม่',
            'Could not read the clip length. Try choosing it again.'),
      );
    }
    if (_history == null) {
      return const Center(
        child: SizedBox.square(
          dimension: 28,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }
    return Column(
      children: [
        Expanded(child: _top(context)),
        if (_section != null) _sectionStatus(context),
        const SizedBox(height: AppTheme.spaceSm),
        _controls(context),
        const SizedBox(height: AppTheme.spaceXs),
        SizedBox(height: _stripHeight + 24, child: _strip(context)),
        _hint(context),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppTheme.spaceMd, AppTheme.spaceSm,
              AppTheme.spaceMd, AppTheme.spaceMd),
          child: _tools(context),
        ),
      ],
    );
  }

  Widget _message(BuildContext context, String text) => Column(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.spaceSm),
              child: ClipEditRoundButton(
                key: const ValueKey('clip-editor-close'),
                icon: Icons.close_rounded,
                tooltip: clipEditText(context, 'ปิด', 'Close'),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spaceXl),
                child: PostDeeBalancedWrap(child: Text(
                  text,
                  key: const ValueKey('clip-editor-load-error'),
                  textAlign: TextAlign.center,
                  style: AppTheme.bodyText
                      .copyWith(color: ClipEditStyle.textSecondary),
                )),
              ),
            ),
          ),
        ],
      );

  /// The section's channels and their limit, and whether the edit fits.
  Widget _sectionStatus(BuildContext context) {
    final project = _project;
    final problem = _sectionProblem(context, project);
    final fits = problem == null;
    final color = fits ? AppTheme.successInk : AppTheme.warning;
    final statusStyle = AppTheme.labelText.copyWith(
        color: fits ? ClipEditStyle.text : color, fontWeight: FontWeight.w600);
    final noteStyle =
        AppTheme.captionText.copyWith(color: ClipEditStyle.textSecondary);
    final part = _part;
    // A shared part says so; any other section says when an edit makes a
    // new clip for every channel.
    final note = part != null
        ? part.note(context)
        : _plainSection(project) == null
            ? _everyChannelNote(context)
            : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.spaceLg, AppTheme.spaceSm, AppTheme.spaceLg, 0),
      // Room for the tallest reading, so the picture above never moves
      // while a drag goes over the limit and back, or a split adds the
      // every-channel line.
      child: LayoutBuilder(
        builder: (context, constraints) => ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: constraints.maxWidth,
            minHeight: _sectionStatusRoom(
                context, constraints.maxWidth, statusStyle, noteStyle),
          ),
          child: Column(
            key: const ValueKey('clip-editor-section'),
            mainAxisSize: MainAxisSize.min,
            children: [
              // Text only: an icon beside the line was decoration the
              // owner removed (2026-12-01); the amber text marks a problem.
              PostDeeBalancedWrap(child: Text(
                keepWordsTogether(problem ?? _sectionFits(context)),
                key: const ValueKey('clip-editor-section-status'),
                textAlign: TextAlign.center,
                style: statusStyle,
              )),
              if (note != null) ...[
                const SizedBox(height: _statusNoteGap),
                PostDeeBalancedWrap(child: Text(
                  note,
                  key: ValueKey(part != null
                      ? 'clip-editor-part-every-channel'
                      : 'clip-editor-section-every-channel'),
                  textAlign: TextAlign.center,
                  style: noteStyle,
                )),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static const _statusNoteGap = 2.0;

  String _sectionFits(BuildContext context) {
    final section = _section!;
    final channels = joinTrimChannelNames(section.channels);
    final limit = formatTrimTime(section.maximumSeconds);
    return clipEditText(context, 'พอดีกับ $channels (ไม่เกิน $limit)',
        'Fits $channels (up to $limit)');
  }

  String _everyChannelNote(BuildContext context) => clipEditText(
      context,
      'ตัดต่อแบบนี้ คลิปใหม่จะใช้กับทุกช่องทาง',
      'With these edits, the new clip goes to every channel');

  /// The height of the tallest status this section can show at [width]:
  /// fitting, too long (with a wide sample of how much) or too short, now,
  /// plus the every-channel line.
  double _sectionStatusRoom(BuildContext context, double width,
      TextStyle statusStyle, TextStyle noteStyle) {
    final section = _section!;
    final channels = joinTrimChannelNames(section.channels);
    final limit = formatTrimTime(section.maximumSeconds);
    final minimum = formatTrimTime(section.minimumSeconds);
    const sampleOver = '8:88.8';
    final readings = [
      _sectionFits(context),
      clipEditText(
          context,
          'ยาวเกินไป $sampleOver · $channels รับได้ไม่เกิน $limit',
          '$sampleOver too long · $channels takes up to $limit'),
      clipEditText(context, 'สั้นเกินไป · ต้องยาวอย่างน้อย $minimum',
          'Too short · needs at least $minimum'),
      if (_sectionProblem(context, _project) case final problem?) problem,
    ];
    double height(String text, TextStyle style, double maxWidth) =>
        _centeredTextHeight(context, text, style, maxWidth);

    var status = 0.0;
    for (final reading in readings) {
      status = math.max(
          status, height(keepWordsTogether(reading), statusStyle, width));
    }
    final part = _part;
    final note = part == null ? _everyChannelNote(context) : part.note(context);
    return note == null
        ? status
        : status + _statusNoteGap + height(note, noteStyle, width);
  }

  /// The laid-out height of [text], centred in [maxWidth], as a [Text] here
  /// would paint it.
  double _centeredTextHeight(
      BuildContext context, String text, TextStyle style, double maxWidth) {
    final defaults = DefaultTextStyle.of(context);
    final painter = TextPainter(
      text: TextSpan(text: text, style: defaults.style.merge(style)),
      textAlign: TextAlign.center,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      textHeightBehavior: defaults.textHeightBehavior ??
          DefaultTextHeightBehavior.maybeOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: math.max(0.0, maxWidth));
    final result = painter.height;
    painter.dispose();
    return result;
  }

  Widget _top(BuildContext context) {
    final changed = _history!.changed && !_project.isOriginal;
    final sectionTooltip = _section == null
        ? null
        : _plainSection(_project) != null
            ? clipEditText(context, 'ใช้ช่วงนี้', 'Use this section')
            : clipEditText(context, 'ใช้คลิปที่ตัดต่อ', 'Use the edited clip');
    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(64, AppTheme.spaceSm, 64, 0),
            child: Center(child: _preview(context)),
          ),
        ),
        Positioned(
          left: AppTheme.spaceSm,
          top: AppTheme.spaceLg,
          child: ClipEditRoundButton(
            key: const ValueKey('clip-editor-close'),
            icon: Icons.close_rounded,
            tooltip: clipEditText(context, 'ปิด', 'Close'),
            onPressed: () => unawaited(_close()),
          ),
        ),
        Positioned(
          right: AppTheme.spaceSm,
          top: AppTheme.spaceLg,
          child: ClipEditRoundButton(
            key: const ValueKey('clip-editor-done'),
            icon: Icons.arrow_forward_rounded,
            // Plain while the part is too long or too short; a tap still
            // says why it does not move on.
            primary: _sectionProblem(context, _project) == null,
            tooltip: sectionTooltip ??
                (changed
                    ? clipEditText(
                        context, 'ใช้คลิปที่ตัดต่อ', 'Use the edited clip')
                    : clipEditText(context, 'ถัดไป', 'Next')),
            onPressed: () => unawaited(_done()),
          ),
        ),
        if (_toast != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: AppTheme.spaceMd,
            child: Center(child: _toastChip(_toast!)),
          ),
      ],
    );
  }

  Widget _toastChip(String text) => Semantics(
        liveRegion: true,
        // The clip is right above it, so the card needs no picture: only the
        // same card and mark as the app's other floating notices.
        child: PostDeeNoticeCard(
          key: const ValueKey('clip-editor-toast'),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceSm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PostDeeNoticeBadge(
                    key: ValueKey(text),
                    mark: _toastWarning
                        ? PostDeeNoticeMark.failure
                        : PostDeeNoticeMark.success),
                const SizedBox(width: AppTheme.spaceSm),
                Flexible(
                  child: PostDeeBalancedWrap(child: Text(text,
                      style: AppTheme.labelText.copyWith(
                          color: ClipEditStyle.text,
                          fontWeight: FontWeight.w600))),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _preview(BuildContext context) {
    final project = _project;
    final position = project.positionAt(_time);
    final piece = project.pieces[position.index];
    final source = project.sourceOf(piece);
    final controller = _players[source.id];
    final ready = controller != null &&
        _playerReady.contains(source.id) &&
        controller.value.isInitialized;
    // The source's own size (upright, in square pixels) comes first: the
    // player reports a clip stored in non-square pixels in its stored shape,
    // which squeezed it here (owner, 2026-12-12).
    final sourceAspect = source.hasSize
        ? source.width! / source.height!
        : ready && controller.value.aspectRatio > 0
            ? controller.value.aspectRatio
            : 9 / 16;
    Widget picture;
    if (ready) {
      picture = VideoPlayer(controller);
    } else {
      final still =
          _stillNear(source, piece.startSeconds + position.offsetSeconds);
      final poster = _posterFor(source);
      picture = still != null
          ? Image.memory(still, fit: BoxFit.cover, gaplessPlayback: true)
          : poster != null
              ? Image(
                  key: const ValueKey('clip-editor-poster'),
                  image: poster,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) =>
                      const ColoredBox(color: Color(0xFF15191A)))
              : const ColoredBox(color: Color(0xFF15191A));
    }
    // The finished frame on the black upright stage (owner pick 2026-12-02).
    return ClipEditStage(
      canvasAspectRatio: project.canvasAspectRatio,
      canvas: ClipRect(
        key: const ValueKey('clip-editor-preview'),
        child: ColoredBox(
          color: ClipEditStyle.video,
          child: Center(
            child: _CroppedPicture(
              aspectRatio: sourceAspect,
              crop: piece.effectiveCrop,
              child: picture,
            ),
          ),
        ),
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final project = _project;
    final history = _history!;
    final layout = _pixelsPerSecond == null ? null : _layout(project);
    return SizedBox(
      height: ClipEditStyle.buttonSize,
      child: Stack(
        children: [
          if (layout != null)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _scroll,
                  builder: (context, _) => CustomPaint(
                    painter: _RulerPainter(
                      layout: layout,
                      offset: _scroll.hasClients ? _scroll.offset : 0,
                      // Marks stay between the play button and undo, so
                      // none peek out beside or between the round buttons.
                      leftInset: AppTheme.spaceMd +
                          ClipEditStyle.buttonSize +
                          AppTheme.spaceXs,
                      rightInset: AppTheme.spaceMd +
                          ClipEditStyle.buttonSize * 2 +
                          6 +
                          AppTheme.spaceXs,
                      // A painter has no inherited text style: name the font.
                      textStyle: AppTheme.uiFont(
                          fontSize: AppTheme.fontCaption,
                          color: ClipEditStyle.tick),
                    ),
                  ),
                ),
              ),
            ),
          Center(
            child: ColoredBox(
              color: ClipEditStyle.background,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
                child: ValueListenableBuilder<int>(
                  valueListenable: _clockTick,
                  builder: (context, _, __) => PostDeeBalancedWrap(
                      child: Text(
                    '${formatTrimClock(_time)} / ${formatTrimClock(project.durationSeconds)}',
                    key: const ValueKey('clip-editor-time'),
                    style: AppTheme.sectionTitle.copyWith(
                        color: ClipEditStyle.text,
                        fontFeatures: const [FontFeature.tabularFigures()]),
                  )),
                ),
              ),
            ),
          ),
          Positioned(
            left: AppTheme.spaceMd,
            top: 0,
            child: ClipEditRoundButton(
              key: const ValueKey('clip-editor-play'),
              icon: _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              iconSize: 28,
              tooltip: _playing
                  ? clipEditText(context, 'หยุด', 'Pause')
                  : clipEditText(context, 'เล่น', 'Play'),
              onPressed: () => unawaited(_togglePlay()),
            ),
          ),
          Positioned(
            right: AppTheme.spaceMd + ClipEditStyle.buttonSize + 6,
            top: 0,
            child: ClipEditRoundButton(
              key: const ValueKey('clip-editor-undo'),
              icon: Icons.undo_rounded,
              iconSize: 22,
              tooltip: clipEditText(context, 'เลิกทำ', 'Undo'),
              onPressed: history.canUndo && _dragProject == null ? _undo : null,
            ),
          ),
          Positioned(
            right: AppTheme.spaceMd,
            top: 0,
            child: ClipEditRoundButton(
              key: const ValueKey('clip-editor-redo'),
              icon: Icons.redo_rounded,
              iconSize: 22,
              tooltip: clipEditText(context, 'ทำซ้ำ', 'Redo'),
              onPressed: history.canRedo && _dragProject == null ? _redo : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _strip(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final viewport = constraints.maxWidth;
          final history = _history!;
          _pixelsPerSecond ??=
              (2.0 * viewport / math.max(1.0, history.current.durationSeconds))
                  .clamp(6.0, 60.0)
                  .toDouble();
          final project = _project;
          final layout = _layout(project);
          final half = viewport / 2;
          final selected = _selectedIndex;
          final showAdd =
              _request.pickVideo != null && selected < 0 && _part == null;
          return Stack(
            children: [
              Positioned.fill(
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onScrollNotification,
                  child: SingleChildScrollView(
                    key: const ValueKey('clip-editor-strip'),
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    physics: const ClampingScrollPhysics(),
                    child: SizedBox(
                      width: layout.contentWidth + viewport,
                      height: _stripHeight + 24,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          for (var i = 0; i < project.pieces.length; i++)
                            Positioned(
                              left: half + layout.leftOf(i),
                              top: 12,
                              width: layout.widthOf(i),
                              height: _stripHeight,
                              child: _piece(context, project, i),
                            ),
                          if (selected >= 0)
                            ..._selectionFrame(
                                context, project, layout, selected, half),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // The play line stays in the middle; the strip moves under it.
              Positioned(
                left: half - 1,
                top: 0,
                bottom: 0,
                width: 2,
                child: IgnorePointer(
                  child: ColoredBox(color: ClipEditStyle.playLine),
                ),
              ),
              if (showAdd) ...[
                // The + sits on a strip of the screen colour that fades in,
                // so it reads as the strip's end, not a button on a clip.
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: _addDockWidth,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      key: const ValueKey('clip-editor-add-dock'),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            ClipEditStyle.background.withValues(alpha: 0),
                            ClipEditStyle.background,
                          ],
                          stops: const [0, _addDockFade / _addDockWidth],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: AppTheme.spaceMd,
                  top: 12 + (_stripHeight - _addSize) / 2,
                  child: _addButton(context),
                ),
              ],
            ],
          );
        },
      );

  static const _addSize = 46.0;
  static const _addDockFade = 20.0;
  static const _addDockWidth =
      _addDockFade + AppTheme.spaceSm + _addSize + AppTheme.spaceMd;

  Widget _addButton(BuildContext context) => Tooltip(
        message: clipEditText(context, 'เพิ่มคลิป', 'Add clip'),
        child: Semantics(
          button: true,
          label: clipEditText(context, 'เพิ่มคลิป', 'Add clip'),
          excludeSemantics: true,
          child: PostDeePressFeedback(
            enabled: !_adding,
            child: Material(
              key: const ValueKey('clip-editor-add'),
              color: ClipEditStyle.button,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                side: BorderSide(color: ClipEditStyle.border),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                onTap: _adding ? null : () => unawaited(_add()),
                child: SizedBox.square(
                  dimension: _addSize,
                  child: _adding
                      ? Padding(
                          padding: const EdgeInsets.all(13),
                          child: CircularProgressIndicator(
                              strokeWidth: 2.5, color: AppTheme.accentCyanInk),
                        )
                      : Icon(Icons.add_rounded,
                          size: 28, color: AppTheme.accentCyanInk),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _piece(BuildContext context, ClipEditProject project, int index) {
    final piece = project.pieces[index];
    final source = project.sourceOf(piece);
    final pixels = _pixelsPerSecond!;
    final width = piece.durationSeconds * pixels;
    final tiles = math.max(1, (width / _tileWidth).ceil());
    final number = index + 1;
    final length = formatTrimTime(piece.durationSeconds);
    return Semantics(
      button: true,
      selected: index == _selectedIndex,
      label: clipEditText(
          context, 'คลิป $number ยาว $length', 'Clip $number, $length long'),
      excludeSemantics: true,
      onTap: () => _select(piece.id),
      child: RawGestureDetector(
        key: ValueKey('clip-editor-piece-${piece.id}'),
        behavior: HitTestBehavior.opaque,
        gestures: {
          TapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
            TapGestureRecognizer.new,
            (recognizer) => recognizer.onTap = () => _select(piece.id),
          ),
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          child: ColoredBox(
            color: ClipEditStyle.placeholder,
            child: Stack(
              children: [
                for (var tile = 0; tile < tiles; tile++)
                  Positioned(
                    left: tile * _tileWidth,
                    top: 0,
                    bottom: 0,
                    width: _tileWidth + 0.5,
                    child: _tileImage(source, piece, tile, pixels),
                  ),
                if (piece.effectiveCrop != null)
                  const Positioned(
                    right: 4,
                    bottom: 4,
                    // Drawn over the clip's frames, so white in both themes.
                    child: Icon(Icons.crop_rounded,
                        size: 14, color: ClipEditStyle.cropFrame),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tileImage(
      ClipEditSource source, ClipEditPiece piece, int tile, double pixels) {
    final seconds = math.min(piece.endSeconds,
        piece.startSeconds + (tile + 0.5) * _tileWidth / pixels);
    final still = _stillNear(source, seconds);
    if (still == null) {
      final poster = _posterFor(source);
      return poster == null
          ? const SizedBox.shrink()
          : Image(
              key: const ValueKey('clip-editor-strip-poster'),
              image: poster,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => const SizedBox.shrink());
    }
    return Image.memory(still,
        fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: 96);
  }

  /// The composer's still of the clip it opened with, for that clip only.
  ImageProvider? _posterFor(ClipEditSource source) =>
      source.id == 's0' ? _request.poster : null;

  List<Widget> _selectionFrame(BuildContext context, ClipEditProject project,
      ClipEditTimelineLayout layout, int index, double half) {
    final left = half + layout.leftOf(index);
    final width = layout.widthOf(index);
    final number = index + 1;
    final piece = project.pieces[index];
    Widget handle(bool start) {
      double edge(ClipEditProject value) => start
          ? value.pieces[index].startSeconds
          : value.pieces[index].endSeconds;
      ClipEditProject nudged(double seconds) => _trimmed(project, index,
          start: start,
          seconds: (start ? piece.startSeconds : piece.endSeconds) + seconds);
      final label = start
          ? clipEditText(
              context, 'จุดเริ่มของคลิป $number', 'Start of clip $number')
          : clipEditText(
              context, 'จุดจบของคลิป $number', 'End of clip $number');
      return Semantics(
        label: label,
        value: formatTrimTime(edge(project)),
        increasedValue: formatTrimTime(edge(nudged(0.1))),
        decreasedValue: formatTrimTime(edge(nudged(-0.1))),
        onIncrease: () => _nudgeTrim(start, 0.1),
        onDecrease: () => _nudgeTrim(start, -0.1),
        child: RawGestureDetector(
          key: ValueKey(
              start ? 'clip-editor-handle-start' : 'clip-editor-handle-end'),
          behavior: HitTestBehavior.opaque,
          gestures: {
            HorizontalDragGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                    HorizontalDragGestureRecognizer>(
              HorizontalDragGestureRecognizer.new,
              (recognizer) {
                recognizer
                  // Same slop as the strip's scroll view (the phone's own),
                  // so the handle, deeper in the hit test, wins the drag.
                  ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                  ..dragStartBehavior = DragStartBehavior.down
                  ..onStart = ((_) => _trimStarted(start))
                  ..onUpdate =
                      ((details) => _trimUpdated(start, details.delta.dx))
                  ..onEnd = ((_) => _trimEnded())
                  ..onCancel = _trimEnded;
              },
            ),
          },
          child: SizedBox(
            width: _handleWidth + 12,
            height: _stripHeight + 2 * _frameBorder,
            child: Align(
              alignment: start ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: _handleWidth,
                height: _stripHeight + 2 * _frameBorder,
                decoration: BoxDecoration(
                  color: ClipEditStyle.selection,
                  borderRadius: start
                      ? const BorderRadius.horizontal(
                          left: Radius.circular(AppTheme.radiusSm))
                      : const BorderRadius.horizontal(
                          right: Radius.circular(AppTheme.radiusSm)),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 3,
                  height: 16,
                  decoration: BoxDecoration(
                    color: ClipEditStyle.grip,
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return [
      Positioned(
        left: left,
        top: 12 - _frameBorder,
        width: width,
        height: _stripHeight + 2 * _frameBorder,
        child: const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(
                    color: ClipEditStyle.selection, width: _frameBorder),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: left - _handleWidth - 12,
        top: 12 - _frameBorder,
        child: handle(true),
      ),
      Positioned(
        left: left + width,
        top: 12 - _frameBorder,
        child: handle(false),
      ),
    ];
  }

  Widget _hint(BuildContext context) {
    final selected = _selectedIndex;
    final tapHint = clipEditText(
        context,
        'แตะคลิปในแถบเพื่อตัดหัวท้าย แยก ครอบตัด หรือลบ',
        'Tap a clip in the strip to trim, split, crop or delete it');
    final splitHint = clipEditText(
        context,
        'เลื่อนเส้นตรงกลางไปไว้บนคลิปนี้เพื่อแยก',
        'Move the middle line onto this clip to split it');
    String clipLine(int number, String length) => clipEditText(
        context, 'คลิป $number · ยาว $length', 'Clip $number · $length long');
    // One line each (owner decision 2026-12-01): the tap hint with nothing
    // selected, the clip's number and length when one is. The split hint
    // stays only while Split is unavailable, because nothing else says why.
    final String first;
    String? second;
    if (selected < 0) {
      first = tapHint;
    } else {
      final piece = _project.pieces[selected];
      first = clipLine(selected + 1, formatTrimTime(piece.durationSeconds));
      if (!_canSplit) second = splitHint;
    }
    final firstStyle = AppTheme.labelText.copyWith(
        color: selected < 0 ? ClipEditStyle.textSecondary : ClipEditStyle.text,
        fontWeight: selected < 0 ? null : FontWeight.w600);
    final secondStyle =
        AppTheme.labelText.copyWith(color: ClipEditStyle.textSecondary);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.spaceLg, AppTheme.spaceSm, AppTheme.spaceLg, 0),
      // Room for the tallest reading, so the picture above does not move
      // when a clip is selected or the play line crosses a split point.
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final selectedStyle = AppTheme.labelText.copyWith(
              color: ClipEditStyle.text, fontWeight: FontWeight.w600);
          final room = math.max(
            _centeredTextHeight(context, tapHint,
                AppTheme.labelText.copyWith(
                    color: ClipEditStyle.textSecondary), width),
            _centeredTextHeight(
                    context, clipLine(88, '8:88.8'), selectedStyle, width) +
                _hintLineGap +
                _centeredTextHeight(context, splitHint, secondStyle, width),
          );
          return ConstrainedBox(
            constraints: BoxConstraints(minWidth: width, minHeight: room),
            child: Column(
              key: const ValueKey('clip-editor-hint'),
              mainAxisSize: MainAxisSize.min,
              children: [
                PostDeeBalancedWrap(child: Text(first, textAlign: TextAlign.center, style: firstStyle)),
                if (second != null) ...[
                  const SizedBox(height: _hintLineGap),
                  PostDeeBalancedWrap(child: Text(second, textAlign: TextAlign.center, style: secondStyle)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  static const _hintLineGap = 2.0;

  Widget _tools(BuildContext context) {
    final selected = _selectedIndex;
    final tiles = <Widget>[];
    if (selected < 0) {
      // A part of a split set never takes another clip.
      if (_request.pickVideo != null && _part == null) {
        tiles.add(ClipEditToolTile(
          key: const ValueKey('clip-editor-tool-add'),
          icon: Icons.add_rounded,
          label: clipEditText(context, 'เพิ่มคลิป', 'Add clip'),
          onPressed: _adding ? null : () => unawaited(_add()),
        ));
      }
    } else {
      tiles.addAll([
        ClipEditToolTile(
          key: const ValueKey('clip-editor-tool-deselect'),
          icon: Icons.close_rounded,
          label: clipEditText(context, 'ยกเลิกการเลือก', 'Deselect'),
          onPressed: _deselect,
        ),
        ClipEditToolTile(
          key: const ValueKey('clip-editor-tool-split'),
          icon: Icons.content_cut_rounded,
          label: clipEditText(context, 'แยก', 'Split'),
          onPressed: _canSplit ? _split : null,
        ),
        ClipEditToolTile(
          key: const ValueKey('clip-editor-tool-crop'),
          icon: Icons.crop_rounded,
          label: clipEditText(context, 'ครอบตัด', 'Crop'),
          // A split set cannot crop one part.
          onPressed: _part != null ? null : () => unawaited(_crop()),
        ),
        ClipEditToolTile(
          key: const ValueKey('clip-editor-tool-delete'),
          icon: Icons.delete_outline_rounded,
          label: clipEditText(context, 'ลบ', 'Delete'),
          onPressed: _project.pieces.length > 1 ? _delete : null,
        ),
      ]);
    }
    return SizedBox(
      height: ClipEditStyle.tileHeight,
      child: Align(
        alignment: Alignment.centerLeft,
        // Narrow phones shrink the row rather than wrapping it.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                tiles[i],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _exportOverlay(BuildContext context) {
    final percent = (_exportProgress * 100).floor().clamp(0, 99);
    return ColoredBox(
      color: ClipEditStyle.scrim,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceXl),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: ClipEditStyle.tile,
              border: Border.all(color: ClipEditStyle.border),
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.spaceLg),
              child: Column(
                key: const ValueKey('clip-editor-export'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_exportFailed) ...[
                    PostDeeBalancedWrap(child: Text(
                      _exportStorageFull
                          ? clipEditText(context, deviceStorageFullMessage,
                              deviceStorageFullEnglishMessage)
                          : clipEditText(
                              context,
                              'เตรียมคลิปไม่สำเร็จ กรุณาลองใหม่',
                              'Could not prepare the clip. Please try again.'),
                      key: const ValueKey('clip-editor-export-failed'),
                      textAlign: TextAlign.center,
                      style: AppTheme.bodyStrong
                          .copyWith(color: ClipEditStyle.text),
                    )),
                    const SizedBox(height: AppTheme.spaceMd),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          key: const ValueKey('clip-editor-export-close'),
                          onPressed: _cancelExport,
                          child: PostDeeBalancedWrap(child: Text(clipEditText(context, 'ปิด', 'Close'))),
                        ),
                        const SizedBox(width: AppTheme.spaceSm),
                        TextButton(
                          key: const ValueKey('clip-editor-export-retry'),
                          onPressed: () {
                            setState(() => _exporting = false);
                            unawaited(_done());
                          },
                          child: PostDeeBalancedWrap(child: Text(
                              clipEditText(context, 'ลองใหม่', 'Try again'))),
                        ),
                      ],
                    ),
                  ] else ...[
                    PostDeeBalancedWrap(child: Text(
                      clipEditText(context, 'กำลังเตรียมคลิป $percent%',
                          'Preparing your clip $percent%'),
                      key: const ValueKey('clip-editor-export-progress'),
                      style: AppTheme.bodyStrong
                          .copyWith(color: ClipEditStyle.text),
                    )),
                    const SizedBox(height: AppTheme.spaceSm),
                    SizedBox(
                      width: 220,
                      child: LinearProgressIndicator(
                        value: _exportProgress <= 0 ? null : _exportProgress,
                        color: AppTheme.accent,
                        backgroundColor: AppTheme.track,
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: AppTheme.spaceSm),
                    PostDeeBalancedWrap(child: Text(
                      clipEditText(context, 'เปิดแอปไว้ระหว่างนี้',
                          'Keep the app open meanwhile'),
                      style: AppTheme.captionText
                          .copyWith(color: ClipEditStyle.textSecondary),
                    )),
                    const SizedBox(height: AppTheme.spaceXs),
                    TextButton(
                      key: const ValueKey('clip-editor-export-cancel'),
                      onPressed: _cancelExport,
                      child: PostDeeBalancedWrap(child: Text(clipEditText(context, 'ยกเลิก', 'Cancel'))),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows [crop] of a picture whose full frame has [aspectRatio], scaled to
/// fit the space it gets.
class _CroppedPicture extends StatelessWidget {
  const _CroppedPicture({
    required this.aspectRatio,
    required this.crop,
    required this.child,
  });

  final double aspectRatio;
  final ClipEditCrop? crop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const fullWidth = 1000.0;
    final fullHeight = fullWidth / (aspectRatio > 0 ? aspectRatio : 9 / 16);
    final keep = crop;
    final width = fullWidth * (keep?.width ?? 1);
    final height = fullHeight * (keep?.height ?? 1);
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: width,
        height: height,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: fullWidth,
            maxWidth: fullWidth,
            minHeight: fullHeight,
            maxHeight: fullHeight,
            child: Transform.translate(
              offset: Offset(-fullWidth * (keep?.left ?? 0),
                  -fullHeight * (keep?.top ?? 0)),
              child:
                  SizedBox(width: fullWidth, height: fullHeight, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Time marks along the controls row, moving with the strip.
class _RulerPainter extends CustomPainter {
  _RulerPainter({
    required this.layout,
    required this.offset,
    required this.textStyle,
    this.leftInset = 0,
    this.rightInset = 0,
  });

  final ClipEditTimelineLayout layout;
  final double offset;
  final TextStyle textStyle;

  /// Marks are drawn only when they fit wholly between these insets.
  final double leftInset;
  final double rightInset;

  static const _steps = [1, 2, 5, 10, 15, 30, 60, 120, 300, 600];

  @override
  void paint(Canvas canvas, Size size) {
    final pixels = layout.pixelsPerSecond;
    final step = _steps.firstWhere((step) => step * pixels >= 64,
        orElse: () => _steps.last);
    final total = layout.project.durationSeconds;
    final middle = size.width / 2;
    for (var half = 0; half * step / 2 <= total; half++) {
      final seconds = half * step / 2;
      final x = middle + layout.offsetOf(seconds) - offset;
      if (x < -40 || x > size.width + 40) continue;
      final text = half.isEven ? formatTrimClock(seconds) : '·';
      final painter = TextPainter(
        text: TextSpan(text: text, style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final left = x - painter.width / 2;
      if (left < leftInset || left + painter.width > size.width - rightInset) {
        continue;
      }
      painter.paint(canvas, Offset(left, (size.height - painter.height) / 2));
    }
  }

  @override
  bool shouldRepaint(_RulerPainter oldDelegate) =>
      oldDelegate.offset != offset ||
      oldDelegate.leftInset != leftInset ||
      oldDelegate.rightInset != rightInset ||
      oldDelegate.layout.contentWidth != layout.contentWidth ||
      oldDelegate.layout.pixelsPerSecond != layout.pixelsPerSecond;
}
