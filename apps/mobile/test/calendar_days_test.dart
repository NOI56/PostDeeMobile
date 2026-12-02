import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/shared/calendar_days.dart';

void main() {
  group('addCalendarDays', () {
    test('moves by dates and lands on local midnight', () {
      expect(addCalendarDays(DateTime(2026, 4, 4, 23, 30), 1),
          DateTime(2026, 4, 5));
      expect(addCalendarDays(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 1));
      expect(addCalendarDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
      expect(addCalendarDays(DateTime(2026, 3, 1), -1), DateTime(2026, 2, 28));
      expect(addCalendarDays(DateTime(2026, 10, 3), 30), DateTime(2026, 11, 2));
    });
  });

  group('calendarDaysBetween', () {
    test('counts dates, not 24-hour blocks', () {
      expect(
          calendarDaysBetween(
              DateTime(2026, 10, 3, 23, 59), DateTime(2026, 10, 4, 0, 1)),
          1);
      expect(
          calendarDaysBetween(DateTime(2026, 10, 3), DateTime(2026, 10, 3, 23)),
          0);
      expect(calendarDaysBetween(DateTime(2026, 10, 3), DateTime(2026, 11, 2)),
          30);
      expect(calendarDaysBetween(DateTime(2026, 10, 5), DateTime(2026, 10, 3)),
          -2);
    });
  });

  // A day is 23 or 25 hours long on a daylight-saving change, so adding
  // 24-hour Durations to a schedule date saves the wrong date in Australia
  // and New Zealand. The tests run in a zone without daylight saving, so this
  // keeps the schedule screens on the calendar helpers instead.
  test('schedule screens never add 24-hour days to a date', () {
    const files = [
      'lib/features/uploader/uploader_screen.dart',
      'lib/features/uploader/publish_separate_schedule.dart',
      'lib/features/uploader/publish_schedule_panel.dart',
      'lib/features/uploader/clip_group_review_parts.dart',
      'lib/features/uploader/clip_group_review_screen.dart',
      'lib/features/web_composer/web_composer_screen.dart',
    ];
    final dayMath =
        RegExp(r'(today|first|_today\(\)|\))\s*\.add\((const )?Duration\(days|'
            r'today\.add\((limit|postScheduleLimitForPlan)|'
            r'first\.add\(postScheduleLimitForPlan|'
            r'\.difference\(today\)\s*\.inDays');
    final found = <String>[];
    for (final path in files) {
      final lines = File(path).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        // Join with the next line: `.add(...)` often starts a new line.
        final text =
            lines[i] + (i + 1 < lines.length ? lines[i + 1].trim() : '');
        if (dayMath.hasMatch(text)) found.add('$path:${i + 1}');
      }
    }
    expect(found, isEmpty);
  });
}
