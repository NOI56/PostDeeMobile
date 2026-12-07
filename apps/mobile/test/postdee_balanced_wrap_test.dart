import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

import 'onboarding_english_test.dart' show loadOnboardingEnglishFonts;
import 'support/line_break_expectations.dart';

// The owner found "...ความยาวขึ้นกับ / บัญชี" odd on 2026-12-06: a wrapped
// sentence must not leave one short word alone on its last line, in any
// interface language. PostDeeBalancedWrap moves a few more words down.

const _style = TextStyle(fontFamily: 'Anuphan', fontSize: 13, height: 1.4);

/// Sentences whose last word is short, as each language writes its notes.
const _sentences = {
  'th': 'ร่างใน TikTok ต้องโพสต์ต่อในแอป TikTok ความยาวขึ้นกับบัญชี',
  'en': 'Finish TikTok drafts in the TikTok app before they go live on your '
      'account.',
  'vi': 'Hoàn tất bản nháp TikTok trong ứng dụng TikTok trước khi đăng lên '
      'tài khoản.',
  'tl': 'Tapusin ang mga TikTok draft sa TikTok app bago i-post sa account '
      'mo.',
  'es': 'Termina tus borradores en la app de TikTok antes de publicarlos en '
      'tu cuenta.',
  'pt': 'Finalize seus rascunhos no app do TikTok antes de postar na sua '
      'conta.',
};

/// A width a little narrower than [text] on one line, so the plain text
/// wraps with only its last word or two on the second line.
double _justTooNarrow(String text) {
  final painter = TextPainter(
      text: TextSpan(text: text, style: _style),
      textDirection: TextDirection.ltr)
    ..layout();
  try {
    return (painter.width - 2).floorToDouble();
  } finally {
    painter.dispose();
  }
}

Future<void> _pump(WidgetTester tester, Widget child, double width) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
            width: width,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [child])),
      ),
    ),
  ));
}

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));

  for (final MapEntry(key: language, value: sentence) in _sentences.entries) {
    testWidgets('$language: a lone last word gets company, same line count',
        (tester) async {
      await tester.runAsync(loadOnboardingEnglishFonts);
      final width = _justTooNarrow(sentence);

      await _pump(tester, Text(sentence, style: _style), width);
      final plainLines = drawnLines(tester, find.byType(Text));
      final plainSize = tester.getSize(find.byType(Text));
      expect(plainLines.length, 2);
      expect(
          postDeeEndsWithShortLine(
              plainLines, width * postDeeShortLastLineShare),
          isTrue,
          reason: 'the sample must end short without the wrap');

      await _pump(
          tester,
          PostDeeBalancedWrap(
              key: const ValueKey('wrap'), child: Text(sentence, style: _style)),
          width);
      expect(drawnLines(tester, find.byType(Text)).length, 2);
      expectNoShortLastLine(tester, find.byType(Text), width: width);
      // The text still takes the same space in the layout.
      expect(tester.getSize(find.byKey(const ValueKey('wrap'))), plainSize);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a paragraph after a hard line break is checked on its own',
      (tester) async {
    await tester.runAsync(loadOnboardingEnglishFonts);
    final first = _sentences['th']!;
    final width = _justTooNarrow(first);
    final text = '$first\nคลิปแนวนอนจะเติมแถบดำ';
    await _pump(
        tester, PostDeeBalancedWrap(child: Text(text, style: _style)), width);
    final lines = drawnLines(tester, find.byType(Text));
    expect(lines.length, 3);
    expectNoShortLastLine(tester, find.byType(Text), width: width);
  });

  testWidgets('text that fits on one line is left exactly as it was',
      (tester) async {
    await tester.runAsync(loadOnboardingEnglishFonts);
    await _pump(
        tester,
        const PostDeeBalancedWrap(
            child: Text('ผ่านเกณฑ์เวลา', style: _style)),
        300);
    final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byType(Text), matching: find.byType(RichText)));
    expect(paragraph.constraints.maxWidth, 300);
    expect(tester.getTopLeft(find.byType(Text)), Offset.zero);
  });

  testWidgets('centred text stays centred in its column', (tester) async {
    await tester.runAsync(loadOnboardingEnglishFonts);
    final sentence = _sentences['en']!;
    final width = _justTooNarrow(sentence);
    await _pump(
        tester,
        PostDeeBalancedWrap(
            key: const ValueKey('wrap'),
            child: Text(sentence, style: _style, textAlign: TextAlign.center)),
        width);
    final box = tester.getRect(find.byKey(const ValueKey('wrap')));
    final text = tester.getRect(find.byType(RichText));
    expect(text.width, lessThan(box.width));
    expect(text.left - box.left, moreOrLessEquals(box.right - text.right,
        epsilon: 0.01));
  });

  testWidgets('text cut off by maxLines is not narrowed', (tester) async {
    await tester.runAsync(loadOnboardingEnglishFonts);
    final sentence = '${_sentences['en']!} ${_sentences['en']!}';
    const width = 200.0;
    await _pump(
        tester,
        PostDeeBalancedWrap(
            child: Text(sentence,
                style: _style, maxLines: 2, overflow: TextOverflow.ellipsis)),
        width);
    final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byType(Text), matching: find.byType(RichText)));
    expect(paragraph.constraints.maxWidth, width);
  });

  testWidgets('works inside a dialog that measures intrinsic widths',
      (tester) async {
    await tester.runAsync(loadOnboardingEnglishFonts);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => AlertDialog(
            title: PostDeeBalancedWrap(
                child: Text(_sentences['th']!, style: _style)),
            content: PostDeeBalancedWrap(
                child: Text(_sentences['vi']!, style: _style)),
            actions: [
              TextButton(onPressed: () {}, child: const Text('OK')),
            ],
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.byType(PostDeeBalancedWrap), findsNWidgets(2));
  });
}
