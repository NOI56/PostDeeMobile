part of 'profile_screen.dart';

/// Widest the website's Account page grows (the approved mockup).
const _webAccountMaxWidth = 1200.0;

/// Width of the section list beside the cards.
const _webAccountSubNavWidth = 220.0;

/// Content width from which the section list sits beside the cards; a
/// narrower window (1024 px) puts it above them as one row.
const _webAccountSideNavMinWidth = 860.0;

/// Width of a settings row's label column.
const _webAccountRowLabelWidth = 200.0;

/// Card width below which a settings row puts its label above its value.
const _webAccountRowStackWidth = 520.0;

/// Card width from which the plan, post credits and AI credits sit side by
/// side.
const _webAccountPlanColumnsMinWidth = 620.0;

/// Gap between the section list and the cards.
const _webAccountNavGap = AppTheme.spaceXl + AppTheme.spaceSm;

const _webAccountCardPadding = EdgeInsets.symmetric(
    horizontal: AppTheme.spaceLg + AppTheme.spaceXs, vertical: AppTheme.spaceMd);

enum _WebAccountSection { profile, plan, display, help, privacy, danger }

/// The website's Account page: the phone Account screen's state and flows
/// ([_ProfileScreenState]) as a settings page with a section list on the
/// left and one card per section.
///
/// Every action is the phone's own method: edit profile, email
/// verification, the plans screen, language and theme, help, support chat,
/// security, legal documents, AI caption consent, sign out and the delete
/// account confirmation. Pushed screens open inside the website's content
/// area.
class _ProfileWebLayout extends StatefulWidget {
  const _ProfileWebLayout({required this.screen});

  final _ProfileScreenState screen;

  @override
  State<_ProfileWebLayout> createState() => _ProfileWebLayoutState();
}

class _ProfileWebLayoutState extends State<_ProfileWebLayout> {
  final _scroll = ScrollController();
  final _sectionKeys = {
    for (final section in _WebAccountSection.values) section: GlobalKey(),
  };
  var _current = _WebAccountSection.profile;

  // While a section-list tap scrolls, the scroll position does not choose
  // the highlighted section; the tapped one stays.
  var _jumping = false;

  _ProfileScreenState get _s => widget.screen;

