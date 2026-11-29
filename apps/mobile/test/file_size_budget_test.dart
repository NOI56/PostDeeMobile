import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every hand-written Dart file under `lib/` stays at or below this many lines.
const _defaultCeiling = 3000;

/// Files that were already larger than [_defaultCeiling] when this budget
/// started. Each keeps its own ceiling (its size then, rounded up to the next
/// hundred, plus 200) so it cannot keep growing. Lower a ceiling when the file
/// shrinks, and remove the entry once the file is back under the default.
const _ceilingExceptions = <String, int>{
  'lib/features/uploader/uploader_screen.dart': 12700,
  'lib/core/localization/postdee_copy_ja.dart': 5400,
  'lib/core/localization/postdee_copy_uploader.dart': 4000,
  'lib/features/shell/postdee_shell.dart': 3400,
};

final _generated = RegExp(r'\.(generated|g|freezed)\.dart$');

const _advice = 'Put new code in its own file (or a part file next to it) '
    'instead of growing this one. When you shrink a listed file, lower its '
    'ceiling.';

/// Counts lines the way `wc -l` does for a file that ends in a newline. A
/// last line without a newline still counts, and CRLF files count the same.
int _lineCount(String source) {
  final text = source.replaceAll('\r', '');
  if (text.isEmpty) return 0;
  final newlines = '\n'.allMatches(text).length;
  return text.endsWith('\n') ? newlines : newlines + 1;
}

Map<String, int> _libLineCounts() {
  final counts = <String, int>{};
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll(r'\', '/');
    if (_generated.hasMatch(path)) continue;
    counts[path] = _lineCount(entity.readAsStringSync());
  }
  return counts;
}

void main() {
  test('no Dart file in lib grows past its line ceiling', () {
    final counts = _libLineCounts();
    expect(counts, isNotEmpty);

    final failures = <String>[];
    for (final entry in counts.entries) {
      final ceiling = _ceilingExceptions[entry.key] ?? _defaultCeiling;
      if (entry.value > ceiling) {
        failures.add('${entry.key} has ${entry.value} lines; its ceiling is '
            '$ceiling. $_advice');
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  test('every listed ceiling exception is still a large file', () {
    final counts = _libLineCounts();
    final stale = <String>[];
    for (final path in _ceilingExceptions.keys) {
      final lines = counts[path];
      if (lines == null) {
        stale.add('$path no longer exists; remove it from _ceilingExceptions '
            'in test/file_size_budget_test.dart.');
      } else if (lines < _defaultCeiling) {
        stale.add('$path has $lines lines, under the default ceiling of '
            '$_defaultCeiling; remove it from _ceilingExceptions in '
            'test/file_size_budget_test.dart.');
      }
    }
    expect(stale, isEmpty, reason: stale.join('\n'));
  });
}
