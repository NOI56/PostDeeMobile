part of 'uploader_screen.dart';

/// Opening lines for the parts of a split set (owner decision 2026-12-10;
/// see `clip_part_openings.dart`). When the seller asks AI for the set's
/// caption, the request names each numbered part's time range and the AI
/// answers one line per part, at no extra cost. Since 2026-12-11 the lines
/// have no fields of their own (owner: the page had too much on it), and
/// an AI caption for the whole set turns separate captions on, so each
/// part's own text starts with "EP 2" and its line, where the seller can
/// change or delete them (uploader_clip_part_numbers.dart). With one
/// caption for the set nothing is added: every part posts that caption.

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
  /// null outside a set, once a part may have been sent, when the AI is not shown the set's original clip, or
  /// with fewer than two or more than [_maxCaptionParts] numbered parts.
  _ComposerCaptionParts? _composerCaptionParts() {
    final c = _clipCaptionComposer;
    if (c == null ||
        c.sharedLocked ||
        _localFilePathController.text.trim() != c.source.videoPath) {
      return null;
    }
    // A longer clip's set shows the AI the start of every part, one after
    // the other, so each part is described by its place on that media.
    final windows = _captionSourceWindows();
    if (windows != null) {
      final parts = <RealClipCaptionPart>[];
      final draftIds = <String, String>{};
      for (final (index, item) in _composerNumberedItems(c).indexed) {
        final id = 'p${index + 1}';
        final start = windows.offsetOf(index);
        parts.add(RealClipCaptionPart(
            id: id,
            startSeconds: start,
            endSeconds: start + windows.windows[index].seconds));
        draftIds[id] = item.draftId;
      }
      return _ComposerCaptionParts(parts, draftIds);
    }
    // Otherwise the AI sees only the clip's first 10 minutes, so a part that
    // starts later keeps its number without a line, and a part that runs
    // past them is described only up to there.
    final items = [
      for (final item in _composerNumberedItems(c))
        if (aiCaptionPartRange(item.sourceStartSeconds, item.sourceEndSeconds)
            case final range?)
          (item: item, range: range),
    ];
    if (items.length < 2 || items.length > _maxCaptionParts) return null;
    final parts = <RealClipCaptionPart>[];
    final draftIds = <String, String>{};
    for (final (index, (:item, :range)) in items.indexed) {
      final id = 'p${index + 1}';
      parts.add(RealClipCaptionPart(
          id: id, startSeconds: range.start, endSeconds: range.end));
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

  /// Keeps the lines of an accepted AI caption. A part the AI wrote nothing
  /// for keeps its line. The lines before are kept for undoing the caption.
  /// With [openPartCaptions] (a caption for the whole set) that brought
  /// lines, separate captions turn on, every channel starting from the new
  /// caption, so each part shows its own text (owner decision 2026-12-11).
  void _applyComposerPartOpenings(Map<String, String> openings,
      {bool openPartCaptions = false}) {
    final c = _clipCaptionComposer;
    if (c == null || c.sharedLocked) return;
    c.openingsBeforeAi = Map.of(c.openingTexts);
    c.captionsBeforePartCaptions = null;
    for (final entry in openings.entries) {
      c.opening(entry.key).text = entry.value;
    }
    if (!openPartCaptions ||
        openings.isEmpty ||
        !c.hasPartLines ||
        _platformSettings.usePlatformCaptions) {
      return;
    }
    final previousTikTokCaption = _effectiveCaption(SocialPlatform.tiktok);
    c.captionsBeforePartCaptions = Map.of(_platformSettings.platformCaptions);
    // The earlier per-channel AI captions are replaced, so is their undo.
    _platformCaptionsBeforeAi = null;
    _platformCaptionUndoPlatforms = const {};
    _platformSettings = _platformSettings.copyWith(
      usePlatformCaptions: true,
      platformCaptions: {
        ..._platformSettings.platformCaptions,
        for (final platform in captionPlatforms)
          platform: _captionController.text,
      },
    );
    if (_effectiveCaption(SocialPlatform.tiktok) != previousTikTokCaption) {
      _clearTikTokFreshness();
    }
  }

  /// The undo shown with separate captions: the per-channel AI caption's,
  /// or that of a caption for the whole set that turned them on.
  VoidCallback? get _separateAiCaptionUndo {
    if (_platformCaptionsBeforeAi != null) return _undoPlatformAiCaption;
    return _clipCaptionComposer?.captionsBeforePartCaptions != null &&
            _sharedCaptionBeforeAi != null
        ? _undoSharedAiCaption
        : null;
  }

  /// Puts back the lines the last AI caption replaced, when the seller
  /// undoes that caption, and one caption for the set when that caption
  /// had turned separate captions on.
  void _undoComposerPartOpenings() {
    final c = _clipCaptionComposer;
    final before = c?.openingsBeforeAi;
    if (c == null || before == null || c.sharedLocked) return;
    c.openingsBeforeAi = null;
    for (final id in {...c.openings.keys, ...before.keys}) {
      final text = before[id] ?? '';
      if (c.opening(id).text != text) c.opening(id).text = text;
    }
    if (c.captionsBeforePartCaptions case final captions?) {
      c.captionsBeforePartCaptions = null;
      final previousTikTokCaption = _effectiveCaption(SocialPlatform.tiktok);
      _platformSettings = _platformSettings.copyWith(
          usePlatformCaptions: false, platformCaptions: captions);
      if (_effectiveCaption(SocialPlatform.tiktok) != previousTikTokCaption) {
        _clearTikTokFreshness();
      }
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

  /// Empties the lines of parts whose saved line was written for a time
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
}
