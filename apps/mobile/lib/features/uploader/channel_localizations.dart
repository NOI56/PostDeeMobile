import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/postdee_line_breaks.dart';

bool channelUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String channelText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// Call only for app-owned labels. Account names, captions, titles, and unknown
/// provider messages must remain raw at their presentation boundaries.
String localizeChannelMessage(BuildContext context, String message) {
  final localized = _localizeChannelMessage(context, message);
  return localized == message
      ? message
      : translatePostDeeEnglish(postDeeLanguageCode(context), localized);
}

String _localizeChannelMessage(BuildContext context, String message) {
  final apiMessage =
      localizeApiErrorMessage(message, postDeeLanguageCode(context));
  if (apiMessage != message) return apiMessage;
  if (channelUsesThai(context)) return message;
  final known = _messages[message];
  if (known != null) return known;
  final topic = _whole(RegExp(r'^หัวข้อ: #(.+)$', dotAll: true), message);
  if (topic != null) return 'Topic: #${topic[1]}';
  // The status card's count out of the listed channels, as on Home
  // ("Connected {count}/{total} channels" is in every catalog).
  final connectedOutOf =
      _whole(RegExp(r'^เชื่อมต่อแล้ว (\d{1,2})/(\d{1,2}) ช่องทาง$'), message);
  if (connectedOutOf != null) {
    return 'Connected ${connectedOutOf[1]}/${connectedOutOf[2]} channels';
  }
  final connected = _whole(RegExp(r'^เชื่อมต่อแล้ว ([0-6]) ช่องทาง$'), message);
  if (connected != null) {
    return '${connected[1]} ${connected[1] == '1' ? 'channel' : 'channels'} connected';
  }
  if (message.startsWith(_draftUnavailablePrefix) &&
      message.endsWith(_draftUnavailableSuffix) &&
      message.length >
          _draftUnavailablePrefix.length + _draftUnavailableSuffix.length) {
    final list = message.substring(_draftUnavailablePrefix.length,
        message.length - _draftUnavailableSuffix.length);
    final labels = list.split(', ');
    final language = postDeeLanguageCode(context);
    if (labels.length <= _platforms.length &&
        labels.toSet().length == labels.length &&
        labels.every((label) =>
            _platforms.contains(label) || _isKindLabel(label, language))) {
      // A reminder kind's Thai name becomes its name in [language].
      final shown = labels
          .map((label) => channelLabelInLanguage(label, language))
          .join(', ');
      return 'This draft includes channels that are not connected: $shown. '
          'Connect them or remove them from this post.';
    }
  }
  for (final entry in _privacy.entries) {
    if (message == 'โพสต์ตรง · ${entry.key}') {
      return 'Direct post · ${translatePostDeeEnglish(postDeeLanguageCode(context), entry.value)}';
    }
  }
  for (final platform in _platforms) {
    final prefix = '$platform: ';
    if (message.startsWith(prefix)) {
      final status = message.substring(prefix.length);
      if (_readiness.containsKey(status)) {
        return '$prefix${translatePostDeeEnglish(postDeeLanguageCode(context), _readiness[status]!)}';
      }
    }
    if (message ==
        'บัญชี $platform เปลี่ยนแล้ว กรุณารีเฟรชช่องทางและตรวจทานใหม่') {
      return 'The $platform account has changed. Refresh channels and review your settings again.';
    }
  }
  const policyPrefix =
      'เปิดเงื่อนไข TikTok ไม่สำเร็จ ลองใหม่หรือเปิดลิงก์นี้ในเบราว์เซอร์: ';
  for (final url in [
    'https://www.tiktok.com/legal/page/global/music-usage-confirmation/en',
    'https://www.tiktok.com/legal/page/global/bc-policy/en',
  ]) {
    if (message == '$policyPrefix$url') {
      return 'Could not open TikTok terms. Try again or open this link in your browser: $url';
    }
  }
  return message;
}

