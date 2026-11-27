import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'clip_segmenter.dart';
import 'clip_split_localizations.dart';
import 'clip_split_progress_art.dart';

/// What the clip-set preparation dialog shows.
///
/// Opens while the original is still being kept as a draft ([savingSource]),
/// so the seller sees the split start the moment they confirm it. Counts only
/// the parts that are cut. Full-length drafts are copies of the source, saved
/// together with the cut parts once cutting ends.
@immutable
class ClipSplitProgressState {
  const ClipSplitProgressState({
    required this.encodedParts,
    required this.draftCount,
    this.completedParts = 0,
    this.partFraction = 0,
    this.overallFraction = 0,
    this.cancelled = false,
    this.savingSource = false,
  });

  final int encodedParts;
  final int draftCount;
  final int completedParts;
  final double partFraction;
  final double overallFraction;
  final bool cancelled;

  /// The original is still being kept as a draft; cutting has not started.
  final bool savingSource;

  /// Every part is cut, or there was none to cut; drafts are being saved.
  bool get isSaving => !savingSource && completedParts >= encodedParts;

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
        savingSource: savingSource,
      );

  ClipSplitProgressState withCancelled() => ClipSplitProgressState(
        encodedParts: encodedParts,
        draftCount: draftCount,
        completedParts: completedParts,
        partFraction: partFraction,
        overallFraction: overallFraction,
        cancelled: true,
        savingSource: savingSource,
      );

  /// The original is kept; cutting starts next.
  ClipSplitProgressState withSourceSaved() => ClipSplitProgressState(
        encodedParts: encodedParts,
        draftCount: draftCount,
        completedParts: completedParts,
        partFraction: partFraction,
        overallFraction: overallFraction,
        cancelled: cancelled,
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
    // Keeping the original and saving the drafts have no measurable steps.
    final unmeasured = saving || state.savingSource;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipSplitProgressArt(state: state),
        const SizedBox(height: AppTheme.spaceMd),
        // An unmeasured step animates the bar instead.
        LinearProgressIndicator(
            value: unmeasured
                ? null
                : state.overallFraction.clamp(0.0, 1.0).toDouble()),
        const SizedBox(height: AppTheme.spaceMd),
        Text(
          state.savingSource
              ? clipSplitPreparingText(context)
              : saving
                  ? clipSplitSavingText(context, state.draftCount)
                  : clipSplitCuttingText(context, state.currentPart,
                      state.encodedParts, state.partPercent),
          key: const ValueKey('uploader-clip-split-progress-status'),
        ),
      ],
    );
  }
}
