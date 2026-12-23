import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import 'legal_document_body.dart';
import 'postdee_legal_translations.dart';

class LegalDocument {
  const LegalDocument({
    required this.title,
    required this.body,
    this.englishTitle,
    this.englishBody,
  });

  final String title;
  final String body;
  final String? englishTitle;
  final String? englishBody;
}

/// In-app summaries of the Privacy Policy and Terms. The full documents are
/// docs/PRIVACY_POLICY*.md and docs/TERMS_OF_SERVICE*.md, published by the API
/// at https://postdee.link/privacy and /terms (Thai) and their /en versions;
/// keep the effective date in the last line of each summary in step with them.
class PostDeeLegalDocuments {
  const PostDeeLegalDocuments._();

  static const privacyPolicy = LegalDocument(
    title: 'นโยบายความเป็นส่วนตัว',
    body: 'นโยบายฉบับย่อนี้สรุปว่า PostDee ใช้ข้อมูลอะไร เพื่ออะไร และส่งให้ใคร '
        'เมื่อคุณเลือกวิดีโอ สร้างแคปชั่นด้วย AI เชื่อมบัญชีโซเชียล โพสต์หรือตั้งเวลา '
        'ติดต่อทีมงาน และจัดการแพ็กเกจ\n\n'
        'ข้อมูลที่เราเก็บ\n'
        '- บัญชีและอีเมลที่ใช้เข้าสู่ระบบผ่านระบบเข้าสู่ระบบของ Google: รหัสผู้ใช้ ชื่อที่แสดง รูปโปรไฟล์ และสถานะยืนยันอีเมลและหมายเลขโทรศัพท์ ส่วนหมายเลขโทรศัพท์และรหัส OTP จัดการผ่านระบบเข้าสู่ระบบของ Google\n'
        '- เวลาที่คุณยืนยันว่ามีอายุถึงเกณฑ์ใช้บริการ เราไม่เก็บวันเกิด\n'
        '- วิดีโอและแคปชั่นที่คุณอัปโหลดเพื่อโพสต์หรือตั้งเวลา รวมถึงเสียงหรือภาพนิ่งที่คัดจากวิดีโอ แฮชแท็ก เทมเพลต หน้าปก และการตั้งค่าลายน้ำ\n'
        '- ข้อมูลการโพสต์: แพลตฟอร์มและรูปแบบที่เลือก วันเวลา สถานะคิว และผลสำเร็จหรือข้อผิดพลาด\n'
        '- บัญชีโซเชียลที่เชื่อม: ชื่อแพลตฟอร์ม ชื่อบัญชีที่แสดง รหัสบัญชี รหัสการเชื่อมต่อที่ผู้ให้บริการเชื่อมต่อโซเชียลภายนอกออกให้ ชุดบัญชีที่แต่ละบัญชีอยู่ และชื่อชุดที่คุณตั้ง โดย PostDee ไม่เก็บรหัสผ่านบัญชีโซเชียล\n'
        '- ช่องทางแจ้งเตือน (เมื่อเปิดใช้): ชื่อที่คุณตั้งและชนิดของช่องทาง (บัญชี Instagram ส่วนตัว โปรไฟล์ Facebook หรือกลุ่ม Facebook) เวลาที่ส่งการแจ้งเตือน คำตอบของคุณว่าโพสต์แล้วหรือยังไม่ได้โพสต์และเวลาที่ตอบ รวมถึงรายการความสามารถของแอปบนอุปกรณ์ เช่น ทำโพสต์แจ้งเตือนให้เสร็จได้หรือไม่\n'
        '- แพ็กเกจและการซื้อ: แพ็กเกจ สถานะสมาชิก วันสิ้นสุดรอบ และเหตุการณ์การซื้อจาก App Store หรือ Google Play รวมถึงเครดิตโพสต์และเครดิตแคปชั่น AI ที่ใช้ PostDee ไม่ได้รับข้อมูลบัตรชำระเงินโดยตรง\n'
        '- ข้อความ สติกเกอร์ และรูปภาพที่คุณส่งในแชตช่วยเหลือ (ระบบลบข้อมูลแฝงในรูป เช่น ตำแหน่ง GPS ก่อนเก็บ) คำตอบจากทีมงาน และสถานะการสนทนา รวมถึงรหัสอุปกรณ์สำหรับส่งการแจ้งเตือน ชนิดอุปกรณ์ และภาษาของแอปเมื่อคุณอนุญาตการแจ้งเตือน\n'
        '- ข้อมูลการวัดการใช้งานและรายงานข้อผิดพลาด เช่น การเข้าสู่ระบบ การเลือกวิดีโอ ผลการโพสต์ และข้อผิดพลาดของแอป เหตุการณ์ที่แอปกำหนดเองไม่แนบเนื้อหาวิดีโอ แคปชั่น หรืออีเมล เมื่อบริการของ Google เปิดใช้ในแอป ส่วนนี้ทำงานอัตโนมัติและยังไม่มีสวิตช์ปิดแยกในแอป\n'
        '- สไตล์การเขียนแคปชั่น AI: ตัวเลือกน้ำเสียง ความยาว และอีโมจิ พร้อมตัวอย่างแคปชั่นไม่เกิน 3 ข้อความต่อชุดบัญชีและภาษาแคปชั่น ที่จำจากแคปชั่น AI ที่คุณแก้หรือที่คุณเพิ่มเอง เก็บกับบัญชี PostDee ของคุณเพื่อใช้ได้ทุกเครื่อง แอปตัดแฮชแท็ก ลิงก์ อีเมล และเบอร์โทรออกก่อนเก็บ ส่งตัวอย่างให้ผู้ให้บริการ AI ภายนอกพร้อมคำขอสร้างแคปชั่นเมื่อเปิดการจำไว้ ลบได้ในหน้าสไตล์การเขียน และถูกลบเมื่อคุณลบบัญชี แอปยังนับว่าคุณแก้แคปชั่น AI มากน้อยแค่ไหนโดยไม่ส่งข้อความแคปชั่น\n'
        '- IP address และข้อมูลคำขอที่จำเป็นต่อการจำกัดอัตราคำขอ ความปลอดภัย และการแก้ปัญหา\n\n'
        'ฉบับร่างในเครื่อง\n'
        '- เมื่อกดบันทึกร่าง แอปคัดลอกวิดีโอ หน้าปก และข้อมูลร่างไว้ในพื้นที่ของแอป แยกตามบัญชีที่เข้าสู่ระบบ\n'
        '- การบันทึกร่างไม่อัปโหลดไปยังเซิร์ฟเวอร์ของ PostDee ไม่ส่งไปแพลตฟอร์ม ไม่เข้าคิว และไม่ใช้โควตาโพสต์\n'
        '- ร่างไม่ซิงก์ข้ามอุปกรณ์ แต่อาจรวมอยู่ในข้อมูลสำรองของระบบปฏิบัติการตามการตั้งค่า: บน iOS อาจรวมอยู่ใน backup ของเครื่องหรือ iCloud ส่วนแอป Android ปิดการสำรองข้อมูลแอปไว้\n'
        '- แอปเก็บภาพตัวอย่างขนาดเล็กของโพสต์และร่าง (ทำจากหน้าปกหรือเฟรมในคลิป) ไว้ในพื้นที่ของแอปบนเครื่องนี้ แยกตามบัญชี เพื่อให้รายการแสดงภาพได้ทันทีโดยไม่ต้องโหลดคลิปใหม่ ภาพบนเครื่องใช้กฎสำรองข้อมูลเดียวกับร่าง และถูกลบเมื่อคุณลบบัญชีในแอป เมื่อคุณยืนยันส่งโพสต์ แอปจะอัปโหลดภาพตัวอย่างขนาดเล็กของโพสต์นั้น (ประมาณ 288x512 พิกเซล) ไปเก็บกับโพสต์ด้วย ดูหัวข้อการเก็บและการลบข้อมูล ส่วนภาพของร่างไม่ถูกส่งไปที่ใด\n'
        '- แอปพยายามลบร่างหลัง PostDee รับโพสต์เข้าคิวส่ง หากขั้นตอนก่อนรับเข้าคิวล้มเหลวจะเก็บร่างไว้ และหากลบไฟล์ไม่สำเร็จแอปจะแจ้งเตือนว่าไฟล์อาจยังอยู่\n'
        '- ในช่วงที่โพสต์ตรงไป TikTok ปิดอยู่ แอปส่งคลิปเป็นร่างเข้า TikTok แทน ซึ่งไม่ใช่ฉบับร่างในเครื่อง เมื่อยืนยันแล้วระบบจะอัปโหลด เข้าคิว ใช้โควตา และส่งข้อมูลตามคำสั่ง\n\n'
        'การใช้ข้อมูล\n'
        '- ให้คุณเข้าสู่ระบบ ตรวจสิทธิแพ็กเกจ และป้องกันการเข้าถึงโดยไม่ได้รับอนุญาต\n'
        '- อัปโหลดวิดีโอ โพสต์และตั้งเวลาไปยังแพลตฟอร์มที่คุณเลือก ติดตามผล และแจ้งผลการส่ง\n'
        '- แจ้งเตือนให้คุณโพสต์ลงช่องทางแจ้งเตือนเองเมื่อถึงเวลา ส่งคลิปและแคปชั่นไปยังแอปในเครื่อง และบันทึกคำตอบของคุณ (เมื่อเปิดใช้)\n'
        '- สร้างแคปชั่นด้วย AI จากคลิปที่คุณเลือก และแสดงเทมเพลต ปฏิทิน โควตา และสถานะการส่ง\n'
        '- ตอบคำถามผ่านแชตช่วยเหลือ แจ้งประกาศสถานะบริการ และจัดการการซื้อ การกู้คืนสิทธิ และการต่ออายุหรือยกเลิกแพ็กเกจ\n'
        '- วัดความเสถียรของแอป ตรวจจับข้อผิดพลาด จำกัดอัตราคำขอ รักษาความปลอดภัย และดำเนินการตามคำขอลบบัญชี\n\n'
        'AI และผู้ให้บริการภายนอก\n'
        '- เมื่อคุณใช้ตัวช่วยแคปชั่น AI เสียงจากคลิปและภาพนิ่งที่คัดจากคลิปจะถูกส่งไปยังผู้ให้บริการ AI ภายนอก ซึ่งรวมถึง Google เพื่อช่วยสร้างแคปชั่น แฮชแท็ก และ hook ในโหมด Smart เมื่อเปิดใช้ อาจส่งวิดีโอตัวอย่างของคลิปด้วย\n'
        '- เสียงจากคลิปอาจถูกส่งไปยังผู้ให้บริการถอดเสียงภายนอก เพื่อถอดเสียงเป็นข้อความเป็นทางสำรองในการสร้างแคปชั่น\n'
        '- ผู้ช่วยตอบแชตอัตโนมัติ ปิดไว้เป็นค่าเริ่มต้น หากทีมงานเปิดใช้ ข้อความล่าสุดในแชตช่วยเหลือสูงสุด 20 ข้อความ แพ็กเกจของคุณ สถานะโพสต์ล่าสุด 5 รายการ และประกาศสถานะบริการที่เปิดอยู่ อาจถูกส่งไปยังผู้ให้บริการ AI ภายนอกเพื่อร่างคำตอบ ระบบแทนที่อีเมล เบอร์โทรรูปแบบไทย และตัวเลขยาวในข้อความก่อนส่ง แต่ข้อความอื่นที่คุณพิมพ์จะถูกส่งตามที่พิมพ์ รูปภาพในแชตไม่ถูกส่งไปยังผู้ให้บริการนี้\n'
        '- ผลลัพธ์ AI อาจไม่ถูกต้อง ไม่ครบถ้วน หรือไม่เหมาะกับบริบท ควรตรวจก่อนนำไปใช้หรือเผยแพร่ทุกครั้ง\n\n'
        'ผู้ที่ได้รับข้อมูล\n'
        '- Google: ระบบเข้าสู่ระบบ การวัดการใช้งาน รายงานข้อผิดพลาด และการแจ้งเตือน ส่วนผู้ให้บริการรายงานข้อผิดพลาดภายนอก (เมื่อเปิดใช้) ได้รับเฉพาะรายงานข้อผิดพลาดทางเทคนิคที่คัดกรองแล้ว ไม่รวมข้อมูลระบุตัวตนหรือภาพหน้าจอ\n'
        '- ผู้ให้บริการเซิร์ฟเวอร์และฐานข้อมูลในสิงคโปร์ และผู้ให้บริการพื้นที่เก็บไฟล์บนคลาวด์สำหรับวิดีโอที่อัปโหลด ผู้ให้บริการรายอื่นอาจประมวลผลข้อมูลในประเทศอื่นและเก็บข้อมูลตามข้อกำหนดของตน ขอรายชื่อผู้ให้บริการปัจจุบันได้ทางอีเมล postdee.support@gmail.com\n'
        '- ผู้ให้บริการเชื่อมต่อโซเชียลภายนอกได้รับวิดีโอ แคปชั่น หน้าปก เวลาโพสต์ และการตั้งค่ารายแพลตฟอร์ม เพื่อส่งไปยัง TikTok, YouTube, Instagram, Facebook หรือ Threads ตามที่คุณเลือก\n'
        '- โพสต์ไปยังช่องทางแจ้งเตือน (เมื่อเปิดใช้) ไม่ถูกส่งให้ผู้ให้บริการเชื่อมต่อโซเชียลภายนอก หรือไปยัง Instagram หรือ Facebook คุณเป็นผู้โพสต์เองในแอปนั้น\n'
        '- ผู้ให้บริการจัดการสถานะสมาชิกและการซื้อ, App Store และ Google Play สำหรับการซื้อและการกู้คืนสิทธิ\n'
        '- บน Android หลังคุณเข้าสู่ระบบและยืนยันอายุแล้ว แอปอาจส่งเหตุการณ์ของแอป (การติดตั้ง การเปิดแอป การสมัคร และการซื้อพร้อมสินค้าและราคา) และรหัสโฆษณาของอุปกรณ์ให้ TikTok เพื่อวัดผลโฆษณาของ PostDee โดย TikTok ใช้ข้อมูลนี้ตามข้อกำหนดของตน แอปไม่ส่งชื่อ อีเมล เบอร์โทร วิดีโอ หรือแคปชั่นของคุณ และคุณลบรหัสโฆษณาได้ในการตั้งค่า Android\n'
        '- ไม่ขายข้อมูลส่วนบุคคลให้บุคคลที่สาม แต่อาจเปิดเผยข้อมูลเมื่อจำเป็นเพื่อปฏิบัติตามกฎหมายหรือคำสั่งที่ชอบด้วยกฎหมาย ป้องกันความเสียหาย หรือบังคับใช้ข้อกำหนดการใช้บริการ\n\n'
        'การเก็บและการลบข้อมูล\n'
        '- ข้อมูลบัญชี โพสต์ การเชื่อมต่อ แพ็กเกจ และโควตาเก็บไว้ตราบเท่าที่บัญชียังใช้งานหรือเท่าที่จำเป็นต่อบริการ ส่วนข้อความแชตช่วยเหลือเก็บไว้ตราบเท่าที่บัญชียังใช้งานและถูกลบพร้อมบัญชี รูปภาพในแชตถูกลบเมื่อครบ 30 วันหลังส่ง หรือเมื่อลบบัญชี\n'
        '- วิดีโอและหน้าปกที่อัปโหลดเก็บไว้ที่ผู้ให้บริการพื้นที่เก็บไฟล์บนคลาวด์เพื่อใช้กับ AI และการโพสต์ ระบบลบไฟล์วิดีโอและหน้าปกของโพสต์อัตโนมัติประมาณ 7 วันหลังโพสต์เสร็จสิ้น ไม่ว่าจะสำเร็จ สำเร็จบางช่องทาง หรือไม่สำเร็จ ส่วนรายละเอียดโพสต์ เช่น แคปชั่นและผลการส่ง ยังเก็บไว้ตามข้อด้านบน\n'
        '- ไฟล์ที่อัปโหลดแล้วแต่ไม่มีโพสต์ใดใช้ (เช่น คลิปที่ไม่ได้ส่งเป็นโพสต์ หรือไฟล์ที่อัปโหลดไว้สร้างแคปชั่น AI) ระบบลบอัตโนมัติไม่เกินประมาณ 8 วันหลังอัปโหลดเสร็จ\n'
        '- ภาพตัวอย่างขนาดเล็กของโพสต์ (ประมาณ 288x512 พิกเซล) เก็บไว้ที่ผู้ให้บริการพื้นที่เก็บไฟล์บนคลาวด์เดียวกัน เพื่อให้โพสต์ยังแสดงภาพได้ในทุกเครื่องหลังลบวิดีโอและหน้าปกแล้ว ภาพนี้ใช้แสดงในแอปเท่านั้น ไม่ถูกส่งไปยังแพลตฟอร์มโซเชียล และเก็บไว้จนกว่าบัญชีจะถูกลบ\n'
        '- เมื่อคุณเปิดโพสต์แจ้งเตือนในแอป Android (เมื่อเปิดใช้) แอปดาวน์โหลดคลิปมาเก็บในพื้นที่ของแอปชั่วคราว คัดลอกแคปชั่นไปที่คลิปบอร์ดเมื่อคุณกด และตรวจในเครื่องเท่านั้นว่ามีแอป Instagram, Facebook หรือ Facebook Lite หรือไม่ โดยไม่ส่งผลการตรวจไปที่ใด หากส่งคลิปเข้าแอปปลายทางโดยตรงไม่ได้ แอปจะบันทึกสำเนาไว้ในคลังรูปของเครื่อง (โฟลเดอร์ Movies/PostDee) ซึ่งอยู่จนกว่าคุณจะลบเอง\n'
        '- คุณลบบัญชีได้เองในแอป หรือขอให้เราลบให้ (ดูหัวข้อสิทธิของคุณ) เมื่อลบสำเร็จ ระบบจะยกเลิกโพสต์ในคิว ตัดการเชื่อมต่อโซเชียล ลบวิดีโอและข้อมูลของคุณในระบบ (ยกเว้นบันทึกในข้อถัดไป) และลบบัญชีเข้าสู่ระบบเป็นลำดับสุดท้าย\n'
        '- หลังลบบัญชี ระบบเก็บรหัสบัญชีภายในและเวลาที่ยืนยันการลบไว้เป็นหลักฐาน และเมื่อทีมงานลบตามคำขอทางอีเมล จะเก็บผู้ดำเนินการ เหตุผล และผลการลบด้วย บันทึกเหล่านี้ไม่มีอีเมล ชื่อ หรือเนื้อหาของคุณ เมื่อสมาชิกแพ็กเกจฟรียืนยันหมายเลขโทรศัพท์ ระบบเก็บรหัสทางเดียวที่คำนวณจากหมายเลขนั้น (ไม่ใช่ตัวหมายเลข) พร้อมวันที่ของเครดิตฟรีต้อนรับ รหัสนี้ยังเก็บไว้หลังลบบัญชีโดยไม่เชื่อมกับบัญชีที่ลบแล้ว เพื่อไม่ให้หมายเลขเดียวกันรับเครดิตฟรีซ้ำเท่านั้น และเก็บไว้ตราบเท่าที่ยังมีเครดิตฟรีต้อนรับให้\n'
        '- การลบบัญชีไม่ยกเลิกสมาชิกใน App Store หรือ Google Play ต้องจัดการสมาชิกในร้านค้าแยกต่างหาก\n\n'
        'สิทธิของคุณ\n'
        '- เลือกได้ว่าจะให้แอปเข้าถึงคลังรูปภาพและอนุญาตการแจ้งเตือนหรือไม่ แก้ไขข้อมูลร่างโปรไฟล์ในแอป และตัดการเชื่อมต่อบัญชีโซเชียลที่รองรับ\n'
        '- ส่งคำขอเข้าถึงหรือแก้ไขข้อมูลส่วนบุคคล หรือคำขออื่นเกี่ยวกับข้อมูลของคุณ ทางอีเมล postdee.support@gmail.com ขณะนี้ยังไม่มีขั้นตอนในแอปสำหรับคำขอเหล่านี้\n'
        '- คุณลบบัญชีได้เองในแอปที่แท็บ บัญชี แล้วกด ลบบัญชี เพื่อลบข้อมูลที่เก็บไว้ในระบบของ PostDee (อาจต้องเข้าสู่ระบบใหม่) หรือขอลบโดยไม่ต้องใช้แอปที่ https://postdee.link/account-deletion หรือทางอีเมล postdee.support@gmail.com การลบนี้อาจไม่ลบไฟล์เฉพาะเครื่องหรือสำเนาในระบบสำรองข้อมูล จึงควรลบร่างหรือล้างข้อมูลแอปแยกต่างหาก\n'
        '- ลบฉบับร่างแต่ละรายการได้จากหน้าร่าง และล้างข้อมูลเฉพาะเครื่องด้วยการล้างข้อมูลแอปหรือลบแอป\n'
        '- ไม่มีระบบใดรับประกันความปลอดภัยได้ทั้งหมด หากสงสัยว่าบัญชีถูกเข้าถึงโดยไม่ได้รับอนุญาต โปรดแจ้ง postdee.support@gmail.com\n'
        '- ร้องเรียนได้ที่สำนักงานคณะกรรมการคุ้มครองข้อมูลส่วนบุคคล (สคส.) ในประเทศไทย หรือหน่วยงานกำกับดูแลข้อมูลส่วนบุคคลของประเทศที่คุณอาศัยอยู่\n\n'
        'อายุและประเทศที่ให้บริการ\n'
        '- PostDee ให้บริการเฉพาะผู้ที่บรรลุนิติภาวะตามกฎหมายของประเทศที่อาศัยอยู่และมีอายุไม่ต่ำกว่า 18 ปี (ในประเทศไทยคือ 20 ปีบริบูรณ์) และเปิดให้บริการเฉพาะในประเทศไทย ประเทศสมาชิกอาเซียนอื่น ออสเตรเลีย นิวซีแลนด์ สหรัฐอาหรับเอมิเรตส์ กาตาร์ คูเวต ศรีลังกา ญี่ปุ่น ฮ่องกง บาฮามาส หมู่เกาะโซโลมอน วานูอาตู สหพันธรัฐไมโครนีเซีย ปาปัวนิวกินี เบลีซ เม็กซิโก โคลอมเบีย ชิลี สาธารณรัฐโดมินิกัน ปานามา กัวเตมาลา ฮอนดูรัส เอลซัลวาดอร์ โบลิเวีย ปารากวัย เอกวาดอร์ นิการากัว บราซิล ฟิจิ ตองกา ซามัว มัลดีฟส์ ตรินิแดดและโตเบโก เบอร์มิวดา หมู่เกาะเคย์แมน เซนต์คิตส์และเนวิส โดมินิกา หมู่เกาะเติกส์และหมู่เกาะเคคอส แอนติกาและบาร์บูดา เซนต์ลูเซีย หมู่เกาะบริติชเวอร์จิน และเกรเนดา โดยต้องเป็นประเทศที่ดาวน์โหลดแอปได้จาก App Store หรือ Google Play เราไม่ตั้งใจเก็บข้อมูลของผู้เยาว์ หากพบว่าผู้เยาว์ใช้บริการ โปรดแจ้งทางอีเมล\n\n'
        'การเปลี่ยนแปลง\n'
        '- เราอาจแก้ไขนโยบายนี้เมื่อฟีเจอร์ ผู้ให้บริการ หรือกฎหมายเปลี่ยน และจะแจ้งตามสมควรเมื่อมีการเปลี่ยนแปลงสาระสำคัญ\n\n'
        'ติดต่อ: postdee.support@gmail.com\n\n'
        'ฉบับเต็ม: https://postdee.link/privacy (มีผลตั้งแต่ 24 ธันวาคม 2026)',
    englishTitle: 'Privacy policy',
    englishBody:
        'This short policy explains what information PostDee uses, why, and who receives it when you choose videos, write captions with AI, connect social accounts, publish or schedule posts, contact the team and manage your plan.\n\n'
        'What we collect\n'
        '- The account and email address you use to sign in through Google\'s sign-in service: your user ID, display name, profile photo, and whether your email address and phone number are verified. Your phone number and one-time codes are handled by Google\'s sign-in service.\n'
        '- The time you confirmed that you meet the age requirement. We do not collect your date of birth.\n'
        '- Videos and captions you upload for publishing or scheduling, including audio or still frames taken from the video, hashtags, templates, cover images and watermark settings\n'
        '- Post details: the platforms and delivery modes you choose, dates and times, queue status, and success or error results\n'
        '- Connected social accounts: the platform, the account\'s display name, account IDs, the connection ID issued by the external social connection provider, the account set each account is in and the names you give your sets. PostDee does not store social account passwords.\n'
        '- Reminder channels (when turned on): the name you give the channel and its kind (Instagram personal account, Facebook profile or Facebook group), the time a reminder was sent, your answer that you posted or did not post and the time you answered, and the list of features the app on your device supports, such as whether it can finish a reminder post\n'
        '- Plans and purchases: your plan, membership status, period end date and purchase events from the App Store or Google Play, plus the post credits and AI caption credits you use. PostDee does not receive payment card details directly.\n'
        '- Messages, stickers and pictures you send in the support chat (extra data in a picture, such as its GPS location, is removed before it is stored), replies from the team and the conversation status, plus a device code used to send you notifications, your device platform and app language when you allow notifications\n'
        '- Usage measurement and error reports, such as sign-in, video selection, post results and app errors. Events the app defines itself do not include video content, captions or email addresses. When Google\'s services are on in the app, this runs automatically and the app has no separate switch to turn it off yet.\n'
        '- AI caption writing style: your tone, length and emoji choices, and up to 3 example captions per account set and caption language, learned from AI captions you edit or added by you. They are kept with your PostDee account so every phone can use them. The app removes hashtags, links, email addresses and phone numbers before saving them, sends the examples to the external AI provider with caption requests while remembering is on, lets you delete them on the writing style screen, and deletes them when you delete your account. The app also counts how much you edit AI captions, without sending the caption text.\n'
        '- Your IP address and request details needed to limit excessive requests, for security and for troubleshooting\n\n'
        'Drafts on this device\n'
        '- When you save a draft, the app copies the video, cover image and draft details into its own storage, separately for each signed-in account.\n'
        '- Saving a draft does not upload it to PostDee\'s servers, send it to a platform, add it to the queue or use any post quota.\n'
        '- Drafts do not sync across devices, but may be included in operating system backups depending on your settings: on iOS they may be part of a device or iCloud backup, while the Android app turns app backup off.\n'
        '- The app keeps small preview images of your posts and drafts (made from the cover or a frame of the clip) in its storage on this device, separated by account, so lists show them at once without loading the clip again. Images on this device follow the same backup rules as drafts and are deleted when you delete your account in the app. When you confirm a post, the app also uploads a small preview image of that post (about 288x512 pixels) to keep with the post; see Keeping and deleting data. Draft images are not sent anywhere.\n'
        '- The app tries to delete a draft after PostDee accepts the post into the sending queue. If a step fails before the post is accepted into the queue, the draft is kept. If a file cannot be deleted, the app warns you that it may still be on the device.\n'
        '- While direct posting to TikTok is turned off, the app sends the clip to TikTok as a draft instead. This is not a local draft. Once you confirm, the video is uploaded, queued, uses quota and is sent as you instructed.\n\n'
        'How we use your data\n'
        '- To sign you in, check your plan entitlements and prevent unauthorized access\n'
        '- To upload your videos, publish and schedule posts to the platforms you choose, track them and tell you the delivery results\n'
        '- To remind you to post to your reminder channels yourself when it is time, hand the clip and caption to the app on your device, and record your answer (when turned on)\n'
        '- To write captions with AI from the clips you choose, and show templates, the calendar, quotas and delivery status\n'
        '- To answer questions in the support chat, show service status notices, and handle purchases, restores, renewals and cancellations\n'
        '- To measure app stability, detect errors, limit excessive requests, keep the service secure and handle account deletion requests\n\n'
        'AI and outside providers\n'
        '- When you use the AI caption helper, audio from the clip and still frames taken from it are sent to an external AI provider, including Google, to help write captions, hashtags and hooks. In Smart mode, when it is turned on, a preview video of the clip may also be sent.\n'
        '- Audio from the clip may be sent to an external transcription provider to turn speech into text as a backup way to write captions.\n'
        '- The automatic chat helper is off by default. If the team turns it on, up to your last 20 support chat messages, your plan, the status of your last 5 posts and active service notices may be sent to an external AI provider to draft a reply. Email addresses, Thai-format phone numbers and long numbers in the messages are replaced before sending, but anything else you typed is sent as written. Pictures in the chat are not sent to it.\n'
        '- AI results can be wrong, incomplete or unsuitable for the context. Always check them before you use or publish them.\n\n'
        'Who receives your data\n'
        '- Google: sign-in, usage measurement, error reports and notifications. An external error reporting provider (when turned on) receives only filtered technical error reports, without identifying details or screenshots.\n'
        '- A server and database provider in Singapore, and a cloud file storage provider for uploaded videos. Other providers may process data in other countries and keep it under their own terms. You can ask for the current list of providers at postdee.support@gmail.com.\n'
        '- An external social connection provider receives the video, caption, cover, posting time and per-platform settings to send them to the TikTok, YouTube, Instagram, Facebook or Threads account you choose.\n'
        '- Posts to reminder channels (when turned on) are not sent to the external social connection provider, Instagram or Facebook. You post them yourself in that app.\n'
        '- A membership and purchase provider, the App Store and Google Play, for purchases and restores\n'
        '- On Android, after you sign in and confirm your age, the app may send app events (install, app open, sign-up, and purchases with the product and price) and your device\'s advertising ID to TikTok to measure PostDee\'s ads. TikTok uses them under its own terms. Your name, email address, phone number, videos and captions are not sent. You can delete the advertising ID in your Android settings.\n'
        '- We do not sell personal information to third parties, but we may disclose data when needed to follow the law or a lawful order, prevent harm or enforce the terms of service.\n\n'
        'Keeping and deleting data\n'
        '- Account, post, connection, plan and quota data are kept while your account is active or as long as the service needs them. Support chat messages are kept while your account is active and are deleted with it. Pictures in the chat are deleted 30 days after they are sent, or when your account is deleted.\n'
        '- Uploaded videos and covers are kept with the cloud file storage provider for AI and posting. A post\'s video and cover files are deleted automatically about 7 days after the post finishes, whether it succeeded, partly succeeded or failed. Post details such as the caption and delivery results are kept as described above.\n'
        '- Uploaded files that no post uses (for example a clip never sent as a post, or a file uploaded to write AI captions) are deleted automatically no later than about 8 days after the upload finished.\n'
        '- A small preview image of each post (about 288x512 pixels) is kept with the same cloud file storage provider, so the post still shows a picture on every device after its video and cover are deleted. It is shown only in the app, is never sent to the social platforms, and is kept until the account is deleted.\n'
        '- When you open a reminder post in the Android app (when turned on), the app downloads the clip into its storage for a while, copies the caption to the clipboard when you tap, and checks on the device only whether the Instagram, Facebook or Facebook Lite app is installed, without sending the result anywhere. If the clip cannot go straight into the destination app, the app saves a copy to the device\'s gallery (the Movies/PostDee folder), which stays until you delete it.\n'
        '- You can delete your account yourself in the app, or ask us to delete it (see Your rights). When a deletion succeeds, queued posts are canceled, social connections are removed, your videos and the data we hold about you are deleted (except the records in the next point), and the sign-in account is deleted last.\n'
        '- After an account is deleted, the internal account ID and the time the deletion was confirmed are kept as a record. When the team deletes an account on an email request, who did it, the reason and the result are kept too. These records contain no email address, name or content of yours. When a free plan member verifies a phone number, the system keeps a one-way code made from that number (not the number itself) together with the dates of the free welcome credits. This code is kept after the account is deleted, without a link to the deleted account, only so the same number cannot receive the free credits again, for as long as the free welcome credits are offered.\n'
        '- Deleting your account does not cancel your App Store or Google Play subscription. Manage it in the store separately.\n\n'
        'Your rights\n'
        '- You can choose whether the app may access your photo library and send notifications, edit your profile draft in the app, and disconnect supported social accounts.\n'
        '- Email requests to access or correct your personal data, or other requests about it, to postdee.support@gmail.com. The app has no in-app steps for these requests yet.\n'
        '- You can delete your account in the app on the Account tab (tap Delete account) to delete data held by the service (you may need to sign in again), or request deletion without the app at https://postdee.link/account-deletion or by email at postdee.support@gmail.com. This may not delete files stored only on your device or copies in backups, so you should delete drafts or clear app data separately.\n'
        '- You can delete individual drafts from the drafts page, and clear data stored on this device by clearing app data or uninstalling the app.\n'
        '- No system can guarantee complete security. If you think someone accessed your account without permission, tell us at postdee.support@gmail.com.\n'
        '- You can complain to the Office of the Personal Data Protection Committee (PDPC) in Thailand, or to the data protection authority of the country where you live.\n\n'
        'Age and countries\n'
        '- PostDee is only for people who have reached the age of majority under the law of the country where they live and are at least 18 (20 in Thailand), and is only available in Thailand, other ASEAN member countries, Australia, New Zealand, the United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, the Bahamas, the Solomon Islands, Vanuatu, the Federated States of Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, the Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada, in each case where the app can be downloaded from the App Store or Google Play. We do not intend to collect data from minors. If you find that a minor is using the service, please tell us by email.\n\n'
        'Changes\n'
        '- We may update this policy when features, providers or the law change, and we will give reasonable notice of material changes.\n\n'
        'Contact: postdee.support@gmail.com\n\n'
        'Full policy: https://postdee.link/privacy/en (effective 24 December 2026)',
  );

