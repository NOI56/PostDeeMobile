import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_text.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import 'channel_trim.dart';
import 'clip_editor_screen.dart';
import 'clip_split_localizations.dart';
import 'clip_split_plan.dart';
import 'video_picker_service.dart';
import 'video_trim_screen.dart' show VideoTrimFrameSource;

/// "ปรับ" on a part of a split clip opens the clip editor on that part,
/// the same screen as trim to fit (owner request 2026-12-04: the
/// frame-button screen was hard to use). The part stays between the parts
/// beside it and the set's rules are checked before the editor closes. Returns the plan with the part's new range, or
/// null when the editor was closed. Nothing is cut or uploaded here.
Future<ClipSplitPlan?> openClipSplitPartEditor(
  BuildContext context, {
  required UploaderClipEditorLauncher open,
  required File videoFile,
  required String videoName,
  required int? videoWidth,
  required int? videoHeight,
  required double sourceDurationSeconds,
  required List<SocialPlatform> platforms,
  required ClipSplitSegment segment,
  required double availableStartSeconds,
  required double availableEndSeconds,
  required double minimumDurationSeconds,
  required double maximumDurationSeconds,
  required bool shared,
  required AuthSessionBinding owner,
  required ClipSplitPlan Function(ClipSplitSegment segment) validate,
  VideoTrimFrameSource? frameSource,
  VideoMetadataReader? readVideoMetadata,
  Uint8List? poster,
}) async {
  ClipSplitSegment segmentOf(ChannelTrimRange range) => ClipSplitSegment(
      startSeconds: range.startSeconds, endSeconds: range.endSeconds);

  final result = await open(
    context,
    ClipEditorRequest(
      video: PickedVideoFile(
        name: videoName,
        path: videoFile.path,
        // Never read: a part is not exported.
        sizeBytes: 0,
        width: videoWidth,
        height: videoHeight,
        durationSeconds: sourceDurationSeconds,
      ),
      durationSeconds: sourceDurationSeconds,
      readVideoMetadata: readVideoMetadata,
      frameSource: frameSource,
      ownerSession: owner,
      poster: poster == null ? null : MemoryImage(poster),
      section: ClipEditorSection(
        // Named in the member's language: a reminder kind has no English
        // name in a Thai sentence.
        channels: [
          for (final platform in platforms)
            platform.localizedLabel(postDeeLanguageCode(context)),
        ],
        initialRange: ChannelTrimRange(
            startSeconds: segment.startSeconds,
            endSeconds: segment.endSeconds),
        minimumSeconds: minimumDurationSeconds,
        maximumSeconds: maximumDurationSeconds,
        part: ClipEditorPart(
          earliestStartSeconds: availableStartSeconds,
          latestEndSeconds: availableEndSeconds,
          everyChannel: shared,
          check: (context, range) {
            try {
              validate(segmentOf(range));
              return null;
            } on ClipSplitPlanException catch (error) {
              return clipSplitProblemText(context, error.problem);
            }
          },
        ),
      ),
    ),
  );
  if (result == null) return null;
  if (result.edited) {
    // A part is never exported; drop a file that came back anyway.
    final cleanup = result.cleanup;
    if (cleanup != null) unawaited(cleanup().catchError((_) {}));
    return null;
  }
  final range = result.section;
  if (range == null || !owner.isCurrent) return null;
  try {
    return validate(segmentOf(range));
  } on ClipSplitPlanException {
    return null;
  }
}
