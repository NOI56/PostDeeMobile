import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Invisible, zero-width character that forbids a line break on either side.
const String postDeeWordJoiner = '⁠';

/// Thai compounds that read as one word but that the line breaker splits,
/// because Thai has no spaces and each part is a dictionary word on its own
/// ("ทุก|ที่", "ใช้|งาน"). Found in the 2026-11-17 design review at 360 dp with
/// 1.3x text and at 2.0x text. Each entry lists the parts as the copy writes
/// them; a joiner goes only between the parts. Longer entries come first.
///
/// Add an entry when a screen shows a compound split, and check the whole
/// sentence afterwards: the breaker also mis-reads some sequences on its own
/// ("ปีบริบูรณ์" as "ปีบ|ริ..."), which is why "ปี" is part of that entry.
/// Joining every letter instead does not work: the breaker then cuts the
/// neighbouring words ("รอ|บการ") and even some joined pairs.
const List<List<String>> postDeeThaiCompounds = [
  ['ปี', 'บริ', 'บูรณ์'],
  ['บริ', 'บูรณ์'],
  // The style memory switch text, 2026-11-22: "ผู้ให้|บริการ" at 393 dp,
  // then "ผู้|ให้บริการ" once only that pair was joined.
  ['ผู้', 'ให้', 'บริการ'],
  ['ทุก', 'ที่'],
  ['ใช้', 'งาน'],
  ['ช่อง', 'ทาง'],
  ['นิติ', 'ภาวะ'],
  ['ย้อน', 'กลับ'],
  ['ตรวจ', 'ทาน'],
  ['เผย', 'แพร่'],
  ['ปลด', 'ล็อก'],
  // The trim choice sheet, 2026-11-23: "ส่วน|ท้าย" at 360 dp with 1.3x text.
  ['ส่วน', 'ท้าย'],
  // The Instagram connect guide, 2026-12-13: "หรือค|รีเอเตอร์" at
  // 393 dp: the dictionary knows no part of the word, so join every piece.
  ['ค', 'รี', 'เอ', 'เตอร์'],
  // The Instagram connect hint, 2026-12-14: "รหัส|ผ่าน" and "มือ|อาชีพ" at
  // 360 dp with 1.3x text, and the Forgot password button's name split as
  // "ลืม|รหัสผ่าน" at 393 dp.
  ['ลืม', 'รหัส', 'ผ่าน'],
  ['รหัส', 'ผ่าน'],
  ['มือ', 'อาชีพ'],
  // The Instagram password line, 2026-12-15: "จำ|รหัสไม่ได้" at 393 dp.
  ['จำ', 'รหัส'],
];

final RegExp _digitThenSpace = RegExp(r'(\d) (?=\S)');

/// Returns [text] for display with the known Thai compounds held together
/// and each number kept on the line of the word after it ("18 ปี", "4/4
/// ช่องทาง"). Lines still wrap, only not inside those words.
///
/// Apply it to the final display string, after localization: translation
/// catalogs and copy parsers are keyed by the plain Thai text, so never put
/// the result back into a lookup. Text in other languages has no Thai
/// compounds and only gets the number rule.
String keepWordsTogether(String text) {
  var result = text;
  for (final parts in postDeeThaiCompounds) {
    result = result.replaceAll(parts.join(), parts.join(postDeeWordJoiner));
  }
  return result.replaceAllMapped(_digitThenSpace, (match) => '${match[1]} ');
}

/// A short label (a button, a step name, a channel name) that stays on one
/// line. When the space is too narrow for it, on a small phone or with large
/// text, it shrinks to fit instead of wrapping inside a word. Use it only for
/// labels of a word or two; sentences should wrap (see [keepWordsTogether]).
class PostDeeOneLine extends StatelessWidget {
  const PostDeeOneLine(
      {super.key, required this.child, this.alignment = Alignment.center});

  /// The label, usually a single [Text].
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: child);
}

/// A wrapped line is "short" when it is narrower than this share of the
/// width the text may use. A paragraph that ends with such a line leaves one
/// word or two alone under a full line ("...ความยาวขึ้นกับ / บัญชี"), which the
/// owner found odd on 2026-12-06.
const double postDeeShortLastLineShare = 0.3;

/// Whether a paragraph in [lines] wraps and ends with a line narrower than
/// [minimum]. Each run of text between hard line breaks counts as its own
/// paragraph; a paragraph that fits on one line is never short.
bool postDeeEndsWithShortLine(List<LineMetrics> lines, double minimum) {
  var firstLineOfParagraph = 0;
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    if (!line.hardBreak && index != lines.length - 1) continue;
    if (index > firstLineOfParagraph && line.width < minimum) return true;
    firstLineOfParagraph = index + 1;
  }
  return false;
}

