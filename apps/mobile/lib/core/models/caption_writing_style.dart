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
    var text = item.trim();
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
