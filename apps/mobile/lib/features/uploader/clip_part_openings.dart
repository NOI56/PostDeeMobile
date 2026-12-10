import 'clip_group_draft.dart';

/// One opening line for one part of a split set (owner decision 2026-12-10).
///
/// Part numbers alone ("(ตอน 1/3)") leave every part's caption the same
/// after the number. So the AI that writes the set's caption also writes one
/// short line per part from what is heard and seen in that part, and the
/// part's captions start with it right after the number:
/// "(ตอน 2/3) บอสเริ่มป้องกันสูงขึ้น" and then the shared caption on the next
/// line. The seller can edit or clear each line on the caption step.
///
/// The line belongs to the part's time range in the source clip. When the
/// part's start or end moves, the line no longer describes it and is not
/// used ([fits]); the seller sees an empty line for that part instead.
class ClipPartOpening {
  const ClipPartOpening({
    required this.text,
    required this.sourceStartSeconds,
    required this.sourceEndSeconds,
  });

  final String text;
  final double sourceStartSeconds;
  final double sourceEndSeconds;

  /// Whether this line was written for [item]'s current time range.
  bool fits(ClipGroupItem item) =>
      item.sourceStartSeconds == sourceStartSeconds &&
      item.sourceEndSeconds == sourceEndSeconds;

  Map<String, Object?> toJson() => {
        'text': text,
        'sourceStartSeconds': sourceStartSeconds,
        'sourceEndSeconds': sourceEndSeconds,
      };

  factory ClipPartOpening.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Invalid clip part opening');
    }
    final text = json['text'];
    final start = json['sourceStartSeconds'];
    final end = json['sourceEndSeconds'];
    if (text is! String ||
        text.length > clipPartOpeningStoredMaxLength ||
        start is! num ||
        end is! num ||
        !start.isFinite ||
        !end.isFinite) {
      throw const FormatException('Invalid clip part opening');
    }
    return ClipPartOpening(
        text: text,
        sourceStartSeconds: start.toDouble(),
        sourceEndSeconds: end.toDouble());
  }

  @override
  bool operator ==(Object other) =>
      other is ClipPartOpening &&
      other.text == text &&
      other.sourceStartSeconds == sourceStartSeconds &&
      other.sourceEndSeconds == sourceEndSeconds;

  @override
  int get hashCode => Object.hash(text, sourceStartSeconds, sourceEndSeconds);
}

/// The longest opening line the caption step takes, in characters. The AI
/// writes about 60; the server drops anything past 80.
const clipPartOpeningMaxLength = 80;

/// A coarse bound for reading saved lines; the caption step's limit is
/// [clipPartOpeningMaxLength].
const clipPartOpeningStoredMaxLength = 1000;

/// [text] as an opening line: one line, trimmed, inner spaces kept.
String normalizeClipPartOpening(String text) =>
    text.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ').trim();
