/// Copy of the cards that offer the plans when a send or a schedule needs
/// more than the member's plan has (launch audit B9, B10). Each card offers
/// only the plans and a close button: credit packs are no longer sold.
/// Business, the top plan, gets a plain OK instead of the plans.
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

/// Business with no post credits left this month. It is the top plan and
/// credit packs are not sold, so the card only says when credits come back
/// and has a plain OK (release review 2026-12-10).
const postCreditsOutBusinessBody =
    'ใช้เครดิตโพสต์ของเดือนนี้ครบแล้ว เครดิตใหม่จะเข้าเดือนถัดไป';
const postCreditsOutBusinessEnglishBody =
    "You've used all of this month's post credits. New credits arrive next month.";

/// The body is `schedulePaidPlanMessage` (post_schedule_policy.dart).
const scheduleNeedsPlanTitle = 'ยังตั้งเวลาโพสต์ไม่ได้';
const scheduleNeedsPlanEnglishTitle = "You can't schedule posts yet";
