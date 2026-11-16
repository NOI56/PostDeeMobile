import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_spring_motion.dart';
import 'clip_split_progress.dart';

// The picture above the clip-set preparation bar: the seller's long clip on
// top and, below it, the parts being cut from it. It is driven only by the
// reported [ClipSplitProgressState]; nothing moves unless a real progress
// value arrives, and it is hidden from screen readers because the status line
// below it carries the meaning.

/// How many pieces the picture shows: one per cut part, or one whole piece
/// when the plan only copies the full-length clip.
int clipSplitArtPieceCount(ClipSplitProgressState state) =>
    math.max(1, state.encodedParts);

/// How far along the pieces the reported progress is, in pieces.
///
/// Finished parts plus the share of the part being cut, never past the last
/// piece. A plan with nothing to cut is one whole, solid piece.
double clipSplitArtPosition(ClipSplitProgressState state) {
  if (state.encodedParts <= 0) return 1;
  return (state.completedParts + state.partFraction.clamp(0.0, 1.0))
      .clamp(0.0, state.encodedParts.toDouble())
      .toDouble();
}

/// Fill of piece [index] (0..1) at [position].
double clipSplitPieceFill(double position, int index) =>
    (position - index).clamp(0.0, 1.0).toDouble();

/// Played share of the long clip's scrubber at [position] of [pieces].
double clipSplitSourcePlayed(double position, int pieces) =>
    (position / math.max(1, pieces)).clamp(0.0, 1.0).toDouble();

/// Opacity of action green on a piece not reached yet, on the mint ground.
const clipSplitQuietAlpha = 0.24;

/// Gap between the long clip and the row of pieces.
const _sourceToPiecesGap = AppTheme.spaceXs + 2;

/// Height of the row of pieces as a share of the ground's inner height.
const _piecesShare = 0.34;

/// The clip-split picture: one mint ground holding the long source clip (a
/// solid action-green bar with a white play mark and a flat scrubber) and,
/// under it, one tile per part, each below its own stretch of the clip.
///
/// One scalar, the position, drives the scrubber and every tile. A newly
/// reported position springs in with [PostDeeSprings.soft] so the fill
/// glides; the shown value is never ahead of the reported one and at rest it
/// is exactly that value. The first build shows the state as given. Saving
/// (every part cut) and a plan with nothing to cut show everything solid and
/// schedule no frames; reduced motion or a muted ticker jump to the reported
/// value. The box has a fixed [height] and fills the width it is given.
class ClipSplitProgressArt extends StatelessWidget {
  const ClipSplitProgressArt({super.key, required this.state});

  final ClipSplitProgressState state;

  /// Height of the picture in the dialog.
  static const height = 76.0;

  /// Key of the picture's fixed box (the mint ground).
  static const artKey = ValueKey('clip-split-art');

  /// Key of the long source clip.
  static const sourceKey = ValueKey('clip-split-art-source');

  /// Key of the source clip's play mark.
  static const sourcePlayKey = ValueKey('clip-split-art-source-play');

  /// Key of the played (solid) part of the source clip's scrubber.
  static const sourcePlayedKey = ValueKey('clip-split-art-source-played');

  /// Key of piece [index].
  static Key pieceKey(int index) => ValueKey('clip-split-art-piece-$index');

