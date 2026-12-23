part of 'link_in_bio_screen.dart';

/// Content width from which the live preview sits beside the editor: a
/// 1280 px laptop window (968 px of content) and wider (competitor study
/// 2026-12-22: it used to drop under the editor below about 1,412 px). Below
/// it (a 1024 px window) the preview follows the editor card, so the editor
/// keeps a usable width and the preview stays live.
const _webTwoPaneMinWidth = 900.0;

/// Content width from which the preview column has the mockup's room
/// around the phone; narrower two-pane pages give it just the phone's
/// width, so the editor keeps about 620 px at 1280.
const _webPreviewPaneFullMinWidth = 1100.0;

/// Header width below which Copy link shows its icon only, so the title,
/// the status and the publish button keep their room.
const _webHeaderCompactWidth = 900.0;

/// The preview column of the approved web mockup.
const _webPreviewPaneWidth = 420.0;

/// The phone-shaped frame around the live preview: a 320 x 600 device with
/// an 8 px bezel and 32 px corners, as in the mockup.
const _webPhoneWidth = 320.0;
const _webPhoneHeight = 600.0;
const _webPhoneMinHeight = 360.0;
const _webPhoneBezel = 8.0;
const _webPhoneRadius = 32.0;

/// The wide website's Store link page. It is drawn from the same state as
/// the phone screen and calls the same handlers, so drafts, plan limits,
/// premium-theme rules, publishing and every message behave exactly as they
/// do on the phone; only the arrangement differs: a page header with the
/// publication state and the main actions, an editor card with tabs, and a
/// live preview of the public page in a phone frame.
extension _LinkInBioWebLayout on _LinkInBioScreenState {
  Widget _webLayout({required bool? publication, required String status}) {
    return LayoutBuilder(builder: (context, constraints) {
      final contentWidth =
          constraints.maxWidth - 2 * PostDeeWebMetrics.pageSidePadding;
      final twoPane = contentWidth >= _webTwoPaneMinWidth;
      final previewWidth = contentWidth >= _webPreviewPaneFullMinWidth
          ? _webPreviewPaneWidth
          : _webPhoneWidth;
      final editor = SingleChildScrollView(
          key: const ValueKey('link-in-bio-content'),
          controller: _scrollController,
          padding:
              const EdgeInsets.only(bottom: PostDeeWebMetrics.pageTopPadding),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._webMessages(),
                _webEditorCard(),
                if (!twoPane) ...[
                  const SizedBox(height: AppTheme.spaceXl),
                  _webPreviewPane(scrolls: false),
                ],
              ]));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _webHeader(publication: publication, status: status),
        Expanded(
            child: DecoratedBox(
                key: const ValueKey('link-in-bio-web-body'),
                decoration: AppTheme.screenBackground,
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                        PostDeeWebMetrics.pageSidePadding,
                        PostDeeWebMetrics.pageTopPadding,
                        PostDeeWebMetrics.pageSidePadding,
                        0),
                    child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(
                                maxWidth: PostDeeWebMetrics.pageMaxWidth),
                            child: twoPane
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                        Expanded(child: editor),
                                        const SizedBox(
                                            width: AppTheme.spaceXl),
                                        SizedBox(
                                            width: previewWidth,
                                            child: _webPreviewPane(
                                                scrolls: true)),
                                      ])
                                : editor))))),
      ]);
    });
  }

  // ---------------------------------------------------------------- header

  Widget _webHeader({required bool? publication, required String status}) {
    final confirmedUrl = !_publicationUncertain && _profile?.isPublished == true
        ? _profile?.publicUrl
        : null;
    final ready = _canEdit && !_isLoading;
    final actionStyle = ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(
            Size(0, PostDeeWebMetrics.headerActionSize)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppTheme.spaceMd + 2)),
        textStyle: WidgetStatePropertyAll(AppTheme.uiFont(
            fontSize: AppTheme.fontButton, fontWeight: FontWeight.w600)));
    final published = _profile?.isPublished ?? false;
    final copyLabel = localizeLinkInBioMessage(context, 'คัดลอกลิงก์');
    return DecoratedBox(
        key: const ValueKey('link-in-bio-web-header'),
        decoration: BoxDecoration(
            color: AppTheme.glass,
            border: Border(bottom: BorderSide(color: AppTheme.border))),
        child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: PostDeeWebMetrics.pageSidePadding),
            child: SizedBox(
                height: PostDeeWebMetrics.headerHeight,
                child: LayoutBuilder(builder: (context, constraints) {
                  final compact = constraints.maxWidth < _webHeaderCompactWidth;
                  return Row(children: [
                    Expanded(
                        child: Row(children: [
                      Flexible(
                          flex: 2,
                          child: Semantics(
                              header: true,
                              child: Text(
                                  localizeLinkInBioMessage(context, 'ลิงก์ร้าน'),
                                  key: const ValueKey('link-in-bio-title'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.uiFont(
                                      fontSize: PostDeeWebMetrics.pageTitleSize,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary)))),
                      const SizedBox(width: AppTheme.spaceMd),
                      Flexible(
                          child: _WebPublicationPill(
                              published: publication,
                              uncertain: _publicationUncertain,
                              label:
                                  localizeLinkInBioMessage(context, status))),
                      if (confirmedUrl != null) ...[
                        const SizedBox(width: AppTheme.spaceSm),
                        // The public address as a link: it opens the live
                        // page in a new browser tab, like the phone's "open
                        // website".
                        Flexible(
                            flex: 2,
                            child: TextButton.icon(
                                key: const ValueKey('link-in-bio-open'),
                                onPressed: _canEdit ? _openPublicUrl : null,
                                iconAlignment: IconAlignment.end,
                                style: TextButton.styleFrom(
                                    foregroundColor: AppTheme.textSecondary,
                                    minimumSize: const Size(
                                        0, PostDeeWebMetrics.headerActionSize),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: AppTheme.spaceXs)),
                                icon: const Icon(Icons.open_in_new, size: 16),
                                label: Text(
                                    confirmedUrl.toString().replaceFirst(
                                        RegExp(r'^https?://'), ''),
                                    key: const ValueKey(
                                        'link-in-bio-public-url'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    semanticsLabel: localizeLinkInBioMessage(
                                        context, 'เปิดหน้าเว็บ')))),
                      ],
                    ])),
                    const SizedBox(width: AppTheme.spaceXs),
                    _more(),
                    if (confirmedUrl != null) ...[
                      const SizedBox(width: AppTheme.spaceSm),
                      if (compact)
                        BioUiPress(
                            enabled: _canEdit,
                            child: IconButton.outlined(
                                key: const ValueKey('link-in-bio-copy'),
                                tooltip: _linkCopied
                                    ? localizeLinkInBioMessage(
                                        context, 'คัดลอกแล้ว')
                                    : copyLabel,
                                onPressed: _canEdit ? _copyPublicUrl : null,
                                style: IconButton.styleFrom(
                                    fixedSize: const Size.square(
                                        PostDeeWebMetrics.headerActionSize),
                                    minimumSize: const Size.square(
                                        PostDeeWebMetrics.headerActionSize),
                                    side: BorderSide(color: AppTheme.border)),
                                icon: PostDeeCopyIcon(
                                    copied: _linkCopied, size: 18)))
                      else
                        BioUiPress(
                            enabled: _canEdit,
                            child: OutlinedButton.icon(
                                key: const ValueKey('link-in-bio-copy'),
                                onPressed: _canEdit ? _copyPublicUrl : null,
                                style: actionStyle,
                                icon: PostDeeCopyIcon(copied: _linkCopied),
                                label: PostDeeCopyLabel(
                                    copied: _linkCopied,
                                    label: const LinkInBioText('คัดลอกลิงก์'),
                                    copiedLabel:
                                        const LinkInBioText('คัดลอกแล้ว')))),
                    ],
                    const SizedBox(width: AppTheme.spaceSm),
                    // The page's one filled action. It publishes straight
                    // away: the live preview beside the editor is the review
                    // the phone shows on its own step.
                    BioUiPress(
                        enabled: ready && !_publicationUncertain,
                        child: FilledButton(
                            key: const ValueKey('link-in-bio-publish'),
                            onPressed: ready && !_publicationUncertain
                                ? _publish
                                : null,
                            style: actionStyle,
                            child: PostDeeBalancedWrap(child: Text(_isBusy
                                ? localizeLinkInBioMessage(
                                    context, 'กำลังดำเนินการ...')
                                : published
                                    ? linkInBioText(context, 'เผยแพร่การแก้ไข',
                                        'Publish changes')
                                    : localizeLinkInBioMessage(
                                        context, 'เผยแพร่'))))),
                    // Last, as on every website page header.
                    if (PostDeeWebNotificationsButton.isAvailable(context)) ...[
                      const SizedBox(width: AppTheme.spaceSm),
                      const PostDeeWebNotificationsButton(),
                    ],
                  ]);
                }))));
  }

  // -------------------------------------------------------------- messages

  /// The phone's status lines, in the same order and on the same
  /// conditions, above the editor card.
  List<Widget> _webMessages() {
    final lines = <Widget>[
      // The store info tab shows its own draft line under the form.
      if (_step != 0)
        LinkInBioText(_draftStatusText,
            key: const ValueKey('link-in-bio-draft-status'),
            style: AppTheme.labelText),
      if (_noticeMessage != null)
        Semantics(
            liveRegion: true,
            child: Row(children: [
              if (_noticeSuccess) ...[
                PostDeeSuccessMark(
                    key: const ValueKey('link-in-bio-publish-success-mark'),
                    size: 24,
                    animate: bioUiMotionAllowed(context)),
                const SizedBox(width: AppTheme.spaceSm),
              ],
              Flexible(
                  child: LinkInBioText(
                      localizeLinkInBioNotice(context, _noticeMessage!),
                      key: const ValueKey('link-in-bio-web-notice'),
                      style: AppTheme.labelText
                          .copyWith(color: AppTheme.accentCyanInk))),
            ])),
      if (_copyChoiceNeeded) _copyChoice(),
      if (_errorMessage != null &&
          !(_profileLoadFailed &&
              _errorMessage == _LinkInBioScreenState._profileLoadFailure))
        LinkInBioText(localizeLinkInBioNotice(context, _errorMessage!),
            key: const ValueKey('link-in-bio-web-error'),
            style: AppTheme.bodyText.copyWith(color: AppTheme.danger)),
      if (_showsStatusRetry)
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
                key: const ValueKey('link-in-bio-retry'),
                onPressed: !_isLoading && !_isBusy ? _loadProfile : null,
                icon: const Icon(Icons.refresh),
                label: const LinkInBioText('ตรวจสถานะอีกครั้ง'))),
      if (_hasUnpublishedChanges)
        LinkInBioText('มีการแก้ไขที่ยังไม่เผยแพร่ ลูกค้ายังเห็นหน้าเดิม',
            style: AppTheme.labelText),
      if (_profile?.isPublished == true &&
          _slugController.text.trim() != _profile!.slug)
        LinkInBioText(
            'เมื่อเผยแพร่ชื่อ URL ใหม่ ลิงก์เดิมจะเปิดไม่ได้ ต้องส่งลิงก์ใหม่ให้ลูกค้า',
            style: AppTheme.labelText),
    ];
    return [
      for (final line in lines) ...[
        line,
        const SizedBox(height: AppTheme.spaceSm),
      ],
      if (lines.isNotEmpty) const SizedBox(height: AppTheme.spaceXs),
    ];
  }

  // ---------------------------------------------------------------- editor

  int get _webTabIndex => switch (_step) { 0 => 0, 2 => 2, _ => 1 };

  String get _webLinksTabLabel {
    final subscription = _subscription;
    final count = subscription == null
        ? '${_customLinks.length}'
        : '${_customLinks.length}/${subscription.maxProfileLinks}';
    return linkInBioText(context, 'ลิงก์ ($count)', 'Links ($count)');
  }

  Widget _webEditorCard() => Container(
      key: const ValueKey('link-in-bio-web-editor'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          color: AppTheme.glass,
          border: Border.all(color: AppTheme.border),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DecoratedBox(
            decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppTheme.border))),
            child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
                child: Semantics(
                    container: true,
                    label: linkInBioText(
                        context, 'แก้ไขลิงก์ร้าน', 'Edit your store link'),
                    // Long translations scroll sideways instead of
                    // overflowing the card.
                    child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: PostDeeWebPageTabs(
                        labels: [
                          localizeLinkInBioMessage(context, 'ข้อมูลร้าน'),
                          _webLinksTabLabel,
                          linkInBioText(context, 'ธีมและการตกแต่ง',
                              'Theme and decoration'),
                        ],
                        tabKeys: const [
                          ValueKey('link-in-bio-web-tab-info'),
                          ValueKey('link-in-bio-web-tab-links'),
                          ValueKey('link-in-bio-web-tab-theme'),
                        ],
                        selectedIndex: _webTabIndex,
                        onSelected: (index) =>
                            _setStep(const [0, 1, 2][index])))))),
        switch (_webTabIndex) {
          0 => Padding(
              padding: const EdgeInsets.all(AppTheme.spaceLg),
              child: _info(panels: false)),
          2 => Padding(
              padding: const EdgeInsets.all(AppTheme.spaceLg),
              child: _themeStep(showPreview: false)),
          _ => _webLinksTab(),
        },
      ]));

  Widget _webLinksTab() {
    final subscription = _subscription;
    final addEnabled = _canEdit && !_addingLink;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg, AppTheme.spaceMd,
              AppTheme.spaceLg, AppTheme.spaceMd),
          child: Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  PostDeeBalancedWrap(child: Text(
                      linkInBioText(
                          context,
                          'ลากเพื่อเรียงลำดับ ลิงก์ที่ปิดจะไม่แสดงหน้าร้าน',
                          "Drag to reorder. Links that are off don't show on your store page."),
                      style: AppTheme.labelText)),
                  if (_subscriptionLoading)
                    const LinkInBioText('กำลังตรวจจำนวนลิงก์ที่เพิ่มได้...',
                        style: TextStyle(fontSize: AppTheme.fontCaption))
                  else if (_subscriptionFailed) ...[
                    LinkInBioText(_LinkInBioScreenState._subscriptionUnavailable,
                        style: AppTheme.labelText
                            .copyWith(color: AppTheme.danger)),
                    if (!_showsStatusRetry)
                      TextButton.icon(
                          key: const ValueKey(
                              'link-in-bio-retry-subscription'),
                          onPressed: _canEdit && !_subscriptionLoading
                              ? _refreshSubscription
                              : null,
                          icon: const Icon(Icons.refresh),
                          label: const LinkInBioText('ตรวจอีกครั้ง')),
                  ] else if (subscription != null) ...[
                    PostDeeBalancedWrap(child: Text(
                        linkInBioText(
                            context,
                            'แสดงอยู่ ${_activeLinks.length}/${subscription.maxProfileLinks} ลิงก์ • ลิงก์ที่ซ่อนไว้ก็นับรวมในจำนวนที่เพิ่มได้',
                            "${_activeLinks.length}/${subscription.maxProfileLinks} links shown • Hidden links also count toward your plan's limit."),
                        key: const ValueKey('link-in-bio-link-count'),
                        style: AppTheme.captionText)),
                    if (_customLinks.length > subscription.maxProfileLinks)
                      PostDeeBalancedWrap(child: Text(
                          linkInBioText(
                              context,
                              'ลิงก์ทั้งหมดยังอยู่ แพ็กเกจนี้แสดงได้สูงสุด ${subscription.maxProfileLinks} ลิงก์ กรุณาซ่อนลิงก์ที่เกินก่อนเผยแพร่อีกครั้ง หน้าเว็บที่เผยแพร่ไว้ยังเหมือนเดิม',
                              'All your links are kept. Your plan shows up to ${subscription.maxProfileLinks} links: hide the extra ones before you publish again. Your live website stays as it is.'),
                          style: AppTheme.labelText
                              .copyWith(color: AppTheme.warning))),
                  ],
                ])),
            const SizedBox(width: AppTheme.spaceMd),
            // Outlined (competitor study 2026-12-22): "เผยแพร่" in the header
            // is the page's one filled button.
            BioUiPress(
                enabled: addEnabled,
                child: OutlinedButton.icon(
                    key: const ValueKey('link-in-bio-add'),
                    onPressed: addEnabled ? _showAddLinkSheet : null,
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(
                            0, PostDeeWebMetrics.headerActionSize)),
                    icon: const Icon(Icons.add, size: 18),
                    label: const LinkInBioText('เพิ่มลิงก์'))),
          ])),
      if (_customLinks.isEmpty)
        Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceLg, AppTheme.spaceLg, AppTheme.spaceLg,
                AppTheme.spaceXl + AppTheme.spaceSm),
            child: Column(children: [
              Icon(Icons.link, size: 40, color: AppTheme.textMuted),
              const SizedBox(height: AppTheme.spaceMd),
              LinkInBioText('เพิ่มลิงก์แรกของร้าน',
                  style: AppTheme.bodyStrong),
              const SizedBox(height: AppTheme.spaceXs),
              LinkInBioText('เช่น ร้านค้า สินค้า หรือช่องทางติดต่อ',
                  textAlign: TextAlign.center, style: AppTheme.labelText),
              // How sellers usually start (competitor study 2026-12-22);
              // shown only while the store has no links.
              const SizedBox(height: AppTheme.spaceMd),
              PostDeeBalancedWrap(
                  child: Text(
                      keepWordsTogether(linkInBioText(
                          context,
                          'เริ่มที่ 3–5 ลิงก์ ลิงก์ที่อยากให้กดที่สุดไว้บนสุด',
                          'Start with 3–5 links. Put the one you most want tapped at the top.')),
                      key: const ValueKey('link-in-bio-web-links-tip'),
                      textAlign: TextAlign.center,
                      style: AppTheme.labelText)),
            ]))
      else
        ReorderableList(
            key: const ValueKey('link-in-bio-web-links'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _customLinks.length,
            onReorderItem: _moveLink,
            proxyDecorator: (child, index, animation) => BioUiOriginScope(
                // The drag overlay is outside the page's scope; follow its
                // origin so hiding the page also ends the lift feedback.
                originTicker: TickerMode.getValuesNotifier(context),
                child: Material(
                    key: const ValueKey('link-in-bio-drag-proxy'),
                    color: AppTheme.glass,
                    animationDuration: Duration.zero,
                    shape: Border.all(color: AppTheme.border),
                    child: child)),
            itemBuilder: (context, index) {
              final link = _customLinks[index];
              return _WebBioLinkRow(
                  key: ValueKey('link-in-bio-card-${link.id}'),
                  id: link.id,
                  title: link.title,
                  subtitle: link.category.isEmpty
                      ? link.url
                      : '${link.category} • ${link.url}',
                  icon: BioPlatformLogo(
                      icon: bioIconId(link),
                      size: 36,
                      fallbackColor: AppTheme.accentCyanInk),
                  enabled: _enabledLinkIds.contains(link.id),
                  featured: _appearance.featuredLinkId == link.id,
                  canEdit: _canEdit,
                  onEdit: () => _showEditLinkSheet(link),
                  onChanged: _setLinkEnabled,
                  menu: _linkMenu(index, link),
                  dragHandle: ReorderableDragStartListener(
                      key: ValueKey('link-in-bio-drag-${link.id}'),
                      index: index,
                      enabled: _canEdit,
                      child: MouseRegion(
                          cursor: _canEdit
                              ? SystemMouseCursors.grab
                              : MouseCursor.defer,
                          child: Semantics(
                              label: linkInBioText(
                                  context,
                                  'จัดลำดับ ${link.title}',
                                  'Reorder ${link.title}'),
                              hint: localizeLinkInBioMessage(context,
                                  'ลากเพื่อย้าย หรือใช้เมนูเลื่อนขึ้นและเลื่อนลง'),
                              child: SizedBox.square(
                                  dimension:
                                      PostDeeWebMetrics.headerActionSize,
                                  child: Icon(Icons.drag_indicator,
                                      color: AppTheme.textMuted,
                                      size: 20))))));
            }),
    ]);
  }

  // --------------------------------------------------------------- preview

  /// The live public page in a phone frame. It is the phone's own preview
  /// widget fed from the draft on screen, so it changes as the seller types,
  /// picks a theme or switches a link on or off.
  ///
  /// [scrolls] is true beside the editor, where the pane has the page's
  /// height; below the editor the page scrolls it.
  Widget _webPreviewPane({required bool scrolls}) =>
      LayoutBuilder(builder: (context, constraints) {
        final label = linkInBioText(context, 'ตัวอย่างหน้าร้านบนมือถือ',
            'Store page preview on a phone');
        final available = scrolls && constraints.hasBoundedHeight
            ? constraints.maxHeight - 48
            : _webPhoneHeight;
        final height =
            available.clamp(_webPhoneMinHeight, _webPhoneHeight).toDouble();
        final innerHeight = height - 2 * _webPhoneBezel;
        final pane = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: PostDeeBalancedWrap(child: Text(label, style: AppTheme.labelText))),
              const SizedBox(height: AppTheme.spaceSm + 2),
              Center(
                  child: ValueListenableBuilder<bool>(
                      valueListenable: _themeMembership,
                      builder: (context, value, child) => Semantics(
                          container: true,
                          label: label,
                          child: _webPhoneFrame(innerHeight)))),
            ]);
        if (!scrolls) return pane;
        return SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.only(bottom: AppTheme.spaceXl),
            child: pane);
      });

  Widget _webPhoneFrame(double innerHeight) {
    const innerWidth = _webPhoneWidth - 2 * _webPhoneBezel;
    // The preview sizes parts of itself from the screen, so it is told the
    // frame is the screen.
    final screen = MediaQuery.of(context)
        .copyWith(size: Size(innerWidth, innerHeight));
    return DecoratedBox(
        key: const ValueKey('link-in-bio-web-preview'),
        // A device outline in the ink colour of either theme.
        decoration: BoxDecoration(
            color: AppTheme.textPrimary,
            borderRadius: BorderRadius.circular(_webPhoneRadius)),
        child: Padding(
            padding: const EdgeInsets.all(_webPhoneBezel),
            child: ClipRRect(
                borderRadius:
                    BorderRadius.circular(_webPhoneRadius - _webPhoneBezel),
                child: SizedBox(
                    width: innerWidth,
                    height: innerHeight,
                    child: ColoredBox(
                        color:
                            bioColor(_effectiveAppearance.background.color),
                        child: MediaQuery(
                            data: screen,
                            child: SingleChildScrollView(
                                key: const ValueKey(
                                    'link-in-bio-web-preview-scroll'),
                                primary: false,
                                child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                        minHeight: innerHeight),
                                    child: _draftPreview(
                                        cornerRadius: 0)))))))));
  }
}

