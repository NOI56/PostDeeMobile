import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/postdee_line_breaks.dart';
import 'caption_credit_shortage.dart';
import 'clip_file_gone_message.dart';

bool captionUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String captionText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// Only app-owned labels and messages belong here. Captions, templates, SEO,
/// instructions, examples and unknown provider messages must stay raw.
String localizeCaptionMessage(BuildContext context, String message) {
  final localized = _localizeCaptionMessage(context, message);
  return localized == message
      ? message
      : translatePostDeeEnglish(postDeeLanguageCode(context), localized);
}

String _localizeCaptionMessage(BuildContext context, String message) {
  final apiMessage =
      localizeApiErrorMessage(message, postDeeLanguageCode(context));
  if (apiMessage != message) return apiMessage;
  if (captionUsesThai(context)) return message;
  final known = _englishMessages[message];
  if (known != null) return known;

  final characters = _whole(RegExp(r'^(\d+) ตัวอักษร$'), message);
  if (characters != null) {
    return '${characters[1]} ${characters[1] == '1' ? 'character' : 'characters'}';
  }
  final youtubeCount =
      _whole(RegExp(r'^ใช้ไป (\d+) / 5,000 · ชื่อคลิปตั้งในช่องทาง$'), message);
  if (youtubeCount != null) {
    return '${youtubeCount[1]} / 5,000 used · Set the video title in Channels';
  }
  final field =
      _whole(RegExp(r'^แคปชั่น (TikTok|YouTube|Instagram|Facebook|Threads)$'),
          message);
  if (field != null) return '${field[1]} caption';
  final required = _whole(_captionRequired, message);
  if (required != null) {
    // A reminder kind's Thai name becomes its name in the member's language.
    final channel =
        channelLabelInLanguage(required[1]!, postDeeLanguageCode(context));
    final article = RegExp(r'^[AEIOU]').hasMatch(channel) ? 'an' : 'a';
    return 'Add $article $channel caption before posting.';
  }
  final examples = _whole(RegExp(r'^ตัวอย่างที่จำไว้ (\d+)/3$'), message);
  if (examples != null) return 'Writing style examples ${examples[1]}/3';
  final learned =
      _whole(RegExp(r'^จำสไตล์จากข้อความที่คุณแก้แล้ว \(([1-3])/3\)$'), message);
  if (learned != null) {
    return 'Remembered your writing style (${learned[1]}/3)';
  }
  // Keep historical amounts readable, even though current prices are 1 or 2.
  final cost = _whole(RegExp(r'^สร้างแคปชั่น · ([1-8]) เครดิต$'), message);
  if (cost != null) {
    return 'Generate captions · ${cost[1]} ${cost[1] == '1' ? 'credit' : 'credits'}';
  }
  final smartShortage = captionSmartShortageEnglish(message);
  if (smartShortage != null) return smartShortage;
  // A Cancel while the AI writes keeps the credits of that generation's mode.
  final cancelPrice =
      _whole(RegExp(r'^ยกเลิกตอนนี้จะเสีย ([1-8]) เครดิต$'), message);
  if (cancelPrice != null) {
    return 'Cancelling now uses ${_credits(cancelPrice[1]!)}';
  }
  final cancelConfirm =
      _whole(RegExp(r'^ยกเลิก เสีย ([1-8]) เครดิต$'), message);
  if (cancelConfirm != null) {
    return 'Cancel and use ${_credits(cancelConfirm[1]!)}';
  }
  final cancelCharged = _whole(
      RegExp(r'^ยกเลิกแล้ว ข้อความเดิมยังอยู่ ใช้ไป ([1-8]) เครดิต$'), message);
  if (cancelCharged != null) {
    return 'Cancelled. Your text is unchanged. ${_credits(cancelCharged[1]!)} used.';
  }

  for (final entry in _captionLimits.entries) {
    final count = _whole(
        RegExp(
            '^${entry.key}: ((?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)) / ${entry.value.$1} ${entry.value.$2}\$'),
        message);
    if (count != null) {
      return '${entry.key}: ${count[1]} / ${entry.value.$1} ${entry.value.$3}';
    }
  }
  final preview = _whole(
      RegExp(r'^(ตรวจแคปชั่นที่เขียนโดยไม่ได้ดูคลิป|แคปชั่นจาก AI) ([0-5]) ช่องทาง$'),
      message);
  if (preview != null) {
    final count = preview[2];
    final channels = '$count ${count == '1' ? 'channel' : 'channels'}';
    return preview[1] == 'แคปชั่นจาก AI'
        ? 'AI captions for $channels'
        : 'Check the captions written without the video ($channels)';
  }
  final apply = _whole(RegExp(r'^ใช้(ทั้ง 4| ([0-5])) แคปชั่น$'), message);
  if (apply != null) {
    final count = apply[2];
    return count == null
        ? 'Use all 4 captions'
        : 'Use $count ${count == '1' ? 'caption' : 'captions'}';
  }

  const noCharge = ' ไม่ใช้เครดิต AI';
  final uncharged = message.endsWith(noCharge);
  final fallbackBase = uncharged
      ? message.substring(0, message.length - noCharge.length)
      : message;
  final fallback = _fallbackMessages[fallbackBase];
  final review = _whole(
      RegExp(
          r'^AI วิเคราะห์คลิปไม่สำเร็จ กรุณาตรวจข้อความ ([0-5]) ช่องทางก่อนใช้$'),
      fallbackBase);
  if (fallback != null || review != null) {
    final text = fallback ??
        'AI could not analyze the video. Review the text for ${review![1]} ${review[1] == '1' ? 'channel' : 'channels'} before use.';
    return '${translatePostDeeEnglish(postDeeLanguageCode(context), text)}${uncharged ? translatePostDeeEnglish(postDeeLanguageCode(context), ' No AI credits used.') : ''}';
  }
  return message;
}

