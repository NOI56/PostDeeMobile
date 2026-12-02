/// Calendar-day arithmetic for schedule dates (audit run-4 finding ก5).
///
/// `date.add(Duration(days: n))` adds n x 24 hours. Across a daylight-saving
/// change (Australia, New Zealand) a day is 23 or 25 hours long, so midnight
/// plus 24 hours can land on the same date or skip one, and "Tomorrow" or a
/// picked date was saved one day off. These helpers count dates instead.
library;

/// Local midnight of the day [days] calendar days after [date]'s local date.
/// [date] is read as a local date; give a local `DateTime`.
DateTime addCalendarDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

/// Whole calendar days from [from]'s date to [to]'s date, ignoring the time
/// of day and any daylight-saving change between them.
int calendarDaysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;
