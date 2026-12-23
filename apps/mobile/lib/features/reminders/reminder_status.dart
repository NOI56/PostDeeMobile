import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../shared/post_status.dart';
import '../shared/postdee_line_breaks.dart';

// How reminder posts read everywhere (reminder channels, 2026-12-16). A
// reminder row stays PENDING until the member says they posted, and the
// post reads "sending" on the server while it waits for them, so the app
// words it from the row's own step instead: nothing says published or
// sending before the member's "posted".

/// The kind of a reminder channel in a few words, for example
/// "Instagram ส่วนตัว" or "กลุ่ม Facebook". [platform] is the API value; a
/// reminder kind's own value (2026-12-17) names its kind when [kind] is
/// null.
String reminderKindLabel(
  String languageCode,
  ReminderAccountKind? kind, {
  required String platform,
}) {
  String text(String thai, String english) =>
      postDeeTextForLocale(languageCode, thai, english);
  return switch (kind ?? ReminderAccountKind.fromPlatform(platform)) {
    ReminderAccountKind.personal =>
      text('Instagram ส่วนตัว', 'Instagram personal account'),
    ReminderAccountKind.profile =>
      text('โปรไฟล์ Facebook', 'Facebook profile'),
    ReminderAccountKind.group => text('กลุ่ม Facebook', 'Facebook group'),
    null => reminderAppName(platform),
  };
}

/// The app a reminder post is finished in, by brand: both Facebook kinds
/// (and a row of a server before 2026-12-17 under `FACEBOOK_REELS`) open
/// Facebook, everything else Instagram.
String reminderAppName(String platform) =>
    reminderOpensFacebook(platform) ? 'Facebook' : 'Instagram';

/// Whether a reminder for [platform] (an API value) is finished in the
/// Facebook app.
bool reminderOpensFacebook(String platform) =>
    platformBrandCode(platform) == 'FACEBOOK_REELS';

final _invisibleCharacters = RegExp('[$postDeeWordJoiner​‌‍﻿]');
final _spaces = RegExp(r'\s+');

/// Whether a reminder channel's [name] only repeats [label], such as the
/// default name "Instagram ส่วนตัว" next to the kind "Instagram ส่วนตัว", so
/// a screen shows it once (owner's emulator walk, 2026-12-17). Trimmed,
/// case-insensitive and blind to the invisible joiners the app inserts; a
/// name of the member's own always shows.
bool reminderNameRepeats(String? name, String label) {
  String plain(String value) => value
      .replaceAll(_invisibleCharacters, '')
      .replaceAll(_spaces, ' ')
      .trim()
      .toLowerCase();
  return name != null && plain(name).isNotEmpty && plain(name) == plain(label);
}

/// Whether a reminder post on [plan] uses no post credit: Pro and Business
/// (owner decision 2026-12-16; the server fixes `Post.unitFree` from the plan
/// when the post is made). Basic and Starter use one per channel.
bool reminderPostsFreeOnPlan(String? plan) {
  final value = plan?.trim().toUpperCase();
  return value == 'PRO' || value == 'BUSINESS';
}

/// Post credits a send to [platforms] (API values) uses on [plan]: one per
/// channel, reminder channels as [reminderPostsFreeOnPlan] says. Every screen
/// that names a cost and every check before a send counts with this, so they
/// agree with each other and with the server.
int postCreditsCharged(String? plan, Iterable<String> platforms) {
  final freeReminders = reminderPostsFreeOnPlan(plan);
  return platforms
      .where((platform) => !(freeReminders && isReminderPlatformCode(platform)))
      .length;
}

/// One reminder row's step in a few words: before its time, waiting for the
/// member, or how it ended. Thai or English; callers translate the English.
String reminderStateLabel(ReminderState state, {required bool isThai}) =>
    switch (state) {
      ReminderState.waiting => isThai ? 'รอเวลาเตือน' : 'Reminder scheduled',
      ReminderState.due => isThai ? 'รอคุณโพสต์' : 'Waiting for you to post',
      ReminderState.posted => isThai ? 'คุณโพสต์แล้ว' : 'You posted',
      ReminderState.notPosted => isThai ? 'ไม่ได้โพสต์' : 'Not posted',
      ReminderState.expired => isThai ? 'หมดเวลาโพสต์' : 'Time ran out',
      ReminderState.notSent =>
        isThai ? 'ส่งการแจ้งเตือนไม่ได้' : 'Reminder not sent',
    };

/// [reminderStateLabel] in [languageCode].
String reminderStateText(ReminderState state, String languageCode) =>
    postDeeTextForLocale(
        languageCode,
        reminderStateLabel(state, isThai: true),
        reminderStateLabel(state, isThai: false));

