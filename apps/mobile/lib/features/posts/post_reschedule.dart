import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_notice_card.dart';
import '../shared/postdee_time_picker.dart';
import '../shared/postdee_toast.dart';
import '../shared/publishing_availability.dart';
import 'post_change_window.dart';

/// Moving a scheduled post to another time: the plan check, the date and
/// time pickers, the rules and every message. The phone's Calendar and the
/// website's post panel both use it, so they cannot drift apart. On the wide
/// website the pickers open as centred dialogs by themselves.

typedef PostRescheduler = Future<ScheduledPostResult> Function(
    String postId, DateTime scheduledAt);

/// What a screen shows on the post while it is being moved; nothing while
/// the pickers are open.
enum PostRescheduleStep { checkingPlan, choosing, saving }

/// The label of [step], or null while the member chooses.
String? postRescheduleStepLabel(
        BuildContext context, PostRescheduleStep? step) =>
    switch (step) {
      PostRescheduleStep.checkingPlan =>
        postDeeText(context, 'กำลังตรวจสอบแพ็กเกจ...', 'Checking plan...'),
      PostRescheduleStep.saving =>
        postDeeText(context, 'กำลังเลื่อนเวลา...', 'Rescheduling...'),
      PostRescheduleStep.choosing || null => null,
    };

/// The time can change until the post's reschedule lead before its time;
/// without a lead (older servers, earlier publishing path) it never closes.
bool canReschedulePost(PostSummaryResult post, DateTime now) {
  final scheduledAt = post.scheduledAt;
  return scheduledAt != null &&
      post.status.toUpperCase() == 'QUEUED' &&
      postWindowOpen(scheduledAt, now, postRescheduleLead(post.changeRules));
}

/// Asks for a new time and saves it. Completes with the server's answer, or
/// null when nothing was moved: the member closed a picker, a rule or the
/// server refused (its message is shown here), or [isCurrent] turned false
/// (another account signed in).
///
/// The screen may close while the time is being saved: the answer and its
/// message still arrive, unless [isCurrent] counts the screen too. When the
/// answer got lost, [readPost] tells whether the post moved after all.
///
/// [currentTime] is the post's time as the screen shows it, in local time.
/// The caller shows the result with [showPostRescheduled] once its own list
/// is up to date.
Future<ScheduledPostResult?> reschedulePostWithPickers(
  BuildContext context, {
  required PostSummaryResult post,
  required DateTime currentTime,
  required DateTime Function() now,
  required bool Function() isCurrent,
  required Future<SubscriptionStatusResult> Function() loadSubscription,
  required PostRescheduler reschedulePost,
  required Future<PostSummaryResult?> Function(String postId) readPost,
  required ValueChanged<PostRescheduleStep> onStep,
}) async {
  final languageCode = postDeeLanguageCode(context);
  final messenger = ScaffoldMessenger.of(context);
  String text(String thai, String english) =>
      postDeeTextForLocale(languageCode, thai, english);
  final windowClosed =
      text(postRescheduleWindowClosedThai, postRescheduleWindowClosedEnglish);

  if (!canReschedulePost(post, now())) {
    showPostScheduleMessage(messenger, windowClosed, post: post);
    return null;
  }

  // Once a time is chosen, closing the screen no longer stops the change.
  var chosen = false;
  bool live() => isCurrent() && (chosen || context.mounted);

  /// The plan, or null when it cannot schedule (said here) or when the
  /// screen is gone.
  Future<SubscriptionStatusResult?> readPlan() async {
    final SubscriptionStatusResult subscription;
    try {
      subscription = await loadSubscription();
    } catch (_) {
      if (live()) {
        showPostScheduleMessage(
            messenger,
            getScheduleSubscriptionUnavailableMessage(
                languageCode: languageCode));
      }
      return null;
    }
    if (!live()) return null;
    if (subscription.canSchedule && subscription.scheduleAheadLimit != null) {
      return subscription;
    }
    showPostScheduleMessage(
        messenger, getSchedulePaidPlanMessage(languageCode: languageCode),
        tone: PostDeeToastTone.info);
    return null;
  }

  onStep(PostRescheduleStep.checkingPlan);
  final limit = (await readPlan())?.scheduleAheadLimit;
  if (limit == null || !context.mounted) return null;
  onStep(PostRescheduleStep.choosing);

  final today = DateUtils.dateOnly(now());
  final lastDate = today.add(limit);
  final currentDate = DateUtils.dateOnly(currentTime);
  final date = await showDatePicker(
    context: context,
    initialDate: currentDate.isBefore(today)
        ? today
        : currentDate.isAfter(lastDate)
            ? lastDate
            : currentDate,
    firstDate: today,
    lastDate: lastDate,
  );
  if (date == null || !context.mounted || !isCurrent()) return null;

  final time = await showPostDeeTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(currentTime),
    date: date,
    languageCode: languageCode,
  );
  if (time == null || !context.mounted || !isCurrent()) return null;

  final next =
      DateTime(date.year, date.month, date.day, time.hour, time.minute);
  chosen = true;
  // The plan may have changed while the pickers were open.
  final subscription = await readPlan();
  if (subscription == null) return null;
  final validationNow = now();

  // The pickers may have stayed open until the post was too close to move.
  if (!canReschedulePost(post, validationNow)) {
    showPostScheduleMessage(messenger, windowClosed, post: post);
    return null;
  }
  if (!next.isAfter(validationNow)) {
    showPostScheduleMessage(
        messenger,
        text('เวลาที่เลื่อนต้องเป็นเวลาในอนาคต',
            'The rescheduled time must be in the future.'),
        post: post);
    return null;
  }
  if (!subscription.allowsScheduleAt(next, now: validationNow)) {
    showPostScheduleMessage(
        messenger,
        subscription.scheduleLimitMessage(
            rescheduling: true, languageCode: languageCode),
        post: post,
        tone: PostDeeToastTone.info);
    return null;
  }

  onStep(PostRescheduleStep.saving);
  Object failure;
  try {
    final updated = await reschedulePost(post.id, next);
    return isCurrent() ? updated : null;
  } catch (error) {
    failure = error;
  }
  if (isRequestResultUnknown(failure)) {
    try {
      final latest = await readPost(post.id);
      final moved = latest != null &&
          latest.id == post.id &&
          (latest.scheduledAt?.isAtSameMomentAs(next) ?? false);
      if (moved) return isCurrent() ? _scheduledResult(latest) : null;
    } catch (_) {
      // Not known either way; setting the same time again is harmless.
    }
  }
  if (!isCurrent()) return null;
  final error = failure;
  final known = error is! ApiException
      ? null
      : isPublishingUnavailable(error)
          ? getPublishingUnavailableActionMessage(languageCode: languageCode)
          : error.code == postEditWindowClosedCode
              ? windowClosed
              : postScheduleApiErrorMessage(error,
                  plan: subscription.plan,
                  rescheduling: true,
                  languageCode: languageCode);
  showPostScheduleMessage(
      messenger,
      known ??
          text('เลื่อนเวลาไม่สำเร็จ ลองใหม่อีกครั้ง',
              'Could not reschedule. Please try again.'),
      post: post);
  return null;
}

