enum CaptionWritingTone {
  auto('auto', 'อัตโนมัติ'),
  friendly('friendly', 'เป็นกันเอง'),
  playful('playful', 'สนุก/ตลก'),
  directReview('direct_review', 'รีวิวตรง ๆ'),
  softSell('soft_sell', 'ขายแบบนุ่มนวล');

  const CaptionWritingTone(this.value, this.label);
  final String value;
  final String label;
}

enum CaptionWritingLength {
  auto('auto', 'อัตโนมัติ'),
  short('short', 'สั้น กระชับ'),
  medium('medium', 'เล่าเพิ่มอีกนิด');

  const CaptionWritingLength(this.value, this.label);
  final String value;
  final String label;
}

enum CaptionWritingEmoji {
  auto('auto', 'อัตโนมัติ'),
  none('none', 'ไม่ใช้อีโมจิ'),
  light('light', 'ใช้เล็กน้อย');

  const CaptionWritingEmoji(this.value, this.label);
  final String value;
  final String label;
}

/// Most sellers post captions without emoji, so AI captions use none until
/// the seller picks another choice (owner decision 2026-11-15).
const defaultCaptionWritingEmoji = CaptionWritingEmoji.none;

/// Examples describe writing style only, never facts about the new clip.
class CaptionWritingStyle {
  const CaptionWritingStyle({
    this.tone = CaptionWritingTone.auto,
    this.length = CaptionWritingLength.auto,
    this.emoji = defaultCaptionWritingEmoji,
    this.examples = const [],
  });

  final CaptionWritingTone tone;
  final CaptionWritingLength length;
  final CaptionWritingEmoji emoji;
  final List<String> examples;

  String get summary => [tone.label, length.label, emoji.label].join(' · ');

  CaptionWritingStyle copyWith({
    CaptionWritingTone? tone,
    CaptionWritingLength? length,
    CaptionWritingEmoji? emoji,
    List<String>? examples,
  }) =>
      CaptionWritingStyle(
        tone: tone ?? this.tone,
        length: length ?? this.length,
        emoji: emoji ?? this.emoji,
        examples: _normalizeExamples(examples ?? this.examples),
      );

  Map<String, Object?> toJson() => {
        'tone': tone.value,
        'length': length.value,
        'emoji': emoji.value,
        'examples': _normalizeExamples(examples),
      };

  factory CaptionWritingStyle.fromJson(Map<String, Object?> json) =>
      CaptionWritingStyle(
        tone: CaptionWritingTone.values
                .where((value) => value.value == json['tone'])
                .firstOrNull ??
            CaptionWritingTone.auto,
        length: CaptionWritingLength.values
                .where((value) => value.value == json['length'])
                .firstOrNull ??
            CaptionWritingLength.auto,
        emoji: CaptionWritingEmoji.values
                .where((value) => value.value == json['emoji'])
                .firstOrNull ??
            defaultCaptionWritingEmoji,
        examples: _normalizeExamples(json['examples']),
      );
}

List<String> _normalizeExamples(Object? value) {
  if (value is! List) return const [];
  final examples = <String>[];
  for (final item in value) {
    if (item is! String) continue;
    var text = cleanCaptionStyleExample(item);
    if (text.length > 500) {
      text = text.substring(0, 500);
      final last = text.codeUnitAt(text.length - 1);
      if (last >= 0xd800 && last <= 0xdbff) {
        text = text.substring(0, text.length - 1);
      }
      text = text.trimRight();
    }
    if (text.isEmpty || examples.contains(text)) continue;
    examples.add(text);
    if (examples.length == 3) break;
  }
  return List.unmodifiable(examples);
}

// An example teaches how the seller writes, not what an earlier post said:
// these parts are product- or shop-specific, and contacts must not be sent to
// the AI provider with every request. Order matters: links and emails go
// before the bare-domain and handle rules that would leave half of them.
final List<RegExp> _styleExampleNoise = [
  RegExp(r'(?:https?://|www\.)\S+', caseSensitive: false),
  RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+'),
  // A chat id after a LINE label: "Line: shop", "LINE ID: shop", "ไลน์ @shop".
  RegExp(r'(?:\bline\s*(?:id)?\s*[:：]|ไอดี\s*ไลน์|ไลน์\s*(?:ไอดี)?)\s*[:：]?\s*@?[A-Za-z0-9._-]+',
      caseSensitive: false),
  RegExp(r'(?<![A-Za-z0-9_@])@[A-Za-z0-9._]{2,}'),
  RegExp(
      r'\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:com|net|org|co|th|me|app|link|ly|io|shop|store|asia|page|gl|to|cc|info|biz|vn|ph|id|my|sg)\b(?:/\S*)?',
      caseSensitive: false),
  // Nine or more digits: a phone number, never a price or a count.
  RegExp(r'(?<![A-Za-z0-9_])\+?\d(?:[ .-]?\d){8,}(?![A-Za-z0-9_])'),
  RegExp(r'[#＃][^\s#＃]+'),
];

