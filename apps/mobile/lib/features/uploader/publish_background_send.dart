import 'package:flutter/widgets.dart';

import '../../core/platform/postdee_background_send.dart';
import 'clip_group_localizations.dart';
import 'publish_flow_localizations.dart';
import 'publish_flow_screen.dart';

// What the sending notification and the notices around a send say when the
// send may go on while the member is in another app (owner decision
// 2026-12-11; PostDeeBackgroundSend). The Thai copy lives in
// publish_flow_localizations.dart, which translates it.

/// The sending notification for [progress]: the step, the clip set part
/// when there is one, and the whole send's percent.
BackgroundSendStatus publishBackgroundStatus(
    BuildContext context, PublishFlowProgress progress) {
  final step = localizePublishFlowMessage(context, progress.title);
  final part = progress.partLabel;
  return BackgroundSendStatus(
    title: localizePublishFlowMessage(context, publishSendingNotificationTitle),
    text: part == null ? step : '$part · $step',
    percent: (progress.fraction * 100).round().clamp(0, 100),
  );
}

/// Left when PostDee received the post while the member was away. Quiet:
/// the post's result push follows.
BackgroundSendNotice publishBackgroundDoneNotice(BuildContext context,
        {required bool isScheduled}) =>
    BackgroundSendNotice(
      title: localizePublishFlowMessage(context,
          isScheduled ? 'ตั้งเวลาโพสต์แล้ว' : 'PostDee รับโพสต์แล้ว'),
      text: localizePublishFlowMessage(context, publishDoneNoticeText),
    );

/// Left when the send failed while the member was away; Try again is in the
/// app.
BackgroundSendNotice publishBackgroundFailedNotice(BuildContext context) =>
    BackgroundSendNotice(
      title: localizePublishFlowMessage(context, 'ส่งโพสต์ไม่สำเร็จ'),
      text: localizePublishFlowMessage(context, publishFailedNoticeText),
      needsAttention: true,
    );

/// Left when a check stopped the send while the member was away (credits,
/// the phone check, a schedule limit); the app explains why.
BackgroundSendNotice publishBackgroundStoppedNotice(BuildContext context) =>
    BackgroundSendNotice(
      title: localizePublishFlowMessage(context, publishStoppedNoticeTitle),
      text: localizePublishFlowMessage(context, publishStoppedNoticeText),
      needsAttention: true,
    );

/// The review step's notice above Send.
String reviewSendNotice(BuildContext context) => localizePublishFlowMessage(
    context,
    PostDeeBackgroundSend.isSupported
        ? publishLeaveAppCancellableNotice
        : publishKeepOpenCancellableNotice);

/// The clip set review's line under its send progress.
String clipGroupSendNotice(BuildContext context) =>
    PostDeeBackgroundSend.isSupported
        ? clipGroupText(
            context,
            'ออกจากแอปได้ PostDee จะเตรียมและส่งคลิปต่อจนเสร็จ',
            'You can leave the app. PostDee keeps preparing and sending the clips until it finishes.')
        : clipGroupText(context, 'เปิดหน้านี้ไว้ระหว่างเตรียมและส่งข้อมูล',
            'Keep this screen open while clips are prepared and submitted.');
