import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'clip_segmenter.dart';
import 'clip_split_localizations.dart';
import 'clip_split_progress_art.dart';

/// What the clip-set preparation dialog shows.
///
/// Counts only the parts that are cut. Full-length drafts are copies of the
/// source, saved together with the cut parts once cutting ends.
@immutable
class ClipSplitProgressState {
  const ClipSplitProgressState({
    required this.encodedParts,
    required this.draftCount,
    this.completedParts = 0,
    this.partFraction = 0,
    this.overallFraction = 0,
    this.cancelled = false,
  });

  final int encodedParts;
  final int draftCount;
  final int completedParts;
  final double partFraction;
  final double overallFraction;
  final bool cancelled;

  /// Every part is cut, or there was none to cut; drafts are being saved.
  bool get isSaving => completedParts >= encodedParts;

  /// One-based number of the part being cut.
  int get currentPart =>
      math.max(1, math.min(completedParts + 1, encodedParts));

  /// Whole percent of the current part; 100% only once the part is verified.
  int get partPercent =>
      math.max(0, math.min(99, (partFraction * 100).floor()));

  ClipSplitProgressState withProgress(ClipSegmentProgress progress) =>
      ClipSplitProgressState(
        encodedParts: encodedParts,
        draftCount: draftCount,
        completedParts:
            math.max(0, math.min(progress.completedParts, encodedParts)),
        partFraction: progress.partFraction,
        overallFraction: progress.overallFraction,
        cancelled: cancelled,
      );

  ClipSplitProgressState withCancelled() => ClipSplitProgressState(
        encodedParts: encodedParts,
        draftCount: draftCount,
        completedParts: completedParts,
        partFraction: partFraction,
        overallFraction: overallFraction,
        cancelled: true,
      );
}

/// Picture, progress bar and status line for clip-set preparation.
///
/// The picture ([ClipSplitProgressArt]) shows the clip divided into the parts
/// being cut and is hidden from screen readers; the bar and the status line
/// carry the meaning.
class ClipSplitProgressStatus extends StatelessWidget {
  const ClipSplitProgressStatus({super.key, required this.state});

  final ClipSplitProgressState state;

  @override
  Widget build(BuildContext context) {
    final saving = state.isSaving;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipSplitProgressArt(state: state),
        const SizedBox(height: AppTheme.spaceMd),
        // Saving has no measurable steps, so its bar animates instead.
        LinearProgressIndicator(
            value: saving
                ? null
                : state.overallFraction.clamp(0.0, 1.0).toDouble()),
        const SizedBox(height: AppTheme.spaceMd),
        Text(
          saving
              ? clipSplitSavingText(context, state.draftCount)
              : clipSplitCuttingText(context, state.currentPart,
                  state.encodedParts, state.partPercent),
          key: const ValueKey('uploader-clip-split-progress-status'),
        ),
      ],
    );
  }
}
