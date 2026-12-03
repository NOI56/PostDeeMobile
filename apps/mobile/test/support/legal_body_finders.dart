import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/legal/legal_document_body.dart';

/// The drawn legal document body (headings, paragraphs and bullets).
final legalBody = find.byType(LegalDocumentBody);

/// The document line as it is drawn: a bullet without its leading "- ".
String _drawnLine(String line) => line.startsWith(legalBulletMarker)
    ? line.substring(legalBulletMarker.length)
    : line;

/// Every text the body draws, one per document line, in order (bullet
/// markers left out), so a test can read the whole document as one string.
String shownLegalBody(WidgetTester tester) => tester
    .widgetList<Text>(
        find.descendant(of: legalBody, matching: find.byType(Text)))
    .map((text) => text.data ?? '')
    .where((text) => text != '•')
    .join('\n');

/// The body shows exactly [body]: it was given [body], and every line of it
/// is on screen as its own text.
void expectLegalBodyShown(WidgetTester tester, String body) {
  expect(legalBody, findsOneWidget);
  expect(tester.widget<LegalDocumentBody>(legalBody).body, body);
  for (final line in body.split('\n').where((line) => line.isNotEmpty)) {
    expect(
        find.descendant(of: legalBody, matching: find.text(_drawnLine(line))),
        findsOneWidget,
        reason: line);
  }
}

/// Every line of [body] can be read by a screen reader. Flutter joins the
/// lines between two headings into one semantics node, so a line is found
/// inside a label rather than as a whole label.
void expectLegalBodySemantics(String body) {
  for (final line in body.split('\n').where((line) => line.isNotEmpty)) {
    expect(find.bySemanticsLabel(RegExp(RegExp.escape(_drawnLine(line)))),
        findsWidgets,
        reason: line);
  }
}

/// Every paragraph of the body is laid out in full inside [width].
void expectLegalBodyFits(WidgetTester tester, double width) {
  final paragraphs =
      find.descendant(of: legalBody, matching: find.byType(RichText));
  expect(paragraphs, findsWidgets);
  for (final element in paragraphs.evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(
        paragraph.size.height,
        greaterThanOrEqualTo(
            paragraph.getMinIntrinsicHeight(paragraph.size.width) - .5));
    final rect = paragraph.localToGlobal(Offset.zero) & paragraph.size;
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(width));
  }
}
