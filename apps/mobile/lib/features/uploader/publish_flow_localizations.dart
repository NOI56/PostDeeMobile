import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../shared/postdee_line_breaks.dart';

bool publishFlowUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String publishFlowText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// App-owned progress and result copy only. Never pass raw post IDs, account
/// names, captions or provider details through generic substitutions.
String localizePublishFlowMessage(BuildContext context, String message) {
  final localized = _localizePublishFlowMessage(context, message);
  return localized == message
      ? message
      : translatePostDeeEnglish(postDeeLanguageCode(context), localized);
}

String _localizePublishFlowMessage(BuildContext context, String message) {
  if (publishFlowUsesThai(context)) return message;
  final fixed = _messages[message];
  if (fixed != null) return fixed;
  final progress = _whole(_progressPattern, message);
  if (progress != null) {
    return progress[2] == publishProgressByBytes
        ? '${progress[1]}% · Progress by data sent'
        : '${progress[1]}% · Step progress';
  }
  final uploaded = _whole(_uploadedPattern, message);
  if (uploaded != null) {
    final code = postDeeLanguageCode(context);
    final bytes = translatePostDeeEnglish(code,
        'Uploaded ${uploaded[1]} ${uploaded[2]} of ${uploaded[3]} ${uploaded[2]}');
    final note = uploaded[4];
    if (note == null) return bytes;
    final localizedNote = _uploadNote(note);
    return localizedNote == null
        ? message
        : '$bytes · ${translatePostDeeEnglish(code, localizedNote)}';
  }
  final processing = _whole(_processingPattern, message);
  if (processing != null) return 'Processing ${_channels(processing[1]!)}';
  final body = _resultBody(message);
  if (body != null) return body;
  final replayPrefix = [publishReplayPrefix, 'พบรายการเดิม · ']
      .where(message.startsWith)
      .firstOrNull;
  if (replayPrefix != null) {
    final replayBody =
        _resultBody(message.substring(replayPrefix.length));
    if (replayBody != null) {
      return 'This post was already sent earlier. ${translatePostDeeEnglish(postDeeLanguageCode(context), replayBody)}';
    }
  }
  final platform = _whole(_platformOutcomePattern, message);
  if (platform != null) {
    return '${platform[1]} · ${translatePostDeeEnglish(postDeeLanguageCode(context), _outcomes[platform[2]]!)}';
  }
  final retryNote = _whole(_separateRetryNotePattern, message);
  if (retryNote != null) {
    return 'Received by PostDee: ${retryNote[1]} of ${retryNote[2]} channels. Trying again sends only the remaining channels.';
  }
  return message;
}

/// Thai copy for [publishSeparateRetryNote]; only the two counts vary.
final _separateRetryNotePattern = RegExp(
    r'^(?:PostDee รับแล้ว|รับรายการแล้ว) ([0-9]+) จาก ([0-9]+) ช่องทาง ลองอีกครั้งจะส่งเฉพาะช่องทางที่เหลือ$');

/// The publishing screen's error note when separate channel posts failed
/// after some were accepted: Retry sends only the rest.
String publishSeparateRetryNote(int done, int total) =>
    'PostDee รับแล้ว $done จาก $total ช่องทาง ลองอีกครั้งจะส่งเฉพาะช่องทางที่เหลือ';

/// Draft clean-up warnings a send receipt may end with, on their own line.
const publishDraftListRefreshWarning =
    '\nลบร่างแล้ว แต่รีเฟรชรายการร่างไม่สำเร็จ';
const publishDraftDeleteWarning =
    '\nโพสต์เข้าคิวแล้ว แต่ลบร่างในเครื่องไม่สำเร็จ';

/// Put before the done view's body when the server already had this post.
const publishReplayPrefix = 'โพสต์นี้ส่งไปก่อนแล้ว ';

/// The done view's note when a file of the send was made without the
/// HDR-to-SDR colour conversion, so the post may look paler than the clip.
const publishHdrToneMapSkippedNote =
    'ปรับสีวิดีโอ HDR นี้ไม่สำเร็จ โพสต์อาจดูซีดกว่าคลิปต้นฉบับ';

