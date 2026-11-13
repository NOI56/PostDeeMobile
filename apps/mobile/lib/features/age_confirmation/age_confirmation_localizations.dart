import 'package:flutter/material.dart';

import '../../core/localization/postdee_localizations.dart';

bool ageConfirmationUsesThai(BuildContext context) =>
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
            ?.locale
            .languageCode ??
        'th') ==
    'th';

String ageConfirmationText(
        BuildContext context, String thai, String english) =>
    ageConfirmationUsesThai(context) ? thai : english;

/// Copy for the one-time age confirmation. Keep the legal meaning aligned with
/// the Terms ("Who may use PostDee") in both languages.
abstract final class AgeConfirmationCopy {
  static String title(BuildContext context) =>
      ageConfirmationText(context, 'ยืนยันอายุก่อนใช้งาน', 'Confirm your age');

  static String body(BuildContext context) => ageConfirmationText(
        context,
        'PostDee เปิดให้ใช้เฉพาะผู้ที่บรรลุนิติภาวะตามกฎหมายของประเทศที่อาศัยอยู่ และมีอายุไม่ต่ำกว่า 18 ปี (ในประเทศไทยคือ 20 ปีบริบูรณ์)',
        'PostDee is only for people who have reached the age of majority where they live and are at least 18 (20 in Thailand).',
      );

  static String note(BuildContext context) => ageConfirmationText(
        context,
        'เราไม่ถามวันเกิด และบันทึกเฉพาะเวลาที่คุณยืนยัน',
        'We do not ask for your date of birth. We only record when you confirmed.',
      );

  static String confirm(BuildContext context) => ageConfirmationText(
        context,
        'ยืนยันว่าฉันอายุถึงเกณฑ์',
        'I confirm I meet the age requirement',
      );

  static String underAge(BuildContext context) => ageConfirmationText(
        context,
        'ฉันอายุยังไม่ถึง',
        "I'm not old enough yet",
      );

  static String underAgeTitle(BuildContext context) => ageConfirmationText(
        context,
        'ยังใช้ PostDee ไม่ได้',
        "You can't use PostDee yet",
      );

  static String underAgeMessage(BuildContext context) => ageConfirmationText(
        context,
        'ขออภัย คุณยังใช้ PostDee ไม่ได้ เราจะออกจากระบบให้ หากต้องการให้ลบบัญชี ติดต่อ postdee.support@gmail.com',
        "Sorry, you can't use PostDee yet. You will be signed out. To have your account deleted, contact postdee.support@gmail.com.",
      );

  static String underAgeAcknowledge(BuildContext context) =>
      ageConfirmationText(context, 'ตกลง', 'OK');

  static String terms(BuildContext context) =>
      ageConfirmationText(context, 'ข้อกำหนดการใช้งาน', 'Terms of service');

  static String privacy(BuildContext context) => ageConfirmationText(
      context, 'นโยบายความเป็นส่วนตัว', 'Privacy policy');

  static String changeLanguage(BuildContext context) =>
      ageConfirmationText(context, 'เปลี่ยนภาษา', 'Change language');
}
