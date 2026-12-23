import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/postdee_line_breaks.dart';
import 'caption_localizations.dart';
import 'channel_localizations.dart';
import 'clip_file_gone_message.dart';
import 'device_storage_full.dart';
import 'first_comment_targets.dart';
import 'plan_prompt_copy.dart';
import 'review_localizations.dart';
import 'publish_submission_localizations.dart';
import 'uploader_failure_messages.dart';
import 'uploader_step_order.dart';

bool uploaderUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String uploaderText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// Why a clip set whose account set cannot post is not sent. It never names
/// the set, so the stored Thai reads the same in every language; the account
/// card names it ([accountSetUnavailableText]).
const clipGroupAccountSetIssueMessage =
    'บัญชีของชุดคลิปนี้ใช้โพสต์ไม่ได้แล้ว ตรวจบัญชีนี้ในหน้าเชื่อมต่อช่องทางก่อนส่ง';

/// The line for a post whose remembered account set ([label]: its name or
/// "Account N") cannot post now. A draft asks for a new choice; a clip set
/// that cannot change set ([canChoose] false) says why its parts wait.
String accountSetUnavailableText(BuildContext context, String label,
        {required bool canChoose}) =>
    canChoose
        ? uploaderText(
            context,
            '$label ที่บันทึกไว้กับโพสต์นี้ใช้โพสต์ไม่ได้แล้ว เลือกบัญชีที่จะโพสต์',
            '$label, saved with this post, can no longer be used to post. Choose the account to post to.')
        : uploaderText(
            context,
            '$label ใช้โพสต์ไม่ได้แล้ว ชุดคลิปนี้ต้องส่งไปบัญชีนี้ทั้งชุด ตรวจบัญชีนี้ในหน้าเชื่อมต่อช่องทางก่อนส่ง',
            '$label can no longer be used to post. This clip set goes to that account as a whole, so check it in Connect channels before sending.');

/// Only app-owned copy belongs here. Render filenames, captions, draft names,
/// and unrecognized provider text directly instead of passing them here.
String localizeUploaderMessage(BuildContext context, String message) {
  final localized = _localizeUploaderMessage(context, message);
  return localized == message
      ? message
      : translatePostDeeEnglish(postDeeLanguageCode(context), localized);
}

