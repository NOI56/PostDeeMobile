import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';

/// Every interface language other than Thai and English reads app-owned copy
/// from the catalogs keyed by the English message (`postdee_text.dart`). A
/// bilingual call site whose English text has no catalog entry shows English
/// to Vietnamese, Filipino, Japanese, Spanish and Portuguese members; the
/// 2026-12-08 pre-launch audit found over 30 of them.
///
/// This guard reads the source of `lib/` and finds the English half of
/// app-owned copy in three shapes:
/// - a call argument holding a Thai literal followed by one holding the
///   English literal (`postDeeText(context, 'ไทย', 'English')`, `_text(...)`,
///   `uploaderText(...)`, ternaries included);
/// - a Thai-keyed map entry (`'ไทย': 'English'`), as in the per-feature
///   `_englishMessages` tables;
/// - a named argument starting with `english` (`englishTitle: '...'`).
/// Each English literal must have its own catalog key, or match a
/// `{placeholder}` template only where the code interpolates a value: a
/// template that swallows English words ("Remove {label}" for "Remove cover
/// image") leaves half the sentence in English, so it does not count.
///
/// Every catalog has the same keys as the master list (enforced by
/// `japanese_ui_copy_test.dart` and `spanish_portuguese_ui_copy_test.dart`),
/// so the master list stands for all of them.
void main() {
  test('every English literal at a bilingual call site has a catalog entry',
      () {
    final gaps = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    var checked = 0;
    final allowedSeen = <(String, String)>{};
    for (final file in files) {
      final path = file.path.replaceAll('\\', '/');
      if (_excluded.any(path.contains)) continue;
      for (final copy in _findEnglishCopy(file.readAsStringSync())) {
        checked++;
        if (_allowed.contains((path, copy.display))) {
          allowedSeen.add((path, copy.display));
          continue;
        }
        if (!_isCatalogued(copy)) gaps.add('$path:${copy.line}  ${copy.display}');
      }
    }
    // The scan must keep seeing the call sites, or it guards nothing.
    expect(checked, greaterThan(2500));
    expect(_allowed.difference(allowedSeen), isEmpty,
        reason: 'Allow-list entries whose call site changed or went away');
    expect(gaps, isEmpty,
        reason: 'English copy without a catalog entry. Add it to a '
            'postdee_copy_*.dart catalog with Vietnamese, Filipino, Japanese, '
            'Spanish and Portuguese text:\n${gaps.join('\n')}');
  });

  test('the scan sees each call-site shape and ignores ids', () {
    const source = r'''
String a(BuildContext context, int n) => postDeeText(context, 'ไทย', 'Missing message');
String b() => _text('ไทย', flag ? 'Also missing' : 'Choose a date');
const m = {'ไทย': 'Map missing'};
final c = _confirm(title: 'ไทย', englishTitle: 'Named missing');
final d = _retry(_text('ไทย', 'Choose a date'), 'home-retry-key', go);
final e = _text('ไทย $n', '$n ${n == 1 ? 'widget' : 'widgets'} missing');
final f = _text('ไทย', 'Remove cover thing');
''';
    final copies = _findEnglishCopy(source);
    expect(copies.map((copy) => copy.display), [
      'Missing message',
      'Also missing',
      'Choose a date',
      'Map missing',
      'Named missing',
      'Choose a date',
      '{n} widget missing | {n} widgets missing',
      'Remove cover thing',
    ]);
    expect(copies.where(_isCatalogued).map((copy) => copy.display),
        ['Choose a date', 'Choose a date']);
  });

  test('copy fixed on 2026-12-08 reads in the member\'s language', () {
    const fixed = [
      'Use the shared caption?',
      'Choose a date and time for every clip.',
      'Review each clip',
      'Uses the shared caption',
      'Custom caption',
      'Write a caption',
      'Next: Choose posting times',
      'Next: Review and confirm',
      'This send uses 1 post credit',
      'This send uses 3 post credits',
      'Preparing clip...',
      'Preparing clip 40%',
      'Wait for the clip to finish preparing, then tap Next again.',
      'Wait for the clip to finish preparing, then save the draft.',
      'Wait for the clip to finish preparing, then ask AI for a caption.',
      '1 credit was used to generate these results. Viewing or applying them costs no more.',
      '2 credits were used to generate these results. Viewing or applying them costs no more.',
      'No credits were used for these results. Viewing or applying them costs no more.',
      'Only you and people you explicitly share with can watch this video.',
      'Anyone with the link can watch and share the link.',
      'Anyone can watch. This video may appear in search or recommendations.',
      'Stop preparation',
      'Stopping...',
      'Check the channel first',
      'The earlier result could not be confirmed. If the video is already posted, sending again creates a duplicate.',
      'Post again',
      '1 link',
      '4 links',
      'Anuphan • Sample text',
      'System • Sample text',
      'Add cover image',
      'Change cover image',
      'Remove cover image',
      'Remove background image',
      '1 second too long',
      'Not enough AI credits. 2 credits required. Use Standard mode or upgrade your plan.',
    ];
    // "link" reads the same in Filipino and Portuguese.
    const sameWord = {('tl', '1 link'), ('pt', '1 link'), ('pt', '4 links')};
    for (final language in ['vi', 'tl', 'ja', 'es', 'pt']) {
      for (final english in fixed) {
        final shown = translatePostDeeEnglish(language, english);
        if (!sameWord.contains((language, english))) {
          expect(shown, isNot(english), reason: '$language: $english');
        }
        // No English word may survive a template ("Xóa cover image").
        for (final word in ['cover', 'background', 'shared', 'caption?']) {
          if (language == 'tl' && word != 'shared') continue;
          expect(shown.contains(' $word '), isFalse,
              reason: '$language: $english -> $shown');
        }
      }
    }
    expect(translatePostDeeEnglish('vi', 'Remove cover image'), 'Xóa ảnh bìa');
    expect(translatePostDeeEnglish('ja', '1 link'), 'リンク1件');
  });
}

