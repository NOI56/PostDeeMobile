part of 'uploader_screen.dart';

/// Opening lines for the parts of a split set (owner decision 2026-12-10;
/// see `clip_part_openings.dart`). When the seller asks AI for the set's
/// caption, the request names each numbered part's time range and the AI
/// answers one line per part, at no extra cost. Each line has its own field
/// under the part-number switch, where the seller can edit or clear it.

/// The second each uploaded caption frame was taken at, by its storage key,
/// until the request that sends the frames reads it.
final _captionFrameSecondsByKey = <String, double>{};

/// The parts a split set's AI caption asks opening lines for, and which
/// draft each request id stands for.
class _ComposerCaptionParts {
  const _ComposerCaptionParts(this.parts, this.draftIds);

  final List<RealClipCaptionPart> parts;
  final Map<String, String> draftIds;

  /// The answer's lines by draft id.
  Map<String, String> openingsFrom(Map<String, String> answer) => {
        for (final entry in answer.entries)
          if (draftIds[entry.key] case final draftId?) draftId: entry.value,
      };
}

/// The most parts one request asks lines for; a longer set gets numbers only.
const _maxCaptionParts = 30;

extension _UploaderClipPartOpenings on _UploaderScreenState {
  /// The numbered parts of the set on screen, for the AI caption request:
  /// null outside a set, with the part-number switch off, once a part may
  /// have been sent, when the AI is not shown the set's original clip, or
  /// with fewer than two or more than [_maxCaptionParts] numbered parts.
  _ComposerCaptionParts? _composerCaptionParts() {
    final c = _clipCaptionComposer;
    if (c == null ||
        !c.partNumbers ||
        c.sharedLocked ||
        _localFilePathController.text.trim() != c.source.videoPath) {
      return null;
    }
    final items = _composerNumberedItems(c);
    if (items.length < 2 || items.length > _maxCaptionParts) return null;
    final parts = <RealClipCaptionPart>[];
    final draftIds = <String, String>{};
    for (final (index, item) in items.indexed) {
      final id = 'p${index + 1}';
      parts.add(RealClipCaptionPart(
          id: id,
          startSeconds: item.sourceStartSeconds,
          endSeconds: item.sourceEndSeconds));
      draftIds[id] = item.draftId;
    }
    return _ComposerCaptionParts(parts, draftIds);
  }

  /// The parts some channel numbers, in source order.
  List<ClipGroupItem> _composerNumberedItems(_ClipCaptionComposer c) => [
        for (final item in c.group.items)
          if (!ClipPartNumbering.forItem(c.group, item, enabled: true).isEmpty)
            item,
      ]..sort((a, b) {
          final start = a.sourceStartSeconds.compareTo(b.sourceStartSeconds);
          return start != 0
              ? start
              : a.sourceEndSeconds.compareTo(b.sourceEndSeconds);
        });

  /// The seconds of [frameKeys], or none unless every frame has one.
  List<double> _captionFrameSecondsFor(List<String> frameKeys) {
    final seconds = [for (final key in frameKeys) _captionFrameSecondsByKey[key]];
    for (final key in frameKeys) {
      _captionFrameSecondsByKey.remove(key);
    }
    return seconds.contains(null) ? const [] : seconds.cast<double>();
  }

  /// Puts the lines of an accepted AI caption into the part fields. A part
  /// the AI wrote nothing for keeps its line.
  void _applyComposerPartOpenings(Map<String, String> openings) {
    final c = _clipCaptionComposer;
    if (c == null || c.sharedLocked || openings.isEmpty) return;
    for (final entry in openings.entries) {
      c.opening(entry.key).text = entry.value;
    }
  }

  /// The lines to save with the set, bound to each part's time range. A
  /// saved line whose part has since moved is dropped unless the seller
  /// changed it.
  Map<String, ClipPartOpening> _composerPartOpenings(_ClipCaptionComposer c) {
    final lines = <String, ClipPartOpening>{};
    for (final item in c.group.items) {
      final text = normalizeClipPartOpening(c.openings[item.draftId]?.text ?? '');
      if (text.isEmpty) continue;
      final saved = c.group.partOpenings[item.draftId];
      if (saved != null &&
          !saved.fits(item) &&
          normalizeClipPartOpening(saved.text) == text) {
        continue;
      }
      lines[item.draftId] = ClipPartOpening(
          text: text,
          sourceStartSeconds: item.sourceStartSeconds,
          sourceEndSeconds: item.sourceEndSeconds);
    }
    return lines;
  }

  /// Empties the fields of parts whose saved line was written for a time
  /// range the part no longer has (after its start or end moved).
  void _dropMovedComposerOpenings(_ClipCaptionComposer c) {
    for (final item in c.group.items) {
      final saved = c.group.partOpenings[item.draftId];
      final field = c.openings[item.draftId];
      if (saved != null &&
          field != null &&
          !saved.fits(item) &&
          normalizeClipPartOpening(field.text) ==
              normalizeClipPartOpening(saved.text)) {
        field.clear();
      }
    }
  }

  /// One field per numbered part, under the part-number switch.
  List<Widget> _composerPartOpeningFields(
      BuildContext context, _ClipCaptionComposer c) {
    if (!c.partNumbers) return const [];
    final items = _composerNumberedItems(c);
    if (items.isEmpty) return const [];
    final enabled = !c.sharedLocked && !_captionControlsBusy;
    return [
      PostDeeCard(
        key: const ValueKey('clip-group-part-openings'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeBalancedWrap(
                child: Text(
                    keepWordsTogether(uploaderText(context,
                        'ประโยคเปิดของแต่ละตอน', 'Opening line for each part')),
                    style: Theme.of(context).textTheme.titleSmall)),
            const SizedBox(height: AppTheme.spaceXs),
            PostDeeBalancedWrap(
                child: Text(
                    keepWordsTogether(uploaderText(
                        context,
                        'ต่อจากเลขตอน ให้แต่ละตอนขึ้นต้นต่างกัน AI เขียนให้ตอนสร้างแคปชั่น หรือพิมพ์เองก็ได้',
                        'Follows the part number so each part opens differently. AI fills these in when it writes the caption, or type your own.')),
                    style: TextStyle(color: AppTheme.textSecondary))),
            for (final item in items) ...[
              const SizedBox(height: AppTheme.spaceMd),
              TextField(
                key: ValueKey('clip-group-part-opening-${item.draftId}'),
                controller: c.opening(item.draftId),
                enabled: enabled,
                maxLength: clipPartOpeningMaxLength,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')),
                ],
                decoration: InputDecoration(
                  labelText: _composerPartOpeningLabel(context, c, item),
                  hintText: uploaderText(context, 'ไม่บังคับ', 'Optional'),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppTheme.spaceMd),
    ];
  }

  /// "Facebook Reels ตอน 1/3 · 0:00–1:30": each channel that numbers the
  /// part, then its time range in the original clip.
  String _composerPartOpeningLabel(
      BuildContext context, _ClipCaptionComposer c, ClipGroupItem item) {
    final numbering = ClipPartNumbering.forItem(c.group, item, enabled: true);
    final channels = [
      for (final platform in numbering.parts.keys)
        '${platform.label} ${clipGroupPartLabel(context, c.group, item, platformApiValue: platform.apiValue)}',
    ];
    return '${channels.join(' · ')} · '
        '${formatClipSplitTime(item.sourceStartSeconds)}–'
        '${formatClipSplitTime(item.sourceEndSeconds)}';
  }
}