  String _text(String thai, String english) =>
      _profileText(context, thai, english);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_followScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Highlights the last section whose top has reached the top of the view.
  void _followScroll() {
    if (_jumping || !_scroll.hasClients) return;
    final view = _scroll.position.context.storageContext.findRenderObject();
    if (view is! RenderBox || !view.hasSize) return;
    final top = view.localToGlobal(Offset.zero).dy;
    var current = _WebAccountSection.profile;
    final atEnd =
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 1;
    for (final section in _WebAccountSection.values) {
      final box =
          _sectionKeys[section]!.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) continue;
      if (box.localToGlobal(Offset.zero).dy <= top + AppTheme.spaceXl) {
        current = section;
      }
    }
    // The last cards can never reach the top; at the end the last one is
    // the one being read.
    if (atEnd && _scroll.position.maxScrollExtent > 0) {
      current = _WebAccountSection.values.last;
    }
    if (current != _current) setState(() => _current = current);
  }

  Future<void> _jumpTo(_WebAccountSection section) async {
    setState(() => _current = section);
    final target = _sectionKeys[section]!.currentContext;
    if (target == null) return;
    _jumping = true;
    try {
      await Scrollable.ensureVisible(
        target,
        duration: postDeeMotionAllowed(context)
            ? PostDeeMotion.stateChange
            : Duration.zero,
        curve: PostDeeMotion.enter,
      );
    } finally {
      _jumping = false;
    }
  }

  String _sectionLabel(_WebAccountSection section) => switch (section) {
        _WebAccountSection.profile => _text('โปรไฟล์', 'Profile'),
        _WebAccountSection.plan =>
          _text('แพ็กเกจและเครดิต', 'Plan and credits'),
        _WebAccountSection.display =>
          _text('ภาษาและการแสดงผล', 'Language and display'),
        _WebAccountSection.help => _text('ความช่วยเหลือ', 'Help'),
        _WebAccountSection.privacy =>
          _text('ความเป็นส่วนตัวและข้อกำหนด', 'Privacy and terms'),
        _WebAccountSection.danger => _text('ลบบัญชี', 'Delete account'),
      };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeWebPageHeader(
          title: keepWordsTogether(
              _text('บัญชีและการตั้งค่า', 'Account and settings')),
        ),
        Expanded(
          child: PostDeeWebPageBody(
            maxWidth: _webAccountMaxWidth,
            scrollable: false,
            child: LayoutBuilder(builder: (context, constraints) {
              final side =
                  constraints.maxWidth >= _webAccountSideNavMinWidth;
              final cards = SingleChildScrollView(
                key: const ValueKey('web-account-scroll'),
                controller: _scroll,
                padding:
                    const EdgeInsets.only(bottom: AppTheme.spaceXl),
                child: _cards(context),
              );
              if (side) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: _webAccountSubNavWidth,
                      child: _subNav(vertical: true),
                    ),
                    const SizedBox(width: _webAccountNavGap),
                    Expanded(child: cards),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _subNav(vertical: false),
                  const SizedBox(height: AppTheme.spaceLg),
                  Expanded(child: cards),
                ],
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _subNav({required bool vertical}) {
    final items = [
      for (final section in _WebAccountSection.values)
        _WebAccountNavItem(
          key: ValueKey('web-account-nav-${section.name}'),
          label: _sectionLabel(section),
          selected: section == _current,
          danger: section == _WebAccountSection.danger,
          onTap: () => unawaited(_jumpTo(section)),
        ),
    ];
    return Semantics(
      container: true,
      label: _text('หมวดการตั้งค่า', 'Settings sections'),
      child: vertical
          ? Column(
              key: const ValueKey('web-account-nav'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, item) in items.indexed) ...[
                  if (index > 0) const SizedBox(height: 2),
                  item,
                ],
              ],
            )
          : Wrap(
              key: const ValueKey('web-account-nav'),
              spacing: AppTheme.spaceXs,
              runSpacing: AppTheme.spaceXs,
              children: items,
            ),
    );
  }

  Widget _cards(BuildContext context) {
    final cards = [
      _profileCard(),
      _planCard(),
      _displayCard(),
      _helpCard(),
      _privacyCard(),
      _dangerCard(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, card) in cards.indexed) ...[
          if (index > 0) const SizedBox(height: AppTheme.spaceXl),
          KeyedSubtree(
            key: _sectionKeys[_WebAccountSection.values[index]],
            child: card,
          ),
        ],
        if (_s._appVersionText case final versionText?) ...[
          const SizedBox(height: AppTheme.spaceLg),
          AppVersionLine(text: versionText),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------- profile

  Widget _profileCard() {
    final s = _s;
    final session = PostDeeAuthSessionStore.instance.session;
    final savedDisplayName = s._profileDraft?.displayName.trim();
    final accountName = savedDisplayName != null && savedDisplayName.isNotEmpty
        ? savedDisplayName
        : session.isSignedIn
            ? session.displayLabel
            : _text('ยังไม่ได้เข้าสู่ระบบ', 'Not signed in');
    final storeName = s._profileDraft?.storeName.trim() ?? '';
    final email = session.email?.trim();
    final hasEmail = email != null && email.isNotEmpty;
    final initial = accountName.trim().isEmpty
        ? 'P'
        : accountName.trim().characters.first.toUpperCase();
    final subscription = s._subscription;
    final phoneVerified = subscription?.phoneVerified ?? false;
    final canVerifyEmail = !session.emailVerified &&
        hasEmail &&
        s.widget.onSendEmailVerification != null;

    final Widget phoneValue;
    if (s._isSubscriptionLoading && subscription == null) {
      phoneValue = const Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else if (subscription == null) {
      phoneValue = Text(_text('โหลดไม่สำเร็จ', 'Could not load'),
          style: AppTheme.labelText);
    } else {
      phoneValue = Align(
        alignment: AlignmentDirectional.centerStart,
        child: _WebAccountPill(
          key: const ValueKey('web-account-phone-status'),
          label: phoneVerified
              ? _text('ยืนยันแล้ว', 'Verified')
              : _text('ยังไม่ยืนยัน', 'Not verified'),
          verified: phoneVerified,
        ),
      );
    }

    return _WebAccountCard(
      key: const ValueKey('web-account-section-profile'),
      title: _sectionLabel(_WebAccountSection.profile),
      action: AccountUiPress(
        child: OutlinedButton(
          key: const ValueKey('profile-edit-button'),
          onPressed: s._openEditProfile,
          style: _webButtonStyle,
          child: PostDeeBalancedWrap(child: Text(_text('แก้ไขโปรไฟล์', 'Edit profile'))),
        ),
      ),
      rows: [
        _WebAccountRow(
          label: _text('ชื่อที่แสดง', 'Display name'),
          value: Row(
            children: [
              ProfileAvatar(
                size: PostDeeWebMetrics.avatarSize,
                fallback: Container(
                  width: PostDeeWebMetrics.avatarSize,
                  height: PostDeeWebMetrics.avatarSize,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: AppTheme.mint, shape: BoxShape.circle),
                  child: PostDeeBalancedWrap(child: Text(
                    initial,
                    style: AppTheme.uiFont(
                      fontSize: AppTheme.fontBody,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accentCyanInk,
                    ),
                  )),
                ),
              ),
              const SizedBox(width: AppTheme.spaceMd),
              Flexible(
                child: PostDeeBalancedWrap(child: Text(accountName,
                    key: const ValueKey('web-account-name'),
                    style: AppTheme.bodyText)),
              ),
            ],
          ),
        ),
        if (storeName.isNotEmpty)
          _WebAccountRow(
            label: _text('ชื่อร้าน', 'Store name'),
            value: Text(storeName, style: AppTheme.bodyText),
          ),
        _WebAccountRow(
          label: _text('อีเมล', 'Email'),
          value: Wrap(
            spacing: AppTheme.spaceSm,
            runSpacing: AppTheme.spaceXs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PostDeeBalancedWrap(child: Text(hasEmail ? email : _text('ไม่มีอีเมล', 'No email'),
                  key: const ValueKey('web-account-email'),
                  style: AppTheme.bodyText)),
              if (hasEmail)
                _WebAccountPill(
                  key: const ValueKey('web-account-email-status'),
                  label: session.emailVerified
                      ? _text('ยืนยันแล้ว', 'Verified')
                      : _text('ยังไม่ยืนยัน', 'Not verified'),
                  verified: session.emailVerified,
                ),
            ],
          ),
          action: canVerifyEmail
              ? Wrap(
                  spacing: AppTheme.spaceXs,
                  children: [
                    TextButton(
                      key: const ValueKey('profile-send-email-verification'),
                      onPressed: s._isEmailActionBusy
                          ? null
                          : () => s._emailAction(refresh: false),
                      child: PostDeeBalancedWrap(child: Text(
                          _text('ส่งอีเมลยืนยัน', 'Send verification email'))),
                    ),
                    TextButton(
                      key: const ValueKey('profile-refresh-email-verification'),
                      onPressed: s._isEmailActionBusy
                          ? null
                          : () => s._emailAction(refresh: true),
                      child: PostDeeBalancedWrap(child: Text(
                          _text('ฉันเปิดลิงก์แล้ว', "I've opened the link"))),
                    ),
                  ],
                )
              : null,
        ),
        _WebAccountRow(
          label: _text('เบอร์โทร', 'Phone number'),
          value: phoneValue,
          // The website has no SMS step; the phone app verifies.
          action: subscription != null && !phoneVerified
              ? PostDeeBalancedWrap(child: Text(
                  keepWordsTogether(_text('ยืนยันเบอร์โทรได้ในแอปมือถือ',
                      'Verify your phone number in the mobile app')),
                  key: const ValueKey('web-account-phone-in-app'),
                  style: AppTheme.labelText,
                ))
              : null,
        ),
      ],
    );
  }

  // ------------------------------------------------------------------- plan

  Widget _planCard() {
    final s = _s;
    final subscription = s._subscription;
    final Widget body;
    if (s._isSubscriptionLoading && subscription == null) {
      body = Padding(
        key: const ValueKey('profile-subscription-loading'),
        padding: _webAccountCardPadding,
        child: Row(
          children: [
            const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: PostDeeBalancedWrap(child: Text(
                  _text('กำลังโหลดข้อมูลแพ็กเกจ...', 'Loading plan...'),
                  style: AppTheme.labelText)),
            ),
          ],
        ),
      );
    } else if (s._subscriptionLoadError != null || subscription == null) {
      body = Padding(
        key: const ValueKey('profile-subscription-error'),
        padding: _webAccountCardPadding,
        child: Row(
          children: [
            Icon(Icons.cloud_off_outlined,
                size: 20, color: AppTheme.textSecondary),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: PostDeeBalancedWrap(child: Text(
                  _text('โหลดข้อมูลแพ็กเกจไม่สำเร็จ', 'Could not load plan'),
                  style: AppTheme.labelText)),
            ),
            TextButton(
              key: const ValueKey('profile-retry-subscription'),
              onPressed: s._loadSubscription,
              child: PostDeeBalancedWrap(child: Text(_text('ลองใหม่', 'Try again'))),
            ),
          ],
        ),
      );
    } else {
      body = LayoutBuilder(
        builder: (context, constraints) => _WebPlanColumns(
          key: ValueKey('profile-plan-${s._currentTierId ?? 'unknown'}'),
          subscription: subscription,
          aiQuota: s._aiQuota,
          aiQuotaLoading: s._isAiQuotaLoading,
          aiQuotaFailed: s._aiQuotaError != null,
          onRetryAiQuota: s._loadAiCaptionQuota,
          sideBySide:
              constraints.maxWidth >= _webAccountPlanColumnsMinWidth,
          renewal: s._planRenewal,
          onFixPayment:
              s.widget.onManageSubscription ?? s._openSubscriptionManagement,
        ),
      );
    }
    return _WebAccountCard(
      key: const ValueKey('web-account-section-plan'),
      title: _sectionLabel(_WebAccountSection.plan),
      action: AccountUiPress(
        child: OutlinedButton(
          key: const ValueKey('profile-view-plans'),
          onPressed: s._openPaywall,
          style: _webButtonStyle,
          child: PostDeeBalancedWrap(child: Text(_text('ดูแพ็กเกจทั้งหมด', 'View all plans'))),
        ),
      ),
      body: body,
    );
  }

  // ---------------------------------------------------------------- display

  Widget _displayCard() {
    final s = _s;
    final language = s.widget.languageController;
    final theme = s.widget.themeController;
    return AnimatedBuilder(
      animation: Listenable.merge([language, theme]),
      builder: (context, _) {
        final current = language.locale ?? Localizations.localeOf(context);
        final currentCode =
            postDeeCanonicalLanguageCode(current.languageCode);
        Locale? selected;
        for (final locale in postDeeUiLocales) {
          if (postDeeCanonicalLanguageCode(locale.languageCode) ==
              currentCode) {
            selected = locale;
          }
        }
        final languageLabel =
            PostDeeLocalizations.of(context).profileLanguageTitle;
        return _WebAccountCard(
          key: const ValueKey('web-account-section-display'),
          title: _sectionLabel(_WebAccountSection.display),
          rows: [
            _WebAccountRow(
              label: languageLabel,
              // A menu button rather than a DropdownButton: the website's
              // shell finds its destinations by their one IndexedStack, and a
              // DropdownButton draws another.
              value: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AccountUiPress(
                  child: PopupMenuButton<Locale>(
                    key: const ValueKey('web-account-language'),
                    tooltip: languageLabel,
                    initialValue: selected,
                    position: PopupMenuPosition.under,
                    color: AppTheme.glass,
                    onSelected: language.setLocale,
                    itemBuilder: (context) => [
                      for (final locale in postDeeUiLocales)
                        PopupMenuItem(
                          key: ValueKey(
                              'web-account-language-${locale.languageCode}'),
                          value: locale,
                          child: Text(postDeeLanguageName(locale),
                              style: AppTheme.bodyText),
                        ),
                    ],
                    child: Container(
                      height: PostDeeWebMetrics.headerActionSize,
                      constraints: const BoxConstraints(
                          minWidth: _webAccountRowLabelWidth),
                      padding: const EdgeInsetsDirectional.only(
                          start: AppTheme.spaceMd, end: AppTheme.spaceSm),
                      decoration: BoxDecoration(
                        color: AppTheme.glass,
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusSm),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: PostDeeBalancedWrap(child: Text(
                              postDeeLanguageName(selected ?? current),
                              key: const ValueKey(
                                  'web-account-language-current'),
                              style: AppTheme.bodyText,
                            )),
                          ),
                          const SizedBox(width: AppTheme.spaceSm),
                          Icon(Icons.expand_more_rounded,
                              size: 20, color: AppTheme.textSecondary),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _WebAccountRow(
              label: _profileText(context, 'โหมดการแสดงผล', 'Display mode'),
              value: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: AppTheme.spaceXs,
                  runSpacing: AppTheme.spaceXs,
                  children: [
                    for (final (mode, label) in [
                      (
                        ThemeMode.light,
                        _profileText(context, 'สว่าง', 'Light')
                      ),
                      (ThemeMode.dark, _profileText(context, 'มืด', 'Dark')),
                    ])
                      _WebAccountChoice(
                        key: ValueKey('web-account-theme-${mode.name}'),
                        label: label,
                        selected: theme.themeMode == mode,
                        onTap: () => unawaited(theme.setThemeMode(mode)),
                      ),
                  ],
                ),
              ),
            ),
            // The zone the website shows times in, once (competitor study
            // 2026-12-22): every time is stored in UTC and shown on the
            // member's own clock.
            _WebAccountRow(
              label: _text('เขตเวลา', 'Time zone'),
              value: PostDeeBalancedWrap(
                child: Text(
                  keepWordsTogether(postDeeLocalTimeZoneNote(context)),
                  key: const ValueKey('web-account-time-zone'),
                  style: AppTheme.bodyText,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ------------------------------------------------------------------- help

  VoidCallback get _supportChat =>
      _s.widget.onOpenSupportChat ?? () => _openSupportChat(context);

  Widget _helpCard() {
    return _WebAccountCard(
      key: const ValueKey('web-account-section-help'),
      title: _sectionLabel(_WebAccountSection.help),
      rows: [
        _WebAccountLinkRow(
          key: const ValueKey('web-account-help'),
          icon: Icons.help_outline,
          label: _text('ช่วยเหลือ', 'Help'),
          onTap: () => _openHelp(context, onContactTeam: _supportChat),
        ),
        _WebAccountLinkRow(
          key: const ValueKey('profile-support-chat-row'),
          icon: Icons.chat_bubble_outline,
          label: _text('แชทกับทีมงาน', 'Chat with the team'),
          onTap: _supportChat,
        ),
        _WebAccountLinkRow(
          key: const ValueKey('web-account-security'),
          icon: Icons.security_outlined,
          label: _text('ความปลอดภัย', 'Security'),
          onTap: () => _openSecurity(context, onContactTeam: _supportChat),
        ),
      ],
    );
  }

  Widget _privacyCard() {
    final s = _s;
    final consent = s._aiCaptionConsent;
    return _WebAccountCard(
      key: const ValueKey('web-account-section-privacy'),
      title: _sectionLabel(_WebAccountSection.privacy),
      rows: [
        _WebAccountLinkRow(
          key: const ValueKey('web-account-privacy-policy'),
          icon: Icons.privacy_tip_outlined,
          label: _text('นโยบายความเป็นส่วนตัว', 'Privacy policy'),
          onTap: () => _openLegal(context, PostDeeLegalDocuments.privacyPolicy),
        ),
        _WebAccountLinkRow(
          key: const ValueKey('web-account-terms'),
          icon: Icons.description_outlined,
          label: _text('ข้อกำหนดการใช้บริการ', 'Terms of service'),
          onTap: () =>
              _openLegal(context, PostDeeLegalDocuments.termsOfService),
        ),
        if (s._showsJapanSellerNotice)
          _WebAccountLinkRow(
            key: const ValueKey('web-account-japan-seller'),
            icon: Icons.storefront_outlined,
            label: japanSellerNoticeLabel(context),
            onTap: () => openJapanSellerNotice(context),
          ),
        _WebAccountLinkRow(
          key: const ValueKey('profile-ai-consent-row'),
          icon: Icons.fact_check_outlined,
          label: _text('ความยินยอมให้ AI เขียนแคปชั่น', 'AI caption consent'),
          trailing: consent == null
              ? null
              : consent
                  ? _text('ยินยอมแล้ว', 'Consent given')
                  : _text('ยังไม่ยินยอม', 'Not given yet'),
          onTap: s._manageAiCaptionConsent,
        ),
      ],
    );
  }

  // ----------------------------------------------------------------- danger

  /// Whether the member may hold a plan bought in an app store: any plan
  /// but a known free one, including while the plan is still loading or
  /// failed to load.
  bool get _mayHaveStoreSubscription {
    final subscription = _s._subscription;
    return subscription == null || subscription.isPaid;
  }

  Widget _dangerCard() {
    final s = _s;
    final signOut = s.widget.onSignOut == null
        ? null
        : AccountUiPress(
            child: OutlinedButton(
              key: const ValueKey('web-account-sign-out'),
              onPressed: s._confirmSignOut,
              style: _webButtonStyle,
              child: PostDeeBalancedWrap(child: Text(_text('ออกจากระบบ', 'Sign out'))),
            ),
          );
    final delete = _DeleteAccountButton(
      onDeleteAccount: s._deleteAccountAfterIdentityCheck,
      onManageSubscription:
          s.widget.onManageSubscription ?? s._openSubscriptionManagement,
      isDeleting:
          s.widget.isDeletingAccount || s._isConfirmingDeletionIdentity,
      subscription:
          s._subscriptionLoadError == null && !s._isSubscriptionLoading
              ? s._subscription
              : null,
      webStyle: true,
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PostDeeBalancedWrap(child: Text(
          keepWordsTogether(_text(
              'ออกจากระบบหรือลบบัญชี', 'Sign out or delete account')),
          style: AppTheme.bodyStrong,
        )),
        const SizedBox(height: 2),
        PostDeeBalancedWrap(child: Text(
          keepWordsTogether(_text(
              'ลบบัญชีแล้วกู้คืนไม่ได้ ข้อมูลบัญชี PostDee จะถูกลบถาวร',
              'Deleting your account cannot be undone. Your PostDee account data is permanently deleted.')),
          style: AppTheme.labelText,
        )),
        // Said before the confirmation as well (competitor study
        // 2026-12-22), for every plan but a known free one: a paid plan
        // keeps renewing in the app store after the account is gone.
        if (_mayHaveStoreSubscription) ...[
          const SizedBox(height: AppTheme.spaceXs),
          PostDeeBalancedWrap(child: Text(
            keepWordsTogether(_text(
                'การลบบัญชี PostDee ไม่ได้ยกเลิกแพ็กเกจที่สมัครใน App Store หรือ Google Play ถ้าไม่ต้องการให้ต่ออายุ ให้ยกเลิกที่นั่นก่อน',
                'Deleting your PostDee account does not cancel a plan you subscribed to in the App Store or Google Play. To stop renewal, cancel it there first.')),
            key: const ValueKey('web-account-delete-store-note'),
            style: AppTheme.labelText,
          )),
        ],
      ],
    );
    final buttons = Wrap(
      spacing: AppTheme.spaceSm,
      runSpacing: AppTheme.spaceSm,
      children: [if (signOut != null) signOut, delete],
    );
    return _WebAccountCard(
      key: const ValueKey('web-account-section-danger'),
      borderColor: AppTheme.danger.withValues(alpha: 0.3),
      body: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceLg + AppTheme.spaceXs),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < _webAccountRowStackWidth) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  text,
                  const SizedBox(height: AppTheme.spaceMd),
                  buttons,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: AppTheme.spaceLg),
                buttons,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The website's button size: 40 px tall instead of the phone's 48.
ButtonStyle get _webButtonStyle => const ButtonStyle(
      minimumSize:
          WidgetStatePropertyAll(Size(0, PostDeeWebMetrics.headerActionSize)),
      padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: AppTheme.spaceLg)),
    );

/// One section: a white card with a hairline, a title row with an optional
/// action, then rows divided by hairlines (or one [body]).
class _WebAccountCard extends StatelessWidget {
  const _WebAccountCard({
    super.key,
    this.title,
    this.action,
    this.rows = const [],
    this.body,
    this.borderColor,
  });

  final String? title;
  final Widget? action;
  final List<Widget> rows;
  final Widget? body;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    final action = this.action;
    final body = this.body;
    final divider =
        Divider(height: 1, thickness: 1, color: AppTheme.borderSoft);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: borderColor ?? AppTheme.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Padding(
                padding: _webAccountCardPadding,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                      minHeight: PostDeeWebMetrics.headerActionSize),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: PostDeeBalancedWrap(child: Text(
                            keepWordsTogether(title),
                            style: AppTheme.uiFont(
                              fontSize: AppTheme.fontHeading,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          )),
                        ),
                      ),
                      if (action != null) ...[
                        const SizedBox(width: AppTheme.spaceMd),
                        action,
                      ],
                    ],
                  ),
                ),
              ),
              divider,
            ],
            for (final (index, row) in rows.indexed) ...[
              if (index > 0) divider,
              row,
            ],
            if (body != null) body,
          ],
        ),
      ),
    );
  }
}

