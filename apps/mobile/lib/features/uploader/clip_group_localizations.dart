import 'package:flutter/material.dart';
import '../../core/localization/postdee_text.dart';

import '../../core/auth/auth_session.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../platforms/social_account_choice_sheet.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/postdee_date_format.dart';
import 'clip_group_draft.dart';
import 'clip_group_draft_store.dart';
import 'clip_group_part_numbers.dart';
import 'clip_group_submission.dart';
import 'clip_split_localizations.dart';
import 'first_comment_targets.dart';
import 'publish_draft.dart';
import 'uploader_localizations.dart';

String clipGroupText(BuildContext context, String thai, String english) =>
    uploaderText(context, thai, english);

String clipGroupPartLabel(
    BuildContext context, ClipGroupDraft group, ClipGroupItem item,
    {String? platformApiValue}) {
  final labels = <String, String>{};
  for (final platform in platformApiValue == null
      ? item.platformApiValues
      : [platformApiValue]) {
    // The same numbers the part's captions carry (clip_group_part_numbers).
    final part = clipGroupPartNumber(group, item, platform);
    labels[platform] = part == null
        ? clipGroupText(context, 'คลิปเต็ม', 'Full clip')
        : clipGroupText(context, 'ตอน ${part.number}/${part.total}',
            'Part ${part.number}/${part.total}');
  }
  if (labels.values.toSet().length == 1) return labels.values.first;
  return labels.entries.map((entry) {
    final platform = SocialPlatform.values
        .where((platform) => platform.apiValue == entry.key)
        .firstOrNull;
    return '${platform?.localizedLabel(postDeeLanguageCode(context)) ?? entry.key} · ${entry.value}';
  }).join(' · ');
}

String clipGroupConsentLabel(BuildContext context, ClipGroupDraft group,
        ClipGroupItem item, String platformApiValue) =>
    '${clipGroupPartLabel(context, group, item, platformApiValue: platformApiValue)} · '
    '${formatClipSplitTime(item.sourceStartSeconds)}–${formatClipSplitTime(item.sourceEndSeconds)}';

String clipGroupReceiptStatusText(BuildContext context, ClipGroupItem item) =>
    switch (item.acceptedPostStatus?.toUpperCase()) {
      'QUEUED' => clipGroupText(context, 'เข้าคิวแล้ว', 'Queued'),
      'PUBLISHING' =>
        clipGroupText(context, 'กำลังส่ง', 'Sending'),
      'PUBLISHED' =>
        clipGroupText(context, 'ส่งสำเร็จแล้ว', 'Sent'),
      'PARTIAL_PUBLISHED' =>
        clipGroupText(context, 'ส่งสำเร็จบางช่องทาง', 'Partially sent'),
      'FAILED' => clipGroupText(context, 'ส่งไม่สำเร็จ', 'Not sent'),
      _ => clipGroupText(
          context, 'PostDee รับแล้ว · ยังไม่รู้ผลส่ง', 'Received by PostDee · Result not known yet'),
    };

String clipGroupActivityText(
        BuildContext context, ClipGroupSubmissionProgress progress) =>
    switch (progress.activity) {
      ClipGroupSubmissionActivity.confirmingSettings =>
        clipGroupText(context, 'กำลังยืนยันการตั้งค่า', 'Confirming settings'),
      ClipGroupSubmissionActivity.recovering => clipGroupText(
          context, 'กำลังตรวจว่าเคยส่งหรือยัง', 'Checking for an earlier send'),
      ClipGroupSubmissionActivity.preparingMedia =>
        clipGroupText(context, 'กำลังเตรียมคลิป', 'Preparing video'),
      ClipGroupSubmissionActivity.uploadingVideo =>
        clipGroupText(context, 'กำลังอัปโหลดคลิป', 'Uploading video'),
      ClipGroupSubmissionActivity.uploadingCover =>
        clipGroupText(context, 'กำลังอัปโหลดหน้าปก', 'Uploading cover'),
      ClipGroupSubmissionActivity.creatingPost => clipGroupText(
          context, 'กำลังสร้างโพสต์', 'Creating post'),
      ClipGroupSubmissionActivity.finalizing => clipGroupText(
          context, 'กำลังยืนยันรายการ', 'Finalizing post'),
      _ => progress.stage == ClipGroupSubmissionStage.accepted
          ? clipGroupText(context, 'PostDee รับแล้ว', 'Received by PostDee')
          : clipGroupText(context, 'กำลังตรวจความพร้อม', 'Checking readiness'),
    };