/// Paths the scan skips, each with its own per-language tables.
const _excluded = [
  // Legal summaries: postdee_legal_translations.dart.
  'lib/features/legal/',
  // The catalogs themselves.
  'lib/core/localization/',
  // Platform, country and caption-language names: generated tables.
  '.generated.dart',
  // Country names per language live beside the country list.
  'lib/features/auth/phone_verification_countries.dart',
];

/// English built from helpers the scan cannot follow; each one is translated
/// whole at run time by a `{count}` template (checked by its own tests).
const _allowed = {
  // "Send OTP (wait 30 seconds)": `_resendWaitInEnglish` adds the wait.
  ('lib/features/auth/phone_verification_screen.dart', 'Send OTP ({_resendWaitInEnglish})'),
  ('lib/features/auth/phone_verification_screen.dart', 'Resend code ({_resendWaitInEnglish})'),
};

final _thai = RegExp('[\u0E00-\u0E7F]');
final _latin = RegExp('[A-Za-z]');
final _identifier = RegExp(r'^[a-z][a-z0-9_.\-]*$');
final _placeholder = RegExp(r'\{([a-zA-Z][a-zA-Z0-9_]*)\}');
final _plural = RegExp(
    r'''^\s*[\w.!]+\s*==\s*'?1'?\s*\?\s*'([^'\\$]*)'\s*:\s*'([^'\\$]*)'\s*$''');

/// One piece of a string literal: text, an interpolated value, or a
/// `${n == 1 ? 'one' : 'many'}` choice.
sealed class _Part {}

class _Text extends _Part {
  _Text(this.text);
  final String text;
}

class _Value extends _Part {
  _Value(this.source);
  final String source;
}

class _Choice extends _Part {
  _Choice(this.one, this.many);
  final String one;
  final String many;
}

class _Token {
  _Token.char(this.char, this.offset) : parts = const [];
  _Token.string(this.parts, this.offset) : char = null;
  final String? char;
  final List<_Part> parts;
  final int offset;
  bool get isString => char == null;
  String get plain => parts.whereType<_Text>().map((p) => p.text).join();
}

/// An English literal found at a call site, with its singular and plural
/// readings when it chooses a word by count.
class _EnglishCopy {
  _EnglishCopy(this.parts, this.line);
  final List<_Part> parts;
  final int line;

