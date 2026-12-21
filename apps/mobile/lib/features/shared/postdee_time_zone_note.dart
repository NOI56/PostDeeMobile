import 'package:flutter/widgets.dart';

import '../../core/localization/postdee_text.dart';

/// "GMT+7", "GMT+5:30", "GMT-3" or "GMT" for a UTC [offset].
String postDeeGmtOffsetLabel(Duration offset) {
  if (offset == Duration.zero) return 'GMT';
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  final tail = rest == 0 ? '' : ':${rest.toString().padLeft(2, '0')}';
  return 'GMT$sign$hours$tail';
}

/// One short line saying that the times on a page are the member's own
/// clock time, for example "เวลาตามเครื่องคุณ (GMT+7)". PostDee serves many
/// countries and stores every time in UTC, so pages that show or pick a time
/// name the zone once. [now] is for tests.
String postDeeLocalTimeZoneNote(BuildContext context, {DateTime? now}) {
  final zone = postDeeGmtOffsetLabel((now ?? DateTime.now()).timeZoneOffset);
  return postDeeText(
    context,
    'เวลาตามเครื่องคุณ ($zone)',
    'Times in your time zone ($zone)',
  );
}
