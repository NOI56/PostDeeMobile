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