  /// The text with every interpolated value as `7` (no letters, so a
  /// template must leave it in a placeholder), once per reading.
  List<String> get samples {
    String render(bool plural) => parts
        .map((p) => switch (p) {
              _Text(:final text) => text,
              _Value() => '7',
              _Choice(:final one, :final many) => plural ? many : one,
            })
        .join();
    return parts.any((p) => p is _Choice)
        ? [render(false), render(true)]
        : [render(true)];
  }

  String get display {
    String render(bool many) => parts
        .map((p) => switch (p) {
              _Text(:final text) => text,
              _Value(:final source) => '{$source}',
              _Choice(:final one, many: final plural) => many ? plural : one,
            })
        .join();
    return parts.any((p) => p is _Choice)
        ? '${render(false)} | ${render(true)}'
        : render(true);
  }
}

/// Whether every reading of [copy] has a key of its own in the master list,
/// or a template whose placeholders hold only the interpolated values.
bool _isCatalogued(_EnglishCopy copy) =>
    copy.samples.every((sample) => _catalogued(sample));

bool _catalogued(String message) {
  if (postDeeUiTranslations.containsKey(message)) return true;
  for (final template in _templates) {
    final match = template.pattern.firstMatch(message);
    if (match == null) continue;
    // The first match is the one the app uses (most specific first).
    for (var i = 1; i <= match.groupCount; i++) {
      if (_latin.hasMatch(match.group(i)!)) return false;
    }
    return true;
  }
  return false;
}

class _Template {
  _Template(this.pattern, this.specificity);
  final RegExp pattern;
  final int specificity;
}

final List<_Template> _templates = () {
  final result = <_Template>[];
  for (final key in postDeeUiTranslations.keys) {
    final tokens = _placeholder.allMatches(key).toList();
    if (tokens.isEmpty) continue;
    final literal = key.replaceAll(_placeholder, '');
    if (!_latin.hasMatch(literal)) continue;
    final pattern = StringBuffer('^');
    var offset = 0;
    for (final token in tokens) {
      pattern.write(RegExp.escape(key.substring(offset, token.start)));
      pattern.write('(.*?)');
      offset = token.end;
    }
    pattern.write(RegExp.escape(key.substring(offset)));
    pattern.write(r'$');
    result.add(_Template(
        RegExp(pattern.toString(), dotAll: true), literal.length));
  }
  result.sort((a, b) => b.specificity.compareTo(a.specificity));
  return result;
}();

/// The English halves of app-owned copy in [source] (see the file comment).
List<_EnglishCopy> _findEnglishCopy(String source) {
  final tokens = _merge(_lex(source));
  final found = <int, _EnglishCopy>{};
  int line(int offset) => '\n'.allMatches(source.substring(0, offset)).length + 1;
  void add(_Token token) {
    if (!_latin.hasMatch(token.plain) || _thai.hasMatch(token.plain)) return;
    if (_identifier.hasMatch(token.plain) &&
        token.parts.every((part) => part is _Text)) {
      return;
    }
    found.putIfAbsent(
        token.offset, () => _EnglishCopy(token.parts, line(token.offset)));
  }

  bool isThai(_Token token) => token.isString && _thai.hasMatch(token.plain);

  // Thai-keyed map entries.
  for (var i = 0; i + 3 < tokens.length; i++) {
    final (key, colon, value, after) =
        (tokens[i], tokens[i + 1], tokens[i + 2], tokens[i + 3]);
    if (isThai(key) &&
        colon.char == ':' &&
        value.isString &&
        (after.char == ',' || after.char == '}')) {
      add(value);
    }
  }

  // Call arguments.
  const opening = {'(', '[', '{'};
  const closing = {')', ']', '}'};
  for (var i = 0; i < tokens.length; i++) {
    if (tokens[i].char != '(') continue;
    // Each argument with the depth of its tokens inside the argument.
    final arguments = <List<(_Token, int)>>[[]];
    var depth = 0;
    for (var j = i + 1; j < tokens.length; j++) {
      final token = tokens[j];
      if (closing.contains(token.char)) {
        if (depth == 0) break;
        depth--;
      } else if (depth == 0 && token.char == ',') {
        arguments.add([]);
        continue;
      }
      arguments.last.add((token, depth));
      if (opening.contains(token.char)) depth++;
    }
    for (final argument in arguments) {
      final head = argument
          .take(30)
          .map((entry) => entry.$1.char ?? '"')
          .join();
      if (RegExp(r'^english\w*:').hasMatch(head)) {
        for (final (token, _) in argument) {
          if (token.isString) add(token);
        }
      }
    }
    for (var k = 0; k + 1 < arguments.length; k++) {
      final thai = arguments[k];
      final english = arguments[k + 1];
      if (!thai.any((entry) => entry.$2 == 0 && isThai(entry.$1))) continue;
      if (english.any((entry) => isThai(entry.$1))) continue;
      final head =
          english.take(30).map((entry) => entry.$1.char ?? '"').join();
      if (RegExp(r'^[A-Za-z_]\w*:').hasMatch(head)) continue; // key: ...
      for (final (token, tokenDepth) in english) {
        if (tokenDepth == 0 && token.isString) add(token);
      }
    }
  }
  final offsets = found.keys.toList()..sort();
  return [for (final offset in offsets) found[offset]!];
}

