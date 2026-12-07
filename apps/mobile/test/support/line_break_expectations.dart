import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

/// Where [word] sits in [text], ignoring word joiners and treating a no-break
/// space as a space, so a test can name the word as the copy writes it.
(int, int)? _locate(String text, String word) {
  final originalIndex = <int>[];
  final visible = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (char == postDeeWordJoiner) continue;
    visible.write(char == ' ' ? ' ' : char);
    originalIndex.add(i);
  }
  final at = visible.toString().indexOf(word);
  if (at < 0) return null;
  return (originalIndex[at], originalIndex[at + word.length - 1] + 1);
}

RenderParagraph _paragraph(WidgetTester tester, Finder text) =>
    tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)).first);

/// Fails when [word] is drawn across two lines in the text found by [text].
void expectWordOnOneLine(WidgetTester tester, Finder text, String word) {
  final paragraph = _paragraph(tester, text);
  final plain = paragraph.text.toPlainText();
  final range = _locate(plain, word);
  expect(range, isNotNull, reason: '"$word" not found in "$plain"');
  final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: range!.$1, extentOffset: range.$2));
  final tops = boxes.map((box) => box.top.round()).toSet();
  expect(tops.length, 1, reason: '"$word" is split across lines in "$plain"');
}

/// Fails when the text found by [text] wraps to more than one line.
void expectSingleLine(WidgetTester tester, Finder text) {
  final paragraph = _paragraph(tester, text);
  final plain = paragraph.text.toPlainText();
  final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: plain.length));
  final tops = boxes.map((box) => box.top.round()).toSet();
  expect(tops.length, 1, reason: '"$plain" wraps to ${tops.length} lines');
}

/// The lines of the text found by [text] as it is drawn: its paragraph laid
/// out again at the width it was given, with the same style and scale.
List<LineMetrics> drawnLines(WidgetTester tester, Finder text) {
  final paragraph = _paragraph(tester, text);
  final painter = TextPainter(
    text: paragraph.text,
    textAlign: paragraph.textAlign,
    textDirection: paragraph.textDirection,
    textScaler: paragraph.textScaler,
    maxLines: paragraph.maxLines,
    locale: paragraph.locale,
    strutStyle: paragraph.strutStyle,
    textWidthBasis: paragraph.textWidthBasis,
    textHeightBehavior: paragraph.textHeightBehavior,
  )..layout(maxWidth: paragraph.constraints.maxWidth);
  try {
    return painter.computeLineMetrics();
  } finally {
    painter.dispose();
  }
}

/// Fails when a paragraph of the text found by [text] wraps and leaves a
/// word or two alone on a short last line ("...ขึ้นกับ / บัญชี"). [width] is
/// the width the text may use, normally the width of its column.
void expectNoShortLastLine(WidgetTester tester, Finder text,
    {required double width}) {
  final lines = drawnLines(tester, text);
  final plain = _paragraph(tester, text).text.toPlainText();
  expect(
      postDeeEndsWithShortLine(lines, width * postDeeShortLastLineShare),
      isFalse,
      reason: '"$plain" ends on a short line at $width dp: '
          '${lines.map((line) => line.width.round()).toList()}');
}

/// Finds a [Text] whose string equals [text] once word joiners and no-break
/// spaces are ignored, so tests keep naming copy as it is written.
Finder findDisplayText(String text) => find.byWidgetPredicate((widget) {
      if (widget is! Text) return false;
      final value = widget.data ?? widget.textSpan?.toPlainText();
      if (value == null) return false;
      return value
              .replaceAll(postDeeWordJoiner, '')
              .replaceAll(' ', ' ') ==
          text;
    }, description: 'display text "$text"');
