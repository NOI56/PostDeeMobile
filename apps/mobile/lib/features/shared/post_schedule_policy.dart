import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/localization/postdee_text.dart';

const schedulePaidPlanMessage =
    'การตั้งเวลาโพสต์ต้องใช้แพ็กเกจแบบชำระเงิน (Starter ขึ้นไป)';
const scheduleSubscriptionUnavailableMessage =
    'ตรวจสอบแพ็กเกจไม่สำเร็จ กรุณาลองใหม่ก่อนตั้งเวลา';
const schedulePlanSummary =
    'Starter ตั้งเวลาล่วงหน้าได้ 10 วัน · Pro 15 วัน · Business 30 วัน';

/// How many days ahead each paid plan may schedule (owner, 2026-12-09:
/// Starter 10, Pro 15, Business 30; Basic cannot schedule). The server's
/// own number (`maxScheduleAheadDays`) wins when it sends one; this table
/// covers older servers.
const postScheduleDaysByPlan = <String, int>{
  'STARTER': 10,
  'PRO': 15,
  'BUSINESS': 30,
};

String getSchedulePaidPlanMessage({String languageCode = 'th'}) =>
    postDeeTextForLocale(languageCode, schedulePaidPlanMessage,
        'Scheduling requires a paid plan (Starter or higher).');

String getScheduleSubscriptionUnavailableMessage(
        {String languageCode = 'th'}) =>
    postDeeTextForLocale(languageCode, scheduleSubscriptionUnavailableMessage,
        'Could not verify your plan. Try again before scheduling.');

String getSchedulePlanSummary({String languageCode = 'th'}) =>
    postDeeTextForLocale(languageCode, schedulePlanSummary,
        'Starter: schedule up to 10 days ahead · Pro: 15 days · Business: 30 days');

/// How far ahead [plan] may schedule, or null when it cannot schedule.
///
/// [maxAheadDays] is the server's number for the member's plan
/// (`SubscriptionStatusResult.maxScheduleAheadDays`); when it is a readable
/// value it replaces the local table, and 0 means no scheduling. A plan
/// that is not paid never schedules, whatever the number says.
Duration? postScheduleLimitForPlan(String? plan, {int? maxAheadDays}) {
  final local = postScheduleDaysByPlan[plan];
  if (local == null) return null;
  final days = readMaxScheduleAheadDays(maxAheadDays) ?? local;
  return days > 0 ? Duration(days: days) : null;
}

bool isPostScheduleWithinLimit({
  required DateTime scheduledAt,
  required DateTime now,
  required String? plan,
  int? maxAheadDays,
}) {
  final limit = postScheduleLimitForPlan(plan, maxAheadDays: maxAheadDays);
  return limit != null &&
      scheduledAt.isAfter(now) &&
      !scheduledAt.isAfter(now.add(limit));
}

/// The latest time [limit] allows from [now], in local time and rounded
/// down to five minutes.
DateTime latestPostScheduleTime({
  required DateTime now,
  required Duration limit,
}) {
  final latest = now.toLocal().add(limit);
  return DateTime(latest.year, latest.month, latest.day, latest.hour,
      latest.minute - latest.minute % 5);
}

/// The local time to schedule when the seller picks [day] while the time
/// is [hour]:[minute]. A plan's last day is allowed only up to
/// [latestPostScheduleTime] (the limit counts 24-hour days from now, as the
/// server does), so on that day a later time becomes that latest time
/// instead of one the limit then refuses (2026-12-10). Every other case
/// keeps the time: another day, no known [limit], or a limit that does not
/// end on [day]. A time picked by hand afterwards is still checked against
/// the limit and refused as before.
DateTime postScheduleTimeForPickedDay({
  required DateTime day,
  required int hour,
  required int minute,
  required DateTime now,
  required Duration? limit,
}) {
  final chosen = DateTime(day.year, day.month, day.day, hour, minute);
  if (limit == null) return chosen;
  final latest = latestPostScheduleTime(now: now, limit: limit);
  final sameDay = latest.year == day.year &&
      latest.month == day.month &&
      latest.day == day.day;
  return sameDay && chosen.isAfter(latest) && latest.isAfter(now)
      ? latest
      : chosen;
}

/// The schedule rules of a loaded plan: the server's own number when it
/// sends one (`maxScheduleAheadDays`), else [postScheduleDaysByPlan].
extension SubscriptionSchedulePolicy on SubscriptionStatusResult {
  /// How far ahead this plan may schedule, or null when it cannot.
  Duration? get scheduleAheadLimit =>
      postScheduleLimitForPlan(plan, maxAheadDays: maxScheduleAheadDays);

