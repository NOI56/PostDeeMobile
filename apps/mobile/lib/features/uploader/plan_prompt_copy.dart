/// Copy of the cards that offer the plans when a send or a schedule needs
/// more than the member's plan has (launch audit B9, B10). Each card offers
/// only the plans and a close button: credit packs are no longer sold.
library;

const postCreditsOutTitle = 'เครดิตโพสต์หมดแล้ว';
const postCreditsOutEnglishTitle = "You're out of post credits";
const postCreditsShortTitle = 'เครดิตโพสต์ไม่พอ';
const postCreditsShortEnglishTitle = 'Not enough post credits';

/// A paid plan with no post credits left this month.
const postCreditsOutPaidBody =
    'อัปเกรดแพ็กเกจเพื่อโพสต์ต่อ หรือรอเครดิตเดือนถัดไป';
const postCreditsOutPaidEnglishBody =
    "Upgrade your plan to keep posting, or wait for next month's credits.";

/// The body is `schedulePaidPlanMessage` (post_schedule_policy.dart).
const scheduleNeedsPlanTitle = 'ยังตั้งเวลาโพสต์ไม่ได้';
const scheduleNeedsPlanEnglishTitle = "You can't schedule posts yet";
