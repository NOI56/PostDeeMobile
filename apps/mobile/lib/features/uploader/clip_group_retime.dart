import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

/// PostDee's answer about a clip set part whose upload was kept but whose
/// posting time passed (2026-12-15).
enum ClipGroupPartSendCheck {
  /// The server has no post for the part's request: it may take a new time.
  notSent,

  /// The server has the part; "Send the rest" keeps it.
  alreadyReceived,
}

/// The line beside a clip set part's posting time while its kept upload
/// waits for a new time (2026-12-15), with "เลือกเวลาใหม่" while PostDee has
/// not yet said whether that part was sent. Text only, no status icon.
class ClipGroupRetimeNote extends StatelessWidget {
  const ClipGroupRetimeNote({
    super.key,
    required this.id,
    required this.message,
    this.color,
    this.buttonLabel,
    this.onRetime,
  });

  /// The part's draft id, used in keys.
  final String id;
  final String message;

  /// The line's ink; the secondary text colour when null.
  final Color? color;

  /// Null hides the button.
  final String? buttonLabel;

  /// Null disables the button.
  final VoidCallback? onRetime;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          PostDeeBalancedWrap(
              child: Text(
            message,
            key: ValueKey('clip-group-retime-note-$id'),
            style: AppTheme.captionText.copyWith(
                color: color ?? AppTheme.textSecondary,
                fontWeight: color == null ? FontWeight.w400 : FontWeight.w600),
          )),
          if (buttonLabel case final label?) ...[
            const SizedBox(height: AppTheme.spaceSm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PostDeePressFeedback(
                child: OutlinedButton(
                  key: ValueKey('clip-group-retime-$id'),
                  onPressed: onRetime,
                  child: PostDeeBalancedWrap(child: Text(label)),
                ),
              ),
            ),
          ],
        ],
      );
}
