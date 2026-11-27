import 'dart:convert';

/// Tones the seller can ask for. [label] names the chip, [shortLabel] the
/// summary on the AI settings sheet, and [example] shows how the tone reads
/// (owner request 2026-11-27: the choices looked confusing without one).
enum CaptionWritingTone {
  auto('auto', 'ให้ AI เลือกตามคลิป', 'ให้ AI เลือก',
      'AI ดูคลิปแล้วเลือกน้ำเสียงที่เข้ากันให้เอง'),
  friendly('friendly', 'เป็นกันเอง', 'เป็นกันเอง',
      '“วันนี้มาเล่าให้ฟัง ตัวนี้หยิบใช้บ่อยสุดเลย”'),
  playful('playful', 'สนุก/ตลก', 'สนุก/ตลก',
      '“เปิดกล่องมาแล้วยิ้มไม่หุบเลยจ้า”'),
  directReview('direct_review', 'รีวิวตรง ๆ', 'รีวิวตรง ๆ',
      '“ข้อดีคือพกง่าย ข้อเสียคือสายสั้นไปนิด”'),
  softSell('soft_sell', 'ขายแบบนุ่มนวล', 'ขายแบบนุ่มนวล',
      '“ใครกำลังมองหาอยู่ ลองเก็บตัวนี้ไว้เป็นตัวเลือกนะ”');

  const CaptionWritingTone(
      this.value, this.label, this.shortLabel, this.example);
  final String value;
  final String label;
  final String shortLabel;
  final String example;
}

/// The API writes one or two sentences (at most 150 characters) for every
/// length except `medium` (three or four, at most 300). The old "Auto"
/// choice therefore wrote exactly like short; the owner removed it on
/// 2026-11-27 and a saved `auto` loads as [short].
enum CaptionWritingLength {
  short('short', 'สั้น · 1–2 ประโยค', 'สั้น'),
  medium('medium', 'ยาวขึ้น · 3–4 ประโยค', 'ยาวขึ้น');

  const CaptionWritingLength(this.value, this.label, this.shortLabel);
  final String value;
  final String label;
  final String shortLabel;
}

/// AI captions never use emoji. The owner removed the seller's emoji choice
/// on 2026-11-27 (it defaulted to no emoji since 2026-11-15). The API still
/// reads `emoji` and treats a missing value as `auto`, so every request and
/// account copy keeps sending `none`; an older build's saved Auto or Light
/// choice loads as no emoji.
const captionWritingEmojiValue = 'none';

/// Examples describe writing style only, never facts about the new clip.
class CaptionWritingStyle {
  const CaptionWritingStyle({
    this.tone = CaptionWritingTone.auto,
    this.length = CaptionWritingLength.short,
    this.examples = const [],
    this.pinnedExamples = const [],
  });

  final CaptionWritingTone tone;
  final CaptionWritingLength length;
  final List<String> examples;

  /// Examples the seller pinned: a new edit never pushes them out.
  final List<String> pinnedExamples;

  String get summary => [tone.shortLabel, length.shortLabel].join(' · ');

  bool isPinned(String example) => pinnedExamples.contains(example);

  CaptionWritingStyle copyWith({
    CaptionWritingTone? tone,
    CaptionWritingLength? length,
    List<String>? examples,
    List<String>? pinnedExamples,
  }) {
    final nextExamples = _normalizeExamples(examples ?? this.examples);
    return CaptionWritingStyle(
      tone: tone ?? this.tone,
      length: length ?? this.length,
      examples: nextExamples,
      pinnedExamples:
          _normalizePins(pinnedExamples ?? this.pinnedExamples, nextExamples),
    );
  }

  /// [text] first in the list. When that makes four, the oldest example
  /// that is not pinned leaves; with three pinned there is no room and the
  /// style is returned unchanged.
  CaptionWritingStyle withNewExample(String text) {
    final cleaned = _normalizeExamples([text]);
    if (cleaned.isEmpty) return this;
    final example = cleaned.single;
    final next = [example, ...examples.where((item) => item != example)];
    while (next.length > 3) {
      final index = next.lastIndexWhere(
          (item) => item != example && !pinnedExamples.contains(item));
      if (index < 0) return this;
      next.removeAt(index);
    }
    return copyWith(examples: next);
  }

