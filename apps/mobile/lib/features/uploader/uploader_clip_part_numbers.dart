part of 'uploader_screen.dart';

/// The numbers each part's caption card shows on a split set's caption step
/// (owner decision 2026-12-10; see `clip_group_part_numbers.dart`). Every
/// part a channel shares with other parts is numbered: the switch that
/// turned this off went with the per-part line fields on 2026-12-11 (owner:
/// the page had too much on it). The numbers are added when a part is sent,
/// so nothing here changes the saved captions.
extension _UploaderClipPartNumbers on _UploaderScreenState {
  /// [item]'s numbers and opening line as the composer will save them: the
  /// caption language on screen and the lines in memory, not the saved ones.
  ClipPartNumbering _composerPartNumbering(
          _ClipCaptionComposer c, ClipGroupItem item) =>
      ClipPartNumbering.forItem(c.group, item,
          enabled: c.partNumbers,
          captionLanguage: _captionLanguage,
          openings: c.openingTexts);

  /// What puts [item]'s opening line on top of its text for a channel: with
  /// separate captions the line is the first line of each part's text
  /// ([ClipPartNumbering.withOpening]); with one caption for the set it is
  /// added when the part is sent, so the text stays as it is.
  ClipPartNumbering _composerOpenings(
          _ClipCaptionComposer c, ClipGroupItem item) =>
      _platformSettings.usePlatformCaptions
          ? _composerPartNumbering(c, item)
          : ClipPartNumbering.none;
}
