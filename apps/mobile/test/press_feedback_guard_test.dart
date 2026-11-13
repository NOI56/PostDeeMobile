import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_press_feedback.dart';

/// Keeps press feedback uniform: every button, card, chip and tappable row
/// sinks, as deep as its size gives.
///
/// Borderless buttons (TextButton, plain IconButton) sink through the app
/// theme, so they need nothing at the call site. Controls that paint their
/// own fill or border, and tappable rows (a ListTile with onTap, a row ink
/// well), must sit inside a press wrapper (PostDeePressFeedback, or
/// BioUiPress / AccountUiPress, which delegate to it), because a theme
/// builder cannot scale them. The implementation lives in
/// `lib/core/motion/postdee_press_feedback.dart`; the `features/shared`
/// file only re-exports it. Ink wells and gesture detectors outside a
/// wrapper are the deliberate tint-only sites listed at
/// [_maxTintOnlyTappables]; that count only ratchets down. A new tappable
/// card, tile or row goes inside a wrapper.
///
/// Retired AI editing code is excluded.
final _excluded = RegExp(r'ai_editing/');

const _wrappers = {'PostDeePressFeedback', 'BioUiPress', 'AccountUiPress'};

/// Constructors that paint their own surface, so they must be wrapped.
const _surfaceControls = <String, Set<String>>{
  'FilledButton': {'', 'icon', 'tonal', 'tonalIcon'},
  'OutlinedButton': {'', 'icon'},
  'ElevatedButton': {'', 'icon'},
  'IconButton': {'filled', 'filledTonal', 'outlined'},
  'ChoiceChip': {''},
  'FilterChip': {''},
  'ActionChip': {''},
  'InputChip': {''},
  'RawChip': {''},
};

const _tintOnlyTappables = {'InkWell', 'InkResponse', 'GestureDetector'};

/// A menu button with an icon builds an IconButton and sinks through the
/// theme; one with its own `child:` (a filter pill, a language selector) is
/// a plain ink well and must be wrapped.
const _menuButton = 'PopupMenuButton';

/// A list tile that can be tapped is a row that sinks; switch, checkbox and
/// radio tiles are other constructors and only tint.
const _listTile = 'ListTile';

/// Whether the call whose `(` is at [open] in [code] passes [argument].
bool _passesChild(String code, int open, {String argument = 'child'}) {
  var depth = 0;
  final child = RegExp(r'\b' + argument + r'\s*:');
  for (var i = open; i < code.length; i++) {
    final c = code[i];
    if (c == '(' || c == '[' || c == '{') {
      depth++;
    } else if (c == ')' || c == ']' || c == '}') {
      if (--depth == 0) return false;
    } else if (depth == 1 && child.matchAsPrefix(code, i) != null) {
      return true;
    }
  }
  return false;
}

/// Ink wells and gesture detectors outside a press wrapper, all on purpose:
/// three disclosure toggles (Help FAQ, plan details, drafts storage), the
/// growth-tool checkbox row, the post link in Post details, two field-like
/// pickers (Store link logo, caption language), the time wheel, and the
/// logo crop, cover text drag, video play surface and preview barrier.
/// Lower it when one goes; never raise it.
const _maxTintOnlyTappables = 12;

