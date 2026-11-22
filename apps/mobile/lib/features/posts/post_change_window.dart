/// How close to its scheduled time a waiting post can still be changed.
///
/// The server owns the final check (`409 POST_EDIT_WINDOW_CLOSED` and
/// `409 POST_CANCEL_WINDOW_CLOSED`); the app hides or disables the actions a
/// little early so the member is not offered something the server refuses.
library;

/// The caption and the scheduled time can change until 6 minutes before the
/// scheduled time.
const postEditWindowLead = Duration(minutes: 6);

/// A waiting post can be canceled until 5 minutes before its scheduled time.
const postCancelWindowLead = Duration(minutes: 5);

/// Whether the caption or time of a post scheduled at [scheduledAt] can still
/// change at [now]. Exactly 6 minutes left is already closed.
bool postEditWindowOpen(DateTime scheduledAt, DateTime now) =>
    scheduledAt.difference(now) > postEditWindowLead;

/// Whether a post scheduled at [scheduledAt] can still be canceled at [now].
/// Exactly 5 minutes left is already closed.
bool postCancelWindowOpen(DateTime scheduledAt, DateTime now) =>
    scheduledAt.difference(now) > postCancelWindowLead;

/// How long until the window with [lead] closes, or null when it already has.
Duration? postWindowClosesIn(DateTime scheduledAt, DateTime now, Duration lead) {
  final remaining = scheduledAt.difference(now) - lead;
  return remaining > Duration.zero ? remaining : null;
}

// Thai source copy shared by the caption editor, post detail and calendar.
// English, Vietnamese and Filipino live in the PostDee copy tables.

/// The caption editor's intro line.
const postEditWindowIntroThai =
    'แก้แคปชั่นได้ก่อนเวลาโพสต์มากกว่า 6 นาที โดยไม่ใช้เครดิต AI หรือโควต้าโพสต์เพิ่ม';
const postEditWindowIntroEnglish =
    'Edit captions more than 6 minutes before posting, without using AI credits or extra post quota.';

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
