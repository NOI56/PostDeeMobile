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
    'นโยบายฉบับย่อนี้สรุปว่า PostDee ใช้ข้อมูลอะไร เพื่ออะไร และส่งให้ใคร '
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
    'ฉบับเต็ม: https://postdee.link/privacy (มีผลตั้งแต่ 24 ธันวาคม 2026)';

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
      userId: 'privacy-owner',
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
      throw StateError('Reading Privacy must not save a profile draft');
  @override
  Future<void> clear() async =>
      throw StateError('Reading Privacy must not clear a profile draft');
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
                document: PostDeeLegalDocuments.privacyPolicy,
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
        ? 'Privacy policy'
        : 'นโยบายความเป็นส่วนตัว';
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
    final output = Platform.environment['POSTDEE_PRIVACY_ENGLISH_PREVIEW_DIR'];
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

// The body is drawn as headings, paragraphs and bullets (2026-12-03): the
// English body is marked by its first heading and read back as one string.
Finder get _englishBody => find.text('What we collect');

void _expectEnglish(WidgetTester tester) {
  expect(find.text('Privacy policy'), findsOneWidget);
  expect(_englishBody, findsOneWidget);
  final body = shownLegalBody(tester);
  for (final text in [
    'What we collect',
    'Drafts on this device',
    'How we use your data',
    'Your rights',
    'Contact: postdee.support@gmail.com',
    'Full policy: https://postdee.link/privacy/en',
    'effective 24 December 2026',
  ]) {
    expect(body, contains(text));
  }
  for (final pattern in [
    r'account and email',
    r'videos and captions.*upload.*publish|videos and captions.*upload.*publishing',
    r'connection ID issued by the external social connection provider.*does not store social account passwords',
    r'copies.*video.*cover.*draft.*storage.*(each|per).*account',
    r'does not upload.*PostDee.s servers.*send.*platform.*queue.*(use|consume).*post quota',
    r'do not sync across devices.*may be included.*operating system backups.*settings',
    r'deletes? a draft after.*PostDee accepts the post.*queue',
    r'before.*accepted.*draft is kept',
    r'cannot be deleted.*warns.*may still',
    r'publish and schedule posts.*delivery results',
    r'do not sell personal information.*third parties',
    r'On Android, after you sign in and confirm your age.*advertising ID to TikTok.*delete the advertising ID in your Android settings',
    r'requests to access or correct.*personal data.*postdee\.support@gmail\.com',
    r'video and cover files are deleted automatically about 7 days after the post finishes',
    r'files that no post uses.*deleted automatically no later than about 8 days after the upload finished',
    r'confirm a post.*uploads a small preview image of that post.*Draft images are not sent anywhere',
    r'small preview image of each post.*never sent to the social platforms.*kept until the account is deleted',
    r'delete individual drafts.*drafts page',
    r'delete your account.*Account tab.*data.*service',
    r'may not delete.*device.*backups.*delete drafts or clear.*app.*data separately',
  ]) {
    expect(body, matches(RegExp(pattern, caseSensitive: false, dotAll: true)),
        reason: 'Privacy disclosure must preserve: $pattern');
  }
  expect(body.indexOf('Full policy:'), greaterThan(body.indexOf('Contact:')));
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    expect(text.data ?? '', isNot(matches(RegExp(r'[\u0E00-\u0E7F]'))));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'existing_setting': 'keep'});
    PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: 'privacy-owner',
      idToken: 'fixture-token',
      email: 'seller@example.com',
      emailVerified: true,
    ));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  testWidgets('English Account opens Privacy with all original disclosures',
      (tester) async {
    final f = _Fixture();
    await f.mount(tester);
    await f.open(tester);
    _expectEnglish(tester);
    expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await f.close(tester);
  });

  testWidgets(
      'Signed-out standalone Privacy uses the same complete English copy',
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
      'Thai Privacy retains every original paragraph and draft disclaimer',
      (tester) async {
    final f = _Fixture(locale: const Locale('th'));
    await f.mount(tester);
    await f.open(tester);
    expect(find.text('นโยบายความเป็นส่วนตัว'), findsOneWidget);
    expectLegalBodyShown(tester, _thaiBody);
    expect(PostDeeLegalDocuments.privacyPolicy.body, _thaiBody);
    expect(_englishBody, findsNothing);
    await f.close(tester);
  });

  testWidgets('Privacy follows locale changes while preserving its open route',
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
      'Reading Privacy and reopening keeps account, preferences and drafts intact',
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

  testWidgets('Screen readers can read English Privacy and activate Back',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final f = _Fixture();
    try {
      await f.mount(tester);
      await f.open(tester);
      _expectEnglish(tester);
      final body = shownLegalBody(tester);
      expect(find.bySemanticsLabel('Privacy policy'), findsOneWidget);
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
      'Privacy defaults to the original Thai copy without the app delegate',
      (tester) async {
    final f = _Fixture(withDelegate: false);
    await f.mount(tester, standalone: true);
    expect(find.text('นโยบายความเป็นส่วนตัว'), findsOneWidget);
    expectLegalBodyShown(tester, _thaiBody);
    expect(_englishBody, findsNothing);
    await f.close(tester);
  });

  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets(
          'Privacy is readable at ${scale}x in ${dark ? 'dark' : 'light'}',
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
        for (final label in [find.text('Privacy policy')]) {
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
              'privacy-${dark ? 'dark' : 'light'}-${scale}x-${(fraction * 100).round()}');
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