/// Blanks comments and string contents (keeping line breaks), so only code
/// remains for the scan.
String _codeOnly(String source) {
  final out = source.split('');
  var i = 0;
  final n = source.length;

  void blank(int from, int to) {
    for (var k = from; k < to && k < n; k++) {
      if (out[k] != '\n') out[k] = ' ';
    }
  }

  late int Function(int) skipString;

  int skipBlock(int i) {
    var depth = 1;
    while (i < n) {
      if (source.startsWith('//', i)) {
        final end = source.indexOf('\n', i);
        i = end < 0 ? n : end;
      } else if (source.startsWith('/*', i)) {
        final end = source.indexOf('*/', i + 2);
        i = end < 0 ? n : end + 2;
      } else if (source[i] == "'" || source[i] == '"') {
        i = skipString(i);
      } else {
        if (source[i] == '{') depth++;
        if (source[i] == '}' && --depth == 0) return i + 1;
        i++;
      }
    }
    return i;
  }

  skipString = (int i) {
    final raw = i > 0 && source[i - 1] == 'r';
    final quote = source[i];
    final triple = source.startsWith(quote * 3, i);
    final close = triple ? quote * 3 : quote;
    i += close.length;
    while (i < n) {
      if (!raw && source[i] == r'\') {
        i += 2;
      } else if (source.startsWith(close, i)) {
        return i + close.length;
      } else if (!raw && source.startsWith(r'${', i)) {
        i = skipBlock(i + 2);
      } else if (!triple && source[i] == '\n') {
        return i;
      } else {
        i++;
      }
    }
    return i;
  };

  while (i < n) {
    if (source.startsWith('//', i)) {
      final end = source.indexOf('\n', i);
      final to = end < 0 ? n : end;
      blank(i, to);
      i = to;
    } else if (source.startsWith('/*', i)) {
      final end = source.indexOf('*/', i + 2);
      final to = end < 0 ? n : end + 2;
      blank(i, to);
      i = to;
    } else if (source[i] == "'" || source[i] == '"') {
      final to = skipString(i);
      blank(i + 1, to - 1);
      i = to;
    } else {
      i++;
    }
  }
  return out.join();
}

class _Site {
  const _Site(this.path, this.line, this.name, {required this.wrapped});

  final String path;
  final int line;
  final String name;
  final bool wrapped;

  @override
  String toString() => '$path:$line $name';
}

final _token = RegExp(r'[A-Za-z_$][\w$]*|[()\[\]{}.]');

/// Every construction of a tracked control, and whether a press wrapper
/// encloses it in the same expression.
List<_Site> _sites(String path, String source) {
  final code = _codeOnly(source);
  final tokens = _token.allMatches(code).toList();
  final stack = <String?>[];
  final sites = <_Site>[];
  for (var k = 0; k < tokens.length; k++) {
    final text = tokens[k].group(0)!;
    if (text == '(' || text == '[' || text == '{') {
      String? callee;
      if (text == '(' && k > 0) {
        final previous = tokens[k - 1].group(0)!;
        final adjacent = code
            .substring(tokens[k - 1].end, tokens[k].start)
            .trim()
            .isEmpty;
        if (adjacent && RegExp(r'^[A-Za-z_$]').hasMatch(previous)) {
          callee = previous;
          // `Foo.bar(` is a named constructor of Foo.
          if (k > 2 && tokens[k - 2].group(0) == '.') {
            callee = tokens[k - 3].group(0);
          }
        }
      }
      stack.add(callee);
      continue;
    }
    if (text == ')' || text == ']' || text == '}') {
      if (stack.isNotEmpty) stack.removeLast();
      continue;
    }
    final line = '\n'.allMatches(code.substring(0, tokens[k].start)).length + 1;
    if (text == _menuButton || text == _listTile) {
      if (k > 0 && tokens[k - 1].group(0) == '.') continue;
      final call =
          RegExp(r'\s*(<[^()]*>)?\s*\(').matchAsPrefix(code, tokens[k].end);
      final argument = text == _menuButton ? 'child' : 'onTap';
      if (call != null &&
          _passesChild(code, call.end - 1, argument: argument)) {
        sites.add(_Site(path, line, '$text($argument:)',
            wrapped: stack.any(_wrappers.contains)));
      }
      continue;
    }
    final isTint = _tintOnlyTappables.contains(text);
    if (!isTint && !_surfaceControls.containsKey(text)) continue;
    if (k > 0 && tokens[k - 1].group(0) == '.') continue;
    var variant = '';
    var open = k + 1;
    if (open + 1 < tokens.length && tokens[open].group(0) == '.') {
      variant = tokens[open + 1].group(0)!;
      open += 2;
    }
    if (open >= tokens.length || tokens[open].group(0) != '(') continue;
    if (!isTint && !_surfaceControls[text]!.contains(variant)) continue;
    if (isTint && variant.isNotEmpty) continue;
    sites.add(_Site(path, line, variant.isEmpty ? text : '$text.$variant',
        wrapped: stack.any(_wrappers.contains)));
  }
  return sites;
}

