import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';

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
  final body = _resultBody(context, message);
  if (body != null) return body;
  const replayPrefix = 'พบรายการเดิม · ';
  if (message.startsWith(replayPrefix)) {
    final replayBody =
        _resultBody(context, message.substring(replayPrefix.length));
    if (replayBody != null) {
      return 'Existing post found · ${translatePostDeeEnglish(postDeeLanguageCode(context), replayBody)}';
    }
  }
  final platform = _whole(_platformOutcomePattern, message);
  if (platform != null) {
    return '${platform[1]} · ${translatePostDeeEnglish(postDeeLanguageCode(context), _outcomes[platform[2]]!)}';
  }
  final retryNote = _whole(_separateRetryNotePattern, message);
  if (retryNote != null) {
    return 'Accepted ${retryNote[1]} of ${retryNote[2]} channels · Trying again sends only the remaining channels';
  }
  return message;
}

/// Thai copy for [publishSeparateRetryNote]; only the two counts vary.
final _separateRetryNotePattern = RegExp(
    r'^รับรายการแล้ว ([0-9]+) จาก ([0-9]+) ช่องทาง · ลองอีกครั้งจะส่งเฉพาะช่องทางที่เหลือ$');

/// The publishing screen's error note when separate channel posts failed
/// after some were accepted: Retry sends only the rest.
String publishSeparateRetryNote(int done, int total) =>
    'รับรายการแล้ว $done จาก $total ช่องทาง · ลองอีกครั้งจะส่งเฉพาะช่องทางที่เหลือ';

/// The done view's note when a file of the send was made without the
/// HDR-to-SDR colour conversion, so the post may look paler than the clip.
const publishHdrToneMapSkippedNote =
    'ปรับสีวิดีโอ HDR นี้ไม่สำเร็จ โพสต์อาจดูซีดกว่าคลิปต้นฉบับ';

String _channels(String count) =>
    '$count ${count == '1' ? 'channel' : 'channels'}';