/// Owner decision 2026-12-11: a member may leave PostDee while a post is
/// prepared and sent (publish_background_send.dart). The send page's notice
/// while the post is still cancellable, also shown on the review step.
const publishLeaveAppCancellableNotice =
    'ออกจากแอปได้ PostDee จะเตรียมและส่งต่อจนเสร็จ ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์';

/// The send page's notice when this send has no Cancel (a clip set).
const publishLeaveAppNotice =
    'ออกจากแอปได้ PostDee จะเตรียมและส่งต่อจนเสร็จ ขั้นตอนนี้ยังยกเลิกไม่ได้';

/// The send page's notice once the post request has started.
const publishLeaveAppCommittedNotice =
    'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ ออกจากแอปได้ PostDee จะส่งต่อจนเสร็จ';

/// The review step's notice where PostDee cannot go on in the background
/// (the website, iOS): the send needs the app open, as before.
const publishKeepOpenCancellableNotice =
    'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์';

/// The sending notification's title and the notices a send leaves when it
/// ends while the member is in another app.
const publishSendingNotificationTitle = 'PostDee กำลังส่งโพสต์';
const publishDoneNoticeText = 'แตะเพื่อดูผลการส่ง';
const publishFailedNoticeText =
    'ร่างยังอยู่ในเครื่อง แตะเพื่อเปิดแล้วลองอีกครั้ง';
const publishStoppedNoticeTitle = 'PostDee หยุดส่งโพสต์นี้แล้ว';
const publishStoppedNoticeText = 'แตะเพื่อเปิดและดูรายละเอียด';

String _channels(String count) =>
    '$count ${count == '1' ? 'channel' : 'channels'}';

String? _resultBody(String message) {
  final fixed = _resultBodies[message];
  if (fixed != null) return fixed;
  for (final (pattern, format) in _bodyPatterns) {
    final count = _whole(pattern, message);
    if (count != null) return format(count[1]!);
  }
  return null;
}

RegExpMatch? _whole(RegExp pattern, String message) {
  final match = pattern.firstMatch(message);
  return match != null && match.start == 0 && match.end == message.length
      ? match
      : null;
}

/// The percent caption's basis while the bar moves by steps.
const publishProgressBySteps = 'ความคืบหน้าตามขั้นตอน';

/// The percent caption's basis while the bar moves by the bytes uploaded.
const publishProgressByBytes = 'ความคืบหน้าตามข้อมูลที่ส่ง';

/// Under the steps: what the percent follows, true in every stage.
const publishProgressBasisNote =
    'ช่วงอัปโหลด เปอร์เซ็นต์ขยับตามข้อมูลที่ส่งจริง ช่วงอื่นขยับตามขั้นตอนงาน';

final _progressPattern = RegExp('^(100|[1-9]?[0-9])% · '
    '(${RegExp.escape(publishProgressBySteps)}|'
    '${RegExp.escape(publishProgressByBytes)})\$');

/// "อัปโหลดแล้ว 120 MB จาก 300 MB", with a retry note after " · " (see
/// publishUploadedBytesLine). Both sizes share one unit.
final _uploadedPattern = RegExp(
    r'^อัปโหลดแล้ว ([0-9]{1,6}(?:\.[0-9])?) (MB|KB) จาก ([0-9]{1,6}(?:\.[0-9])?) \2'
    r'(?: · (.+))?$');
final _uploadRetryPattern =
    RegExp(r'^สัญญาณไม่เสถียร กำลังส่งใหม่ \(ครั้งที่ ([0-9]) จาก ([0-9])\)$');

/// The English of an upload retry note, or null for any other text.
String? _uploadNote(String note) {
  final retry = _whole(_uploadRetryPattern, note);
  if (retry != null) {
    return 'Connection is unstable. Sending again (try ${retry[1]} of ${retry[2]})';
  }
  return note == 'ลิงก์อัปโหลดหมดอายุ กำลังลองใหม่...'
      ? 'The upload link expired. Retrying...'
      : null;
}

final _processingPattern = RegExp(r'^กำลังดำเนินการสำหรับ ([0-6]) ช่องทาง$');
final _platformOutcomePattern = RegExp(
    '^(${_platforms.map(RegExp.escape).join('|')}) · (${_outcomes.keys.map(RegExp.escape).join('|')})\$');