/// Only recognized app-owned reasons are displayed. Unknown errors never expose
/// exception names, provider responses, or untranslated technical details.
String clipGroupErrorText(BuildContext context, Object? error) {
  final fallback = clipGroupText(
      context,
      'ดำเนินการกับชุดคลิปไม่สำเร็จ ดูรายการโพสต์ก่อนลองใหม่ จะได้ไม่โพสต์ซ้ำ',
      'Could not complete this set. Check your post list before trying again, so nothing is posted twice.');
  if (error == null) return fallback;
  if (error is AuthSessionChangedException) {
    return clipGroupText(
        context,
        'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง',
        'You switched PostDee accounts. Please reopen this set.');
  }
  if (error is ClipGroupAccountSetUnavailableException) {
    return accountSetUnavailableText(
        context,
        error.setName ?? socialAccountSetDefaultLabel(context, error.setNumber),
        canChoose: false);
  }
  if (error is ClipGroupSubmissionException) {
    final (thai, english) = switch (error.problem) {
      ClipGroupSubmissionProblem.cancelled => (
          'หยุดส่งแล้ว คลิปที่ PostDee รับแล้วจะยังส่งตามเดิม',
          'Stopped. Clips PostDee already has will still be sent.'
        ),
      ClipGroupSubmissionProblem.alreadyRunning => (
          'ชุดนี้กำลังส่งอยู่ กรุณารอสักครู่ก่อนลองใหม่',
          'This set is already being sent. Wait a moment, then try again.'
        ),
      ClipGroupSubmissionProblem.groupChanged => (
          'ชุดคลิปเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง',
          'This set changed. Reopen it before submitting.'
        ),
      ClipGroupSubmissionProblem.missingDraft => (
          'ไม่พบบางคลิปในชุดนี้ กรุณาตรวจฉบับร่างก่อนส่ง',
          'Some clips of this set are missing. Check Drafts before sending.'
        ),
      ClipGroupSubmissionProblem.draftChanged => (
          'คลิปบางรายการเปลี่ยนแล้ว กรุณาตรวจชุดคลิปอีกครั้ง',
          'Some clips changed. Review the set again.'
        ),
      ClipGroupSubmissionProblem.invalidMember => (
          'ข้อมูลคลิปบางรายการไม่ตรงกับชุด กรุณาเปิดชุดคลิปใหม่',
          'Some clip details do not match the set. Reopen it.'
        ),
      ClipGroupSubmissionProblem.scheduleTimePassed => (
          'เวลาโพสต์ของบางคลิปผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งอีกครั้ง',
          'The posting time of some clips has passed. Choose a new time, then send again.'
        ),
      ClipGroupSubmissionProblem.unconfirmed => (
          'กรุณาตรวจแคปชั่น การตั้งค่า และเวลาส่งแต่ละคลิปก่อนยืนยันอีกครั้ง',
          'Review each clip’s caption, settings, and posting time before confirming again.'
        ),
      ClipGroupSubmissionProblem.checkpointFailed => (
          'ยังยืนยันผลการส่งครั้งก่อนไม่ได้ ดูในรายการโพสต์ก่อนลองใหม่ จะได้ไม่โพสต์ซ้ำ',
          'We could not confirm what happened to the earlier send. Check your post list before trying again, so nothing is posted twice.'
        ),
    };
    return clipGroupText(context, thai, english);
  }
  final message = switch (error) {
    ClipGroupDraftException() => error.message,
    PublishDraftValidationException() => error.message,
    ApiException() => error.message,
    _ => null,
  };
  String? recognized;
  if (message != null) {
    final english = _clipGroupErrors[message];
    if (english != null) {
      recognized = clipGroupText(context, message, english);
    } else {
      final localized = localizeUploaderMessage(context, message);
      if (!uploaderUsesThai(context) &&
          localized != message &&
          !RegExp(r'[\u0E00-\u0E7F]').hasMatch(localized) &&
          !localized.contains('Exception') &&
          !localized.contains('<')) {
        recognized = localized;
      } else if (uploaderUsesThai(context) &&
          (_existingValidationMessages.contains(message) ||
              _knownValidationPattern.hasMatch(message) ||
              // A part refused by a platform's daily limit (2026-11-24).
              isPlatformDailyLimitMessage(message))) {
        recognized = message;
      }
    }
  }
  return apiErrorMessage(error,
      languageCode: postDeeLanguageCode(context),
      fallbackMessage: recognized ?? fallback);
}

