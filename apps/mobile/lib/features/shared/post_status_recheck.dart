import '../../core/network/postdee_api_client.dart';
import '../reminders/reminder_status.dart';

/// How often a list reads again while a post on it is sending, and while a
/// scheduled post whose time has passed still shows as waiting.
const postStatusRecheckCadence = Duration(seconds: 30);

/// The server sends a scheduled post at its time; the first check waits this
/// long after the time so the post has moved on by then.
const scheduledPostRecheckSettle = Duration(seconds: 20);

/// Only scheduled posts due within this window get a timer of their own. A
/// later post is picked up by a later read (opening the tab, coming back to
/// the app).
const scheduledPostRecheckLookahead = Duration(hours: 3);

/// A scheduled post still waiting this long after its time is left alone
/// (the server did not take it; a pull to refresh still reads it), so a list
/// never keeps reading on its own for an hour-old post.
const scheduledPostRecheckLateLimit = Duration(hours: 1);

/// The shortest wait a list ever gets, so two reads never run back to back.
const _minimumRecheck = Duration(seconds: 1);

/// A post that only waits for the member to post a reminder by hand changes
/// when they answer (or 7 days later), not on its own, so it is not read
/// again every 30 seconds.
bool _isSending(PostSummaryResult post) =>
    post.status.trim().toUpperCase() == 'PUBLISHING' &&
    !postOnlyWaitsForMember(post);

bool _isWaitingForItsTime(PostSummaryResult post) =>
    post.status.trim().toUpperCase() == 'QUEUED' && post.scheduledAt != null;

/// [limitSendingAge] leaves alone a post that has been sending for longer
/// than [scheduledPostRecheckLateLimit] since it started (its schedule time,
/// or when it was made), for long lists such as All posts. Home keeps
/// checking every sending post, as it always did.
bool _sendingCounts(PostSummaryResult post, DateTime now,
        {required bool limitSendingAge}) =>
    !limitSendingAge ||
    now.difference(post.scheduledAt ?? post.createdAt) <
        scheduledPostRecheckLateLimit;

/// How long a list that shows these posts' send status should wait before it
/// reads them again on its own, or null when nothing on it is about to
/// change (no timer at all).
///
/// - A sending post: every [postStatusRecheckCadence].
/// - A scheduled post due within [scheduledPostRecheckLookahead]:
///   [scheduledPostRecheckSettle] after its time.
/// - A scheduled post whose time has passed but that still shows as waiting:
///   every [postStatusRecheckCadence], until
///   [scheduledPostRecheckLateLimit] after its time.
///
/// Never shorter than one second.
Duration? postStatusRecheckDelay(
  Iterable<PostSummaryResult> posts, {
  required DateTime now,
  bool limitSendingAge = false,
}) {
  Duration? soonest;
  void consider(Duration wait) {
    final bounded = wait < _minimumRecheck ? _minimumRecheck : wait;
    if (soonest == null || bounded < soonest!) soonest = bounded;
  }

  for (final post in posts) {
    if (_isSending(post)) {
      if (_sendingCounts(post, now, limitSendingAge: limitSendingAge)) {
        consider(postStatusRecheckCadence);
      }
      continue;
    }
    if (!_isWaitingForItsTime(post)) continue;
    final scheduledAt = post.scheduledAt!;
    final untilCheck =
        scheduledAt.add(scheduledPostRecheckSettle).difference(now);
    if (untilCheck > scheduledPostRecheckLookahead) continue;
    if (untilCheck > Duration.zero) {
      consider(untilCheck);
    } else if (now.difference(scheduledAt) < scheduledPostRecheckLateLimit) {
      consider(postStatusRecheckCadence);
    }
  }
  return soonest;
}

/// Whether a post on the list may show an old status now: it is sending, or
/// it is scheduled and its time (plus [scheduledPostRecheckSettle]) has
/// passed within the last [scheduledPostRecheckLateLimit]. Used when the app
/// comes back to the front, to read at once instead of at the next timer.
bool postStatusMayHaveChanged(
  Iterable<PostSummaryResult> posts, {
  required DateTime now,
  bool limitSendingAge = false,
}) =>
    posts.any((post) {
      if (_isSending(post)) {
        return _sendingCounts(post, now, limitSendingAge: limitSendingAge);
      }
      if (!_isWaitingForItsTime(post)) return false;
      final scheduledAt = post.scheduledAt!;
      return !scheduledAt.add(scheduledPostRecheckSettle).isAfter(now) &&
          now.difference(scheduledAt) < scheduledPostRecheckLateLimit;
    });
