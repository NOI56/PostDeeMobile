import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/models/caption_writing_style.dart';

// Owner request 2026-11-27: the writing style sheet looked confusing. Length
// "Auto" wrote exactly like "Short" (the API reads every length except
// "medium" as one or two sentences, at most 150 characters), so the choice
// is gone, and the tone "Auto" names who decides.
void main() {
  test('length offers only short and longer, short first', () {
    expect(CaptionWritingLength.values,
        [CaptionWritingLength.short, CaptionWritingLength.medium]);
    expect(CaptionWritingLength.short.label, 'สั้น · 1–2 ประโยค');
    expect(CaptionWritingLength.medium.label, 'ยาวขึ้น · 3–4 ประโยค');
    expect(CaptionWritingLength.short.shortLabel, 'สั้น');
    expect(CaptionWritingLength.medium.shortLabel, 'ยาวขึ้น');
    expect(const CaptionWritingStyle().length, CaptionWritingLength.short);
  });

  test('a saved automatic length loads as short and is sent as short', () {
    final style = CaptionWritingStyle.fromJson(
        {'tone': 'friendly', 'length': 'auto', 'examples': <String>[]});
    expect(style.length, CaptionWritingLength.short);
    expect(style.toJson()['length'], 'short');
    expect(CaptionWritingStyle.fromJson(const {}).toJson()['length'], 'short');
    expect(
        CaptionWritingStyle.fromJson(const {'length': 'medium'})
            .toJson()['length'],
        'medium');
  });

  test('the automatic tone says AI picks, and every tone has an example', () {
    expect(CaptionWritingTone.auto.value, 'auto');
    expect(CaptionWritingTone.auto.label, 'ให้ AI เลือกตามคลิป');
    expect(CaptionWritingTone.auto.shortLabel, 'ให้ AI เลือก');
    for (final tone in CaptionWritingTone.values) {
      expect(tone.example.trim(), isNotEmpty, reason: tone.value);
    }
    expect(
        CaptionWritingTone.values.map((tone) => tone.example).toSet().length,
        CaptionWritingTone.values.length);
  });

  test('the summary names the tone and the length in short words', () {
    expect(const CaptionWritingStyle().summary, 'ให้ AI เลือก · สั้น');
    expect(
        const CaptionWritingStyle(
                tone: CaptionWritingTone.softSell,
                length: CaptionWritingLength.medium)
            .summary,
        'ขายแบบนุ่มนวล · ยาวขึ้น');
  });
}