String _localizeUploaderMessage(BuildContext context, String message) {
  final apiMessage =
      localizeApiErrorMessage(message, postDeeLanguageCode(context));
  if (apiMessage != message) return apiMessage;
  // Older drafts may carry a picker exception. Never render its details.
  if (message.startsWith('เลือกวิดีโอไม่ได้: ')) {
    return uploaderText(context, 'เลือกวิดีโอไม่ได้ กรุณาลองใหม่อีกครั้ง',
        'Could not select the video. Please try again.');
  }
  if (uploaderUsesThai(context)) return message;
  final known = _englishMessages[message];
  if (known != null) return known;

  final splitDrafts = _wholeMatch(
      RegExp(
          r'^เตรียมแล้ว (\d+) ร่าง · ตรวจแคปชั่นทีละตอน เปิดตอนอื่นได้จากฉบับร่าง$'),
      message);
  if (splitDrafts != null) {
    return '${splitDrafts[1]} drafts prepared · Review captions for each part. Open other parts from Drafts.';
  }

  final step = _wholeMatch(
      RegExp(
          r'^ขั้นตอนที่ ([1-4]) จาก 4 · (เลือกคลิป|เขียนแคปชั่น|เลือกช่องทาง|ตรวจทาน)( เสร็จแล้ว)?$'),
      message);
  if (step != null) {
    final place = int.parse(step[1]!) - 1;
    // Indexed by step identity; the number is the step's place in the order.
    const titles = ['เลือกคลิป', 'เขียนแคปชั่น', 'เลือกช่องทาง', 'ตรวจทาน'];
    if (titles[UploaderStepOrder.order[place]] == step[2]) {
      return 'Step ${step[1]} of 4 · ${_englishMessages[step[2]]}${step[3] == null ? '' : ' · Completed'}';
    }
  }
  final drafts = _wholeMatch(RegExp(r'^ฉบับร่าง \((\d+)\)$'), message);
  if (drafts != null) return 'Drafts (${drafts[1]})';
  final channels =
      _wholeMatch(RegExp(r'^(\d+) ช่องทาง · เก็บในเครื่อง$'), message);
  if (channels != null) {
    return '${channels[1]} ${channels[1] == '1' ? 'channel' : 'channels'} · Stored on this device';
  }
  final footer = _wholeMatch(
      RegExp(r'^(เลือกแล้ว|ส่ง|ตั้งเวลาแยก|ตั้งเวลา|ยืนยันส่ง) (\d+) ช่องทาง$'),
      message);
  if (footer != null) {
    final channels =
        '${footer[2]} ${footer[2] == '1' ? 'channel' : 'channels'}';
    return switch (footer[1]) {
      'เลือกแล้ว' => '$channels selected',
      'ส่ง' => 'Send to $channels',
      'ตั้งเวลาแยก' => 'Schedule $channels separately',
      'ตั้งเวลา' => 'Schedule for $channels',
      _ => 'Confirm send to $channels',
    };
  }
  final frame = _wholeMatch(
      RegExp(r'^เลือกเฟรมที่ ((?:\d{2,}:)?[0-5]\d:[0-5]\d)$'), message);
  if (frame != null) return 'Selected frame at ${frame[1]}';
  final duration = _durationMessage(message, postDeeLanguageCode(context));
  if (duration != null) return duration;
  // The post ID is not part of this copy (launch audit C9).
  final recovered = _wholeMatch(
      RegExp(
          r'^โพสต์นี้ส่งไปก่อนแล้ว จึงไม่ส่งซ้ำ ร่างยังอยู่ในเครื่อง\n(PostDee รับแล้ว กำลังรอส่ง|รับรายการแล้ว กำลังรอส่ง|กำลังส่ง|ส่งสำเร็จ|ส่งสำเร็จเพียงบางช่องทาง|ส่งไม่สำเร็จ กรุณาตรวจรายละเอียดในรายการโพสต์|กรุณาตรวจสถานะในรายการโพสต์)$'),
      message);
  if (recovered != null) {
    final code = postDeeLanguageCode(context);
    return '${translatePostDeeEnglish(code, 'This post was already sent earlier, so it was not sent again. The draft is still on this device.')}\n${translatePostDeeEnglish(code, _recoveryStatuses[recovered[1]]!)}';
  }
  final separate = _separateScheduleMessage(context, message);
  if (separate != null) return separate;
  return localizePublishSubmissionMessage(
      context,
      localizeReviewMessage(
          context,
          localizeChannelMessage(
              context, localizeCaptionMessage(context, message))));
}

final _thaiScript = RegExp(r'[฀-๿]');
// The channel names of Thai source messages: platform names and the
// reminder kinds' Thai names ([thaiChannelLabel]).
final _channelLabels = thaiChannelLabels.map(RegExp.escape).join('|');
final _separatePastTime = RegExp(
    '^เวลาของ ($_channelLabels) ผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลย\$');
final _separatePartial = RegExp(
    r'^(?:PostDee รับแล้ว|รับรายการแล้ว) (\d+) จาก (\d+) ช่องทาง ช่องทางที่เหลือยังไม่ได้ส่ง\n([\s\S]+)$');
final _separateRecovered = RegExp(
    r'^(?:ส่งไปก่อนแล้ว|พบรายการเดิม) (\d+) จาก (\d+) ช่องทาง (?:จึงไม่ส่งซ้ำ|ไม่ได้ส่งซ้ำ) ร่างยังอยู่ในเครื่อง$');

