import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_phrase_join.dart';

import 'support/calendar_day_count_harness.dart';

// The week strip's day counts must never run into the next day's count or
// shrink to fill their column (the Japanese "1件の投稿2件の投稿" seen while
// making the Play screenshots on 2026-12-08). This file keeps the test font,
// whose square glyphs are as wide as real Japanese glyphs; the Thai and
// Latin words are checked with the app font in
// `calendar_day_count_app_font_test.dart`.

String _dayLabel(WidgetTester tester, int day) => tester
    .widget<Semantics>(find.byKey(ValueKey('calendar-day-2026-12-0$day')))
    .properties
    .label!;

String _summary(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('calendar-period-summary')))
    .data!;

void main() {
  for (final width in const [361.0, 393.0, 412.0]) {
    testWidgets('Japanese week strip shows short counts on neighbouring days '
        'at ${width}dp', (tester) async {
      await pumpCalendarWeek(tester, language: 'ja', width: width);

      expect(calendarDayCountText(tester, 9), '1件');
      expect(calendarDayCountText(tester, 10), '2件');
      expectDayCountsReadableAndApart(tester, 'ja');
    });
  }

  testWidgets('a 360dp phone still shows the number alone', (tester) async {
    await pumpCalendarWeek(tester, language: 'ja', width: 360);

    expect(calendarDayCountText(tester, 9), '1');
    expect(calendarDayCountText(tester, 10), '2');
    expectDayCountsReadableAndApart(tester, 'ja');
  });

  for (final width in const [361.0, 393.0]) {
    testWidgets('every language keeps counts readable and apart at ${width}dp',
        (tester) async {
      for (final language in const ['th', 'en', 'vi', 'tl', 'ja', 'es', 'pt']) {
        await pumpCalendarWeek(tester, language: language, width: width);
        expectDayCountsReadableAndApart(tester, language);
      }
    });
  }

  testWidgets('Japanese week summary and day labels use the Japanese comma',
      (tester) async {
    await pumpCalendarWeek(tester, language: 'ja', width: 393);

    expect(_summary(tester), '今週 3件の投稿、送信待ち 3');
    expect(_dayLabel(tester, 9), '2026年12月9日、1件の投稿');
    expect(_dayLabel(tester, 8), '2026年12月8日 今日、0件の投稿');
  });

  testWidgets('English and Thai summaries and day labels keep their wording',
      (tester) async {
    await pumpCalendarWeek(tester, language: 'en', width: 393);
    expect(_summary(tester), 'This week 3 posts, Waiting to send 3');
    expect(_dayLabel(tester, 8), '8 Dec 2026 Today, 0 posts');

    await pumpCalendarWeek(tester, language: 'th', width: 393);
    expect(_summary(tester), 'สัปดาห์นี้ 3 โพสต์, รอส่ง 3');
    expect(_dayLabel(tester, 8), '8 ธ.ค. 2026 วันนี้ มี 0 โพสต์');
  });

  test('phrases join with the separator of each interface language', () {
    const phrases = ['A', 'B', 'C'];
    expect(postDeeJoinPhrases(phrases, 'ja'), 'A、B、C');
    for (final language in const ['th', 'en', 'vi', 'tl', 'fil', 'es', 'pt']) {
      expect(postDeeJoinPhrases(phrases, language), 'A, B, C',
          reason: language);
    }
  });
}