String _credits(String count) => '$count ${count == '1' ? 'credit' : 'credits'}';

/// "เพิ่มแคปชั่น {channel} ก่อนโพสต์" for a channel name of
/// [thaiChannelLabel]: a platform name or a reminder kind's Thai name.
final _captionRequired = RegExp(
    '^เพิ่มแคปชั่น (${thaiChannelLabels.map(RegExp.escape).join('|')}) ก่อนโพสต์\$');

RegExpMatch? _whole(RegExp pattern, String message) {
  final match = pattern.firstMatch(message);
  return match != null && match.start == 0 && match.end == message.length
      ? match
      : null;
}

const _captionLimits = <String, (String, String, String)>{
  'TikTok': ('2,200', 'ตัวอักษร', 'characters'),
  'Instagram': ('2,200', 'ตัวอักษร', 'characters'),
  'Facebook': ('63,206', 'ตัวอักษร', 'characters'),
  'YouTube': ('5,000', 'ไบต์', 'bytes'),
  'Threads': ('500', 'ตัวอักษร', 'characters'),
};

const _fallbackMessages = <String, String>{
  'AI ยังจับเนื้อหาคลิปได้ไม่พอ ลองใช้คลิปที่มีเสียงพูดหรือภาพชัดเจนขึ้น ข้อความเดิมยังอยู่':
      'AI could not identify enough content. Try a video with clearer speech or visuals. Your original text is unchanged.',
  'AI วิเคราะห์คลิปไม่สำเร็จ ข้อความเดิมยังอยู่ ลองใหม่ได้ภายหลัง':
      'AI could not analyze the video. Your original text is unchanged. Please try again later.',
  'AI ดูคลิปไม่สำเร็จ กรุณาตรวจแคปชั่นที่เขียนโดยไม่ได้ดูคลิปก่อนใช้':
      'AI could not watch the video. Check the caption written without it before use.',
  'AI ดูคลิปไม่สำเร็จ แคปชั่นนี้เขียนโดยไม่ได้ดูคลิป อาจไม่ตรงกับคลิป ตรวจและแก้ก่อนใช้':
      'AI could not watch the video. This caption was written without it and may not match. Check and edit it before use.',
};

