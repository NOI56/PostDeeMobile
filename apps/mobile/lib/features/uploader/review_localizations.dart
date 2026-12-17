import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../shared/post_schedule_policy.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';

bool reviewUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String reviewText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// App-owned review copy only. Never pass captions, account names or titles here.
String localizeReviewMessage(BuildContext context, String message) {
  final localized = _localizeReviewMessage(context, message);
  return localized == message
      ? message
      : translatePostDeeEnglish(postDeeLanguageCode(context), localized);
}

/// A schedule-ahead day count from 1 to 365, for the patterns below.
const _scheduleDays = r'(?:36[0-5]|3[0-5][0-9]|[12][0-9]{2}|[1-9][0-9]?)';

String _localizeReviewMessage(BuildContext context, String message) {
  String translated(String value) =>
      translatePostDeeEnglish(postDeeLanguageCode(context), value);
  final apiMessage =
      localizeApiErrorMessage(message, postDeeLanguageCode(context));
  if (apiMessage != message) return apiMessage;
  if (reviewUsesThai(context)) return message;
  final known = _messages[message];
  if (known != null) return known;
  const draftPrefix = 'เชื่อมช่องทางที่เก็บไว้ในร่างให้ครบก่อนโพสต์: ';
  if (message.startsWith(draftPrefix)) {
    final list = message.substring(draftPrefix.length);
    final platforms = list.split(', ');
    if (platforms.isNotEmpty &&
        platforms.length <= 6 &&
        platforms.toSet().length == platforms.length &&
        platforms.every(_platformLabels.contains)) {
      return 'Reconnect all channels saved in this draft before posting: $list';
    }
  }
  if (message == schedulePaidPlanMessage) {
    return getSchedulePaidPlanMessage(languageCode: 'en');
  }
  if (message == scheduleSubscriptionUnavailableMessage) {
    return getScheduleSubscriptionUnavailableMessage(languageCode: 'en');
  }
  const retryWarning = ' หากเคยกดยืนยันแล้ว ให้ตรวจปฏิทินก่อนเริ่มโพสต์ใหม่';
  // Schedule-ahead days come from the plan table or the server
  // (`maxScheduleAheadDays`): only a whole number from 1 to 365 is one.
  final hasRetryWarning = message.endsWith(retryWarning);
  final limit = _whole(
      RegExp(
          '^ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด ($_scheduleDays) วัน กรุณาเลือกเวลาใหม่\$'),
      hasRetryWarning
          ? message.substring(0, message.length - retryWarning.length)
          : message);
  if (limit != null) {
    return 'You can schedule posts up to ${limit[1]} days ahead. Choose another time.${hasRetryWarning ? ' If you already confirmed, check Calendar before starting a new post.' : ''}';
  }
  final planLimit = _whole(
      RegExp('^แพ็กเกจ (Starter|Pro|Business) '
          'ตั้งเวลาล่วงหน้าได้สูงสุด ($_scheduleDays) วัน\$'),
      message);
  if (planLimit != null) {
    return '${planLimit[1]}: schedule up to ${planLimit[2]} days ahead';
  }
  final count = _whole(RegExp(r'^โพสต์ไปยัง ([0-9]) ช่องทาง$'), message);
  if (count != null) {
    return 'Post to ${count[1]} ${count[1] == '1' ? 'channel' : 'channels'}';
  }
  final topic = _whole(RegExp(r'^หัวข้อ: #(.+)$', dotAll: true), message);
  if (topic != null) return 'Topic: #${topic[1]}';
  final cover = _whole(RegExp(r'^หน้าปกเลือกจากวินาทีที่ (\d+\.\d)$'), message);
  if (cover != null) return 'Cover selected at ${cover[1]} seconds';
  for (final privacy in _privacy.entries) {
    if (message == 'โพสต์ตรง (${privacy.key}) TikTok อาจประมวลผลหลายนาที') {
      return 'Direct post (${translated(privacy.value)}). TikTok may take several minutes to process.';
    }
  }
  const quota = ' ส่งไปจริงและใช้เครดิตโพสต์';
  for (final destination in ['TikTok', 'Facebook Page']) {
    final suffix = destination == 'TikTok'
        ? 'This really sends the video and uses your post credits.'
        : 'This really sends the post and uses your post credits.';
    if (message == 'ส่งเป็นร่างเข้า $destination$quota') {
      return 'Send as draft to $destination. ${translated(suffix)}';
    }
    for (var month = 0; month < _thaiMonths.length; month++) {
      final draft = _whole(
          RegExp(
              '^ส่งเข้าร่าง $destination เวลา ([1-9]|[12][0-9]|3[01]) ${RegExp.escape(_thaiMonths[month])} ([01][0-9]|2[0-3]):([0-5][0-9]) น\\.$quota\$'),
          message);
      if (draft != null) {
        final date = postDeeDate(
            DateTime(2000, month + 1, int.parse(draft[1]!)),
            languageCode: postDeeLanguageCode(context),
            withYear: false);
        return 'Send to $destination drafts on $date at ${draft[2]}:${draft[3]}. ${translated(suffix)}';
      }
    }
  }
  for (final label in _detailLabels.entries) {
    for (final answer in _answers.entries) {
      if (message == '${label.key}: ${answer.key}') {
        return '${translated(label.value)}: ${translated(answer.value)}';
      }
    }
  }
  final interactions = _whole(
      RegExp(
          r'^ความคิดเห็น: (เปิด|ปิด), Duet: (เปิด|ปิด), Stitch: (เปิด|ปิด)$'),
      message);
  if (interactions != null) {
    String onOff(String? value) => translated(value == 'เปิด' ? 'On' : 'Off');
    return 'Comments: ${onOff(interactions[1])}, Duet: ${onOff(interactions[2])}, Stitch: ${onOff(interactions[3])}';
  }
  return message;
}