/// Explains a set send that stopped with parts still waiting. "Some did not
/// go through" only once PostDee has received at least one part ([received]);
/// before that the cause alone is the whole story (2026-12-02 POCO check: a
/// daily limit refused the set before anything was sent).
String clipGroupIncompleteText(
    BuildContext context, int received, Object? cause) {
  if (received == 0) return clipGroupErrorText(context, cause);
  final summary = clipGroupText(
      context,
      'บางคลิปส่งไม่สำเร็จ ดูในรายการโพสต์ก่อนส่งส่วนที่เหลือ',
      'Some did not go through. Check your post list before sending the rest.');
  if (cause == null) return summary;
  final reason = clipGroupErrorText(context, cause);
  return reason == summary ? summary : '$summary\n$reason';
}

final _knownValidationPattern = RegExp(
    r'^(?:ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด (?:36[0-5]|3[0-5][0-9]|[12][0-9]{2}|[1-9][0-9]?) วัน กรุณาเลือกเวลาใหม่|บัญชี (?:TikTok|YouTube Shorts|Instagram Reels|Facebook Page Reels) เปลี่ยนแล้ว กรุณารีเฟรชช่องทางและตรวจทานใหม่|TikTok ต้องใช้คลิปยาวไม่เกิน (?:(?:\d+) นาที(?: \d+ วินาที)?|\d+ วินาที))(?: จึงโพสต์ช่องทางนี้ไม่ได้| กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่| กรุณาตรวจรายการเดิมก่อนเริ่มรายการโพสต์ใหม่)?$');