/// Whether the store page is live, in the header beside the title.
class _WebPublicationPill extends StatelessWidget {
  const _WebPublicationPill(
      {required this.published, required this.uncertain, required this.label});

  final bool? published;
  final bool uncertain;
  final String label;

  @override
  Widget build(BuildContext context) {
    final (background, ink) = uncertain
        ? (AppTheme.statusWaitingBackground, AppTheme.statusWaitingInk)
        : published == true
            ? (AppTheme.statusDoneBackground, AppTheme.statusDoneInk)
            : (AppTheme.statusNeutralBackground, AppTheme.statusNeutralInk);
    return DecoratedBox(
        key: const ValueKey('link-in-bio-web-status'),
        decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppTheme.pillRadius)),
        child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceSm + 2, vertical: AppTheme.spaceXs),
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.uiFont(
                    fontSize: AppTheme.fontCaption,
                    fontWeight: FontWeight.w600,
                    color: ink))));
  }
}

/// One link in the editor card: drag handle, logo, title and address, then
/// Edit, the visibility switch and the phone's link menu (featured, move up
/// and down for keyboard users, delete).
class _WebBioLinkRow extends StatelessWidget {
  const _WebBioLinkRow({
    super.key,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.enabled,
    required this.featured,
    required this.canEdit,
    required this.onEdit,
    required this.onChanged,
    required this.menu,
    required this.dragHandle,
  });

