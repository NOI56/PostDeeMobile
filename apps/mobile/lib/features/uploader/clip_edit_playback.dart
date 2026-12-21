import 'dart:async';
import 'dart:io';

import 'package:video_player/video_player.dart';

import 'clip_edit_project.dart';
import 'preview_video_decoder.dart';

// Playing an edit piece by piece in the clip editor.
//
// Owner, 2026-12-22: playing across a cut in the editor hitched a little,
// while the finished clip played smoothly. The editor sought at every seam,
// a tenth of a second late (the player reports its position ten times a
// second), even where the next piece carries straight on in the same clip,
// so the picture stepped back and waited for the seek. Now a seam a split
// left plays straight through, and before any other seam the next piece's
// player waits at its start, so playing moves over to it on the frame the
// seam is due.

/// How far apart, in seconds of their clip, two pieces may meet and still
/// play straight through. A split leaves none.
const clipEditSeamSlackSeconds = 0.001;

/// How early before a piece's end playing moves to a piece that needs
/// another player or a seek. A frame cut short is not seen; a frame of what
/// was cut away is.
const clipEditSwitchLeadSeconds = 0.04;

/// Whether [next] carries straight on from [piece] in the same clip, so the
/// player keeps playing across their seam.
bool clipEditPiecesFlow(ClipEditPiece piece, ClipEditPiece next) =>
    piece.sourceId == next.sourceId &&
    (next.startSeconds - piece.endSeconds).abs() <= clipEditSeamSlackSeconds;

/// Where playing is once the player of piece [index] is at [sourceSeconds]
/// of its clip: still in piece [ClipEditPlayStep.index] (a later one when it
/// played on across seams), or due to [ClipEditPlayStep.jump] to the start
/// of that piece, or at the [ClipEditPlayStep.end] of the edit.
typedef ClipEditPlayStep = ({int index, bool jump, bool end});

ClipEditPlayStep clipEditPlayStep(
    ClipEditProject project, int index, double sourceSeconds) {
  final pieces = project.pieces;
  var i = index.clamp(0, pieces.length - 1);
  while (true) {
    final piece = pieces[i];
    final last = i == pieces.length - 1;
    if (!last && clipEditPiecesFlow(piece, pieces[i + 1])) {
      if (sourceSeconds < piece.endSeconds) {
        return (index: i, jump: false, end: false);
      }
      i++;
      continue;
    }
    if (sourceSeconds < piece.endSeconds - clipEditSwitchLeadSeconds) {
      return (index: i, jump: false, end: false);
    }
    return last
        ? (index: i, jump: false, end: true)
        : (index: i + 1, jump: true, end: false);
  }
}

/// The first piece after [index] that playing cannot reach by playing on:
/// it needs another player or a seek. Null when playing on reaches the end.
int? clipEditNextJump(ClipEditProject project, int index) {
  final pieces = project.pieces;
  for (var i = index < 0 ? 0 : index; i < pieces.length - 1; i++) {
    if (!clipEditPiecesFlow(pieces[i], pieces[i + 1])) return i + 1;
  }
  return null;
}

/// A second player for the clip playing, so its next piece can wait at its
/// start while a cut-out part between them is skipped.
///
/// One at a time, made only while the edit plays and let go when it stops,
/// so a phone holds one player more than before while playing, and none
/// more while the edit is paused.
class ClipEditSparePlayers {
  ClipEditSparePlayers({
    required this.create,
    required this.isActive,
    required this.onTick,
    this.loadLimit = const Duration(seconds: 15),
  });

  /// Makes a player for a clip file.
  final VideoPlayerController Function(File file) create;

  /// False once the editor has closed or another account signed in.
  final bool Function() isActive;

  /// Called with the clip's id whenever a spare player's state changes, as
  /// for the clip's own player.
  final void Function(String sourceId) onTick;

  final Duration loadLimit;

  final _spares = <String, VideoPlayerController>{};
  final _loads = <String, Future<VideoPlayerController?>>{};
  final _failed = <String>{};
  final _confirmed = Set<VideoPlayerController>.identity();