/// The options request found TikTok Direct Post closed (settings sheet).
const tikTokDirectPostClosedMessage =
    'การโพสต์ตรงไป TikTok ยังไม่เปิดให้ใช้ ส่งคลิปนี้เป็นร่างเข้า TikTok แทน';

/// Settings that asked for Direct Post were switched to the TikTok draft.
const tikTokDirectPostSwitchedMessage =
    'การโพสต์ตรงไป TikTok ยังไม่เปิดให้ใช้ คลิปนี้จะส่งเป็นร่างเข้า TikTok';

/// A submission was refused because TikTok Direct Post is closed.
const tikTokDirectPostRefusedMessage =
    'การโพสต์ตรงไป TikTok ยังไม่เปิดให้ใช้ จึงยังไม่ได้ส่งโพสต์นี้ '
    'ส่งเป็นร่างเข้า TikTok แทนแล้วลองอีกครั้ง';

/// A submission was refused because Facebook Page drafts are not available.
const facebookPageDraftRefusedMessage =
    'ตอนนี้ยังเก็บเป็นร่างบนเพจ Facebook ไม่ได้ จึงยังไม่ได้ส่งโพสต์นี้ '
    'เลือกเผยแพร่บนเพจแล้วลองอีกครั้ง';

/// Settings that asked for a Page draft were switched to publishing on the
/// Page because the server does not offer Page drafts now.
const facebookPageDraftSwitchedMessage =
    'ตอนนี้ยังเก็บเป็นร่างบนเพจไม่ได้ คลิปนี้จะเผยแพร่บนเพจ';

/// The Facebook settings sheet hides the Page-draft choice.
const facebookPageDraftClosedMessage = 'ตอนนี้ยังเก็บเป็นร่างบนเพจไม่ได้';

const _draftUnavailablePrefix = 'ฉบับร่างนี้มีช่องทางที่ยังไม่ได้เชื่อม: ';
const _draftUnavailableSuffix = ' เชื่อมต่อก่อน หรือเอาออกจากโพสต์นี้';

/// Thai source text for the error shown when a draft keeps channels that are
/// not connected now. [localizeChannelMessage] translates it for English.
String draftUnavailableChannelsMessage(Iterable<String> labels) =>
    '$_draftUnavailablePrefix${labels.join(', ')}$_draftUnavailableSuffix';

/// The short warning naming a draft's channels that are not connected now,
/// shared by the channels step and the quiet hint on the video step.
String draftUnavailableChannelsHint(
        BuildContext context, Iterable<String> labels) =>
    channelText(context, 'ช่องทางในร่างที่ยังไม่ได้เชื่อม: ',
        'Selected in this draft but not connected: ') +
    labels.join(', ');

/// Whether [label] names a reminder kind, in Thai ([thaiChannelLabel]) or
/// in [languageCode].
bool _isKindLabel(String label, String languageCode) =>
    SocialPlatform.values.any((platform) =>
        platform.isReminder &&
        (label == thaiChannelLabel(platform) ||
            label == platform.localizedLabel(languageCode)));

RegExpMatch? _whole(RegExp pattern, String value) {
  final match = pattern.firstMatch(value);
  return match != null && match.start == 0 && match.end == value.length
      ? match
      : null;
}

