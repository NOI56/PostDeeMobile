part of 'connections_screen.dart';

/// Several Instagram and Facebook kinds in one account set (owner request
/// 2026-12-17; docs/superpowers/plans/2026-12-17-ig-fb-kinds-per-account-set.md).
///
/// An account set holds one account of each kind: Instagram a professional
/// account (posted automatically) and a personal account (a reminder
/// channel); Facebook a Page (automatic), a personal profile and a group
/// (reminder channels). With nothing added a brand keeps its one row with
/// "เชื่อมต่อ". Once a kind is added the brand becomes a group: a header
/// with "เพิ่ม" while a kind is still free, and one row per added kind, the
/// automatic one with disconnect or reconnect as before, a reminder one with
/// rename and remove. Every set has the same rules. TikTok, YouTube and
/// Threads keep their one row.
extension _ConnectionsKindGroups on _ConnectedPlatformsCardState {
  /// The kinds of [brand] the selected set has added, in display order.
  List<SocialPlatform> _addedKinds(SocialPlatform brand) => [
        for (final kind in kindsOf(brand))
          if (_statusFor(kind)?.connected ?? false) kind,
      ];

  /// Whether [brand] shows as a group: Instagram or Facebook with a kind
  /// added, while reminder channels are offered or one is saved. Otherwise
  /// the brand keeps its one row, so a server without reminder channels
  /// shows the channels page exactly as before.
  bool _showsKindGroup(SocialPlatform brand) {
    if (!_statusKnown || kindsOf(brand).length < 2) return false;
    final added = _addedKinds(brand);
    return added.isNotEmpty &&
        (_reminderChannelsEnabled || added.any((kind) => kind.isReminder));
  }

  /// Whether a kind of [brand] can still be added to the selected set: the
  /// automatic kind while it is free (for the free plan it leads to the
  /// plans), a reminder kind while it is free and the server offers
  /// reminder channels. A set beyond the plan takes no new account.
  bool _canAddKind(SocialPlatform brand) {
    if (!_statusKnown || _selectedSet?.locked == true) return false;
    return kindsOf(brand).any((kind) {
      final status = _statusFor(kind);
      if (status?.connected ?? false) return false;
      return kind.isReminder
          ? _reminderChannelsEnabled
          : !_showsPlansInsteadOfConnect(status);
    });
  }

  /// The kinds of [brand] the account type sheet shows as added, with their
  /// account names: every added kind but an automatic account to be
  /// connected again, since Reconnect goes through the same sheet.
  Map<SocialPlatform, String?> _addedKindNames(SocialPlatform brand) => {
        for (final kind in _addedKinds(brand))
          if (kind.isReminder || !_offersReconnect(_statusFor(kind)))
            kind: _statusFor(kind)?.displayName,
      };

  /// The brand's name over its group: Instagram or Facebook.
  String _brandName(SocialPlatform brand) => switch (brand) {
        SocialPlatform.instagramReels => 'Instagram',
        SocialPlatform.facebookReels => 'Facebook',
        _ => brand.label,
      };

  /// A kind in a word or two, as the account type sheet names it.
  String _kindWord(SocialPlatform kind) => switch (kind) {
        SocialPlatform.instagramReels => _text('มืออาชีพ', 'Professional'),
        SocialPlatform.instagramPersonal => _text('ส่วนตัว', 'Personal'),
        SocialPlatform.facebookReels => _text('เพจ', 'Page'),
        SocialPlatform.facebookProfile =>
          _text('โปรไฟล์ส่วนตัว', 'Personal profile'),
        SocialPlatform.facebookGroup => _text('กลุ่ม', 'Group'),
        _ => kind.label,
      };

  /// A kind row's title: the kind and its account, for example
  /// "มืออาชีพ · @shop" or "กลุ่ม · แม่ค้าออนไลน์". A reminder channel still
  /// named after its kind (the name it starts with) shows the kind alone, and
  /// a name that starts with the kind word shows the name alone.
  String _kindRowTitle(SocialPlatform kind, SocialConnectionResult status) {
    final word = keepAccountTypeWords(_kindWord(kind));
    final name = status.displayName?.trim() ?? '';
    if (name.isEmpty) return word;
    final repeats = kind.isReminder &&
        {
          kind.localizedLabel(postDeeLanguageCode(context)),
          kind.localizedLabel('th'),
          kind.localizedLabel('en'),
        }.any((label) => reminderNameRepeats(name, label));
    if (repeats) return word;
    // A name that already starts with the kind ("กลุ่มแม่ค้า") reads on its
    // own; "กลุ่ม · กลุ่มแม่ค้า" would say the kind twice.
    final kindWord = _kindWord(kind).toLowerCase();
    if (kind.isReminder && name.toLowerCase().startsWith(kindWord)) {
      return name;
    }
    return '$word · $name';
  }

