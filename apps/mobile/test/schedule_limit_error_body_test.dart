import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/post_schedule_policy.dart';

// Schedule-ahead days (owner, 2026-12-09): Starter 10, Pro 15, Business 30.
// The API names its number in `maxScheduleAheadDays` on the subscription and
// on `SCHEDULE_LIMIT_EXCEEDED` answers.

Future<ApiException> _refusal(Map<String, Object?> body) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final serverTask = () async {
    final request = await server.first;
    await utf8.decoder.bind(request).join();
    request.response
      ..statusCode = HttpStatus.badRequest
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
  }();
  try {
    final client = PostDeeApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}',
      authTokenProvider: () async => 'owner-token',
    );
    try {
      await client.loadCurrentSubscription();
    } on ApiException catch (error) {
      await serverTask;
      return error;
    }
    fail('Expected an ApiException');
  } finally {
    await server.close(force: true);
  }
}

void main() {
  test('a SCHEDULE_LIMIT_EXCEEDED body carries its schedule-ahead days',
      () async {
    final error = await _refusal({
      'status': 'error',
      'code': 'SCHEDULE_LIMIT_EXCEEDED',
      'message': 'Posts can be scheduled up to 15 days in advance',
      'maxScheduleAheadDays': 15,
    });
    expect(error.statusCode, 400);
    expect(error.code, 'SCHEDULE_LIMIT_EXCEEDED');
    expect(error.maxScheduleAheadDays, 15);
    expect(postScheduleApiErrorMessage(error, plan: 'BUSINESS'),
        'ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด 15 วัน กรุณาเลือกเวลาใหม่');
    expect(postScheduleApiErrorMessage(error, languageCode: 'en'),
        'You can schedule posts up to 15 days ahead. Choose another time.');
  });

  test('a malformed or missing number reads as null', () async {
    for (final value in <Object?>[-3, 2.5, '15', 900]) {
      final error = await _refusal({
        'status': 'error',
        'code': 'SCHEDULE_LIMIT_EXCEEDED',
        'message': 'Posts can be scheduled up to 10 days in advance',
        'maxScheduleAheadDays': value,
      });
      expect(error.maxScheduleAheadDays, isNull, reason: '$value');
      // The message still names the days.
      expect(postScheduleApiErrorMessage(error, languageCode: 'en'),
          'You can schedule posts up to 10 days ahead. Choose another time.');
    }
    final older = await _refusal({
      'status': 'error',
      'code': 'SCHEDULE_LIMIT_EXCEEDED',
      'message': 'Posts can be scheduled up to 10 days in advance',
    });
    expect(older.maxScheduleAheadDays, isNull);
  });

  test('other answers never carry schedule-ahead days', () async {
    final error = await _refusal({
      'status': 'error',
      'code': 'PAID_PLAN_REQUIRED',
      'message': 'Paid plan required',
      'maxScheduleAheadDays': 0,
    });
    expect(error.maxScheduleAheadDays, isNull);
  });

  test('the subscription status reads maxScheduleAheadDays', () {
    Map<String, Object?> status(Object? days) => {
          'userId': 'user-1',
          'plan': 'PRO',
          'status': 'ACTIVE',
          'canSchedule': true,
          'canUseAiCaptions': true,
          'canUseAnalytics': false,
          if (days != null) 'maxScheduleAheadDays': days,
        };
    expect(SubscriptionStatusResult.fromJson(status(15)).maxScheduleAheadDays,
        15);
    expect(SubscriptionStatusResult.fromJson(status(0)).maxScheduleAheadDays,
        0);
    expect(SubscriptionStatusResult.fromJson(status(null)).maxScheduleAheadDays,
        isNull);
    expect(SubscriptionStatusResult.fromJson(status(-1)).maxScheduleAheadDays,
        isNull);
    expect(SubscriptionStatusResult.fromJson(status(7.5)).maxScheduleAheadDays,
        isNull);
  });
}
