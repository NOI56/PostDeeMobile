import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../shared/postdee_line_breaks.dart';

bool coverEditorUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String coverEditorText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// App-owned cover controls and known errors only. Never pass filenames,
/// paths or provider details through a generic substitution.
String localizeCoverEditorMessage(BuildContext context, String message) =>
    coverEditorUsesThai(context) || !_messages.containsKey(message)
        ? message
        : translatePostDeeEnglish(
            postDeeLanguageCode(context), _messages[message]!);

String coverTimelineSemantics(BuildContext context, String elapsed,
        String duration, int remainingSeconds) =>
    coverEditorText(
        context,
        '$elapsed จาก $duration เหลือ $remainingSeconds วินาที',
        '$elapsed of $duration, $remainingSeconds ${remainingSeconds == 1 ? 'second' : 'seconds'} remaining');

String coverRemainingTime(BuildContext context, int seconds) =>
    coverEditorText(context, 'เหลือ $seconds วิ', '$seconds sec remaining');

const _messages = <String, String>{
  'เลือกหน้าปก': 'Choose cover',
  'เลือกเฟรมหน้าปกจากคลิป': 'Choose a cover frame',
  'เลื่อนเลือกภาพจากคลิป': 'Slide to choose a frame from your video',
  'ภาพตัวอย่างจะเปลี่ยนตามตำแหน่งเวลา แล้วใช้ภาพนั้นเป็นหน้าปก':
      'Move the slider to preview a frame, then use it as your cover.',
  'กำลังสร้างหน้าปก...': 'Creating cover...',
  'ใช้หน้าปกนี้': 'Use this cover',
  'ยังเล่นคลิปตัวอย่างไม่ได้ แต่ยังเลือกเฟรมและสร้างหน้าปกได้':
      'Video preview is unavailable. You can still choose a frame and create a cover.',
  'สร้างหน้าปกไม่สำเร็จ กรุณาลองใหม่':
      'Could not create the cover. Please try again.',
  'ไม่พบไฟล์วิดีโอสำหรับสร้างหน้าปก กรุณาเลือกวิดีโออีกครั้ง':
      'Video file not found. Choose your video again.',
  'ไม่พบหน้าปก กรุณาเลือกรูปใหม่':
      'Cover image not found. Choose another image.',
  'สร้างหน้าปกไม่สำเร็จ กรุณาเลือกเฟรมหรือรูปอื่น':
      'Could not create the cover image. Choose another frame or image.',
  'ตำแหน่งวิดีโอ': 'Video position',
  'พรีวิว': 'Preview',
  'ในหน้าโปรไฟล์ TikTok และ Instagram ช่องปกจะตัดบนกับล่างออกนิดหน่อย':
      'TikTok and Instagram profiles trim a little off the top and bottom of the cover.',
  'กำลังโหลดวิดีโอ...': 'Loading video...',
  'ลองใหม่': 'Try again',
};

class CoverEditorText extends StatelessWidget {
  const CoverEditorText(this.message,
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
      PostDeeBalancedWrap(child: Text(localizeCoverEditorMessage(context, message),
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap));
}
