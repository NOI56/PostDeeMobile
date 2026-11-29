import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

import 'support/web_composer_fakes.dart';

/// Every `webComposerText(context, 'ไทย', 'English')` / `_t('ไทย', 'English')`
/// pair in the website's create-post page, with `$name` written as the
/// catalog's `{name}`.
List<(String, String)> _copyPairs() {
  final call = RegExp(
      r"""(?:webComposerText\(\s*context\s*,|_t\()\s*'((?:[^'\\]|\\.)*)'\s*,\s*'((?:[^'\\]|\\.)*)'\s*,?\s*\)""");
  final interpolation = RegExp(r'\$([A-Za-z][A-Za-z0-9_]*)');
  final pairs = <(String, String)>[];
  for (final file in Directory('lib/features/web_composer')
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))) {
    for (final match in call.allMatches(file.readAsStringSync())) {
      String plain(String value) => value
          .replaceAll(r"\'", "'")
          .replaceAllMapped(interpolation, (m) => '{${m[1]}}');
      pairs.add((plain(match[1]!), plain(match[2]!)));
    }
  }
  return pairs;
}

final _thai = RegExp(r'[\u0E00-\u0E7F]');

void main() {
  test('every line of the page has Thai, English, Vietnamese and Filipino', () {
    final pairs = _copyPairs();
    expect(pairs.length, greaterThan(60), reason: 'the scan found the copy');
    final placeholder = RegExp(r'\{([A-Za-z][A-Za-z0-9_]*)\}');
    Set<String> names(String value) =>
        placeholder.allMatches(value).map((m) => m[1]!).toSet();
    final missing = <String>{};
    for (final (thai, english) in pairs) {
      expect(_thai.hasMatch(thai), isTrue, reason: 'Thai: $thai');
      expect(_thai.hasMatch(english), isFalse, reason: 'English: $english');
      expect(names(thai), names(english), reason: english);
      if (!postDeeUiTranslations.containsKey(english)) missing.add(english);
    }
    expect(missing, isEmpty, reason: 'add these to postdee_copy_uploader.dart');
  });

  test('customer text names no provider', () {
    for (final (thai, english) in _copyPairs()) {
      for (final name in ['PostProxy', 'PostPeer', 'Gemini', 'OpenAI']) {
        expect('$thai $english', isNot(contains(name)));
      }
    }
  });

  for (final language in ['vi', 'tl']) {
    testWidgets('$language shows no Thai on the page or its sheets',
        (tester) async {
      useWebLayout();
      setWebScreen(tester, const Size(1280, 2600));
      final gateway = FakeWebComposerGateway();
      final picker = FakeWebVideoPicker();
      final harness = WebComposerHarness(gateway, picker);
      await harness.pump(tester,
          language: language,
          initialCaption: 'Mango sticky rice',
          probe: fakeProbe(duration: const Duration(seconds: 120)));
      await pickWebVideo(tester, picker, webVideo());
      await toggleChannel(tester, 'TIKTOK');
      await toggleChannel(tester, 'YOUTUBE_SHORTS');
      await toggleChannel(tester, 'INSTAGRAM_REELS');

      void expectNoThai(String where) {
        final thai = tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
            .where((value) =>
                value != 'Mango sticky rice' && _thai.hasMatch(value))
            .toList();
        expect(thai, isEmpty, reason: '$language $where');
      }

      expectNoThai('page');
      for (final platform in ['YOUTUBE_SHORTS', 'INSTAGRAM_REELS']) {
        await tapKey(tester, 'web-composer-settings-$platform');
        expectNoThai(platform);
        await tester.tap(
            find.byKey(const ValueKey('uploader-platform-settings-cancel')));
        await tester.pumpAndSettle();
      }
      await tapKey(tester, 'web-composer-close');
      expectNoThai('leave sheet');
      expect(tester.takeException(), isNull);
    });
  }

  test('the Thai copy keeps the glossary spellings', () {
    for (final (thai, _) in _copyPairs()) {
      expect(thai, isNot(contains('แคปชัน')));
      expect(thai, isNot(contains('แบบร่าง')));
    }
    expect(keepWordsTogether('ช่องทาง'), isNot('ช่องทาง'),
        reason: 'display strings still go through the line-break helper');
  });
}