Map<String, String> _featureSources() {
  final sources = <String, String>{};
  for (final entity in Directory('lib/features').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll(r'\', '/');
    if (_excluded.hasMatch(path)) continue;
    sources[path] = entity.readAsStringSync();
  }
  return sources;
}

void main() {
  final sources = _featureSources();
  final sites = [
    for (final MapEntry(key: path, value: source) in sources.entries)
      ..._sites(path, source),
  ];

  test('the scan sees wrapped and unwrapped controls', () {
    const sample = '''
      final a = PostDeePressFeedback(child: FilledButton(onPressed: f, child: Text('FilledButton(')));
      final b = OutlinedButton.icon(onPressed: f, icon: i, label: l);
      // FilledButton(onPressed: f)
      final c = BioUiPress(enabled: x, child: Semantics(child: ChoiceChip(label: l)));
      final d = InkWell(onTap: f, child: Text("\${InkWell(x)}"));
      final e = FilledButton.styleFrom(backgroundColor: c);
      final f = PopupMenuButton<String>(itemBuilder: b, child: Text('x'));
      final g = PopupMenuButton<String>(itemBuilder: (_) => [Item(child: t)]);
      final h = AccountUiPress(child: ListTile(title: t, onTap: f));
      final i = ListTile(title: t, onTap: f);
      final j = ListTile(title: t);
      final k = SwitchListTile(value: v, onChanged: f);
    ''';
    final found = _sites('sample.dart', sample);
    expect(found.map((site) => '${site.name}:${site.wrapped}'), [
      'FilledButton:true',
      'OutlinedButton.icon:false',
      'ChoiceChip:true',
      'InkWell:false',
      'PopupMenuButton(child:):false',
      'ListTile(onTap:):true',
      'ListTile(onTap:):false',
    ]);
  });

  test('controls that paint a fill or border sit inside a press wrapper', () {
    final missing = [
      for (final site in sites)
        if (!_tintOnlyTappables.contains(site.name) && !site.wrapped) site,
    ];
    expect(missing, isEmpty,
        reason: 'Wrap these in PostDeePressFeedback(child: ...) so the whole '
            'surface sinks; a theme builder cannot scale the fill.');
  });

  test('tint-only ink wells and gesture detectors only ratchet down', () {
    final tintOnly = [
      for (final site in sites)
        if (_tintOnlyTappables.contains(site.name) && !site.wrapped) site,
    ];
    expect(tintOnly.length, lessThanOrEqualTo(_maxTintOnlyTappables),
        reason: 'A new tappable card, tile or row goes inside '
            'PostDeePressFeedback; only the kinds listed at the ceiling tint. '
            'Current tint-only sites:\n${tintOnly.join('\n')}');
  });

  test('no call site replaces the theme press builder', () {
    expect(
      [
        for (final MapEntry(key: path, value: source) in sources.entries)
          if (RegExp(r'\bbackgroundBuilder\s*:').hasMatch(_codeOnly(source)))
            path,
      ],
      isEmpty,
      reason: 'backgroundBuilder carries the shared press sink '
          '(PostDeePressTheme); setting it at a call site drops the sink.',
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    test('the $mode theme installs the press builders on every button', () {
      final theme = mode == ThemeMode.light ? AppTheme.light : AppTheme.dark;
      expect(theme.textButtonTheme.style!.backgroundBuilder,
          PostDeePressTheme.sinkContent);
      expect(theme.iconButtonTheme.style!.backgroundBuilder,
          PostDeePressTheme.sinkContent);
      for (final style in [
        theme.filledButtonTheme.style!,
        theme.outlinedButtonTheme.style!,
        theme.elevatedButtonTheme.style!,
      ]) {
        expect(style.backgroundBuilder, PostDeePressTheme.reportDisabled);
      }
    });
  }
}
