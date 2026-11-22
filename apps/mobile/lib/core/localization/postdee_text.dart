import 'package:flutter/widgets.dart';

import 'postdee_copy_common.dart';
import 'postdee_copy_notifications.dart';
import 'postdee_copy_account.dart';
import 'postdee_copy_uploader.dart';
import 'postdee_copy_store.dart';
import 'postdee_copy_posts.dart';
import 'postdee_copy_trim.dart';
import 'postdee_localizations.dart';

String postDeeLanguageCode(BuildContext context) =>
    Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
        ?.locale
        .languageCode ??
    'th';

String postDeeText(BuildContext context, String thai, String english) =>
    postDeeTextForLocale(postDeeLanguageCode(context), thai, english);

String postDeeTextForLocale(String languageCode, String thai, String english) =>
    languageCode == 'th'
        ? thai
        : translatePostDeeEnglish(languageCode, english);

/// Only explicitly app-owned UI copy may enter this function. It never runs
/// over a widget tree, customer captions, shop text, templates or chat messages.
/// Unknown text stays byte-for-byte intact.
String translatePostDeeEnglish(String languageCode, String message) {
  final index = switch (languageCode) {
    'vi' => 0,
    'tl' || 'fil' => 1,
    _ => -1,
  };
  if (index < 0) return message;
  final direct = postDeeUiTranslations[message];
  if (direct != null) return index == 0 ? direct.$1 : direct.$2;
  for (final template in _templates) {
    final match = template.pattern.firstMatch(message);
    if (match == null || match.end != message.length) continue;
    final values = <String, String>{};
    var valid = true;
    for (var i = 0; i < template.names.length; i++) {
      final name = template.names[i];
      final value = match.group(i + 1)!;
      if (values.containsKey(name) && values[name] != value) {
        valid = false;
        break;
      }
      values[name] = value;
    }
    if (!valid) continue;
    final translated = index == 0 ? template.copy.$1 : template.copy.$2;
    return translated.replaceAllMapped(
        _placeholder, (token) => values[token.group(1)] ?? token.group(0)!);
  }
  return message;
}

final postDeeUiTranslations = Map<String, (String, String)>.unmodifiable({
  ...accountUiTranslations,
  ...uploaderUiTranslations,
  ...trimUiTranslations,
  ...storeUiTranslations,
  ...postUiTranslations,
  ...notificationUiTranslations,
  ...commonUiTranslations,
});

final _placeholder = RegExp(r'\{([a-zA-Z][a-zA-Z0-9_]*)\}');

class _CopyTemplate {
  _CopyTemplate(this.pattern, this.names, this.copy, this.specificity);
  final RegExp pattern;
  final List<String> names;
  final (String, String) copy;
  final int specificity;
}

final _templates = () {
  final result = <_CopyTemplate>[];
  for (final entry in postDeeUiTranslations.entries) {
    final tokens = _placeholder.allMatches(entry.key).toList();
    if (tokens.isEmpty) continue;
    final literal = entry.key.replaceAll(_placeholder, '');
    // A bare placeholder would turn this into a translator for arbitrary data.
    if (!RegExp('[a-zA-Z]').hasMatch(literal)) continue;
    final pattern = StringBuffer('^');
    var offset = 0;
    for (final token in tokens) {
      pattern.write(RegExp.escape(entry.key.substring(offset, token.start)));
      pattern.write('(.*?)');
      offset = token.end;
    }
    pattern.write(RegExp.escape(entry.key.substring(offset)));
    pattern.write(r'$');
    result.add(_CopyTemplate(
      RegExp(pattern.toString(), dotAll: true),
      tokens.map((token) => token.group(1)!).toList(),
      entry.value,
      literal.length,
    ));
  }
  result.sort((a, b) => b.specificity.compareTo(a.specificity));
  return result;
}();
