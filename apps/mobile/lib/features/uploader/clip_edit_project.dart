import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// The shortest piece the clip editor keeps. A trim stops here, and a split
/// closer than this to a piece's edge is refused.
const clipEditMinPieceSeconds = 0.5;

/// How far a piece may differ from its whole source and still count as the
/// untouched clip (a few frames of rounding from the player and probes).
const clipEditWholeSourceSlackSeconds = 0.05;

/// One video file added to the clip editor. [width] and [height] are the
/// upright size the seller sees, when known.
@immutable
class ClipEditSource {
  const ClipEditSource({
    required this.id,
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.durationSeconds,
    this.width,
    this.height,
  });

  /// Stable within one project; the same file added twice gets two ids.
  final String id;
  final String path;
  final String name;
  final int sizeBytes;
  final double durationSeconds;
  final int? width;
  final int? height;

  bool get hasSize => (width ?? 0) > 0 && (height ?? 0) > 0;

  @override
  bool operator ==(Object other) =>
      other is ClipEditSource &&
      other.id == id &&
      other.path == path &&
      other.name == name &&
      other.sizeBytes == sizeBytes &&
      other.durationSeconds == durationSeconds &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode =>
      Object.hash(id, path, name, sizeBytes, durationSeconds, width, height);
}

/// The frame shapes offered on the crop screen.
enum ClipCropRatio {
  /// 9:16, full-screen vertical.
  portrait9x16(9, 16),

  /// 4:5.
  portrait4x5(4, 5),

  /// 1:1.
  square(1, 1),

  /// The whole frame: no crop.
  original(0, 0);

  const ClipCropRatio(this.width, this.height);

  /// The shape's width and height; both 0 for [original].
  final int width;
  final int height;
}