const _clipGroupErrors = <String, String>{
  reminderMixedSendMessage: reminderMixedSendEnglishMessage,
  // A part whose first comment is longer than TikTok or Threads takes.
  tikTokFirstCommentTooLongMessage: tikTokFirstCommentTooLongEnglishMessage,
  threadsFirstCommentTooLongMessage: threadsFirstCommentTooLongEnglishMessage,
  'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง':
      'You switched PostDee accounts. Please reopen this set.',
  'เปิดพื้นที่เก็บชุดคลิปไม่ได้ กรุณาลองใหม่':
      'Could not open draft storage. Please try again.',
  'ไม่พบข้อมูลชุดคลิป กรุณาตรวจรายการฉบับร่าง':
      'This set could not be found. Check Drafts.',
  'เปิดชุดคลิปนี้ไม่ได้ กรุณาเปิดจากหน้าฉบับร่างอีกครั้ง': 'Could not open this set. Open it again from Drafts.',
  'คลิปนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข':
      'This clip was already being sent. Check your post list before editing.',
  'ร่างนี้เคยเริ่มส่งแล้ว ดูผลในรายการโพสต์ก่อนแก้ไข':
      'This draft was already being sent. Check your post list before editing.',
  'รายการคลิปเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง': 'The clip list changed. Reopen this set.',
  'บันทึกหน้าปกไม่สำเร็จ กรุณาลองใหม่': 'Could not save the cover. Please try again.',
  'ชุดคลิปเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง':
      'This set changed. Reopen it before submitting.',
  'ไม่พบคลิปบางรายการ ร่างที่เหลือยังอยู่ กรุณาตรวจชุดคลิป':
      'Some clips are missing. The remaining drafts are safe. Review the set.',
  'บัญชีของช่องทางเปลี่ยนแล้ว กรุณาตรวจช่องทางของชุดคลิปอีกครั้ง':
      'A channel’s account changed. Review the channels for this set again.',
  'ไม่พบไฟล์คลิปบางรายการ กรุณาตรวจชุดคลิปก่อนส่ง':
      'Some local clip files are missing. Check the set before submitting.',
  'ไม่พบคลิปบางรายการในชุด กรุณาตรวจในหน้าฉบับร่าง':
      'Some clips are missing from this set. Check Drafts.',
  'ยืนยันเบอร์โทรก่อนส่งชุดคลิป':
      'Verify your phone number before sending this set.',
  'ยังยืนยันผลการส่งครั้งก่อนไม่ได้ ดูในรายการโพสต์ก่อนลองใหม่ จะได้ไม่โพสต์ซ้ำ':
      'We could not confirm what happened to the earlier send. Check your post list before trying again, so nothing is posted twice.',
  'เวลาโพสต์ของบางคลิปผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งอีกครั้ง':
      'The posting time of some clips has passed. Choose a new time, then send again.',
  'เวลาโพสต์ของคลิปนี้ผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งต่อได้เลย ไม่ต้องอัปโหลดซ้ำ':
      'This clip’s posting time has passed. Choose a new time and send again. It will not be uploaded again.',
  'เลือกวันและเวลาของทุกคลิปให้ครบ': 'Choose a date and time for every clip.',
  'การส่งครั้งก่อนยังไม่เสร็จ ดูรายละเอียดในรายการโพสต์':
      'The earlier send has not finished. Check it in your post list.',
  'ข้อมูลการตรวจคลิปเปลี่ยนแล้ว กรุณาตรวจชุดคลิปอีกครั้ง':
      'The reviewed clip details changed. Review the set again.',
  'คลิปหรือเวลาส่งเปลี่ยนแล้ว กรุณาตรวจชุดคลิปอีกครั้ง':
      'A clip or its posting time changed. Review the set again.',
  'ส่งคลิปนี้ไม่สำเร็จ คลิปที่เหลือยังอยู่ในชุด':
      'This clip was not sent. The other clips are still in the set.',
  'ไม่พบไฟล์วิดีโอของคลิปนี้ในเครื่อง':
      'This clip’s local video file is missing. Check Drafts.',
  'บางช่องทางในชุดคลิปยังไม่พร้อม กรุณาตรวจว่ายังเชื่อมช่องทางอยู่':
      'Some channels are not ready. Check that they are still connected.',
  'ยังไม่ได้ยืนยันการตั้งค่าบางคลิป ชุดคลิปยังอยู่ในฉบับร่าง':
      'Some clip settings have not been confirmed. This set is still in Drafts.',
  'บันทึกการตรวจคลิปไม่สำเร็จ กรุณาลองใหม่':
      'Could not save your check of this clip. Please try again.',
  'ตรวจเครดิตโพสต์ไม่สำเร็จ กรุณาลองใหม่':
      'Could not check your post credits. Please try again.',
  'เครดิตโพสต์ไม่พอสำหรับคลิปที่เหลือ':
      'Not enough post credits for the remaining clips.',
  'บันทึกชุดคลิปไม่สำเร็จ กรุณาเปิดฉบับร่างเพื่อตรวจรายการ':
      'Could not finish saving the set. Open Drafts to check its items.',
  'ข้อมูลชุดคลิปไม่ถูกต้อง กรุณาเปิดจากหน้าฉบับร่างอีกครั้ง': 'This set’s details are not valid. Open it again from Drafts.',
  'ชุดคลิปนี้เป็นของบัญชี PostDee อื่น กรุณาเข้าสู่ระบบด้วยบัญชีนั้น':
      'This set belongs to another PostDee account. Sign in with that account.',
  'อ่านข้อมูลชุดคลิปเดิมไม่ได้ กรุณาตรวจฉบับร่าง':
      'Could not read this set. Check Drafts before retrying.',
  'ไม่พบฉบับร่างต้นฉบับของชุดคลิป กรุณาตรวจในหน้าฉบับร่าง':
      'The original draft for this set is missing. Check Drafts.',
  'ฉบับร่างเป็นส่วนหนึ่งของชุดคลิปอื่น กรุณาเปิดหน้าฉบับร่างอีกครั้ง':
      'A draft belongs to another set. Reopen Drafts.',
  'ชุดคลิปนี้มีข้อความมากเกินไป ลองย่อแคปชั่นแล้วบันทึกอีกครั้ง':
      'This set has too much text. Shorten the captions and save again.',
  'บันทึกชุดคลิปไม่สำเร็จ กรุณาลองใหม่': 'Could not save this set. Please try again.',
  'ยืนยันบัญชีไม่ได้ กรุณาเข้าสู่ระบบอีกครั้ง': 'The account could not be verified. Sign in again.',
  'เปิดที่เก็บฉบับร่างไม่ได้ กรุณาเปิดหน้าฉบับร่างอีกครั้ง':
      'Could not open draft storage. Reopen Drafts and try again.',
  'คลิปในชุดเปลี่ยนแล้ว กรุณาเปิดชุดคลิปอีกครั้ง': 'The clips in this set changed. Reopen the set.',
  'แก้คลิปที่ PostDee รับแล้วไม่ได้ ดูในรายการโพสต์':
      'A clip PostDee already has cannot be changed. Check it in your post list.',
  'ไม่พบชุดคลิปนี้ กรุณาเปิดหน้าฉบับร่างอีกครั้ง': 'This set could not be identified. Reopen Drafts.',
  'อ่านไฟล์ชุดคลิปไม่ได้ กรุณาเปิดหน้าฉบับร่างอีกครั้ง':
      'Could not read the set file. Reopen Drafts and try again.',
};

