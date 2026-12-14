import '../../core/network/postdee_api_client.dart';

/// What to tell the seller when an AI caption answer is only the server's
/// template ([RealClipCaptionResult.isFallback]): the AI could not write this
/// time, their own text is untouched, and whether it cost a credit.
///
/// The template text itself ("[เขียนเรื่องที่เห็นจริงในคลิปของคุณที่นี่]") is
/// a placeholder, never a caption: no composer puts it in a caption box.
///
/// Returns the Thai message; show it through `localizeCaptionMessage`, which
/// has it in every interface language.
String captionFallbackNotice(RealClipCaptionResult caption) {
  final message = caption.fallbackReason == 'INSUFFICIENT_EVIDENCE'
      ? 'AI ยังจับเนื้อหาคลิปได้ไม่พอ ลองใช้คลิปที่มีเสียงพูดหรือภาพชัดเจนขึ้น ข้อความเดิมยังอยู่'
      : 'AI วิเคราะห์คลิปไม่สำเร็จ ข้อความเดิมยังอยู่ ลองใหม่ได้ภายหลัง';
  return '$message${caption.quota.charged ? '' : ' ไม่ใช้เครดิต AI'}';
}