/// The part of a piece's frame to keep, as fractions (0 to 1) of the upright
/// frame: [left] and [top] are where it starts, [width] and [height] how much
/// it covers.
@immutable
class ClipEditCrop {
  const ClipEditCrop({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.ratio,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  /// The shape chosen on the crop screen; null for a free crop.
  final ClipCropRatio? ratio;

  static const _epsilon = 0.001;

  /// Covers the whole frame, so nothing is cut.
  bool get isFull =>
      left <= _epsilon &&
      top <= _epsilon &&
      width >= 1 - _epsilon &&
      height >= 1 - _epsilon;

  /// Inside the frame and not empty.
  bool get isValid =>
      left.isFinite &&
      top.isFinite &&
      width.isFinite &&
      height.isFinite &&
      left >= -_epsilon &&
      top >= -_epsilon &&
      width > 0.01 &&
      height > 0.01 &&
      left + width <= 1 + _epsilon &&
      top + height <= 1 + _epsilon;

  @override
  bool operator ==(Object other) =>
      other is ClipEditCrop &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height &&
      other.ratio == ratio;

  @override
  int get hashCode => Object.hash(left, top, width, height, ratio);

  @override
  String toString() =>
      'ClipEditCrop($left, $top, $width x $height, ${ratio?.name})';
}

/// One piece on the timeline: [startSeconds] to [endSeconds] of a source,
/// optionally cropped.
@immutable
class ClipEditPiece {
  const ClipEditPiece({
    required this.id,
    required this.sourceId,
    required this.startSeconds,
    required this.endSeconds,
    this.crop,
  });

  /// Stable across edits of this piece, so selection and stills follow it.
  final String id;
  final String sourceId;
  final double startSeconds;
  final double endSeconds;

  /// Null or [ClipEditCrop.isFull] keeps the whole frame.
  final ClipEditCrop? crop;

  double get durationSeconds => math.max(0, endSeconds - startSeconds);

  /// The crop that actually cuts something, or null.
  ClipEditCrop? get effectiveCrop => crop == null || crop!.isFull ? null : crop;

  ClipEditPiece copyWith({
    String? id,
    double? startSeconds,
    double? endSeconds,
    ClipEditCrop? crop,
    bool clearCrop = false,
  }) =>
      ClipEditPiece(
        id: id ?? this.id,
        sourceId: sourceId,
        startSeconds: startSeconds ?? this.startSeconds,
        endSeconds: endSeconds ?? this.endSeconds,
        crop: clearCrop ? null : (crop ?? this.crop),
      );

  @override
  bool operator ==(Object other) =>
      other is ClipEditPiece &&
      other.id == id &&
      other.sourceId == sourceId &&
      other.startSeconds == startSeconds &&
      other.endSeconds == endSeconds &&
      other.crop == crop;

  @override
  int get hashCode => Object.hash(id, sourceId, startSeconds, endSeconds, crop);

  @override
  String toString() =>
      'ClipEditPiece($id, $sourceId, $startSeconds-$endSeconds, $crop)';
}

/// Where a timeline time falls: the piece [index] and the time inside it
/// from the piece's own start.
typedef ClipEditPosition = ({int index, double offsetSeconds});

/// The seller's edit: pieces played one after another. Every change returns
/// a new project, so the editor keeps them for undo and redo.
@immutable
class ClipEditProject {
  ClipEditProject({
    required List<ClipEditSource> sources,
    required List<ClipEditPiece> pieces,
    this.nextId = 0,
  })  : sources = List.unmodifiable(sources),
        pieces = List.unmodifiable(pieces) {
    assert(pieces.isNotEmpty, 'A project keeps at least one piece');
    assert(pieces.every((piece) => sources.any((s) => s.id == piece.sourceId)),
        'Every piece needs its source');
  }

  /// A project holding [source] whole.
  factory ClipEditProject.single(ClipEditSource source) => ClipEditProject(
        sources: [source],
        pieces: [
          ClipEditPiece(
            id: 'p0',
            sourceId: source.id,
            startSeconds: 0,
            endSeconds: source.durationSeconds,
          ),
        ],
        nextId: 1,
      );

  final List<ClipEditSource> sources;
  final List<ClipEditPiece> pieces;

  /// The number the next new piece or source id uses.
  final int nextId;

  ClipEditSource sourceOf(ClipEditPiece piece) =>
      sources.firstWhere((source) => source.id == piece.sourceId);

  /// The whole edit's length.
  double get durationSeconds =>
      pieces.fold(0.0, (sum, piece) => sum + piece.durationSeconds);

  /// Where piece [index] starts on the timeline.
  double startOf(int index) {
    var start = 0.0;
    for (var i = 0; i < index && i < pieces.length; i++) {
      start += pieces[i].durationSeconds;
    }
    return start;
  }

  int indexOfPiece(String pieceId) =>
      pieces.indexWhere((piece) => piece.id == pieceId);

  /// The piece playing at [timelineSeconds] (clamped to the edit). A time on
  /// the line between two pieces belongs to the later one, except at the
  /// very end, which belongs to the last piece.
  ClipEditPosition positionAt(double timelineSeconds) {
    final total = durationSeconds;
    final time = timelineSeconds.isFinite
        ? timelineSeconds.clamp(0.0, total).toDouble()
        : 0.0;
    var start = 0.0;
    for (var i = 0; i < pieces.length; i++) {
      final end = start + pieces[i].durationSeconds;
      if (time < end || i == pieces.length - 1) {
        return (
          index: i,
          offsetSeconds:
              (time - start).clamp(0.0, pieces[i].durationSeconds).toDouble(),
        );
      }
      start = end;
    }
    return (index: 0, offsetSeconds: 0);
  }

  /// Nothing was changed: one piece holding its only source whole, with no
  /// crop. The original file can then be used as it is.
  bool get isOriginal {
    if (sources.length != 1 || pieces.length != 1) return false;
    final piece = pieces.single;
    final source = sources.single;
    return piece.effectiveCrop == null &&
        piece.startSeconds <= clipEditWholeSourceSlackSeconds &&
        piece.endSeconds >=
            source.durationSeconds - clipEditWholeSourceSlackSeconds;
  }

  /// The upright shape of the finished video: the first piece's frame after
  /// its crop. Every other piece is fitted inside it. Null when the first
  /// source's size is unknown.
  ({double width, double height})? get canvasSize {
    final first = pieces.first;
    final source = sourceOf(first);
    if (!source.hasSize) return null;
    final crop = first.effectiveCrop;
    return (
      width: source.width! * (crop?.width ?? 1),
      height: source.height! * (crop?.height ?? 1),
    );
  }

  /// Width divided by height of [canvasSize]; 9:16 when unknown.
  double get canvasAspectRatio {
    final size = canvasSize;
    if (size == null || size.width <= 0 || size.height <= 0) return 9 / 16;
    return size.width / size.height;
  }

  ClipEditProject _with(List<ClipEditPiece> pieces,
          {List<ClipEditSource>? sources, int? nextId}) =>
      ClipEditProject(
        sources: sources ?? this.sources,
        pieces: pieces,
        nextId: nextId ?? this.nextId,
      );

  /// Adds [source] whole at the end. Its id is replaced with a new one.
  ClipEditProject addSource(ClipEditSource source) {
    final sourceId = 's$nextId';
    final added = ClipEditSource(
      id: sourceId,
      path: source.path,
      name: source.name,
      sizeBytes: source.sizeBytes,
      durationSeconds: source.durationSeconds,
      width: source.width,
      height: source.height,
    );
    return _with(
      [
        ...pieces,
        ClipEditPiece(
          id: 'p${nextId + 1}',
          sourceId: sourceId,
          startSeconds: 0,
          endSeconds: source.durationSeconds,
        ),
      ],
      sources: [...sources, added],
      nextId: nextId + 2,
    );
  }

  /// Moves piece [index]'s start to [startSeconds] of its source, kept
  /// between the source's start and [clipEditMinPieceSeconds] before its end.
  ClipEditProject trimStart(int index, double startSeconds) {
    final piece = pieces[index];
    final highest = math.max(0.0, piece.endSeconds - clipEditMinPieceSeconds);
    final start = startSeconds.isFinite
        ? startSeconds.clamp(0.0, highest).toDouble()
        : piece.startSeconds;
    if (start == piece.startSeconds) return this;
    return _replace(index, piece.copyWith(startSeconds: start));
  }

  /// Moves piece [index]'s end to [endSeconds] of its source, kept between
  /// [clipEditMinPieceSeconds] after its start and the source's end.
  ClipEditProject trimEnd(int index, double endSeconds) {
    final piece = pieces[index];
    final sourceEnd = sourceOf(piece).durationSeconds;
    final lowest =
        math.min(sourceEnd, piece.startSeconds + clipEditMinPieceSeconds);
    final end = endSeconds.isFinite
        ? endSeconds.clamp(lowest, sourceEnd).toDouble()
        : piece.endSeconds;
    if (end == piece.endSeconds) return this;
    return _replace(index, piece.copyWith(endSeconds: end));
  }

  /// Cuts the piece under [timelineSeconds] in two there. Null when the cut
  /// would leave a piece shorter than [clipEditMinPieceSeconds]. The second
  /// piece gets a new id and keeps the crop.
  ClipEditProject? splitAt(double timelineSeconds) {
    final position = positionAt(timelineSeconds);
    final piece = pieces[position.index];
    final offset = position.offsetSeconds;
    if (offset < clipEditMinPieceSeconds ||
        piece.durationSeconds - offset < clipEditMinPieceSeconds) {
      return null;
    }
    final cut = piece.startSeconds + offset;
    final next = [...pieces];
    next[position.index] = piece.copyWith(endSeconds: cut);
    next.insert(
      position.index + 1,
      piece.copyWith(id: 'p$nextId', startSeconds: cut),
    );
    return _with(next, nextId: nextId + 1);
  }

  /// Removes piece [index]. The last piece cannot be removed: returns this.
  /// A source no piece uses any more is dropped.
  ClipEditProject remove(int index) {
    if (pieces.length < 2 || index < 0 || index >= pieces.length) return this;
    final next = [...pieces]..removeAt(index);
    final used = {for (final piece in next) piece.sourceId};
    return _with(
      next,
      sources: [
        for (final source in sources)
          if (used.contains(source.id)) source,
      ],
    );
  }

  /// Sets piece [index]'s crop; null or a full crop keeps the whole frame.
  ClipEditProject withCrop(int index, ClipEditCrop? crop) {
    final piece = pieces[index];
    final next = crop == null || crop.isFull
        ? piece.copyWith(clearCrop: true)
        : piece.copyWith(crop: crop);
    if (next == piece) return this;
    return _replace(index, next);
  }

  ClipEditProject _replace(int index, ClipEditPiece piece) {
    final next = [...pieces];
    next[index] = piece;
    return _with(next);
  }

  @override
  bool operator ==(Object other) =>
      other is ClipEditProject &&
      other.nextId == nextId &&
      listEquals(other.sources, sources) &&
      listEquals(other.pieces, pieces);

  @override
  int get hashCode =>
      Object.hash(nextId, Object.hashAll(sources), Object.hashAll(pieces));
}

/// Undo and redo over whole projects.
class ClipEditHistory {
  ClipEditHistory(ClipEditProject initial) : _past = [initial];

  final List<ClipEditProject> _past;
  final List<ClipEditProject> _future = [];

  ClipEditProject get current => _past.last;
  bool get canUndo => _past.length > 1;
  bool get canRedo => _future.isNotEmpty;

  /// Something changed since the editor opened.
  bool get changed => _past.length > 1;

  /// Records [next] as the newest edit; redo is cleared. An unchanged
  /// project is ignored.
  void push(ClipEditProject next) {
    if (next == current) return;
    _past.add(next);
    _future.clear();
  }

  /// Returns the project after undoing, or null when there is nothing to undo.
  ClipEditProject? undo() {
    if (!canUndo) return null;
    _future.add(_past.removeLast());
    return current;
  }

  ClipEditProject? redo() {
    if (!canRedo) return null;
    _past.add(_future.removeLast());
    return current;
  }
}
