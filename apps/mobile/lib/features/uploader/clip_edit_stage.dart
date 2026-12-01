import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'clip_edit_style.dart';

/// The black upright stage the clip editor's picture sits on (owner pick
/// 2026-12-02, "แบบ 1"). Without it a landscape clip floated on the page.
///
/// A phone-shaped 9:16 panel as large as the preview area allows, like the
/// clip card on the clip step and the full-screen preview. [canvas] is the
/// finished frame at its own shape, centred on the stage: a landscape clip
/// shows the black bands a phone feed shows, an upright clip fills it. Only
/// the stage is black; the page keeps the app's theme.
class ClipEditStage extends StatelessWidget {
  const ClipEditStage({
    super.key,
    required this.canvasAspectRatio,
    required this.canvas,
  });

  /// The upright phone screen.
  static const aspectRatio = 9 / 16;

  /// How far the finished frame may differ from [aspectRatio] and still
  /// count as filling the stage.
  static const _fillTolerance = 0.01;

  final double canvasAspectRatio;
  final Widget canvas;

  /// Whether the finished frame covers the whole stage, so its edge is the
  /// stage's own rounded edge.
  bool get fillsStage =>
      (canvasAspectRatio - aspectRatio).abs() <= aspectRatio * _fillTolerance;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppTheme.radiusLg);
    return AspectRatio(
      key: const ValueKey('clip-editor-stage'),
      aspectRatio: aspectRatio,
      // The hairline keeps the stage apart from the dark theme's near-black
      // page.
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: ClipEditStyle.border),
          borderRadius: radius,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: ColoredBox(
            color: ClipEditStyle.video,
            child: Center(
              child: AspectRatio(
                key: const ValueKey('clip-editor-canvas'),
                aspectRatio: canvasAspectRatio,
                // A frame that leaves bands shows its edge, since pieces
                // fitted inside it have black bars like the stage.
                child: fillsStage
                    ? canvas
                    : DecoratedBox(
                        key: const ValueKey('clip-editor-frame-edge'),
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          border: Border.all(color: ClipEditStyle.frameEdge),
                        ),
                        child: canvas,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
