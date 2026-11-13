/// One date and time format for the whole app.
///
/// Both languages use the same order: day, short month, optional year, for
/// example "12 พ.ย. 2026" and "12 Nov 2026". Times are 24-hour and zero-padded
/// in both languages, with no Thai "น." suffix. Years are Gregorian.
library;

/// Short month names, index 0 = January.
const List<String> postDeeThaiMonthsShort = [
  'ม.ค.',
  'ก.พ.',
  'มี.ค.',
  'เม.ย.',
  'พ.ค.',
  'มิ.ย.',
  'ก.ค.',
  'ส.ค.',
  'ก.ย.',
  'ต.ค.',
  'พ.ย.',
  'ธ.ค.',
];

/// Short month names, index 0 = January.
const List<String> postDeeEnglishMonthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const postDeeVietnameseMonthsShort = [
  'Thg 1', 'Thg 2', 'Thg 3', 'Thg 4', 'Thg 5', 'Thg 6',
  'Thg 7', 'Thg 8', 'Thg 9', 'Thg 10', 'Thg 11', 'Thg 12',
];

const postDeeFilipinoMonthsShort = [
  'Ene', 'Peb', 'Mar', 'Abr', 'May', 'Hun',
  'Hul', 'Ago', 'Set', 'Okt', 'Nob', 'Dis',
];

List<String> postDeeShortMonths(String languageCode) => switch (languageCode) {
  'th' => postDeeThaiMonthsShort,
  'vi' => postDeeVietnameseMonthsShort,
  'tl' || 'fil' => postDeeFilipinoMonthsShort,
  _ => postDeeEnglishMonthsShort,
};

/// Date only. Thai: "12 พ.ย. 2026". English: "12 Nov 2026".
///
/// The year is dropped when [withYear] is false, or when [now] is given and
/// [value] falls in the same local year as [now].
String postDeeDate(
  DateTime value, {
  required String languageCode,
  DateTime? now,
  bool withYear = true,
}) {
  final local = value.toLocal();
  final months = postDeeShortMonths(languageCode);
  final dayMonth = '${local.day} ${months[local.month - 1]}';
  final showYear =
      withYear && (now == null || now.toLocal().year != local.year);
  return showYear ? '$dayMonth ${local.year}' : dayMonth;
}

/// 24-hour time, zero-padded, the same in both languages: "07:52".
String postDeeTime(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

/// Date and time joined by " · ". Thai: "12 พ.ย. 2026 · 17:44".
/// English: "12 Nov 2026 · 17:44".
String postDeeDateTime(
  DateTime value, {
  required String languageCode,
  DateTime? now,
  bool withYear = true,
}) {
  final date = postDeeDate(
    value,
    languageCode: languageCode,
    now: now,
    withYear: withYear,
  );
  return '$date · ${postDeeTime(value)}';
}
