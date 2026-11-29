import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';

void main() {
  group('month names', () {
    test('have twelve entries starting with January', () {
      expect(postDeeThaiMonthsShort, hasLength(12));
      expect(postDeeEnglishMonthsShort, hasLength(12));
      expect(postDeeThaiMonthsShort.first, 'ม.ค.');
      expect(postDeeThaiMonthsShort.last, 'ธ.ค.');
      expect(postDeeEnglishMonthsShort.first, 'Jan');
      expect(postDeeEnglishMonthsShort.last, 'Dec');
    });
  });

  group('postDeeDate', () {
    final value = DateTime(2026, 11, 12, 17, 44);

    test('shows day, month and Gregorian year by default', () {
      expect(postDeeDate(value, languageCode: 'th'), '12 พ.ย. 2026');
      expect(postDeeDate(value, languageCode: 'en'), '12 Nov 2026');
    });

    test('treats any non-Thai language as English', () {
      expect(postDeeDate(value, languageCode: 'ko'), '12 Nov 2026');
    });

    test('withYear false always drops the year', () {
      expect(
        postDeeDate(value, languageCode: 'th', withYear: false),
        '12 พ.ย.',
      );
      expect(
        postDeeDate(
          value,
          languageCode: 'en',
          withYear: false,
          now: DateTime(2020, 1, 1),
        ),
        '12 Nov',
      );
    });

    test('drops the year when now is in the same year', () {
      final now = DateTime(2026, 1, 3, 9);
      expect(postDeeDate(value, languageCode: 'th', now: now), '12 พ.ย.');
      expect(postDeeDate(value, languageCode: 'en', now: now), '12 Nov');
    });

    test('keeps the year when now is in another year', () {
      final now = DateTime(2027, 1, 3, 9);
      expect(
        postDeeDate(value, languageCode: 'th', now: now),
        '12 พ.ย. 2026',
      );
      expect(
        postDeeDate(value, languageCode: 'en', now: now),
        '12 Nov 2026',
      );
    });

    test('does not pad single-digit days', () {
      final early = DateTime(2026, 3, 5, 8, 1);
      expect(postDeeDate(early, languageCode: 'th'), '5 มี.ค. 2026');
      expect(postDeeDate(early, languageCode: 'en'), '5 Mar 2026');
    });
  });

  group('postDeeTime', () {
    test('is 24-hour and zero-padded without a Thai suffix', () {
      expect(postDeeTime(DateTime(2026, 11, 12, 7, 52)), '07:52');
      expect(postDeeTime(DateTime(2026, 11, 12, 17, 44)), '17:44');
      expect(postDeeTime(DateTime(2026, 11, 12, 0, 0)), '00:00');
      expect(postDeeTime(DateTime(2026, 11, 12, 9, 5)), '09:05');
      expect(postDeeTime(DateTime(2026, 11, 12, 23, 59)), '23:59');
      expect(postDeeTime(DateTime(2026, 11, 12, 7, 52)), isNot(contains('น.')));
    });
  });

  group('postDeeDateTime', () {
    test('joins date and time with a middle dot', () {
      final value = DateTime(2026, 11, 12, 17, 44);
      expect(
        postDeeDateTime(value, languageCode: 'th'),
        '12 พ.ย. 2026 · 17:44',
      );
      expect(
        postDeeDateTime(value, languageCode: 'en'),
        '12 Nov 2026 · 17:44',
      );
    });

    test('applies withYear and now to the date part', () {
      final value = DateTime(2026, 11, 12, 7, 2);
      expect(
        postDeeDateTime(value, languageCode: 'th', withYear: false),
        '12 พ.ย. · 07:02',
      );
      expect(
        postDeeDateTime(value, languageCode: 'en', now: DateTime(2026, 6)),
        '12 Nov · 07:02',
      );
      expect(
        postDeeDateTime(value, languageCode: 'en', now: DateTime(2025, 6)),
        '12 Nov 2026 · 07:02',
      );
    });

    test('formats midnight', () {
      final value = DateTime(2026, 1, 1);
      expect(postDeeDateTime(value, languageCode: 'th'), '1 ม.ค. 2026 · 00:00');
      expect(postDeeDateTime(value, languageCode: 'en'), '1 Jan 2026 · 00:00');
    });

    test('converts a UTC value to local time first', () {
      final utc = DateTime.utc(2026, 12, 31, 23, 30);
      final local = utc.toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      final time = '${two(local.hour)}:${two(local.minute)}';
      expect(postDeeTime(utc), time);
      expect(
        postDeeDateTime(utc, languageCode: 'th'),
        '${local.day} ${postDeeThaiMonthsShort[local.month - 1]} '
        '${local.year} · $time',
      );
      expect(
        postDeeDateTime(utc, languageCode: 'en'),
        '${local.day} ${postDeeEnglishMonthsShort[local.month - 1]} '
        '${local.year} · $time',
      );
      expect(
        postDeeDate(utc, languageCode: 'en', now: local),
        '${local.day} ${postDeeEnglishMonthsShort[local.month - 1]}',
      );
    });

    // These literals follow `_postDateLabel` in
    // lib/features/posts/posts_screen.dart: "<day> <short month> <year> ·
    // <HH>:<mm>" in both languages, so migrating All posts changes nothing.
    test('matches the All posts list label shape', () {
      final cases = <DateTime, (String, String)>{
        DateTime(2026, 11, 12, 17, 44): (
          '12 พ.ย. 2026 · 17:44',
          '12 Nov 2026 · 17:44',
        ),
        DateTime(2026, 1, 1, 0, 0): (
          '1 ม.ค. 2026 · 00:00',
          '1 Jan 2026 · 00:00',
        ),
        DateTime(2025, 4, 9, 7, 5): (
          '9 เม.ย. 2025 · 07:05',
          '9 Apr 2025 · 07:05',
        ),
        DateTime(2027, 6, 30, 23, 59): (
          '30 มิ.ย. 2027 · 23:59',
          '30 Jun 2027 · 23:59',
        ),
        DateTime(2026, 9, 3, 12, 0): (
          '3 ก.ย. 2026 · 12:00',
          '3 Sep 2026 · 12:00',
        ),
      };
      cases.forEach((value, expected) {
        expect(postDeeDateTime(value, languageCode: 'th'), expected.$1);
        expect(postDeeDateTime(value, languageCode: 'en'), expected.$2);
      });
    });
  });
}