/// Separate per-channel posting copy. Only known channel names and counts are
/// accepted as values; the failure cause after the partial prefix is itself
/// app copy and is localized on its own.
String? _separateScheduleMessage(BuildContext context, String message) {
  final pastTime = _wholeMatch(_separatePastTime, message);
  if (pastTime != null) {
    final channel =
        channelLabelInLanguage(pastTime[1]!, postDeeLanguageCode(context));
    return 'The time for $channel has passed. Choose a new time or Post now.';
  }
  final recovered = _wholeMatch(_separateRecovered, message);
  if (recovered != null) {
    return 'Already sent earlier for ${recovered[1]} of ${recovered[2]} channels, so it was not sent again. The draft is still on this device.';
  }
  final partial = _wholeMatch(_separatePartial, message);
  if (partial == null) return null;
  final languageCode = postDeeLanguageCode(context);
  var cause = localizeUploaderMessage(context, partial[3]!);
  if (_thaiScript.hasMatch(cause)) {
    cause = translatePostDeeEnglish(languageCode,
        'Something went wrong while sending your post. Check your internet and try again.');
  }
  final prefix = translatePostDeeEnglish(languageCode,
      'Received by PostDee: ${partial[1]} of ${partial[2]} channels. The other channels were not sent.');
  return '$prefix\n$cause';
}

RegExpMatch? _wholeMatch(RegExp pattern, String message) {
  final match = pattern.firstMatch(message);
  return match != null && match.start == 0 && match.end == message.length
      ? match
      : null;
}

String? _durationMessage(String message, String languageCode) {
  String translated(String value) =>
      translatePostDeeEnglish(languageCode, value);
  var base = message;
  var suffix = '';
  for (final entry in _durationSuffixes.entries) {
    if (message.endsWith(entry.key)) {
      base = message.substring(0, message.length - entry.key.length);
      suffix = entry.value;
      break;
    }
  }
  final known = _durationMessages[base];
  if (known != null) return '${translated(known)}${translated(suffix)}';
  // A reminder kind has its brand's limit under its own name.
  for (final platform in SocialPlatform.values) {
    final name = thaiChannelLabel(platform);
    if (!platform.isReminder || !base.startsWith('$name ')) continue;
    final brand = platform.brand.label;
    final limit = _durationMessages[base.replaceFirst(name, brand)];
    if (limit == null) return null;
    final sentence = translated(limit)
        .replaceFirst(brand, platform.localizedLabel(languageCode));
    return '$sentence${translated(suffix)}';
  }
  final tikTok = _wholeMatch(
      RegExp(
          r'^TikTok ต้องใช้คลิปยาวไม่เกิน (?:(\d+) นาที(?: (\d+) วินาที)?|(\d+) วินาที)$'),
      base);
  if (tikTok == null) return null;
  final minutes = tikTok[1];
  final seconds = tikTok[2] ?? tikTok[3];
  final limit = [
    if (minutes != null)
      translated('$minutes ${minutes == '1' ? 'minute' : 'minutes'}'),
    if (seconds != null)
      translated('$seconds ${seconds == '1' ? 'second' : 'seconds'}'),
  ].join(' ');
  return '${translated('TikTok requires a video no longer than $limit')}${translated(suffix)}';
}

const _durationMessages = <String, String>{
  'YouTube Shorts ต้องใช้คลิปยาวไม่เกิน 3 นาที':
      'YouTube Shorts requires a video no longer than 3 minutes',
  'Instagram Reels ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 15 นาที':
      'Instagram Reels requires a video from 3 seconds to 15 minutes long',
  'Facebook Reels ต้องใช้คลิปยาวตั้งแต่ 3 วินาทีถึง 1 นาที 30 วินาที':
      'Facebook Reels requires a video from 3 seconds to 1 minute 30 seconds long',
  'Threads ต้องใช้คลิปยาวไม่เกิน 5 นาที':
      'Threads requires a video no longer than 5 minutes',
};

const _durationSuffixes = <String, String>{
  ' จึงโพสต์ช่องทางนี้ไม่ได้': '. This video cannot be posted to this channel.',
  ' กรุณายกเลิกช่องทางนี้หรือเลือกคลิปใหม่':
      '. Deselect this channel or choose another video.',
  // The clip step names the long-clip box's tiles below the message.
  ' เลือก “ตัดคลิปให้พอดี” หรือ “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่':
      '. Choose “Trim video to fit” or “Split into parts” below, or choose another video.',
  ' เลือก “ตัดคลิปให้พอดี” ด้านล่าง หรือเลือกคลิปใหม่':
      '. Choose “Trim video to fit” below, or choose another video.',
  ' เลือก “แบ่งเป็นหลายตอน” ด้านล่าง หรือเลือกคลิปใหม่':
      '. Choose “Split into parts” below, or choose another video.',
  ' กรุณาตรวจรายการเดิมก่อนเริ่มรายการโพสต์ใหม่':
      '. Check the original submission before starting a new post request.',
  ' กรุณาตรวจโพสต์เดิมก่อนส่งอีกครั้ง':
      '. Check the earlier post before sending again.',
};