String? _resultBody(BuildContext context, String message) {
  final fixed = _resultBodies[message];
  if (fixed != null) return fixed;
  for (final (pattern, format) in _bodyPatterns) {
    final count = _whole(pattern, message);
    if (count != null) return format(count[1]!);
  }
  final delivered = _whole(_deliveredPattern, message);
  return delivered == null
      ? null
      : 'Delivered to ${_channels(delivered[1]!)} · ${translatePostDeeEnglish(postDeeLanguageCode(context), _outcomes[delivered[2]]!)}';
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
final _deliveredPattern = RegExp(
    '^ส่ง ([0-6]) ช่องทางสำเร็จ · (${_outcomes.keys.map(RegExp.escape).join('|')})\$');
final _platformOutcomePattern = RegExp(
    '^(${_platforms.map(RegExp.escape).join('|')}) · (${_outcomes.keys.map(RegExp.escape).join('|')})\$');
final _bodyPatterns = <(RegExp, String Function(String))>[
  (
    RegExp(
        r'^ระบบรับผลจาก ([0-6]) ช่องทางแล้ว แต่ยังยืนยันรูปแบบปลายทางไม่ได้$'),
    (n) =>
        'Results received from ${_channels(n)}, but the delivery outcome is not confirmed.'
  ),
  (
    RegExp(r'^ส่ง ([0-6]) ช่องทางเป็นร่างแล้ว · ส่งออกจริงและใช้โควตาโพสต์$'),
    (n) =>
        'Sent as ${n == '1' ? 'a draft' : 'drafts'} to ${_channels(n)} · Data was sent and post quota was used.'
  ),
  (
    RegExp(
        r'^ระบบกำลังส่ง ([0-6]) ช่องทาง กรุณาตรวจผลอีกครั้งในหน้ารายการโพสต์$'),
    (n) =>
        'Sending to ${_channels(n)}. Check the result again in your post list.'
  ),
  (
    RegExp(r'^ส่ง ([0-6]) ช่องทางสำเร็จแล้ว$'),
    (n) => 'Sent to ${_channels(n)}.'
  ),
  (
    RegExp(r'^ระบบรับรายการตั้งเวลาสำหรับ ([0-6]) ช่องทางแล้ว$'),
    (n) => 'Scheduled post received for ${_channels(n)}.'
  ),
  (
    RegExp(r'^ระบบรับรายการ ([0-6]) ช่องทางแล้ว กำลังส่ง$'),
    (n) => 'Post received for ${_channels(n)}. Delivery is in progress.'
  ),
];

const _platforms = [
  'TikTok',
  'YouTube Shorts',
  'Instagram Reels',
  'Facebook Reels',
  'Shopee Video',
  'Lazada Video'
];
const _outcomes = {
  'ส่งเป็นร่างแล้ว': 'Sent as draft',
  'ส่วนตัว': 'Private',
  'ไม่แสดงในรายการ': 'Unlisted',
  'เผยแพร่แล้ว': 'Published',
  'ผลยังไม่ยืนยัน': 'Delivery unconfirmed',
  'ส่งสำเร็จหลายรูปแบบ': 'Delivered with different visibility',
};
const _resultBodies = {
  'ส่งสำเร็จเพียงบางช่องทาง กรุณาเปิดรายละเอียดเพื่อตรวจช่องทางที่ไม่สำเร็จ':
      'Only some channels succeeded. Open the post details to check the channels that failed.',
  'รายการนี้ส่งไม่สำเร็จ เปิดรายละเอียดเพื่อดูสิ่งที่ต้องแก้':
      'This post was not sent. Open the details to see what needs fixing.',
};
const _messages = <String, String>{
  ..._outcomes,
  ..._resultBodies,
  'กำลังเตรียมข้อมูล': 'Preparing post',
  'กำลังตรวจสอบระบบโพสต์': 'Checking publishing service',
  'กำลังตรวจสอบแพ็กเกจ': 'Checking plan',
  'กำลังใส่ลายน้ำ': 'Applying watermark',
  'กำลังอัปโหลดวิดีโอ': 'Uploading video',
  'กำลังเชื่อมต่ออัปโหลดใหม่': 'Reconnecting upload',
  'กำลังอัปโหลดหน้าปก': 'Uploading cover',
  'กำลังสร้างคิวโพสต์': 'Creating post',
  'กำลังยืนยันรายการ': 'Finalizing post',
  publishProgressBySteps: 'Step progress',
  publishProgressByBytes: 'Progress by data sent',
  'เตรียมข้อมูล': 'Prepare',
  'อัปโหลด': 'Upload',
  'สร้างคิว': 'Queue',
  'เสร็จแล้ว': 'Done',
  'กำลังทำ': 'In progress',
  'รอขั้นตอน': 'Waiting',
  publishProgressBasisNote:
      'While uploading, the percentage follows the data actually sent. At other times, it follows the steps.',
  'กรุณาเปิดแอปหน้านี้ไว้ระหว่างเตรียมและส่งข้อมูล ยังยกเลิกไม่ได้จนจบขั้นตอน':
      'Keep this screen open while your post is prepared and sent. You cannot cancel until this step finishes.',
  'ยังยกเลิกไม่ได้ระหว่างส่งข้อมูล กรุณารอจนจบขั้นตอน':
      'You cannot cancel while data is being sent. Wait for this step to finish.',
  'กรุณาเปิดแอปหน้านี้ไว้ระหว่างเตรียมและส่งข้อมูล ยกเลิกได้จนกว่าระบบจะเริ่มสร้างโพสต์':
      'Keep this screen open while your post is prepared and sent. You can cancel until PostDee starts creating the post.',
  'กำลังหยุดการส่ง ร่างยังอยู่ในเครื่อง':
      'Stopping. Your draft is still on this device.',
  'ระบบเริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ กรุณาเปิดแอปหน้านี้ไว้จนจบขั้นตอน':
      'PostDee has started creating the post, so it can no longer be cancelled. Keep this screen open until this step finishes.',
  'ระบบเริ่มสร้างโพสต์แล้ว ยกเลิกไม่ได้ กรุณารอจนจบขั้นตอน':
      'PostDee has started creating the post, so it can no longer be cancelled. Wait for this step to finish.',
  'กำลังยกเลิกการส่ง กรุณารอสักครู่': 'Cancelling. Please wait a moment.',
  'ยกเลิกการส่ง': 'Cancel sending',
  'กำลังยกเลิก…': 'Cancelling…',
  'ยกเลิกการส่งโพสต์นี้ไหม': 'Cancel sending this post?',
  'ระบบจะหยุดก่อนสร้างโพสต์ ร่างยังอยู่ในเครื่อง ส่งใหม่ได้ภายหลัง':
      'PostDee stops before the post is created. Your draft stays on this device, so you can send it later.',
  'ส่งต่อ': 'Keep sending',
  'บัญชีที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดรายการโพสต์ใหม่':
      'Your account has changed. Reopen the post list.',
  'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจการเชื่อมต่อแล้วลองใหม่':
      'An error occurred while sending your post. Check your connection and try again.',
  'ส่งโพสต์ไม่สำเร็จ': 'Could not send post',
  'ลองใหม่': 'Try again',
  'กลับไปตรวจสอบ': 'Go back and check',
  'ดูโพสต์นี้': 'View this post',
  'โพสต์เลย': 'Post now',
  'เสร็จสิ้น': 'Done',
  'ส่งสำเร็จบางช่องทาง': 'Delivered to some channels',
  'กำลังส่ง': 'Sending post',
  'ส่งสำเร็จ': 'Post sent',
  'ส่งไม่สำเร็จ': 'Post not sent',
  'จัดคิวส่งตามเวลาแล้ว': 'Post scheduled',
  'รับรายการแล้ว': 'Post received',
  publishHdrToneMapSkippedNote:
      'The colors of this HDR video could not be adjusted, so the post may look paler than the original clip.',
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
      Text(localizePublishFlowMessage(context, message),
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap);
}