ScheduledPostResult _scheduledResult(PostSummaryResult post) =>
    ScheduledPostResult(
      id: post.id,
      caption: post.caption,
      videoS3Key: post.videoS3Key,
      platforms: post.platforms,
      scheduledAt: post.scheduledAt!,
      status: post.status,
      createdAt: post.createdAt,
      updatedAt: post.updatedAt,
      platformSettings: post.platformSettings,
      publishedAt: post.publishedAt,
      platformResults: post.platformResults,
      changeRules: post.changeRules,
      sendGroupId: post.sendGroupId,
    );

/// [post] as the server moved it, with the pictures and names only the
/// list's own read carries.
CalendarPostResult rescheduledPost(
        PostSummaryResult post, ScheduledPostResult updated) =>
    CalendarPostResult(
      id: updated.id,
      caption: updated.caption,
      updatedAt: updated.updatedAt,
      platformSettings: updated.platformSettings,
      videoS3Key: updated.videoS3Key,
      platforms: updated.platforms,
      status: updated.status,
      createdAt: updated.createdAt,
      scheduledAt: updated.scheduledAt,
      publishedAt: updated.publishedAt,
      platformResults: updated.platformResults,
      userId: updated.userId,
      videoUrl: post.videoUrl,
      coverImageUrl: post.coverImageUrl,
      coverImageS3Key: post.coverImageS3Key,
      coverFrameTimeMs: post.coverFrameTimeMs,
      platformAccountNames: post.platformAccountNames,
      thumbnailUrl: post.thumbnailUrl,
      mediaDeletedAt: post.mediaDeletedAt,
      changeRules: updated.changeRules,
      // Rescheduling never moves a post to another account set or send.
      accountSet: post.accountSet,
      sendGroupId: updated.sendGroupId ?? post.sendGroupId,
    );

/// Says [post] now goes out at [time] (local time).
void showPostRescheduled(ScaffoldMessengerState messenger,
    PostSummaryResult post, DateTime time, String languageCode) {
  final date = postDeeDate(time, languageCode: languageCode);
  final clock = postDeeTime(time);
  showPostScheduleMessage(
      messenger,
      postDeeTextForLocale(languageCode, 'เลื่อนเป็น $date $clock',
          'Rescheduled to $date $clock'),
      post: post,
      tone: PostDeeToastTone.success);
}

/// A schedule message; with [post] it shows that post's clip.
void showPostScheduleMessage(ScaffoldMessengerState messenger, String message,
        {PostDeeToastTone tone = PostDeeToastTone.error,
        PostSummaryResult? post}) =>
    messenger.showSnackBar(postDeeToast(Text(message),
        icon: post == null ? Icons.calendar_month_rounded : null,
        picture: post == null ? null : PostDeeNoticeClip(post: post),
        tone: tone));
