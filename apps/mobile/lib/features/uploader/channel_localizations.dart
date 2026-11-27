import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';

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
    if (labels.length <= _platforms.length &&
        labels.toSet().length == labels.length &&
        labels.every(_platforms.contains)) {
      return 'This draft includes channels that are not connected: $list. '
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
    channelText(context, 'ฉบับร่างเลือกไว้แต่ยังไม่ได้เชื่อม: ',
        'Selected in this draft but not connected: ') +
    labels.join(', ');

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
  'สิทธิ์เผยแพร่พร้อม · ตรวจแล้ว': 'Publishing permissions verified',
  'เชื่อมต่อแล้ว · ยังยืนยันสิทธิ์เผยแพร่ไม่ได้':
      'Connected · Publishing permissions not verified',
  'ต้องเชื่อมบัญชีใหม่ก่อนโพสต์': 'Reconnect this account before posting',
  'สิทธิ์เผยแพร่ไม่ครบ กรุณาเชื่อมบัญชีใหม่':
      'Publishing permissions are missing. Reconnect this account.',
  'ช่องทางนี้ไม่ได้เชื่อมต่อ กรุณาเชื่อมใหม่':
      'This channel is not connected. Reconnect it.',
  'ยังตรวจสิทธิ์ไม่ได้ กรุณาลองใหม่':
      'Could not check publishing permissions. Try again.',
  'ยังตรวจสิทธิ์ไม่ได้ กรุณารีเฟรชช่องทาง':
      'Could not check publishing permissions. Refresh channels.',
};
const _messages = <String, String>{
  tikTokDirectPostClosedMessage:
      'Direct Post to TikTok is not open yet. Send this video to TikTok as a draft instead.',
  tikTokDirectPostSwitchedMessage:
      'Direct Post to TikTok is not open yet. This video will be sent to TikTok as a draft.',
  tikTokDirectPostRefusedMessage:
      'Direct Post to TikTok is not open yet, so this post was not sent. Send it to TikTok as a draft instead and try again.',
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
  'ใช้การตั้งค่ากับคลิปนี้แล้ว แต่จำค่าไว้ครั้งถัดไปไม่สำเร็จ':
      'Settings applied to this video, but they could not be remembered for next time.',
  'โหลดค่าที่จำไว้ไม่สำเร็จ กรุณาเปิดตั้งค่าช่องทางเพื่อตรวจสอบก่อน':
      'Could not load remembered settings. Open channel settings to review them first.',
  'ตรวจสิทธิ์เผยแพร่ไม่สำเร็จ กรุณารีเฟรชช่องทางก่อนโพสต์':
      'Could not check publishing permissions. Refresh channels before posting.',
  'ตรวจสอบความพร้อมของช่องทางไม่สำเร็จ กรุณาลองอีกครั้ง':
      'Could not check channel readiness. Please try again.',
  'บัญชีหรือคลิปเปลี่ยนแล้ว กรุณาเปิดการตั้งค่าใหม่':
      'The account or video has changed. Reopen settings.',
  'กำลังโหลดค่าที่จำไว้': 'Loading remembered settings',
  'โหลดค่าที่จำไว้ไม่สำเร็จ ตั้งค่าสำหรับคลิปนี้ได้ตามปกติ':
      'Could not load remembered settings. You can still configure this video.',
  'เลือกบัญชีปลายทางและตั้งค่าของแต่ละช่องทาง':
      'Choose destination accounts and configure each channel.',
  'ปิด': 'Close',
  'ยกเลิก': 'Cancel',
  'บันทึกการตั้งค่า': 'Save settings',
  'ยังยืนยันบัญชีไม่ได้': 'Account not confirmed',
  'กำลังตรวจสอบช่องทาง': 'Checking channels...',
  'กำลังตรวจสอบช่องทาง...': 'Checking channels...',
  'ตรวจสอบช่องทางไม่ได้ ลองใหม่': 'Could not check channels. Try again.',
  'ยังไม่ได้เชื่อมต่อช่องทาง': 'No channels connected',
  'กรุณารอผลการตรวจสอบสถานะช่องทาง':
      'Please wait while channel status is checked.',
  'ยังยืนยันสถานะบัญชีไม่ได้ กรุณาลองใหม่ก่อนโพสต์':
      'Account status is not confirmed. Try again before posting.',
  'เชื่อมต่อบัญชีโซเชียลก่อนเริ่มโพสต์':
      'Connect your social accounts before posting.',
  'เลือกเฉพาะช่องทางที่ต้องการโพสต์รอบนี้':
      'Choose only the channels for this post.',
  'โหลดช่องทางที่เชื่อมต่อไม่สำเร็จ กรุณาลองใหม่':
      'Could not check connected channels. Please try again.',
  'ลองใหม่': 'Try again',
  'ตรวจสิทธิ์อีกครั้ง': 'Recheck publishing permissions',
  'เลือกทั้งหมด': 'Select all',
  'เลือกทั้งหมดที่รองรับ': 'Select all supported',
  'ล้างทั้งหมด': 'Clear all',
  'ตั้งค่าช่องทาง': 'Channel settings',
  'กำลังตรวจสอบช่องทางที่เชื่อมต่อ กรุณารอสักครู่':
      'Checking connected channels. Please wait.',
  'เชื่อมและเลือกอย่างน้อย 1 ช่องทางก่อน':
      'Connect and select at least 1 channel first.',
  'ยังยืนยันบัญชีหรือเพจปลายทางไม่ได้ กรุณารีเฟรชช่องทางหรือเชื่อมต่อใหม่':
      'The destination account or Page is not confirmed. Refresh channels or reconnect it.',
  'ร่างใน TikTok': 'TikTok draft',
  'ต้องตั้งค่าโพสต์ตรง': 'Set up Direct post',
  'ต้องตั้งค่า': 'Settings required',
  'ส่วนตัว · พร้อม': 'Private · Ready',
  'ไม่เป็นสาธารณะ · พร้อม': 'Unlisted · Ready',
  'สาธารณะ · พร้อม': 'Public · Ready',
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
  'เปิดการตั้งค่า TikTok เพื่อเลือกการมองเห็นและยืนยันก่อนโพสต์':
      'Open TikTok settings to choose visibility and confirm before posting.',
  'ตั้งค่า YouTube ให้ครบก่อนโพสต์':
      'Complete YouTube settings before posting.',
  'เลือกว่าจะเผยแพร่หรือเก็บเป็นร่างบนเพจก่อน':
      'Choose publishing or a Page draft first.',
  'ตั้งค่า Instagram ให้ครบก่อนโพสต์':
      'Complete Instagram settings before posting.',
  'ช่องทางนี้ยังไม่พร้อมให้โพสต์': 'This channel is not ready for posting yet.',
  'จำได้เฉพาะวิธีส่ง ส่วนใครดูได้ การโต้ตอบ และการยืนยันต่าง ๆ บันทึกไม่ได้ ต้องเลือกเองทุกคลิปตามกฎของ TikTok':
      "Only the sending method is remembered. Who can view, interactions and confirmations can't be saved; TikTok's rules require choosing them for every clip.",
  'เมื่อบันทึก จะจำการมองเห็น กลุ่มผู้ชม และคำตอบเรื่อง AI ให้ช่องนี้บนเครื่องนี้ ตรวจว่าคำตอบเรื่อง AI ตรงกับแต่ละคลิป':
      'Saving remembers visibility, audience and the AI answer for this channel on this device. Check that the AI answer matches each clip.',
  'เมื่อบันทึก จะจำการแชร์ไปยังฟีดและคำตอบเรื่อง AI ให้บัญชีนี้บนเครื่องนี้ ตรวจว่าคำตอบเรื่อง AI ตรงกับแต่ละคลิป':
      'Saving remembers sharing to feed and the AI answer for this account on this device. Check that the AI answer matches each clip.',
  'เมื่อบันทึก จะจำวิธีเผยแพร่และคำตอบเรื่อง AI ให้เพจนี้บนเครื่องนี้ ตรวจว่าคำตอบเรื่อง AI ตรงกับแต่ละคลิป':
      'Saving remembers the publishing method and the AI answer for this Page on this device. Check that the AI answer matches each clip.',
  'บัญชีที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดการตั้งค่า TikTok ใหม่':
      'Your account has changed. Reopen TikTok settings.',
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
  'ส่งออกจริงและใช้โควตาโพสต์':
      'This sends the video and uses your post quota.',
  'วิดีโอจะถูกส่งเข้า TikTok Inbox ให้คุณเปิด TikTok เพื่อตรวจ แก้ไข และยืนยันเผยแพร่ต่อ':
      'Your video will be sent to TikTok Inbox. Open TikTok to review, edit, and confirm publishing it.',
  'ผู้ชมและการโต้ตอบ': 'Viewers and interactions',
  'ใครดูวิดีโอนี้ได้': 'Who can view this video',
  'เลือกการมองเห็น': 'Choose visibility',
  'อนุญาตความคิดเห็น': 'Allow comments',
  'อนุญาต Duet': 'Allow Duet',
  'อนุญาต Stitch': 'Allow Stitch',
  'เนื้อหาโปรโมตและผู้สนับสนุน': 'Promotional and sponsored content',
  'เนื้อหาเชิงพาณิชย์': 'Commercial content',
  'โปรโมตแบรนด์ของฉัน': 'Promote my brand',
  'โปรโมตแบรนด์ของบุคคลอื่น': 'Promote another brand',
  'เนื้อหาที่มีผู้สนับสนุนตั้งเป็นเฉพาะฉันไม่ได้ เลือกผู้ชมอื่นก่อน':
      'Sponsored content cannot use Only me. Choose another audience first.',
  'วิดีโอนี้จะแสดงป้าย Paid partnership / มีผู้สนับสนุน':
      'This video will show a Paid partnership label.',
  'วิดีโอนี้จะแสดงป้ายเนื้อหาโปรโมต':
      'This video will show a promotional content label.',
  'เนื้อหา AI และสิทธิ์ใช้งาน': 'AI content and usage rights',
  'เปิดเผย AI เมื่อภาพหรือเสียงในวิดีโอสร้างด้วย AI การช่วยคิดแคปชั่นอย่างเดียวไม่รวมอยู่ในข้อนี้':
      'Disclose AI when images or audio in the video were created with AI. Using AI only to write a caption is not included.',
  'มีเนื้อหาที่สร้างโดย AI': 'Contains AI-generated content',
  'ฉันยืนยันสิทธิ์การใช้เพลงและยอมรับเงื่อนไขการใช้เพลงของ TikTok':
      'I confirm my music usage rights and accept TikTok’s Music Usage Confirmation.',
  'อ่านเงื่อนไขการใช้เพลง': 'Read Music Usage Confirmation',
  'ฉันยอมรับนโยบาย Branded Content ของ TikTok':
      'I accept TikTok’s Branded Content Policy.',
  'อ่านนโยบาย Branded Content': 'Read Branded Content Policy',
  'TikTok อาจใช้เวลาประมวลผลหลายนาที ผลเผยแพร่ขึ้นอยู่กับการมองเห็นที่เลือก':
      'TikTok may take several minutes to process the video. Publishing visibility depends on your selected audience.',
  'บัญชี TikTok นี้ไม่อนุญาต': 'This TikTok account does not allow this.',
  'เลือกผู้ที่สามารถดูวิดีโอ TikTok': 'Choose who can view this TikTok video.',
  'ตรวจสอบบัญชี TikTok และตัวเลือกการโพสต์อีกครั้ง':
      'Recheck the TikTok account and publishing options.',
  'ยืนยันข้อกำหนดการใช้เพลง TikTok':
      'Confirm TikTok’s Music Usage Confirmation.',
  'เนื้อหาที่มีผู้สนับสนุนไม่สามารถตั้งเป็นเฉพาะฉันได้':
      'Sponsored content cannot use Only me.',
  'ยืนยันนโยบายเนื้อหาที่มีผู้สนับสนุน TikTok':
      'Confirm TikTok’s Branded Content Policy.',
  'บัญชี TikTok ไม่รองรับผู้ชมที่เลือก กรุณาเลือกใหม่':
      'This TikTok account does not support your selected audience. Choose again.',
  'บัญชี TikTok ปิดการโต้ตอบที่เลือก กรุณาตรวจสอบใหม่':
      'This TikTok account has disabled a selected interaction. Review your choices.',
  'ตรวจสอบความยาววิดีโอให้ตรงกับข้อจำกัดบัญชี TikTok':
      'Check that the video duration meets this TikTok account’s limit.',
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
  'การมองเห็น': 'Visibility',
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
  'เผยแพร่ไปยังบัญชีที่แสดงด้านบน Instagram ไม่มี Private รายโพสต์ในช่องทางนี้':
      'Publish to the account shown above. Instagram does not offer per-post Private visibility through this channel.',
  'แชร์ Reels ไปยังฟีด': 'Share Reels to feed',
  'ปิดเพื่อแสดงเฉพาะใน Reels': 'Turn off to show only in Reels.',
  'วิธีเผยแพร่บนเพจ': 'Page publishing',
  'ส่งเป็น Facebook Reels ไปยังเพจที่แสดงด้านบน':
      'Send as Facebook Reels to the Page shown above.',
  'เผยแพร่บนเพจ': 'Publish to Page',
  'เก็บเป็นร่างบนเพจ': 'Save as Page draft',
  'ส่งออกจริงและใช้โควตาโพสต์ · เปิด Facebook เพื่อเผยแพร่ต่อ ต่างจากบันทึกร่างใน PostDee':
      'This sends the post and uses your post quota. Open Facebook to publish it. This is different from saving a draft in PostDee.',
  'ช่องทางนี้ยังไม่รองรับการโพสต์':
      'Posting is not supported for this channel yet.',
  'การเปิดเผยเนื้อหา AI': 'AI content disclosure',
  'หมายถึงภาพหรือเสียงในวิดีโอที่สร้างด้วย AI การใช้ AI ช่วยคิดแคปชั่นอย่างเดียวไม่รวมอยู่ในข้อนี้':
      'This means images or audio in the video created with AI. Using AI only to write a caption is not included.',
  'วิดีโอนี้มีภาพหรือเสียงที่สร้างด้วย AI หรือไม่?':
      'Does this video contain AI-generated images or audio?',
  'ยังไม่ระบุ (ไม่บังคับ)': 'Not specified (optional)',
  'ล้างคำตอบ': 'Clear answer',
  'ภาพปก': 'Cover',
  'เปลี่ยนภาพปกได้ในขั้นตอนคลิป': 'Change the cover in the video step.',
  'ยังไม่ได้เลือกปก · แพลตฟอร์มจะเลือกเฟรมจากวิดีโอ':
      'No cover selected · The platform will choose a video frame.',
  'ใช้ภาพปกที่เลือกไว้': 'Using your selected cover image',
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
      Text(localizeChannelMessage(context, message),
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap);
}
