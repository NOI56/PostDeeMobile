part of 'uploader_screen.dart';

/// The caption step's part-number switch for a split set, and the numbers
/// each part's caption card shows (owner decision 2026-12-10; see
/// `clip_group_part_numbers.dart`). The numbers are added when a part is
/// sent, so nothing here changes the saved captions.
extension _UploaderClipPartNumbers on _UploaderScreenState {
  /// [item]'s numbers as the composer will save them: the switch and the
  /// caption language on screen, not the last saved ones.
  ClipPartNumbering _composerPartNumbering(
          _ClipCaptionComposer c, ClipGroupItem item) =>
      ClipPartNumbering.forItem(c.group, item,
          enabled: c.partNumbers,
          captionLanguage: _captionLanguage,
          openings: c.openingTexts);

  /// The switch, under "use separate captions by channel", when some channel
  /// of the set gets two or more parts. Empty otherwise and outside a set.
  List<Widget> _composerPartNumberToggle(BuildContext context) {
    final c = _clipCaptionComposer;
    if (c == null) return const [];
    final numbered = [
      for (final item in c.group.items)
        if (!ClipPartNumbering.forItem(c.group, item, enabled: true).isEmpty)
          item,
    ];
    if (numbered.isEmpty) return const [];
    final first = numbered.first;
    final example = clipPartMarker(
        ClipPartNumbering.forItem(c.group, first, enabled: true)
            .parts
            .values
            .first,
        language: _partNumberExampleLanguage(context));
    return [
      PostDeeCard(
        padding: EdgeInsets.zero,
        child: SwitchListTile.adaptive(
          key: const ValueKey('clip-group-part-numbers-toggle'),
          title: PostDeeBalancedWrap(
              child: Text(keepWordsTogether(uploaderText(context,
                  'ใส่เลขตอนในแคปชั่น', 'Add part numbers to captions')))),
          subtitle: PostDeeBalancedWrap(
              child: Text(keepWordsTogether(c.partNumbers
                  ? uploaderText(
                          context,
                          'แต่ละตอนขึ้นต้นด้วย {example} คนดูรู้ลำดับ และไม่ดูเหมือนโพสต์ซ้ำ',
                          'Each part starts with {example}, so viewers know the order and the parts do not look like repeats.')
                      .replaceAll('{example}', example)
                  : uploaderText(context, 'ทุกตอนใช้แคปชั่นเหมือนกัน',
                      'Every part uses the same caption.')))),
          value: c.partNumbers,
          onChanged: c.sharedLocked || _captionControlsBusy
              ? null
              : (value) {
                  if (!identical(c, _clipCaptionComposer) || !c.owned) return;
                  _updateClipGroupState(() {
                    c.partNumbers = value;
                    _successMessage = null;
                  });
                },
        ),
      ),
      const SizedBox(height: AppTheme.spaceMd),
      ..._composerPartOpeningFields(context, c),
    ];
  }

  /// The language of the switch's example: the chosen caption language, or
  /// for Automatic the script of the caption on screen.
  String? _partNumberExampleLanguage(BuildContext context) {
    final chosen = readCaptionOutputLanguage(_captionLanguage);
    if (chosen != 'auto') return chosen;
    return captionScriptLanguage(_captionController.text);
  }
}
