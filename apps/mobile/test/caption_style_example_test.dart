import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/models/caption_writing_style.dart';

void main() {
  group('cleanCaptionStyleExample', () {
    test('drops hashtags, links, emails, phones and chat ids', () {
      for (final entry in const {
        'ของดีบอกต่อ #รีวิว #ของดี': 'ของดีบอกต่อ',
        'ข้อความจาก AI\n\n#review': 'ข้อความจาก AI',
        'สั่งได้ที่ https://shopee.co.th/abc?x=1 นะคะ': 'สั่งได้ที่ นะคะ',
        'ดูเพิ่มที่ www.example.com': 'ดูเพิ่มที่',
        'ร้านเรา shopee.co.th/myshop': 'ร้านเรา',
        'ติดต่อ hello@shop.com ได้เลย': 'ติดต่อ ได้เลย',
        'โทร 081-234-5678 หรือ +66 81 234 5678': 'โทร หรือ',
        'โทร 0812345678': 'โทร',
        'แอดไลน์ @myshop เลย': 'แอด เลย',
        'ทักไลน์ไอดี: shop_01 ได้ค่ะ': 'ทัก ได้ค่ะ',
        'Line: myshop123': '',
        'LINE ID: my.shop': '',
        'ฝากกดติดตาม @creator ด้วยนะ': 'ฝากกดติดตาม ด้วยนะ',
        'บรรทัดแรก\n#tag1 #tag2\nบรรทัดสาม': 'บรรทัดแรก\n\nบรรทัดสาม',
      }.entries) {
        expect(cleanCaptionStyleExample(entry.key), entry.value,
            reason: entry.key);
      }
    });

    test('keeps prices, counts and ordinary words', () {
      for (final text in const [
        'ราคา 199 บาท ส่งฟรี',
        '2 ชิ้น 350 คุ้มมาก',
        'Online shopping is fun',
        'ลด 50% วันนี้วันเดียว',
        'ไลน์สินค้าใหม่มาแล้ว',
        'ตัวที่ 1 จาก 3 สี',
      ]) {
        expect(cleanCaptionStyleExample(text), text, reason: text);
      }
    });

    test('is safe to repeat and leaves nothing when only contacts remain', () {
      const text = 'ส่งไว #fast\n\n\nโทร 0812345678 www.shop.com';
      final once = cleanCaptionStyleExample(text);
      expect(cleanCaptionStyleExample(once), once);
      expect(cleanCaptionStyleExample('#a #b https://x.co'), isEmpty);
    });

    test('stored and sent examples are cleaned too', () {
      final style = CaptionWritingStyle.fromJson({
        'examples': ['เขียนเอง #tag', '#only', 'สั้น ๆ www.a.com'],
      });
      expect(style.examples, ['เขียนเอง', 'สั้น ๆ']);
      expect(style.toJson()['examples'], ['เขียนเอง', 'สั้น ๆ']);
      final learned = const CaptionWritingStyleProfile()
          .withLearnedCaption('แก้เองค่ะ 0812345678 #ป้าย');
      expect(learned.style.examples, ['แก้เองค่ะ']);
    });
  });

  group('isMeaningfulCaptionStyleEdit', () {
    const ai = 'ผ้าเนื้อนุ่ม ใส่สบาย ราคา 199 บาท\n\n#แฟชั่น';

    test('ignores numbers, hashtags, links, spacing and punctuation', () {
      for (final edited in const [
        ai,
        'ผ้าเนื้อนุ่ม ใส่สบาย ราคา 159 บาท\n\n#แฟชั่น',
        'ผ้าเนื้อนุ่ม ใส่สบาย ราคา 199 บาท #ของดี #ลดราคา',
        'ผ้าเนื้อนุ่ม  ใส่สบาย!!  ราคา 199 บาท',
        'ผ้าเนื้อนุ่ม ใส่สบาย ราคา 199 บาท https://shopee.co.th/x',
      ]) {
        expect(isMeaningfulCaptionStyleEdit(ai, edited), isFalse,
            reason: edited);
      }
    });

    test('ignores a typo fix but learns real rewording', () {
      expect(
          isMeaningfulCaptionStyleEdit(
              ai, 'ผ้าเนื้อนุ่มม ใส่สบาย ราคา 199 บาท'),
          isFalse);
      expect(
          isMeaningfulCaptionStyleEdit(
              ai, 'ผ้าเนื้อนุ่ม ใส่สบายนะคะ ราคา 199 บาท'),
          isTrue);
      expect(
          isMeaningfulCaptionStyleEdit(
              ai, 'ตัวนี้แม่ค้าใส่เองทุกวันเลยค่ะ นุ่มจริงไม่จกตา'),
          isTrue);
    });

    test('never learns an empty caption', () {
      expect(isMeaningfulCaptionStyleEdit(ai, ''), isFalse);
      expect(isMeaningfulCaptionStyleEdit(ai, '#แฟชั่น'), isFalse);
    });

    test('measures the edit as letters changed', () {
      expect(captionStyleEditSize('สวยมาก', 'สวยมาก'), 0);
      expect(captionStyleEditSize('สวยมาก', 'สวยมากนะคะ'), 4);
      expect(captionStyleEditSize('Nice', 'nice!'), 0);
    });
  });

  group('withAddedExample', () {
    test('adds a pasted caption first even while learning is off', () {
      const profile = CaptionWritingStyleProfile(
        rememberEdits: false,
        style: CaptionWritingStyle(
            tone: CaptionWritingTone.friendly, examples: ['เดิม']),
      );
      final added = profile.withAddedExample('  ของฉันเอง #tag  ');
      expect(added.style.examples, ['ของฉันเอง', 'เดิม']);
      expect(added.rememberEdits, isFalse);
      expect(added.style.tone, CaptionWritingTone.friendly);
    });
  });

  group('pinned examples', () {
    const three = CaptionWritingStyle(
        examples: ['หนึ่ง', 'สอง', 'สาม'], pinnedExamples: ['สาม']);

    test('a new example pushes out the oldest unpinned one', () {
      expect(three.withNewExample('ใหม่').examples, ['ใหม่', 'หนึ่ง', 'สาม']);
      expect(three.withNewExample('ใหม่').pinnedExamples, ['สาม']);
    });

    test('three pinned examples leave no room', () {
      final allPinned = three.withPinned('หนึ่ง', true).withPinned('สอง', true);
      expect(allPinned.pinnedExamples, ['หนึ่ง', 'สอง', 'สาม']);
      expect(allPinned.withNewExample('ใหม่').examples, ['หนึ่ง', 'สอง', 'สาม']);
      final profile = CaptionWritingStyleProfile(style: allPinned);
      expect(profile.withLearnedCaption('ใหม่').sameContentAs(profile), isTrue);
    });

    test('pins follow their example and stay a subset', () {
      expect(three.withPinned('สาม', false).pinnedExamples, isEmpty);
      final profile = CaptionWritingStyleProfile(style: three);
      expect(profile.withoutExample('สาม').style.pinnedExamples, isEmpty);
      expect(
          const CaptionWritingStyle(examples: ['หนึ่ง'])
              .copyWith(pinnedExamples: ['ไม่มี', 'หนึ่ง'])
              .pinnedExamples,
          ['หนึ่ง']);
      // Re-adding a pinned example moves it first and keeps its pin.
      expect(three.withNewExample('สาม').examples, ['สาม', 'หนึ่ง', 'สอง']);
      expect(three.withNewExample('สาม').pinnedExamples, ['สาม']);
    });

    test('pins are stored but never sent with a caption request', () {
      expect(three.toJson().containsKey('pinnedExamples'), isFalse);
      expect(three.toStoredJson()['pinnedExamples'], ['สาม']);
      final restored = CaptionWritingStyleProfile.fromJson(
          CaptionWritingStyleProfile(style: three).toJson());
      expect(restored.style.pinnedExamples, ['สาม']);
      expect(restored.forGeneration.toJson()['examples'],
          ['หนึ่ง', 'สอง', 'สาม']);
    });
  });

  test('an edit late in a long caption still counts', () {
    final start = 'ก' * 1500;
    expect(captionStyleEditSize('$start จบแบบเดิม', '$start ปิดท้ายแบบฉันเองค่ะ'),
        greaterThanOrEqualTo(minCaptionStyleEditLetters));
    expect(captionStyleEditSize('$start จบ', '$start จบ'), 0);
  });

  test('a slot is one account set and one caption language', () {
    const slot = CaptionStyleSlot(accountSet: 2, captionLanguage: 'th');
    expect(slot, const CaptionStyleSlot(accountSet: 2, captionLanguage: 'th'));
    expect(slot == CaptionStyleSlot.initial, isFalse);
    expect(CaptionStyleSlot.initial.key, '1|auto');
    expect({slot: 1}[const CaptionStyleSlot(accountSet: 2, captionLanguage: 'th')],
        1);
  });
}