  final String id;
  final String title;
  final String subtitle;
  final Widget icon;
  final bool enabled;
  final bool featured;
  final bool canEdit;
  final VoidCallback onEdit;
  final void Function(String id, bool value) onChanged;
  final Widget menu;
  final Widget dragHandle;

  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AppTheme.borderSoft))),
      child: Padding(
          padding: const EdgeInsets.fromLTRB(AppTheme.spaceSm, AppTheme.spaceSm,
              AppTheme.spaceSm, AppTheme.spaceSm),
          child: Row(children: [
            dragHandle,
            const SizedBox(width: AppTheme.spaceXs),
            icon,
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Row(children: [
                    Flexible(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.bodyStrong.copyWith(
                                fontSize: AppTheme.fontButton))),
                    if (featured) ...[
                      const SizedBox(width: AppTheme.spaceXs),
                      Icon(Icons.star,
                          size: 16, color: AppTheme.accentCyanInk),
                    ],
                  ]),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.captionText
                          .copyWith(color: AppTheme.textSecondary)),
                  if (!enabled)
                    LinkInBioText('ซ่อนอยู่',
                        maxLines: 1, style: AppTheme.captionText),
                ])),
            const SizedBox(width: AppTheme.spaceSm),
            Tooltip(
                message: localizeLinkInBioMessage(context, 'แก้ไขลิงก์'),
                child: BioUiPress(
                    enabled: canEdit,
                    child: OutlinedButton(
                        key: ValueKey('link-in-bio-edit-$id'),
                        onPressed: canEdit ? onEdit : null,
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(
                                0, PostDeeWebMetrics.headerActionSize),
                            padding: const EdgeInsets.symmetric(
                                horizontal: AppTheme.spaceMd),
                            textStyle: AppTheme.uiFont(
                                fontSize: AppTheme.fontLabel,
                                fontWeight: FontWeight.w600)),
                        child: const LinkInBioText('แก้ไข')))),
            const SizedBox(width: AppTheme.spaceSm),
            Semantics(
                label: linkInBioText(
                    context, 'แสดงลิงก์ $title', 'Show link $title'),
                child: Switch.adaptive(
                    key: ValueKey('link-in-bio-toggle-$id'),
                    value: enabled,
                    onChanged:
                        canEdit ? (value) => onChanged(id, value) : null)),
            menu,
          ])));
}
