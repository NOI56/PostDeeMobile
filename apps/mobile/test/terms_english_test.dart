import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/legal/legal_document_screen.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/legal_body_finders.dart';

const _thaiBody =
    'การใช้งาน PostDee ถือว่าคุณยอมรับข้อกำหนดต่อไปนี้และนโยบายความเป็นส่วนตัว '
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
    'ฉบับเต็ม: https://postdee.link/terms (มีผลตั้งแต่ 24 ธันวาคม 2026)';

class _Api extends PostDeeApiClient {
  int reads = 0;
  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async {
    reads++;
    return const [];
  }

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async {
    reads++;
    return const SubscriptionStatusResult(
      userId: 'terms-owner',
      plan: 'BASIC',
      status: 'INACTIVE',
      canSchedule: false,
      canUseAiCaptions: false,
      canUseAnalytics: false,
    );
  }
}

class _Drafts implements ProfileDraftStore {
  int reads = 0;
  @override
  Future<ProfileDraft?> load() async {
    reads++;
    return null;
  }

  @override
  Future<void> save(ProfileDraft draft) async =>
      throw StateError('Reading Terms must not save a profile draft');
  @override
  Future<void> clear() async =>
      throw StateError('Reading Terms must not clear a profile draft');
}

class _Fixture {
  _Fixture({
    Locale locale = const Locale('en'),
    this.dark = false,
    this.scale = 1,
    this.withDelegate = true,
  })  : language = PostDeeLanguageController(initialLocale: locale),
        theme = PostDeeThemeController(
          initialMode: dark ? ThemeMode.dark : ThemeMode.light,
        );

  final PostDeeLanguageController language;
  final PostDeeThemeController theme;
  final bool dark;
  final double scale;
  final bool withDelegate;
  final api = _Api();
  final drafts = _Drafts();
  final boundary = GlobalKey();
  int accountActions = 0;

