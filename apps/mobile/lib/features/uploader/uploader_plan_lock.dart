part of 'uploader_screen.dart';

/// The primary action of the "this channel needs a paid plan" status sheet.
/// [_UploaderScreenState._showPendingStatus] opens the plans when it is
/// tapped.
const _planLockedStatusPrimaryLabel = 'ดูแพ็กเกจ';

/// Platforms the member's plan does not include (`planLocked`, sent only
/// while the free plan posts through its own service, 2026-12-01+). They are
/// never selectable: [_UploaderAccountSets._applyLoadedConnections] leaves
/// them out of the connected channels, the channels step lists them as
/// locked rows that open the plans, and channel presets skip them. Without
/// the field nothing here changes the step.
extension _UploaderPlanLock on _UploaderScreenState {
  /// The locked platforms of the set this post goes to, in the app's channel
  /// order. The lock is the member's plan, so the primary list counts too.
  Set<SocialPlatform> get _planLockedPlatforms {
    if (_isLoadingConnections || _connectionsErrorMessage != null) {
      return const {};
    }
    final locked = <SocialPlatform>{};
    for (final result in [
      ..._loadedConnections,
      ...?_postAccountSet?.connections,
    ]) {
      if (!result.planLocked) continue;
      final platform = _platformFromApiValue(result.platform);
      if (platform != null && connectablePlatforms.contains(platform)) {
        locked.add(platform);
      }
    }
    return locked;
  }

  List<SocialPlatform> get _planLockedPlatformList => [
        for (final platform in connectablePlatforms)
          if (_planLockedPlatforms.contains(platform)) platform,
      ];

  /// A locked row was tapped, or the post was refused for a locked channel:
  /// open the plans, then read what the plan allows now.
  Future<void> _openPaywallForPlanLockedChannel() async {
    final openPaywall = widget.openPaywall;
    if (openPaywall != null) {
      await openPaywall(context);
    } else {
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(
          builder: (_) =>
              PaywallScreen(loadSubscription: widget.loadSubscription)));
    }
    if (!mounted) return;
    unawaited(_loadConnections());
    unawaited(_loadPostQuota());
    unawaited(_loadCaptionQuota());
  }

  /// `403 PLAN_PLATFORM_NOT_INCLUDED`: nothing was created and no credit
  /// was used. The status sheet offers the plans, and the channels are read
  /// again so the locked ones show as locked. A `402 POST_LIMIT_REACHED`
  /// that names Basic's welcome credits (used up, expired, or the number
  /// already had them) offers the plans the same way, with its own reason.
  void _setPlanPlatformRefusedStatus([ApiException? error]) {
    _setUploadStatus(error != null && isFreeWelcomeRefusal(error)
        ? freeWelcomeBlockedMessage(error.freeWelcomeStatus)!
        : planPlatformNotIncludedMessage);
    if (error != null && isFreeWelcomeRefusal(error)) {
      unawaited(_loadPostQuota());
    }
    final data = _pendingStatusSheet;
    if (data != null) {
      _pendingStatusSheet = PostDeeStatusSheetData(
        icon: Icons.lock_outline_rounded,
        iconColor: data.iconColor,
        iconTint: data.iconTint,
        title: data.title,
        body: data.body,
        primaryLabel: _planLockedStatusPrimaryLabel,
        secondaryLabel: 'กลับไปตรวจสอบ',
      );
    }
    unawaited(_loadConnections());
  }
}
