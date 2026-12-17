part of 'connections_screen.dart';

/// One channel's row on the phone's channels page: its name, the
/// connected account and why it cannot post, beside or above its action
/// (connect, reconnect, disconnect or see plans). Moved out of
/// `connections_screen.dart` unchanged (2026-12-18) to make room for the
/// Instagram and Facebook kind groups (`connections_kind_groups.dart`).
extension _ConnectionsPlatformRow on _ConnectedPlatformsCardState {
  ButtonStyle get _actionStyle => OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        minimumSize: const Size(48, 48),
        side: BorderSide(color: AppTheme.border),
      );

  Widget _buildAction(SocialPlatform platform) {
    if (!connectablePlatforms.contains(platform)) {
      return PostDeePressFeedback(child: OutlinedButton(
        key: ValueKey('profile-platform-soon-${platform.apiValue}'),
        onPressed: null,
        style: _actionStyle,
        child: PostDeeBalancedWrap(child: Text(_text('เร็วๆ นี้', 'Coming soon'))),
      ));
    }
    if (_platformUnavailable(platform)) return _unavailableAction(platform);

    final status = _statusFor(platform);
    final connected = status?.connected ?? false;
    final reconnect = _offersReconnect(status);
    final busy = _busyPlatform == platform.apiValue;
    // A set beyond the plan takes no new account; its banner explains why.
    if (!connected && _selectedSet?.locked == true) {
      return const SizedBox.shrink();
    }
    if (busy &&
        connected &&
        !reconnect &&
        !_isDisconnectConfirmationOpen &&
        !_isFacebookPageSheetOpen) {
      return const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    if (!_statusKnown) {
      return PostDeePressFeedback(child: OutlinedButton(
        key: ValueKey('profile-platform-status-unknown-${platform.apiValue}'),
        onPressed: null,
        style: _actionStyle,
        // Still loading: say the app is checking. After a failed check the
        // status stays unknown until the member refreshes.
        child: PostDeeBalancedWrap(child: Text(_loading
            ? _text('กำลังตรวจ...', 'Checking...')
            : _text('รอสถานะ', 'Awaiting status'))),
      ));
    }

    if (!connected && _showsPlansInsteadOfConnect(status)) {
      return _buildPlanLockedAction(platform);
    }

    if (connected && !reconnect) {
      return PostDeePressFeedback(child: OutlinedButton(
        key: ValueKey('profile-platform-disconnect-${platform.apiValue}'),
        onPressed: _actionsLocked ? null : () => _disconnect(platform),
        style: _actionStyle,
        child: PostDeeBalancedWrap(child: Text(_text('ตัดการเชื่อมต่อ', 'Disconnect'),
            semanticsLabel:
                '${_text('ตัดการเชื่อมต่อ', 'Disconnect')} ${platform.label}${_statusFor(platform)?.displayName == null ? '' : ' ${_statusFor(platform)!.displayName}'}')),
      ));
    }

    // Reconnecting is the ordinary connect flow; only its name differs, and
    // it names the account it replaces.
    final label = reconnect
        ? _text('เชื่อมต่อใหม่', 'Reconnect')
        : _text('เชื่อมต่อ', 'Connect');
    final account = reconnect ? status?.displayName : null;
    // No spinner behind the transfer question, the Page list or the
    // website's open step; they are waiting for the user.
    final showSpinner = busy &&
        !_isTransferConfirmationOpen &&
        !_isFacebookPageSheetOpen &&
        !_isWebOpenSheetOpen;
    final labelText = Text(
      label,
      semanticsLabel:
          '${busy ? _text('กำลังเชื่อมต่อ', 'Connecting') : label} ${platform.label}${account == null || account.isEmpty ? '' : ' $account'}',
    );
    // A plain text button (owner decision 2026-12-01: no link icon); a
    // spinner still shows while a connection is in progress.
    return _connectStyleButton(
      key: ValueKey(reconnect
          ? 'profile-platform-reconnect-${platform.apiValue}'
          : 'profile-platform-connect-${platform.apiValue}'),
      onPressed: _actionsLocked ? null : () => _connect(platform),
      label: labelText,
      showSpinner: showSpinner,
    );
  }

  /// The green Connect button: also Reconnect, and a kind group's Add
  /// (connections_kind_groups.dart).
  Widget _connectStyleButton({
    required Key key,
    required VoidCallback? onPressed,
    required Text label,
    required bool showSpinner,
  }) {
    final foreground = AppTheme.accentCyanInk;
    return PostDeePressFeedback(child: FilledButton(
      key: key,
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.sel,
        foregroundColor: foreground,
        disabledBackgroundColor: AppTheme.glassDeep,
        disabledForegroundColor: AppTheme.textMuted,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(104, 40),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: AppTheme.fontLabel,
              fontWeight: FontWeight.w600,
            ),
      ),
      // The spinner takes the label's place, so the button keeps its size;
      // the hidden label still names the action to a screen reader.
      child: Stack(alignment: Alignment.center, children: [
        Opacity(
          opacity: showSpinner ? 0 : 1,
          alwaysIncludeSemantics: true,
          child: label,
        ),
        if (showSpinner)
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: foreground,
            ),
          ),
      ]),
    ));
  }

  /// The width a row needs to show its action beside the channel without
  /// breaking a word: the longest word of the channel name (plus its check
  /// or warning), of the account name and of the reconnect note must fit
  /// next to the button. A narrower row puts the action under the name
  /// instead, so "Instagram" never becomes "Instagra / m" on a small phone
  /// with large text. [name] is the row's title when it is not the
  /// platform's name (a kind row of a group says its kind and account).
  double _sideBySideWidth(BuildContext context, SocialPlatform platform,
      SocialConnectionResult? status, {String? name}) {
    final connected = status?.connected ?? false;
    final displayName = connected ? status?.displayName : null;
    final reconnect = _offersReconnect(status);
    final scaler = MediaQuery.textScalerOf(context);
    final base = DefaultTextStyle.of(context).style;
    final direction = Directionality.of(context);
    double measure(String text, TextStyle? style, {bool longestWord = false}) {
      final painter = TextPainter(
          text: TextSpan(text: text, style: base.merge(style)),
          textDirection: direction,
          textScaler: scaler)
        ..layout();
      final width = longestWord ? painter.minIntrinsicWidth : painter.width;
      painter.dispose();
      return width;
    }

    final title = measure(
            name ?? platform.label,
            const TextStyle(
                fontSize: AppTheme.fontLabel, fontWeight: FontWeight.w700),
            longestWord: true) +
        (connected ? 6 + 16 : 0);
    final account = displayName == null || displayName.isEmpty
        ? 0.0
        : measure(displayName, const TextStyle(fontSize: AppTheme.fontCaption),
            longestWord: true);
    final noteText = _channelNote(status);
    final note = noteText != null
        ? measure(keepWordsTogether(noteText), _channelNoteStyle(status),
            longestWord: true)
        : 0.0;
    final buttonText = Theme.of(context).textTheme.labelLarge;
    // Button chrome as set in _actionStyle and the connect button below.
    final action = _platformUnavailable(platform)
        ? measure(_unavailableLabel, buttonText) + 2 * 14 + 2
        : !connected && _showsPlansInsteadOfConnect(status)
        ? measure(_seePlansLabel, buttonText) + 2 * 14 + 2 + 16 + 8
        : connected && !reconnect
        ? measure(_text('ตัดการเชื่อมต่อ', 'Disconnect'), buttonText) + 2 * 14 + 2
        : math.max(
            104.0,
            measure(
                    reconnect
                        ? _text('เชื่อมต่อใหม่', 'Reconnect')
                        : _text('เชื่อมต่อ', 'Connect'),
                    buttonText?.copyWith(
                        fontSize: AppTheme.fontLabel,
                        fontWeight: FontWeight.w600)) +
                12 + 16 + 8 + 12);
    return 30 + 12 + math.max(math.max(title, account), note) + 10 + action;
  }

  TextStyle get _reconnectNoteStyle => TextStyle(
      fontSize: AppTheme.fontCaption,
      fontWeight: FontWeight.w600,
      color: AppTheme.warning);

  /// Whether every row puts its action under the name: a narrow row, large
  /// text, or one channel (a kind of a group included) whose action would
  /// not fit beside its name. All rows share one layout, so the list stays
  /// even.
  bool _rowsStack(BuildContext context, double maxWidth) =>
      maxWidth < 280 ||
      MediaQuery.textScalerOf(context).scale(13.5) > 18 ||
      connectablePlatforms.any((other) => _showsKindGroup(other)
          ? _automaticKindRowWidths(context, other)
              .any((width) => width > maxWidth)
          : _sideBySideWidth(context, other, _statusFor(other)) > maxWidth);

  Widget _buildRow(BuildContext context, SocialPlatform platform) {
    final status = _statusFor(platform);
    final connected = status?.connected ?? false;
    // Saved through the earlier publishing service: still named, but it
    // cannot post until it is connected again.
    final planLocked = _planLocked(status);
    final needsReconnect = !planLocked && (status?.needsReconnect ?? false);
    final note = _channelNote(status);
    final displayName = connected ? status?.displayName : null;
    final movedAwayAt = connected ? null : status?.movedAwayAt;
    final identity = Row(children: [
      SocialPlatformLogo(platform: platform, size: 30),
      const SizedBox(width: 12),
      Expanded(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Flexible(
                child: PostDeeBalancedWrap(child: Text(platform.label,
                    style: TextStyle(
                        fontSize: AppTheme.fontLabel,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary)))),
            if (planLocked) ...[
              const SizedBox(width: 6),
              _planLockIcon(platform),
            ] else if (connected) ...[
              const SizedBox(width: 6),
              if (needsReconnect)
                Icon(Icons.error_rounded,
                    key: ValueKey(
                        'profile-platform-reconnect-required-${platform.apiValue}'),
                    size: 16,
                    color: AppTheme.warning)
              else
                _ConnectedCheck(
                  // A check in another set is another check.
                  key: ValueKey(('profile-platform-check', _selectedSetNumber)),
                  platform: platform,
                  pop: _justConnected ==
                      (setNumber: _selectedSetNumber, platform: platform.apiValue),
                  onShown: () => _justConnected = null,
                ),
            ],
          ]),
          if (displayName != null && displayName.isNotEmpty)
            PostDeeBalancedWrap(child: Text(displayName,
                style:
                    TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary))),
          if (note != null)
            PostDeeBalancedWrap(child: Text(
                key: ValueKey(planLocked
                    ? 'profile-platform-plan-locked-note-${platform.apiValue}'
                    : 'profile-platform-reconnect-note-${platform.apiValue}'),
                keepWordsTogether(note),
                style: _channelNoteStyle(status))),
          if (movedAwayAt != null)
            PostDeeBalancedWrap(child: Text(
                key: ValueKey('profile-platform-moved-${platform.apiValue}'),
                _movedAwayText(context, movedAwayAt),
                style: TextStyle(
                    fontSize: AppTheme.fontCaption, color: AppTheme.textMuted))),
        ],
      )),
    ]);

    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
      child: LayoutBuilder(builder: (context, constraints) {
        // All rows share one layout: when one channel needs its action
        // under the name, every row stacks, so the list stays even.
        final stacked = _rowsStack(context, constraints.maxWidth);
        if (stacked) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                identity,
                const SizedBox(height: 10),
                Align(
                    alignment: Alignment.centerRight,
                    child: _buildAction(platform)),
              ]);
        }
        return Row(children: [
          Expanded(child: identity),
          const SizedBox(width: 10),
          _buildAction(platform),
        ]);
      }),
    );
  }
}
