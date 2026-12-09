import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/post_schedule_policy.dart';
import 'package:postdee_mobile/features/shared/publishing_availability.dart';

void main() {
  for (final languageCode in ['th', 'en']) {
    test(
        '$languageCode scheduling paid-plan message has no country-specific price text',
        () {
      final message = getSchedulePaidPlanMessage(languageCode: languageCode);
      expect(message, contains('Starter'));
      for (final priceText in ['THB', 'บาท', '199', '299', '49']) {
        expect(message, isNot(contains(priceText)));
      }
      expect(message, isNot(contains('Business')));
    });
  }

  test(
      'English scheduling copy keeps paid-plan requirement and limits unchanged',
      () {
    expect(getSchedulePaidPlanMessage(languageCode: 'en'),
        'Scheduling requires a paid plan (Starter or higher).');
    expect(getScheduleSubscriptionUnavailableMessage(languageCode: 'en'),
        'Could not verify your plan. Try again before scheduling.');
    expect(getSchedulePlanSummary(languageCode: 'en'),
        'Starter: schedule up to 10 days ahead · Pro: 15 days · Business: 30 days');
    expect(getPublishingUnavailableActionMessage(languageCode: 'en'),
        'Posting is temporarily unavailable. Please try again later.');
    expect(getSchedulePaidPlanMessage(), schedulePaidPlanMessage);
    expect(getScheduleSubscriptionUnavailableMessage(),
        scheduleSubscriptionUnavailableMessage);
    expect(getSchedulePlanSummary(), schedulePlanSummary);
    expect(getPublishingUnavailableActionMessage(),
        publishingUnavailableActionMessage);
    expect(postScheduleLimitMessage('STARTER', languageCode: 'en'),
        'You can schedule posts up to 10 days ahead. Choose another time.');
    expect(
        postScheduleLimitMessage('PRO', rescheduling: true, languageCode: 'en'),
        'You can reschedule up to 15 days ahead. Choose another time.');
    expect(postScheduleLimitMessage('BUSINESS', languageCode: 'en'),
        'You can schedule posts up to 30 days ahead. Choose another time.');
    expect(postScheduleLimitMessage('BASIC', languageCode: 'en'),
        getSchedulePaidPlanMessage(languageCode: 'en'));
  });

  test('English API schedule errors use authoritative bounds and fail closed',
      () {
    expect(
        postScheduleApiErrorMessage(
            const ApiException(
                'Posts can be scheduled up to 14 days in advance',
                code: 'SCHEDULE_LIMIT_EXCEEDED'),
            plan: 'PRO',
            rescheduling: true,
            languageCode: 'en'),
        'You can reschedule up to 14 days ahead. Choose another time.');
    expect(
        postScheduleApiErrorMessage(
            const ApiException('up to 999 days',
                code: 'SCHEDULE_LIMIT_EXCEEDED'),
            languageCode: 'en'),
        'Starter can schedule up to 10 days ahead, Pro up to 15 days and Business up to 30 days. Choose another time.');
    expect(
        postScheduleApiErrorMessage(
            const ApiException('paid', code: 'PAID_PLAN_REQUIRED'),
            languageCode: 'en'),
        getSchedulePaidPlanMessage(languageCode: 'en'));
    expect(
        postScheduleApiErrorMessage(
            const ApiException('future', code: 'SCHEDULE_MUST_BE_FUTURE'),
            rescheduling: true,
            languageCode: 'en'),
        'The rescheduled time must be in the future.');
    expect(
        postScheduleApiErrorMessage(
            const ApiException('future', code: 'SCHEDULE_MUST_BE_FUTURE'),
            languageCode: 'en'),
        'The posting time must be in the future.');
    expect(
        postScheduleApiErrorMessage(const ApiException('unrelated'),
            languageCode: 'en'),
        isNull);
  });

  for (final entry in {'STARTER': 10, 'PRO': 15, 'BUSINESS': 30}.entries) {
    test('${entry.key} includes its exact scheduling boundary', () {
      final now = DateTime.utc(2026, 10, 8, 9);
      final boundary = now.add(Duration(days: entry.value));
      expect(postScheduleLimitForPlan(entry.key), Duration(days: entry.value));
      expect(
          isPostScheduleWithinLimit(
              scheduledAt: boundary, now: now, plan: entry.key),
          isTrue);
      expect(
          isPostScheduleWithinLimit(
              scheduledAt: boundary.add(const Duration(milliseconds: 1)),
              now: now,
              plan: entry.key),
          isFalse);
      expect(
          isPostScheduleWithinLimit(
              scheduledAt: now, now: now, plan: entry.key),
          isFalse);
    });
  }

  for (final plan in <String?>[null, 'BASIC', 'FREE', 'UNKNOWN']) {
    test('does not grant scheduling to $plan', () {
      final now = DateTime.utc(2026, 10, 8, 9);
      expect(postScheduleLimitForPlan(plan), isNull);
      expect(
          isPostScheduleWithinLimit(
              scheduledAt: now.add(const Duration(days: 1)),
              now: now,
              plan: plan),
          isFalse);
    });
  }

  test('uses the backend limit when a cached Pro entitlement became Starter',
      () {
    expect(
        postScheduleApiErrorMessage(
            const ApiException(
                'Posts can be scheduled up to 14 days in advance',
                statusCode: 400,
                code: 'SCHEDULE_LIMIT_EXCEEDED'),
            plan: 'PRO'),
        'ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด 14 วัน กรุณาเลือกเวลาใหม่');
    expect(
        postScheduleApiErrorMessage(
            const ApiException(
                'Posts can be scheduled up to 30 days in advance',
                statusCode: 400,
                code: 'SCHEDULE_LIMIT_EXCEEDED'),
            rescheduling: true),
        'เลื่อนเวลาได้ล่วงหน้าสูงสุด 30 วัน กรุณาเลือกเวลาใหม่');
  });

  test('keeps unknown backend limits fail closed and paid-plan errors Thai',
      () {
    expect(
        postScheduleApiErrorMessage(
            const ApiException('unexpected', code: 'SCHEDULE_LIMIT_EXCEEDED')),
        'Starter ตั้งเวลาล่วงหน้าได้ 10 วัน · Pro 15 วัน · Business 30 วัน กรุณาเลือกเวลาใหม่');
    expect(
        postScheduleApiErrorMessage(const ApiException('paid plan',
            statusCode: 402, code: 'PAID_PLAN_REQUIRED')),
        'การตั้งเวลาโพสต์ต้องใช้แพ็กเกจแบบชำระเงิน (Starter ขึ้นไป)');
    expect(
        postScheduleApiErrorMessage(const ApiException('unrelated')), isNull);
  });

  group('server schedule-ahead days (maxScheduleAheadDays)', () {
    final now = DateTime.utc(2026, 12, 9, 9);

    test('the local table is Starter 10, Pro 15, Business 30', () {
      expect(postScheduleDaysByPlan, {'STARTER': 10, 'PRO': 15, 'BUSINESS': 30});
      expect(postScheduleLimitForPlan('STARTER'), const Duration(days: 10));
      expect(postScheduleLimitForPlan('PRO'), const Duration(days: 15));
      expect(postScheduleLimitForPlan('BUSINESS'), const Duration(days: 30));
    });

    test('a server number replaces the table for a paid plan', () {
      expect(postScheduleLimitForPlan('PRO', maxAheadDays: 20),
          const Duration(days: 20));
      expect(
          isPostScheduleWithinLimit(
              scheduledAt: now.add(const Duration(days: 20)),
              now: now,
              plan: 'PRO',
              maxAheadDays: 20),
          isTrue);
      expect(
          isPostScheduleWithinLimit(
              scheduledAt: now.add(const Duration(days: 12)),
              now: now,
              plan: 'STARTER',
              maxAheadDays: 11),
          isFalse);
      expect(
          postScheduleLimitMessage('STARTER',
              maxAheadDays: 11, languageCode: 'en'),
          'You can schedule posts up to 11 days ahead. Choose another time.');
    });

    test('0 from the server means no scheduling, and Basic never schedules',
        () {
      expect(postScheduleLimitForPlan('STARTER', maxAheadDays: 0), isNull);
      expect(postScheduleLimitForPlan('BASIC', maxAheadDays: 30), isNull);
      expect(postScheduleLimitForPlan(null, maxAheadDays: 30), isNull);
    });

    test('an unreadable server number falls back to the table', () {
      expect(postScheduleLimitForPlan('PRO', maxAheadDays: -1),
          const Duration(days: 15));
      expect(postScheduleLimitForPlan('PRO', maxAheadDays: 400),
          const Duration(days: 15));
    });

    test('the subscription extension uses the server number when present',
        () {
      SubscriptionStatusResult status(String plan, Object? days) =>
          SubscriptionStatusResult.fromJson({
            'userId': 'user-1',
            'plan': plan,
            'status': 'ACTIVE',
            'canSchedule': true,
            'canUseAiCaptions': true,
            'canUseAnalytics': false,
            'maxScheduleAheadDays': days,
          });
      final starter = status('STARTER', 10);
      expect(starter.maxScheduleAheadDays, 10);
      expect(starter.scheduleAheadLimit, const Duration(days: 10));
      expect(
          starter.allowsScheduleAt(now.add(const Duration(days: 10)), now: now),
          isTrue);
      expect(
          starter.allowsScheduleAt(now.add(const Duration(days: 11)), now: now),
          isFalse);
      final widened = status('STARTER', 12);
      expect(widened.scheduleAheadLimit, const Duration(days: 12));
      expect(widened.scheduleLimitMessage(languageCode: 'en'),
          'You can schedule posts up to 12 days ahead. Choose another time.');
      // Older servers send nothing: the table decides.
      final older = status('PRO', null);
      expect(older.maxScheduleAheadDays, isNull);
      expect(older.scheduleAheadLimit, const Duration(days: 15));
      expect(status('BASIC', 0).scheduleAheadLimit, isNull);
    });

    test('the subscription reads only whole numbers from 0 to 365', () {
      for (final bad in <Object?>[-1, 1.5, '10', 366, true, null]) {
        expect(readMaxScheduleAheadDays(bad), isNull, reason: '$bad');
      }
      for (final good in [0, 1, 15, 30, 365]) {
        expect(readMaxScheduleAheadDays(good), good);
      }
    });

    test('a SCHEDULE_LIMIT_EXCEEDED body number wins over the message', () {
      expect(
          postScheduleApiErrorMessage(
              const ApiException('Posts can be scheduled up to 10 days in advance',
                  code: 'SCHEDULE_LIMIT_EXCEEDED', maxScheduleAheadDays: 15),
              plan: 'STARTER',
              languageCode: 'en'),
          'You can schedule posts up to 15 days ahead. Choose another time.');
      expect(
          postScheduleApiErrorMessage(
              const ApiException('Posts can be scheduled up to 15 days in advance',
                  code: 'SCHEDULE_LIMIT_EXCEEDED', maxScheduleAheadDays: 15)),
          'ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด 15 วัน กรุณาเลือกเวลาใหม่');
      expect(
          postScheduleApiErrorMessage(
              const ApiException('Posts can be scheduled up to 15 days in advance',
                  code: 'SCHEDULE_LIMIT_EXCEEDED'),
              rescheduling: true,
              languageCode: 'en'),
          'You can reschedule up to 15 days ahead. Choose another time.');
      expect(
          postScheduleApiErrorMessage(
              const ApiException('Posts can be scheduled up to 0 days in advance',
                  code: 'SCHEDULE_LIMIT_EXCEEDED', maxScheduleAheadDays: 0),
              languageCode: 'en'),
          getSchedulePaidPlanMessage(languageCode: 'en'));
    });

    test('a 15-day limit reads in every interface language', () {
      const error = ApiException('Posts can be scheduled up to 15 days in advance',
          code: 'SCHEDULE_LIMIT_EXCEEDED', maxScheduleAheadDays: 15);
      for (final languageCode in ['vi', 'tl', 'ja', 'es', 'pt']) {
        final message =
            postScheduleApiErrorMessage(error, languageCode: languageCode)!;
        expect(message, contains('15'), reason: languageCode);
        expect(message, isNot(contains('You can schedule')),
            reason: languageCode);
      }
    });
  });

  // 2026-12-10: the pickers offer the plan's last calendar day, but the limit
  // is 24-hour days from now, so most of that day used to be refused.
  group('picking the last allowed day', () {
    final now = DateTime(2026, 11, 14, 10, 3);
    const limit = Duration(days: 15);

    test('the latest allowed time is rounded down to five minutes', () {
      expect(latestPostScheduleTime(now: now, limit: limit),
          DateTime(2026, 11, 29, 10, 0));
      expect(latestPostScheduleTime(now: now.toUtc(), limit: limit),
          DateTime(2026, 11, 29, 10, 0));
    });

    test('a later time on the last day becomes the latest allowed time', () {
      final picked = postScheduleTimeForPickedDay(
          day: DateTime(2026, 11, 29),
          hour: 18,
          minute: 30,
          now: now,
          limit: limit);
      expect(picked, DateTime(2026, 11, 29, 10, 0));
      expect(
          isPostScheduleWithinLimit(
              scheduledAt: picked.toUtc(), now: now, plan: 'PRO'),
          isTrue);
      // The time it replaced is refused, as a hand-picked one still is.
      expect(
          isPostScheduleWithinLimit(
              scheduledAt: DateTime(2026, 11, 29, 18, 30).toUtc(),
              now: now,
              plan: 'PRO'),
          isFalse);
    });

    test('every other case keeps the time', () {
      DateTime pick(DateTime day, int hour, int minute,
              {Duration? limit = limit}) =>
          postScheduleTimeForPickedDay(
              day: day, hour: hour, minute: minute, now: now, limit: limit);
      // An allowed time on the last day.
      expect(pick(DateTime(2026, 11, 29), 9, 15), DateTime(2026, 11, 29, 9, 15));
      // Another day.
      expect(
          pick(DateTime(2026, 11, 28), 18, 30), DateTime(2026, 11, 28, 18, 30));
      // A day past the limit is refused by the limit, not moved.
      expect(
          pick(DateTime(2026, 11, 30), 18, 30), DateTime(2026, 11, 30, 18, 30));
      // No known plan.
      expect(pick(DateTime(2026, 11, 29), 18, 30, limit: null),
          DateTime(2026, 11, 29, 18, 30));
    });
  });
}