const _englishMessages = <String, String>{
  'แคปชั่นหลัก': 'Main caption',
  'ตั้งค่า AI แคปชั่น': 'AI caption settings',
  'ตั้งค่าแคปชั่นเพิ่มเติมได้ที่นี่': 'Set up more caption options here',
  'เลือกภาษา สไตล์การเขียน และบอก AI ว่าอยากได้แคปชั่นแบบไหน':
      'Choose the language and writing style, and tell AI what kind of caption you want.',
  'ปิด': 'Close',
  'คิดเครดิตต่อครั้ง ไม่ว่ากี่ช่องทาง':
      'Credits are counted per use, however many channels you pick.',
  'มาตรฐาน · 1 เครดิต/ครั้ง': 'Standard · 1 credit per use',
  'ฉลาดพิเศษ · 2 เครดิต/ครั้ง': 'Smart · 2 credits per use',
  'ยังโหลดข้อมูลเครดิต AI ไม่ครบ กรุณาโหลดอีกครั้งแล้วลองใหม่':
      "Your AI credit information hasn't loaded yet. Reload it, then try again.",
  'การตั้งค่า AI เปลี่ยนแล้ว กรุณากดให้ AI เขียนแคปชั่นอีกครั้ง':
      'AI settings changed. Please generate captions again.',
  'เปิดตัวช่วย AI': 'Open AI caption helper',
  'ใช้แคปชั่นแยกตามช่องทาง': 'Use separate captions by channel',
  'ตอนนี้ใช้แคปชั่นเดียวกันทุกช่องทาง':
      'One shared caption is currently used for all channels.',
  'ใช้เครดิตเมื่อสร้างผลลัพธ์แล้ว เปิดดูหรือเลือกใช้ไม่หักเพิ่ม':
      'Credits are used when results are generated. Viewing or applying them does not use more credits.',
  'ดูผล AI ที่สร้างไว้ · ไม่ใช้เครดิตเพิ่ม':
      'View saved AI results · No extra credits',
  'เลือกภาษาแคปชั่น': 'Choose caption language',
  'ค้นหาภาษา': 'Search languages',
  'ล้างการค้นหา': 'Clear search',
  'ไม่พบภาษานี้ ลองพิมพ์ชื่ออื่น': 'No languages found. Try another name.',
  'ภาษาแคปชั่น': 'Caption language',
  'อัตโนมัติ (ตามคลิป)': 'Auto (match clip)',
  'เลือกภาษาที่ให้ AI เขียนได้ แม้เสียงในคลิปเป็นอีกภาษา':
      'Choose the language AI writes in, even when the clip uses another language.',
  'เลือกแคปชั่นที่ชอบ': 'Choose a caption',
  'เลือกได้โดยไม่ใช้เครดิตเพิ่ม ข้อความเดิมจะอยู่จนกดใช้':
      'Choose without spending more credits. Your original text stays until you tap Use.',
  'ใช้แคปชั่นนี้': 'Use this caption',
  'เตรียมคลิปสำหรับ AI ไม่สำเร็จ ลองเลือกคลิปที่สั้นลงแล้วลองใหม่':
      'Could not prepare the video for AI. Choose a shorter video and try again.',
  'AI ใช้เวลานานเกินไป ข้อความเดิมยังอยู่ ลองใหม่อีกครั้ง':
      'AI took too long. Your original text is unchanged. Please try again.',
  'ตั้งค่าขั้นสูง': 'Advanced settings',
  'เขียนเอง หรือเลือกช่องทางที่ต้องการให้ AI เขียน':
      'Write your own captions, or choose channels for AI to write for',
  'เขียนแคปชั่นแยกแต่ละช่องทาง': 'Write separate captions for each channel',
  'กลับไปใช้ข้อความเดิม': 'Restore text from before AI',
  'แคปชั่น': 'Caption',
  'ดูคลิป': 'Watch video',
  'เล่าเรื่องคลิปหรือสิ่งที่อยากบอกลูกค้า...':
      'Tell the story of your video or what you want customers to know...',
  'เพิ่มแคปชั่นก่อนไปต่อ': 'Add a caption before continuing.',
  'เพิ่มแคปชั่นก่อนโพสต์': 'Add a caption before posting.',
  'เพิ่มแคปชั่นหรือชื่อคลิป YouTube ก่อนโพสต์':
      'Add a caption or YouTube video title before posting.',
  'แคปชั่น TikTok ต้องไม่เกิน 2,200 ตัวอักษร':
      'The TikTok caption must be no longer than 2,200 characters.',
  'แคปชั่น Instagram ต้องไม่เกิน 2,200 ตัวอักษร':
      'The Instagram caption must be no longer than 2,200 characters.',
  'แคปชั่น Facebook ต้องไม่เกิน 63,206 ตัวอักษร':
      'The Facebook caption must be no longer than 63,206 characters.',
  'แคปชั่น Threads ต้องไม่เกิน 500 ตัวอักษร':
      'The Threads caption must be no longer than 500 characters.',
  'คำอธิบาย YouTube ต้องไม่เกิน 5,000 ไบต์ กรุณาย่อแคปชั่นก่อนโพสต์':
      'The YouTube description must be no longer than 5,000 bytes. Shorten the caption before posting.',
  'YouTube นับตัวอักษรไทยและอีโมจิมากกว่า 1 ต่อตัว จึงเต็มเร็วกว่าจำนวนตัวอักษรที่เห็น':
      'YouTube counts emoji and non-English letters as more than one each, so the limit fills faster than the letters you see.',
  'กรุณาตรวจว่าแคปชั่นตรงกับคลิปที่เลือกก่อนใช้':
      'Check that the caption matches your selected video before using it.',
  'ตรวจแล้ว': 'Reviewed',
  'คำค้นที่ AI แนะนำ': 'AI-suggested keywords',
  'คำอธิบาย YouTube': 'YouTube description',
  'เขียนแคปชั่นสำหรับช่องทางนี้...': 'Write a caption for this channel...',
  'กลับไปเขียนเอง': 'Back to writing',
  'ตรวจแคปชั่นที่เขียนโดยไม่ได้ดูคลิป ทั้ง 4 ช่องทาง':
      'Check the captions written without the video (all 4 channels)',
  'แคปชั่นจาก AI ทั้ง 4 ช่องทาง': 'AI captions for all 4 channels',
  'เลือกใช้แล้วแก้ต่อได้ ข้อความเดิมจะยังอยู่จนกดใช้':
      'You can still edit after you tap Use. Your original text stays until then.',
  'เครดิต AI คงเหลือ': 'AI credits remaining',
  'AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป':
      'AI captions are available on Starter and above',
  'สไตล์การเขียน': 'Writing style',
  'สไตล์': 'Style',
  'น้ำเสียง': 'Tone',
  'ความยาว': 'Length',
  'อัตโนมัติ': 'Auto',
  'เป็นกันเอง': 'Friendly',
  'สนุก/ตลก': 'Fun / playful',
  'รีวิวตรง ๆ': 'Direct review',
  'ขายแบบนุ่มนวล': 'Soft sell',
  'ให้ AI เลือกตามคลิป': 'Let AI match the clip',
  'ให้ AI เลือก': 'AI picks',
  'สั้น · 1–2 ประโยค': 'Short · 1–2 sentences',
  'ยาวขึ้น · 3–4 ประโยค': 'Longer · 3–4 sentences',
  'สั้น': 'Short',
  'ยาวขึ้น': 'Longer',
  'ตามคลิป': 'Match clip',
  'แบบนี้:': 'Sounds like:',
  'AI ดูคลิปแล้วเลือกน้ำเสียงที่เข้ากันให้เอง':
      'AI watches the clip and picks a tone that fits',
  '“วันนี้มาเล่าให้ฟัง ตัวนี้หยิบใช้บ่อยสุดเลย”':
      '“Let me tell you about this one, it’s the one I use most.”',
  '“เปิดกล่องมาแล้วยิ้มไม่หุบเลยจ้า”':
      '“Opened the box and couldn’t stop smiling.”',
  '“ข้อดีคือพกง่าย ข้อเสียคือสายสั้นไปนิด”':
      '“Good: easy to carry. Not so good: the strap is a bit short.”',
  '“ใครกำลังมองหาอยู่ ลองเก็บตัวนี้ไว้เป็นตัวเลือกนะ”':
      '“If you’re looking for one, keep this in mind as an option.”',
  'บอก AI เพิ่มเติม (ถ้ามี)': 'Additional instructions (optional)',
  'เช่น ขอข้อความสั้น / เน้นลูกค้าใหม่':
      'e.g. Keep it short / Focus on new customers',
  'เช่น ขอขายจริงใจ / อยากได้แนวตลก / เน้นลูกค้าแม่และเด็ก':
      'e.g. Use an honest sales tone / Make it playful / Focus on parents and children',
  'เช่น ชื่อสินค้า ราคา จุดเด่น หรือเรื่องที่อยากให้พูดถึง':
      'e.g. Product name, price, highlights, or topics to mention',
  'จำสไตล์จากข้อความที่ฉันแก้': 'Remember my writing edits',
  'จำเมื่อแก้แคปชั่น AI แล้วกดถัดไป เก็บในเครื่องนี้เฉพาะบัญชีของคุณ '
          'และส่งเป็นตัวอย่างให้ผู้ให้บริการ AI ภายนอกทุกครั้งที่สร้างแคปชั่น':
      'Remembered when you edit an AI caption and tap Next. Saved on this '
          'device for your account only, and sent as examples to an external '
          'AI provider each time you generate a caption.',
  'ลบข้อความตัวอย่างที่จำไว้': 'Clear remembered examples',
  'ลบตัวอย่างนี้': 'Delete this example',
  'แก้แคปชั่นที่ AI เขียนแล้วกดถัดไป ตัวอย่างจะขึ้นที่นี่':
      'Edit an AI caption and tap Next. Your examples will appear here.',
  'การจำปิดอยู่ ตัวอย่างเหล่านี้จะไม่ถูกส่งให้ AI':
      'Remembering is off. These examples are not sent to the AI.',
  'เลิกทำ': 'Undo',
  'เพิ่มตัวอย่างของฉัน': 'Add my own example',
  'วางแคปชั่นเก่าที่คุณเขียนเอง': 'Paste a caption you wrote yourself',
  'ระบบจะตัดแฮชแท็ก ลิงก์ อีเมล และเบอร์โทรออกก่อนเก็บ':
      'Hashtags, links, emails and phone numbers are removed before saving.',
  'ไว้ทีหลัง': 'Not now',
  'เพิ่มตัวอย่าง': 'Add example',
  'เก็บได้สูงสุด 3 ตัวอย่าง ลบตัวอย่างเดิมก่อนเพิ่มใหม่':
      'You can keep up to 3 examples. Delete one to add another.',
  'ไม่มีข้อความที่ใช้เป็นตัวอย่างได้ หลังตัดแฮชแท็ก ลิงก์ อีเมล และเบอร์โทรออก':
      'Nothing is left to use as an example after removing hashtags, links, emails and phone numbers.',
  'มีตัวอย่างนี้อยู่แล้ว': 'This example is already saved.',
  'จำเมื่อแก้แคปชั่น AI แล้วกดถัดไป เก็บกับบัญชีของคุณเพื่อใช้ได้ทุกเครื่อง '
          'และส่งเป็นตัวอย่างให้ผู้ให้บริการ AI ภายนอกทุกครั้งที่สร้างแคปชั่น':
      'Remembered when you edit an AI caption and tap Next. Kept with your '
          'account so every phone can use it, and sent as examples to an '
          'external AI provider each time you generate a caption.',
  'ปักหมุดครบ 3 อันแล้ว ระบบจะไม่จำข้อความใหม่จนกว่าจะเลิกปักหมุด':
      'All 3 examples are pinned. New edits are not remembered until you unpin one.',
  'การจำปิดอยู่ เพิ่มตัวอย่างของคุณเองได้ด้านล่าง':
      'Remembering is off. You can still add your own example below.',
  'เลิกปักหมุด': 'Unpin',
  'โหลดสไตล์การเขียนไม่สำเร็จ ตรวจอินเทอร์เน็ตแล้วลองใหม่':
      'Could not load your writing style. Check your connection and try again.',
  'บันทึกไม่ได้ เก็บสไตล์ครบ 30 ชุดแล้ว (นับแยกตามบัญชีและภาษา)':
      "Couldn't save. You already have 30 saved styles (one per account and language).",
  'ปักหมุดตัวอย่างนี้': 'Pin this example',
  'ตัวอย่างที่ปักหมุดจะไม่ถูกแทนที่เมื่อระบบจำข้อความใหม่':
      'Pinned examples are never replaced by new edits.',
  'กำลังบันทึก...': 'Saving...',
  'บันทึกสไตล์': 'Save style',
  'กำลังบันทึกสไตล์...': 'Saving style...',
  'ยกเลิก': 'Cancel',
  'จำสไตล์การเขียนไม่สำเร็จ กรุณาลองใหม่ภายหลัง':
      'Could not remember your writing style. Please try again later.',
  'บันทึกสไตล์ไม่สำเร็จ กรุณาลองใหม่':
      'Could not save your style. Please try again.',
  'ให้ AI ช่วยเขียน': 'Let AI write',
  'เลือกช่องทางที่ต้องการ': 'Choose channels',
  'AI แคปชั่นจากคลิปจริง': 'AI captions from your video',
  'ให้ AI ช่วยเขียนแคปชั่น': 'Let AI write the caption',
  'กดเปิดเมื่อต้องการให้ AI ช่วย': 'Expand when you want AI help',
  'กดพับเพื่อซ่อนตัวเลือก AI': 'Collapse AI options',
  'มีข้อความแจ้งเตือน · กดเปิดเพื่อดู': 'Open to view the message',
  'มีผล AI ที่สร้างไว้ · กดเปิดดู': 'Open to view your saved AI result',
  'เลือกคลิปก่อน แล้ว AI จะดูและฟังคลิปเพื่อเขียนประโยคเปิด คำค้น และแฮชแท็ก':
      'Choose a video first. AI will watch and listen to it to write an opening line, search keywords and hashtags.',
  'กำลังโหลดเครดิต AI...': 'Loading AI credits...',
  'โหลดเครดิต AI ไม่สำเร็จ': 'Could not load AI credits.',
  'โหลดเครดิต AI อีกครั้ง': 'Reload AI credits',
  'กำลังเตรียมแคปชั่น...': 'Preparing captions...',
  'เลือกช่องทางให้ AI เขียน': 'Choose channels for AI',
  'เลือกทั้งหมด': 'Select all',
  'ล้างทั้งหมด': 'Clear all',
  'เครดิต AI หมดแล้ว': 'No AI credits remaining',
  'รอสักครู่': 'Please wait',
  'แคปชั่นพร้อมแล้ว ตรวจข้อความก่อนใช้':
      'Caption ready. Review the text before using it.',
  'ปรับสไตล์และสิ่งที่บอก AI': 'Customize style and instructions',
  'เลือกช่องทางให้ AI เขียนก่อน':
      'First choose which channels AI should write for.',
  'รอเตรียมคลิปให้เสร็จก่อน แล้วค่อยให้ AI เขียนแคปชั่น':
      'Wait for the clip to finish preparing, then ask AI for a caption.',
  'เลือกคลิปก่อน แล้ว AI จะเขียนแคปชั่นจากภาพและเสียงในคลิป':
      'Choose a video first. AI will write a caption from what it sees and hears.',
  'ตรวจสอบสิทธิ์แพ็กเกจไม่สำเร็จ กรุณาลองใหม่':
      'Could not check your plan access. Please try again.',
  'AI แคปชั่นใช้ได้ตั้งแต่แพ็กเกจ Starter ขึ้นไป':
      'AI captions are available on the Starter plan and above.',
  'คุณแก้ข้อความระหว่างที่ AI ทำงาน จึงเก็บข้อความที่คุณเขียนไว้':
      'You edited the text while AI was working. Your writing has been kept.',
  'ข้อมูลชุดคลิปเปลี่ยนแล้ว ข้อความเดิมยังอยู่ กรุณาปิดแล้วเปิดชุดคลิปนี้อีกครั้ง':
      'This clip set changed. Your text is kept. Reopen the clip set.',
  'ระบบ AI ยังส่งแคปชั่นไม่ครบช่องทางที่เลือก กรุณาลองใหม่ภายหลัง':
      'AI did not return captions for all selected channels. Please try again later.',
  'เครดิต AI เดือนนี้หมดแล้ว อัปเกรดแพ็กเกจ หรือรอรอบเดือนถัดไป':
      "This month's AI credits are used up. Upgrade your plan or wait for the next monthly reset.",
  captionBusinessMonthlyCreditsUsedUpMessage:
      captionBusinessMonthlyCreditsUsedUpEnglishMessage,
  'กรุณาอัปเดตแอปหรือตรวจสอบช่องทางที่เลือก แล้วลองสร้างแคปชั่นใหม่':
      'Update the app or check your selected channels, then try generating captions again.',
  'อัปโหลดคลิปให้ AI ไม่สำเร็จ ลองเลือกคลิป MP4 ที่ไฟล์เล็กลง':
      'Could not upload the video for AI. Try a smaller MP4 video.',
  'AI เขียนแคปชั่นไม่สำเร็จ กรุณาลองใหม่อีกครั้ง':
      'AI could not write a caption. Please try again.',
  'เกิดข้อผิดพลาดระหว่างที่ AI เขียนแคปชั่น':
      'An error occurred while AI was writing a caption.',
  'เลือกคลิปจากเครื่องก่อนให้ AI เขียนแคปชั่น':
      'Choose a video from your phone before asking AI to write a caption.',
  'ไม่พบไฟล์วิดีโอในเครื่อง': 'The video file was not found on this device.',
  uploaderClipFileGoneMessage:
      'The clip file is no longer on this device. Choose the same clip again; your text is kept.',
  'ไฟล์คลิปนี้ใช้ไม่ได้ ลองเลือกคลิปอื่น':
      "This video file can't be used. Choose another video.",
  'คลิปยาวเกินไปสำหรับ AI แคปชั่น ลองตัดให้สั้นลงแล้วลองใหม่':
      'This video is too long for AI captions. Try a shorter video.',
  'กำลังลองอัปโหลดอีกครั้ง...': 'Retrying the upload...',
  'เชื่อมต่อ PostDee ไม่ได้': 'Could not connect to PostDee.',
  'เชื่อมต่อ PostDee ไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่':
      'Cannot connect to PostDee. Check your internet connection and try again.',
  'ดูแพ็กเกจเพื่อใช้ AI': 'See plans to use AI',
  'ดูแพ็กเกจ': 'See plans',
  // AI caption modes (Standard / Smart) and time limits.
  'โหมด AI': 'AI mode',
  'มาตรฐาน · 1 เครดิต/ช่องทาง': 'Standard · 1 credit/channel',
  'ฉลาดพิเศษ · 2 เครดิต/ช่องทาง': 'Smart · 2 credits/channel',
  'ภาษาลื่นขึ้น พลาดน้อยลง AI ดูทั้งคลิป ใช้เวลานานขึ้น (ส่วนใหญ่ไม่เกิน 1 นาที)':
      'More natural wording, fewer mistakes. AI watches the whole clip; takes longer (usually up to 1 minute).',
  'AI ฟังเสียงและดูภาพจากคลิป ส่วนใหญ่ได้ผลภายใน 30 วินาที':
      'AI listens to your clip and looks at its frames, usually with a result within 30 seconds.',
  'เลือกไว้ก่อนได้ ใช้ได้เมื่อสมัครแพ็กเกจ':
      'You can choose now. It applies once you subscribe to a plan.',
  'AI ยังไม่ว่างตอนนี้ ครั้งนี้ไม่เสียเครดิต ข้อความเดิมยังอยู่ กรุณาลองใหม่':
      'AI is busy right now. No credits were used this time. Your text is unchanged. Please try again.',
  'มือถือใช้เวลาเตรียมคลิปนานกว่าปกติ ครั้งนี้ไม่เสียเครดิต ลองใหม่อีกครั้ง หรือใช้โหมดมาตรฐาน':
      'Your phone took longer than usual to prepare the clip. No credits were used this time. Try again or use Standard mode.',
  'มือถือใช้เวลาเตรียมคลิปนานกว่าปกติ ครั้งนี้ไม่เสียเครดิต กรุณาลองใหม่':
      'Your phone took longer than usual to prepare the clip. No credits were used this time. Please try again.',
  'ยกเลิกแล้ว ข้อความเดิมยังอยู่ ไม่เสียเครดิต':
      'Cancelled. Your text is unchanged — no credits used.',
  'ยกเลิกแล้ว ข้อความเดิมยังอยู่': 'Cancelled. Your text is unchanged.',
  'AI ยังเขียนแคปชั่นไม่เสร็จ ถ้ายกเลิก คุณจะไม่ได้แคปชั่นนี้ และไม่ได้เครดิตคืน':
      "The AI hasn't finished your caption. If you cancel, you won't get this caption and the credits are not returned.",
  'รอ AI ต่อ': 'Keep waiting',
  'กำลังยกเลิก...': 'Cancelling...',
  'เตรียมวิดีโอสำหรับโหมดฉลาดพิเศษไม่สำเร็จ ลองใหม่ หรือใช้โหมดมาตรฐาน (1 เครดิต) แทน':
      "Couldn't prepare your video for Smart mode. Try again, or use Standard (1 credit) instead.",
  'AI ฉลาดพิเศษไม่ว่างตอนนี้ จึงใช้ AI สำรองเขียนแคปชั่นนี้แทน':
      'Smart AI was busy, so the backup AI wrote this caption.',
  'ใช้โหมดมาตรฐานแทน': 'Use Standard instead',
  'โหมดฉลาดพิเศษยังใช้ไม่ได้ตอนนี้ ครั้งนี้ไม่เสียเครดิต ลองใช้โหมดมาตรฐานแทน':
      'Smart mode is not available right now. No credits were used this time. Use Standard instead.',
  'กำลังเตรียมคลิปให้ AI ดู': 'Preparing your clip for the AI to watch',
  'กำลังเตรียมคลิปให้ AI': 'Preparing your clip for the AI',
  'กำลังส่งคลิปให้ AI': 'Sending your clip to the AI',
  'AI กำลังเขียนแคปชั่น': 'AI is writing your caption',
  'ตอนนี้มีคนใช้ AI เยอะ อาจรอนานกว่าปกติเล็กน้อย':
      'Many people are using AI right now, so this may take a little longer.',
};

class CaptionText extends StatelessWidget {
  const CaptionText(this.message,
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
      PostDeeBalancedWrap(child: Text(localizeCaptionMessage(context, message),
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap));
}
