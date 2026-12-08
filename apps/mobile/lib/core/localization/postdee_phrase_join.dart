import 'postdee_ui_languages.dart';

/// Separators between short phrases of one line, by canonical language
/// code. Japanese writes the ideographic comma with no space
/// ("今週 4件の投稿、送信待ち 4"); a language without an entry uses ", ".
const postDeePhraseSeparatorByLanguage = <String, String>{
  'ja': '、',
};

/// The separator between short phrases of one line in [languageCode].
String postDeePhraseSeparator(String languageCode) =>
    postDeePhraseSeparatorByLanguage[
        postDeeCanonicalLanguageCode(languageCode)] ??
    ', ';

/// Joins already translated [phrases] into one line, for example a
/// Calendar summary: "This week 4 posts, Waiting to send 4".
String postDeeJoinPhrases(Iterable<String> phrases, String languageCode) =>
    phrases.join(postDeePhraseSeparator(languageCode));
