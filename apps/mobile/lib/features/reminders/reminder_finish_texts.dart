import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_copy_feedback.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';

// The first comment and the note to self on the reminder finish screen
// (2026-12-18). The note is only shown: it is never copied and never goes
// into the caption. The first comment has its own copy button.

/// The note every channel of the post shares, shown once above the
/// channels; null when no channel has one or the channels' notes differ
/// (each channel then shows its own).
String? sharedReminderNote(List<PostReminder> reminders) {
  if (reminders.isEmpty) return null;
  final note = reminders.first.note?.trim();
  if (note == null || note.isEmpty) return null;
  return reminders.every((reminder) => reminder.note?.trim() == note)
      ? reminders.first.note
      : null;
}

/// The member's note to self. Above the channels it is a card of its own;
/// inside a channel's card ([inCard]) it is a tinted box, so no card sits in
/// a card.
class ReminderNoteBox extends StatelessWidget {
  const ReminderNoteBox({super.key, required this.note, this.inCard = false});

  final String note;
  final bool inCard;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeBalancedWrap(
            child: Text(postDeeText(context, 'โน้ตที่คุณจดไว้', 'Your note'),
                style:
                    AppTheme.labelText.copyWith(fontWeight: FontWeight.w600))),
        const SizedBox(height: AppTheme.spaceXs),
        Text(note, style: AppTheme.bodyText),
      ],
    );
    if (!inCard) {
      return PostDeeCard(
          padding: const EdgeInsets.all(AppTheme.spaceMd), child: content);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.glassDeep,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceMd), child: content),
    );
  }
}

/// A channel's first comment with its copy button, shown after the step
/// that hands the clip and caption over.
class ReminderFirstCommentBox extends StatefulWidget {
  const ReminderFirstCommentBox({
    super.key,
    required this.platform,
    required this.comment,
  });

  /// The reminder row's platform, for the keys tests and callers find.
  final String platform;
  final String comment;

  @override
  State<ReminderFirstCommentBox> createState() =>
      _ReminderFirstCommentBoxState();
}

class _ReminderFirstCommentBoxState extends State<ReminderFirstCommentBox> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.comment));
    } catch (_) {
      if (mounted) showPostDeeCopyFailed(context);
      return;
    }
    if (!mounted) return;
    _copiedTimer?.cancel();
    setState(() => _copied = true);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeBalancedWrap(
            child: Text(
                keepWordsTogether(text(
                    'โพสต์เสร็จแล้ว วางคอมเมนต์นี้ใต้โพสต์ของคุณ',
                    'Once it is posted, paste this comment under your post.')),
                key:
                    ValueKey('reminder-finish-comment-help-${widget.platform}'),
                style: AppTheme.labelText)),
        const SizedBox(height: AppTheme.spaceSm),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppTheme.glassDeep,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppTheme.spaceMd,
                AppTheme.spaceMd, AppTheme.spaceXs, AppTheme.spaceXs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding:
                      const EdgeInsetsDirectional.only(end: AppTheme.spaceSm),
                  child: Text(widget.comment,
                      key: ValueKey(
                          'reminder-finish-comment-${widget.platform}'),
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.bodyText),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: PostDeePressFeedback(
                    child: TextButton.icon(
                      key: ValueKey(
                          'reminder-finish-copy-comment-${widget.platform}'),
                      style:
                          TextButton.styleFrom(minimumSize: const Size(48, 48)),
                      onPressed: () => unawaited(_copy()),
                      icon: PostDeeCopyIcon(copied: _copied),
                      label: PostDeeCopyLabel(
                        copied: _copied,
                        label: Text(
                            text('คัดลอกคอมเมนต์แรก', 'Copy first comment')),
                        copiedLabel: Text(text('คัดลอกแล้ว', 'Copied')),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
