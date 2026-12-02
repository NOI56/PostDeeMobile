/// Threads rules the app applies itself (2026-12-01, API.md "Threads").
library;

/// Threads takes at most 500 characters. Counted in UTF-16 units, like the
/// server's check, so an emoji may count as two.
const threadsCaptionMaxLength = 500;

/// One topic per post, without the leading '#'.
const threadsTopicMaxLength = 50;

final _topicHashtag = RegExp(r'#([\p{L}\p{M}\p{N}_]+)', unicode: true);
final _refusedTopicCharacters = RegExp(r'[.&]');
final _leadingHashesAndSpaces = RegExp(r'^[#\s]+');

/// [value] as Threads takes a topic: without '.' and '&' (Threads refuses
/// both), every leading '#' removed and trimmed, the same way the server
/// reads it, and at most 50 characters (code points). Empty means no topic.
String cleanThreadsTopic(String value) {
  var text = value
      .replaceAll(_refusedTopicCharacters, '')
      .replaceFirst(_leadingHashesAndSpaces, '')
      .trim();
  final runes = text.runes.toList();
  if (runes.length > threadsTopicMaxLength) {
    text = String.fromCharCodes(runes.take(threadsTopicMaxLength)).trim();
  }
  return text;
}

/// The topic offered for [caption]: its first hashtag, cleaned by
/// [cleanThreadsTopic], or empty when the caption has none.
String threadsTopicSuggestion(String caption) {
  final match = _topicHashtag.firstMatch(caption);
  return match == null ? '' : cleanThreadsTopic(match.group(1)!);
}