  TextStyle get _kindTitleStyle => TextStyle(
      fontSize: AppTheme.fontLabel,
      fontWeight: FontWeight.w700,
      color: AppTheme.textPrimary);

  /// The widths the automatic kind rows of [brand]'s group need to show
  /// their action beside the title ([_sideBySideWidth]).
  Iterable<double> _automaticKindRowWidths(
          BuildContext context, SocialPlatform brand) =>
      [
        for (final kind in _addedKinds(brand))
          if (!kind.isReminder)
            _sideBySideWidth(context, kind, _statusFor(kind),
                name: _kindRowTitle(kind, _statusFor(kind)!)),
      ];

  /// "เพิ่ม": the account type sheet with the kinds already added marked.
  /// A connection it begins spins here; one that replaces a connected
  /// account spins on that account's row.
  Widget _buildAddKindAction(SocialPlatform brand) {
    final label = _text('เพิ่ม', 'Add');
    final busy = _busyPlatform == brand.apiValue &&
        !(_statusFor(brand)?.connected ?? false);
    return _connectStyleButton(
      key: ValueKey('profile-platform-add-${brand.apiValue}'),
      onPressed: _actionsLocked ? null : () => _connect(brand),
      label: Text(label,
          semanticsLabel:
              '${busy ? _text('กำลังเชื่อมต่อ', 'Connecting') : label} ${_brandName(brand)}'),
      showSpinner: busy &&
          !_isTransferConfirmationOpen &&
          !_isFacebookPageSheetOpen &&
          !_isWebOpenSheetOpen,
    );
  }

  /// Whether [brand]'s group offers the plans instead of "เพิ่ม": nothing
  /// can be added and its free automatic kind needs a paid plan (reminder
  /// channels off), as the brand's own row would.
  bool _kindGroupOffersPlans(SocialPlatform brand) {
    if (_canAddKind(brand) || _selectedSet?.locked == true) return false;
    final automatic = _statusFor(brand);
    return !(automatic?.connected ?? false) &&
        _showsPlansInsteadOfConnect(automatic);
  }

  /// The header's action: "เพิ่ม" while a kind is free, else the plans
  /// ([_kindGroupOffersPlans]), else nothing.
  Widget? _kindGroupAction(SocialPlatform brand) => _canAddKind(brand)
      ? _buildAddKindAction(brand)
      : _kindGroupOffersPlans(brand)
          ? _buildPlanLockedAction(brand)
          : null;

