import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/models/caption_writing_style.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_kinds.dart';
import 'package:postdee_mobile/features/uploader/caption_credit_shortage.dart';
import 'package:postdee_mobile/features/uploader/caption_localizations.dart';

Future<BuildContext> _context(WidgetTester tester, String language) async {
  late BuildContext result;
  await tester.pumpWidget(MaterialApp(
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate
      ],
      home: Builder(builder: (context) {
        result = context;
        return const SizedBox();
      })));
  await tester.pumpAndSettle();
  return result;
}

// Tone value → (label, example) in English, Vietnamese and Filipino.
const _toneCopy = <String, (List<String>, List<String>)>{
  'auto': (
    [
      'Let AI match the clip',
      'Để AI chọn theo video',
      'Hayaang pumili ang AI ayon sa clip',
    ],
    [
      'AI watches the clip and picks a tone that fits',
      'AI xem video rồi tự chọn giọng văn phù hợp',
      'Pinapanood ng AI ang clip at pumipili ng tonong bagay',
    ],
  ),
  'friendly': (
    ['Friendly', 'Thân thiện', 'Palakaibigan'],
    [
      '“Let me tell you about this one, it’s the one I use most.”',
      '“Hôm nay kể bạn nghe, món này mình dùng nhiều nhất luôn.”',
      '“Kuwento ko lang, ito ang pinakamadalas kong gamitin.”',
    ],
  ),
  'playful': (
    ['Fun / playful', 'Vui vẻ / dí dỏm', 'Masaya / mapaglaro'],
    [
      '“Opened the box and couldn’t stop smiling.”',
      '“Mở hộp ra là cười không ngớt luôn.”',
      '“Binuksan ko ang kahon at hindi ako matigil sa pagngiti.”',
    ],
  ),
  'direct_review': (
    ['Direct review', 'Đánh giá thẳng thắn', 'Diretsong review'],
    [
      '“Good: easy to carry. Not so good: the strap is a bit short.”',
      '“Ưu điểm là dễ mang theo, nhược điểm là dây hơi ngắn.”',
      '“Maganda: madaling dalhin. Hindi maganda: medyo maikli ang strap.”',
    ],
  ),
  'soft_sell': (
    ['Soft sell', 'Bán hàng nhẹ nhàng', 'Banayad na pagbebenta'],
    [
      '“If you’re looking for one, keep this in mind as an option.”',
      '“Ai đang tìm thì cứ cân nhắc món này nhé.”',
      '“Kung naghahanap ka, isama mo ito sa pagpipilian.”',
    ],
  ),
};