/// The widest width up to [maxWidth] at which [painter]'s text wraps to the
/// same number of lines without ending a paragraph on a short line, or null
/// when the text at [maxWidth] already looks fine or narrowing cannot help.
/// Narrowing never goes below half of [maxWidth]. Leaves [painter] laid out
/// at an arbitrary width.
double? postDeeWidthWithoutShortLastLine(TextPainter painter, double maxWidth) {
  if (!maxWidth.isFinite || maxWidth <= 0) return null;
  final minimum = maxWidth * postDeeShortLastLineShare;
  painter.layout(maxWidth: maxWidth);
  if (painter.didExceedMaxLines) return null;
  final lines = painter.computeLineMetrics();
  if (!postDeeEndsWithShortLine(lines, minimum)) return null;
  final lineCount = lines.length;
  bool keepsLines(double width) {
    painter.layout(maxWidth: width);
    return !painter.didExceedMaxLines &&
        painter.computeLineMetrics().length == lineCount;
  }

  // The narrowest width that keeps the line count: lines only get fuller
  // from there, so if its paragraphs still end short, narrowing cannot help.
  var tooNarrow = maxWidth / 2;
  var narrowest = maxWidth;
  if (keepsLines(tooNarrow)) {
    narrowest = tooNarrow;
  } else {
    while (narrowest - tooNarrow > 0.5) {
      final middle = (tooNarrow + narrowest) / 2;
      if (keepsLines(middle)) {
        narrowest = middle;
      } else {
        tooNarrow = middle;
      }
    }
  }
  bool looksFine(double width) =>
      keepsLines(width) &&
      !postDeeEndsWithShortLine(painter.computeLineMetrics(), minimum);
  if (!looksFine(narrowest)) return null;

  // Then the widest such width, so lines stay as long as they can.
  var fine = narrowest;
  var short = maxWidth;
  while (short - fine > 0.5) {
    final middle = (fine + short) / 2;
    if (looksFine(middle)) {
      fine = middle;
    } else {
      short = middle;
    }
  }
  return fine;
}

/// Wraps a [Text] (or [RichText]) that may run to several lines so that no
/// paragraph of it ends with a word or two alone on a short last line, in
/// every interface language. When the text would end that way, its lines are
/// made a little shorter so a few more words move down to the last line; the
/// line count and the space the text takes stay the same, and text that fits
/// on one line is untouched.
///
/// Use it for sentences, notes and headings that can wrap; a short label
/// goes in [PostDeeOneLine] instead. It works with [keepWordsTogether].
class PostDeeBalancedWrap extends SingleChildRenderObjectWidget {
  const PostDeeBalancedWrap({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBalancedWrap();
}

/// The width a [PostDeeBalancedWrap] around [paragraph] was given, or null
/// when the paragraph has none. For the short-line audit in tests.
@visibleForTesting
double? postDeeBalancedWrapWidth(RenderObject paragraph) {
  var node = paragraph.parent;
  while (node is RenderObjectWithChildMixin<RenderBox>) {
    if (node is _RenderBalancedWrap) {
      return node.hasSize ? node.constraints.maxWidth : null;
    }
    node = node.parent;
  }
  return null;
}

class _RenderBalancedWrap extends RenderShiftedBox {
  _RenderBalancedWrap() : super(null);

  /// The paragraph inside the child, which [Text] may put under a
  /// [Semantics] or [MouseRegion].
  RenderParagraph? get _paragraph {
    RenderObject? node = child;
    while (node != null) {
      if (node is RenderParagraph) return node;
      if (node is! RenderObjectWithChildMixin<RenderBox>) return null;
      node = node.child;
    }
    return null;
  }

  double? _balancedWidth(RenderParagraph paragraph, double maxWidth) {
    if (paragraph.textAlign == TextAlign.justify || !paragraph.softWrap) {
      return null;
    }
    // Most text is one line: tell from the laid-out paragraph itself, so
    // only text that wraps pays for measuring again.
    final firstLineHeight =
        paragraph.getFullHeightForCaret(const TextPosition(offset: 0));
    if (paragraph.textSize.height < firstLineHeight * 1.5) return null;
    final text = paragraph.text;
    var hasPlaceholder = false;
    text.visitChildren((span) {
      hasPlaceholder = span is PlaceholderSpan;
      return !hasPlaceholder;
    });
    if (hasPlaceholder) return null;
    final painter = TextPainter(
      text: text,
      textAlign: paragraph.textAlign,
      textDirection: paragraph.textDirection,
      textScaler: paragraph.textScaler,
      maxLines: paragraph.maxLines,
      ellipsis: paragraph.overflow == TextOverflow.ellipsis ? '…' : null,
      locale: paragraph.locale,
      strutStyle: paragraph.strutStyle,
      textWidthBasis: paragraph.textWidthBasis,
      textHeightBehavior: paragraph.textHeightBehavior,
    );
    try {
      return postDeeWidthWithoutShortLastLine(painter, maxWidth);
    } finally {
      painter.dispose();
    }
  }

  double _alignedX(RenderParagraph paragraph, double free) {
    final rtl = paragraph.textDirection == TextDirection.rtl;
    return switch (paragraph.textAlign) {
      TextAlign.center => free / 2,
      TextAlign.right => free,
      TextAlign.end => rtl ? 0 : free,
      TextAlign.start => rtl ? free : 0,
      TextAlign.left || TextAlign.justify => 0,
    };
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    // The balanced text keeps its line count, so the size is the plain one.
    return constraints.constrain(child.getDryLayout(constraints));
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    size = constraints.constrain(child.size);
    var offset = Offset.zero;
    final paragraph = _paragraph;
    if (paragraph != null && constraints.hasBoundedWidth) {
      final width = _balancedWidth(paragraph, constraints.maxWidth);
      if (width != null && width < child.size.width) {
        child.layout(
            constraints.copyWith(
                minWidth: constraints.minWidth < width
                    ? constraints.minWidth
                    : 0,
                maxWidth: width),
            parentUsesSize: true);
        offset = Offset(_alignedX(paragraph, size.width - child.size.width), 0);
      }
    }
    (child.parentData! as BoxParentData).offset = offset;
  }
}
