/// How close to its scheduled time a waiting post can still be changed.
///
/// Each post carries the server's rules ([PostChangeRules]). The server owns
/// the final check (`409 POST_EDIT_WINDOW_CLOSED`, `409
/// POST_CANCEL_WINDOW_CLOSED`, and `POST_CAPTION_EDIT_WINDOW_CLOSED` from
/// older servers); the app hides or disables an action once its window
/// closes so the member is not offered something the server refuses.
///
/// A post without rules comes from an older server, and the app keeps the
/// rules it had before per-post rules existed: post detail offers the caption
/// until the scheduled time, the caption editor locks 1 minute before, and
/// the time and cancel stay available for every waiting post.
library;

import 'dart:math' as math;

import '../../core/network/postdee_api_client.dart';

/// The caption editor's lock when the server sent no rules.
const legacyCaptionEditorLead = Duration(seconds: 60);

/// How long before the scheduled time post detail stops offering the caption.
Duration postDetailCaptionLead(PostChangeRules? rules) =>
    rules?.captionEditLead ?? Duration.zero;

/// How long before the scheduled time the caption editor locks.
Duration postCaptionEditorLead(PostChangeRules? rules) =>
    rules?.captionEditLead ?? legacyCaptionEditorLead;

/// How long before the scheduled time rescheduling closes; null never closes.
Duration? postRescheduleLead(PostChangeRules? rules) => rules?.rescheduleLead;

/// How long before the scheduled time canceling closes; null never closes.
Duration? postCancelLead(PostChangeRules? rules) => rules?.cancelLead;

/// Whether a window that closes [lead] before [scheduledAt] is still open at
/// [now]. Exactly [lead] left is already closed; a null [lead] never closes.
bool postWindowOpen(DateTime scheduledAt, DateTime now, Duration? lead) =>
    lead == null || scheduledAt.difference(now) > lead;

/// How long until the window with [lead] closes, or null when it already has
/// or never closes.
Duration? postWindowClosesIn(
    DateTime scheduledAt, DateTime now, Duration? lead) {
  if (lead == null) return null;
  final remaining = scheduledAt.difference(now) - lead;
  return remaining > Duration.zero ? remaining : null;
}

/// The whole minutes the caption editor's intro names, rounded up so the
/// line never promises more time than the server allows.
int postCaptionEditorLeadMinutes(PostChangeRules? rules) {
  final seconds = postCaptionEditorLead(rules).inSeconds;
  return math.max(1, (seconds + 59) ~/ 60);
}

/// The caption editor's intro line as `(Thai, English)`. English,
/// Vietnamese and Filipino live in the PostDee copy tables; one minute keeps
/// the line the app showed before per-post rules.
(String, String) postCaptionEditorIntro(PostChangeRules? rules) {
  final minutes = postCaptionEditorLeadMinutes(rules);
  return (
    'แก้แคปชั่นได้ก่อนเวลาโพสต์มากกว่า $minutes นาที โดยไม่ใช้เครดิต AI หรือโควต้าโพสต์เพิ่ม',
    minutes == 1
        ? 'Edit captions more than a minute before posting, without using AI credits or extra post quota.'
        : 'Edit captions more than $minutes minutes before posting, without using AI credits or extra post quota.',
  );
}

// Thai source copy shared by post detail and calendar. English, Vietnamese
// and Filipino live in the PostDee copy tables.

/// Rescheduling was hidden or refused because the edit window closed.
const postRescheduleWindowClosedThai = 'ใกล้เวลาโพสต์แล้ว จึงเลื่อนเวลาไม่ได้';
const postRescheduleWindowClosedEnglish =
    'It is too close to the posting time to reschedule.';

/// Canceling was hidden or refused because the post is about to go out.
const postCancelWindowClosedThai = 'โพสต์นี้กำลังจะถูกส่ง จึงยกเลิกไม่ได้แล้ว';
const postCancelWindowClosedEnglish =
    'This post is about to go out, so it can no longer be canceled.';

/// Post detail, when neither the caption nor cancel is offered any more.
const postChangeWindowClosedThai =
    'โพสต์นี้กำลังจะถูกส่ง จึงแก้ไขหรือยกเลิกไม่ได้แล้ว';
const postChangeWindowClosedEnglish =
    'This post is about to go out, so it can no longer be edited or canceled.';
