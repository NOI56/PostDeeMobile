import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';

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
      r'\b(Gemini|ElevenLabs|OpenAI|PostPeer|RevenueCat|Cloudflare|R2|Render|Sentry|Firebase)\b',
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
    expect(
      PostDeeLegalDocuments.termsOfService.body,
      contains(
          'TikTok เลือกส่งเป็นร่างเพื่อแก้ต่อใน TikTok หรือโพสต์ตรงตามตัวเลือกผู้ชมล่าสุดของบัญชี'),
    );
    expect(
      PostDeeLegalDocuments.termsOfService.body,
      contains('ต้องยืนยันสิทธิ์เพลงและข้อกำหนดที่เกี่ยวข้องก่อนส่ง'),
    );
    expect(
      PostDeeLegalDocuments.termsOfService.body,
      contains('Starter ไม่เกิน 14 วัน และ Pro ไม่เกิน 30 วัน'),
    );
  });
}
