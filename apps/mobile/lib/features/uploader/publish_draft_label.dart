/// How a saved draft is named in lists, shared by Home and the drafts sheet.
///
/// The caption names a draft. Without one, a raw camera file name such as
/// "1000001914.mp4" tells the seller nothing, so the save time does.
library;

import '../shared/postdee_date_format.dart';
import '../../core/localization/postdee_text.dart';

final _videoFileName =
    RegExp(r'\.(mp4|mov|m4v|3gp|3gpp|webm|mkv|avi)$', caseSensitive: false);

/// Short save time in the phone's local time zone: the clock for today,
/// otherwise the app's short date as well ("11 พ.ย. 17:05"), with the year
/// only when it is not the current one.
String draftSavedAtLabel(DateTime savedAt,
    {required DateTime now, required bool thai, String? languageCode}) {
  final code = languageCode ?? (thai ? 'th' : 'en');
  final local = savedAt.toLocal();
  final today = now.toLocal();
  final sameDay = local.year == today.year &&
      local.month == today.month &&
      local.day == today.day;
  final clock = postDeeTime(local);
  final day = sameDay
      ? postDeeTextForLocale(code, 'วันนี้', 'today')
      : postDeeDate(local, languageCode: code, now: now);
  return code == 'th' ? '$day $clock' : '$day, $clock';
}

/// Whether [title] says nothing about the draft, so its save time names it.
bool draftNeedsSaveTimeTitle({
  required String title,
  required bool hasCaptionTitle,
  required String videoName,
}) {
  if (hasCaptionTitle) return false;
  final trimmed = title.trim();
  return trimmed.isEmpty ||
      trimmed == videoName.trim() ||
      _videoFileName.hasMatch(trimmed);
}

/// "ฉบับร่าง วันนี้ 14:20" for a draft, "ชุดคลิป …" for a clip set.
String draftSaveTimeTitle(String savedAt,
        {required bool isGroup, required bool thai, String? languageCode}) =>
    isGroup
        ? postDeeTextForLocale(languageCode ?? (thai ? 'th' : 'en'),
            'ชุดคลิป $savedAt', 'Clip group from $savedAt')
        : postDeeTextForLocale(languageCode ?? (thai ? 'th' : 'en'),
            'ฉบับร่าง $savedAt', 'Draft from $savedAt');
