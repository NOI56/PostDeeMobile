import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/legal/postdee_legal_translations.dart';

void main() {
  test('privacy copy preserves publishing without retired post analytics', () {
    expect(PostDeeLegalDocuments.privacyPolicy.body,
        isNot(contains('แสดงผลวิเคราะห์')));
    expect(PostDeeLegalDocuments.privacyPolicy.englishBody,
        isNot(contains('show you analytics')));
    expect(PostDeeLegalDocuments.privacyPolicy.body, contains('ตั้งเวลา'));
    expect(PostDeeLegalDocuments.privacyPolicy.englishBody,
        contains('publish and schedule posts'));
  });

  test('legal documents point to the monitored support address', () {
    expect(
      PostDeeLegalDocuments.privacyPolicy.body,
      contains('ติดต่อ: postdee.support@gmail.com'),
    );
    expect(
      PostDeeLegalDocuments.termsOfService.body,
      contains('ติดต่อ: postdee.support@gmail.com'),
    );
  });

  test('no screen shows the unregistered postdee.app support address', () {
    final offenders = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => file.readAsStringSync().contains('support@postdee.app'))
        .map((file) => file.path)
        .toList();

    expect(offenders, isEmpty);
  });

  test('discloses local publish draft storage and backup behavior', () {
    expect(
      PostDeeLegalDocuments.privacyPolicy.body,
      contains('การบันทึกร่างไม่อัปโหลดไปยังเซิร์ฟเวอร์ของ PostDee'),
    );
    expect(
      PostDeeLegalDocuments.privacyPolicy.body,
      contains('อาจรวมอยู่ในข้อมูลสำรองของระบบปฏิบัติการ'),
    );
    expect(
      PostDeeLegalDocuments.termsOfService.body,
      contains('ฉบับร่างโพสต์เก็บเฉพาะในพื้นที่ของแอป'),
    );
  });

  test('legal summaries describe provider categories, not provider names',
      () {
    // Owner decision 2026-11-13: customer-facing text must not reveal the
    // outside providers, models or internal products PostDee runs on.
    final providerName = RegExp(
      r'\b(Gemini|ElevenLabs|OpenAI|PostPeer|PostProxy|RevenueCat|Cloudflare|R2|Render|Sentry|Firebase)\b',
      caseSensitive: false,
    );
    final texts = <String, String?>{
      'Thai privacy': PostDeeLegalDocuments.privacyPolicy.body,
      'English privacy': PostDeeLegalDocuments.privacyPolicy.englishBody,
      'Thai terms': PostDeeLegalDocuments.termsOfService.body,
      'English terms': PostDeeLegalDocuments.termsOfService.englishBody,
    };
    for (final entry in texts.entries) {
      expect(entry.value, isNotNull, reason: entry.key);
      expect(providerName.allMatches(entry.value!).map((m) => m[0]), isEmpty,
          reason: '${entry.key} names a provider');
    }
    expect(PostDeeLegalDocuments.privacyPolicy.englishBody,
        contains("does not upload it to PostDee's servers"));
  });

  test('discloses current platform modes and scheduling limit', () {
    // Every post goes out public (owner decision 2026-12-15); the free plan
    // still chooses a TikTok post's audience, and a TikTok draft is sent only
    // while Direct Post is closed. docs/TERMS_OF_SERVICE.md sections 7 and 11.
    final thai = PostDeeLegalDocuments.termsOfService.body;
    final english = PostDeeLegalDocuments.termsOfService.englishBody!;
    expect(thai, contains('แพ็กเกจฟรี คุณเลือกเองทุกโพสต์ว่าใครดูได้'));
    expect(english,
        contains('On the free plan you choose who can see each post'));
    expect(thai, contains('ในช่วงที่โพสต์ตรงปิดอยู่ แอปส่งคลิปเป็นร่าง'));
    expect(english, contains('While direct posting is turned off, the app sends the clip as a draft'));
    expect(thai, contains('ต้องยืนยันสิทธิ์เพลงและข้อกำหนดที่เกี่ยวข้องก่อนส่ง'));
    // Direct posting must not be dropped from the summary again.
    expect(thai, contains('โพสต์ตรง'));
    // Direct Post is offered only after PostDee opens it (server switch).
    expect(thai, contains('TikTok โพสต์ตรงเมื่อ PostDee เปิดให้ใช้'));
    expect(english, contains('TikTok posts go out directly where PostDee has made it available'));
    expect(thai,
        contains('Starter ไม่เกิน 10 วัน Pro ไม่เกิน 15 วัน และ Business ไม่เกิน 30 วัน'));
    expect(thai, isNot(contains('14 วัน')));
  });

  // The in-app summaries must agree with docs/PRIVACY_POLICY.md and
  // docs/TERMS_OF_SERVICE.md as they stood on 2026-11-13.
  group('privacy summary agrees with the full draft', () {
    final thai = PostDeeLegalDocuments.privacyPolicy.body;
    final english = PostDeeLegalDocuments.privacyPolicy.englishBody!;

    test('does not claim data is used only for posting (draft section 4)', () {
      expect(thai, isNot(contains('เท่านั้น\n')));
      expect(thai, isNot(contains('แสดงสถานะการส่งให้คุณเท่านั้น')));
      expect(english, isNot(contains('Only to publish')));
    });

    test('names the connection ID instead of stored tokens (section 2)', () {
      expect(thai, isNot(contains('โทเคน')));
      expect(english, isNot(contains('connection tokens')));
      expect(thai, contains('รหัสการเชื่อมต่อที่ผู้ให้บริการเชื่อมต่อโซเชียลภายนอกออกให้'));
      expect(thai, contains('PostDee ไม่เก็บรหัสผ่านบัญชีโซเชียล'));
      expect(english,
          contains('the connection ID issued by the external social connection provider'));
      expect(english, contains('PostDee does not store social account passwords'));
    });

    test('lists the other data the draft collects (section 2)', () {
      for (final text in [
        'หมายเลขโทรศัพท์',
        'ไม่ได้รับข้อมูลบัตรชำระเงินโดยตรง',
        'แชตช่วยเหลือ',
        'IP address',
        'การวัดการใช้งานและรายงานข้อผิดพลาด',
      ]) {
        expect(thai, contains(text));
      }
      for (final text in [
        'phone number',
        'does not receive payment card details directly',
        'support chat',
        'IP address',
        'Usage measurement and error reports',
      ]) {
        expect(english, contains(text));
      }
    });

    test('says the AI helper sends audio and frames to an external AI provider',
        () {
      expect(thai,
          contains('เสียงจากคลิปและภาพนิ่งที่คัดจากคลิปจะถูกส่งไปยังผู้ให้บริการ AI ภายนอก'));
      expect(thai, contains('ผู้ให้บริการถอดเสียงภายนอก'));
      expect(thai, contains('ผู้ช่วยตอบแชตอัตโนมัติ ปิดไว้เป็นค่าเริ่มต้น'));
      expect(english,
          contains('audio from the clip and still frames taken from it are sent to an external AI provider'));
      expect(english, contains('an external transcription provider'));
      expect(english, contains('The automatic chat helper is off by default'));
      expect('$thai\n$english', isNot(contains('(Dot)')));
    });

    test('support chat pictures: cleaned, kept 30 days, never sent to the AI helper',
        () {
      expect(thai, contains('ข้อความ สติกเกอร์ และรูปภาพที่คุณส่งในแชตช่วยเหลือ'));
      expect(thai, contains('ระบบลบข้อมูลแฝงในรูป เช่น ตำแหน่ง GPS ก่อนเก็บ'));
      expect(thai, contains('รูปภาพในแชตไม่ถูกส่งไปยังผู้ให้บริการนี้'));
      expect(thai, contains('รูปภาพในแชตถูกลบเมื่อครบ 30 วันหลังส่ง หรือเมื่อลบบัญชี'));
      expect(english, contains('Messages, stickers and pictures you send in the support chat'));
      expect(english, contains('such as its GPS location, is removed before it is stored'));
      expect(english, contains('Pictures in the chat are not sent to it.'));
      expect(english,
          contains('Pictures in the chat are deleted 30 days after they are sent, or when your account is deleted.'));
      final bodies = postDeeLegalBodiesByLanguage;
      for (final (code, phrases) in [
        ('vi', ['nhãn dán và hình ảnh', 'vị trí GPS', 'Hình ảnh trong cuộc trò chuyện không được gửi', 'sau 30 ngày']),
        ('tl', ['sticker, at larawan', 'lokasyong GPS', 'Hindi ipinapadala sa provider na ito ang mga larawan', '30 araw']),
        ('ja', ['スタンプ、画像', 'GPS位置情報', '画像はこの事業者に送信されません', '送信から30日後']),
      ]) {
        final privacy = bodies[code]!['Privacy policy']!;
        for (final phrase in phrases) {
          expect(privacy, contains(phrase), reason: '$code: $phrase');
        }
      }
    });

    test('rights requests go by email, not "at any time" (sections 10, 13)',
        () {
      expect(thai, isNot(contains('ได้ทุกเมื่อ')));
      expect(english, isNot(contains('at any time')));
      expect(thai,
          contains('ส่งคำขอเข้าถึงหรือแก้ไขข้อมูลส่วนบุคคล หรือคำขออื่นเกี่ยวกับข้อมูลของคุณ ทางอีเมล postdee.support@gmail.com'));
      expect(english,
          contains('Email requests to access or correct your personal data, or other requests about it, to postdee.support@gmail.com'));
    });

    test('deletion is available in the app and does not cancel store plans (section 8)',
        () {
      // Version 1.1 (2026-12-08): account deletion is on in Production.
      expect(thai, contains('คุณลบบัญชีได้เองในแอปที่แท็บ บัญชี แล้วกด ลบบัญชี'));
      expect(thai, contains('https://postdee.link/account-deletion'));
      expect(english, contains('delete your account in the app on the Account tab'));
      expect(english, contains('https://postdee.link/account-deletion'));
      expect(thai, isNot(contains('ปิดอยู่ชั่วคราว')));
      expect(english, isNot(contains('temporarily turned off')));
      expect(thai, contains('การลบบัญชีไม่ยกเลิกสมาชิกใน App Store หรือ Google Play'));
      expect(english,
          contains('Deleting your account does not cancel your App Store or Google Play subscription'));
    });

    test('collects only the age confirmation time, never a birth date', () {
      final collected =
          thai.split('ข้อมูลที่เราเก็บ').last.split('ฉบับร่างในเครื่อง').first;
      expect(collected,
          contains('- เวลาที่คุณยืนยันว่ามีอายุถึงเกณฑ์ใช้บริการ เราไม่เก็บวันเกิด'));
      final englishCollected = english
          .split('What we collect')
          .last
          .split('Drafts on this device')
          .first;
      expect(
          englishCollected,
          contains('- The time you confirmed that you meet the age requirement. '
              'We do not collect your date of birth.'));
    });

    test('states the age rule and launch countries (section 11)', () {
      expect(thai, contains('อายุไม่ต่ำกว่า 18 ปี (ในประเทศไทยคือ 20 ปีบริบูรณ์)'));
      expect(english, contains('at least 18 (20 in Thailand)'));
      expect(thai,
          contains('ประเทศไทย ประเทศสมาชิกอาเซียนอื่น ออสเตรเลีย นิวซีแลนด์ สหรัฐอาหรับเอมิเรตส์ กาตาร์ คูเวต ศรีลังกา ญี่ปุ่น ฮ่องกง บาฮามาส หมู่เกาะโซโลมอน วานูอาตู สหพันธรัฐไมโครนีเซีย ปาปัวนิวกินี เบลีซ เม็กซิโก โคลอมเบีย ชิลี สาธารณรัฐโดมินิกัน ปานามา กัวเตมาลา ฮอนดูรัส เอลซัลวาดอร์ โบลิเวีย ปารากวัย เอกวาดอร์ นิการากัว บราซิล ฟิจิ ตองกา ซามัว มัลดีฟส์ ตรินิแดดและโตเบโก เบอร์มิวดา หมู่เกาะเคย์แมน เซนต์คิตส์และเนวิส โดมินิกา หมู่เกาะเติกส์และหมู่เกาะเคคอส แอนติกาและบาร์บูดา เซนต์ลูเซีย หมู่เกาะบริติชเวอร์จิน และเกรเนดา'));
      expect(english, contains(
          'Thailand, other ASEAN member countries, Australia, New Zealand, the United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, the Bahamas, the Solomon Islands, Vanuatu, the Federated States of Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, the Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada'));
    });
  });

  // Owner decisions: Australia and New Zealand (2026-11-28), then the UAE,
  // Qatar, Kuwait and Sri Lanka (2026-11-29), then Japan, Hong Kong, the
  // Bahamas, the Solomon Islands, Vanuatu, Micronesia, Papua New Guinea and
  // Belize (2026-12-03), then Mexico, Colombia, Chile, the Dominican
  // Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay,
  // Reminder channels (2026-12-16) in docs/PRIVACY_POLICY.md sections 2, 4,
  // 6 and 8 and docs/TERMS_OF_SERVICE.md sections 7 and 11, all "when
  // turned on".
  group('reminder channels', () {
    final privacyThai = PostDeeLegalDocuments.privacyPolicy.body;
    final privacyEnglish = PostDeeLegalDocuments.privacyPolicy.englishBody!;
    final termsThai = PostDeeLegalDocuments.termsOfService.body;
    final termsEnglish = PostDeeLegalDocuments.termsOfService.englishBody!;

    test('privacy names what is kept, what stays on the phone, and that '
        'no posting provider receives it', () {
      expect(privacyThai, contains('ช่องทางแจ้งเตือน (เมื่อเปิดใช้): ชื่อที่คุณตั้งและชนิดของช่องทาง'));
      expect(privacyThai, contains('รายการความสามารถของแอปบนอุปกรณ์'));
      expect(privacyThai, contains('คัดลอกแคปชั่นไปที่คลิปบอร์ด'));
      expect(privacyThai, contains('Movies/PostDee'));
      expect(privacyThai, contains('ไม่ถูกส่งให้ผู้ให้บริการเชื่อมต่อโซเชียลภายนอก'));
      expect(privacyEnglish, contains('Reminder channels (when turned on): the name you give the channel and its kind'));
      expect(privacyEnglish, contains('your answer that you posted or did not post and the time you answered'));
      expect(privacyEnglish, contains('the list of features the app on your device supports'));
      expect(privacyEnglish, contains('downloads the clip into its storage for a while'));
      expect(privacyEnglish, contains('copies the caption to the clipboard'));
      expect(privacyEnglish, contains('Instagram, Facebook or Facebook Lite app is installed'));
      expect(privacyEnglish, contains("saves a copy to the device's gallery"));
      expect(privacyEnglish, contains('are not sent to the external social connection provider, Instagram or Facebook'));
    });

    test('terms say the member posts, and how credits and the daily limit '
        'work', () {
      expect(termsThai, contains('คุณเป็นผู้โพสต์เองในแอปนั้น'));
      expect(termsThai, contains('ไม่ใช้เครดิตโพสต์ในแพ็กเกจ Pro และ Business'));
      expect(termsThai, contains('ระบบคืนเครดิตให้'));
      expect(termsThai, contains('ไม่นับรวมในขีดจำกัดวันละ 15 โพสต์'));
      expect(termsEnglish, contains('you post it yourself in that app'));
      expect(termsEnglish, contains('use no post credits on Pro and Business'));
      expect(termsEnglish, contains('On Basic and Starter they use one credit per channel'));
      expect(termsEnglish, contains('do not answer within 7 days'));
      expect(termsEnglish, contains('if PostDee could not send the reminder, the credit is returned'));
      expect(termsEnglish, contains('do not count toward the 15-posts-per-day limit'));
    });

    test('every summary language has the lines', () {
      const privacy = {
        'vi': 'Kênh nhắc đăng (khi được bật)',
        'tl': 'Mga reminder channel (kapag naka-on)',
        'ja': 'リマインダーチャンネル（有効な場合）',
        'es': 'Canales de recordatorio (cuando están activados)',
        'pt': 'Canais de lembrete (quando ativados)',
      };
      const terms = {
        'vi': 'không tính vào giới hạn 15 bài mỗi ngày',
        'tl': 'limitasyong 15 post bawat araw',
        'ja': '1日15件の上限に含まれません',
        'es': 'límite de 15 publicaciones al día',
        'pt': 'limite de 15 posts por dia',
      };
      for (final language in privacy.keys) {
        expect(postDeeLegalBody('Privacy policy', language),
            contains(privacy[language]), reason: language);
        expect(postDeeLegalBody('Privacy policy', language),
            contains('Movies/PostDee'), reason: language);
        expect(postDeeLegalBody('Terms of service', language),
            contains(terms[language]), reason: language);
      }
    });
  });

  // Ecuador, Nicaragua and Brazil (2026-12-09) open beside Thailand and
  // ASEAN. Every summary language must name them.
  group('launch countries include the countries opened after ASEAN', () {
    for (final title in ['Privacy policy', 'Terms of service']) {
      test('$title names them in Vietnamese and Filipino', () {
        expect(postDeeLegalBody(title, 'vi'),
            contains('Thái Lan, các nước thành viên ASEAN khác, Úc, New Zealand, Các Tiểu vương quốc Ả Rập Thống nhất, Qatar, Kuwait, Sri Lanka, Nhật Bản, Hồng Kông, Bahamas, Quần đảo Solomon, Vanuatu, Liên bang Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, Cộng hòa Dominica, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, Maldives, Trinidad và Tobago, Bermuda, Quần đảo Cayman, Saint Kitts và Nevis, Dominica, Quần đảo Turks và Caicos, Antigua và Barbuda, Saint Lucia, Quần đảo Virgin thuộc Anh và Grenada'));
        expect(postDeeLegalBody(title, 'tl'), contains(
            'Thailand, iba pang bansang kasapi ng ASEAN, Australia, New Zealand, United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, Bahamas, Solomon Islands, Vanuatu, Federated States of Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, Maldives, Trinidad and Tobago, Bermuda, Cayman Islands, Saint Kitts and Nevis, Dominica, Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, British Virgin Islands at Grenada'));
        expect(postDeeLegalBody(title, 'fil'), postDeeLegalBody(title, 'tl'));
      });

      test('$title names them in Spanish and Portuguese', () {
        expect(postDeeLegalBody(title, 'es'), contains(
            'Sri Lanka, Japón, Hong Kong, las Bahamas, las Islas Salomón, Vanuatu, los Estados Federados de Micronesia, Papúa Nueva Guinea, Belice, México, Colombia, Chile, la República Dominicana, Panamá, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brasil, Fiyi, Tonga, Samoa, Maldivas, Trinidad y Tobago, Bermudas, las Islas Caimán, San Cristóbal y Nieves, Dominica, las Islas Turcas y Caicos, Antigua y Barbuda, Santa Lucía, las Islas Vírgenes Británicas y Granada'));
        expect(postDeeLegalBody(title, 'pt'), contains(
            'no Sri Lanka, no Japão, em Hong Kong, nas Bahamas, nas Ilhas Salomão, em Vanuatu, nos Estados Federados da Micronésia, em Papua-Nova Guiné, em Belize, no México, na Colômbia, no Chile, na República Dominicana, no Panamá, na Guatemala, em Honduras, em El Salvador, na Bolívia, no Paraguai, no Equador, na Nicarágua, no Brasil, em Fiji, em Tonga, em Samoa, nas Maldivas, em Trinidad e Tobago, nas Bermudas, nas Ilhas Cayman, em São Cristóvão e Névis, na Dominica, nas Ilhas Turcas e Caicos, em Antígua e Barbuda, em Santa Lúcia, nas Ilhas Virgens Britânicas e em Granada'));
      });

      test('$title names them in Japanese', () {
        expect(postDeeLegalBody(title, 'ja'), contains(
            'タイ、その他のASEAN加盟国、オーストラリア、ニュージーランド、アラブ首長国連邦、カタール、クウェート、スリランカ、日本、香港、バハマ、ソロモン諸島、バヌアツ、ミクロネシア連邦、パプアニューギニア、ベリーズ'));
      });
    }

    test('the terms summary names them in Thai and English', () {
      expect(PostDeeLegalDocuments.termsOfService.body,
          contains('ประเทศไทย ประเทศสมาชิกอาเซียนอื่น ออสเตรเลีย นิวซีแลนด์ สหรัฐอาหรับเอมิเรตส์ กาตาร์ คูเวต ศรีลังกา ญี่ปุ่น ฮ่องกง บาฮามาส หมู่เกาะโซโลมอน วานูอาตู สหพันธรัฐไมโครนีเซีย ปาปัวนิวกินี เบลีซ เม็กซิโก โคลอมเบีย ชิลี สาธารณรัฐโดมินิกัน ปานามา กัวเตมาลา ฮอนดูรัส เอลซัลวาดอร์ โบลิเวีย ปารากวัย เอกวาดอร์ นิการากัว บราซิล ฟิจิ ตองกา ซามัว มัลดีฟส์ ตรินิแดดและโตเบโก เบอร์มิวดา หมู่เกาะเคย์แมน เซนต์คิตส์และเนวิส โดมินิกา หมู่เกาะเติกส์และหมู่เกาะเคคอส แอนติกาและบาร์บูดา เซนต์ลูเซีย หมู่เกาะบริติชเวอร์จิน และเกรเนดา'));
      expect(PostDeeLegalDocuments.termsOfService.englishBody, contains(
          'Thailand, other ASEAN member countries, Australia, New Zealand, the United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, the Bahamas, the Solomon Islands, Vanuatu, the Federated States of Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, the Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada'));
    });
  });

  group('terms summary agrees with the full draft', () {
    final thai = PostDeeLegalDocuments.termsOfService.body;
    final english = PostDeeLegalDocuments.termsOfService.englishBody!;

    test('states who may use the service (section 2)', () {
      expect(thai, contains('อายุไม่ต่ำกว่า 18 ปี (ในประเทศไทยคือ 20 ปีบริบูรณ์)'));
      expect(thai, contains('PostDee ไม่เปิดให้ผู้เยาว์ใช้บริการ'));
      expect(english, contains('at least 18 (20 in Thailand)'));
      expect(english, contains('PostDee is not open to minors'));
    });

    test('says the app asks members to confirm their age', () {
      expect(thai, contains('แอปจะขอให้คุณยืนยันข้อนี้ก่อนเริ่มใช้งาน'));
      expect(english,
          contains('the app asks you to confirm this before you start using it'));
    });

    test('requires the member to check AI output (section 6)', () {
      expect(thai,
          contains('คุณต้องตรวจข้อเท็จจริง ความถูกต้อง สิทธิในเนื้อหา และความเหมาะสมก่อนเผยแพร่'));
      expect(english,
          contains('You must check facts, accuracy, content rights and suitability before publishing'));
    });

    test('store rules, no store trial and deletion vs subscription (section 8)',
        () {
      expect(thai,
          contains('การคืนเงิน ภาษี รอบบิล และการเรียกเก็บที่ล้มเหลวเป็นไปตามกฎของร้านค้า'));
      expect(thai, contains('ไม่มีช่วงทดลองใช้ฟรีผ่าน App Store หรือ Google Play'));
      expect(thai, contains('การลบบัญชี PostDee ไม่ยกเลิกสมาชิกในร้านค้า'));
      expect(english,
          contains('Refunds, taxes, billing periods and failed charges follow the store'));
      expect(english, contains('no free trial through the App Store or Google Play'));
      expect(english,
          contains('Deleting your PostDee account does not cancel your store subscription'));
    });

    test('points members to in-app deletion and the public request page', () {
      // Version 1.1 (2026-12-08): account deletion is on in Production.
      expect(thai, contains('คุณลบบัญชีได้ในแอปที่แท็บ บัญชี แล้วกด ลบบัญชี'));
      expect(thai, contains('https://postdee.link/account-deletion'));
      expect(english, contains('delete your account in the app on the Account tab'));
      expect(english, contains('https://postdee.link/account-deletion'));
      expect(english, isNot(contains('temporarily turned off')));
      for (final code in ['vi', 'tl', 'ja', 'es', 'pt']) {
        for (final title in ['Privacy policy', 'Terms of service']) {
          expect(postDeeLegalBody(title, code),
              contains('https://postdee.link/account-deletion'),
              reason: '$code $title');
        }
      }
    });

    test('caps account sets by plan and drops unlimited posting (1.2)', () {
      // Version 1.2 (effective 2026-12-09): Business has 700 post credits a
      // month, Pro can buy 1 more set and Business 5, Basic and Starter
      // none. Every plan, Business included, keeps the daily limit.
      expect(thai, contains(
          'แพ็กเกจ Pro ซื้อชุดเพิ่มได้ 1 ชุด และ Business ซื้อเพิ่มได้สูงสุด 5 ชุด'));
      expect(thai, contains('ส่วน Basic และ Starter ซื้อชุดเพิ่มไม่ได้'));
      expect(thai, contains('ทุกแพ็กเกจ รวมถึง Business แต่ละบัญชีโพสต์ได้ไม่เกินวันละ 15 โพสต์'));
      expect(thai, contains('ร้านค้ายังเรียกเก็บเงินค่าชุดที่ซื้อไว้'));
      expect(thai, isNot(contains('ไม่จำกัด')));
      expect(thai, isNot(contains('10 ชุด')));
      expect(thai, contains('https://postdee.link/terms (มีผลตั้งแต่ 24 ธันวาคม 2026)'));
      expect(english,
          contains('Pro can buy 1 more set and Business up to 5 more'));
      expect(english, contains('Basic and Starter cannot buy sets'));
      expect(english, contains('On every plan, including Business,'));
      expect(english, contains('The store keeps charging for sets you bought'));
      expect(english.toLowerCase(), isNot(contains('unlimited')));
      expect(english, isNot(contains('up to 10 in total')));
      expect(english, contains('(effective 24 December 2026)'));
      // Terms and Privacy Policy 1.5 (public posting) share one date.
      expect(PostDeeLegalDocuments.privacyPolicy.body,
          contains('(มีผลตั้งแต่ 24 ธันวาคม 2026)'));
      for (final (code, unlimited, date) in [
        ('vi', 'không giới hạn', 'ngày 24 tháng 12 năm 2026'),
        ('tl', 'walang limitasyon', '24 Disyembre 2026'),
        ('ja', '無制限', '2026年12月24日'),
        ('es', 'ilimitad', '24 de diciembre de 2026'),
        ('pt', 'ilimitad', '24 de dezembro de 2026'),
      ]) {
        final body = postDeeLegalBody('Terms of service', code)!;
        expect(body, isNot(contains(unlimited)), reason: code);
        expect(body, contains('Business'), reason: code);
        expect(body, contains('Starter'), reason: code);
        expect(body, contains(date), reason: code);
        // No "10 sets"; the only 10 is Starter's 10 schedule-ahead days,
        // on the scheduling line with Pro's 15 and Business's 30 (1.4).
        final scheduling = body
            .split('\n')
            .where((line) =>
                line.contains('Starter') &&
                line.contains('10') &&
                line.contains('15') &&
                line.contains('30'))
            .toList();
        expect(scheduling, hasLength(1), reason: code);
        // The effective date (24 December 2026) sits on the full-terms line.
        final fullTerms = body
            .split('\n')
            .where((line) => line.contains('https://postdee.link/terms/en'))
            .toList();
        expect(fullTerms, hasLength(1), reason: code);
        expect(fullTerms.single, contains(date), reason: code);
        expect(
            body
                .replaceAll(scheduling.single, '')
                .replaceAll(fullTerms.single, ''),
            isNot(contains(' 10 ')),
            reason: code);
        expect(body, isNot(contains('10セット')), reason: code);
      }
    });

    test('states monthly-only billing and when plan changes start (section 8)',
        () {
      // Owner decision 2026-11-29: launch sells monthly billing only, so the
      // summary must not offer a yearly plan. A higher plan starts at once,
      // a lower plan at the end of the paid period.
      expect(thai, contains('คิดค่าบริการเป็นรายเดือน ขณะนี้ยังไม่มีแบบรายปี'));
      expect(thai, isNot(contains('เลือกจ่ายได้ทั้งรายเดือนและรายปี')));
      expect(thai, isNot(contains('12 เดือน')));
      expect(thai, contains('การเปลี่ยนเป็นแพ็กเกจที่สูงกว่ามีผลทันที'));
      expect(thai, contains('มีผลเมื่อรอบที่ชำระแล้วสิ้นสุด'));
      expect(english, contains(
          'Paid plans are billed monthly. There is no yearly billing at the moment.'));
      expect(english, isNot(contains('monthly or yearly')));
      expect(english, isNot(contains('12 months')));
      expect(english, contains('Moving to a higher plan takes effect at once'));
      expect(english, contains('takes effect when your paid period ends'));
      expect(postDeeLegalBody('Terms of service', 'vi'),
          contains('Gói trả phí được thanh toán theo tháng'));
      expect(postDeeLegalBody('Terms of service', 'vi'),
          isNot(contains('theo tháng hoặc theo năm')));
      expect(postDeeLegalBody('Terms of service', 'tl'),
          contains('Buwanan ang singil ng mga bayad na plan'));
      expect(postDeeLegalBody('Terms of service', 'tl'),
          isNot(contains('buwanan o taunan')));
      // The summaries still name no price; prices come from the store.
      for (final body in [
        thai,
        english,
        postDeeLegalBody('Terms of service', 'vi')!,
        postDeeLegalBody('Terms of service', 'tl')!,
      ]) {
        expect(body, isNot(matches(RegExp(r'\d[\d,]*\s*(THB|บาท)'))));
      }
    });
  });

  group('Vietnamese and Filipino summaries carry the age confirmation', () {
    const terms = {
      'vi': 'PostDee không dành cho người chưa thành niên, và ứng dụng sẽ yêu cầu bạn xác nhận điều này trước khi bắt đầu sử dụng.',
      'tl': 'Hindi bukas ang PostDee sa mga menor de edad, at hihilingin ng app na kumpirmahin mo ito bago ka magsimulang gumamit.',
    };
    const privacy = {
      'vi': '- Thời điểm bạn xác nhận mình đáp ứng yêu cầu về độ tuổi. Chúng tôi không thu thập ngày sinh của bạn.',
      'tl': '- Ang oras kung kailan mo kinumpirma na pasok ka sa kinakailangang edad. Hindi namin kinokolekta ang petsa ng iyong kapanganakan.',
    };
    const collectHeadings = {
      'vi': ('Thông tin chúng tôi thu thập', '\n\n'),
      'tl': ('Ano ang kinokolekta namin', '\n\n'),
    };

    for (final code in ['vi', 'tl', 'fil']) {
      final canonical = code == 'fil' ? 'tl' : code;
      test('$code terms ask members to confirm the age requirement', () {
        final body = postDeeLegalBody('Terms of service', code)!;
        expect(body, contains(terms[canonical]!));
        expect(body, contains('18'));
        expect(body, contains('20'));
      });

      test('$code privacy lists only the confirmation time', () {
        final body = postDeeLegalBody('Privacy policy', code)!
            .replaceAll('\r\n', '\n');
        final (heading, end) = collectHeadings[canonical]!;
        final collected = body.split(heading).last.split(end).first;
        expect(collected, contains(privacy[canonical]!));
      });
    }

    test('new-language summaries keep the TikTok availability wording', () {
      expect(postDeeLegalBody('Terms of service', 'vi'),
          contains('khi PostDee cho phép'));
      expect(postDeeLegalBody('Terms of service', 'tl'),
          contains('kung ginawang available ng PostDee'));
      expect(PostDeeLegalDocuments.termsOfService.body,
          contains('เมื่อ PostDee เปิดให้ใช้'));
      expect(PostDeeLegalDocuments.termsOfService.englishBody,
          contains('where PostDee has made it available'));
    });

    test('translated summaries keep the English bullet count', () {
      int bullets(String text) => text
          .replaceAll('\r\n', '\n')
          .split('\n')
          .where((line) => line.startsWith('- '))
          .length;
      for (final document in [
        PostDeeLegalDocuments.privacyPolicy,
        PostDeeLegalDocuments.termsOfService,
      ]) {
        final english = bullets(document.englishBody!);
        for (final code in ['vi', 'tl']) {
          expect(bullets(postDeeLegalBody(document.englishTitle!, code)!),
              english,
              reason: '${document.englishTitle} $code');
        }
      }
    });
  });

  // Terms and Privacy Policy 1.5: the app stopped offering private, unlisted
  // and Facebook draft posts on 2026-12-15, so no summary may offer them.
  test('no summary offers private, unlisted or Facebook draft posts (1.5)', () {
    const words = {
      'th': (public: 'สาธารณะ', draft: 'ร่าง', free: 'แพ็กเกจฟรี', after: 'หลังแพ็กเกจที่ชำระเงินสิ้นสุด'),
      'en': (public: 'public', draft: 'draft', free: 'free plan', after: 'After a paid plan ends'),
      'vi': (public: 'công khai', draft: 'nháp', free: 'gói miễn phí', after: 'Sau khi gói trả phí kết thúc'),
      'tl': (public: 'pampubliko', draft: 'draft', free: 'libreng plan', after: 'Pagkatapos ng bayad na plan'),
      'ja': (public: '公開', draft: '下書き', free: '無料プラン', after: '有料プランの終了後'),
      'es': (public: 'públic', draft: 'borrador', free: 'plan gratis', after: 'Cuando termina un plan de pago'),
      'pt': (public: 'públic', draft: 'rascunho', free: 'plano grátis', after: 'Quando um plano pago termina'),
    };
    final oldChoice = RegExp(
        r'\b(?:private|unlisted)\b|แบบส่วนตัว|ไม่แสดงต่อสาธารณะ|非公開|限定公開|'
        r'no listado|não listado|\bprivado\b|riêng tư,|không công khai',
        caseSensitive: false);
    for (final MapEntry(key: code, value: word) in words.entries) {
      String bodyOf(LegalDocument document) => switch (code) {
            'th' => document.body,
            'en' => document.englishBody!,
            _ => postDeeLegalBody(document.englishTitle!, code)!,
          };
      final terms = bodyOf(PostDeeLegalDocuments.termsOfService);
      final privacy = bodyOf(PostDeeLegalDocuments.privacyPolicy);
      List<String> bullets(String body) => body
          .replaceAll('\r\n', '\n')
          .split('\n')
          .where((line) => line.startsWith('- '))
          .toList();
      for (final line in [...bullets(terms), ...bullets(privacy)]) {
        expect(line, isNot(matches(oldChoice)), reason: code);
        if (line.contains('Facebook')) {
          expect(line.toLowerCase(), isNot(contains(word.draft)),
              reason: '$code: $line');
        }
      }
      // A member whose paid plan ended keeps the public audience until they
      // reconnect (memberPostingProvider.ts), so the free plan's own choice
      // of audience is not promised without that exception.
      expect(terms, contains(word.after), reason: code);
      // YouTube; Instagram, Facebook and Threads; TikTok on paid plans.
      final public = bullets(terms)
          .where((line) => line.toLowerCase().contains(word.public))
          .where((line) => line.contains(RegExp('TikTok|YouTube|Threads')))
          .toList();
      expect(public, hasLength(3), reason: code);
      expect(
          public.where((line) =>
              line.contains('TikTok') && line.contains(word.free)),
          hasLength(1),
          reason: code);
    }
  });

  test('Thai and English summaries have matching bullet counts', () {
    int bullets(String text) =>
        text.split('\n').where((line) => line.startsWith('- ')).length;
    for (final document in [
      PostDeeLegalDocuments.privacyPolicy,
      PostDeeLegalDocuments.termsOfService,
    ]) {
      final thai = bullets(document.body);
      expect(bullets(document.englishBody!), thai, reason: document.title);
      // 42 since the Terms summary names account sets and the downgrade lock,
      // 43 since it states the store link page content rule (App Store 1.2),
      // 44 since the privacy summary names the account copy of the AI
      // caption writing style (2026-11-22), 45 since it states when unused
      // uploads are deleted (2026-12-03), 46 since it names TikTok ad
      // measurement on Android (privacy 1.4, 2026-12-11), 50 since it
      // describes reminder channels (2026-12-16).
      expect(thai, inInclusiveRange(25, 50), reason: document.title);
    }
  });

  // Privacy Policy 1.4 (effective 2026-12-11, owner decision 2026-12-10):
  // on Android, after sign-in and the age confirmation, the app may send app
  // events and the advertising ID to TikTok to measure PostDee's ads. Every
  // summary language says so under who receives data, names TikTok but not
  // the SDK, says how to delete the advertising ID, and carries the new date.
  test('every privacy summary discloses TikTok ad measurement (privacy 1.4)',
      () {
    final summaries = {
      'th': (
        PostDeeLegalDocuments.privacyPolicy.body,
        'ผู้ที่ได้รับข้อมูล',
        'รหัสโฆษณา',
        'การตั้งค่า Android',
        '(มีผลตั้งแต่ 24 ธันวาคม 2026)',
      ),
      'en': (
        PostDeeLegalDocuments.privacyPolicy.englishBody!,
        'Who receives your data',
        'advertising ID',
        'Android settings',
        '(effective 24 December 2026)',
      ),
      'vi': (
        postDeeLegalBody('Privacy policy', 'vi')!,
        'Ai nhận dữ liệu của bạn',
        'mã nhận dạng quảng cáo',
        'cài đặt Android',
        'ngày 24 tháng 12 năm 2026',
      ),
      'tl': (
        postDeeLegalBody('Privacy policy', 'tl')!,
        'Sino ang tumatanggap ng data mo',
        'advertising ID',
        'setting ng Android',
        '24 Disyembre 2026',
      ),
      'ja': (
        postDeeLegalBody('Privacy policy', 'ja')!,
        'データの提供先',
        '広告ID',
        'Androidの設定',
        '2026年12月24日',
      ),
      'es': (
        postDeeLegalBody('Privacy policy', 'es')!,
        'Quién recibe tus datos',
        'ID de publicidad',
        'configuración de Android',
        '24 de diciembre de 2026',
      ),
      'pt': (
        postDeeLegalBody('Privacy policy', 'pt')!,
        'Quem recebe seus dados',
        'ID de publicidade',
        'configurações do Android',
        '24 de dezembro de 2026',
      ),
    };
    for (final MapEntry(key: code, value: (body, heading, adId, settings, date))
        in summaries.entries) {
      final text = body.replaceAll('\r\n', '\n');
      final recipients = text.split(heading).last.split('\n\n').first;
      final tiktok = recipients
          .split('\n')
          .where((line) => line.startsWith('- ') && line.contains('TikTok'))
          .where((line) => line.contains(adId))
          .toList();
      expect(tiktok, hasLength(1), reason: code);
      expect(tiktok.single, contains('Android'), reason: code);
      expect(tiktok.single, contains(settings), reason: code);
      expect(text, contains(date), reason: code);
      expect(text, isNot(matches(RegExp(r'JitPack|tiktok-business|com\.github',
          caseSensitive: false))), reason: code);
    }
  });
}