const _recoveryStatuses = <String, String>{
  'PostDee รับแล้ว กำลังรอส่ง': 'Received by PostDee, waiting to send',
  'รับรายการแล้ว กำลังรอส่ง': 'Received by PostDee, waiting to send',
  'กำลังส่ง': 'Sending',
  'ส่งสำเร็จ': 'Sent',
  'ส่งสำเร็จเพียงบางช่องทาง': 'Partially sent',
  'ส่งไม่สำเร็จ กรุณาตรวจรายละเอียดในรายการโพสต์':
      'Failed. Check the post details',
  'กรุณาตรวจสถานะในรายการโพสต์': 'Check the status in your posts',
};

const _englishMessages = <String, String>{
  clipGroupAccountSetIssueMessage:
      "This clip set's account can no longer be used to post. Check it in Connect channels before sending.",
  tikTokFirstCommentTooLongMessage: tikTokFirstCommentTooLongEnglishMessage,
  threadsFirstCommentTooLongMessage: threadsFirstCommentTooLongEnglishMessage,
  'รอเตรียมคลิปให้เสร็จก่อน แล้วกดถัดไปอีกครั้ง':
      'Wait for the clip to finish preparing, then tap Next again.',
  'รอเตรียมคลิปให้เสร็จก่อน แล้วค่อยบันทึกฉบับร่าง':
      'Wait for the clip to finish preparing, then save the draft.',
  'เลือกวิดีโอไม่ได้ กรุณาลองใหม่อีกครั้ง':
      'Could not select the video. Please try again.',
  'อ่านขนาดวิดีโอไม่ได้ กรุณาเลือกวิดีโออื่น':
      'Could not read this video. Choose another video.',
  'กรุณาอนุญาตให้ PostDee เข้าถึงรูปภาพและวิดีโอในการตั้งค่า แล้วลองใหม่':
      'Allow PostDee to access photos and videos in Settings, then try again.',
  'เก็บเป็นฉบับร่างไว้ในเครื่องเพื่อกลับมาแก้ต่อ ยังไม่ส่งไปโซเชียลและไม่ใช้เครดิตโพสต์':
      'Save a draft on this phone to finish later. Nothing is sent and no post credits are used.',
  'ลงชื่อเข้าใช้ก่อน แล้วจึงเก็บคลิปที่แบ่งไว้เป็นฉบับร่าง':
      'Sign in before saving split parts as drafts.',
  'เปิดพื้นที่เก็บร่างไม่ได้ กรุณาลองอีกครั้ง':
      'Could not open draft storage. Please try again.',
  'เตรียมคลิปไม่ครบ มีบางร่างที่เก็บไว้ กรุณาตรวจรายการฉบับร่างก่อนลองใหม่':
      'Preparation did not finish. Some drafts remain. Check Drafts before retrying.',
  'เตรียมคลิปไม่สำเร็จ ต้นฉบับยังอยู่ ตรวจพื้นที่ว่างในเครื่องแล้วลองใหม่':
      'Preparation failed. Your original is safe. Check free space on your phone and try again.',
  'หยุดเตรียมคลิปแล้ว ต้นฉบับยังอยู่ในฉบับร่าง':
      'Preparation stopped. Your original is still in Drafts.',
  'หยุดเตรียมคลิปแล้ว คลิปยังอยู่ในโพสต์นี้':
      'Preparation stopped. Your clip is still in this post.',
  'แบ่งคลิปไม่สำเร็จ ตรวจสอบพื้นที่ว่างแล้วลองใหม่ ต้นฉบับยังอยู่ในฉบับร่าง':
      'Could not split the video. Check available storage and retry. Your original is still in Drafts.',
  'แบ่งคลิปไม่สำเร็จ ต้นฉบับยังอยู่ กรุณาลองอีกครั้ง':
      'Could not split the video. Your original is safe. Please try again.',
  'สร้างโพสต์ใหม่': 'Create post',
  'แก้ไขฉบับร่าง': 'Edit draft',
  'อัปโหลดครั้งเดียว แล้วเลือกช่องทางที่ต้องการ':
      'Upload once, then choose your channels.',
  'ปิดหน้าสร้างโพสต์': 'Close create post',
  'เลือกคลิป': 'Choose video',
  'เขียนแคปชั่น': 'Write caption',
  'เลือกช่องทาง': 'Choose channels',
  'ตรวจทาน': 'Review',
  'คลิป': 'Video',
  'แคปชั่น': 'Caption',
  'ช่องทาง': 'Channels',
  'เริ่มจากคลิปแนวตั้งที่อยากโพสต์':
      'Start with the vertical video you want to post.',
  'เลือกวิดีโอ': 'Choose a video',
  'เปลี่ยนคลิป': 'Change video',
  'เลือกหน้าปก': 'Choose cover',
  'เปลี่ยนหน้าปก': 'Change cover',
  'ดูคลิป': 'Watch',
  'เลือกคลิปก่อน': 'Choose a video first',
  'เลือกคลิปแล้ว': 'Video selected',
  'กำลังเตรียมคลิป...': 'Preparing clip...',
  'กำลังดำเนินการ...': 'Please wait...',
  'แคปชั่นแก้ไขได้': 'Caption can be edited',
  'กำลังตรวจบัญชี...': 'Checking accounts...',
  'ยืนยันตั้งเวลา': 'Confirm schedule',
  'แก้แคปชั่นก่อนส่ง': 'Edit the caption before sending',
  'ตรวจปลายทางก่อนส่ง': 'Check destinations before sending',
  'ถัดไป: เลือกคลิป': 'Next: Video',
  'ถัดไป: เขียนแคปชั่น': 'Next: Caption',
  'ถัดไป: เลือกช่องทาง': 'Next: Channels',
  'ถัดไป: ตรวจทาน': 'Next: Review',
  'ย้อนกลับ': 'Back',
  'บันทึกร่าง': 'Save draft',
  'กำลังบันทึก...': 'Saving...',
  'บันทึกแล้ว': 'Saved',
  'กำลังเปิดฉบับร่าง...': 'Opening draft...',
  'เก็บโพสต์นี้ไว้ไหม?': 'Keep this post?',
  'มีข้อมูลที่ยังไม่ได้บันทึก กลับมาแก้ต่อได้จากฉบับร่าง':
      'You have unsaved changes. You can continue editing from drafts.',
  'แก้ไขต่อ': 'Keep editing',
  'ออกโดยไม่บันทึก': 'Leave without saving',
  'บันทึกและออก': 'Save and exit',
  'ฉบับร่างในเครื่อง': 'Drafts on this device',
  'ยังไม่อัปโหลด ไม่ส่งไปโซเชียล และไม่ใช้เครดิตโพสต์':
      'Not uploaded, not sent anywhere, and no post credits used.',
  'ฉบับร่างเก็บสำเนาคลิปและหน้าปกไว้ในเครื่องนี้เท่านั้น เปิดจากเครื่องอื่นไม่ได้ และอาจถูกรวมในข้อมูลสำรองของเครื่อง':
      "Drafts keep a copy of your video and cover on this phone only. They do not appear on other devices and may be included in the phone's backup.",
  'ยังไม่มีฉบับร่าง': 'No drafts yet',
  'ลบฉบับร่าง': 'Delete draft',
  'ลบฉบับร่างนี้?': 'Delete this draft?',
  'สำเนาคลิปและหน้าปกในฉบับร่างนี้จะถูกลบ คลิปต้นฉบับในเครื่องของคุณยังอยู่':
      'The copy of the video and cover kept in this draft will be deleted. The original video on your phone stays.',
  'ยกเลิก': 'Cancel',
  'ลบร่าง': 'Delete draft',
  'เครดิตโพสต์คงเหลือ': 'Post credits remaining',
  'กำลังโหลดเครดิตโพสต์...': 'Loading post credits...',
  'โหลดเครดิตโพสต์ไม่สำเร็จ': 'Could not load post credits.',
  'โหลดเครดิตโพสต์อีกครั้ง': 'Reload post credits',
  'ยืนยันเบอร์เพื่อรับเครดิตโพสต์ฟรี':
      'Verify your phone number to get free post credits',
  'เลือกวิดีโอจากเครื่องก่อน': 'Choose a video from your device first.',
  'ไฟล์คลิปนี้ใช้ไม่ได้ ลองเลือกคลิปอื่น':
      "This video file can't be used. Choose another video.",
  'อ่านขนาดวิดีโอไม่ได้': 'Could not read the video dimensions.',
  'กำลังอ่านความยาวคลิป...': 'Reading video duration...',
  'ยังอ่านความยาวคลิปไม่ได้ จะตรวจซ้ำก่อนส่ง':
      'Video duration is not available yet. It will be checked again before sending.',
  'เลือกคลิปจากเครื่องก่อนเลือกหน้าปก':
      'Choose a video from your phone before choosing the cover.',
  'บันทึกหน้าปกแล้ว': 'Cover saved',
  'กำลังสร้างไฟล์หน้าปกใหม่...': 'Rebuilding cover file...',
  'บันทึกร่างไม่สำเร็จ ตรวจสอบพื้นที่ว่างในเครื่อง':
      'Could not save the draft. Check the free space on this device.',
  'บันทึกร่างในเครื่องไม่สำเร็จ': 'Could not save the draft on this device.',
  'ยังเปิดพื้นที่เก็บฉบับร่างในเครื่องไม่ได้':
      'Draft storage on this device is not available yet.',
  'เลือกวิดีโอจากเครื่องก่อนบันทึกร่าง':
      'Choose a video from this device before saving a draft.',
  uploaderClipFileGoneMessage:
      'The clip file is no longer on this device. Choose the same clip again; your text is kept.',
  'เวลาโพสต์ไม่ถูกต้อง กรุณาเลือกใหม่':
      'The posting time is invalid. Please choose it again.',
  'บันทึกร่างในเครื่องแล้ว ยังไม่โพสต์และไม่ใช้เครดิตโพสต์':
      'Draft saved on this phone. Not posted, and no post credits used.',
  'คุณเข้าสู่ระบบ PostDee ด้วยบัญชีอื่นแล้ว กรุณาปิดแล้วเปิดรายการฉบับร่างอีกครั้ง':
      "You're signed in to a different PostDee account now. Please reopen Drafts.",
  'ไม่พบวิดีโอของฉบับร่างนี้ในเครื่อง':
      "This draft's video could not be found on this device.",
  'เปิดฉบับร่างแล้ว': 'Draft opened',
  'ยกเลิกการส่งแล้ว ฉบับร่างยังอยู่ในเครื่อง':
      'Sending cancelled. Your draft is still on this device.',
  'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลยก่อนยืนยัน':
      'The previous time has passed. Choose a new time or Post now before confirming.',
  'เปิดฉบับร่างนี้ไม่ได้ อาจถูกลบแล้ว เลือกฉบับร่างอื่นหรือสร้างโพสต์ใหม่':
      'This draft could not be opened. It may have been deleted. Choose another draft or create a new post.',
  'เปิดฉบับร่างไม่สำเร็จ เลือกฉบับร่างอีกครั้ง':
      'Could not open the draft. Please select it again.',
  'โหลดฉบับร่างในเครื่องไม่สำเร็จ': 'Could not load drafts on this device.',
  'ลบฉบับร่างไม่สำเร็จ': 'Could not delete the draft.',
  'ลบฉบับร่างแล้ว': 'Draft deleted',
  'โพสต์นี้เคยอัปโหลดและกดส่งไว้แล้ว ตรวจผลครั้งก่อนได้เลย ไม่ต้องอัปโหลดหรือส่งซ้ำ':
      'This post was already uploaded and sent once. Check that result first. No need to upload or send again.',
  'กำลังตรวจผลครั้งก่อน...': 'Checking the earlier send...',
  'ตรวจผลครั้งก่อน': 'Check the earlier send',
  'ดูโพสต์นี้': 'View this post',
  'ส่งโพสต์นี้อีกครั้ง': 'Send this post again',
  'ส่งโพสต์นี้อีกครั้ง?': 'Send this post again?',
  'โพสต์เดิมอาจถูกส่งไปแล้ว ตรวจหน้ารายการโพสต์และแอปโซเชียลก่อน ถ้าส่งอีกครั้ง คลิปอาจขึ้นซ้ำ':
      'The earlier post may already have gone out. Check your posts and the social apps first. Sending again may post the video twice.',
  'ตรวจแล้ว ส่งอีกครั้ง': 'Checked. Send again',
  'เตรียมฉบับร่างสำหรับส่งอีกครั้งแล้ว กรุณาตรวจทานก่อนโพสต์':
      'A draft to send again is ready. Review it before posting.',
  'คลิปที่อัปโหลดไว้ครั้งก่อนยังไม่พร้อมสำหรับ TikTok ตรวจโพสต์เดิมก่อนส่งอีกครั้ง':
      'The video uploaded earlier is not ready for TikTok. Check the earlier post before sending again.',
  'คลิปที่อัปโหลดไว้ครั้งก่อนยังเตรียมสำหรับ TikTok ไม่เสร็จ ตรวจโพสต์เดิมก่อนส่งอีกครั้ง':
      'The video uploaded earlier has not finished preparing for TikTok. Check the earlier post before sending again.',
  'ไม่พบข้อมูลโพสต์เดิม ฉบับร่างยังอยู่ในเครื่อง':
      "The earlier post's details were not found. The draft is still on this device.",
  'ยังไม่พบว่าโพสต์เดิมถูกส่ง ฉบับร่างและคลิปที่อัปโหลดไว้ยังอยู่ และยังไม่ได้ส่งโพสต์ใหม่':
      "We can't find that the earlier post was sent. Your draft and uploaded video are still here. Nothing new was sent.",
  'ตรวจผลครั้งก่อนไม่สำเร็จ ฉบับร่างยังอยู่ในเครื่อง กรุณาลองใหม่':
      'Could not check the earlier send. The draft is still on this device. Please try again.',
  'ก่อนส่งโพสต์': 'Before you can post',
  'ยืนยันเบอร์โทร': 'Verify your phone number',
  'แพ็กเกจ Basic ต้องยืนยันก่อนส่ง เตรียมโพสต์ไว้ก่อนได้':
      'Basic needs this before sending. You can prepare your post first.',
  'แพ็กเกจ Basic ต้องยืนยันก่อน ยืนยันได้ที่หน้าบัญชี':
      'Basic requires this first. Verify it from the Account tab.',
  'ยืนยัน': 'Verify',
  'เชื่อมโซเชียลอย่างน้อย 1 ช่องทาง': 'Connect at least 1 social account',
  'TikTok, YouTube Shorts, Instagram หรือ Facebook':
      'TikTok, YouTube Shorts, Instagram, or Facebook',
  'เชื่อมต่อ': 'Connect',
  // The plans action of a channel the plan does not include.
  'ดูแพ็กเกจ': 'See plans',
  // Plans cards of a send or a schedule the plan cannot make (B9, B10).
  postCreditsOutTitle: postCreditsOutEnglishTitle,
  postCreditsShortTitle: postCreditsShortEnglishTitle,
  postCreditsOutPaidBody: postCreditsOutPaidEnglishBody,
  postCreditsOutBusinessBody: postCreditsOutBusinessEnglishBody,
  scheduleNeedsPlanTitle: scheduleNeedsPlanEnglishTitle,
  deviceStorageFullMessage: deviceStorageFullEnglishMessage,
  draftCoverGoneMessage: draftCoverGoneEnglishMessage,
  instagramFileRejectedMessage: instagramFileRejectedEnglishMessage,
  platformSettingsUnsupportedMessage: platformSettingsUnsupportedEnglishMessage,
};

class UploaderText extends StatelessWidget {
  const UploaderText(this.message,
      {super.key, this.style, this.textAlign, this.maxLines, this.overflow});

  final String message;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) => PostDeeBalancedWrap(child: Text(
        localizeUploaderMessage(context, message),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      ));
}
