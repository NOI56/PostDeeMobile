import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_spring_motion.dart';
import 'clip_split_progress_art.dart' show clipSplitQuietAlpha;

// The picture above the clip-set sending status: one upright tile per clip
// in the set, in the set's order, on one mint ground. It is the sibling of
// [ClipSplitProgressArt] and moves only when a real progress report or a real
// acceptance arrives; screen readers skip it because the status line below
// carries the meaning.

/// Where the tiles of [count] clips go in a row [width] wide whose tiles are
/// [tileHeight] tall.
@immutable
class ClipGroupSendGeometry {
  const ClipGroupSendGeometry({
    required this.tileWidth,
    required this.gap,
    required this.start,
  });

  /// Width of one tile.
  final double tileWidth;

  /// Empty space between two tiles.
  final double gap;

  /// Left edge of the first tile; a short row is centred.
  final double start;

  /// How far the active tile's ring reaches beside the tile: the full
  /// [ClipGroupSendArt.ringOutset] when the gap allows it, otherwise half the
  /// gap, so a ring never paints over a neighbour.
  double get ringSide =>
      math.min(ClipGroupSendArt.ringOutset, gap / 2).toDouble();

  /// Left edge of tile [index].
  double left(int index) => start + index * (tileWidth + gap);
}

/// Lays out [count] tiles in one row. A few clips keep the upright tile
/// shape ([ClipGroupSendArt.tileAspect]) with a roomy gap and are centred;
/// a long set shrinks the tiles and the gap together so the whole set still
/// fits in one row, with tiles no narrower than [ClipGroupSendArt.minTileWidth]
/// while the row has room for that.
ClipGroupSendGeometry clipGroupSendGeometry(
    double width, double tileHeight, int count) {
  final n = math.max(1, count);
  final w = math.max(0.0, width);
  final maxTile = tileHeight * ClipGroupSendArt.tileAspect;
  const roomyGap = ClipGroupSendArt.roomyGap;
  final natural = n * maxTile + (n - 1) * roomyGap;
  if (natural <= w) {
    return ClipGroupSendGeometry(
        tileWidth: maxTile, gap: n > 1 ? roomyGap : 0, start: (w - natural) / 2);
  }
  var gap = n > 1 ? (w / n * 0.25).clamp(1.0, roomyGap).toDouble() : 0.0;
  var tile = (w - gap * (n - 1)) / n;
  if (tile < ClipGroupSendArt.minTileWidth) {
    tile = math.min(ClipGroupSendArt.minTileWidth, w / n);
    gap = n > 1 ? math.max(0.0, (w - tile * n) / (n - 1)) : 0.0;
  }
  return ClipGroupSendGeometry(tileWidth: tile, gap: gap, start: 0);
}

/// The clip-set sending picture.
///
/// - A clip in [acceptedIds] is a solid action-green tile with a white check.
///   The check pops once ([PostDeeSpringPop]) when that clip turns accepted
///   while the picture is mounted; clips already accepted when it was first
///   built (a resumed set) show the settled check.
/// - The clip in [activeId] has an accent ring and fills from the bottom to
///   [fraction], springing with [PostDeeSprings.soft] toward each reported
///   value and never past it. A null [fraction] (a step with no measured
///   progress) keeps the tile still at the last value reported for that clip,
///   or empty.
/// - Every other clip is the quiet tile tone of [ClipSplitProgressArt].
///
/// The box has a fixed [height] and fills the width it is given. At rest, and
/// whenever motion is not allowed, nothing is scheduled.
class ClipGroupSendArt extends StatefulWidget {
  const ClipGroupSendArt({
    super.key,
    required this.clipIds,
    required this.acceptedIds,
    this.activeId,
    this.fraction,
  });

  /// The set's clips, in the set's order.
  final List<String> clipIds;
  final Set<String> acceptedIds;
  final String? activeId;
  final double? fraction;

  /// Height of the picture.
  static const height = 76.0;

  /// Tile width as a share of its height when there is room.
  static const tileAspect = 0.6;

  /// Gap between tiles when there is room.
  static const roomyGap = AppTheme.spaceSm + 2;

  /// Narrowest tile a long set shrinks to.
  static const minTileWidth = 2.0;

  /// How far the active ring reaches outside its tile (ring plus its gap).
  static const ringOutset = AppTheme.spaceXs;

  /// Narrowest tile that still shows its check.
  static const checkMinTileWidth = AppTheme.spaceMd;

  /// Key of the picture's fixed box (the mint ground).
  static const artKey = ValueKey('clip-group-send-art');

  /// Key of the tile for clip [index] in the set's order.
  static Key tileKey(int index) => ValueKey('clip-group-send-art-tile-$index');

  /// Key of the check on the tile for clip [index].
  static Key checkKey(int index) =>
      ValueKey('clip-group-send-art-check-$index');

  @override
  State<ClipGroupSendArt> createState() => _ClipGroupSendArtState();
}

class _ClipGroupSendArtState extends State<ClipGroupSendArt> {
  /// Clips accepted before this picture was built: their checks never pop.
  late final Set<String> _acceptedAtMount;
  String? _activeId;
  double _activeFill = 0;

  @override
  void initState() {
    super.initState();
    _acceptedAtMount = {...widget.acceptedIds};
    _track();
  }

  @override
  void didUpdateWidget(covariant ClipGroupSendArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    _track();
  }

  /// Holds the last fill reported for the active clip, so a step without a
  /// measured value never empties it again.
  void _track() {
    final active = _active;
    final reported = widget.fraction;
    final value = reported != null && reported.isFinite
        ? reported.clamp(0.0, 1.0).toDouble()
        : null;
    if (active != _activeId) {
      _activeId = active;
      _activeFill = value ?? 0;
    } else if (value != null) {
      _activeFill = value;
    }
  }