  /// This (the account's) style with [phone]'s examples added while there
  /// is room, keeping this style's choices and pins and [phone]'s pins on
  /// the examples it adds. Used once when a phone-only copy meets the account.
  CaptionWritingStyle mergedWith(CaptionWritingStyle phone) {
    final next = [...examples];
    for (final example in phone.examples) {
      if (next.length >= 3) break;
      if (!next.contains(example)) next.add(example);
    }
    return copyWith(examples: next, pinnedExamples: [
      ...pinnedExamples,
      ...phone.pinnedExamples.where(next.contains),
    ]);
  }

  CaptionWritingStyle withPinned(String example, bool pinned) =>
      copyWith(pinnedExamples: [
        for (final item in examples)
          if (item == example ? pinned : pinnedExamples.contains(item)) item,
      ]);

  /// The shape the caption API reads as `writingStyle`. Pins stay on the
  /// phone and in the account copy.
  Map<String, Object?> toJson() => {
        'tone': tone.value,
        'length': length.value,
        'emoji': captionWritingEmojiValue,
        'examples': _normalizeExamples(examples),
      };

  /// [toJson] plus the pins, for the phone copy and the account copy.
  Map<String, Object?> toStoredJson() => {
        ...toJson(),
        'pinnedExamples': _normalizePins(pinnedExamples, examples),
      };

  factory CaptionWritingStyle.fromJson(Map<String, Object?> json) {
    final examples = _normalizeExamples(json['examples']);
    return CaptionWritingStyle(
      tone: CaptionWritingTone.values
              .where((value) => value.value == json['tone'])
              .firstOrNull ??
          CaptionWritingTone.auto,
      length: CaptionWritingLength.values
              .where((value) => value.value == json['length'])
              .firstOrNull ??
          CaptionWritingLength.short,
      examples: examples,
      pinnedExamples: _normalizePins(json['pinnedExamples'], examples),
    );
  }
}

/// Pins that name a kept example, in the examples' order.
List<String> _normalizePins(Object? value, List<String> examples) {
  if (value is! List) return const [];
  final pins = _normalizeExamples(value).toSet();
  return List.unmodifiable(examples.where(pins.contains));
}

/// Which saved style a caption uses: the account set it posts to ("บัญชี
/// 1/2/3", 1 while account sets are off) and the caption language, as the
/// owner chose on 2026-11-22.
class CaptionStyleSlot {
  const CaptionStyleSlot({this.accountSet = 1, this.captionLanguage = 'auto'});

  static const initial = CaptionStyleSlot();

  final int accountSet;

  /// A caption output language code, or 'auto' (the clip's language).
  final String captionLanguage;

  String get key => '$accountSet|$captionLanguage';

  @override
  bool operator ==(Object other) =>
      other is CaptionStyleSlot &&
      other.accountSet == accountSet &&
      other.captionLanguage == captionLanguage;

  @override
  int get hashCode => Object.hash(accountSet, captionLanguage);