  Future<void> mount(WidgetTester tester, {bool standalone = false}) async {
    await tester.runAsync(_loadFonts);
    await tester.pumpWidget(AnimatedBuilder(
      animation: language,
      builder: (_, __) => MaterialApp(
        locale: language.locale,
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: [
          if (withDelegate) PostDeeLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => RepaintBoundary(
          key: boundary,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
        ),
        home: standalone
            ? const LegalDocumentScreen(
                document: PostDeeLegalDocuments.termsOfService,
              )
            : Scaffold(
                body: ProfileScreen(
                  languageController: language,
                  themeController: theme,
                  apiClient: api,
                  profileDraftStore: drafts,
                  onOpenTemplates: () => accountActions++,
                  onDeleteAccount: () => accountActions++,
                  onSignOut: () => accountActions++,
                  onOpenSupportChat: () => accountActions++,
                ),
              ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    final label = language.locale?.languageCode == 'en'
        ? 'Terms of service'
        : 'ข้อกำหนดการใช้บริการ';
    await tester.scrollUntilVisible(find.text(label), 250,
        scrollable: find.byType(Scrollable).first, maxScrolls: 40);
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(find.byType(LegalDocumentScreen), findsOneWidget);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    language.dispose();
    theme.dispose();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    final output = Platform.environment['POSTDEE_TERMS_ENGLISH_PREVIEW_DIR'];
    if (output == null || output.isEmpty) return;
    final render =
        boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await render.toImage(pixelRatio: 1);
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory(output).create(recursive: true);
        await File('$output/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    });
  }
}

bool _fontsLoaded = false;
Future<void> _loadFonts() async {
  if (_fontsLoaded) return;
  final font = FontLoader('Anuphan');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    font.addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
  }
  await font.load();
  await (FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
      .load();
  _fontsLoaded = true;
}

// The body is drawn as headings, paragraphs and bullets (2026-12-03), so
// the English body is the drawn document, read back as one string.
Finder get _englishBody => legalBody;

void _expectEnglish(WidgetTester tester) {
  expect(find.text('Terms of service'), findsOneWidget);
  expect(_englishBody, findsOneWidget);
  expect(find.descendant(of: _englishBody, matching: find.textContaining('postdee.support@gmail.com')),
      findsWidgets);
  final body = shownLegalBody(tester);
  for (final text in [
    'Using the service',
    'Local drafts',
    'Plans and payments',
    'Content and responsibility',
    'Changes',
    'TikTok',
    'YouTube Shorts',
    'Instagram',
    'Facebook Page Reels',
    'App Store',
    'Google Play',
    'Contact: postdee.support@gmail.com',
    'Full terms: https://postdee.link/terms/en',
    'effective 24 December 2026',
  ]) {
    expect(body, contains(text));
  }
  for (final pattern in [
    r'using PostDee.*(?:accept|agree).*terms',
    r'(?:only.*(?:right|rights|permission).*publish|(?:right|rights|permission).*publish.*only)',
    r'(?:follow|comply).*(?:policies.*platform|platform.*policies)',
    r'(?:(?:choose|select).*channels.*yourself|manually (?:choose|select).*channels).*review.*(?:delivery|publishing|publication).*before.*confirm',
    r'TikTok posts go out directly.*paid plans they are public.*free plan you choose who can see each post',
    r'direct posting is turned off.*sends the clip as a draft.*finish in TikTok',
    r'confirm.*music rights.*(?:relevant|applicable|related) terms.*before.*send',
    r'(?:publish|publication).*may.*TikTok.*process',
    r'results depend on the account.*destination platform',
    r'YouTube Shorts posts are public',
    r'Instagram.*connected account',
    r'Facebook Page Reels.*post publicly',
    r'(?:mode|format).*cannot.*(?:confirm|confirmation)|(?:mode|format).*not.*(?:available|determined|identified).*confirm',
    r'schedul.*future.*Starter.*10.*Pro.*15.*Business.*30',
    r'reschedul.*current.*(?:plan|entitlement)',
    r'(?:accepted.*queue|queue.*accepted).*keep.*original time.*lower plan',
    r'drafts.*(?:only|locally).*app.*storage',
    r'(?:not.*server posts|not.*posts.*server)',
    r'(?:do not|not).*sync.*(?:across|between).*devices',
    r'operating system.*may.*back ?up.*settings',
    r'(?:delet(?:ing|ion).*account|account deletion).*may not.*(?:device|local).*backup',
    r'Basic, Starter, Pro and Business.*shown in the app or the store at the time of purchase',
    r'(?:manage|managing).*cancel.*subscription.*(?:store.*settings|settings.*store)',
    r'(?:you are|your).*responsib.*content.*account',
    r'(?:do not|must not).*spam.*(?:fraud|scam).*illegal',
    r'may (?:update|change|improve).*service.*terms',
    r'(?:reasonable|appropriate).*advance notice|advance notice.*(?:reasonable|appropriate)',
  ]) {
    expect(body, matches(RegExp(pattern, caseSensitive: false, dotAll: true)),
        reason: 'Terms must preserve: $pattern');
  }
  expect(body, isNot(contains('Facebook Page Video')));
  expect(body.indexOf('Full terms:'), greaterThan(body.indexOf('Contact:')));
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    expect(text.data ?? '', isNot(matches(RegExp(r'[\u0E00-\u0E7F]'))));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'existing_setting': 'keep'});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: 'terms-owner',
      idToken: 'fixture-token',
      email: 'seller@example.com',
      emailVerified: true,
    ));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  testWidgets(
      'English Account opens Terms with all original service conditions',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    await f.open(tester);
    _expectEnglish(tester);
    expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await f.close(tester);
  });

  testWidgets('Signed-out standalone Terms uses the same complete English copy',
      (tester) async {
    PostDeeAuthSessionStore.instance.clear();
    final f = _Fixture();
    await f.mount(tester, standalone: true);
    _expectEnglish(tester);
    expect(PostDeeAuthSessionStore.instance.session.isSignedIn, isFalse);
    expect(f.api.reads, 0);
    expect(f.drafts.reads, 0);
    expect(f.accountActions, 0);
    expect(tester.takeException(), isNull);
    await f.close(tester);
  });

  testWidgets(
      'Thai Terms retains every original condition and draft disclaimer',
      (tester) async {
    final f = _Fixture(locale: const Locale('th'));
    await f.mount(tester);
    await f.open(tester);
    expect(find.text('ข้อกำหนดการใช้บริการ'), findsOneWidget);
    expectLegalBodyShown(tester, _thaiBody);
    expect(PostDeeLegalDocuments.termsOfService.body, _thaiBody);
    await f.close(tester);
  });

  testWidgets('Terms follows locale changes while preserving its open route',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    await f.open(tester);
    final route =
        ModalRoute.of(tester.element(find.byType(LegalDocumentScreen)));
    await f.language.setLocale(const Locale('th'));
    await tester.pumpAndSettle();
    expectLegalBodyShown(tester, _thaiBody);
    await f.language.setLocale(const Locale('en'));
    await tester.pumpAndSettle();
    _expectEnglish(tester);
    expect(ModalRoute.of(tester.element(find.byType(LegalDocumentScreen))),
        same(route));
    await f.close(tester);
  });