const _existingValidationMessages = {
  'เพิ่มแคปชั่นก่อนโพสต์',
  'แคปชั่น TikTok ต้องไม่เกิน 2,200 ตัวอักษร',
  'บัญชีหรือตัวเลือก TikTok เปลี่ยนแล้ว กรุณาเปิดการตั้งค่า TikTok และยืนยันอีกครั้ง',
  // Older wording that saved parts may still hold.
  'บัญชีหรือตัวเลือก TikTok เปลี่ยนแล้ว กรุณาเปิดการตั้งค่า TikTok และยืนยันใหม่',
  'บันทึกร่างไม่สำเร็จ ตรวจสอบพื้นที่ว่างในเครื่อง',
  'บันทึกร่างในเครื่องไม่สำเร็จ',
  'ยังเปิดพื้นที่เก็บฉบับร่างในเครื่องไม่ได้',
  'ไม่พบไฟล์วิดีโอในเครื่อง',
  'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต',
  'วิดีโอมีสัดส่วนกว้างหรือสูงเกินไป จึงปรับขนาดให้ TikTok รับไม่ได้ กรุณาเลือกวิดีโอใหม่',
  'วิดีโอนี้กว้างหรือสูงเกินกว่าจะปรับให้ TikTok รับได้ กรุณาเลือกวิดีโออื่น',
  'ยังไม่แน่ใจว่าโพสต์นี้ส่งไปแล้วหรือยัง ดูรายการโพสต์ก่อนลองใหม่ จะได้ไม่โพสต์ซ้ำ',
  'ตรวจสอบแพ็กเกจไม่สำเร็จ กรุณาลองใหม่ก่อนตั้งเวลา',
  'YouTube Shorts ต้องใช้คลิปยาวไม่เกิน 3 นาที',
  'Instagram Reels ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 15 นาที',
};

String clipGroupDate(BuildContext context, DateTime value) =>
    postDeeDate(value, languageCode: postDeeLanguageCode(context));

/// A part's date and time side by side: "10 พ.ย. 2026 · 20:00".
String clipGroupDateTime(BuildContext context, DateTime value) =>
    postDeeDateTime(value, languageCode: postDeeLanguageCode(context));