  /// The phone's group of [brand]: the brand with "เพิ่ม", then one row per
  /// added kind under it.
  Widget _buildKindGroup(BuildContext context, SocialPlatform brand) {
    final added = _addedKinds(brand);
    final action = _kindGroupAction(brand);
    return Padding(
      key: ValueKey('profile-platform-group-${brand.apiValue}'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
      child: LayoutBuilder(builder: (context, constraints) {
        final stacked = _rowsStack(context, constraints.maxWidth);
        final name = Row(children: [
          SocialPlatformLogo(platform: brand, size: 30),
          const SizedBox(width: 12),
          Expanded(
              child: PostDeeBalancedWrap(
                  child: Text(_brandName(brand), style: _kindTitleStyle))),
        ]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (action == null)
              name
            else if (stacked) ...[
              name,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: action),
            ] else
              Row(children: [
                Expanded(child: name),
                const SizedBox(width: 10),
                action,
              ]),
            for (final kind in added) ...[
              const SizedBox(height: AppTheme.spaceMd),
              Padding(
                padding:
                    const EdgeInsetsDirectional.only(start: _kindRowIndent),
                child: Divider(
                    height: 1, thickness: 1, color: AppTheme.borderSoft),
              ),
              const SizedBox(height: AppTheme.spaceMd),
              Padding(
                padding:
                    const EdgeInsetsDirectional.only(start: _kindRowIndent),
                child: kind.isReminder
                    ? _buildReminderKindRow(kind, _statusFor(kind)!)
                    : _buildAutomaticKindRow(kind, _statusFor(kind)!,
                        stacked: stacked),
              ),
            ],
          ],
        );
      }),
    );
  }

  /// The automatic kind's row in its group: "มืออาชีพ · @shop" with its
  /// check (or why it cannot post) and disconnect or reconnect, as the
  /// brand's own row had.
  Widget _buildAutomaticKindRow(
      SocialPlatform kind, SocialConnectionResult status,
      {required bool stacked}) {
    final planLocked = _planLocked(status);
    final needsReconnect = !planLocked && status.needsReconnect;
    final note = _channelNote(status);
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Flexible(
              child: PostDeeBalancedWrap(
                  child: Text(_kindRowTitle(kind, status),
                      key: ValueKey('profile-platform-kind-title-${kind.apiValue}'),
                      style: _kindTitleStyle))),
          const SizedBox(width: 6),
          if (planLocked)
            _planLockIcon(kind)
          else if (needsReconnect)
            Icon(Icons.error_rounded,
                key: ValueKey(
                    'profile-platform-reconnect-required-${kind.apiValue}'),
                size: 16,
                color: AppTheme.warning)
          else
            _ConnectedCheck(
              // A check in another set is another check.
              key: ValueKey(('profile-platform-check', _selectedSetNumber)),
              platform: kind,
              pop: _justConnected ==
                  (setNumber: _selectedSetNumber, platform: kind.apiValue),
              onShown: () => _justConnected = null,
            ),
        ]),
        if (note != null)
          PostDeeBalancedWrap(
              child: Text(
                  key: ValueKey(planLocked
                      ? 'profile-platform-plan-locked-note-${kind.apiValue}'
                      : 'profile-platform-reconnect-note-${kind.apiValue}'),
                  keepWordsTogether(note),
                  style: _channelNoteStyle(status))),
      ],
    );
    final action = _buildAction(kind);
    return KeyedSubtree(
      key: ValueKey('profile-platform-kind-row-${kind.apiValue}'),
      child: stacked
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              identity,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: action),
            ])
          : Row(children: [
              Expanded(child: identity),
              const SizedBox(width: 10),
              action,
            ]),
    );
  }

  /// A reminder kind's row in its group: "ส่วนตัว · name", what PostDee
  /// does for it, and rename / remove under them.
  Widget _buildReminderKindRow(
          SocialPlatform kind, SocialConnectionResult status) =>
      Column(
        key: ValueKey('reminder-channel-row-${kind.apiValue}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeBalancedWrap(
              child: Text(_kindRowTitle(kind, status),
                  key: ValueKey('reminder-channel-title-${kind.apiValue}'),
                  style: _kindTitleStyle)),
          PostDeeBalancedWrap(
              child: Text(
                  key: ValueKey('reminder-channel-detail-${kind.apiValue}'),
                  keepWordsTogether(_reminderDoesText),
                  style: _reminderDetailStyle)),
          _reminderNotificationsNote(kind),
          const SizedBox(height: 10),
          Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _reminderActions(kind, status)),
        ],
      );
}

/// How far a group's kind rows sit in: under the brand's name, past its
/// 30 dp logo and the 12 dp gap.
const double _kindRowIndent = 42;

/// The website's card for a brand shown as a group
/// ([_ConnectionsKindGroups._showsKindGroup]): the brand, one section per
/// added kind with its status, what it does and its actions, then "เพิ่ม"
/// while a kind is free. It reads the screen's state and calls its methods,
/// as the other channel cards do.
class _WebKindGroupCard extends StatelessWidget {
  const _WebKindGroupCard({
    super.key,
    required this.state,
    required this.brand,
    required this.waiting,
  });

  final _ConnectedPlatformsCardState state;
  final SocialPlatform brand;

  /// The website waits for the connection tab of the brand's automatic
  /// kind (added from here, or connected again).
  final bool waiting;

  String _text(BuildContext context, String thai, String english) =>
      _connectionsText(context, thai, english);