/// A settings row: label column, value, optional action. A narrow card
/// puts the label above the value.
class _WebAccountRow extends StatelessWidget {
  const _WebAccountRow({required this.label, required this.value, this.action});

  final String label;
  final Widget value;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    final labelText = Text(
      keepWordsTogether(label),
      style: AppTheme.bodyText.copyWith(color: AppTheme.textSecondary),
    );
    return Padding(
      padding: _webAccountCardPadding,
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(minHeight: PostDeeWebMetrics.headerActionSize),
        child: LayoutBuilder(builder: (context, constraints) {
          if (constraints.maxWidth < _webAccountRowStackWidth) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelText,
                const SizedBox(height: AppTheme.spaceXs),
                value,
                if (action != null) ...[
                  const SizedBox(height: AppTheme.spaceXs),
                  action,
                ],
              ],
            );
          }
          return Row(
            children: [
              SizedBox(width: _webAccountRowLabelWidth, child: labelText),
              const SizedBox(width: AppTheme.spaceLg),
              Expanded(child: value),
              if (action != null) ...[
                const SizedBox(width: AppTheme.spaceLg),
                Flexible(child: action),
              ],
            ],
          );
        }),
      ),
    );
  }
}

/// A row that opens another page: icon, label, optional value, chevron.
class _WebAccountLinkRow extends StatelessWidget {
  const _WebAccountLinkRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return AccountUiPress(
      child: Semantics(
        container: true,
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: _webAccountCardPadding,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                    minHeight: PostDeeWebMetrics.headerActionSize),
                child: Row(
                  children: [
                    Icon(icon, size: 20, color: AppTheme.textSecondary),
                    const SizedBox(width: AppTheme.spaceMd),
                    Expanded(
                      child: PostDeeBalancedWrap(child: Text(keepWordsTogether(label),
                          style: AppTheme.bodyText)),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: AppTheme.spaceSm),
                      PostDeeBalancedWrap(child: Text(trailing, style: AppTheme.labelText)),
                    ],
                    const SizedBox(width: AppTheme.spaceXs),
                    Icon(Icons.chevron_right,
                        size: 20, color: AppTheme.textMuted),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One entry of the section list; the selected one has a white fill and a
/// 2 px green bar.
class _WebAccountNavItem extends StatelessWidget {
  const _WebAccountNavItem({
    super.key,
    required this.label,
    required this.selected,
    required this.danger,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? AppTheme.danger
        : selected
            ? AppTheme.accentCyanInk
            : AppTheme.textSecondary;
    return AccountUiPress(
      child: Semantics(
        container: true,
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppTheme.glass : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: PostDeeWebMetrics.sidebarRowHeight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: PostDeeWebMetrics.tabUnderline,
                    color: selected ? AppTheme.accent : Colors.transparent,
                  ),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spaceMd),
                      child: Text(
                        keepWordsTogether(label),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.uiFont(
                          fontSize: AppTheme.fontButton,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w400,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A verified / not verified pill.
class _WebAccountPill extends StatelessWidget {
  const _WebAccountPill({super.key, required this.label, required this.verified});

  final String label;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: verified ? AppTheme.mint : AppTheme.statusNeutralBackground,
        borderRadius: BorderRadius.circular(AppTheme.pillRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceMd, vertical: 2),
        child: PostDeeBalancedWrap(child: Text(
          label,
          style: AppTheme.uiFont(
            fontSize: AppTheme.fontCaption,
            fontWeight: FontWeight.w600,
            color:
                verified ? AppTheme.accentCyanInk : AppTheme.statusNeutralInk,
          ),
        )),
      ),
    );
  }
}

/// One choice of a segmented setting (the display mode).
class _WebAccountChoice extends StatelessWidget {
  const _WebAccountChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      side: BorderSide(
          color: selected ? AppTheme.selectedOutline : AppTheme.border),
    );
    return AccountUiPress(
      child: Semantics(
        container: true,
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppTheme.mint : AppTheme.glass,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            customBorder: shape,
            child: Container(
              height: PostDeeWebMetrics.headerActionSize,
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
              alignment: Alignment.center,
              child: PostDeeBalancedWrap(child: Text(
                label,
                style: AppTheme.uiFont(
                  fontSize: AppTheme.fontLabel,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? AppTheme.accentCyanInk
                      : AppTheme.textSecondary,
                ),
              )),
            ),
          ),
        ),
      ),
    );
  }
}

/// The plan card's three columns: the plan, post credits and AI credits,
/// with the same numbers and wording rules as the phone's plan card.
class _WebPlanColumns extends StatelessWidget {
  const _WebPlanColumns({
    super.key,
    required this.subscription,
    required this.aiQuota,
    required this.aiQuotaLoading,
    required this.aiQuotaFailed,
    required this.onRetryAiQuota,
    required this.sideBySide,
    this.renewal,
    this.onFixPayment,
  });

