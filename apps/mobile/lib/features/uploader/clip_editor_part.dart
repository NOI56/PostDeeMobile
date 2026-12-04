import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../shared/postdee_line_breaks.dart';
import 'channel_trim.dart';
import 'clip_edit_project.dart';
import 'clip_edit_style.dart';

/// One part of a split clip, adjusted with "ปรับ" on the split screen in
/// the clip editor exactly as the editor looks for "ตัดคลิปให้พอดี" (owner
/// request 2026-12-04: the frame-button screen was hard to use; "use this
/// system as it is"). The seller trims, splits and deletes as usual, but the
/// part's edges stay between the parts beside it and Next needs one piece
/// of the clip, because a split set cuts each part from the original clip.
/// Crop and adding clips cannot apply to one part, so crop is greyed out and
/// no clip can be added.
class ClipEditorPart {
  const ClipEditorPart({
    required this.earliestStartSeconds,
    required this.latestEndSeconds,
    this.everyChannel = false,
    this.check,
  });

  /// Where the part before ends and the part after starts.
  final double earliestStartSeconds;
  final double latestEndSeconds;

  /// The same parts go to every selected channel.
  final bool everyChannel;

  /// Why the set cannot take [range], or null. Asked on Next; a reason
  /// keeps the editor open and shows as a warning.
  final String? Function(BuildContext context, ChannelTrimRange range)? check;

  /// [project] with an edge of piece [index] moved to [seconds], kept
  /// between the parts beside this one. An edge that would end up further
  /// outside them than it was leaves [project] as it is.
  ClipEditProject trim(ClipEditProject project, int index,
      {required bool start, required double seconds}) {
    final before = project.pieces[index];
    if (start) {
      final next =
          project.trimStart(index, math.max(seconds, earliestStartSeconds));
      final edge = next.pieces[index].startSeconds;
      return edge < math.min(before.startSeconds, earliestStartSeconds)
          ? project
          : next;
    }
    final next = project.trimEnd(index, math.min(seconds, latestEndSeconds));
    final edge = next.pieces[index].endSeconds;
    return edge > math.max(before.endSeconds, latestEndSeconds)
        ? project
        : next;
  }

  /// The line under the fit line when the parts are shared, else null.
  String? note(BuildContext context) => everyChannel
      ? keepWordsTogether(clipEditText(
          context,
          'ใช้ช่วงเวลานี้กับทุกช่องทางที่เลือก',
          'Apply this section to every selected channel.'))
      : null;

  /// Why Next waits while the part is in more than one piece.
  static String onePieceText(BuildContext context) => clipEditText(
      context,
      'ตอนหนึ่งเก็บได้ช่วงเดียว ลบส่วนที่เกินก่อน',
      'A part keeps only one section. Delete the extra piece first.');
}