  @override
  Widget build(BuildContext context) {
    final pieces = clipSplitArtPieceCount(state);
    final target = clipSplitArtPosition(state);
    const pad = AppTheme.spaceSm;
    const inner = height - 2 * pad;
    const piecesHeight = inner * _piecesShare;
    const sourceHeight = inner - piecesHeight - _sourceToPiecesGap;
    return ExcludeSemantics(
      child: Container(
        key: artKey,
        height: height,
        width: double.infinity,
        padding: const EdgeInsets.all(pad),
        decoration: BoxDecoration(
          color: AppTheme.mint,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: PostDeeSpringValue(
          target: target,
          spring: PostDeeSprings.soft,
          // Saving is still: the indeterminate bar below is the indicator.
          animate: !state.isSaving,
          builder: (context, value, _) {
            final position = math.max(0.0, math.min(value, target));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipSplitArtSource(
                  key: sourceKey,
                  height: sourceHeight,
                  played: clipSplitSourcePlayed(position, pieces),
                ),
                const SizedBox(height: _sourceToPiecesGap),
                SizedBox(
                  height: piecesHeight,
                  child: ClipSplitPieces(pieces: pieces, position: position),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The long source clip: a solid action-green bar with the white play mark
/// at its left and a flat scrubber across the rest, [played] (0..1) of it
/// solid. Every child is positioned, so the bar asks for no intrinsic width
/// (the dialog measures its content's intrinsic width).
class ClipSplitArtSource extends StatelessWidget {
  const ClipSplitArtSource(
      {super.key, required this.height, required this.played});

  final double height;
  final double played;

  static const _trackHeight = 3.0;

  @override
  Widget build(BuildContext context) {
    final mark = AppTheme.onDarkPrimary;
    Widget part(Color color) => DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppTheme.pillRadius),
          ),
        );
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppTheme.actionBackground,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 2,
            top: 0,
            bottom: 0,
            width: height,
            child: Center(
              child: Icon(
                Icons.play_arrow_rounded,
                key: ClipSplitProgressArt.sourcePlayKey,
                size: height * 0.62,
                color: mark,
              ),
            ),
          ),
          Positioned(
            left: height + 2,
            right: AppTheme.spaceMd,
            top: (height - _trackHeight) / 2,
            height: _trackHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                part(mark.withValues(alpha: 0.35)),
                FractionallySizedBox(
                  key: ClipSplitProgressArt.sourcePlayedKey,
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: played.clamp(0.0, 1.0),
                  child: part(mark),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The row of pieces under the long clip: one rounded tile per part, as wide
/// as the row, separated by empty cuts. A finished tile is solid action
/// green, the tile being cut fills with green from the left, and a tile not
/// reached yet is quiet action green ([clipSplitQuietAlpha]).
class ClipSplitPieces extends StatelessWidget {
  const ClipSplitPieces(
      {super.key, required this.pieces, required this.position});

  final int pieces;
  final double position;

  @override
  Widget build(BuildContext context) {
    final count = math.max(1, pieces);
    return CustomMultiChildLayout(
      delegate: _PiecesLayout(count),
      children: [
        for (var i = 0; i < count; i++)
          LayoutId(
            id: i,
            child: ClipSplitArtPiece(
              key: ClipSplitProgressArt.pieceKey(i),
              fill: clipSplitPieceFill(position, i),
            ),
          ),
      ],
    );
  }
}

/// Cut width between two tiles for a slot of [slot] logical pixels (a tile
/// plus its cut). The cut shrinks with the slot so many parts keep their
/// tiles wide, between one pixel and [AppTheme.spaceXs].
double clipSplitCutWidth(double slot) =>
    (slot * 0.2).clamp(1.0, AppTheme.spaceXs).toDouble();

/// Lays the tiles out in one row across the full width. A delegate rather
/// than a [LayoutBuilder], because the dialog measures its content's
/// intrinsic width; the row asks for none.
class _PiecesLayout extends MultiChildLayoutDelegate {
  _PiecesLayout(this.count);

  final int count;

  @override
  Size getSize(BoxConstraints constraints) => constraints.constrain(Size(
      constraints.maxWidth.isFinite ? constraints.maxWidth : 0,
      constraints.maxHeight.isFinite ? constraints.maxHeight : 0));

  @override
  void performLayout(Size size) {
    final cut = count > 1 ? clipSplitCutWidth(size.width / count) : 0.0;
    final tile = math.max(0.0, (size.width - cut * (count - 1)) / count);
    for (var i = 0; i < count; i++) {
      layoutChild(i, BoxConstraints.tightFor(width: tile, height: size.height));
      positionChild(i, Offset(i * (tile + cut), 0));
    }
  }

  @override
  bool shouldRelayout(covariant _PiecesLayout oldDelegate) =>
      oldDelegate.count != count;
}

/// One tile of [ClipSplitPieces], filled from the left by [fill] (0..1) and
/// clipped to its rounded shape.
class ClipSplitArtPiece extends StatelessWidget {
  const ClipSplitArtPiece({super.key, required this.fill});

  final double fill;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _PiecePainter(
          fill: fill.clamp(0.0, 1.0).toDouble(),
          ground: AppTheme.actionBackground
              .withValues(alpha: clipSplitQuietAlpha),
          ink: AppTheme.actionBackground,
        ),
      );
}

class _PiecePainter extends CustomPainter {
  _PiecePainter({required this.fill, required this.ground, required this.ink});

  final double fill;
  final Color ground;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final radius = math.min(
        AppTheme.radiusSm, math.min(size.width, size.height) / 2);
    final shape = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(radius));
    if (fill >= 1) {
      canvas.drawRRect(shape, Paint()..color = ink);
      return;
    }
    canvas.drawRRect(shape, Paint()..color = ground);
    if (fill <= 0) return;
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawRect(Rect.fromLTWH(0, 0, size.width * fill, size.height),
          Paint()..color = ink)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _PiecePainter oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.ground != ground ||
      oldDelegate.ink != ink;
}
