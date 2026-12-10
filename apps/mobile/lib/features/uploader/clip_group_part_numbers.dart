import '../../core/models/caption_language.dart';
import '../platforms/social_platform.dart';
import 'clip_group_draft.dart';
import 'clip_part_openings.dart';
import 'platform_publish_preflight.dart';
import 'platform_publish_settings.dart';

/// Part numbers in a split set's captions (owner decision 2026-12-10).
///
/// Every part a channel gets from a split set used to carry the same caption
/// word for word. On a profile that reads as one post repeated, and a viewer
/// who meets part 2 first cannot tell a part 1 exists. So each part's caption
/// (and YouTube title) now starts with its place among that channel's parts,
/// such as "(ตอน 1/3)". It goes first because feeds cut captions short.
///
/// Nothing saved changes: the drafts keep the shared caption, and the number
/// is added to the request that sends the part ([ClipPartNumbering.apply]),
/// the same way each time, so a receipt's recovery sends the same text. The
/// review and the caption cards show the same numbers through this class.
///
/// A part may also have an opening line (clip_part_openings.dart), which
/// goes right after its number: "(ตอน 2/3) บอสเริ่มป้องกันสูงขึ้น" and then
/// the shared caption on the next line. With separate captions the line is
/// instead the first line of the part's own text ([withOpening]), which the
/// seller sees and can change, so sending adds only the number.

/// Where a part sits among the clips one channel gets from a set: [number]
/// of [total], counted from 1 in source order.
class ClipPartNumber {
  const ClipPartNumber(this.number, this.total);

  final int number;
  final int total;

  @override
  bool operator ==(Object other) =>
      other is ClipPartNumber && other.number == number && other.total == total;

  @override
  int get hashCode => Object.hash(number, total);

  @override
  String toString() => '$number/$total';
}

/// [item]'s place among the parts of [group] that go to [platformApiValue],
/// or null when that channel gets this clip alone (the whole clip). Parts
/// count in source order, exactly as the app's part labels do.
ClipPartNumber? clipGroupPartNumber(
    ClipGroupDraft group, ClipGroupItem item, String platformApiValue) {
  final parts = group.items
      .where((part) => part.platformApiValues.contains(platformApiValue))
      .toList()
    ..sort((a, b) {
      final start = a.sourceStartSeconds.compareTo(b.sourceStartSeconds);
      return start != 0
          ? start
          : a.sourceEndSeconds.compareTo(b.sourceEndSeconds);
    });
  final index = parts.indexWhere((part) => part.draftId == item.draftId);
  if (parts.length <= 1 || index < 0) return null;
  return ClipPartNumber(index + 1, parts.length);
}

/// The word before the number in each caption language. A language without
/// an entry (and an Automatic caption whose script names none) gets the bare
/// number, "(1/3)", which reads the same everywhere.
const _partWords = <String, String>{
  'th': 'ตอน ',
  'en': 'Part ',
  'fil': 'Part ',
  'vi': 'Phần ',
  'ja': 'パート',
  'es': 'Parte ',
  'pt': 'Parte ',
  'it': 'Parte ',
  'id': 'Bagian ',
  'ms': 'Bahagian ',
  'lo': 'ຕອນ ',
  'km': 'ភាគ ',
  'my': 'အပိုင်း ',
  'fr': 'Partie ',
  'de': 'Teil ',
  'nl': 'Deel ',
  'ru': 'Часть ',
  'uk': 'Частина ',
  'tr': 'Bölüm ',
  'pl': 'Część ',
  'hi': 'भाग ',
};

/// "(ตอน 1/3)" for [language], a caption output language code.
String clipPartMarker(ClipPartNumber part, {String? language}) =>
    '(${_partWords[language] ?? ''}${part.number}/${part.total})';

/// Vietnamese letters no other catalog language uses: ă đ ơ ư.
const _vietnameseOnly = {0x102, 0x103, 0x110, 0x111, 0x1A0, 0x1A1, 0x1AF, 0x1B0};

