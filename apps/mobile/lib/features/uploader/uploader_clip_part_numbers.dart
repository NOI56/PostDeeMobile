part of 'uploader_screen.dart';

/// Each part's own text in a split set's separate captions (owner decision
/// 2026-12-11; see `clip_group_part_numbers.dart`). The app no longer adds
/// "(ตอน 1/3)" to what a part sends. Once AI has written lines for the
/// set's parts, each part's text for a channel starts with "EP 2" and its
/// line, shown in the part's own field where the seller can change or
/// delete them. Deleting EP from every part is remembered
/// (`caption_episode_memory_store.dart`).
extension _UploaderClipPartNumbers on _UploaderScreenState {
  /// [text] as [item]'s own text for [platform]. One caption for the set
  /// adds nothing; nor does a set without AI lines.
  String _composerPartText(_ClipCaptionComposer c, ClipGroupItem item,
      SocialPlatform platform, String text) {
    if (!_platformSettings.usePlatformCaptions || !c.hasPartLines) return text;
    return ClipPartNumbering.forItem(c.group, item,
            enabled: true, openings: c.openingTexts)
        .withOpening(platform, text, episode: c.episodes);
  }

  /// Whether this account's parts start with EP; on when nothing is saved
  /// or the memory cannot be read.
  Future<bool> _loadClipPartEpisodes(String owner) async {
    try {
      return await resolveCaptionEpisodeMemoryStore().load(owner);
    } catch (_) {
      return true;
    }
  }

  /// On reaching review, remembers whether the seller deleted EP from every
  /// numbered part of every channel, or typed it into every one.
  void _rememberClipPartEpisodes(_ClipCaptionComposer c, int step) {
    final owner = c.session.userId;
    if (step != UploaderStep.review ||
        owner == null ||
        c.sharedLocked ||
        !_platformSettings.usePlatformCaptions ||
        !c.hasPartLines) {
      return;
    }
    final learned = learnedClipPartEpisodes([
      for (final item in c.group.activeItems.where(c.editable))
        for (final platform in ClipPartNumbering.forItem(c.group, item,
                enabled: true)
            .parts
            .keys
            .where(_composerItemPlatforms(c, item).contains))
          _composerPlatformText(c, item, platform),
    ]);
    if (learned == null || learned == c.episodes) return;
    c.episodes = learned;
    unawaited(resolveCaptionEpisodeMemoryStore()
        .remember(owner, learned)
        .catchError((Object _) {}));
  }
}
