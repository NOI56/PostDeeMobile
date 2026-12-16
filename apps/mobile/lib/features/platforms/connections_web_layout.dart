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
              for (final platform in connectablePlatforms)
                _ChannelCard(
                  key: ValueKey('web-channel-card-${platform.apiValue}'),
                  state: s,
                  platform: platform,
                  waiting: waitingPlatform == platform,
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
            Flexible(child: _summary(context)),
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

  Widget _securityNote(BuildContext context) {
    final sentence = _text(
        context,
        'คุณเข้าสู่ระบบในหน้าของแพลตฟอร์มเอง PostDee ไม่เห็นรหัสผ่านของคุณ',
        'You sign in on the platform\'s own page. PostDee never sees your password.');
    final newTab = _text(context, 'หน้าเชื่อมต่อจะเปิดในแท็บใหม่',
        'The connection page opens in a new tab.');
    return Row(
      key: const ValueKey('profile-social-oauth-security-note'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.verified_user_outlined,
            size: 18, color: AppTheme.textSecondary),
        const SizedBox(width: AppTheme.spaceSm),
        Expanded(
          child: PostDeeBalancedWrap(child: Text(keepWordsTogether('$sentence $newTab'),
              style: AppTheme.labelText)),
        ),
      ],
    );
  }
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
    // A reminder channel says what PostDee does for it instead
    // (connections_reminder_channels.dart).
    final reminder = status != null && status.isReminder;
    final detail = reminder
        ? s._reminderChannelDetail(status)
        : connectedAt == null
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
                if (reminder)
                  _WebChannelPill(
                    key: ValueKey('web-channel-status-${platform.apiValue}'),
                    label: _text(context, 'แจ้งเตือน', 'Reminder'),
                    background: AppTheme.mint,
                    foreground: AppTheme.accentCyanInk,
                  )
                else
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
          if (reminder) s._reminderNotificationsNote(platform),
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
    if (status != null && status.isReminder) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: s._reminderActions(platform, status, style: _buttonSize),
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
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: PostDeePressFeedback(
        child: FilledButton.icon(
          key: ValueKey(reconnect
              ? 'profile-platform-reconnect-${platform.apiValue}'
              : 'profile-platform-connect-${platform.apiValue}'),
          onPressed: s._actionsLocked ? null : () => s._connect(platform),
          style: _buttonSize,
          icon: spinning
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.link_rounded, size: 18),
          label: PostDeeBalancedWrap(child: Text(
            label,
            semanticsLabel: busy
                ? '${_text(context, 'กำลังเชื่อมต่อ', 'Connecting')} ${platform.label}'
                : '$label${reconnect ? ' ${platform.label}' : ''}${account == null || account.isEmpty ? '' : ' $account'}',
          )),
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