/// Joins adjacent string literals ('a' 'b') and drops whitespace.
List<_Token> _merge(List<_Token> tokens) {
  final result = <_Token>[];
  for (final token in tokens) {
    if (!token.isString && token.char!.trim().isEmpty) continue;
    if (token.isString && result.isNotEmpty && result.last.isString) {
      final previous = result.removeLast();
      result.add(_Token.string(
          [...previous.parts, ...token.parts], previous.offset));
    } else {
      result.add(token);
    }
  }
  return result;
}

/// A small Dart lexer: string literals (raw, triple-quoted, with
/// interpolation) and single characters; comments are skipped.
List<_Token> _lex(String source) {
  final tokens = <_Token>[];
  final length = source.length;
  var i = 0;
  bool isWordChar(String c) => RegExp(r'[A-Za-z0-9_$]').hasMatch(c);
  while (i < length) {
    if (source.startsWith('//', i)) {
      final end = source.indexOf('\n', i);
      i = end < 0 ? length : end;
      continue;
    }
    if (source.startsWith('/*', i)) {
      final end = source.indexOf('*/', i + 2);
      i = end < 0 ? length : end + 2;
      continue;
    }
    final start = i;
    var raw = false;
    if ((source[i] == 'r' || source[i] == 'R') &&
        i + 1 < length &&
        (source[i + 1] == "'" || source[i + 1] == '"') &&
        (i == 0 || !isWordChar(source[i - 1]))) {
      raw = true;
      i++;
    }
    final c = source[i];
    if (c != "'" && c != '"') {
      tokens.add(_Token.char(source[start], start));
      i = start + 1;
      continue;
    }
    final quote = source.startsWith('$c$c$c', i) ? '$c$c$c' : c;
    i += quote.length;
    final parts = <_Part>[];
    final text = StringBuffer();
    void flush() {
      if (text.isEmpty) return;
      parts.add(_Text(text.toString()));
      text.clear();
    }

    while (i < length && !source.startsWith(quote, i)) {
      final ch = source[i];
      if (!raw && ch == '\\' && i + 1 < length) {
        final next = source[i + 1];
        text.write(switch (next) { 'n' => '\n', 't' => '\t', _ => next });
        i += 2;
        continue;
      }
      if (!raw && ch == r'$' && i + 1 < length) {
        if (source[i + 1] == '{') {
          var depth = 1;
          var j = i + 2;
          while (j < length && depth > 0) {
            final inner = source[j];
            if (inner == '{') {
              depth++;
            } else if (inner == '}') {
              depth--;
            } else if (inner == "'" || inner == '"') {
              j++;
              while (j < length && source[j] != inner) {
                if (source[j] == '\\') j++;
                j++;
              }
            }
            j++;
          }
          final expression = source.substring(i + 2, j - 1);
          final plural = _plural.firstMatch(expression);
          flush();
          parts.add(plural == null
              ? _Value(expression.trim())
              : _Choice(plural[1]!, plural[2]!));
          i = j;
          continue;
        }
        final name = RegExp(r'[A-Za-z_][A-Za-z0-9_]*')
            .matchAsPrefix(source, i + 1);
        if (name != null) {
          flush();
          parts.add(_Value(name[0]!));
          i = name.end;
          continue;
        }
      }
      text.write(ch);
      i++;
    }
    i += quote.length;
    flush();
    tokens.add(_Token.string(parts, start));
  }
  return tokens;
}