  @override
  Widget build(BuildContext context) {
    final s = state;
    // The brand's own card: its posts-to words, status pill, actions and
    // the wait for the connection tab serve the automatic kind here.
    final automatic = _ChannelCard(state: s, platform: brand, waiting: waiting);
    final added = s._addedKinds(brand);
    final action = waiting ? null : _action(context, automatic);
    final content = Padding(
      padding: const EdgeInsets.all(AppTheme.spaceLg + AppTheme.spaceXs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            SocialPlatformLogo(platform: brand, size: 44, flat: true),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: PostDeeBalancedWrap(
                  child: Text(
                s._brandName(brand),
                style: AppTheme.uiFont(
                  fontSize: AppTheme.fontHeading,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              )),
            ),
          ]),
          for (final kind in added) ...[
            const SizedBox(height: AppTheme.spaceLg),
            Divider(height: 1, thickness: 1, color: AppTheme.borderSoft),
            const SizedBox(height: AppTheme.spaceLg),
            _kindSection(context, kind, automatic),
          ],
          if (waiting) ...[
            const SizedBox(height: AppTheme.spaceLg),
            automatic._waitSection(context),
          ] else if (action != null) ...[
            const SizedBox(height: AppTheme.spaceLg),
            action,
          ],
        ],
      ),
    );
    return Semantics(
      container: true,
      label: s._brandName(brand),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(color: AppTheme.border),
        ),
        child: content,
      ),
    );
  }

  /// "เพิ่ม" while a kind is free, else the plans for an automatic kind
  /// the plan does not include, else nothing.
  Widget? _action(BuildContext context, _ChannelCard automatic) {
    final s = state;
    if (s._kindGroupOffersPlans(brand)) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: s._buildPlanLockedAction(brand, style: automatic._buttonSize),
      );
    }
    if (!s._canAddKind(brand)) return null;
    final label = _text(context, 'เพิ่ม', 'Add');
    final busy = s._busyPlatform == brand.apiValue &&
        !(s._statusFor(brand)?.connected ?? false);
    final spinning = busy &&
        !s._isTransferConfirmationOpen &&
        !s._isFacebookPageSheetOpen &&
        !s._isWebOpenSheetOpen;
    final key = ValueKey('profile-platform-add-${brand.apiValue}');
    final onPressed = s._actionsLocked ? null : () => s._connect(brand);
    final labelText = PostDeeBalancedWrap(
        child: Text(label, semanticsLabel: '$label ${s._brandName(brand)}'));
    // The website's sidebar already holds the page's one filled button, so
    // the card's Add is outlined there; the phone keeps its filled Add.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: s.widget.webLayout
          ? PostDeePressFeedback(
              child: OutlinedButton(
                key: key,
                onPressed: onPressed,
                style: automatic._buttonSize,
                child: spinning
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : labelText,
              ),
            )
          : PostDeePressFeedback(
              child: FilledButton(
                key: key,
                onPressed: onPressed,
                style: automatic._buttonSize,
                child: spinning
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : labelText,
              ),
            ),
    );
  }

  /// One added kind: its title and status, what it does, why it cannot
  /// post (if so) and its actions.
  Widget _kindSection(
      BuildContext context, SocialPlatform kind, _ChannelCard automatic) {
    final s = state;
    final status = s._statusFor(kind)!;
    final reminder = kind.isReminder;
    final planLocked = !reminder && s._planLocked(status);
    final needsReconnect = !reminder && !planLocked && status.needsReconnect;
    final note = reminder ? null : s._channelNote(status);
    final connectedAt = reminder ? null : status.connectedAt;
    final languageCode = postDeeLanguageCode(context);
    final detail = reminder
        ? s._reminderDoesText
        : connectedAt == null
            ? automatic._postsTo(context)
            : '${automatic._postsTo(context)} · ${_text(context, 'เชื่อมเมื่อ ${postDeeDate(connectedAt, languageCode: languageCode)}', 'Connected on ${postDeeDate(connectedAt, languageCode: languageCode)}')}';
    return Column(
      key: ValueKey('web-channel-kind-${kind.apiValue}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: PostDeeBalancedWrap(
                child: Text(
              s._kindRowTitle(kind, status),
              key: ValueKey('web-channel-account-${kind.apiValue}'),
              style: AppTheme.bodyStrong,
            )),
          ),
          const SizedBox(width: AppTheme.spaceSm),
          if (reminder)
            _WebChannelPill(
              key: ValueKey('web-channel-status-${kind.apiValue}'),
              label: _text(context, 'แจ้งเตือน', 'Reminder'),
              background: AppTheme.mint,
              foreground: AppTheme.accentCyanInk,
            )
          else
            automatic._statusPill(context, true, needsReconnect,
                planLocked: planLocked),
        ]),
        const SizedBox(height: AppTheme.spaceXs),
        PostDeeBalancedWrap(
            child: Text(keepWordsTogether(detail),
                key: ValueKey('web-channel-detail-${kind.apiValue}'),
                style: AppTheme.labelText)),
        if (note != null) ...[
          const SizedBox(height: AppTheme.spaceXs),
          PostDeeBalancedWrap(
              child: Text(
            keepWordsTogether(note),
            key: ValueKey(planLocked
                ? 'profile-platform-plan-locked-note-${kind.apiValue}'
                : 'profile-platform-reconnect-note-${kind.apiValue}'),
            style: s._channelNoteStyle(status),
          )),
        ],
        if (reminder) s._reminderNotificationsNote(kind),
        const SizedBox(height: AppTheme.spaceMd),
        if (reminder)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: s._reminderActions(kind, status,
                style: automatic._buttonSize),
          )
        else
          automatic._actions(context),
      ],
    );
  }
}
