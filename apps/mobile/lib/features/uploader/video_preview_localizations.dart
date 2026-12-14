import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../shared/postdee_line_breaks.dart';

bool videoPreviewUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String videoPreviewText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// Translate app-owned preview copy at render time. Never pass filenames,
/// captions, titles or account names. Unknown provider details stay raw.
String localizeVideoPreviewMessage(BuildContext context, String message) {
  final localized = _localizeVideoPreviewMessage(context, message);
  return localized == message
      ? message
      : translatePostDeeEnglish(postDeeLanguageCode(context), localized);
}

String _localizeVideoPreviewMessage(BuildContext context, String message) {
  if (videoPreviewUsesThai(context)) return message;
  final known = _messages[message];
  if (known != null) return known;
  final percent = _percentage.firstMatch(message);
  if (percent != null && percent.start == 0 && percent.end == message.length) {
    return '${percent[1]} percent';
  }
  return message;
}

final _percentage = RegExp(r'^(100|[1-9]?[0-9]) เปอร์เซ็นต์$');

const _messages = <String, String>{
  'ดูคลิป': 'Watch video',
  'พรีวิว': 'Preview',
  'เล่นคลิป': 'Play video',
  'หยุดคลิป': 'Pause video',
  'เริ่มคลิปใหม่': 'Restart video',
  'เลื่อนเวลาคลิป': 'Seek video',
  'ปรับเสียงพรีวิว': 'Adjust preview volume',
  'เปิดเสียงพรีวิว': 'Unmute preview',
  'ปิดเสียงพรีวิว': 'Mute preview',
  'ระดับเสียงพรีวิว': 'Preview volume',
  'ตัดต่อคลิป': 'Edit clip',
  'กำลังเปิดคลิป…': 'Opening video…',
  'ยังเปิดคลิปไม่ได้': 'Could not open this video',
  'ลองเปิดอีกครั้ง หรือกลับไปเลือกคลิปอื่น':
      'Try opening it again, or go back and choose another video.',
  'ลองอีกครั้ง': 'Try again',
  'กลับไปตรวจสถานะเพื่อเปิดตัวอย่างล่าสุด':
      'Go back and check the post status to open the latest preview.',
  'บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดคลิปอีกครั้ง':
      'You switched PostDee accounts. Please reopen the video.',
  'ยังเล่นคลิปไม่ได้ ลองอีกครั้ง': 'Could not play this video. Try again.',
  'คลิปยังไม่เล่น ถ้ากำลังคุยสายอยู่ ให้วางสายแล้วกดเล่นอีกครั้ง':
      "The video didn't start. If you're on a call, end it and tap play again.",
  'ยังปรับเสียงไม่ได้ ลองอีกครั้ง':
      'Could not adjust the preview volume. Try again.',
};

class VideoPreviewText extends StatelessWidget {
  const VideoPreviewText(this.message,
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
      PostDeeBalancedWrap(child: Text(localizeVideoPreviewMessage(context, message),
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap));
}
