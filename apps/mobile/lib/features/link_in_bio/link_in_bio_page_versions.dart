part of 'link_in_bio_screen.dart';

/// What happens to the copy in the editor when the account's page arrives.
enum LinkInBioCopyChoice {
  /// The copy stays: it says the same, or nobody else changed the page.
  keep,

  /// The copy holds no edits of its own, so the newer page replaces it.
  usePage,

  /// Both changed, or an earlier app version did not keep what the copy was
  /// made from: only the seller knows which one is right.
  ask,
}

/// Compares the copy on this device with the page the server has now, both
/// as [linkInBioDraftContent]. [base] is the page the copy was made from.
@visibleForTesting
LinkInBioCopyChoice linkInBioCopyChoice({
  required LinkInBioDraftBase? base,
  required String copy,
  required String page,
  required DateTime pageUpdatedAt,
}) {
  if (copy == page) return LinkInBioCopyChoice.keep;
  if (base == null) return LinkInBioCopyChoice.ask;
  // Hiding the page or showing it again moves its time, not what it says.
  if (base.content == page ||
      (base.updatedAt?.isAtSameMomentAs(pageUpdatedAt) ?? false)) {
    return LinkInBioCopyChoice.keep;
  }
  return base.content == copy
      ? LinkInBioCopyChoice.usePage
      : LinkInBioCopyChoice.ask;
}

const _copyChoiceMessage =
    'หน้าร้านที่เผยแพร่ล่าสุดไม่ตรงกับฉบับในเครื่องนี้ อาจถูกแก้จากเครื่องอื่นหรือบนเว็บ เลือกฉบับที่จะใช้ต่อ ถ้าเลือกหน้าที่เผยแพร่ การแก้ไขในเครื่องนี้จะหายไป';
const _chooseCopyFirst = 'เลือกก่อนว่าจะใช้หน้าร้านฉบับไหน แล้วค่อยเผยแพร่';
const _pageChangedElsewhere =
    'หน้าร้านถูกเปลี่ยนจากเครื่องอื่นหรือบนเว็บ ตรวจดูแล้วกดเผยแพร่อีกครั้ง';

/// One store page, edited on several devices. Each device keeps its own copy,
/// and an old copy used to look like fresh edits: publishing it put the old
/// page back over a newer one from another device (full check 2026-12-23).
extension _LinkInBioPageVersions on _LinkInBioScreenState {
  // ignore: invalid_use_of_protected_member
  void _updatePageVersion(VoidCallback update) => setState(update);

  LinkInBioDraftBase _baseOf(LinkInBioProfileResult page) => LinkInBioDraftBase(
      updatedAt: page.updatedAt,
      content: linkInBioDraftContent(_profileDraft(page)));

  /// [page] as an editor copy. A hidden link is on no page, only in the copy
  /// of this device, so it stays, hidden.
  LinkInBioDraft _pageCopy(LinkInBioProfileResult page) {
    final copy = _profileDraft(page);
    return LinkInBioDraft(
        storeName: copy.storeName,
        slug: copy.slug,
        autoUpdateFromScheduledPosts: false,
        enabledLinkIds: copy.enabledLinkIds,
        customLinks: [
          ...copy.customLinks,
          for (final link in _customLinks)
            if (!_enabledLinkIds.contains(link.id) &&
                !copy.enabledLinkIds.contains(link.id))
              link,
        ],
        appearance: copy.appearance);
  }

  /// Takes the account's page as the server has it now, null without one, and
  /// decides about the copy in the editor. [editorFree] is false while the
  /// seller is changing something, which is never replaced unasked.
  void _takePage(LinkInBioProfileResult? page, {bool editorFree = true}) {
    var save = false;
    _updatePageVersion(() {
      _profile = page;
      _hasConfirmedProfile = true;
      _profileLoadFailed = false;
      _copyChoiceNeeded = false;
      if (page == null) {
        _draftBase = const LinkInBioDraftBase.noPage();
        return;
      }
      final base = _baseOf(page);
      final copy = linkInBioDraftContent(_draft);
      var choice = editorFree && !_hasLocalDraft && _editVersion == 0
          ? LinkInBioCopyChoice.usePage
          : linkInBioCopyChoice(
              base: _draftBase,
              copy: copy,
              page: base.content!,
              pageUpdatedAt: page.updatedAt);
      if (choice == LinkInBioCopyChoice.usePage && !editorFree) {
        choice = LinkInBioCopyChoice.ask;
      }
      switch (choice) {
        case LinkInBioCopyChoice.ask:
          _copyChoiceNeeded = true;
        case LinkInBioCopyChoice.keep:
          // Later edits elsewhere are told apart only from a saved base.
          save = _hasLocalDraft &&
              copy == base.content &&
              _draftBase?.content != base.content;
          _draftBase = base;
        case LinkInBioCopyChoice.usePage:
          save = _hasLocalDraft;
          _applyDraft(_pageCopy(page));
          _draftBase = base;
      }
    });
    if (save) unawaited(_persistDraft(_draft, _editVersion, quiet: true));
  }

  void _useAccountPage() {
    final page = _profile;
    if (!_canEdit || _isLoading || page == null) return;
    _closeDeleteUndo();
    _updatePageVersion(() {
      _applyDraft(_pageCopy(page));
      _draftBase = _baseOf(page);
      _copyChoiceNeeded = false;
      _markEdited();
    });
    _message('ใช้หน้าที่เผยแพร่ล่าสุดแล้ว');
  }

  void _keepDeviceCopy() {
    final page = _profile;
    if (!_canEdit || _isLoading || page == null) return;
    _updatePageVersion(() {
      _draftBase = _baseOf(page);
      _copyChoiceNeeded = false;
      _markEdited();
    });
  }

  /// Shown above the editor on the phone and the website until the seller
  /// chose; publishing waits for it.
  Widget _copyChoice() {
    final enabled = _canEdit && !_isLoading;
    final buttonStyle = OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        textStyle: AppTheme.uiFont(
            fontSize: AppTheme.fontButton, fontWeight: FontWeight.w600));
    return Semantics(
        liveRegion: true,
        child: Container(
            key: const ValueKey('link-in-bio-copy-choice'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: AppTheme.statusWaitingBackground,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                border: Border.all(
                    color: AppTheme.warning.withValues(alpha: 0.45))),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LinkInBioText(_copyChoiceMessage,
                  style:
                      AppTheme.bodyText.copyWith(color: AppTheme.textPrimary)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                BioUiPress(
                    enabled: enabled,
                    child: OutlinedButton(
                        key: const ValueKey('link-in-bio-use-page'),
                        onPressed: enabled ? _useAccountPage : null,
                        style: buttonStyle,
                        child: const LinkInBioText('ใช้หน้าที่เผยแพร่ล่าสุด'))),
                BioUiPress(
                    enabled: enabled,
                    child: OutlinedButton(
                        key: const ValueKey('link-in-bio-keep-copy'),
                        onPressed: enabled ? _keepDeviceCopy : null,
                        style: buttonStyle,
                        child: const LinkInBioText('ใช้ฉบับในเครื่องนี้'))),
              ]),
            ])));
  }
}
