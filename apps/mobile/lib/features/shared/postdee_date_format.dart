/// One date and time format for the whole app.
///
/// Both languages use the same order: day, short month, optional year, for
/// example "12 พ.ย. 2026" and "12 Nov 2026". Times are 24-hour and zero-padded
/// in both languages, with no Thai "น." suffix. Years are Gregorian.
library;

import '../../core/localization/postdee_ui_languages.dart';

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

/// Spanish and Portuguese write short months in lower case: "12 nov 2026".
const postDeeSpanishMonthsShort = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun',
  'jul', 'ago', 'sept', 'oct', 'nov', 'dic',
];

const postDeePortugueseMonthsShort = [
  'jan', 'fev', 'mar', 'abr', 'mai', 'jun',
  'jul', 'ago', 'set', 'out', 'nov', 'dez',
];

/// Short month names per interface language (canonical codes). A language
/// without an entry uses English; see `docs/ADDING_A_UI_LANGUAGE.md`.
const Map<String, List<String>> postDeeShortMonthsByLanguage = {
  'th': postDeeThaiMonthsShort,
  'en': postDeeEnglishMonthsShort,
  'vi': postDeeVietnameseMonthsShort,
  'tl': postDeeFilipinoMonthsShort,
  'ja': postDeeJapaneseMonths,
  'es': postDeeSpanishMonthsShort,
  'pt': postDeePortugueseMonthsShort,
};

/// Japanese month names, the same in short and full form: "1月" to "12月".
const postDeeJapaneseMonths = [
  '1月', '2月', '3月', '4月', '5月', '6月',
  '7月', '8月', '9月', '10月', '11月', '12月',
];

List<String> postDeeShortMonths(String languageCode) =>
    postDeeShortMonthsByLanguage[postDeeCanonicalLanguageCode(languageCode)] ??
    postDeeEnglishMonthsShort;

/// Full month names per interface language (canonical codes), index 0 =
/// January. Used by the Calendar month title.
const Map<String, List<String>> postDeeFullMonthsByLanguage = {
  'th': [
    'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
    'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม',
  ],
  'en': [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ],
  'vi': [
    'Tháng 1', 'Tháng 2', 'Tháng 3', 'Tháng 4', 'Tháng 5', 'Tháng 6',
    'Tháng 7', 'Tháng 8', 'Tháng 9', 'Tháng 10', 'Tháng 11', 'Tháng 12',
  ],
  'tl': [
    'Enero', 'Pebrero', 'Marso', 'Abril', 'Mayo', 'Hunyo',
    'Hulyo', 'Agosto', 'Setyembre', 'Oktubre', 'Nobyembre', 'Disyembre',
  ],
  'ja': postDeeJapaneseMonths,
  'es': [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
  ],
  'pt': [
    'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
    'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
  ],
};

List<String> postDeeFullMonths(String languageCode) =>
    postDeeFullMonthsByLanguage[postDeeCanonicalLanguageCode(languageCode)] ??
    postDeeFullMonthsByLanguage['en']!;

/// Weekday labels per interface language (canonical codes), Monday first,
/// as the Calendar grid shows them.
const Map<String, List<String>> postDeeWeekdayLabelsByLanguage = {
  'th': ['จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส', 'อา'],
  'en': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
  'vi': ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'],
  'tl': ['Lun', 'Mar', 'Miy', 'Huw', 'Biy', 'Sab', 'Lin'],
  'ja': ['月', '火', '水', '木', '金', '土', '日'],
  'es': ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'],
  'pt': ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'],
};

List<String> postDeeWeekdayLabels(String languageCode) =>
    postDeeWeekdayLabelsByLanguage[
        postDeeCanonicalLanguageCode(languageCode)] ??
    postDeeWeekdayLabelsByLanguage['en']!;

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
  final dayMonth = postDeeDayMonth(local.day, local.month, languageCode);
  final showYear =
      withYear && (now == null || now.toLocal().year != local.year);
  if (!showYear) return dayMonth;
  return _yearFirst(languageCode)
      ? '${local.year}年$dayMonth'
      : '$dayMonth ${local.year}';
}

/// Languages that write dates year-month-day with unit marks (Japanese:
/// "2026年11月12日"). Every other language writes day, short month, year.
bool _yearFirst(String languageCode) =>
    postDeeCanonicalLanguageCode(languageCode) == 'ja';

/// Day and short month, [month] 1-12. Thai: "12 พ.ย.", English: "12 Nov",
/// Japanese: "11月12日".
String postDeeDayMonth(int day, int month, String languageCode) {
  final name = postDeeShortMonths(languageCode)[month - 1];
  return _yearFirst(languageCode) ? '$name$day日' : '$day $name';
}

/// Full month and year for a calendar title, [month] 1-12. Thai:
/// "พฤศจิกายน 2026", English: "November 2026", Japanese: "2026年11月".
String postDeeMonthYear(int month, int year, String languageCode) {
  final name = postDeeFullMonths(languageCode)[month - 1];
  return _yearFirst(languageCode) ? '$year年$name' : '$name $year';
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
