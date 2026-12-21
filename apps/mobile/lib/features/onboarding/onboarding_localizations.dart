import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../shared/postdee_line_breaks.dart';

bool onboardingUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String onboardingText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// Only app-owned intro copy. Native language names and unknown data stay raw.
String localizeOnboardingMessage(BuildContext context, String message) {
  if (onboardingUsesThai(context)) return message;
  final english = _messages[message];
  return english == null ? message :
      translatePostDeeEnglish(postDeeLanguageCode(context), english);
}

/// The first step's description on the website, which names the same five
/// channels as the website's sign-in (Threads included).
const onboardingWebChannelsDescription =
    'เชื่อม TikTok, YouTube Shorts, Instagram Reels, Facebook Reels บนเพจ และ Threads ไม่ต้องสลับหลายแอป';

String onboardingStepLabel(BuildContext context, int current, int total) =>
    onboardingText(
        context, 'ขั้นตอนที่ $current จาก $total', 'Step $current of $total');

const _messages = <String, String>{
  'เชื่อมช่องทางครั้งเดียว': 'Connect your channels once',
  'เชื่อม TikTok, YouTube Shorts, Instagram Reels และ Facebook Reels บนเพจ ไม่ต้องสลับหลายแอป':
      'Connect TikTok, YouTube Shorts, Instagram Reels, and Facebook Page Reels without switching between apps.',
  onboardingWebChannelsDescription:
      'Connect TikTok, YouTube Shorts, Instagram Reels, Facebook Page Reels, and Threads without switching between apps.',
  'คลิปเดียว โพสต์ได้ทุกที่': 'One video. Every channel.',
  'เลือกวิดีโอหนึ่งคลิป แล้วส่งขึ้นทุกช่องทางพร้อมกัน มี AI ช่วยเขียนแคปชั่นให้':
      'Choose one video and send it to all your channels, with AI to help write captions.',
  'วางแผนโพสต์ในที่เดียว': 'Plan posts in one place',
  'วางแผนโพสต์ในปฏิทิน และตรวจสอบสถานะการส่งแต่ละช่องทางในที่เดียว':
      'Plan posts in your calendar and check delivery status for each channel in one place.',
  'ข้าม': 'Skip',
  'ย้อนกลับ': 'Back',
  'ถัดไป': 'Next',
  'เริ่มใช้งาน': 'Get started',
  'ภาษา': 'Language',
  'เปลี่ยนภาษา': 'Change language',
};

class OnboardingText extends StatelessWidget {
  const OnboardingText(this.message,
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
  Widget build(BuildContext context) => PostDeeBalancedWrap(child: Text(
        localizeOnboardingMessage(context, message),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        softWrap: softWrap,
      ));
}
