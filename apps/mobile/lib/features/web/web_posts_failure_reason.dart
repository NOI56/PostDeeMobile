import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../posts/post_channel_failure_copy.dart';
import '../reminders/reminder_status.dart';

/// Why a failed channel of a post failed, in the member's language, for one
/// line under the caption in the website's post tables (All posts and Home,
/// competitor study 2026-12-22): a touch screen cannot hover, so the reason
/// is text in the row itself.
///
/// The words are the ones Post details shows after "สาเหตุ" for the same
/// channel: both read [postChannelFailureCopy]. The server only stores fixed,
/// safe texts here, never a raw provider message. A generic failure ("could
/// not post to this channel", "this post was not sent") or a text the app
/// does not know gives null: the row's "failed" pill already says that much.
String? webPostChannelFailureText(String message, String languageCode) {
  String text(String thai, String english) =>
      postDeeTextForLocale(languageCode, thai, english);
  final trimmed = message.trim();
  if (trimmed.isEmpty) return null;
  if (reminderErrorText(trimmed, languageCode) case final reminder?) {
    return reminder;
  }
  final copy = postChannelFailureCopy(trimmed);
  if (copy == null) return null;
  final localized = text(copy.$1, copy.$2);
  // As Post details does: a line in the wrong script for the language is
  // left out rather than shown.
  final containsThai = RegExp(r'[\u0E00-\u0E7F]').hasMatch(localized);
  if (languageCode == 'th') return containsThai ? localized : null;
  return containsThai ? null : translatePostDeeEnglish(languageCode, localized);
}

/// The reason [post]'s row shows: the first failed channel's
/// [webPostChannelFailureText], in the order the row lists its channels.
/// Null when no channel failed or no failed channel has a reason worth a
/// line.
String? webPostFailureReason(PostSummaryResult post, String languageCode) {
  final failed = [
    for (final result in post.platformResults)
      if (result.status.trim().toUpperCase() == 'FAILED') result,
  ];
  final ordered = [
    for (final platform in post.platforms)
      ...failed.where((result) => result.platform == platform),
    ...failed.where((result) => !post.platforms.contains(result.platform)),
  ];
  for (final result in ordered) {
    final message = result.errorMessage;
    if (message == null) continue;
    if (webPostChannelFailureText(message, languageCode) case final reason?) {
      return reason;
    }
  }
  return null;
}