const _platforms = [
  'TikTok',
  'YouTube Shorts',
  'Instagram Reels',
  'Facebook Reels',
  'Facebook Page Reels',
  'Threads',
  'Shopee Video',
  'Lazada Video'
];
const _privacy = {
  'ทุกคน': 'Everyone',
  'เพื่อนที่ติดตามกัน': 'Friends who follow each other',
  'ผู้ติดตาม': 'Followers',
  'เฉพาะฉัน': 'Only me',
};
const _readiness = {
  'พร้อมโพสต์ · ตรวจแล้ว': 'Ready to post · checked',
  'เชื่อมต่อแล้ว แต่ยังตรวจไม่ได้ว่าโพสต์ได้':
      "Connected, but can't confirm posting yet",
  'ต้องเชื่อมบัญชีนี้อีกครั้งก่อนโพสต์': 'Reconnect this account before posting',
  'บัญชีนี้ยังไม่อนุญาตให้ PostDee โพสต์ กรุณาเชื่อมบัญชีนี้อีกครั้ง':
      "This account hasn't allowed PostDee to post. Connect it again.",
  'ช่องทางนี้ไม่ได้เชื่อมต่อ กรุณาเชื่อมอีกครั้ง':
      'This channel is not connected. Reconnect it.',
  'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กรุณาลองใหม่':
      "Couldn't check whether posting is allowed. Please try again.",
  'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กด “ตรวจอีกครั้ง”':
      "Couldn't check whether posting is allowed. Tap “Check again”.",
};
const _messages = <String, String>{
  'เชื่อมช่องทางอีกครั้ง': 'Connect your channels again',
  'ไม่มีหัวข้อ': 'No topic',
  'โพสต์วิดีโอพร้อมหัวข้อขึ้น Threads': 'Post videos with a topic to Threads',
  'ตั้งค่า Threads ให้ครบก่อนโพสต์':
      'Finish the Threads settings before posting.',
  tikTokDirectPostClosedMessage:
      'Direct Post to TikTok is not available yet. Send this video to TikTok as a draft instead.',
  tikTokDirectPostSwitchedMessage:
      'Direct Post to TikTok is not available yet. This video will be sent to TikTok as a draft.',
  tikTokDirectPostRefusedMessage:
      'Direct Post to TikTok is not available yet, so this post was not sent. Send it to TikTok as a draft instead and try again.',
  facebookPageDraftRefusedMessage:
      'Saving as a Facebook Page draft is not available right now, so this post was not sent. Choose Publish to Page and try again.',
  facebookPageDraftSwitchedMessage:
      'Saving as a Page draft is not available right now. This video will be published to the Page.',
  facebookPageDraftClosedMessage:
      'Saving as a Page draft is not available right now.',
  'เลือกเผยแพร่บนเพจก่อนบันทึก': 'Choose Publish to Page before saving.',
  ..._privacy,
  ..._readiness,
  'ตรวจสอบช่องทางที่เชื่อมต่อไม่สำเร็จ ลองใหม่อีกครั้ง':
      'Could not check connected channels. Please try again.',
  'ใช้การตั้งค่ากับคลิปนี้แล้ว แต่จำค่าไว้ใช้ครั้งถัดไปไม่สำเร็จ':
      'Settings applied to this video, but they could not be remembered for next time.',
  'โหลดค่าที่จำไว้ไม่สำเร็จ กรุณาเปิดตั้งค่าช่องทางเพื่อตรวจสอบก่อน':
      'Could not load remembered settings. Open channel settings to review them first.',
  'ยังตรวจไม่ได้ว่าโพสต์ได้ไหม กด “ตรวจอีกครั้ง” ก่อนโพสต์':
      "Couldn't check whether posting is allowed. Tap “Check again” before posting.",
  'ตรวจสอบความพร้อมของช่องทางไม่สำเร็จ กรุณาลองอีกครั้ง':
      'Could not check channel readiness. Please try again.',
  'บัญชีหรือคลิปเปลี่ยนแล้ว กรุณาปิดแล้วเปิดการตั้งค่าอีกครั้ง':
      'The account or video has changed. Reopen settings.',
  'กำลังโหลดค่าที่จำไว้': 'Loading remembered settings',
  'โหลดค่าที่จำไว้ไม่สำเร็จ ตั้งค่าสำหรับคลิปนี้ได้ตามปกติ':
      'Could not load remembered settings. You can still choose settings for this video.',
  'เลือกบัญชีปลายทางและตั้งค่าของแต่ละช่องทาง':
      'Choose the accounts to post to and set up each channel.',
  'ปิด': 'Close',
  'ยกเลิก': 'Cancel',
  'บันทึกการตั้งค่า': 'Save settings',
  'ยังอ่านชื่อบัญชีไม่ได้': "Couldn't read the account name yet",
  'กำลังตรวจสอบช่องทาง': 'Checking channels...',
  'กำลังตรวจสอบช่องทาง...': 'Checking channels...',
  'ตรวจสอบช่องทางไม่ได้ ลองใหม่': 'Could not check channels. Try again.',
  'ยังไม่ได้เชื่อมต่อช่องทาง': 'No channels connected',
  'ยังตรวจบัญชีที่เชื่อมไว้ไม่ได้ กรุณาลองใหม่ก่อนโพสต์':
      "Couldn't check your connected accounts yet. Try again before posting.",
  'เชื่อมต่อบัญชีโซเชียลก่อนเริ่มโพสต์':
      'Connect your social accounts before posting.',
  'เลือกเฉพาะช่องทางที่ต้องการโพสต์รอบนี้':
      'Choose only the channels for this post.',
  'โหลดช่องทางที่เชื่อมต่อไม่สำเร็จ กรุณาลองใหม่':
      'Could not check connected channels. Please try again.',
  'ลองใหม่': 'Try again',
  'ตรวจอีกครั้ง': 'Check again',
  'เลือกทั้งหมด': 'Select all',
  'เลือกทั้งหมดที่รับคลิปนี้ได้': 'Select all that fit this clip',
  'ล้างทั้งหมด': 'Clear all',
  'ตั้งค่าช่องทาง': 'Channel settings',
  'แก้ไข': 'Edit',
  'ตั้งค่า TikTok ให้แล้ว': 'TikTok is set up.',
  'ตั้งค่า YouTube ให้แล้ว': 'YouTube is set up.',
  'ตั้งค่า Facebook ให้แล้ว': 'Facebook is set up.',
  'ตั้งค่าช่องทางที่เลือกให้แล้ว แก้ได้ที่ “ตั้งค่าช่องทาง”':
      'Your chosen channels are set up. Change them with “Channel settings”.',
  'เลือกครั้งเดียว ค่าอื่นของ TikTok ตั้งให้แล้ว แก้ได้ทีหลัง':
      'Choose once. TikTok’s other options are set for you, and you can change them later.',
  'กรุณารอสักครู่': 'Please wait',
  'กำลังตรวจสอบช่องทางที่เชื่อมต่อ กรุณารอสักครู่':
      'Checking connected channels. Please wait.',
  'เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน':
      'Connect and select at least 1 channel first.',
  'ยังตรวจไม่ได้ว่าจะโพสต์ลงบัญชีหรือเพจไหน กด “ตรวจอีกครั้ง” หรือเชื่อมต่ออีกครั้ง':
      "Couldn't check which account or Page this goes to. Tap “Check again” or connect it again.",
  'ร่างใน TikTok': 'TikTok draft',
  'ต้องตั้งค่าโพสต์ตรง': 'Set up Direct post',
  'ต้องตั้งค่า': 'Settings required',
  'ส่วนตัว · พร้อม': 'Private · Ready',
  'ไม่เป็นสาธารณะ · พร้อม': 'Unlisted · Ready',
  'สาธารณะ · พร้อม': 'Public · Ready',
  'ส่วนตัว': 'Private',
  'ไม่เป็นสาธารณะ': 'Unlisted',
  'สาธารณะ': 'Public',
  'แชร์ในฟีด': 'Share to feed',
  'ไม่แชร์ในฟีด': 'Do not share to feed',
  'ร่างบนเพจ': 'Page draft',
  'ยังไม่รองรับ': 'Not supported yet',
  'โพสต์ช่องทางนี้ไม่ได้': 'Cannot post to this channel',
  'ส่งคลิปไปแก้ต่อใน TikTok': 'Send your video to continue editing in TikTok',
  'อัปขึ้น YouTube Shorts จากคลิปเดียว':
      'Upload the same video to YouTube Shorts',
  'เผยแพร่ Reels ตามบัญชีที่เชื่อม': 'Publish Reels to your connected account',
  'เลือกเผยแพร่หรือร่างบนเพจ': 'Choose publishing or a Page draft',
  'โพสต์วิดีโอขึ้น Shopee Video': 'Post a video to Shopee Video',
  'โพสต์วิดีโอขึ้น Lazada Video': 'Post a video to Lazada Video',
  'ตั้งค่า TikTok ในหน้านี้ก่อนโพสต์: เลือกว่าใครดูได้ แล้วยืนยัน':
      'Set up TikTok here before posting: choose who can view, then confirm.',
  'ตั้งค่า YouTube ให้ครบก่อนโพสต์':
      'Complete YouTube settings before posting.',
  'เลือกว่าจะเผยแพร่หรือเก็บเป็นร่างบนเพจก่อน':
      'Choose publishing or a Page draft first.',
  'ตั้งค่า Instagram ให้ครบก่อนโพสต์':
      'Complete Instagram settings before posting.',
  'ช่องทางนี้ยังไม่พร้อมให้โพสต์': 'This channel is not ready for posting yet.',
  'ตามกฎของ TikTok ต้องตั้งค่าโพสต์ใหม่ทุกคลิป เครื่องนี้จึงไม่จำค่าของ TikTok':
      "TikTok's rules ask for these settings again on every clip, so this device does not remember them.",
  'บันทึกแล้วเครื่องนี้จะจำคำตอบเรื่องเนื้อหาสำหรับเด็ก และคำตอบเรื่อง AI ของช่องนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป':
      'This device remembers the made-for-kids answer and the AI answer for this channel. Check the AI answer for every clip.',
  'บันทึกแล้วเครื่องนี้จะจำการแชร์ไปยังฟีดและคำตอบเรื่อง AI ของบัญชีนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป':
      'This device remembers sharing to feed and the AI answer for this account. Check the AI answer for every clip.',
  'บันทึกแล้วเครื่องนี้จะจำคำตอบเรื่อง AI ของเพจนี้ แต่ต้องเช็กคำตอบเรื่อง AI ทุกคลิป':
      'This device remembers the AI answer for this Page. Check the AI answer for every clip.',
  'คลิปจะเผยแพร่บนเพจทันที ทุกคนที่เห็นเพจจะเห็นคลิป':
      'The clip is published on the Page right away. Anyone who sees the Page sees the clip.',
  'บัญชีหรือโพสต์นี้เปลี่ยนแล้ว กรุณาปิดแล้วเปิดการตั้งค่า TikTok อีกครั้ง':
      'The account or this post has changed. Close and reopen TikTok settings.',
  'โหลดตัวเลือก TikTok ล่าสุดไม่สำเร็จ กรุณาลองใหม่':
      'Could not load the latest TikTok options. Please try again.',
  'รอข้อมูลบัญชี TikTok ล่าสุดก่อนตั้งค่าโพสต์ตรง':
      'Wait for the latest TikTok account information before setting up Direct post.',
  'ข้อมูลบัญชี TikTok เปลี่ยนแล้ว ตรวจตัวเลือกอีกครั้ง':
      'Your TikTok account details changed. Check your choices again.',
  'เลือกชนิดเนื้อหาเชิงพาณิชย์ก่อน':
      'Choose the type of commercial content first.',
  'วิธีส่งวิดีโอ': 'Video delivery',
  'ส่งเป็นร่างเข้า TikTok': 'Send as draft to TikTok',
  'โพสต์ตรง': 'Direct post',
  'ตั้งค่าต่อใน TikTok': 'Continue in TikTok',
  'คลิปจะถูกส่งเข้า TikTok จริง และใช้เครดิตโพสต์':
      'The video is sent to TikTok and uses a post credit.',
  'วิดีโอจะถูกส่งเข้า TikTok Inbox ให้คุณเปิด TikTok เพื่อตรวจ แก้ไข และยืนยันเผยแพร่ต่อ':
      'Your video will be sent to TikTok Inbox. Open TikTok to review, edit, and confirm publishing it.',
  'ผู้ชมและการโต้ตอบ': 'Viewers and interactions',
  'ใครดูวิดีโอนี้ได้': 'Who can view this video',
  'เลือกว่าใครดูได้': 'Choose who can view',
  'อนุญาตความคิดเห็น': 'Allow comments',
  'อนุญาต Duet': 'Allow Duet',
  'อนุญาต Stitch': 'Allow Stitch',
  'เนื้อหาโปรโมตและผู้สนับสนุน': 'Promotional and sponsored content',
  'เนื้อหาเชิงพาณิชย์': 'Commercial content',
  'โปรโมตแบรนด์ของฉัน': 'Promote my brand',
  'โปรโมตแบรนด์ของบุคคลอื่น': 'Promote another brand',
  'ถ้าเลือก “โปรโมตแบรนด์ของบุคคลอื่น” จะตั้งเป็นเฉพาะฉันไม่ได้ เปลี่ยน “ใครดูได้” ก่อน':
      '“Promote another brand” cannot be used with Only me. Change who can view first.',
  'วิดีโอนี้จะแสดงป้าย Paid partnership / มีผู้สนับสนุน':
      'This video will show a Paid partnership label.',
  'วิดีโอนี้จะแสดงป้ายเนื้อหาโปรโมต':
      'This video will show a promotional content label.',
  'เนื้อหา AI และสิทธิ์ใช้งาน': 'AI content and usage rights',
  'เปิดเผย AI เมื่อภาพหรือเสียงในวิดีโอสร้างด้วย AI ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ':
      'Disclose AI when images or audio in the video were created with AI. Using AI only to write a caption is not included.',
  'มีเนื้อหาที่สร้างโดย AI': 'Contains AI-generated content',
  'ฉันยืนยันสิทธิ์การใช้เพลงและยอมรับเงื่อนไขการใช้เพลงของ TikTok':
      'I confirm my music usage rights and accept TikTok’s Music Usage Confirmation.',
  'อ่านเงื่อนไขการใช้เพลง': 'Read Music Usage Confirmation',
  'ฉันยอมรับนโยบาย Branded Content ของ TikTok':
      'I accept TikTok’s Branded Content Policy.',
  'อ่านนโยบาย Branded Content': 'Read Branded Content Policy',
  'หลังส่ง TikTok อาจใช้เวลาหลายนาทีกว่าคลิปจะขึ้นบนโปรไฟล์':
      'After sending, TikTok may take a few minutes before the video shows on your profile.',
  'บัญชี TikTok นี้ไม่อนุญาต': 'This TikTok account does not allow this.',
  'เลือกผู้ที่สามารถดูวิดีโอ TikTok': 'Choose who can view this TikTok video.',
  'ตรวจสอบบัญชี TikTok และตัวเลือกการโพสต์อีกครั้ง':
      'Recheck the TikTok account and publishing options.',
  'ยอมรับเงื่อนไขการใช้เพลงของ TikTok ก่อน':
      'Accept TikTok’s Music Usage Confirmation first.',
  'ถ้าเลือก “โปรโมตแบรนด์ของบุคคลอื่น” จะตั้งเป็นเฉพาะฉันไม่ได้':
      '“Promote another brand” cannot be used with Only me.',
  'ยอมรับนโยบาย Branded Content ของ TikTok ก่อน':
      'Accept TikTok’s Branded Content Policy first.',
  'บัญชี TikTok นี้ไม่รองรับ “ใครดูได้” ที่เลือกไว้ กรุณาเลือกอีกครั้ง':
      'This TikTok account does not support the “who can view” choice you made. Choose again.',
  'บัญชี TikTok ปิดการโต้ตอบที่เลือก กรุณาตรวจสอบใหม่':
      'This TikTok account has disabled a selected interaction. Review your choices.',
  'ตรวจสอบความยาววิดีโอให้ตรงกับข้อจำกัดบัญชี TikTok':
      'Check that the video duration meets this TikTok account’s limit.',
  'บัญชีหรือตัวเลือก TikTok เปลี่ยนแล้ว กรุณาเปิดการตั้งค่า TikTok และยืนยันอีกครั้ง':
      'The TikTok account or options have changed. Reopen TikTok settings and confirm again.',
  // Older wording; saved clip-set parts may still hold it.
  'บัญชีหรือตัวเลือก TikTok เปลี่ยนแล้ว กรุณาเปิดการตั้งค่า TikTok และยืนยันใหม่':
      'The TikTok account or options have changed. Reopen TikTok settings and confirm again.',
  'เพิ่มชื่อวิดีโอ YouTube': 'Add a YouTube video title.',
  'ชื่อ YouTube ต้องไม่เกิน 100 ตัวอักษร และห้ามมี < หรือ >':
      'YouTube titles must be 100 characters or fewer and cannot contain < or >.',
  'ระบุว่าวิดีโอ YouTube ทำมาเพื่อเด็กหรือไม่':
      'Indicate whether this YouTube video is made for kids.',
  'ตอบว่าคลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม':
      'Answer whether this clip has AI-made images or audio that look real.',
  'ข้อมูลวิดีโอ': 'Video details',
  'ชื่อที่จะปรากฏบน YouTube Shorts': 'Title shown on YouTube Shorts',
  'เพิ่มแคปชั่นหรือชื่อคลิป YouTube': 'Add a caption or YouTube title',
  'แคปชั่นฉบับเต็มและแฮชแท็กจะใช้เป็นคำอธิบาย':
      'Your full caption and hashtags will be used as the description.',
  'ปรับชื่อเฉพาะ YouTube': 'Customize YouTube title',
  'ชื่อวิดีโอ YouTube': 'YouTube video title',
  'เว้นว่างเพื่อใช้ชื่อจากแคปชั่น':
      'Leave blank to use a title from your caption.',
  'ใช้ชื่อจากแคปชั่น': 'Use caption title',
  'AI ตั้งชื่อนี้จากคลิป': 'AI wrote this title from your clip.',
  'เว้นว่างเพื่อใช้ชื่อที่ AI ตั้ง': 'Leave blank to use the title AI wrote.',
  'ใช้ชื่อที่ AI ตั้ง': 'Use AI title',
  'ใครดูได้': 'Who can view',
  'ส่วนตัว (Private)': 'Private',
  'ไม่เป็นสาธารณะ (Unlisted)': 'Unlisted',
  'สาธารณะ (Public)': 'Public',
  'การมองเห็นจริงขึ้นอยู่กับสถานะวิดีโอและบัญชี YouTube กรุณาตรวจผลหลังเผยแพร่':
      'Actual visibility depends on your video and YouTube account status. Check the result after publishing.',
  'ผู้ชมและเนื้อหา': 'Audience and content',
  'วิดีโอนี้ทำมาเพื่อเด็กหรือไม่?': 'Is this video made for kids?',
  'พิจารณาว่าเด็กเป็นกลุ่มผู้ชมเป้าหมาย ไม่ใช่เพียงเด็กดูได้':
      'Consider whether children are the intended audience, not just whether they can watch it.',
  'คลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม?':
      'Does this clip have AI-made images or audio that look real?',
  'หมายถึงภาพหรือเสียงที่ AI สร้างหรือดัดแปลงให้ดูเหมือนจริง ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ':
      "Images or audio that AI created or changed to look real. Using AI only to write the caption doesn't count.",
  'การเผยแพร่ Reels': 'Reels publishing',
  'โพสต์ไปยังบัญชีที่แสดงด้านบน ตั้งให้เป็นส่วนตัวเฉพาะคลิปนี้ไม่ได้ คนที่เห็นบัญชีนี้จะเห็นคลิป':
      'Publishes to the account shown above. This Reel cannot be made private on its own: anyone who can see the account will see it.',
  'แชร์ Reels ไปยังฟีด': 'Share Reels to feed',
  'ปิดเพื่อแสดงเฉพาะใน Reels': 'Turn off to show only in Reels.',
  'วิธีเผยแพร่บนเพจ': 'Page publishing',
  'ส่งเป็น Facebook Reels ไปยังเพจที่แสดงด้านบน':
      'Send as Facebook Reels to the Page shown above.',
  'เผยแพร่บนเพจ': 'Publish to Page',
  // Reminder channels (uploader_reminder_channels.dart).
  'แจ้งเตือนให้โพสต์เอง': 'Reminds you to post',
  'PostDee เตือนเมื่อถึงเวลา แล้วคุณโพสต์ในแอปเอง':
      'PostDee reminds you when it is time, then you post it in the app yourself.',
  'เก็บเป็นร่างบนเพจ': 'Save as Page draft',
  'คลิปจะถูกส่งไปเพจ Facebook จริง และใช้เครดิตโพสต์ เปิด Facebook เพื่อเผยแพร่ต่อ ร่างนี้ไม่ได้อยู่ใน PostDee':
      'The video is sent to your Facebook Page and uses a post credit. Open Facebook to publish it. This is not a PostDee draft.',
  'ช่องทางนี้ยังไม่รองรับการโพสต์':
      'Posting is not supported for this channel yet.',
  'การเปิดเผยเนื้อหา AI': 'AI content disclosure',
  'หมายถึงภาพหรือเสียงในวิดีโอที่สร้างด้วย AI ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ':
      'This means images or audio in the video created with AI. Using AI only to write a caption is not included.',
  'วิดีโอนี้มีภาพหรือเสียงที่สร้างด้วย AI หรือไม่?':
      'Does this video contain AI-generated images or audio?',
  'ยังไม่ระบุ (ไม่บังคับ)': 'Not specified (optional)',
  'ล้างคำตอบ': 'Clear answer',
  'หน้าปก': 'Cover',
  'เปลี่ยนหน้าปกได้ในขั้นตอน “เลือกคลิป”':
      'Change the cover in the “Choose video” step.',
  'ยังไม่ได้เลือกหน้าปก ช่องทางนี้จะเลือกภาพจากคลิปให้เอง':
      'No cover selected. This channel will pick a picture from the video.',
  'ใช้หน้าปกที่เลือกไว้': 'Using your selected cover',
  'ใช่': 'Yes',
  'ไม่ใช่': 'No',
  'เลือกเผยแพร่หรือเก็บเป็นร่างบนเพจก่อนบันทึก':
      'Choose Publish to Page or Save as Page draft before saving.',
  'รองรับ TikTok, YouTube Shorts, Instagram Reels และ Facebook Reels '
          'เชื่อมอย่างน้อย 1 ช่องทางเพื่อโพสต์คลิปนี้':
      'Supports TikTok, YouTube Shorts, Instagram Reels, and Facebook Reels. '
          'Connect at least 1 to post this video.',
  'เชื่อมต่อช่องทาง': 'Connect channels',
  'เอาออกจากโพสต์นี้': 'Remove from this post',
};

class ChannelText extends StatelessWidget {
  const ChannelText(this.message,
      {super.key,
      this.style,
      this.textAlign,
      this.maxLines,
      this.overflow,
      this.softWrap});
  final String message;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  @override
  Widget build(BuildContext context) =>
      PostDeeBalancedWrap(child: Text(localizeChannelMessage(context, message),
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap));
}