/// The reason line of a reminder row PostDee could not send or the member
/// did not post, from its `errorMessage`; null for any other text.
String? reminderErrorText(String message, String languageCode) {
  String text(String thai, String english) =>
      postDeeTextForLocale(languageCode, thai, english);
  return switch (message.trim()) {
    reminderNotPostedError =>
      text('คุณบอกว่ายังไม่ได้โพสต์', 'You said you did not post it.'),
    reminderExpiredError => text('ไม่ได้ตอบภายใน 7 วันหลังแจ้งเตือน',
        'No answer within 7 days of the reminder.'),
    reminderChannelRemovedError => text(
        'ช่องทางแจ้งเตือนนี้ถูกลบก่อนถึงเวลา จึงไม่ได้แจ้งเตือน',
        'This reminder channel was removed before its time, so no reminder was sent.'),
    reminderNotSentError => text('PostDee ส่งการแจ้งเตือนไม่ได้',
        'PostDee could not send the reminder.'),
    _ => null,
  };
}

/// The reminder rows of [post].
Iterable<PostPlatformResult> reminderRowsOf(PostSummaryResult post) =>
    post.platformResults.where((result) => result.isReminder);

/// Whether [post] has a reminder the member still has to answer.
bool postWaitsForMember(PostSummaryResult post) => reminderRowsOf(post)
    .any((result) => result.reminderState == ReminderState.due);

/// Whether [post] goes only to reminder channels.
bool isReminderOnlyPost(PostSummaryResult post) =>
    post.platformResults.isNotEmpty &&
    post.platformResults.every((result) => result.isReminder);

/// A sending post whose only unfinished rows wait for the member: nothing
/// changes on its own until they answer (or 7 days pass), so lists need
/// not read it again every 30 seconds.
bool postOnlyWaitsForMember(PostSummaryResult post) {
  final open = post.platformResults.where((result) {
    final status = result.status.trim().toUpperCase();
    return status != 'PUBLISHED' && status != 'FAILED';
  }).toList();
  return open.isNotEmpty &&
      open.every((result) => result.reminderState == ReminderState.due);
}

/// The status of a post with reminder rows, or null to use the usual one.
/// A post that waits for the member says so first; a post that goes only to
/// reminder channels never says "sent" or "published".
PostStatusInfo? reminderPostStatusInfo(
  PostSummaryResult post, {
  String languageCode = 'th',
  bool compact = false,
}) {
  PostStatusInfo info(String thai, String english, IconData icon,
          PostStatusTone tone, {bool waitsForMember = false}) =>
      PostStatusInfo(
        label: postDeeTextForLocale(languageCode, thai, english),
        icon: icon,
        tone: tone,
        waitsForMember: waitsForMember,
      );
  if (postWaitsForMember(post)) {
    return info('รอคุณโพสต์', 'Waiting for you to post',
        Icons.touch_app_outlined, PostStatusTone.waiting,
        waitsForMember: true);
  }
  if (!isReminderOnlyPost(post)) return null;
  final states = [
    for (final result in post.platformResults) result.reminderState!,
  ];
  switch (post.status.trim().toUpperCase()) {
    case 'QUEUED':
    case 'PUBLISHING':
      return post.scheduledAt != null
          ? info(compact ? 'รอเตือน' : 'รอเวลาเตือน', 'Reminder scheduled',
              Icons.schedule, PostStatusTone.waiting)
          : info('รอแจ้งเตือน', 'Reminder pending', Icons.hourglass_top,
              PostStatusTone.neutral);
    case 'PUBLISHED':
      return info('คุณโพสต์แล้ว', 'You posted', Icons.check_circle_outline,
          PostStatusTone.done);
    case 'PARTIAL_PUBLISHED':
      return info(compact ? 'โพสต์บางส่วน' : 'โพสต์แล้วบางช่องทาง',
          'Posted to some', Icons.info_outline, PostStatusTone.waiting);
    case 'FAILED':
      if (states.every((state) => state == ReminderState.notPosted)) {
        return info('ไม่ได้โพสต์', 'Not posted', Icons.remove_circle_outline,
            PostStatusTone.neutral);
      }
      if (states.contains(ReminderState.notSent)) {
        return info('ส่งการแจ้งเตือนไม่ได้', 'Reminder not sent',
            Icons.error_outline, PostStatusTone.problem);
      }
      return info('หมดเวลาโพสต์', 'Time ran out', Icons.error_outline,
          PostStatusTone.problem);
  }
  return null;
}
