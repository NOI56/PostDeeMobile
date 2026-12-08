import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';

/// Helpers for the Calendar week strip's day counts
/// (`calendar_day_count_test.dart`, `calendar_day_count_app_font_test.dart`).
///
/// The week of Monday 7 December 2026 opens on Tuesday the 8th, with one post
/// on Wednesday the 9th and two on Thursday the 10th: neighbouring days.

final calendarDayCountNow = DateTime(2026, 12, 8, 9);

ScheduledPostResult _post(String id, DateTime date) => ScheduledPostResult(
      id: id,
      caption: id,
      videoS3Key: 'uploads/$id.mp4',
      platforms: const ['TIKTOK'],
      scheduledAt: date,
      status: 'QUEUED',
      createdAt: date.subtract(const Duration(days: 1)),
    );

final _posts = [
  _post('wed', DateTime(2026, 12, 9, 12)),
  _post('thu-a', DateTime(2026, 12, 10, 12)),
  _post('thu-b', DateTime(2026, 12, 10, 13)),
];

/// The Calendar in [language] on a phone [width] dp wide, week view.
Future<void> pumpCalendarWeek(WidgetTester tester,
    {required String language, required double width}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    locale: Locale(language),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(
      body: CalendarScreen(
          now: () => calendarDayCountNow, loadScheduledPosts: () async => _posts),
    ),
  ));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Finder calendarDayCell(int day) =>
    find.byKey(ValueKey('calendar-day-feedback-2026-12-$day'));

/// The count under the date: the cell's last text.
Finder calendarDayCount(int day) =>
    find.descendant(of: calendarDayCell(day), matching: find.byType(Text)).last;

String calendarDayCountText(WidgetTester tester, int day) =>
    tester.widget<Text>(calendarDayCount(day)).data!;

/// The counts of the 9th and 10th are drawn at full size, each inside its
/// own column, at least 2 dp apart.
void expectDayCountsReadableAndApart(WidgetTester tester, String language) {
  for (final day in const [9, 10]) {
    final cell = tester.getRect(calendarDayCell(day));
    final drawn = tester.getRect(calendarDayCount(day));
    final natural = tester.getSize(calendarDayCount(day));
    expect(drawn.width, closeTo(natural.width, 0.01),
        reason: '$language day $day count is shrunk to fit');
    expect(drawn.left, greaterThanOrEqualTo(cell.left),
        reason: '$language day $day count leaves its column');
    expect(drawn.right, lessThanOrEqualTo(cell.right),
        reason: '$language day $day count leaves its column');
  }
  final gap = tester.getRect(calendarDayCount(10)).left -
      tester.getRect(calendarDayCount(9)).right;
  expect(gap, greaterThanOrEqualTo(2),
      reason: '$language neighbouring counts touch');
}
