import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';

/// A paid plan's AI credits for this month are used up.
const captionMonthlyCreditsUsedUpMessage =
    'เครดิต AI เดือนนี้หมดแล้ว อัปเกรดแพ็กเกจ หรือรอรอบเดือนถัดไป';

/// Business's AI credits for this month are used up. Business is the top
/// plan and credit packs are not sold, so it only says when they come back
/// (release review 2026-12-10).
const captionBusinessMonthlyCreditsUsedUpMessage =
    'เครดิต AI เดือนนี้หมดแล้ว เครดิตใหม่จะเข้าเดือนถัดไป';
const captionBusinessMonthlyCreditsUsedUpEnglishMessage =
    "This month's AI credits are used up. New credits arrive next month.";

final _smartShortage = RegExp(
    r'^เครดิต AI ไม่พอ ต้องใช้ ([2-8]) เครดิต ใช้โหมดมาตรฐาน หรืออัปเกรดแพ็กเกจ$');
final _businessSmartShortage =
    RegExp(r'^เครดิต AI ไม่พอ ต้องใช้ ([2-8]) เครดิต ใช้โหมดมาตรฐาน$');

/// The Thai message for AI caption credits that cannot pay for [tier].
///
/// Credit packs are no longer sold (2026-11-24), so the way on is Standard
/// mode when it still fits, a bigger plan, or next month's credits. Basic's
/// welcome credits never refill, so Basic is never promised next month.
/// [business] (the top plan) is never told to upgrade.
String captionCreditShortageMessage({
  required String tier,
  required int availableCredits,
  required bool freeWelcome,
  bool business = false,
}) {
  if (tier == captionTierSmart &&
      availableCredits >= captionCreditsPerGeneration(captionTierStandard)) {
    return 'เครดิต AI ไม่พอ ต้องใช้ ${captionCreditsPerGeneration(tier)} '
        'เครดิต ใช้โหมดมาตรฐาน${business ? '' : ' หรืออัปเกรดแพ็กเกจ'}';
  }
  if (business) return captionBusinessMonthlyCreditsUsedUpMessage;
  return freeWelcome
      ? freeWelcomeUsedUpMessage
      : captionMonthlyCreditsUsedUpMessage;
}

/// Whether [message] tells the member their AI credits ran short, so the
/// notice can offer the plans screen beside it. Business's own messages
/// offer no plans: there is nothing bigger to buy.
bool isCaptionCreditShortageMessage(String? message) =>
    message != null &&
    (message == captionMonthlyCreditsUsedUpMessage ||
        message == freeWelcomeUsedUpMessage ||
        _smartShortage.hasMatch(message));

/// The English text of a Smart-mode shortage, or null for other messages.
String? captionSmartShortageEnglish(String message) {
  final match = _smartShortage.firstMatch(message);
  if (match != null) {
    return 'Not enough AI credits. ${match[1]} credits required. '
        'Use Standard mode or upgrade your plan.';
  }
  final business = _businessSmartShortage.firstMatch(message);
  if (business == null) return null;
  return 'Not enough AI credits. ${business[1]} credits required. '
      'Use Standard mode.';
}