  /// Whether [scheduledAt] is in the future and inside [scheduleAheadLimit].
  bool allowsScheduleAt(DateTime scheduledAt, {required DateTime now}) =>
      isPostScheduleWithinLimit(
          scheduledAt: scheduledAt,
          now: now,
          plan: plan,
          maxAheadDays: maxScheduleAheadDays);

  /// [postScheduleLimitMessage] for this plan.
  String scheduleLimitMessage(
          {bool rescheduling = false, String languageCode = 'th'}) =>
      postScheduleLimitMessage(plan,
          maxAheadDays: maxScheduleAheadDays,
          rescheduling: rescheduling,
          languageCode: languageCode);
}

String postScheduleLimitMessage(String? plan,
        {int? maxAheadDays,
        bool rescheduling = false,
        String languageCode = 'th'}) =>
    translatePostDeeEnglish(
        languageCode,
        _postScheduleLimitMessage(plan,
            maxAheadDays: maxAheadDays,
            rescheduling: rescheduling,
            languageCode: languageCode));

String _postScheduleLimitMessage(String? plan,
    {int? maxAheadDays, bool rescheduling = false, String languageCode = 'th'}) {
  final days =
      postScheduleLimitForPlan(plan, maxAheadDays: maxAheadDays)?.inDays;
  if (days == null) {
    return getSchedulePaidPlanMessage(languageCode: languageCode);
  }
  return _scheduleDaysMessage(days, rescheduling, languageCode);
}

String _scheduleDaysMessage(int days, bool rescheduling, String languageCode) {
  if (languageCode != 'th') {
    return rescheduling
        ? 'You can reschedule up to $days days ahead. Choose another time.'
        : 'You can schedule posts up to $days days ahead. Choose another time.';
  }
  final action =
      rescheduling ? 'เลื่อนเวลาได้ล่วงหน้า' : 'ตั้งเวลาโพสต์ล่วงหน้าได้';
  return '$actionสูงสุด $days วัน กรุณาเลือกเวลาใหม่';
}

String? postScheduleApiErrorMessage(ApiException error,
    {String? plan, bool rescheduling = false, String languageCode = 'th'}) {
  final message = _postScheduleApiErrorMessage(error, plan: plan,
      rescheduling: rescheduling, languageCode: languageCode);
  return message == null ? null : translatePostDeeEnglish(languageCode, message);
}

/// The days a `SCHEDULE_LIMIT_EXCEEDED` answer allows: its
/// `maxScheduleAheadDays` (API 2026-12-09+), else the number in its message
/// ("Posts can be scheduled up to N days in advance"), else null. Only a
/// whole number from 1 to 365 counts.
int? _scheduleLimitDaysFrom(ApiException error) {
  final days = error.maxScheduleAheadDays;
  if (days != null && days > 0) return days;
  final match = RegExp(r'\b(\d{1,3}) days\b').firstMatch(error.message);
  final parsed = int.tryParse(match?.group(1) ?? '');
  return parsed != null && parsed >= 1 && parsed <= 365 ? parsed : null;
}

String? _postScheduleApiErrorMessage(ApiException error,
    {String? plan, bool rescheduling = false, String languageCode = 'th'}) {
  if (error.code == 'PAID_PLAN_REQUIRED') {
    return getSchedulePaidPlanMessage(languageCode: languageCode);
  }
  if (error.code == platformDailyLimitReachedCode) {
    // A create or a reschedule that would go over a platform's daily limit:
    // another time is the way out.
    return platformDailyLimitMessage(error.platformDailyLimit,
        languageCode: languageCode == 'th' ? 'th' : 'en');
  }
  if (error.code == 'SCHEDULE_MUST_BE_FUTURE') {
    if (languageCode != 'th') {
      return rescheduling
          ? 'The rescheduled time must be in the future.'
          : 'The posting time must be in the future.';
    }
    return rescheduling
        ? 'เวลาที่เลื่อนต้องเป็นเวลาในอนาคต'
        : 'เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต';
  }
  if (error.code != 'SCHEDULE_LIMIT_EXCEEDED') return null;
  // The server may have observed a newer entitlement than this screen, so
  // its own number wins over the plan this screen cached.
  if (error.maxScheduleAheadDays == 0) {
    return getSchedulePaidPlanMessage(languageCode: languageCode);
  }
  final days = _scheduleLimitDaysFrom(error);
  if (days != null) {
    return _scheduleDaysMessage(days, rescheduling, languageCode);
  }
  return languageCode == 'th'
      ? 'Starter ตั้งเวลาล่วงหน้าได้ 10 วัน · Pro 15 วัน · Business 30 วัน กรุณาเลือกเวลาใหม่'
      : 'Starter can schedule up to 10 days ahead, Pro up to 15 days and Business up to 30 days. Choose another time.';
}
