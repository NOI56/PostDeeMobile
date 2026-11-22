import 'package:flutter/widgets.dart';

import '../../core/localization/postdee_text.dart';

/// Copy for trimming a clip to a channel's time limit. English strings are
/// translated through `trimUiTranslations` (`postdee_copy_trim.dart`).
String trimText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// Whole seconds as m:ss ("1:30", "10:00"), like the clip split screen. Used
/// for a clip's length and a channel's limit in the choice sheet.
String formatTrimClock(double seconds) {
  final milliseconds = _milliseconds(seconds);
  final wholeSeconds = milliseconds ~/ 1000;
  return '${wholeSeconds ~/ 60}:${(wholeSeconds % 60).toString().padLeft(2, '0')}';
}

/// m:ss.t ("1:29.5"), so a part's ends and length show tenths of a second.
/// Tenths are cut, never rounded up, so an end is never drawn past a limit.
String formatTrimTime(double seconds) {
  final milliseconds = _milliseconds(seconds);
  final tenths = milliseconds ~/ 100;
  final wholeSeconds = tenths ~/ 10;
  return '${wholeSeconds ~/ 60}:${(wholeSeconds % 60).toString().padLeft(2, '0')}.${tenths % 10}';
}

int _milliseconds(double seconds) =>
    seconds.isFinite && seconds > 0 ? (seconds * 1000).round() : 0;

/// "TikTok · YouTube Shorts": channel names in the order given.
String joinTrimChannelNames(Iterable<String> names) => names.join(' · ');
