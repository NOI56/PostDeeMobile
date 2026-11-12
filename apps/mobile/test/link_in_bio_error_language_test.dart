import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'link_in_bio_english_test.dart' show BioEnglishFixture;
import 'link_in_bio_test_navigation.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const failures = {
    'LINK_IN_BIO_LINK_LIMIT_EXCEEDED': (
      'แพ็กเกจ Starter เปิดใช้ลิงก์ร้านได้สูงสุด 10 ลิงก์ ข้อความจากเซิร์ฟเวอร์',
      'แพ็กเกจนี้เปิดใช้ได้สูงสุด 10 ลิงก์ กรุณาปิดลิงก์ส่วนเกินก่อนเผยแพร่ ข้อมูลเดิมยังอยู่',
      'Your plan allows up to 10 active links. Disable extra links before publishing. Your existing data has been kept.'
    ),
    'LINK_IN_BIO_APPEARANCE_CONFLICT': (
      'private รูปแบบหน้าเว็บเปลี่ยนไป',
      'รูปแบบหน้าเว็บเปลี่ยนไป กรุณาโหลดข้อมูลล่าสุดก่อนเผยแพร่',
      'The website appearance changed. Load the latest version before publishing.'
    ),
    'LINK_IN_BIO_IMAGE_INVALID': (
      'private ระบบรูปหน้าโปรไฟล์ยังไม่พร้อม',
      'รูปที่เลือกไม่พร้อมใช้งาน กรุณาอัปโหลดรูปอีกครั้ง',
      'The selected image is unavailable. Please upload it again.'
    ),
    'LINK_IN_BIO_DRAFT_IMAGES_INVALID': (
      'private ข้อมูลรูปแบบร่างไม่ถูกต้อง',
      'ข้อมูลรูปแบบร่างไม่ถูกต้อง กรุณาเลือกรูปอีกครั้ง',
      'The draft image data is invalid. Please select the image again.'
    ),
    'LINK_IN_BIO_IMAGE_NOT_FOUND': (
      'private ไม่พบรูปภาพ',
      'ไม่พบรูปภาพ กรุณาอัปโหลดรูปอีกครั้ง',
      'The image could not be found. Please upload it again.'
    ),
    // Server validation keeps its guidance instead of the generic fallback.
    'LINK_IN_BIO_INVALID_INPUT': (
      'กรุณาตรวจชื่อร้าน ชื่อหน้าเว็บ และลิงก์ให้ถูกต้อง',
      'กรุณาตรวจชื่อร้าน ชื่อ URL และลิงก์ให้ถูกต้อง แล้วลองเผยแพร่อีกครั้ง',
      'Check the store name, URL name and links, then try publishing again.'
    ),
    'UNKNOWN_NEW_CODE': (
      'private คำตอบที่ยังไม่รองรับ',
      'เผยแพร่หน้าโปรไฟล์ไม่สำเร็จ กรุณาลองใหม่',
      'Could not publish the website. Please try again.'
    ),
  };
  for (final language in ['en', 'th']) {
    for (final entry in failures.entries) {
      testWidgets('store publish ${entry.key} uses $language notice',
          (tester) async {
        final fixture = BioEnglishFixture(locale: Locale(language));
        addTearDown(fixture.dispose);
        fixture.drafts.value = const LinkInBioDraft(
          storeName: 'My shop ร้านของฉัน',
          slug: 'my-shop',
          autoUpdateFromScheduledPosts: false,
          enabledLinkIds: {'shop'},
          customLinks: [
            LinkInBioCustomLink(
                id: 'shop',
                title: 'My link ลิงก์ของฉัน',
                url: 'https://example.com')
          ],
        );
        fixture.publishError = ApiException(entry.value.$1,
            code: entry.key,
            statusCode: entry.key == 'LINK_IN_BIO_IMAGE_NOT_FOUND' ? 404 : 400);
        await fixture.mount(tester);
        await tapBioControl(tester, 'link-in-bio-review');
        await tapBioControl(tester, 'link-in-bio-publish');
        await tester.pumpAndSettle();
        expect(find.text(language == 'th' ? entry.value.$2 : entry.value.$3),
            findsOneWidget);
        expect(find.textContaining('private'), findsNothing);
        expect(fixture.drafts.value!.storeName, 'My shop ร้านของฉัน');
        expect(fixture.drafts.value!.customLinks.single.title,
            'My link ลิงก์ของฉัน');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