final _bodyPatterns = <(RegExp, String Function(String))>[
  (
    RegExp(
        r'^([0-6]) ช่องทางตอบกลับแล้ว แต่ยังบอกไม่ได้ว่าโพสต์ขึ้นแบบไหน ดูรายละเอียดโพสต์$'),
    (n) =>
        '${_channels(n)} replied, but we cannot tell yet how the post appears there. Check the post details.'
  ),
  (
    RegExp(r'^ส่งเป็นร่างในแอปของ ([0-6]) ช่องทางแล้ว ใช้เครดิตโพสต์แล้ว$'),
    (n) =>
        'Sent to ${_channels(n)} as ${n == '1' ? 'a draft inside that app' : 'drafts inside those apps'}. Post credits were used.'
  ),
  (
    RegExp(
        r'^ระบบกำลังส่ง ([0-6]) ช่องทาง กรุณาตรวจผลอีกครั้งในหน้ารายการโพสต์$'),
    (n) =>
        'Sending to ${_channels(n)}. Check the result again in your post list.'
  ),
  (
    RegExp(r'^ส่งครบ ([0-6]) ช่องทาง$'),
    (n) => 'Sent to ${_channels(n)}.'
  ),
  (
    RegExp(r'^PostDee รับโพสต์ตั้งเวลาสำหรับ ([0-6]) ช่องทางแล้ว$'),
    (n) => 'PostDee has your scheduled post for ${_channels(n)}.'
  ),
  (
    RegExp(r'^PostDee รับโพสต์สำหรับ ([0-6]) ช่องทางแล้ว กำลังส่ง$'),
    (n) => 'PostDee has your post for ${_channels(n)} and is sending it now.'
  ),
];