/// The part of [text] worth keeping as a writing-style example: without
/// hashtags, links, emails, phone numbers and chat ids, with tidy spacing.
String cleanCaptionStyleExample(String text) {
  var result = text;
  for (final pattern in _styleExampleNoise) {
    result = result.replaceAll(pattern, ' ');
  }
  final lines = result
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t ]+'), ' ').trim());
  return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// Fewer changed letters than this is a typo fix or a swapped word, so the
/// caption is still the AI's writing and is not learned.
const minCaptionStyleEditLetters = 4;

final RegExp _notLetter = RegExp(r'[^\p{L}\p{M}]', unicode: true);

String _styleLetters(String text) {
  final letters =
      cleanCaptionStyleExample(text).replaceAll(_notLetter, '').toLowerCase();
  // Captions are short; the cap only bounds the comparison for pasted essays.
  return letters.length > 1000 ? letters.substring(0, 1000) : letters;
}

/// How many letters the seller changed between [original] and [edited],
/// ignoring numbers, prices, hashtags, links, contacts, spacing and
/// punctuation.
int captionStyleEditSize(String original, String edited) {
  final a = _styleLetters(original);
  final b = _styleLetters(edited);
  if (a == b) return 0;
  var previous = List<int>.generate(b.length + 1, (index) => index);
  var current = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    current[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final substitution =
          previous[j - 1] + (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1);
      final deletion = previous[j] + 1;
      final insertion = current[j - 1] + 1;
      var best = substitution < deletion ? substitution : deletion;
      if (insertion < best) best = insertion;
      current[j] = best;
    }
    final swap = previous;
    previous = current;
    current = swap;
  }
  return previous[b.length];
}

/// Whether an edited AI caption carries enough of the seller's own writing
/// to be remembered as a style example.
bool isMeaningfulCaptionStyleEdit(String original, String edited) =>
    cleanCaptionStyleExample(edited).isNotEmpty &&
    captionStyleEditSize(original, edited) >= minCaptionStyleEditLetters;

class CaptionWritingStyleProfile {
  const CaptionWritingStyleProfile({
    this.style = const CaptionWritingStyle(),
    this.rememberEdits = true,
  });

  final CaptionWritingStyle style;
  final bool rememberEdits;

  CaptionWritingStyle get forGeneration =>
      rememberEdits ? style.copyWith() : style.copyWith(examples: const []);

  CaptionWritingStyleProfile copyWith({
    CaptionWritingStyle? style,
    bool? rememberEdits,
  }) =>
      CaptionWritingStyleProfile(
        style: style ?? this.style,
        rememberEdits: rememberEdits ?? this.rememberEdits,
      );

  CaptionWritingStyleProfile withLearnedCaption(String caption) {
    if (!rememberEdits || caption.trim().isEmpty) return this;
    return copyWith(
        style: style.copyWith(examples: [caption, ...style.examples]));
  }

  /// Adds a caption the seller pasted, first in the list. Unlike learning,
  /// this is the seller's explicit choice, so it does not depend on
  /// [rememberEdits]; switched off, examples are still kept but not sent.
  CaptionWritingStyleProfile withAddedExample(String caption) => copyWith(
      style: style.copyWith(examples: [caption, ...style.examples]));

  /// Removes one remembered example and keeps every other preference.
  CaptionWritingStyleProfile withoutExample(String example) => copyWith(
      style: style.copyWith(examples: [
        for (final item in style.examples)
          if (item != example) item,
      ]));

  // The version stays 1 so an older build still reads this profile; the
  // marker tells a newer build that the emoji value was saved after the
  // no-emoji default arrived.
  Map<String, Object?> toJson() => {
        'version': 1,
        'style': style.toJson(),
        'rememberEdits': rememberEdits,
        _emojiDefaultKey: defaultCaptionWritingEmoji.value,
      };

  static const _emojiDefaultKey = 'emojiDefault';

  factory CaptionWritingStyleProfile.fromJson(Map<String, Object?> json) {
    final style = json['style'];
    if (json['version'] != 1 || style is! Map) {
      return const CaptionWritingStyleProfile();
    }
    var parsed = CaptionWritingStyle.fromJson(Map<String, Object?>.from(style));
    // Earlier builds saved their Auto default along with learned captions,
    // so an unmarked Auto was not a choice the seller made.
    if (json[_emojiDefaultKey] != defaultCaptionWritingEmoji.value &&
        parsed.emoji == CaptionWritingEmoji.auto) {
      parsed = parsed.copyWith(emoji: defaultCaptionWritingEmoji);
    }
    return CaptionWritingStyleProfile(
      style: parsed,
      rememberEdits: json['rememberEdits'] != false,
    );
  }
}
