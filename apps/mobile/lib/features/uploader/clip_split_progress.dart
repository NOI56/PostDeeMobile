import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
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
    this.partAttempt = 1,
    this.methodChanged = false,
  });

  final int encodedParts;
  final int draftCount;
  final int completedParts;
  final double partFraction;
  final double overallFraction;
  final bool cancelled;

  /// The original is still being kept as a draft; cutting has not started.
  final bool savingSource;

  /// Which try of the current part this is, from 1; see
  /// [ClipSegmentProgress.partAttempt].
  final int partAttempt;

  /// The current part moved to another method; see
  /// [ClipSegmentProgress.methodChanged].
  final bool methodChanged;

  /// The current part is being made again, so its percent started over and
  /// the status explains why.
  bool get isRetryingPart =>
      !savingSource && !isSaving && (partAttempt > 1 || methodChanged);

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
        partAttempt: math.max(1, progress.partAttempt),
        methodChanged: progress.methodChanged,
      );

  ClipSplitProgressState withCancelled() => ClipSplitProgressState(
        encodedParts: encodedParts,
        draftCount: draftCount,
        completedParts: completedParts,
        partFraction: partFraction,
        overallFraction: overallFraction,
        cancelled: true,
        savingSource: savingSource,
        partAttempt: partAttempt,
        methodChanged: methodChanged,
      );

  /// The original is kept; cutting starts next.
  ClipSplitProgressState withSourceSaved() => ClipSplitProgressState(
        encodedParts: encodedParts,
        draftCount: draftCount,
        completedParts: completedParts,
        partFraction: partFraction,
        overallFraction: overallFraction,
        cancelled: cancelled,
        partAttempt: partAttempt,
        methodChanged: methodChanged,
      );
}

/// Why the current part's percent started over: it is cut again another
/// way ([ClipSplitProgressState.partAttempt] above 1), or with another
/// method after a faster one could not make it.
String clipSplitRetryText(BuildContext context, ClipSplitProgressState state) {
  final attempt = state.partAttempt;
  return attempt > 1
      ? clipSplitText(context, 'กำลังลองตัดอีกแบบ (ครั้งที่ $attempt)',
          'Trying this part another way (attempt $attempt)')
      : clipSplitText(context, 'กำลังลองอีกวิธี', 'Trying another way');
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
        PostDeeBalancedWrap(child: Text(
          state.savingSource
              ? clipSplitPreparingText(context)
              : saving
                  ? clipSplitSavingText(context, state.draftCount)
                  : clipSplitCuttingText(context, state.currentPart,
                      state.encodedParts, state.partPercent),
          key: const ValueKey('uploader-clip-split-progress-status'),
        )),
        // A part made again starts its percent over; say why it dropped.
        if (state.isRetryingPart) ...[
          const SizedBox(height: AppTheme.spaceXs),
          PostDeeBalancedWrap(child: Text(
            clipSplitRetryText(context, state),
            key: const ValueKey('uploader-clip-split-progress-retry'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          )),
        ],
      ],
    );
  }
}