  /// The clip whose spare is wanted; null once playing has stopped. A spare
  /// that opens for another clip is let go.
  String? _wanted;

  /// Whether [player] is the spare of [sourceId].
  bool holds(String sourceId, VideoPlayerController player) =>
      identical(_spares[sourceId], player);

  /// The spare player of [source], made and opened when it has none; the
  /// spare of any other clip is let go. Null when one cannot be made, or an
  /// earlier one showed the clip worse (see [confirm]).
  Future<VideoPlayerController?> spareFor(ClipEditSource source) {
    _wanted = source.id;
    for (final id in _spares.keys.where((id) => id != source.id).toList()) {
      drop(id);
    }
    final existing = _spares[source.id];
    if (existing != null) return Future.value(existing);
    if (_failed.contains(source.id)) return Future.value();
    // A block body: an arrow would hand whenComplete the removed load itself
    // to wait for, and the load would never finish.
    return _loads[source.id] ??= _load(source).whenComplete(() {
      _loads.remove(source.id);
    });
  }

  Future<VideoPlayerController?> _load(ClipEditSource source) async {
    VideoPlayerController player;
    try {
      player = create(File(source.path));
    } catch (_) {
      _failed.add(source.id);
      return null;
    }
    var keep = false;
    try {
      await player.initialize().timeout(loadLimit);
      if (_wanted != source.id || !isActive()) return null;
      player.addListener(() => onTick(source.id));
      _spares[source.id] = player;
      keep = true;
      return player;
    } catch (_) {
      _failed.add(source.id);
      return null;
    } finally {
      if (!keep) unawaited(player.dispose().catchError((_) {}));
    }
  }

  /// Whether the spare [spare] of [sourceId], once it has drawn a picture,
  /// shows the clip as well as the clip's own player [main]. On a phone that
  /// reports its decoders, a spare drawn in software while [main] uses the
  /// video chip would play on slowly after the seam (a phone with no chip
  /// left for a second player), and a decoder the phone does not report
  /// cannot be trusted either. Such a spare is let go, and the clip gets no
  /// other: its seams seek as before.
  Future<bool> confirm(String sourceId, VideoPlayerController spare,
      {VideoPlayerController? main}) async {
    if (_confirmed.contains(spare)) return true;
    final worse = await _drawsWorse(spare, main);
    if (!holds(sourceId, spare)) return false;
    if (!worse) {
      _confirmed.add(spare);
      return true;
    }
    _failed.add(sourceId);
    drop(sourceId);
    return false;
  }

  static Future<bool> _drawsWorse(
      VideoPlayerController spare, VideoPlayerController? main) async {
    final read = previewVideoDecoderReader;
    if (read == null) return false;
    final spareDecoder = await read(spare);
    if (spareDecoder == null) return true;
    if (!spareDecoder.software) return false;
    final mainDecoder = main == null ? null : await read(main);
    return !(mainDecoder?.software ?? false);
  }

  /// The spare of [sourceId] takes over from [player], the clip's own player
  /// until now, which becomes the spare. Returns the spare that took over,
  /// or null when there is none.
  VideoPlayerController? swap(String sourceId, VideoPlayerController player) {
    final spare = _spares[sourceId];
    if (spare == null || identical(spare, player)) return null;
    _spares[sourceId] = player;
    return spare;
  }

  /// Every spare, to pause them all.
  Iterable<VideoPlayerController> get players => _spares.values;

  /// Lets go of the spare of [sourceId], when the clip's own player goes.
  void drop(String sourceId) {
    if (_wanted == sourceId) _wanted = null;
    final player = _spares.remove(sourceId);
    if (player == null) return;
    _confirmed.remove(player);
    unawaited(player.dispose().catchError((_) {}));
  }

  /// Lets go of every spare, when playing stops or the editor closes. A
  /// spare still opening is let go once it opens, unless playing wants it
  /// again by then. A clip whose spare could not be made is not tried again.
  void dropAll() {
    _wanted = null;
    for (final player in _spares.values) {
      unawaited(player.dispose().catchError((_) {}));
    }
    _spares.clear();
    _confirmed.clear();
  }
}