  @override
  String toString() => key;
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

/// The most text cleaned at once. Some patterns take time that grows with
/// the square of a long run of letters, so a pasted essay or a 60,000-letter
/// Facebook caption is cut first; an example keeps at most 500 anyway.
const _maxCleanedLength = 4000;

/// The part of [text] worth keeping as a writing-style example: without
/// hashtags, links, emails, phone numbers and chat ids, with tidy spacing.
String cleanCaptionStyleExample(String text) {
  var result = text;
  if (result.length > _maxCleanedLength) {
    result = result.substring(0, _maxCleanedLength);
    final last = result.codeUnitAt(result.length - 1);
    if (last >= 0xd800 && last <= 0xdbff) {
      result = result.substring(0, result.length - 1);
    }
  }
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

String _styleLetters(String text) =>
    cleanCaptionStyleExample(text).replaceAll(_notLetter, '').toLowerCase();

/// How many letters the seller changed between [original] and [edited],
/// ignoring numbers, prices, hashtags, links, contacts, spacing and
/// punctuation.
int captionStyleEditSize(String original, String edited) {
  var a = _styleLetters(original);
  var b = _styleLetters(edited);
  if (a == b) return 0;
  // Only the changed middle needs comparing; the shared start and end do not
  // change the count, so an edit late in a long caption still counts.
  var start = 0;
  while (start < a.length &&
      start < b.length &&
      a.codeUnitAt(start) == b.codeUnitAt(start)) {
    start++;
  }
  var endA = a.length;
  var endB = b.length;
  while (endA > start &&
      endB > start &&
      a.codeUnitAt(endA - 1) == b.codeUnitAt(endB - 1)) {
    endA--;
    endB--;
  }
  a = a.substring(start, endA);
  b = b.substring(start, endB);
  // A rewrite this long is clearly the seller's own; skip the full table.
  if (a.length > 1000 || b.length > 1000) {
    return a.length > b.length ? a.length : b.length;
  }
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
    this.storedOnAccount = false,
    this.provisional = false,
  });

  final CaptionWritingStyle style;
  final bool rememberEdits;

  /// Whether this copy is kept with the PostDee account (the server answered)
  /// rather than only on this phone. Set by the store, never saved.
  final bool storedOnAccount;

  /// Read from an older or offline copy because the account copy could not
  /// be loaded: good for writing captions, never saved back over it.
  final bool provisional;

  CaptionWritingStyle get forGeneration =>
      rememberEdits ? style.copyWith() : style.copyWith(examples: const []);

  CaptionWritingStyleProfile copyWith({
    CaptionWritingStyle? style,
    bool? rememberEdits,
    bool? storedOnAccount,
    bool? provisional,
  }) =>
      CaptionWritingStyleProfile(
        style: style ?? this.style,
        rememberEdits: rememberEdits ?? this.rememberEdits,
        storedOnAccount: storedOnAccount ?? this.storedOnAccount,
        provisional: provisional ?? this.provisional,
      );

  CaptionWritingStyleProfile withLearnedCaption(String caption) {
    if (!rememberEdits || caption.trim().isEmpty) return this;
    return copyWith(style: style.withNewExample(caption));
  }

  /// Adds a caption the seller pasted, first in the list. Unlike learning,
  /// this is the seller's explicit choice, so it does not depend on
  /// [rememberEdits]; switched off, examples are still kept but not sent.
  CaptionWritingStyleProfile withAddedExample(String caption) =>
      copyWith(style: style.withNewExample(caption));

  /// Removes one remembered example and keeps every other preference.
  CaptionWritingStyleProfile withoutExample(String example) => copyWith(
      style: style.copyWith(examples: [
        for (final item in style.examples)
          if (item != example) item,
      ]));

  CaptionWritingStyleProfile withExamplePinned(String example, bool pinned) =>
      copyWith(style: style.withPinned(example, pinned));

  /// Whether two profiles keep the same choices and examples; where the copy
  /// is kept does not count.
  bool sameContentAs(CaptionWritingStyleProfile other) =>
      jsonEncode(toJson()) == jsonEncode(other.toJson());

  // The version stays 1 so an older build still reads this profile.
  Map<String, Object?> toJson() => {
        'version': 1,
        'style': style.toStoredJson(),
        'rememberEdits': rememberEdits,
      };

  factory CaptionWritingStyleProfile.fromJson(Map<String, Object?> json) {
    final style = json['style'];
    if (json['version'] != 1 || style is! Map) {
      return const CaptionWritingStyleProfile();
    }
    return CaptionWritingStyleProfile(
      style: CaptionWritingStyle.fromJson(Map<String, Object?>.from(style)),
      rememberEdits: json['rememberEdits'] != false,
    );
  }
}
