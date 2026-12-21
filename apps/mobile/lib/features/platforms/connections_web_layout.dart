part of 'connections_screen.dart';

/// Content width from which the website shows the channel cards two to a
/// row; a narrower content area (a 1024 px window) stacks them.
const _webChannelsTwoColumnMinWidth = 900.0;

/// The website's Channels page: the same state and actions as Connect
/// channels on the phone ([_ConnectedPlatformsCardState]), laid out as a
/// browser page with a header, one tab per account and a grid of channel
/// cards.
///
/// It only reads the screen's state and calls its methods, so connecting,
/// reconnecting, moving an account, choosing a Facebook Page, the website's
/// new-tab step and the account rules behave exactly as on the phone.
class _ConnectionsWebLayout extends StatelessWidget {
  const _ConnectionsWebLayout({required this.state});

  final _ConnectedPlatformsCardState state;

  String _text(BuildContext context, String thai, String english) =>
      _connectionsText(context, thai, english);

  @override
  Widget build(BuildContext context) {
    final s = state;
    final sets = s._statusKnown ? s._accountSets : null;
    final selectedSet = sets == null ? null : s._selectedSet;
    // An empty set beyond the plan has nothing to list or connect.
    final showsChannels = !(selectedSet != null &&
        selectedSet.locked &&
        !selectedSet.hasAccounts);
    final waitingPlatform =
        s._webAwaitingReturn ? s._pendingConnectPlatform : null;
    final statusError = s._statusError;
    final attemptNotice = s._attemptNotice;

    final body = <Widget>[
      if (s._showsPlanChangeIntro) s._buildPlanChangeIntro(),
      for (final (index, text) in s._cleanupWarningTexts().indexed)
        PostDeeNotice(
          key: ValueKey('connections-cleanup-warning-$index'),
          message: text,
          icon: Icons.link_off,
          color: AppTheme.warning,
        ),
      if (sets != null) ...s._extraSetsNotices(sets),
      if (statusError != null)
        PostDeeNotice(
          key: const ValueKey('web-channels-status-error'),
          message: keepWordsTogether(statusError),
          actionLabel: _text(context, 'ลองใหม่', 'Try again'),
          onAction: s._loadConnections,
        )
      else if (attemptNotice != null && !s._loading)
        PostDeeNotice(
          key: const ValueKey('profile-platforms-attempt-notice'),
          message: keepWordsTogether(attemptNotice),
          color: AppTheme.warning,
        ),
      if (s._youTubeChannelHint && !s._loading) s._buildYouTubeChannelHint(),
      if (s._instagramSignInHint case final platform? when !s._loading)
        s._buildInstagramSignInHint(platform),
      // Normally the wait sits in the card being connected; an account with
      // no channel cards still shows it.
      if (waitingPlatform != null && !showsChannels)
        s._buildWebConnectWait(waitingPlatform),
      if (selectedSet != null && selectedSet.locked)
        s._buildLockedSetNotice(selectedSet),
      if (showsChannels)
        LayoutBuilder(
          builder: (context, constraints) => _ChannelGrid(
            twoColumns: constraints.maxWidth >= _webChannelsTwoColumnMinWidth,
            cards: [
              // A channel that must be connected again comes first, with a
              // stronger edge (competitor study 2026-12-22); the others keep
              // their order.
              for (final platform in _cardOrder(s))
                _attentionEdge(
                  platform,
                  needsReconnect: _cardNeedsReconnect(s, platform),
                  // Instagram and Facebook with kinds added
                  // (connections_kind_groups.dart).
                  card: s._showsKindGroup(platform)
                      ? _WebKindGroupCard(
                          key: ValueKey(
                              'web-channel-card-${platform.apiValue}'),
                          state: s,
                          brand: platform,
                          waiting: waitingPlatform == platform,
                        )
                      : _ChannelCard(
                          key: ValueKey(
                              'web-channel-card-${platform.apiValue}'),
                          state: s,
                          platform: platform,
                          waiting: waitingPlatform == platform,
                        ),
                ),
            ],
          ),
        ),
      _securityNote(context),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeWebPageHeader(
          title: keepWordsTogether(
              webDestinationTitle(context, WebDestination.channels)),
          actions: [
            // Beside the refresh button, so the actions (and the bell the
            // header adds after them) end at the header's right edge.
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _summary(context),
              ),
            ),
            _refreshAction(context),
          ],
          bottom: sets != null && s._showsSetSelector(sets)
              ? _setTabs(context, sets)
              : null,
        ),
        Expanded(
          child: PostDeeWebPageBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, child) in body.indexed) ...[
                  if (index > 0) const SizedBox(height: AppTheme.spaceXl),
                  child,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The header's one count, or what the screen is doing instead.
  Widget _summary(BuildContext context) {
    final s = state;
    final total = s._listedPlatformCount;
    final count = s._connectedCount;
    final text = s._finishingConnection
        ? s._finishingConnectionTitle
        : s._loading
            ? _text(context, 'กำลังตรวจสอบช่องทาง...', 'Checking channels...')
            : s._statusError != null
                ? _text(context, 'ตรวจสอบช่องทางไม่ได้',
                    'Could not verify channels')
                : _text(context, 'เชื่อมต่อแล้ว $count/$total ช่องทาง',
                    'Connected $count/$total channels');
    return Text(
      keepWordsTogether(text),
      key: const ValueKey('web-channels-summary'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTheme.labelText,
    );
  }

  Widget _refreshAction(BuildContext context) {
    final s = state;
    // A set action shows progress here, but not behind a sheet that is
    // waiting for the member.
    if (s._loading ||
        s._finishingConnection ||
        (s._busyPlatform == _setBusyKey && !s._isSetSheetOpen)) {
      return const SizedBox.square(
        key: ValueKey('profile-platforms-progress'),
        dimension: PostDeeWebMetrics.headerActionSize,
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return PostDeePressFeedback(
      child: IconButton.outlined(
        key: const ValueKey('profile-platforms-refresh'),
        onPressed: s._actionsLocked ? null : s._refresh,
        tooltip:
            _text(context, 'รีเฟรชสถานะการเชื่อม', 'Refresh connection status'),
        style: IconButton.styleFrom(
          fixedSize: const Size.square(PostDeeWebMetrics.headerActionSize),
          minimumSize: const Size.square(PostDeeWebMetrics.headerActionSize),
          foregroundColor: AppTheme.textPrimary,
          side: BorderSide(color: AppTheme.border),
        ),
        icon: const Icon(Icons.refresh, size: 20),
      ),
    );
  }

  /// One tab per account, then the step the phone's account sheet ends
  /// with (buy more accounts, manage the purchase, or the plans), the usage
  /// line and the rename action.
  Widget _setTabs(BuildContext context, SocialConnectionList sets) {
    final s = state;
    final accounts = sets.accountSets;
    final selected = s._selectedSet ?? accounts.first;
    final selectedIndex = math.max(
        0, accounts.indexWhere((set) => set.setNumber == selected.setNumber));
    final footer = s._setSheetFooter(sets);
    final footerEnabled =
        footer != null && footer.footer.enabled && s._busyPlatform == null;
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                PostDeeWebPageTabs(
                  labels: [
                    for (final set in accounts)
                      keepWordsTogether(socialAccountSetLabel(context, set)),
                  ],
                  selectedIndex: selectedIndex,
                  onSelected: (index) =>
                      s._selectSetTab(accounts[index].setNumber),
                  tabKeys: [
                    for (final set in accounts)
                      ValueKey('web-channels-set-tab-${set.setNumber}'),
                  ],
                ),
                if (footer != null) ...[
                  const SizedBox(width: AppTheme.spaceLg),
                  TextButton(
                    key: const ValueKey('web-channels-set-action'),
                    onPressed: footerEnabled
                        ? () => unawaited(footer.action())
                        : null,
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.accentCyanInk,
                      minimumSize:
                          const Size(0, PostDeeWebMetrics.tabHeight),
                    ),
                    child: PostDeeBalancedWrap(child: Text(footer.footer.label)),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: AppTheme.spaceLg),
        s._buildSetUsage(sets),
        // An empty set beyond the plan can hold nothing, so it has nothing
        // to name; a locked set that still holds accounts keeps the action.
        if (!(selected.locked && !selected.hasAccounts))
          IconButton(
            key: const ValueKey('profile-account-set-rename'),
            onPressed: s._actionsLocked ? null : () => s._renameSet(selected),
            icon: const Icon(Icons.edit_outlined, size: 20),
            tooltip: _text(context, 'เปลี่ยนชื่อบัญชี', 'Rename account'),
          ),
      ],
    );
  }

  /// Whether [brand]'s card shows "ต้องเชื่อมต่ออีกครั้ง": its own account,
  /// or in a group card any automatic kind, is connected but must be
  /// connected again, and its plan still includes it.
  static bool _cardNeedsReconnect(
      _ConnectedPlatformsCardState s, SocialPlatform brand) {
    if (!s._statusKnown) return false;
    final kinds = s._showsKindGroup(brand) ? kindsOf(brand) : [brand];
    return kinds.any((kind) {
      if (kind.isReminder) return false;
      final status = s._statusFor(kind);
      return status != null &&
          status.connected &&
          status.needsReconnect &&
          !s._planLocked(status);
    });
  }

  /// The channels to connect again first, then the rest in their usual
  /// order.
  static List<SocialPlatform> _cardOrder(_ConnectedPlatformsCardState s) => [
        for (final platform in connectablePlatforms)
          if (_cardNeedsReconnect(s, platform)) platform,
        for (final platform in connectablePlatforms)
          if (!_cardNeedsReconnect(s, platform)) platform,
      ];

  /// [card] with a 2 px warning edge drawn over its hairline when it must be
  /// connected again; its status pill keeps saying why.
  Widget _attentionEdge(SocialPlatform platform,
      {required bool needsReconnect, required Widget card}) {
    if (!needsReconnect) return card;
    return DecoratedBox(
      key: ValueKey('web-channel-attention-${platform.apiValue}'),
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.warning, width: 2),
      ),
      child: card,
    );
  }

  Widget _securityNote(BuildContext context) {
    final sentence = _text(
        context,
        'คุณเข้าสู่ระบบในหน้าของแพลตฟอร์มเอง PostDee ไม่เห็นรหัสผ่านของคุณ',
        'You sign in on the platform\'s own page. PostDee never sees your password.');
    final newTab = _text(context, 'หน้าเชื่อมต่อจะเปิดในแท็บใหม่',
        'The connection page opens in a new tab.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          key: const ValueKey('profile-social-oauth-security-note'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.verified_user_outlined,
                size: 18, color: AppTheme.textSecondary),
            const SizedBox(width: AppTheme.spaceSm),
            Expanded(
              child: PostDeeBalancedWrap(
                  child: Text(keepWordsTogether('$sentence $newTab'),
                      style: AppTheme.labelText)),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.spaceXs),
        // The button's own padding lines its words up with the note's text,
        // past the 18 px icon.
        Padding(
          padding: const EdgeInsetsDirectional.only(
              start: 18),
          child: TextButton(
            key: const ValueKey('web-channels-connect-help'),
            onPressed: () => unawaited(_showConnectHelp(context)),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.accentCyanInk,
              minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize),
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
            ),
            child: PostDeeOneLine(
                child: Text(_text(context, 'เชื่อมไม่ติด?', "Can't connect?"))),
          ),
        ),
      ],
    );
  }

  /// Three short tips for a connection that does not finish in the browser
  /// (competitor study 2026-12-22). They agree with the connect guide: the
  /// platform's page uses the account this browser is signed in to, and the
  /// page opens in a new tab.
  Future<void> _showConnectHelp(BuildContext context) =>
      showPostDeeSheet<void>(
        context: context,
        builder: (context) {
          final tips = [
            _text(
                context,
                'เข้าสู่ระบบบัญชีที่จะเชื่อมในแท็บอื่นของเบราว์เซอร์นี้ก่อน แล้วค่อยกดเชื่อมต่อ',
                'First sign in to the account you want to connect in another tab of this browser, then connect.'),
            _text(
                context,
                'ถ้าแท็บเชื่อมต่อไม่เปิด ให้อนุญาตป๊อปอัปสำหรับเว็บนี้ ถ้าเชื่อมผิดบัญชี ให้ออกจากระบบแพลตฟอร์มนั้นในเบราว์เซอร์ก่อน หรือเปิด PostDee ในหน้าต่างส่วนตัว',
                'If the connection tab does not open, allow pop-ups for this site. If the wrong account connects, sign out of that platform in your browser first, or open PostDee in a private window.'),
            _text(
                context,
                'เริ่มใหม่ในแท็บเดียว ปิดแท็บเชื่อมต่อที่ค้างไว้ แล้วกดเชื่อมต่ออีกครั้งจากหน้านี้',
                'Start again in one tab: close any connection tabs still open, then connect again from this page.'),
          ];
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              key: const ValueKey('web-channels-connect-help-sheet'),
              padding: const EdgeInsets.only(bottom: AppTheme.spaceXl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PostDeeSheetHeader(
                    title: _text(context, 'เชื่อมไม่ติด ลองทำแบบนี้',
                        "Can't connect? Try this"),
                    titleMaxLines: null,
                    closeKey: const ValueKey('web-channels-connect-help-close'),
                  ),
                  for (final (index, tip) in tips.indexed)
                    Padding(
                      key: ValueKey('web-channels-connect-help-tip-${index + 1}'),
                      padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                          AppTheme.spaceSm, AppTheme.spaceLg, AppTheme.spaceSm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: AppTheme.spaceXl,
                            child: Text('${index + 1}.',
                                style: AppTheme.bodyStrong),
                          ),
                          Expanded(
                            child: PostDeeBalancedWrap(
                                child: Text(keepWordsTogether(tip),
                                    style: AppTheme.bodyText)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
}

/// Channel cards two to a row with matching heights, or one under another.
class _ChannelGrid extends StatelessWidget {
  const _ChannelGrid({required this.twoColumns, required this.cards});

  final bool twoColumns;
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    if (!twoColumns) {
      return Column(
        key: const ValueKey('web-channels-grid'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, card) in cards.indexed) ...[
            if (index > 0) const SizedBox(height: AppTheme.spaceXl),
            card,
          ],
        ],
      );
    }
    return Column(
      key: const ValueKey('web-channels-grid'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var start = 0; start < cards.length; start += 2) ...[
          if (start > 0) const SizedBox(height: AppTheme.spaceXl),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[start]),
                const SizedBox(width: AppTheme.spaceXl),
                Expanded(
                  child: start + 1 < cards.length
                      ? cards[start + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// One channel: logo, name, the connected account, its status, what it
/// posts to, and the same actions as the phone's row.
class _ChannelCard extends StatelessWidget {
  const _ChannelCard({
    super.key,
    required this.state,
    required this.platform,
    required this.waiting,
  });

  final _ConnectedPlatformsCardState state;
  final SocialPlatform platform;

  /// The website waits for this channel's connection tab.
  final bool waiting;

  String _text(BuildContext context, String thai, String english) =>
      _connectionsText(context, thai, english);

  /// What the channel posts to, in the words of the connect guide.
  String _postsTo(BuildContext context) => switch (platform) {
        SocialPlatform.tiktok => _text(
            context, 'โพสต์วิดีโอขึ้นบัญชี TikTok', 'Posts videos to your TikTok account'),
        SocialPlatform.youtubeShorts => _text(context,
            'โพสต์ Shorts ขึ้นช่อง YouTube', 'Posts Shorts to your YouTube channel'),
        SocialPlatform.instagramReels => _text(
            context,
            'โพสต์ Reels ขึ้นบัญชีธุรกิจหรือครีเอเตอร์',
            'Posts Reels to a business or creator account'),
        SocialPlatform.facebookReels => _text(context,
            'โพสต์ Reels ลงเพจ Facebook ที่คุณดูแล', 'Posts Reels to a Facebook Page you manage'),
        SocialPlatform.threads => _text(context,
            'โพสต์วิดีโอขึ้นบัญชี Threads', 'Posts videos to your Threads account'),
        _ => platform.label,
      };

  @override
  Widget build(BuildContext context) {
    final s = state;
    final known = s._statusKnown;
    final status = s._statusFor(platform);
    final connected = status?.connected ?? false;
    final planLocked = s._planLocked(status);
    final needsReconnect = !planLocked && (status?.needsReconnect ?? false);
    final note = s._channelNote(status);
    final displayName = connected ? status?.displayName : null;
    final movedAwayAt = connected ? null : status?.movedAwayAt;
    final connectedAt = connected ? status?.connectedAt : null;
    final languageCode = postDeeLanguageCode(context);
    // A reminder channel shows in its brand's group card
    // (connections_kind_groups.dart), never here.
    final detail = connectedAt == null
        ? _postsTo(context)
        : '${_postsTo(context)} · ${_text(context, 'เชื่อมเมื่อ ${postDeeDate(connectedAt, languageCode: languageCode)}', 'Connected on ${postDeeDate(connectedAt, languageCode: languageCode)}')}';
    // A channel that can be connected here gets the dashed edge of an empty
    // slot; a status still loading keeps the plain card.
    final dashed = known && !connected;

    final content = Padding(
      padding: const EdgeInsets.all(AppTheme.spaceLg + AppTheme.spaceXs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SocialPlatformLogo(platform: platform, size: 44, flat: true),
              const SizedBox(width: AppTheme.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PostDeeBalancedWrap(child: Text(
                      platform.label,
                      style: AppTheme.uiFont(
                        fontSize: AppTheme.fontHeading,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    )),
                    if (displayName != null && displayName.isNotEmpty)
                      Text(
                        displayName,
                        key: ValueKey(
                            'web-channel-account-${platform.apiValue}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.labelText,
                      ),
                  ],
                ),
              ),
              if (known) ...[
                const SizedBox(width: AppTheme.spaceSm),
                _statusPill(context, connected, needsReconnect,
                    planLocked: planLocked),
              ],
            ],
          ),
          const SizedBox(height: AppTheme.spaceLg),
          PostDeeBalancedWrap(child: Text(keepWordsTogether(detail),
              key: ValueKey('web-channel-detail-${platform.apiValue}'),
              style: AppTheme.labelText)),
          if (note != null) ...[
            const SizedBox(height: AppTheme.spaceXs),
            PostDeeBalancedWrap(child: Text(
              keepWordsTogether(note),
              key: ValueKey(planLocked
                  ? 'profile-platform-plan-locked-note-${platform.apiValue}'
                  : 'profile-platform-reconnect-note-${platform.apiValue}'),
              style: s._channelNoteStyle(status),
            )),
          ],
          if (movedAwayAt != null) ...[
            const SizedBox(height: AppTheme.spaceXs),
            PostDeeBalancedWrap(child: Text(
              s._movedAwayText(context, movedAwayAt),
              key: ValueKey('profile-platform-moved-${platform.apiValue}'),
              style: AppTheme.captionText,
            )),
          ],
          const SizedBox(height: AppTheme.spaceLg),
          if (waiting) _waitSection(context) else _actions(context),
        ],
      ),
    );

    final radius = BorderRadius.circular(AppTheme.radiusMd);
    return Semantics(
      container: true,
      label: platform.label,
      child: CustomPaint(
        foregroundPainter: dashed
            ? _DashedOutlinePainter(color: AppTheme.track, radius: AppTheme.radiusMd)
            : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppTheme.glass,
            borderRadius: radius,
            border: dashed ? null : Border.all(color: AppTheme.border),
          ),
          child: content,
        ),
      ),
    );
  }

  Widget _statusPill(
      BuildContext context, bool connected, bool needsReconnect,
      {bool planLocked = false}) {
    final s = state;
    if (planLocked) {
      return _WebChannelPill(
        key: ValueKey('web-channel-status-${platform.apiValue}'),
        label: _text(context, 'ต้องมีแพ็กเกจ', 'Paid plan'),
        background: AppTheme.statusNeutralBackground,
        foreground: AppTheme.statusNeutralInk,
        leading: s._planLockIcon(platform, size: 14),
      );
    }
    if (connected && needsReconnect) {
      return _WebChannelPill(
        key: ValueKey('web-channel-status-${platform.apiValue}'),
        label: _text(context, 'ต้องเชื่อมต่ออีกครั้ง', 'Reconnect needed'),
        background: AppTheme.statusWaitingBackground,
        foreground: AppTheme.warning,
        leading: Icon(Icons.error_rounded,
            key: ValueKey(
                'profile-platform-reconnect-required-${platform.apiValue}'),
            size: 14,
            color: AppTheme.warning),
      );
    }
    if (connected) {
      return _WebChannelPill(
        key: ValueKey('web-channel-status-${platform.apiValue}'),
        label: _text(context, 'เชื่อมต่อแล้ว', 'Connected'),
        background: AppTheme.mint,
        foreground: AppTheme.accentCyanInk,
        leading: _ConnectedCheck(
          // A check in another set is another check.
          key: ValueKey(('profile-platform-check', s._selectedSetNumber)),
          platform: platform,
          pop: s._justConnected ==
              (setNumber: s._selectedSetNumber, platform: platform.apiValue),
          onShown: () => s._justConnected = null,
        ),
      );
    }
    return _WebChannelPill(
      key: ValueKey('web-channel-status-${platform.apiValue}'),
      label: _text(context, 'ยังไม่ได้เชื่อม', 'Not connected'),
      background: AppTheme.statusNeutralBackground,
      foreground: AppTheme.statusNeutralInk,
    );
  }

  ButtonStyle get _buttonSize => ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(
            Size(0, PostDeeWebMetrics.headerActionSize)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppTheme.spaceLg)),
      );

  /// The phone row's actions ([_ConnectedPlatformsCardState._buildAction])
  /// with the website's labels: one filled button at most.
  Widget _actions(BuildContext context) {
    final s = state;
    final status = s._statusFor(platform);
    final connected = status?.connected ?? false;
    final reconnect = s._offersReconnect(status);
    final busy = s._busyPlatform == platform.apiValue;

    if (!s._statusKnown) {
      return PostDeePressFeedback(
        child: OutlinedButton(
          key: ValueKey('profile-platform-status-unknown-${platform.apiValue}'),
          onPressed: null,
          style: _buttonSize,
          child: PostDeeBalancedWrap(child: Text(_text(context, 'รอสถานะ', 'Awaiting status'))),
        ),
      );
    }
    if (s._platformUnavailable(platform)) {
      return PostDeePressFeedback(
        child: OutlinedButton(
          key: ValueKey('profile-platform-unavailable-${platform.apiValue}'),
          onPressed: null,
          style: _buttonSize,
          child: PostDeeBalancedWrap(child: Text(s._unavailableLabel)),
        ),
      );
    }
    // A set beyond the plan takes no new account; its notice explains why.
    if (!connected && s._selectedSet?.locked == true) {
      return const SizedBox.shrink();
    }
    if (!connected && s._showsPlansInsteadOfConnect(status)) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: s._buildPlanLockedAction(platform, style: _buttonSize),
      );
    }
    if (busy &&
        connected &&
        !reconnect &&
        !s._isDisconnectConfirmationOpen &&
        !s._isFacebookPageSheetOpen) {
      return const SizedBox(
        height: PostDeeWebMetrics.headerActionSize,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (connected && !reconnect) {
      final label = _text(context, 'ตัดการเชื่อมต่อ', 'Disconnect');
      final name = status?.displayName;
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: PostDeePressFeedback(
          child: OutlinedButton(
            key: ValueKey('profile-platform-disconnect-${platform.apiValue}'),
            onPressed:
                s._actionsLocked ? null : () => s._disconnect(platform),
            style: _buttonSize.merge(OutlinedButton.styleFrom(
              foregroundColor: AppTheme.danger,
              side: BorderSide(color: AppTheme.danger.withValues(alpha: 0.35)),
            )),
            child: PostDeeBalancedWrap(child: Text(label,
                semanticsLabel:
                    '$label ${platform.label}${name == null ? '' : ' $name'}')),
          ),
        ),
      );
    }

    // Reconnecting is the ordinary connect flow; only its name differs, and
    // it names the account it replaces.
    final label = reconnect
        ? _text(context, 'เชื่อมต่อใหม่', 'Reconnect')
        : _text(context, 'เชื่อมต่อ ${platform.label}',
            'Connect ${platform.label}');
    final account = reconnect ? status?.displayName : null;
    // No spinner behind the transfer question, the Page list or the
    // website's open step; they are waiting for the seller.
    final spinning = busy &&
        !s._isTransferConfirmationOpen &&
        !s._isFacebookPageSheetOpen &&
        !s._isWebOpenSheetOpen;
    // Outlined (competitor study 2026-12-22): the sidebar's "สร้างโพสต์" is
    // the website's one filled button, so a page of channel cards does not
    // add a green button per card.
    final text = PostDeeBalancedWrap(
        child: Text(
      label,
      semanticsLabel: busy
          ? '${_text(context, 'กำลังเชื่อมต่อ', 'Connecting')} ${platform.label}'
          : '$label${reconnect ? ' ${platform.label}' : ''}${account == null || account.isEmpty ? '' : ' $account'}',
    ));
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: PostDeePressFeedback(
        child: OutlinedButton(
          key: ValueKey(reconnect
              ? 'profile-platform-reconnect-${platform.apiValue}'
              : 'profile-platform-connect-${platform.apiValue}'),
          onPressed: s._actionsLocked ? null : () => s._connect(platform),
          style: _buttonSize,
          child: spinning
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: AppTheme.spaceSm),
                  Flexible(child: text),
                ])
              : text,
        ),
      ),
    );
  }

  /// The website's wait for the connection tab, inside the card being
  /// connected: what to do there, a way to check now when no tab change was
  /// reported, and a way to stop waiting. The same controls as the phone
  /// layout's wait card ([_ConnectedPlatformsCardState._buildWebConnectWait]).
  Widget _waitSection(BuildContext context) {
    final s = state;
    final checking = s._loading || s._busyPlatform != null || s._finishingConnection;
    return Column(
      key: const ValueKey('connections-web-waiting'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, thickness: 1, color: AppTheme.borderSoft),
        const SizedBox(height: AppTheme.spaceLg),
        PostDeeBalancedWrap(child: Text(
          keepWordsTogether(_text(context, 'รอเชื่อมต่อ ${platform.label}',
              'Waiting for ${platform.label} to connect')),
          style: AppTheme.bodyStrong,
        )),
        const SizedBox(height: AppTheme.spaceXs),
        PostDeeBalancedWrap(child: Text(keepWordsTogether(connectWebReturnHint(context)),
            style: AppTheme.labelText)),
        const SizedBox(height: AppTheme.spaceMd),
        Wrap(
          spacing: AppTheme.spaceSm,
          runSpacing: AppTheme.spaceSm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PostDeePressFeedback(
              child: FilledButton(
                key: const ValueKey('connections-web-done'),
                onPressed: checking ? null : s._webConnectDone,
                style: _buttonSize,
                child: PostDeeBalancedWrap(child: Text(_text(context, 'เชื่อมต่อเสร็จแล้ว', 'Done connecting'))),
              ),
            ),
            TextButton(
              key: const ValueKey('connections-web-cancel'),
              onPressed: s._loading ? null : s._cancelWebConnect,
              style: TextButton.styleFrom(
                  minimumSize: const Size(0, PostDeeWebMetrics.headerActionSize)),
              child: PostDeeBalancedWrap(child: Text(_text(context, 'ยกเลิก', 'Cancel'))),
            ),
          ],
        ),
      ],
    );
  }
}

/// A channel's connection status as a small rounded pill.
class _WebChannelPill extends StatelessWidget {
  const _WebChannelPill({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.leading,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final leading = this.leading;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTheme.pillRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceXs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              IconTheme.merge(
                data: const IconThemeData(size: 14),
                child: leading,
              ),
              const SizedBox(width: AppTheme.spaceXs),
            ],
            Text(
              label,
              maxLines: 1,
              style: AppTheme.uiFont(
                fontSize: AppTheme.fontCaption,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A one-pixel dashed rounded outline: the edge of a channel card that is
/// not connected yet.
class _DashedOutlinePainter extends CustomPainter {
  const _DashedOutlinePainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const _dash = 6.0;
  static const _gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final outline = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, Radius.circular(radius)).deflate(0.5));
    for (final metric in outline.computeMetrics()) {
      for (var distance = 0.0; distance < metric.length;
          distance += _dash + _gap) {
        canvas.drawPath(
            metric.extractPath(
                distance, math.min(distance + _dash, metric.length)),
            paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutlinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