/// The caption language [text]'s letters point to, for an Automatic caption
/// whose language the app was not told; null when nothing clear stands out
/// (Latin text, for example, could be any of several languages).
String? captionScriptLanguage(String text) {
  var thai = 0, lao = 0, khmer = 0, myanmar = 0, kana = 0, hangul = 0;
  var han = 0, vietnamese = 0;
  for (final rune in text.runes) {
    if (rune >= 0x0E01 && rune <= 0x0E5B) {
      thai++;
    } else if (rune >= 0x0E81 && rune <= 0x0EDF) {
      lao++;
    } else if (rune >= 0x1780 && rune <= 0x17FF) {
      khmer++;
    } else if (rune >= 0x1000 && rune <= 0x109F) {
      myanmar++;
    } else if (rune >= 0x3040 && rune <= 0x30FF) {
      kana++;
    } else if ((rune >= 0xAC00 && rune <= 0xD7AF) ||
        (rune >= 0x1100 && rune <= 0x11FF) ||
        (rune >= 0x3130 && rune <= 0x318F)) {
      hangul++;
    } else if (rune >= 0x4E00 && rune <= 0x9FFF) {
      han++;
    } else if (_vietnameseOnly.contains(rune) ||
        (rune >= 0x1EA0 && rune <= 0x1EF9)) {
      vietnamese++;
    }
  }
  final scores = {
    'th': thai,
    'lo': lao,
    'km': khmer,
    'my': myanmar,
    // Japanese mixes kana with kanji; kanji alone reads as Chinese.
    'ja': kana > 0 ? kana + han : 0,
    'ko': hangul,
    'zh': kana > 0 ? 0 : han,
  };
  final best = scores.entries.reduce((a, b) => b.value > a.value ? b : a);
  if (best.value >= 2) return best.key;
  return vietnamese >= 2 ? 'vi' : null;
}

/// The part numbers one part of a split set carries, per channel.
class ClipPartNumbering {
  const ClipPartNumbering(
      {required this.parts, this.captionLanguage = 'auto', this.opening});

  /// [item]'s numbers in [group]. [enabled], [captionLanguage] and the
  /// part's opening line default to the saved set's; the composer passes its
  /// live choices ([openings] by draft id).
  factory ClipPartNumbering.forItem(ClipGroupDraft group, ClipGroupItem item,
      {bool? enabled,
      String? captionLanguage,
      Map<String, String>? openings}) {
    if (!(enabled ?? group.numberPartsInCaptions)) return none;
    final opening = openings == null
        ? group.partOpeningFor(item)
        : normalizeClipPartOpening(openings[item.draftId] ?? '');
    return ClipPartNumbering(
      opening: opening == null || opening.isEmpty ? null : opening,
      parts: {
        for (final platform in SocialPlatform.values)
          if (item.platformApiValues.contains(platform.apiValue))
            if (clipGroupPartNumber(group, item, platform.apiValue)
                case final part?)
              platform: part,
      },
      captionLanguage: captionLanguage ??
          group.captionContext?.captionLanguage ??
          'auto',
    );
  }

  static const none = ClipPartNumbering(parts: {});

  /// Channels this part shares with other parts of the set. A channel that
  /// gets the whole clip alone has no entry and no number.
  final Map<SocialPlatform, ClipPartNumber> parts;

  /// The set's caption output language ('auto' when AI chooses).
  final String captionLanguage;

  /// The part's opening line, which follows its number; null for none.
  final String? opening;

  ClipPartNumbering get _numbersOnly =>
      ClipPartNumbering(parts: parts, captionLanguage: captionLanguage);

  bool get isEmpty => parts.isEmpty;

  String? _language(String sample) {
    final chosen = readCaptionOutputLanguage(captionLanguage);
    return chosen == 'auto' ? captionScriptLanguage(sample) : chosen;
  }

  /// "(ตอน 1/3) " when [caption] would start with it on [platform], else
  /// null: the caption step shows it in front of the part's text. The
  /// opening line is part of that text ([withOpening]), not of this.
  String? prefixFor(SocialPlatform platform, String caption) {
    final numbered = _numbersOnly.caption(platform, caption);
    return numbered == caption
        ? null
        : numbered.substring(0, numbered.length - caption.trimLeft().length);
  }