void main() {
  testWidgets('English caption messages translate known UI copy',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(
        localizeCaptionMessage(context, 'ตั้งค่าขั้นสูง'), 'Advanced settings');
    expect(localizeCaptionMessage(context, 'แคปชั่น'), 'Caption');
    expect(localizeCaptionMessage(context, 'สไตล์การเขียน'), 'Writing style');
    expect(localizeCaptionMessage(context, 'ดูคลิป'), 'Watch video');
    expect(localizeCaptionMessage(context, 'เลือกแคปชั่นที่ชอบ'), 'Choose a caption');
    expect(localizeCaptionMessage(context,
        'เตรียมคลิปสำหรับ AI ไม่สำเร็จ ลองเลือกคลิปที่สั้นลงแล้วลองใหม่'),
        'Could not prepare the video for AI. Choose a shorter video and try again.');
    expect(localizeCaptionMessage(context,
        'AI ยังจับเนื้อหาคลิปได้ไม่พอ ลองใช้คลิปที่มีเสียงพูดหรือภาพชัดเจนขึ้น ข้อความเดิมยังอยู่ ไม่ใช้เครดิต AI'),
        'AI could not identify enough content. Try a video with clearer speech or visuals. Your original text is unchanged. No AI credits used.');
    expect(localizeCaptionMessage(context,
        'AI ใช้เวลานานเกินไป ข้อความเดิมยังอยู่ ลองใหม่อีกครั้ง'),
        'AI took too long. Your original text is unchanged. Please try again.');
  });

  testWidgets(
      'a missing caption names a reminder kind in the member\'s language '
      '(2026-12-18)', (tester) async {
    String message(SocialPlatform platform) =>
        'เพิ่มแคปชั่น ${thaiChannelLabel(platform)} ก่อนโพสต์';
    var context = await _context(tester, 'en');
    expect(localizeCaptionMessage(context, message(SocialPlatform.facebookGroup)),
        'Add a Facebook group caption before posting.');
    expect(
        localizeCaptionMessage(
            context, message(SocialPlatform.instagramPersonal)),
        'Add an Instagram personal account caption before posting.');
    expect(localizeCaptionMessage(context, message(SocialPlatform.tiktok)),
        'Add a TikTok caption before posting.');
    for (final language in ['vi', 'tl', 'ja', 'es', 'pt']) {
      context = await _context(tester, language);
      final localized =
          localizeCaptionMessage(context, message(SocialPlatform.facebookProfile));
      expect(localized, isNot(contains('โปรไฟล์')), reason: language);
      expect(localized, isNot(contains('Add a')), reason: language);
    }
    // Thai stays Thai.
    context = await _context(tester, 'th');
    expect(localizeCaptionMessage(context, message(SocialPlatform.facebookGroup)),
        'เพิ่มแคปชั่น กลุ่ม Facebook ก่อนโพสต์');
  });

  testWidgets('English dynamic counters retain the supplied numeric values',
      (tester) async {
    final context = await _context(tester, 'en');
    expect(localizeCaptionMessage(context, '7 ตัวอักษร'), '7 characters');
    expect(
        localizeCaptionMessage(
            context, 'ใช้ไป 10 / 5,000 · ชื่อคลิปตั้งในช่องทาง'),
        '10 / 5,000 used · Set the video title in Channels');
  });

  testWidgets('Thai and unknown provider text stay unchanged', (tester) async {
    final context = await _context(tester, 'th');
    expect(captionUsesThai(context), isTrue);
    expect(localizeCaptionMessage(context, 'ตั้งค่าขั้นสูง'), 'ตั้งค่าขั้นสูง');
    final english = await _context(tester, 'en');
    const raw = 'provider-code: ข้อความเดิม';
    expect(localizeCaptionMessage(english, raw), raw);
  });

  testWidgets(
      'style display labels leave serialized preferences and examples intact',
      (tester) async {
    final context = await _context(tester, 'en');
    const profile = CaptionWritingStyleProfile(
        style: CaptionWritingStyle(
            tone: CaptionWritingTone.playful,
            length: CaptionWritingLength.short,
            examples: ['ตั้งค่าขั้นสูง', 'สไตล์การเขียน']));
    final before = profile.toJson();
    expect(
        [
          profile.style.tone.label,
          profile.style.length.label
        ].map((label) => localizeCaptionMessage(context, label)).join(' · '),
        'Fun / playful · Short · 1–2 sentences');
    expect(profile.toJson(), before);
    expect(profile.style.tone.value, 'playful');
    expect(profile.style.examples, ['ตั้งค่าขั้นสูง', 'สไตล์การเขียน']);
    expect(localizeCaptionMessage(context, 'ตัวอย่างที่จำไว้ 2/3'),
        'Writing style examples 2/3');
  });

  testWidgets('clearer style choices are translated in every interface language',
      (tester) async {
    final copy = <String, List<String>>{
      for (final tone in CaptionWritingTone.values) ...{
        tone.label: _toneCopy[tone.value]!.$1,
        tone.example: _toneCopy[tone.value]!.$2,
      },
      'ให้ AI เลือก': ['AI picks', 'AI chọn', 'AI ang pipili'],
      'สั้น · 1–2 ประโยค': [
        'Short · 1–2 sentences',
        'Ngắn · 1–2 câu',
        'Maikli · 1–2 pangungusap',
      ],
      'ยาวขึ้น · 3–4 ประโยค': [
        'Longer · 3–4 sentences',
        'Dài hơn · 3–4 câu',
        'Mas mahaba · 3–4 pangungusap',
      ],
      'สั้น': ['Short', 'Ngắn', 'Maikli'],
      'ยาวขึ้น': ['Longer', 'Dài hơn', 'Mas mahaba'],
      'ตามคลิป': ['Match clip', 'Theo video', 'Ayon sa clip'],
      'แบบนี้:': ['Sounds like:', 'Kiểu như:', 'Ganito:'],
    };
    final languages = ['en', 'vi', 'tl'];
    for (var index = 0; index < languages.length; index++) {
      final context = await _context(tester, languages[index]);
      for (final entry in copy.entries) {
        expect(localizeCaptionMessage(context, entry.key), entry.value[index],
            reason: '${languages[index]}: ${entry.key}');
      }
    }
    final thai = await _context(tester, 'th');
    for (final message in copy.keys) {
      expect(localizeCaptionMessage(thai, message), message);
    }
    const templates = {
      'en': [
        'Tone: Friendly · Short',
        'For caption language: Match clip',
        'For Account 2 · caption language: ไทย',
      ],
      'vi': [
        'Giọng văn: Thân thiện · Ngắn',
        'Dùng cho ngôn ngữ chú thích: Theo video',
        'Dùng cho Account 2 · ngôn ngữ chú thích: ไทย',
      ],
      'tl': [
        'Tono: Palakaibigan · Maikli',
        'Para sa wika ng caption: Ayon sa clip',
        'Para sa Account 2 · wika ng caption: ไทย',
      ],
    };
    for (final entry in templates.entries) {
      final context = await _context(tester, entry.key);
      final tone = localizeCaptionMessage(context, 'เป็นกันเอง');
      final length = localizeCaptionMessage(context, 'สั้น');
      final clip = localizeCaptionMessage(context, 'ตามคลิป');
      expect(
          captionText(context, 'น้ำเสียง: $tone · $length',
              'Tone: $tone · $length'),
          entry.value[0]);
      expect(
          captionText(context, 'ใช้กับแคปชั่นภาษา: $clip',
              'For caption language: $clip'),
          entry.value[1]);
      expect(
          captionText(context, 'ใช้กับ บัญชี 2 · แคปชั่นภาษา: ไทย',
              'For Account 2 · caption language: ไทย'),
          entry.value[2]);
    }
  });

  testWidgets('style memory copy is translated in every interface language',
      (tester) async {
    const copy = <String, List<String>>{
      'จำเมื่อแก้แคปชั่น AI แล้วกดถัดไป เก็บในเครื่องนี้เฉพาะบัญชีของคุณ '
          'และส่งเป็นตัวอย่างให้ผู้ให้บริการ AI ภายนอกทุกครั้งที่สร้างแคปชั่น': [
        ('Remembered when you edit an AI caption and tap Next. Saved on this '
            'device for your account only, and sent as examples to an external '
            'AI provider each time you generate a caption.'),
        ('Ghi nhớ khi bạn sửa chú thích AI và nhấn Tiếp theo. Chỉ lưu trên '
            'thiết bị này cho tài khoản của bạn, và được gửi làm ví dụ đến nhà '
            'cung cấp AI bên ngoài mỗi lần bạn tạo chú thích.'),
        ('Tatandaan ng app ang mga edit mo sa AI caption kapag na-tap mo ang '
            'Susunod. Sa device lang na ito ise-save ang mga iyon para sa '
            'account mo, at ipinapadala bilang halimbawa sa isang external na '
            'AI provider tuwing gagawa ka ng caption.'),
      ],
      'จำสไตล์จากข้อความที่คุณแก้แล้ว (2/3)': [
        'Remembered your writing style (2/3)',
        'Đã ghi nhớ phong cách viết của bạn (2/3)',
        'Natandaan ang estilo ng pagsulat mo (2/3)',
      ],
      'เลิกทำ': ['Undo', 'Hoàn tác', 'I-undo'],
      'ลบตัวอย่างนี้': [
        'Delete this example',
        'Xóa ví dụ này',
        'Burahin ang halimbawang ito',
      ],
      'แก้แคปชั่นที่ AI เขียนแล้วกดถัดไป ตัวอย่างจะขึ้นที่นี่': [
        'Edit an AI caption and tap Next. Your examples will appear here.',
        'Sửa chú thích AI rồi nhấn Tiếp theo. Ví dụ của bạn sẽ hiện ở đây.',
        ('I-edit ang AI caption at i-tap ang Susunod. Lalabas dito ang mga '
            'halimbawa mo.'),
      ],
      'การจำปิดอยู่ ตัวอย่างเหล่านี้จะไม่ถูกส่งให้ AI': [
        'Remembering is off. These examples are not sent to the AI.',
        'Đang tắt ghi nhớ. Các ví dụ này sẽ không được gửi cho AI.',
        'Naka-off ang pagtanda. Hindi ipapadala sa AI ang mga halimbawang ito.',
      ],
      'เพิ่มตัวอย่างของฉัน': [
        'Add my own example',
        'Thêm ví dụ của tôi',
        'Magdagdag ng sarili kong halimbawa',
      ],
      'วางแคปชั่นเก่าที่คุณเขียนเอง': [
        'Paste a caption you wrote yourself',
        'Dán chú thích do chính bạn viết',
        'I-paste ang caption na ikaw mismo ang sumulat',
      ],
      'ระบบจะตัดแฮชแท็ก ลิงก์ อีเมล และเบอร์โทรออกก่อนเก็บ': [
        'Hashtags, links, emails and phone numbers are removed before saving.',
        'Hashtag, liên kết, email và số điện thoại sẽ được xóa trước khi lưu.',
        ('Aalisin ang mga hashtag, link, email at numero ng telepono bago '
            'i-save.'),
      ],
      'ไว้ทีหลัง': ['Not now', 'Để sau', 'Hindi ngayon'],
      'เพิ่มตัวอย่าง': ['Add example', 'Thêm ví dụ', 'Idagdag ang halimbawa'],
      'เก็บได้สูงสุด 3 ตัวอย่าง ลบตัวอย่างเดิมก่อนเพิ่มใหม่': [
        'You can keep up to 3 examples. Delete one to add another.',
        'Bạn có thể lưu tối đa 3 ví dụ. Hãy xóa một ví dụ để thêm ví dụ mới.',
        ('Hanggang 3 halimbawa lang ang maitatago. Magbura ng isa para '
            'makapagdagdag.'),
      ],
      'ไม่มีข้อความที่ใช้เป็นตัวอย่างได้ หลังตัดแฮชแท็ก ลิงก์ อีเมล และเบอร์โทรออก': [
        ('Nothing is left to use as an example after removing hashtags, links, '
            'emails and phone numbers.'),
        ('Không còn nội dung nào để làm ví dụ sau khi xóa hashtag, liên kết, '
            'email và số điện thoại.'),
        ('Walang natirang magagamit na halimbawa matapos alisin ang mga '
            'hashtag, link, email at numero ng telepono.'),
      ],
      'มีตัวอย่างนี้อยู่แล้ว': [
        'This example is already saved.',
        'Ví dụ này đã được lưu.',
        'Naka-save na ang halimbawang ito.',
      ],
      'จำเมื่อแก้แคปชั่น AI แล้วกดถัดไป เก็บกับบัญชีของคุณเพื่อใช้ได้ทุกเครื่อง '
          'และส่งเป็นตัวอย่างให้ผู้ให้บริการ AI ภายนอกทุกครั้งที่สร้างแคปชั่น': [
        ('Remembered when you edit an AI caption and tap Next. Kept with your '
            'account so every phone can use it, and sent as examples to an '
            'external AI provider each time you generate a caption.'),
        ('Ghi nhớ khi bạn sửa chú thích AI và nhấn Tiếp theo. Được lưu cùng tài '
            'khoản để dùng trên mọi điện thoại, và được gửi làm ví dụ đến nhà '
            'cung cấp AI bên ngoài mỗi lần bạn tạo chú thích.'),
        ('Tatandaan ng app ang mga edit mo sa AI caption kapag na-tap mo ang '
            'Susunod. Naka-save ito sa account mo para magamit sa anumang '
            'telepono, at ipinapadala bilang halimbawa sa isang external na AI '
            'provider tuwing gagawa ka ng caption.'),
      ],
      'ปักหมุดครบ 3 อันแล้ว ระบบจะไม่จำข้อความใหม่จนกว่าจะเลิกปักหมุด': [
        ('All 3 examples are pinned. New edits are not remembered until you '
            'unpin one.'),
        ('Đã ghim đủ 3 ví dụ. Chỉnh sửa mới sẽ không được ghi nhớ cho đến khi '
            'bạn bỏ ghim một ví dụ.'),
        ("Naka-pin ang lahat ng 3 halimbawa. Hindi tatandaan ang mga bagong edit "
            "hangga't hindi mo inaalis ang pin sa isa."),
      ],
      'การจำปิดอยู่ เพิ่มตัวอย่างของคุณเองได้ด้านล่าง': [
        'Remembering is off. You can still add your own example below.',
        'Đang tắt ghi nhớ. Bạn vẫn có thể thêm ví dụ của mình bên dưới.',
        ('Naka-off ang pagtanda. Puwede ka pa ring magdagdag ng sarili mong '
            'halimbawa sa ibaba.'),
      ],
      'เลิกปักหมุด': ['Unpin', 'Bỏ ghim', 'Alisin ang pin'],
      'โหลดสไตล์การเขียนไม่สำเร็จ ตรวจอินเทอร์เน็ตแล้วลองใหม่': [
        ('Could not load your writing style. Check your connection and try '
            'again.'),
        'Không tải được phong cách viết. Hãy kiểm tra kết nối rồi thử lại.',
        ('Hindi ma-load ang estilo ng pagsulat mo. Tingnan ang koneksyon mo at '
            'subukan muli.'),
      ],
      'บันทึกไม่ได้ เก็บสไตล์ครบ 30 ชุดแล้ว (นับแยกตามบัญชีและภาษา)': [
        "Couldn't save. You already have 30 saved styles (one per account and language).",
        'Chưa lưu được. Bạn đã có đủ 30 phong cách (mỗi tài khoản và ngôn ngữ một phong cách).',
        'Hindi na-save. May 30 naka-save na estilo ka na (isa bawat account at wika).',
      ],
      'ปักหมุดตัวอย่างนี้': [
        'Pin this example',
        'Ghim ví dụ này',
        'I-pin ang halimbawang ito',
      ],
      'ตัวอย่างที่ปักหมุดจะไม่ถูกแทนที่เมื่อระบบจำข้อความใหม่': [
        'Pinned examples are never replaced by new edits.',
        'Ví dụ đã ghim sẽ không bị thay thế bởi chỉnh sửa mới.',
        'Hindi papalitan ng mga bagong edit ang mga naka-pin na halimbawa.',
      ],
    };
    final languages = ['en', 'vi', 'tl'];
    for (var index = 0; index < languages.length; index++) {
      final context = await _context(tester, languages[index]);
      for (final entry in copy.entries) {
        expect(localizeCaptionMessage(context, entry.key), entry.value[index],
            reason: '${languages[index]}: ${entry.key}');
      }
    }
    final thai = await _context(tester, 'th');
    for (final message in copy.keys) {
      expect(localizeCaptionMessage(thai, message), message);
    }
    final english = await _context(tester, 'en');
    // Counts outside 1–3 are not app copy and stay as they are.
    for (final raw in [
      'จำสไตล์จากข้อความที่คุณแก้แล้ว (4/3)',
      'จำสไตล์จากข้อความที่คุณแก้แล้ว (2/3) เพิ่ม',
    ]) {
      expect(localizeCaptionMessage(english, raw), raw);
    }
  });

  testWidgets(
      'formatted platform limits keep exact counts, byte units and limits',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final entry in const {
      'TikTok: 2,201 / 2,200 ตัวอักษร': 'TikTok: 2,201 / 2,200 characters',
      'Instagram: 17 / 2,200 ตัวอักษร': 'Instagram: 17 / 2,200 characters',
      'Facebook: 63,207 / 63,206 ตัวอักษร':
          'Facebook: 63,207 / 63,206 characters',
      'YouTube: 5,001 / 5,000 ไบต์': 'YouTube: 5,001 / 5,000 bytes',
      '1 ตัวอักษร': '1 character',
    }.entries) {
      expect(localizeCaptionMessage(context, entry.key), entry.value);
    }
    for (final raw in [
      'YouTube: 10 / 2,200 ตัวอักษร',
      'TikTok: 2,,201 / 2,200 ตัวอักษร',
      'prefix Instagram: 1 / 2,200 ตัวอักษร',
      'YouTube: 5 / 5,000 ไบต์\n'
    ]) {
      expect(localizeCaptionMessage(context, raw), raw);
    }
  });

  testWidgets(
      'legacy credit costs retain valid amounts with per-generation advice',
      (tester) async {
    final context = await _context(tester, 'en');
    // Keep old 1–8 credit responses readable for existing saved results.
    for (final count in ['1', '2', '3', '4', '5', '6', '7', '8']) {
      final credits = '$count ${count == '1' ? 'credit' : 'credits'}';
      expect(localizeCaptionMessage(context, 'สร้างแคปชั่น · $count เครดิต'),
          'Generate captions · $credits');
    }
    expect(localizeCaptionMessage(context, 'สร้างแคปชั่น · 9 เครดิต'),
        'สร้างแคปชั่น · 9 เครดิต');
  });

  testWidgets(
      'credit shortages point to Standard mode or a plan, never a top-up',
      (tester) async {
    // Credit packs are no longer sold (2026-11-24).
    final smart = captionCreditShortageMessage(
        tier: captionTierSmart, availableCredits: 1, freeWelcome: false);
    expect(smart,
        'เครดิต AI ไม่พอ ต้องใช้ 2 เครดิต ใช้โหมดมาตรฐาน หรืออัปเกรดแพ็กเกจ');
    // Basic's welcome credits never refill, so Basic is not told to wait.
    expect(
        captionCreditShortageMessage(
            tier: captionTierSmart, availableCredits: 1, freeWelcome: true),
        smart);
    expect(
        captionCreditShortageMessage(
            tier: captionTierStandard, availableCredits: 0, freeWelcome: false),
        captionMonthlyCreditsUsedUpMessage);
    expect(
        captionCreditShortageMessage(
            tier: captionTierSmart, availableCredits: 0, freeWelcome: false),
        captionMonthlyCreditsUsedUpMessage);
    expect(
        captionCreditShortageMessage(
            tier: captionTierStandard, availableCredits: 0, freeWelcome: true),
        freeWelcomeUsedUpMessage);
    for (final message in [
      smart,
      captionMonthlyCreditsUsedUpMessage,
      freeWelcomeUsedUpMessage,
    ]) {
      expect(isCaptionCreditShortageMessage(message), isTrue);
      expect(message, isNot(contains('เติมเครดิต')));
    }
    expect(isCaptionCreditShortageMessage('เลือกช่องทางให้ AI เขียนก่อน'),
        isFalse);

    final english = await _context(tester, 'en');
    expect(localizeCaptionMessage(english, smart),
        'Not enough AI credits. 2 credits required. Use Standard mode or upgrade your plan.');
    expect(localizeCaptionMessage(english, captionMonthlyCreditsUsedUpMessage),
        "This month's AI credits are used up. Upgrade your plan or wait for the next monthly reset.");
    expect(localizeCaptionMessage(english, 'ดูแพ็กเกจ'), 'See plans');
    for (final language in ['vi', 'tl', 'ja']) {
      final context = await _context(tester, language);
      final shown = localizeCaptionMessage(context, smart);
      expect(shown, isNot(contains('Not enough')), reason: language);
      expect(shown, contains('2'), reason: language);
    }
  });

  // Release review 2026-12-10: Business is the top plan and credit packs
  // are not sold, so a Business shortage never says to upgrade and offers
  // no plans; other plans keep their advice.
  testWidgets('Business AI credit shortages say when credits come back',
      (tester) async {
    final usedUp = captionCreditShortageMessage(
        tier: captionTierStandard,
        availableCredits: 0,
        freeWelcome: false,
        business: true);
    expect(usedUp, captionBusinessMonthlyCreditsUsedUpMessage);
    expect(
        captionCreditShortageMessage(
            tier: captionTierSmart,
            availableCredits: 0,
            freeWelcome: false,
            business: true),
        captionBusinessMonthlyCreditsUsedUpMessage);
    final smart = captionCreditShortageMessage(
        tier: captionTierSmart,
        availableCredits: 1,
        freeWelcome: false,
        business: true);
    expect(smart, 'เครดิต AI ไม่พอ ต้องใช้ 2 เครดิต ใช้โหมดมาตรฐาน');
    for (final message in [usedUp, smart]) {
      expect(message, isNot(contains('อัปเกรด')));
      // No plans button beside it.
      expect(isCaptionCreditShortageMessage(message), isFalse);
    }
    // Other plans are unchanged.
    expect(
        captionCreditShortageMessage(
            tier: captionTierStandard, availableCredits: 0, freeWelcome: false),
        captionMonthlyCreditsUsedUpMessage);

    final english = await _context(tester, 'en');
    expect(localizeCaptionMessage(english, usedUp),
        "This month's AI credits are used up. New credits arrive next month.");
    expect(localizeCaptionMessage(english, smart),
        'Not enough AI credits. 2 credits required. Use Standard mode.');
    for (final language in ['vi', 'tl', 'ja', 'es', 'pt']) {
      final context = await _context(tester, language);
      for (final message in [usedUp, smart]) {
        final shown = localizeCaptionMessage(context, message);
        expect(shown, isNot(contains('Not enough')), reason: language);
        expect(shown, isNot(contains("This month's")), reason: language);
        expect(shown, isNot(contains('เครดิต')), reason: language);
      }
      expect(localizeCaptionMessage(context, smart), contains('2'),
          reason: language);
    }
  });

  testWidgets('generation prices and current credit advice translate exactly',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final entry in const {
      'มาตรฐาน · 1 เครดิต/ครั้ง': 'Standard · 1 credit per use',
      'ฉลาดพิเศษ · 2 เครดิต/ครั้ง': 'Smart · 2 credits per use',
      'สร้างแคปชั่น · 1 เครดิต': 'Generate captions · 1 credit',
      'สร้างแคปชั่น · 2 เครดิต': 'Generate captions · 2 credits',
      'คิดเครดิตต่อครั้ง ไม่ว่ากี่ช่องทาง':
          'Credits are counted per use, however many channels you pick.',
      'เครดิต AI ไม่พอ ต้องใช้ 2 เครดิต ใช้โหมดมาตรฐาน หรืออัปเกรดแพ็กเกจ':
          'Not enough AI credits. 2 credits required. Use Standard mode or upgrade your plan.',
    }.entries) {
      expect(localizeCaptionMessage(context, entry.key), entry.value);
    }
  });

  testWidgets('preview count and charged fallback messages remain distinct',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final count in ['0', '1', '2', '3']) {
      final channels = '$count ${count == '1' ? 'channel' : 'channels'}';
      expect(localizeCaptionMessage(context, 'แคปชั่นจาก AI $count ช่องทาง'),
          'AI captions for $channels');
      expect(localizeCaptionMessage(context, 'ตรวจแคปชั่นที่เขียนโดยไม่ได้ดูคลิป $count ช่องทาง'),
          'Check the captions written without the video ($channels)');
      expect(localizeCaptionMessage(context, 'ใช้ $count แคปชั่น'),
          'Use $count ${count == '1' ? 'caption' : 'captions'}');
    }
    expect(localizeCaptionMessage(context, 'แคปชั่นจาก AI ทั้ง 4 ช่องทาง'),
        'AI captions for all 4 channels');
    expect(localizeCaptionMessage(context, 'ตรวจแคปชั่นที่เขียนโดยไม่ได้ดูคลิป ทั้ง 4 ช่องทาง'),
        'Check the captions written without the video (all 4 channels)');
    expect(localizeCaptionMessage(context, 'ใช้ทั้ง 4 แคปชั่น'),
        'Use all 4 captions');
    const raw = 'AI วิเคราะห์คลิปไม่สำเร็จ กรุณาตรวจข้อความ 2 ช่องทางก่อนใช้';
    expect(localizeCaptionMessage(context, raw),
        'AI could not analyze the video. Review the text for 2 channels before use.');
    expect(localizeCaptionMessage(context, '$raw ไม่ใช้เครดิต AI'),
        'AI could not analyze the video. Review the text for 2 channels before use. No AI credits used.');
    expect(localizeCaptionMessage(context, 'unknown ไม่ใช้เครดิต AI'),
        'unknown ไม่ใช้เครดิต AI');
  });

  testWidgets(
      'owned failures translate while raw provider and later-page text stay intact',
      (tester) async {
    final context = await _context(tester, 'en');
    for (final entry in const {
      'บันทึกสไตล์ไม่สำเร็จ กรุณาลองใหม่':
          'Could not save your style. Please try again.',
      'คุณแก้ข้อความระหว่างที่ AI ทำงาน จึงเก็บข้อความที่คุณเขียนไว้':
          'You edited the text while AI was working. Your writing has been kept.',
      'ระบบ AI ยังส่งแคปชั่นไม่ครบช่องทางที่เลือก กรุณาลองใหม่ภายหลัง':
          'AI did not return captions for all selected channels. Please try again later.',
      'AI เขียนแคปชั่นไม่สำเร็จ กรุณาลองใหม่อีกครั้ง':
          'AI could not write a caption. Please try again.',
      'AI ดูคลิปไม่สำเร็จ แคปชั่นนี้เขียนโดยไม่ได้ดูคลิป อาจไม่ตรงกับคลิป ตรวจและแก้ก่อนใช้ ไม่ใช้เครดิต AI':
          'AI could not watch the video. This caption was written without it and may not match. Check and edit it before use. No AI credits used.',
    }.entries) {
      expect(localizeCaptionMessage(context, entry.key), entry.value);
    }
    for (final raw in [
      'provider-html <b>แคปชั่น</b>',
      'custom\nสไตล์การเขียน',
      'แคปชั่น My Custom Channel',
      'เลือกบัญชีปลายทางและตั้งค่าของแต่ละช่องทาง',
      'ตรวจข้อมูลและเลือกเวลาที่ต้องการโพสต์'
    ]) {
      expect(localizeCaptionMessage(context, raw), raw);
    }
  });

  testWidgets(
      'plain app uses Thai fallback and supported non-Thai locales use English',
      (tester) async {
    late BuildContext fallback;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      fallback = context;
      return const CaptionText('แคปชั่น');
    })));
    expect(captionUsesThai(fallback), isTrue);
    expect(find.text('แคปชั่น'), findsOneWidget);
    expect(captionText(fallback, 'ไทย', 'English'), 'ไทย');
    for (final language in ['en', 'id', 'ms']) {
      final context = await _context(tester, language);
      expect(captionUsesThai(context), isFalse);
      expect(localizeCaptionMessage(context, 'แคปชั่น'), 'Caption');
      expect(captionText(context, 'ไทย', 'English'), 'English');
    }
  });

  testWidgets(
      'leaf caption labels switch locale while identical user text stays raw',
      (tester) async {
    final locale = ValueNotifier(const Locale('en'));
    addTearDown(locale.dispose);
    await tester.pumpWidget(ValueListenableBuilder<Locale>(
        valueListenable: locale,
        builder: (_, value, __) => MaterialApp(
              locale: value,
              supportedLocales: PostDeeLocalizations.supportedLocales,
              localizationsDelegates: const [
                PostDeeLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate
              ],
              home: const Column(children: [
                CaptionText('แคปชั่น'),
                Text('แคปชั่น', key: ValueKey('raw-caption'))
              ]),
            )));
    await tester.pumpAndSettle();
    expect(find.text('Caption'), findsOneWidget);
    locale.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text('แคปชั่น'), findsNWidgets(2));
    locale.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Caption'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('raw-caption'))).data,
        'แคปชั่น');
  });
}