  String? get _active {
    final id = widget.activeId;
    if (id == null ||
        widget.acceptedIds.contains(id) ||
        !widget.clipIds.contains(id)) {
      return null;
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    const pad = AppTheme.spaceSm;
    const inner = ClipGroupSendArt.height - 2 * pad;
    const tileHeight = inner - 2 * ClipGroupSendArt.ringOutset;
    final ids = widget.clipIds;
    final fractionKnown =
        widget.fraction != null && widget.fraction!.isFinite;
    return ExcludeSemantics(
      child: Container(
        key: ClipGroupSendArt.artKey,
        height: ClipGroupSendArt.height,
        width: double.infinity,
        padding: const EdgeInsets.all(pad),
        decoration: BoxDecoration(
          color: AppTheme.mint,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: LayoutBuilder(builder: (context, constraints) {
          final geometry =
              clipGroupSendGeometry(constraints.maxWidth, tileHeight, ids.length);
          final showCheck =
              geometry.tileWidth >= ClipGroupSendArt.checkMinTileWidth;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < ids.length; i++)
                Positioned(
                  key: ValueKey(ids[i]),
                  left: geometry.left(i),
                  top: ClipGroupSendArt.ringOutset,
                  width: geometry.tileWidth,
                  height: tileHeight,
                  child: _tile(i, ids[i], geometry, showCheck, fractionKnown),
                ),
            ],
          );
        }),
      ),
    );
  }

  Widget _tile(int index, String id, ClipGroupSendGeometry geometry,
      bool showCheck, bool fractionKnown) {
    if (widget.acceptedIds.contains(id)) {
      return ClipGroupSendTile(
        key: ClipGroupSendArt.tileKey(index),
        fill: 1,
        accepted: true,
        ringSide: geometry.ringSide,
        child: showCheck
            ? Center(
                child: PostDeeSpringPop(
                  animate: !_acceptedAtMount.contains(id),
                  child: Icon(
                    Icons.check_rounded,
                    key: ClipGroupSendArt.checkKey(index),
                    size: math.min(AppTheme.spaceLg + 2,
                        geometry.tileWidth * 0.6),
                    color: AppTheme.onDarkPrimary,
                  ),
                ),
              )
            : null,
      );
    }
    if (id == _activeId) {
      final target = _activeFill;
      return PostDeeSpringValue(
        key: ValueKey('clip-group-send-art-fill-$id'),
        target: target,
        spring: PostDeeSprings.soft,
        // A step without a measured value leaves the indeterminate bar as
        // the one moving indicator.
        animate: fractionKnown,
        builder: (context, value, _) => ClipGroupSendTile(
          key: ClipGroupSendArt.tileKey(index),
          fill: math.max(0.0, math.min(value, target)),
          active: true,
          ringSide: geometry.ringSide,
        ),
      );
    }
    return ClipGroupSendTile(
      key: ClipGroupSendArt.tileKey(index),
      fill: 0,
      ringSide: geometry.ringSide,
    );
  }
}

/// One tile of [ClipGroupSendArt]: quiet action green, filled with solid
/// action green from the bottom by [fill] (0..1), solid when [accepted], and
/// ringed in the accent colour when [active]. The ring sits in the gap
/// around the tile, [ringSide] beside it and [ClipGroupSendArt.ringOutset]
/// above and below.
class ClipGroupSendTile extends StatelessWidget {
  const ClipGroupSendTile({
    super.key,
    required this.fill,
    required this.ringSide,
    this.accepted = false,
    this.active = false,
    this.child,
  });

  final double fill;
  final double ringSide;
  final bool accepted;
  final bool active;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _TilePainter(
          fill: accepted ? 1 : fill.clamp(0.0, 1.0).toDouble(),
          ringSide: active ? ringSide : 0,
          ground: AppTheme.actionBackground
              .withValues(alpha: clipSplitQuietAlpha),
          ink: AppTheme.actionBackground,
          ring: AppTheme.accent,
        ),
        child: child,
      );
}

class _TilePainter extends CustomPainter {
  _TilePainter({
    required this.fill,
    required this.ringSide,
    required this.ground,
    required this.ink,
    required this.ring,
  });

  final double fill;

  /// Zero draws no ring.
  final double ringSide;
  final Color ground;
  final Color ink;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final radius =
        math.min(AppTheme.radiusSm, math.min(size.width, size.height) / 2);
    final rect = Offset.zero & size;
    if (ringSide > 0) {
      const outV = ClipGroupSendArt.ringOutset;
      const inV = outV / 2;
      final outH = ringSide;
      final inH = ringSide / 2;
      canvas.drawDRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTRB(-outH, -outV, size.width + outH, size.height + outV),
            Radius.elliptical(radius + outH, radius + outV)),
        RRect.fromRectAndRadius(
            Rect.fromLTRB(-inH, -inV, size.width + inH, size.height + inV),
            Radius.elliptical(radius + inH, radius + inV)),
        Paint()..color = ring,
      );
    }
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    if (fill >= 1) {
      canvas.drawRRect(shape, Paint()..color = ink);
      return;
    }
    canvas.drawRRect(shape, Paint()..color = ground);
    if (fill <= 0) return;
    final top = size.height * (1 - fill);
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawRect(
          Rect.fromLTRB(0, top, size.width, size.height), Paint()..color = ink)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _TilePainter oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.ringSide != ringSide ||
      oldDelegate.ground != ground ||
      oldDelegate.ink != ink ||
      oldDelegate.ring != ring;
}