  static const termsOfService = LegalDocument(
    title: 'ข้อกำหนดการใช้บริการ',
    body: 'การใช้งาน PostDee ถือว่าคุณยอมรับข้อกำหนดต่อไปนี้และนโยบายความเป็นส่วนตัว '
        'หากไม่ยอมรับ โปรดอย่าใช้บริการ\n\n'
        'ผู้ใช้บริการ\n'
        '- คุณต้องบรรลุนิติภาวะตามกฎหมายของประเทศที่อาศัยอยู่ และมีอายุไม่ต่ำกว่า 18 ปี (ในประเทศไทยคือ 20 ปีบริบูรณ์) PostDee ไม่เปิดให้ผู้เยาว์ใช้บริการ และแอปจะขอให้คุณยืนยันข้อนี้ก่อนเริ่มใช้งาน\n'
        '- หากใช้ PostDee ในนามร้านค้า บริษัท หรือบุคคลอื่น คุณยืนยันว่ามีอำนาจดำเนินการแทน\n'
        '- PostDee เปิดให้บริการในประเทศไทย ประเทศสมาชิกอาเซียนอื่น ออสเตรเลีย นิวซีแลนด์ สหรัฐอาหรับเอมิเรตส์ กาตาร์ คูเวต ศรีลังกา ญี่ปุ่น ฮ่องกง บาฮามาส หมู่เกาะโซโลมอน วานูอาตู สหพันธรัฐไมโครนีเซีย ปาปัวนิวกินี เบลีซ เม็กซิโก โคลอมเบีย ชิลี สาธารณรัฐโดมินิกัน ปานามา กัวเตมาลา ฮอนดูรัส เอลซัลวาดอร์ โบลิเวีย ปารากวัย เอกวาดอร์ นิการากัว บราซิล ฟิจิ ตองกา ซามัว มัลดีฟส์ ตรินิแดดและโตเบโก เบอร์มิวดา หมู่เกาะเคย์แมน เซนต์คิตส์และเนวิส โดมินิกา หมู่เกาะเติกส์และหมู่เกาะเคคอส แอนติกาและบาร์บูดา เซนต์ลูเซีย หมู่เกาะบริติชเวอร์จิน และเกรเนดา โดยต้องเป็นประเทศที่ดาวน์โหลดแอปได้จาก App Store หรือ Google Play ประเทศอื่นยังไม่เปิดให้บริการ\n\n'
        'บัญชีและความปลอดภัย\n'
        '- ให้ข้อมูลที่ถูกต้อง ดูแลอุปกรณ์ บัญชีที่ใช้เข้าสู่ระบบ และบัญชีโซเชียลให้ปลอดภัย และไม่ให้ผู้อื่นใช้บัญชีที่คุณเข้าสู่ระบบไว้\n'
        '- เชื่อมได้เฉพาะบัญชีโซเชียลที่คุณควบคุม โดยเข้าสู่ระบบและอนุญาตผ่านหน้าของแพลตฟอร์มนั้นเอง PostDee ไม่เก็บรหัสผ่านบัญชีโซเชียล\n'
        '- บัญชีโซเชียลหนึ่งบัญชีเชื่อมกับบัญชี PostDee ได้ครั้งละหนึ่งบัญชี หากสมาชิกคนอื่นเชื่อมบัญชีเดียวกันและยืนยันย้าย โพสต์ของคุณที่ยังรอส่งไปบัญชีนั้นจะถูกยกเลิก และคุณจะได้รับแจ้งโดยไม่ระบุว่าใครย้าย หากคุณไม่ได้ย้ายเอง ให้เชื่อมบัญชีนั้นใหม่ในหน้าเชื่อมต่อช่องทาง\n'
        '- บัญชีโซเชียลจัดเป็นชุดบัญชี เช่น "บัญชี 1" และ "บัญชี 2" แต่ละชุดเชื่อมได้แพลตฟอร์มละหนึ่งบัญชี ทุกแพ็กเกจมาพร้อม 1 ชุด แพ็กเกจ Pro ซื้อชุดเพิ่มได้ 1 ชุด และ Business ซื้อเพิ่มได้สูงสุด 5 ชุด แบบรายเดือนในราคาที่ร้านค้าแสดง (เมื่อเปิดใช้) ส่วน Basic และ Starter ซื้อชุดเพิ่มไม่ได้ และโพสต์หนึ่งส่งไปได้ชุดเดียว การโพสต์คลิปเดียวกันซ้ำหลายบัญชีต้องเป็นไปตามกฎของแต่ละแพลตฟอร์มและเป็นความรับผิดชอบของคุณ\n'
        '- แจ้ง postdee.support@gmail.com โดยเร็วเมื่อสงสัยว่าบัญชีถูกใช้โดยไม่ได้รับอนุญาต\n\n'
        'การใช้งานบริการ\n'
        '- ใช้แอปเพื่อโพสต์คอนเทนต์ที่คุณมีสิทธิ์เผยแพร่เท่านั้น\n'
        '- ปฏิบัติตามกฎหมายและนโยบายของแต่ละแพลตฟอร์มโซเชียลที่เชื่อมต่อ\n'
        '- คุณต้องเลือกช่องทางเองและตรวจรูปแบบเผยแพร่ของแต่ละช่องทางก่อนยืนยัน ระบบไม่เลือกช่องทางให้อัตโนมัติ\n'
        '- TikTok โพสต์ตรงเมื่อ PostDee เปิดให้ใช้ แพ็กเกจที่ชำระเงินโพสต์แบบสาธารณะ ส่วนแพ็กเกจฟรี คุณเลือกเองทุกโพสต์ว่าใครดูได้ เพราะ TikTok กำหนดให้เลือก หลังแพ็กเกจที่ชำระเงินสิ้นสุด โพสต์ยังเป็นแบบสาธารณะจนกว่าคุณจะเชื่อมบัญชีใหม่ คุณเลือกการเปิดคอมเมนต์ Duet หรือ Stitch จากตัวเลือกที่ TikTok ให้บัญชีนั้นในขณะนั้น ระบุว่าเป็นเนื้อหาเชิงพาณิชย์หรือไม่ และต้องยืนยันสิทธิ์เพลงและข้อกำหนดที่เกี่ยวข้องก่อนส่ง ผลเผยแพร่อาจต้องรอ TikTok ประมวลผล ในช่วงที่โพสต์ตรงปิดอยู่ แอปส่งคลิปเป็นร่างให้คุณโพสต์ต่อเองใน TikTok\n'
        '- YouTube Shorts โพสต์แบบสาธารณะ พร้อมตอบคำถามเรื่องเนื้อหาสำหรับเด็ก และภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริง\n'
        '- Instagram, Facebook Reels บนเพจ และ Threads (แพ็กเกจที่ชำระเงิน) โพสต์แบบสาธารณะไปยังบัญชีที่เชื่อม โดย Instagram มีตัวเลือกแชร์ไปฟีด หากยังระบุรูปแบบไม่ได้ อย่ายืนยันโพสต์\n'
        '- ช่องทางแจ้งเตือน (เมื่อเปิดใช้) ใช้กับบัญชี Instagram ส่วนตัว โปรไฟล์ Facebook และกลุ่ม Facebook ที่ PostDee โพสต์ให้อัตโนมัติไม่ได้ ใช้ได้ทุกแพ็กเกจ เมื่อถึงเวลา PostDee แจ้งเตือนเท่านั้น คุณเป็นผู้โพสต์เองในแอปนั้นและรับผิดชอบสิ่งที่โพสต์ แล้วตอบใน PostDee ภายใน 7 วันว่าโพสต์แล้วหรือยังไม่ได้โพสต์ PostDee ไม่ตรวจว่าโพสต์ขึ้นจริง และเปลี่ยนคำตอบภายหลังไม่ได้\n'
        '- ผลจริงขึ้นกับบัญชี แพลตฟอร์มปลายทาง และการอนุมัติที่แพลตฟอร์มให้ PostDee ทั้งนี้ PostDee ไม่รับรองว่าแพลตฟอร์มจะอนุมัติ แสดง หรือคงเนื้อหาไว้\n'
        '- การตั้งเวลาต้องเป็นเวลาในอนาคต: Starter ไม่เกิน 10 วัน Pro ไม่เกิน 15 วัน และ Business ไม่เกิน 30 วัน; การตั้งหรือเลื่อนเวลาใหม่ใช้สิทธิ์แพ็กเกจปัจจุบัน ส่วนคิวที่รับไว้แล้วคงเวลาเดิมแม้เปลี่ยนกติกาหรือลดแพ็กเกจ\n'
        '- โพสต์ที่ตั้งเวลาอาจล่าช้าหรือล้มเหลวได้ ควรตรวจสถานะหลังเวลาที่กำหนด โดยเฉพาะโพสต์ที่มีผลทางการค้าหรือกำหนดเวลาเคร่งครัด\n\n'
        'AI\n'
        '- แคปชั่น AI สร้างโดยผู้ให้บริการ AI ภายนอก ซึ่งรวมถึง Google และอาจใช้ผู้ให้บริการถอดเสียงภายนอกเป็นทางสำรอง ผลลัพธ์ AI อาจผิดพลาด มีอคติ ไม่ครบถ้วน หรือไม่เหมาะสม\n'
        '- คุณต้องตรวจข้อเท็จจริง ความถูกต้อง สิทธิในเนื้อหา และความเหมาะสมก่อนเผยแพร่ และไม่ใช้ผลลัพธ์ AI เป็นคำแนะนำวิชาชีพเมื่อความผิดพลาดอาจสร้างความเสียหาย\n\n'
        'ฉบับร่าง\n'
        '- ฉบับร่างโพสต์เก็บเฉพาะในพื้นที่ของแอป ไม่ใช่โพสต์บนเซิร์ฟเวอร์ ไม่ซิงก์ข้ามเครื่อง และไม่ใช้เครดิตโพสต์\n'
        '- บน iOS ระบบปฏิบัติการอาจสำรองไฟล์ร่างตามการตั้งค่า ส่วนแอป Android ปิดการสำรองข้อมูลแอปไว้ และการลบบัญชีอาจไม่ลบสำเนาเฉพาะเครื่องหรือ backup\n'
        '- "ร่าง" ที่ TikTok คือการส่งไปเก็บเป็นร่างที่ TikTok หลังยืนยัน จึงมีการอัปโหลด เข้าคิว ใช้โควตา และส่งข้อมูลให้ผู้ให้บริการ ต่างจากฉบับร่างในเครื่อง\n\n'
        'แพ็กเกจและการชำระเงิน\n'
        '- PostDee มีแพ็กเกจ Basic, Starter, Pro และ Business สิทธิ โควตา และราคาที่ใช้จริงแสดงในแอปหรือหน้าร้านค้า ณ เวลาซื้อ\n'
        '- สมาชิก Basic ที่ยืนยันหมายเลขโทรศัพท์ได้รับเครดิตฟรีต้อนรับ (เครดิตโพสต์และเครดิตแคปชั่น AI) ครั้งเดียว ใช้ได้ 30 วัน และไม่เติมใหม่ทุกเดือน หนึ่งหมายเลขโทรศัพท์รับได้ครั้งเดียว แม้ลบบัญชีแล้วสมัครใหม่ จำนวนเครดิตแสดงในแอป\n'
        '- ซื้อผ่าน Apple App Store หรือ Google Play โดย PostDee ไม่ได้รับข้อมูลบัตรชำระเงินโดยตรง\n'
        '- สมาชิกอาจต่ออายุอัตโนมัติตามเงื่อนไขของร้านค้า จัดการหรือยกเลิกการสมัครได้จากการตั้งค่าบัญชี App Store หรือ Google Play\n'
        '- แพ็กเกจที่ชำระเงินคิดค่าบริการเป็นรายเดือน ขณะนี้ยังไม่มีแบบรายปี การเปลี่ยนเป็นแพ็กเกจที่สูงกว่ามีผลทันที ส่วนการเปลี่ยนเป็นแพ็กเกจที่ต่ำกว่ามีผลเมื่อรอบที่ชำระแล้วสิ้นสุด\n'
        '- หากจำนวนชุดบัญชีที่ใช้ได้ลดลง (เช่น ยกเลิกชุดที่ซื้อเพิ่ม หรือเปลี่ยนเป็นแพ็กเกจที่ใช้ชุดได้น้อยกว่า) ชุดที่เกินจะยังเชื่อมอยู่แต่ถูกล็อก ไม่ถูกลบ โพสต์ที่ตั้งเวลาไว้กับชุดนั้นจะไม่ถูกส่ง และกลับมาใช้ได้เมื่อมีชุดที่ใช้ได้พอ ร้านค้ายังเรียกเก็บเงินค่าชุดที่ซื้อไว้จนกว่าคุณจะลดหรือยกเลิกการซื้อในร้านค้า\n'
        '- ขณะนี้ไม่มีช่วงทดลองใช้ฟรีผ่าน App Store หรือ Google Play\n'
        '- การคืนเงิน ภาษี รอบบิล และการเรียกเก็บที่ล้มเหลวเป็นไปตามกฎของร้านค้าและกฎหมายที่ใช้บังคับ\n'
        '- การลบบัญชี PostDee ไม่ยกเลิกสมาชิกในร้านค้า ควรยกเลิกก่อนลบบัญชีหากไม่ต้องการให้ต่ออายุ\n'
        '- หากซื้อสำเร็จแต่สิทธิยังไม่ขึ้น ใช้การกู้คืนการซื้อหรือติดต่อฝ่ายช่วยเหลือ\n'
        '- โพสต์ไปยังช่องทางแจ้งเตือน (เมื่อเปิดใช้) ไม่ใช้เครดิตโพสต์ในแพ็กเกจ Pro และ Business ส่วน Basic และ Starter ใช้ช่องทางละ 1 เครดิตเหมือนโพสต์อื่น เครดิตที่ใช้ไปไม่คืนเมื่อคุณตอบว่ายังไม่ได้โพสต์หรือไม่ตอบภายใน 7 วัน แต่หาก PostDee ส่งการแจ้งเตือนไม่ได้ ระบบคืนเครดิตให้ และโพสต์ไปยังช่องทางแจ้งเตือนไม่นับรวมในขีดจำกัดวันละ 15 โพสต์\n'
        '- แต่ละแพ็กเกจอาจจำกัดเครดิตโพสต์ การสร้างแคปชั่น AI การตั้งเวลา และจำนวนลิงก์ในลิงก์ร้าน ระบบนับเครดิตโพสต์ตามจำนวนแพลตฟอร์มเมื่อคุณยืนยันโพสต์ ทุกแพ็กเกจ รวมถึง Business แต่ละบัญชีโพสต์ได้ไม่เกินวันละ 15 โพสต์ต่อช่องทาง และ TikTok รับร่างได้ไม่เกินวันละ 5 คลิปต่อบัญชี\n\n'
        'เนื้อหาและความรับผิดชอบ\n'
        '- คุณยังเป็นเจ้าของสิทธิในเนื้อหาที่อัปโหลด และอนุญาตให้ระบบทำสำเนาชั่วคราว แปลงรูปแบบ และส่งเนื้อหาไปยังผู้ให้บริการ AI ผู้ให้บริการเชื่อมต่อโซเชียล และแพลตฟอร์มที่คุณเลือก เท่าที่จำเป็นต่อคำสั่งของคุณ\n'
        '- คุณยืนยันว่ามีสิทธิใช้และเผยแพร่เนื้อหา ไม่ละเมิดลิขสิทธิ์ เครื่องหมายการค้า ความเป็นส่วนตัว หรือสิทธิของผู้อื่น และได้รับความยินยอมสำหรับข้อมูลส่วนบุคคลของผู้อื่นในเนื้อหา\n'
        '- คุณเป็นผู้รับผิดชอบเนื้อหาและกิจกรรมที่เกิดจากบัญชีของคุณ ภายใต้ขอบเขตที่กฎหมายอนุญาต\n'
        '- ห้ามใช้แอปเพื่อสแปม หลอกลวง คุกคาม หรือผิดกฎหมาย ห้ามรบกวนระบบ หลีกเลี่ยงโควตาหรือมาตรการความปลอดภัย หรือใช้ข้อมูลเข้าสู่ระบบหรือบัญชีที่เชื่อมไว้ของผู้อื่น\n'
        '- ลิงก์ร้านเปิดให้ทุกคนเห็น ห้ามใส่เนื้อหาหรือลิงก์ที่ลามก รุนแรง สร้างความเกลียดชัง หลอกลวง หรือผิดกฎหมาย ทุกหน้ามีลิงก์ "แจ้งเนื้อหาไม่เหมาะสม" และ PostDee อาจปิดหน้าที่ฝ่าฝืนได้ทันที\n'
        '- หากเห็นว่าเนื้อหาใดละเมิดลิขสิทธิ์หรือทรัพย์สินทางปัญญา แจ้ง postdee.support@gmail.com พร้อมรายละเอียดของงานและตำแหน่งของเนื้อหา\n\n'
        'ความพร้อมใช้งานและการลบบัญชี\n'
        '- บริการอาจผิดพลาด ล่าช้า หรือไม่พร้อมใช้งานจากอุปกรณ์ เครือข่าย และผู้ให้บริการภายนอก เราอาจบำรุงรักษา แก้ไข ระงับ หรือยุติบางฟีเจอร์ โดยปฏิบัติตามสิทธิผู้บริโภคและเงื่อนไขร้านค้า\n'
        '- ระบบอาจปฏิเสธหรือจำกัดคำขอเมื่อไม่มีสิทธิ ใช้โควตาครบ ส่งคำขอเกินกำหนด หรือยืนยันตัวตนไม่ผ่าน\n'
        '- คุณลบบัญชีได้ในแอปที่แท็บ บัญชี แล้วกด ลบบัญชี หรือขอลบได้ที่ https://postdee.link/account-deletion หรือทางอีเมล postdee.support@gmail.com\n'
        '- ไม่มีข้อความใดในข้อกำหนดนี้ตัดสิทธิผู้บริโภคหรือความรับผิดที่กฎหมายห้ามยกเว้น\n\n'
        'การเปลี่ยนแปลง\n'
        '- เราอาจปรับปรุงบริการและข้อกำหนดเมื่อบริการ ผู้ให้บริการ หรือกฎหมายเปลี่ยน และจะแจ้งการเปลี่ยนแปลงสาระสำคัญล่วงหน้าตามสมควรเมื่อกฎหมายกำหนด\n\n'
        'ติดต่อ: postdee.support@gmail.com\n\n'
        'ฉบับเต็ม: https://postdee.link/terms (มีผลตั้งแต่ 24 ธันวาคม 2026)',
    englishTitle: 'Terms of service',
    englishBody: 'By using PostDee, you agree to the following terms and the privacy policy. If you do not agree, please do not use the service.\n\n'
        'Who may use PostDee\n'
        '- You must have reached the age of majority under the law of the country where you live and be at least 18 (20 in Thailand). PostDee is not open to minors, and the app asks you to confirm this before you start using it.\n'
        '- If you use PostDee for a shop, company or another person, you confirm that you have the authority to act for them.\n'
        '- PostDee is available in Thailand, other ASEAN member countries, Australia, New Zealand, the United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, the Bahamas, the Solomon Islands, Vanuatu, the Federated States of Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, the Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, the Maldives, Trinidad and Tobago, Bermuda, the Cayman Islands, Saint Kitts and Nevis, Dominica, the Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, the British Virgin Islands and Grenada, in each case where the app can be downloaded from the App Store or Google Play. It is not open in other countries yet.\n\n'
        'Account and security\n'
        '- Give accurate information, keep your device, sign-in account and social accounts secure, and do not let others use your signed-in account.\n'
        '- Only connect social accounts you control, by signing in and giving permission on that platform\'s own page. PostDee does not store social account passwords.\n'
        '- A social account can be connected to only one PostDee account at a time. If another member connects the same account and confirms the move, your posts still waiting to go to that account are canceled, and you are notified without being told who moved it. If you did not move it, connect it again on the channel connection page.\n'
        '- Social accounts are grouped into account sets, such as "Account 1" and "Account 2", each holding one account per platform. Every plan includes 1 set. Pro can buy 1 more set and Business up to 5 more, monthly at the store price (once available); Basic and Starter cannot buy sets. A post goes to one set only. Posting the same clip again to several accounts must follow each platform\'s rules and is your responsibility.\n'
        '- Tell postdee.support@gmail.com quickly if you think your account was used without permission.\n\n'
        'Using the service\n'
        '- Only use the app to post content you have the right to publish.\n'
        '- Follow the law and the policies of each connected social platform.\n'
        '- You must choose the channels yourself and review the delivery mode for each channel before confirming. The app does not choose channels for you.\n'
        '- TikTok posts go out directly where PostDee has made it available. On paid plans they are public. On the free plan you choose who can see each post, because TikTok requires it. After a paid plan ends, posts stay public until you connect the account again. You choose whether comments, Duet and Stitch are allowed from the options TikTok gives that account at the time, say whether it is commercial content, and must confirm music rights and the relevant terms before sending. Publishing results may take time while TikTok processes the post. While direct posting is turned off, the app sends the clip as a draft for you to finish in TikTok.\n'
        '- YouTube Shorts posts are public. You answer questions about content for children and AI-made images or audio that look real.\n'
        '- Instagram, Facebook Page Reels and Threads (paid plans) post publicly to the connected account. Instagram has an option to share to the feed. If the delivery mode cannot be determined yet, do not confirm the post.\n'
        '- Reminder channels (when turned on) are for Instagram personal accounts, Facebook profiles and Facebook groups that PostDee cannot post to automatically, on every plan. When it is time, PostDee only reminds you: you post it yourself in that app and are responsible for what you post, then answer in PostDee within 7 days that you posted or did not post. PostDee does not check whether the post went up, and the answer cannot be changed later.\n'
        '- Results depend on the account, the destination platform and the approvals that platform gives PostDee. PostDee does not promise that a platform will approve, show or keep your content.\n'
        '- Scheduled posts must be set for a future time: Starter allows up to 10 days ahead, Pro up to 15 days and Business up to 30 days. Setting a new time or rescheduling uses the entitlements of your current plan. Posts already accepted into the queue keep their original time if the rules change or you move to a lower plan.\n'
        '- Scheduled posts can be delayed or fail. Check their status after the set time, especially for commercial or time-critical posts.\n\n'
        'AI\n'
        '- AI captions are written by an external AI provider, including Google, and an external transcription provider may be used as a backup. AI results can be wrong, biased, incomplete or unsuitable.\n'
        '- You must check facts, accuracy, content rights and suitability before publishing, and must not rely on AI results as professional advice when a mistake could cause harm.\n\n'
        'Local drafts\n'
        '- Post drafts are stored only in local app storage. They are not server posts, do not sync across devices and do not use post credits.\n'
        '- On iOS, the operating system may back up draft files depending on your settings; the Android app turns app backup off. Deleting your account may not delete copies stored only on your device or in backups.\n'
        '- A "draft" on TikTok means the clip is sent to TikTok to be kept as a draft after you confirm, so it is uploaded, queued, uses quota and is sent to providers, unlike a local PostDee draft.\n\n'
        'Plans and payments\n'
        '- PostDee offers Basic, Starter, Pro and Business plans. The entitlements, quotas and prices that apply are shown in the app or the store at the time of purchase.\n'
        '- A Basic member who verifies a phone number gets free welcome credits (post credits and AI caption credits) once, usable for 30 days and not renewed every month. Each phone number can receive them only once, even after deleting the account and signing up again. The number of credits is shown in the app.\n'
        '- Purchases go through the Apple App Store or Google Play. PostDee does not receive payment card details directly.\n'
        '- Subscriptions may renew automatically under the store\'s terms. You can manage or cancel your subscription in your App Store or Google Play account settings.\n'
        '- Paid plans are billed monthly. There is no yearly billing at the moment. Moving to a higher plan takes effect at once; moving to a lower plan takes effect when your paid period ends.\n'
        '- If the number of account sets you can use goes down (for example, you cancel sets you bought or move to a plan that allows fewer), the extra sets stay connected but locked, not deleted. Scheduled posts for a locked set are not sent, and the set works again once you have enough sets. The store keeps charging for sets you bought until you lower or cancel the purchase there.\n'
        '- There is currently no free trial through the App Store or Google Play.\n'
        '- Refunds, taxes, billing periods and failed charges follow the store\'s rules and the applicable law.\n'
        '- Deleting your PostDee account does not cancel your store subscription. Cancel it before deleting your account if you do not want it to renew.\n'
        '- If a purchase succeeded but your plan has not updated, use restore purchases or contact support.\n'
        '- Posts to reminder channels (when turned on) use no post credits on Pro and Business. On Basic and Starter they use one credit per channel, like other posts. The credit used is not returned when you answer that you did not post or do not answer within 7 days, but if PostDee could not send the reminder, the credit is returned. Posts to reminder channels do not count toward the 15-posts-per-day limit.\n'
        '- Each plan may limit post credits, AI captions, scheduling and the number of links on your Store link page. Post credits are counted per platform when you confirm a post. On every plan, including Business, each connected account can post up to 15 times per day per platform, and TikTok accepts up to 5 drafts per account per day.\n\n'
        'Content and responsibility\n'
        '- You still own the rights to the content you upload, and you allow the service to make temporary copies, convert formats and send the content to AI providers, the social connection provider and the platforms you choose, only as far as your instructions need.\n'
        '- You confirm that you have the right to use and publish the content, that it does not infringe copyright, trademarks, privacy or other people\'s rights, and that you have consent for other people\'s personal data in it.\n'
        '- You are responsible for content and activity from your account, within the limits the law allows.\n'
        '- Do not use the app for spam, scams, harassment or illegal activities, interfere with the system, get around quotas or security measures, or use another person\'s sign-in details or connected accounts.\n'
        '- Store link pages are public. Do not put sexual, violent, hateful, misleading or illegal content or links on them. Every page has a "Report inappropriate content" link, and PostDee may take down a page that breaks these rules at once.\n'
        '- If you think any content infringes copyright or other intellectual property, tell postdee.support@gmail.com with details of the work and where the content is.\n\n'
        'Availability and account deletion\n'
        '- The service can have errors, delays or downtime caused by devices, networks and outside providers. We may maintain, change, suspend or end some features while respecting consumer rights and store terms.\n'
        '- The system may refuse or limit requests when you have no entitlement, have used your quota, send too many requests or fail identity checks.\n'
        '- You can delete your account in the app on the Account tab (tap Delete account), or request deletion at https://postdee.link/account-deletion or by email at postdee.support@gmail.com.\n'
        '- Nothing in these terms removes consumer rights or liability that the law does not allow to be excluded.\n\n'
        'Changes\n'
        '- We may improve the service and update these terms when the service, providers or the law change. For material changes, we will give reasonable advance notice where the law requires it.\n\n'
        'Contact: postdee.support@gmail.com\n\n'
        'Full terms: https://postdee.link/terms/en (effective 24 December 2026)',
  );
}

class LegalDocumentScreen extends StatelessWidget {
  const LegalDocumentScreen({required this.document, this.footer, super.key});

  final LegalDocument document;

  /// Optional action shown under the text, for example a way to contact the
  /// team from Help.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final usesThai =
        (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
                    ?.locale
                    .languageCode ??
                'th') ==
            'th';
    final languageCode = postDeeLanguageCode(context);
    final builtIn = identical(document, PostDeeLegalDocuments.privacyPolicy) ||
        identical(document, PostDeeLegalDocuments.termsOfService);
    final englishTitle = document.englishTitle ?? document.title;
    final title = usesThai ? document.title
        : builtIn ? translatePostDeeEnglish(languageCode, englishTitle)
        : englishTitle;
    final body = usesThai ? document.body
        : (builtIn ? postDeeLegalBody(englishTitle, languageCode) : null) ??
            document.englishBody ?? document.body;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: DecoratedBox(
          decoration: AppTheme.screenBackground,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
            children: [
              LegalDocumentBody(body: body),
              if (footer != null) ...[
                const SizedBox(height: AppTheme.spaceXl),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