  /// [text] as [platform] gets it: the part number first, then the part's
  /// opening line, then [text] on the next line. Left as it is when the
  /// channel gets no number, the text is empty (a YouTube Short may have
  /// only a title), or the seller already wrote this part's number in its
  /// first line. The opening line is left out when the text already starts
  /// with it or it would take the caption past the channel's limit, and the
  /// number too when even the number alone would.
  String caption(SocialPlatform platform, String text) {
    final part = parts[platform];
    final body = text.trimLeft();
    if (part == null || body.trim().isEmpty || _numbered(body, part)) {
      return text;
    }
    final marker = clipPartMarker(part, language: _language(body));
    final line = opening;
    if (line != null && body.split('\n').first.trim() != line) {
      final opened = '$marker $line\n$body';
      if (_fits(platform, opened)) return opened;
    }
    final numbered = '$marker $body';
    return _fits(platform, numbered) ? numbered : text;
  }

  /// [text] with the part's opening line as its first line, as a split
  /// set's separate caption for [platform] starts. Left as it is when the
  /// channel gets no number, the part has no line, the text is empty or
  /// already starts with the line, or the numbered result would pass the
  /// channel's limit ([caption] then leaves the line out too).
  String withOpening(SocialPlatform platform, String text) {
    final part = parts[platform];
    final line = opening;
    final body = text.trimLeft();
    if (part == null ||
        line == null ||
        body.trim().isEmpty ||
        _numbered(body, part) ||
        body.split('\n').first.trim() == line) {
      return text;
    }
    final opened = '$line\n$body';
    final marker = clipPartMarker(part, language: _language(body));
    return _fits(platform, '$marker $opened') ? opened : text;
  }

  /// [text] without the opening line [withOpening] put on top of it, so the
  /// caption the parts of a channel share can be read back from a part.
  String withoutOpening(SocialPlatform platform, String text) {
    final line = opening;
    if (parts[platform] == null || line == null) return text;
    final body = text.trimLeft();
    return body.startsWith('$line\n') ? body.substring(line.length + 1) : text;
  }

  /// [title] with YouTube's part number in front, read in the language of
  /// [description] (the YouTube caption) when there is one. Left as it is
  /// when the result would pass YouTube's 100-character limit.
  String youtubeTitle(String title, {String description = ''}) {
    final part = parts[SocialPlatform.youtubeShorts];
    final body = title.trim();
    if (part == null || body.isEmpty || _numbered(body, part)) return title;
    final sample = description.trim().isEmpty ? body : description;
    final numbered = '${clipPartMarker(part, language: _language(sample))} $body';
    return numbered.runes.length <= 100 ? numbered : title;
  }

  /// The settings a part is sent with: every channel's caption written out
  /// (numbered where it has a number) and the YouTube title numbered.
  /// [caption] is the part's shared caption; [platforms] its channels. A
  /// part with separate captions gets only the number: its opening line is
  /// already in its text, where the seller may have changed it.
  PlatformPublishSettings apply(PlatformPublishSettings settings,
      {required String caption, required Iterable<SocialPlatform> platforms}) {
    final targets = platforms.toSet();
    if (!targets.any(parts.containsKey)) return settings;
    final numbering = settings.usePlatformCaptions ? _numbersOnly : this;
    final resolved = settings.resolvedForCaption(caption);
    final youtube = SocialPlatform.youtubeShorts;
    return resolved.copyWith(
      usePlatformCaptions: true,
      platformCaptions: {
        ...resolved.platformCaptions,
        for (final platform in targets)
          platform: numbering.caption(
              platform, resolved.effectiveCaption(platform, caption)),
      },
      youtubeTitle: targets.contains(youtube)
          ? youtubeTitle(resolved.youtubeTitle,
              description: resolved.effectiveCaption(youtube, caption))
          : null,
    );
  }

  static bool _numbered(String text, ClipPartNumber part) {
    final firstLine = text.split('\n').first;
    return RegExp('(^|[^0-9])${part.number}\\s*/\\s*${part.total}([^0-9]|\$)')
        .hasMatch(firstLine);
  }

  static bool _fits(SocialPlatform platform, String text) =>
      (platform != SocialPlatform.tiktok || text.trim().length <= 2200) &&
      validatePlatformPublishPreflight(
              selectedPlatforms: {platform}, caption: text) ==
          null;
}
