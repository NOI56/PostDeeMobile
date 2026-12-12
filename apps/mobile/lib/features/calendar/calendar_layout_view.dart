import 'package:flutter/widgets.dart';

import '../../core/network/postdee_api_client.dart';
import '../shared/post_send_groups.dart';

/// What [CalendarScreen.layoutBuilder] draws: the Calendar's state for the
/// period on screen and the actions its phone layout uses.
///
/// The website's wide Calendar page draws a month grid and a side panel
/// instead of the phone layout, but it must load, refresh, filter and
/// choose account sets exactly as the phone does. The screen keeps all of
/// that and hands the layout this snapshot, rebuilt on every change.
class CalendarLayoutView {
  const CalendarLayoutView({
    required this.today,
    required this.selectedDay,
    required this.isWeekView,
    required this.periodStart,
    required this.periodEnd,
    required this.platformFilter,
    required this.isLoading,
    required this.isBusy,
    required this.hasLoaded,
    required this.periodCovered,
    required this.posts,
    this.rowOf,
    required this.displayTimeOf,
    required this.dayLabel,
    required this.periodSummary,
    required this.nextPostDay,
    required this.selectedDayIsPast,
    required this.accountSets,
    required this.shownAccountSet,
    required this.updateStatus,
    required this.errorNotice,
    required this.periodStatus,
    required this.cover,
    required this.selectDay,
    required this.changePeriod,
    required this.showWeek,
    required this.filterByPlatform,
    required this.showToday,
    required this.refresh,
    required this.chooseAccountSet,
  });

  /// Today in the display time zone, without a time.
  final DateTime today;

  /// The day the panel shows, without a time. Always set: today until the
  /// seller picks another day or the first load finds an upcoming post.
  final DateTime selectedDay;
  final bool isWeekView;

  /// First and last day of the period on screen: the selected day's month,
  /// or its Monday-first week.
  final DateTime periodStart;
  final DateTime periodEnd;

  /// `all` or a platform API value.
  final String platformFilter;

  /// The first read is running and nothing has loaded yet.
  final bool isLoading;

  /// Any read is running (the first one or a refresh).
  final bool isBusy;
  final bool hasLoaded;

  /// The period's posts have arrived. False while an older period is still
  /// loading or its read failed: it must not look empty.
  final bool periodCovered;

  /// Posts of the account set on screen that pass the channel filter, in
  /// display order, one per row: posts sent together at the same time are
  /// one post here that carries every channel (`post_send_groups.dart`).
  final List<CalendarPostResult> posts;

  /// The posts a row of [posts] stands for; null treats each post as its
  /// own row. Read it through [rowFor].
  final PostSendGroup<CalendarPostResult> Function(CalendarPostResult shown)?
      rowOf;

  /// The posts [shown] stands for: itself, or every channel sent together.
  PostSendGroup<CalendarPostResult> rowFor(CalendarPostResult shown) =>
      rowOf?.call(shown) ?? PostSendGroup<CalendarPostResult>([shown]);

  /// When a post sits on the calendar (published time for finished posts,
  /// else the scheduled time), in the display time zone.
  final DateTime Function(CalendarPostResult post) displayTimeOf;

  /// The phone's screen-reader label for a day cell ("12 พ.ย. 2026 มี 2 โพสต์").
  final String Function(DateTime day) dayLabel;

  /// "เดือนนี้ 3 โพสต์ · รอส่ง 1", or null while the period is not covered.
  final String? periodSummary;

  /// The next day after [selectedDay] with a post, for an empty day's link.
  final DateTime? nextPostDay;
  final bool selectedDayIsPast;

  /// The seller's account sets while the calendar shows its account card
  /// (two or more, or one while more are on sale); empty otherwise.
  final List<SocialAccountSet> accountSets;

  /// The set the calendar shows, or null while it shows every post.
  final int? shownAccountSet;

  /// Refresh progress for screen readers ("กำลังอัปเดต…").
  final String updateStatus;

  /// The phone's error notice with its retry (stale data or a failed first
  /// read), or null.
  final Widget? errorNotice;

  /// The phone's loading row or error for a period whose posts have not
  /// arrived, or null.
  final Widget? periodStatus;

  /// The post's cover or still frame, [width] wide at 9:16.
  final Widget Function(CalendarPostResult post, double width) cover;

  final ValueChanged<DateTime> selectDay;

  /// Moves one month (or week) back for -1 and forward for 1.
  final ValueChanged<int> changePeriod;
  final ValueChanged<bool> showWeek;
  final ValueChanged<String> filterByPlatform;
  final VoidCallback showToday;

  /// Reads everything again; null while a read is running.
  final VoidCallback? refresh;

  /// Opens the account-set picker; null while no account card shows.
  final VoidCallback? chooseAccountSet;

  SocialAccountSet? get shownAccountSetEntry {
    for (final set in accountSets) {
      if (set.setNumber == shownAccountSet) return set;
    }
    return accountSets.isEmpty ? null : accountSets.first;
  }

  /// The posts on [day], in display order.
  List<CalendarPostResult> postsOn(DateTime day) => [
        for (final post in posts)
          if (_sameDay(displayTimeOf(post), day)) post,
      ];

  static bool _sameDay(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}