  final SubscriptionStatusResult subscription;

  /// The plan's next date, as on the phone's plan card. The website has no
  /// store of its own, so this stays null until the server reports it.
  final StorePlanRenewal? renewal;
  final Future<void> Function()? onFixPayment;
  final CaptionQuotaResult? aiQuota;
  final bool aiQuotaLoading;
  final bool aiQuotaFailed;
  final VoidCallback onRetryAiQuota;
  final bool sideBySide;

  static const _padding = EdgeInsets.symmetric(
      horizontal: AppTheme.spaceLg + AppTheme.spaceXs,
      vertical: AppTheme.spaceLg);

  @override
  Widget build(BuildContext context) {
    final columns = [
      _planColumn(context),
      _postColumn(context),
      _aiColumn(context),
    ];
    if (!sideBySide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, column) in columns.indexed) ...[
            if (index > 0)
              Divider(height: 1, thickness: 1, color: AppTheme.borderSoft),
            Padding(padding: _padding, child: column),
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, column) in columns.indexed) ...[
            if (index > 0)
              VerticalDivider(
                  width: 1, thickness: 1, color: AppTheme.borderSoft),
            Expanded(child: Padding(padding: _padding, child: column)),
          ],
        ],
      ),
    );
  }

  Widget _label(String text) => PostDeeBalancedWrap(child: Text(keepWordsTogether(text),
      style: AppTheme.labelText.copyWith(color: AppTheme.textSecondary)));

  TextStyle get _headlineStyle => AppTheme.uiFont(
        fontSize: AppTheme.fontHeading,
        fontWeight: FontWeight.w700,
        color: AppTheme.textPrimary,
      );

  Widget _planColumn(BuildContext context) {
    final isPaid = subscription.isPaid;
    final plan = subscription.plan.toUpperCase();
    final isBasic = plan == 'BASIC' || plan == 'FREE';
    final isActive = subscription.status.toUpperCase() == 'ACTIVE';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(_profileText(context, 'แพ็กเกจปัจจุบัน', 'Current plan')),
        const SizedBox(height: AppTheme.spaceXs),
        Wrap(
          spacing: AppTheme.spaceSm,
          runSpacing: AppTheme.spaceXs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PostDeeBalancedWrap(child: Text(_profilePlanName(context, subscription),
                key: const ValueKey('web-account-plan-name'),
                style: _headlineStyle)),
            if (isPaid || isBasic)
              PostDeeSoftPill(
                key: const ValueKey('profile-plan-status'),
                label: isPaid
                    ? _profilePlanStatus(context, subscription)
                    : _profileText(context, 'ฟรี', 'Free'),
                color: isPaid && !isActive
                    ? AppTheme.textMuted
                    : AppTheme.accent,
              ),
          ],
        ),
        if (renewal case final renewal?) ...[
          const SizedBox(height: AppTheme.spaceXs),
          _ProfilePlanRenewalLine(renewal: renewal, onFixPayment: onFixPayment),
        ],
        const SizedBox(height: AppTheme.spaceXs),
        PostDeeBalancedWrap(child: Text(
          keepWordsTogether(_profileText(context, 'จัดการแพ็กเกจในแอปมือถือ',
              'Manage your plan in the mobile app')),
          style: AppTheme.labelText,
        )),
      ],
    );
  }

  Widget _bar({
    required Key key,
    required double share,
    required String semanticsLabel,
  }) =>
      ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        // The bar moves with the balance; a screen reader hears only the
        // final share.
        child: PostDeeSpringValue(
          target: share,
          spring: PostDeeSprings.soft,
          builder: (context, value, _) => LinearProgressIndicator(
            key: key,
            value: value.clamp(0.0, 1.0),
            minHeight: AppTheme.spaceXs,
            backgroundColor: AppTheme.border,
            color: AppTheme.accent,
            semanticsLabel: semanticsLabel,
            semanticsValue: '${(share * 100).round()}%',
          ),
        ),
      );

  /// Post credits as on the phone's plan card: the spendable number first,
  /// a thin monthly bar, the monthly line with the short reset date, and
  /// the purchased balance, which always stays on screen.
  Widget _postColumn(BuildContext context) {
    final welcome = subscription.basicFreeWelcome;
    final welcomeBalance = _profileWelcomeBalance(welcome);
    final remaining = welcome == null
        ? subscription.remainingPostsThisMonth
        : welcomeBalance?.remaining;
    final limit =
        welcome == null ? subscription.monthlyPostLimit : welcomeBalance?.total;
    final monthlyKnown = remaining != null && limit != null;
    final phoneGate = welcome == null &&
        monthlyKnown &&
        subscription.requiresPhoneVerification;
    final welcomeNotice = _profileWelcomeNotice(context, welcome);
    final unlimitedPosts = subscription.unlimitedPosts;
    final isPaid = subscription.isPaid;
    final hasAddon = !unlimitedPosts &&
        (subscription.addonPostUnits > 0 || subscription.addonAiCaptions > 0);
    // Basic's welcome credits never reset monthly, so no reset date.
    final reset = welcome == null ? subscription.monthlyQuotaResetsAt : null;
    // Only a paid plan can spend purchased credits, so only it adds them in.
    final headlineUnits = isPaid && subscription.availablePostUnits != null
        ? subscription.availablePostUnits
        : (monthlyKnown ? remaining : null);
    final double monthlyShare = remaining != null && limit != null && limit > 0
        ? (remaining / limit).clamp(0.0, 1.0)
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(_profileText(context, 'เครดิตโพสต์', 'Post credits')),
        const SizedBox(height: AppTheme.spaceXs),
        if (phoneGate)
          PostDeeBalancedWrap(child: Text(
            // "0 / 3 left" before verification read as a used-up quota, so
            // the phone gate explains the allowance.
            keepWordsTogether(_profileText(
                context,
                'ยืนยันเบอร์โทรเพื่อรับโพสต์ฟรี $limit เครดิตต่อเดือน',
                'Verify your phone to get $limit free post credits per month')),
            key: const ValueKey('profile-plan-credits-headline'),
            style: AppTheme.labelText,
          ))
        else if (welcomeNotice != null)
          PostDeeBalancedWrap(child: Text(
            keepWordsTogether(welcomeNotice),
            key: const ValueKey('profile-plan-credits-headline'),
            style: AppTheme.labelText,
          ))
        else if (unlimitedPosts)
          PostDeeBalancedWrap(child: Text(
            _profileText(context, 'โพสต์ไม่จำกัด', 'Unlimited posts'),
            key: const ValueKey('profile-plan-credits-headline'),
            style: _headlineStyle,
          ))
        else if (headlineUnits != null)
          PostDeeRollingCount(
            value: headlineUnits,
            text: (units) => _profileText(context, 'เหลือ $units เครดิตโพสต์',
                '$units post credits left'),
            textKey: const ValueKey('profile-plan-credits-headline'),
            style: _headlineStyle,
          ),
        if (remaining != null && limit != null && !phoneGate) ...[
          const SizedBox(height: AppTheme.spaceSm),
          _bar(
            key: const ValueKey('profile-plan-monthly-progress'),
            share: monthlyShare,
            semanticsLabel: welcome != null
                ? _profileWelcomeLine(context, welcome, remaining)
                : _profileText(
                    context,
                    'เครดิตโพสต์รายเดือนเหลือ $remaining จาก $limit เครดิต',
                    'Monthly post credits left: $remaining of $limit'),
          ),
          const SizedBox(height: AppTheme.spaceSm),
          PostDeeBalancedWrap(child: Text(
            keepWordsTogether(welcome != null
                ? _profileWelcomeLine(context, welcome, remaining)
                : reset == null
                ? _profileText(context, 'รายเดือน เหลือ $remaining จาก $limit',
                    'Monthly: $remaining of $limit left')
                : _profileText(
                    context,
                    'รายเดือน เหลือ $remaining จาก $limit · เริ่มรอบใหม่ ${postDeeDate(reset, languageCode: 'th', withYear: false)}',
                    'Monthly: $remaining of $limit left · resets ${postDeeDate(reset, languageCode: postDeeLanguageCode(context), withYear: false)}')),
            key: const ValueKey('profile-plan-monthly-line'),
            style: AppTheme.labelText,
          )),
        ],
        if (hasAddon) ...[
          const SizedBox(height: 2),
          PostDeeBalancedWrap(child: Text(
            _profileText(
                context,
                'ซื้อเพิ่ม: โพสต์ ${subscription.addonPostUnits} · AI ${subscription.addonAiCaptions}',
                'Purchased: ${subscription.addonPostUnits} post · ${subscription.addonAiCaptions} AI'),
            key: const ValueKey('profile-plan-addon-balance'),
            style: AppTheme.labelText,
          )),
          if (!isPaid) ...[
            const SizedBox(height: 2),
            PostDeeBalancedWrap(child: Text(
                keepWordsTogether(_profileText(
                    context,
                    'เครดิตยังอยู่ ใช้ได้เมื่อสมัคร Starter, Pro หรือ Business',
                    'Your credits are kept. You can use them with Starter, Pro or Business.')),
                style: AppTheme.captionText)),
          ],
        ],
      ],
    );
  }

  /// AI credits: what can be spent now and this month's share, from the
  /// caption credit check the create-post page reads.
  Widget _aiColumn(BuildContext context) {
    final quota = aiQuota;
    final children = <Widget>[
      _label(_profileText(context, 'เครดิต AI', 'AI credits')),
      const SizedBox(height: AppTheme.spaceXs),
    ];
    final welcome = subscription.basicFreeWelcome;
    if (!subscription.canUseAiCaptions) {
      children.add(PostDeeBalancedWrap(child: Text(
        keepWordsTogether(welcome != null
            ? freeWelcomeSummaryText(postDeeLanguageCode(context), welcome)
            : _profileText(context,
                'AI แคปชั่นใช้ได้ตั้งแต่ Starter ขึ้นไป',
                'AI captions are available on Starter and above')),
        key: const ValueKey('web-account-ai-unavailable'),
        style: AppTheme.labelText,
      )));
    } else if (quota != null) {
      final limit = quota.quota.limit;
      final remaining = quota.quota.remainingThisMonth;
      final share = limit > 0 ? (remaining / limit).clamp(0.0, 1.0) : 0.0;
      // Basic's welcome caption credits end on a date instead of a month.
      final welcomeEnds = quota.usesFreeWelcome
          ? quota.quota.expiresAt ?? welcome?.expiresAt
          : null;
      final monthlyLine = welcomeEnds != null
          ? freeWelcomeCaptionsUntilText(
              postDeeLanguageCode(context), welcomeEnds)
          : _profileText(context, 'รายเดือน เหลือ $remaining จาก $limit',
              'Monthly: $remaining of $limit left');
      children.addAll([
        PostDeeRollingCount(
          value: quota.availableCount,
          text: (count) => _profileText(context, 'เหลือ $count เครดิต AI',
              count == 1 ? '$count AI credit left' : '$count AI credits left'),
          textKey: const ValueKey('web-account-ai-headline'),
          style: _headlineStyle,
        ),
        const SizedBox(height: AppTheme.spaceSm),
        _bar(
          key: const ValueKey('web-account-ai-progress'),
          share: share,
          semanticsLabel: monthlyLine,
        ),
        const SizedBox(height: AppTheme.spaceSm),
        PostDeeBalancedWrap(child: Text(
          monthlyLine,
          key: const ValueKey('web-account-ai-monthly-line'),
          style: AppTheme.labelText,
        )),
      ]);
    } else if (aiQuotaFailed && !aiQuotaLoading) {
      children.addAll([
        PostDeeBalancedWrap(child: Text(_profileText(context, 'โหลดไม่สำเร็จ', 'Could not load'),
            key: const ValueKey('web-account-ai-error'),
            style: AppTheme.labelText)),
        TextButton(
          key: const ValueKey('web-account-ai-retry'),
          onPressed: onRetryAiQuota,
          child: PostDeeBalancedWrap(child: Text(_profileText(context, 'ลองใหม่', 'Try again'))),
        ),
      ]);
    } else {
      children.add(const SizedBox.square(
        key: ValueKey('web-account-ai-loading'),
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ));
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }
}