RegExpMatch? _whole(RegExp regex, String value) {
  final match = regex.firstMatch(value);
  return match != null && match.start == 0 && match.end == value.length
      ? match
      : null;
}

const _thaiMonths = postDeeThaiMonthsShort;

const _platformLabels = [
  'TikTok',
  'YouTube Shorts',
  'Instagram Reels',
  'Facebook Reels',
  'Threads',
  'Shopee Video',
  'Lazada Video'
];
const _privacy = {
  'ทุกคน': 'Everyone',
  'เพื่อนที่ติดตามกัน': 'Friends who follow each other',
  'ผู้ติดตาม': 'Followers',
  'เฉพาะฉัน': 'Only me'
};
const _answers = {
  'ใช่': 'Yes',
  'ไม่ใช่': 'No',
  'มี': 'Yes',
  'ไม่มี': 'No',
  'ยังไม่ระบุ': 'Not specified',
  'ยังไม่ระบุ (ไม่บังคับ)': 'Not specified (optional)',
  'ยืนยันแล้ว': 'Confirmed',
  'ยังไม่ยืนยัน': 'Not confirmed'
};
const _detailLabels = {
  'โปรโมตแบรนด์ตนเอง': 'Promotes own brand',
  'เนื้อหาที่มีผู้สนับสนุน': 'Sponsored content',
  'สร้างโดย AI': 'AI-generated',
  'สำหรับเด็ก': 'Made for kids',
  'ภาพหรือเสียงจาก AI ที่ดูเหมือนจริง': 'AI-made images or audio that look real',
  'ข้อกำหนดการใช้เพลง TikTok': 'TikTok Music Usage Confirmation',
  'เมื่อโพสต์ ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok':
      'By posting, you agree to TikTok’s Music Usage Confirmation.',
  'นโยบายเนื้อหาที่มีผู้สนับสนุน': 'Branded Content Policy'
};
const _messages = <String, String>{
  'ไม่มีหัวข้อ': 'No topic',
  'แจ้งเตือนให้โพสต์เอง': 'Reminds you to post',
  'Threads เลือกหน้าปกจากคลิปเอง': 'Threads picks the cover from the video',
  'ตรวจข้อมูลและเลือกเวลาที่ต้องการโพสต์':
      'Review your details and choose when to post.',
  'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์':
      'Keep this screen open while your post is prepared and sent. You can cancel until PostDee starts creating the post.',
  'แก้แคปชั่น': 'Edit caption',
  'ยังไม่ได้เลือกคลิป': 'No video selected',
  'คลิปของคุณ': 'Your video',
  'วันนี้ไม่มีเวลาเหลือสำหรับตั้งโพสต์ เลือกโพสต์เลยหรือวันใหม่':
      'There is no time left to schedule a post today. Choose Post now or another day.',
  'เวลาตั้งโพสต์ไม่ถูกต้อง กรุณาเลือกใหม่':
      'The scheduled time is invalid. Choose another time.',
  'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต': 'The posting time must be in the future.',
  'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลยก่อนยืนยัน':
      'The previous time has passed. Choose a new time or Post now before confirming.',
  'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลย':
      'The previous time has passed. Choose a new time or Post now.',
  'Starter ตั้งเวลาล่วงหน้าได้ 10 วัน · Pro 15 วัน · Business 30 วัน กรุณาเลือกเวลาใหม่':
      'Starter can schedule up to 10 days ahead, Pro up to 15 days and Business up to 30 days. Choose another time.',
  'ตรวจสอบช่องทางไม่ได้': 'Could not check channels',
  'ยังไม่ได้เลือกช่องทาง': 'No channels selected',
  'ยังไม่ได้เชื่อมช่องทาง': 'No channels connected',
  'เลือกอย่างน้อย 1 ช่องทางก่อนเริ่มโพสต์':
      'Select at least 1 channel before posting.',
  'เชื่อมอย่างน้อย 1 ช่องทางก่อนโพสต์':
      'Connect at least 1 channel before posting.',
  'ไปเชื่อมช่องทาง': 'Connect a channel',
  'ไว้ก่อน': 'Not now',
  'พรีวิว': 'Preview',
  'ดูตัวอย่างคลิป': 'Preview video',
  'แคปชั่น': 'Caption',
  '(ไม่มีแคปชั่น)': '(No caption)',
  'ใช้แคปชั่นแยกตามช่องทางด้านล่าง':
      'Using separate captions for each channel below',
  'แก้ไข': 'Edit',
  'โพสต์ทันที': 'Post now',
  'ตั้งค่า TikTok ยังไม่ครบ': 'TikTok settings are incomplete',
  'ตั้งค่า YouTube ยังไม่ครบ': 'YouTube settings are incomplete',
  'ส่วนตัว (Private)': 'Private',
  'ไม่เป็นสาธารณะ (Unlisted)': 'Unlisted',
  'สาธารณะ (Public)': 'Public',
  'Reels + ฟีด': 'Reels + feed',
  'Reels อย่างเดียว': 'Reels only',
  'เผยแพร่บนเพจ': 'Publish to Page',
  'เก็บเป็นร่างบนเพจ Facebook ส่งไปจริงและใช้เครดิตโพสต์':
      'Save as a draft on your Facebook Page. It is really sent and uses your post credits.',
  'ตั้งค่า Facebook ยังไม่ครบ': 'Facebook settings are incomplete',
  'ยังตรวจบัญชีของช่องทางนี้ไม่ได้': 'Could not check this channel’s account yet',
  'ยังไม่ทราบรูปแบบเผยแพร่': 'Publishing method not known yet',
  'Instagram ตั้งเป็นส่วนตัวรายโพสต์ไม่ได้ ถ้าบัญชีเป็นสาธารณะ ทุกคนจะเห็นวิดีโอนี้':
      'Instagram cannot make a single post private. If your account is public, everyone can see this video.',
  'ยังไม่ได้เลือกช่องทาง กลับไปเลือกก่อนโพสต์':
      'No channels selected. Go back and choose channels before posting.',
  'ยังตรวจบัญชีหรือเพจของบางช่องทางไม่ได้ กรุณารีเฟรชหรือเชื่อมต่ออีกครั้ง':
      'Could not check the account or Page for some channels yet. Refresh channels or reconnect them.',
  'ยังตรวจรูปแบบเผยแพร่ของบางช่องทางไม่ได้ กรุณากลับไปเลือกช่องทางอีกครั้ง':
      'Could not check how some channels will publish. Go back and choose the channels again.',
  'เมื่อกดยืนยันโพสต์หรือตั้งเวลา คุณรับรองว่าเนื้อหาที่อัปโหลดเป็นไปตามข้อกำหนดการให้บริการ YouTube รวมถึงกฎชุมชน โปรดอย่าละเมิดลิขสิทธิ์หรือความเป็นส่วนตัวของผู้อื่น':
      'By confirming a post or schedule, you certify that your uploaded content complies with YouTube’s Terms of Service and Community Guidelines. Respect other people’s copyright and privacy.',
  'อ่านข้อกำหนด YouTube': 'Read YouTube terms',
  'เปิดข้อกำหนด YouTube ไม่สำเร็จ ลองใหม่หรือเปิด m.youtube.com/terms ในเบราว์เซอร์':
      'Could not open YouTube terms. Try again or open m.youtube.com/terms in your browser.',
  'ดูคลิป': 'Watch video',
  'ดูหน้าปก': 'View cover',
  'หน้าปกที่เลือกใน PostDee': 'Cover selected in PostDee',
  'ภาพตัวอย่างก่อนส่ง หน้าตาจริงอาจต่างตามแพลตฟอร์ม':
      'Preview before sending. Appearance may vary by platform.',
  'ย่อแคปชั่น': 'Collapse caption',
  'ดูแคปชั่นทั้งหมด': 'Show full caption',
  'เสียงจากคลิป': 'Video audio',
  'ยังแสดงปกไม่ได้': 'Could not display the cover',
  'ข้อมูลพรีวิว': 'Preview information',
  'หัวใจและความคิดเห็นเป็นภาพตัวอย่าง':
      'Hearts and comments here are samples only.',
  'ปิด': 'Close',
  'TikTok ใช้เฟรมนี้เมื่อโพสต์ตรง ถ้าส่งเป็นร่างใน TikTok ให้เลือกหน้าปกใน TikTok':
      'TikTok uses this frame for a direct post. For a TikTok draft, choose the cover in TikTok.',
  'YouTube ไม่ใช้หน้าปกนี้ เลือกหน้าปกในแอป YouTube':
      'YouTube does not use this cover. Choose the cover in the YouTube app.',
  'Facebook อาจใช้เฟรมอื่นเป็นหน้าปก':
      'Facebook may use a different frame as the cover.',
  'หน้าปกบนแต่ละช่องทาง': 'Covers on each channel',
  'Instagram Reels: ใช้เฟรมที่เลือกเป็นหน้าปก':
      'Instagram Reels: Uses the selected frame as the cover',
  'Facebook Reels: Facebook อาจใช้เฟรมอื่นเป็นหน้าปก':
      'Facebook Reels: Facebook may use a different frame as the cover',
  'TikTok: โพสต์ตรงใช้เฟรมที่เลือก ถ้าส่งเป็นร่างใน TikTok ให้เลือกหน้าปกใน TikTok':
      'TikTok: Direct post uses the selected frame; for a TikTok draft, choose the cover in TikTok',
  'YouTube Shorts: เลือกหน้าปกในแอป YouTube':
      'YouTube Shorts: Choose the cover in the YouTube app',
  'Threads: Threads เลือกหน้าปกจากคลิปเอง':
      'Threads: Threads picks the cover from the video',
  'ตั้งเวลาโพสต์': 'Post timing',
  'ตั้งเวลาแยกตามช่องทาง': 'Schedule each channel separately',
  'แต่ละช่องทางเลือกวันและเวลาของตัวเองได้':
      'Each channel can have its own date and time.',
  'ร่างนี้เริ่มส่งแล้ว จึงเปลี่ยนรูปแบบการตั้งเวลาไม่ได้':
      'Sending has started for this draft, so its scheduling mode cannot be changed.',
  'ใช้เวลานี้': 'Use this time',
  'โพสต์เลย': 'Post now',
  'ตั้งเวลา': 'Schedule',
  'วันนี้': 'Today',
  'พรุ่งนี้': 'Tomorrow',
  'เลือกวัน': 'Choose date',
  'เลือกเวลา': 'Choose time',
  'กำหนดเอง': 'Custom',
};

class ReviewText extends StatelessWidget {
  const ReviewText(this.message,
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
      PostDeeBalancedWrap(child: Text(localizeReviewMessage(context, message),
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap));
}