  testWidgets(
      'Reading Terms and reopening keeps account, preferences and drafts intact',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    final session = PostDeeAuthSessionStore.instance.session;
    final reads = (f.api.reads, f.drafts.reads);
    for (var visit = 0; visit < 2; visit++) {
      await f.open(tester);
      _expectEnglish(tester);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(LegalDocumentScreen), findsNothing);
      expect(find.byType(ProfileScreen), findsOneWidget);
    }
    expect(PostDeeAuthSessionStore.instance.session, same(session));
    expect((f.api.reads, f.drafts.reads), reads);
    expect(f.accountActions, 0);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getKeys(), {'existing_setting'});
    expect(preferences.getString('existing_setting'), 'keep');
    await f.close(tester);
  });

  testWidgets('Screen readers can read English Terms and activate Back',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final f = _Fixture();
    try {
      await f.mount(tester);
      await f.open(tester);
      _expectEnglish(tester);
      final body = shownLegalBody(tester);
      expect(find.bySemanticsLabel('Terms of service'), findsOneWidget);
      expectLegalBodySemantics(body);
      await tester.tap(find.bySemanticsLabel('Back').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(LegalDocumentScreen), findsNothing);
      await f.close(tester);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
      'Terms defaults to the original Thai copy without the app delegate',
      (tester) async {
    final f = _Fixture(withDelegate: false);
    await f.mount(tester, standalone: true);
    expect(find.text('ข้อกำหนดการใช้บริการ'), findsOneWidget);
    expectLegalBodyShown(tester, _thaiBody);
    await f.close(tester);
  });

  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets(
          'Terms is readable at ${scale}x in ${dark ? 'dark' : 'light'}',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize =
            scale == 1 ? const Size(390, 844) : const Size(320, 740);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final f = _Fixture(dark: dark, scale: scale);
        await f.mount(tester);
        await f.open(tester);
        _expectEnglish(tester);
        expectLegalBodyFits(tester, tester.view.physicalSize.width);
        for (final label in [find.text('Terms of service')]) {
          final paragraph = tester.renderObject<RenderParagraph>(find
              .descendant(of: label, matching: find.byType(RichText))
              .first);
          expect(paragraph.didExceedMaxLines, isFalse);
          expect(
              paragraph.size.height,
              greaterThanOrEqualTo(
                  paragraph.getMinIntrinsicHeight(paragraph.size.width) - .5));
          final rect = tester.getRect(label);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(tester.view.physicalSize.width));
        }
        final scroll = find.descendant(
            of: find.byType(LegalDocumentScreen),
            matching: find.byType(Scrollable));
        final position = tester.state<ScrollableState>(scroll).position;
        for (final fraction in [0.0, 0.33, 0.67, 1.0]) {
          position.jumpTo(position.maxScrollExtent * fraction);
          await tester.pumpAndSettle();
          await f.capture(tester,
              'terms-${dark ? 'dark' : 'light'}-${scale}x-${(fraction * 100).round()}');
        }
        expect(tester.getRect(legalBody).bottom,
            lessThanOrEqualTo(tester.view.physicalSize.height));
        final back = find.byType(BackButton).hitTestable();
        expect(tester.getSize(back).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(find.byType(LegalDocumentScreen), findsNothing);
        expect(tester.takeException(), isNull);
        await f.close(tester);
      });
    }
  }
}
