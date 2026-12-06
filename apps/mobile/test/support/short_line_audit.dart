import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

/// Opt-in audit for text that ends a paragraph with a word or two alone on a
/// short last line ("...ความยาวขึ้นกับ / บัญชี"), across every screen the test
/// suite draws. Off unless the run passes an output folder:
///
/// ```
/// flutter test --dart-define=POSTDEE_SHORT_LINE_AUDIT=E:/audit
/// ```
///
/// Each test file then writes one JSON line per text it saw end short into
/// that folder. Tests that do not size the screen themselves run at a
/// 393 dp phone width (a common Android size; the owner's phone is 393 dp)
/// while the audit is on, so some of them may fail; the audit only reads what
/// they draw. An English catalog message is also laid out in every other
/// interface language at the same width and style, so one English screen
/// test covers Vietnamese, Filipino, Japanese, Spanish and Portuguese.
const String shortLineAuditFolder =
    String.fromEnvironment('POSTDEE_SHORT_LINE_AUDIT');

void installShortLineAudit() {
  if (shortLineAuditFolder.isEmpty) return;
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final findings = <String, Map<String, Object?>>{};
  final checked = Expando<String>('short-line-audit');

  // Line breaks depend on glyph widths, so measure with the app's font for
  // every test, not the square test font. Japanese falls back to one-em
  // glyphs, close to the phone's own Japanese font.
  setUpAll(() async {
    final fonts = FontLoader('Anuphan');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
    }
    await fonts.load();
  });
  binding.addPersistentFrameCallback((_) {
    for (final view in binding.renderViews) {
      _visit(view, (paragraph) => _check(paragraph, checked, findings));
    }
  });
  setUp(() {
    final view = binding.platformDispatcher.implicitView!;
    view.devicePixelRatio = 3;
    view.physicalSize = const Size(393 * 3, 852 * 3);
  });
  tearDown(() {
    final view = binding.platformDispatcher.implicitView!;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });
  tearDownAll(() {
    if (findings.isEmpty) return;
    final folder = Directory(shortLineAuditFolder)..createSync(recursive: true);
    final name = '${DateTime.now().microsecondsSinceEpoch}-'
        '${math.Random().nextInt(1 << 32)}.jsonl';
    File('${folder.path}/$name').writeAsStringSync(
        findings.values.map(jsonEncode).join('\n'),
        flush: true);
  });
}

void _visit(RenderObject node, void Function(RenderParagraph) onParagraph) {
  if (node is RenderParagraph) onParagraph(node);
  node.visitChildren((child) => _visit(child, onParagraph));
}

final RegExp _thai = RegExp('[\u0E00-\u0E7F]');

InlineSpan _inAppFont(InlineSpan span) {
  if (span is! TextSpan) return span;
  final style = span.style;
  return TextSpan(
    text: span.text,
    style: style == null || style.fontFamily == null
        ? style
        : style.copyWith(fontFamily: 'Anuphan'),
    children: span.children?.map(_inAppFont).toList(),
  );
}

void _check(RenderParagraph paragraph, Expando<String> checked,
    Map<String, Map<String, Object?>> findings) {
  if (!paragraph.attached ||
      !paragraph.hasSize ||
      paragraph.debugNeedsLayout ||
      !paragraph.softWrap ||
      paragraph.textAlign == TextAlign.justify) {
    return;
  }
  // Text inside PostDeeBalancedWrap was laid out narrower on purpose: judge
  // it, and its translations, at the width the wrap was given.
  final wrapWidth = postDeeBalancedWrapWidth(paragraph);
  final maxWidth = wrapWidth ?? paragraph.constraints.maxWidth;
  if (!maxWidth.isFinite || maxWidth <= 0) return;
  final span = paragraph.text;
  final plain = span.toPlainText(includePlaceholders: false);
  // flutter_test's own "Test finished." page after each test is not app text.
  if (plain.trim().isEmpty || plain == 'Test finished.') return;
  final scale = paragraph.textScaler.scale(10) / 10;
  final key = '$plain|${maxWidth.toStringAsFixed(1)}|$scale';
  if (checked[paragraph] == key) return;
  checked[paragraph] = key;

  void record(String language, InlineSpan text) {
    final painter = TextPainter(
      // Many tests build a bare MaterialApp whose text asks for Roboto,
      // which the test run lacks; the app always draws Anuphan.
      text: _inAppFont(text),
      textAlign: paragraph.textAlign,
      textDirection: paragraph.textDirection,
      textScaler: paragraph.textScaler,
      maxLines: paragraph.maxLines,
      locale: paragraph.locale,
      strutStyle: paragraph.strutStyle,
      textWidthBasis: paragraph.textWidthBasis,
      textHeightBehavior: paragraph.textHeightBehavior,
    );
    try {
      painter.layout(maxWidth: maxWidth);
      if (painter.didExceedMaxLines) return;
      final lines = painter.computeLineMetrics();
      final minimum = maxWidth * postDeeShortLastLineShare;
      if (!postDeeEndsWithShortLine(lines, minimum)) return;
      final fixable =
          postDeeWidthWithoutShortLastLine(painter, maxWidth) != null;
      // The wrap already fixes it on screen.
      if (wrapWidth != null && fixable) return;
      final shown = text.toPlainText(includePlaceholders: false);
      final id = '$language|$shown|${maxWidth.round()}|$scale';
      findings[id] = {
        'language': language,
        'text': shown.replaceAll(postDeeWordJoiner, ''),
        if (language != 'th' && shown != plain)
          'english': plain.replaceAll(postDeeWordJoiner, ''),
        'width': maxWidth.round(),
        'oneLine': painter.maxIntrinsicWidth.round(),
        'size': span.style?.fontSize,
        'font': span.style?.fontFamily,
        'scale': scale,
        'lines': lines.length,
        'wrapped': wrapWidth != null,
        'fixable': fixable,
      };
    } finally {
      painter.dispose();
    }
  }

  final isThai = _thai.hasMatch(plain);
  record(isThai ? 'th' : 'en', span);
  if (isThai || span is! TextSpan || span.children != null) return;
  // An English catalog message: lay out each translation the same way.
  for (final entry in postDeeUiTranslationsByLanguage.entries) {
    final translated = entry.value[plain];
    if (translated == null || translated == plain) continue;
    record(entry.key, TextSpan(text: translated, style: span.style));
  }
}