const _platforms = [
  'TikTok',
  'YouTube Shorts',
  'Instagram Reels',
  'Facebook Reels',
  'Threads',
  'Shopee Video',
  'Lazada Video'
];
const _outcomes = {
  'ส่งเป็นร่าง': 'Sent as draft',
  'ส่วนตัว': 'Private',
  'ไม่เป็นสาธารณะ': 'Unlisted',
  'เผยแพร่แล้ว': 'Published',
  'ไม่ทราบผล': 'Result unknown',
  'การมองเห็นต่างกัน': 'Visibility differs',
  // Earlier Thai wording, still found in saved results.
  'ส่งเป็นร่างแล้ว': 'Sent as draft',
  'ไม่แสดงในรายการ': 'Unlisted',
  'ผลยังไม่ยืนยัน': 'Result unknown',
  'ส่งสำเร็จหลายรูปแบบ': 'Visibility differs',
};
const _resultBodies = {
  'ส่งสำเร็จบางช่องทาง เปิดรายละเอียดเพื่อดูว่าช่องทางไหนไม่สำเร็จ':
      'Only some channels succeeded. Open the post details to check the channels that failed.',
  'รายการนี้ส่งไม่สำเร็จ เปิดรายละเอียดเพื่อดูสิ่งที่ต้องแก้':
      'This post was not sent. Open the details to see what needs fixing.',
};
const _messages = <String, String>{
  ..._outcomes,
  ..._resultBodies,
  'กำลังเตรียมข้อมูล': 'Preparing post',
  'กำลังตรวจความพร้อม': 'Checking readiness',
  'กำลังตรวจสอบแพ็กเกจ': 'Checking plan',
  'กำลังอัปโหลดวิดีโอ': 'Uploading video',
  'กำลังเชื่อมต่ออัปโหลดใหม่': 'Reconnecting upload',
  'กำลังอัปโหลดหน้าปก': 'Uploading cover',
  'กำลังสร้างโพสต์': 'Creating post',
  'กำลังยืนยันรายการ': 'Finalizing post',
  publishProgressBySteps: 'Step progress',
  publishProgressByBytes: 'Progress by data sent',
  'เตรียมข้อมูล': 'Prepare',
  'อัปโหลด': 'Upload',
  'สร้างโพสต์': 'Create post',
  'เสร็จแล้ว': 'Done',
  'กำลังทำ': 'In progress',
  'รอขั้นตอน': 'Waiting',
  publishProgressBasisNote:
      'While uploading, the percentage follows the data actually sent. At other times, it follows the steps.',
  'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ขั้นตอนนี้ยังยกเลิกไม่ได้':
      'Keep this screen open while your post is prepared and sent. This step cannot be cancelled.',
  'ยังยกเลิกไม่ได้ระหว่างส่งข้อมูล กรุณารอจนจบขั้นตอน':
      'You cannot cancel while data is being sent. Wait for this step to finish.',
  'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์':
      'Keep this screen open while your post is prepared and sent. You can cancel until PostDee starts creating the post.',
  'กำลังหยุดการส่ง ร่างยังอยู่ในเครื่อง':
      'Stopping. Your draft is still on this device.',
  'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ เปิดหน้านี้ไว้จนเสร็จ':
      'PostDee has started creating the post, so it cannot be cancelled. Keep this screen open until it finishes.',
  'เริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ กรุณารอจนเสร็จ':
      'PostDee has started creating the post, so it cannot be cancelled. Please wait until it finishes.',
  'กำลังยกเลิกการส่ง กรุณารอสักครู่': 'Cancelling. Please wait a moment.',
  'ยกเลิกการส่ง': 'Cancel sending',
  'กำลังยกเลิก…': 'Cancelling…',
  'ยกเลิกการส่งโพสต์นี้ไหม': 'Cancel sending this post?',
  'ระบบจะหยุดก่อนสร้างโพสต์ ร่างยังอยู่ในเครื่อง ส่งใหม่ได้ภายหลัง':
      'PostDee stops before the post is created. Your draft stays on this device, so you can send it later.',
  'ยกเลิกการส่งชุดคลิปนี้ไหม': 'Cancel sending this set?',
  'ตอนที่ PostDee รับแล้วจะโพสต์ตามเดิม ตอนที่เหลือจะหยุด และยังอยู่ในชุดคลิปให้แก้แล้วส่งใหม่ได้':
      'Parts PostDee already received still go out. The rest stop and stay in this set, so you can edit them and send again.',
  'ส่งโพสต์ต่อ': 'Keep sending',
  'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดรายการโพสต์อีกครั้ง':
      'You switched PostDee accounts. Please reopen the post list.',
  'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่':
      'Something went wrong while sending your post. Check your internet and try again.',
  'ส่งโพสต์ไม่สำเร็จ': 'Could not send post',
  'ลองใหม่': 'Try again',
  'กลับไปตรวจสอบ': 'Go back and check',
  'ดูโพสต์นี้': 'View this post',
  'โพสต์เลย': 'Post now',
  'เสร็จสิ้น': 'Done',
  'ส่งสำเร็จบางช่องทาง': 'Partly delivered',
  'กำลังส่ง': 'Sending post',
  'ส่งสำเร็จ': 'Post sent',
  'ส่งไม่สำเร็จ': 'Post not sent',
  'ตั้งเวลาโพสต์แล้ว': 'Post scheduled',
  'PostDee รับโพสต์แล้ว': 'PostDee has your post',
  publishHdrToneMapSkippedNote:
      'The colors of this HDR video could not be adjusted, so the post may look paler than the original clip.',
  publishLeaveAppCancellableNotice:
      'You can leave the app. PostDee keeps preparing and sending until it finishes. You can cancel until PostDee starts creating the post.',
  publishLeaveAppNotice:
      'You can leave the app. PostDee keeps preparing and sending until it finishes. This step cannot be cancelled.',
  publishLeaveAppCommittedNotice:
      'PostDee has started creating the post, so it cannot be cancelled. You can leave the app; PostDee will finish sending it.',
  publishSendingNotificationTitle: 'PostDee is sending your post',
  publishDoneNoticeText: 'Tap to see the result.',
  publishFailedNoticeText:
      'Your draft is still on this device. Tap to open PostDee and try again.',
  publishStoppedNoticeTitle: 'PostDee stopped sending this post',
  publishStoppedNoticeText: 'Tap to open PostDee and see why.',
};

class PublishFlowText extends StatelessWidget {
  const PublishFlowText(this.message,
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
      PostDeeBalancedWrap(child: Text(localizePublishFlowMessage(context, message),
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap));
}
