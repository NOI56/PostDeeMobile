part of 'uploader_screen.dart';

/// Cards that offer the plans when a send or a schedule needs more than the
/// member's plan has (launch audit B9, B10): out of post credits, and
/// scheduling on a plan without it. Each card has "ดูแพ็กเกจ", which opens
/// the plans through [_UploaderPlanLock._openPaywallForPlanLockedChannel]
/// (see [_UploaderScreenState._showPendingStatus]), and a close button. It
/// never offers a top-up: credit packs are not sold (owner, 2026-11-24).
/// Business is the top plan, so its credit cards say when credits come back
/// and have a plain OK instead (release review 2026-12-10).
extension _UploaderPlanPrompts on _UploaderScreenState {
  /// Post credits [subscription] can spend now, or null when it does not
  /// say. The same reading as the send's own check.
  int? _spendablePostCredits(SubscriptionStatusResult subscription) =>
      subscription.availablePostUnits ??
      (subscription.remainingPostsThisMonth == null
          ? null
          : subscription.remainingPostsThisMonth! +
              (subscription.isPaid ? subscription.addonPostUnits : 0));

  bool _planCanSchedule(SubscriptionStatusResult subscription) =>
      subscription.canSchedule && subscription.scheduleAheadLimit != null;

  PostDeeStatusSheetData _plansSheet(
          {required String title, required String body}) =>
      PostDeeStatusSheetData(
        icon: Icons.lock_outline_rounded,
        iconColor: AppTheme.warning,
        iconTint: AppTheme.statusWaitingBackground,
        title: title,
        body: body,
        primaryLabel: _planLockedStatusPrimaryLabel,
        primaryKey: const ValueKey('uploader-plans-sheet-open'),
        secondaryKey: const ValueKey('uploader-plans-sheet-close'),
      );

  /// A Business credit card: nothing bigger to buy, so only an OK.
  PostDeeStatusSheetData _businessCreditsSheet(
          {required String title, required String body}) =>
      PostDeeStatusSheetData(
        icon: Icons.schedule_rounded,
        iconColor: AppTheme.warning,
        iconTint: AppTheme.statusWaitingBackground,
        title: title,
        body: body,
        primaryLabel: 'รับทราบ',
        secondaryLabel: null,
        primaryKey: const ValueKey('uploader-business-credits-sheet-ok'),
      );

  PostDeeStatusSheetData _scheduleNeedsPlanSheet() =>
      _plansSheet(title: scheduleNeedsPlanTitle, body: schedulePaidPlanMessage);

  /// The card for a send to [channels] channels that [subscription] cannot
  /// pay for, or null when it can, has no monthly limit (Business), does not
  /// say, or still needs the phone verified (the send asks for that itself).
  PostDeeStatusSheetData? _postCreditsSheet(
      SubscriptionStatusResult subscription, int channels) {
    if (subscription.unlimitedPosts ||
        subscription.requiresPhoneVerification ||
        subscription.basicFreeWelcome?.status ==
            FreeWelcomeStatus.phoneRequired) {
      return null;
    }
    final available = _spendablePostCredits(subscription);
    if (available == null || available >= channels) return null;
    final out = available <= 0;
    if (subscription.isBusiness) {
      return _businessCreditsSheet(
        title: out ? postCreditsOutTitle : postCreditsShortTitle,
        body: out
            ? postCreditsOutBusinessBody
            : postCreditShortageBusinessMessage,
      );
    }
    return _plansSheet(
      title: out ? postCreditsOutTitle : postCreditsShortTitle,
      body: freeWelcomePostBlockedMessage(subscription) ??
          (out && subscription.isPaid
              ? postCreditsOutPaidBody
              : postCreditShortageMessage),
    );
  }

  /// Shows [sheet] and opens the plans when "ดูแพ็กเกจ" is tapped (a
  /// Business card's OK only closes it), or the phone screen from the
  /// phone card.
  Future<void> _showPlansSheet(PostDeeStatusSheetData sheet) async {
    if (!mounted) return;
    final openPlans = await showPostDeeStatusSheet(context,
        data: sheet, localizeData: _localizeStatusSheet);
    if (openPlans != true || !mounted) return;
    if (sheet.primaryKey == _verifyPhoneSheetVerifyKey) {
      await _verifyPhoneAndReload();
    } else if (sheet.primaryLabel == _planLockedStatusPrimaryLabel) {
      await _openPaywallForPlanLockedChannel();
    }
  }

  /// Checks the plan before the send screen opens, so a send the plan
  /// cannot make shows its card at once instead of opening and closing the
  /// send screen first (launch audit B9). The saved credit count decides
  /// whether to look; a refusal is confirmed with a fresh read, because a
  /// plan bought elsewhere since then must not be refused. A free member
  /// whose phone is not verified gets the phone card here instead of the
  /// send screen's message (owner go-ahead 2026-12-21). Unknown counts,
  /// a failed read and saved upload keys (a retry the server may already
  /// have charged) leave the decision to the send itself. True when the
  /// send stops here.
  Future<bool> _stopBeforeSendForPlan(
      PlatformSchedulePlan? separatePlan, DateTime? scheduledAt) async {
    final saved = _postQuota;
    if (saved == null) return false;
    final platforms = _platformsToSend(separatePlan);
    final schedules = scheduledAt != null ||
        (separatePlan?.pendingParts(_selectedPlatforms).any(
                (part) => part.scheduledAt != null) ??
            false);
    PostDeeStatusSheetData? refusal(SubscriptionStatusResult subscription) {
      if (schedules && !_planCanSchedule(subscription)) {
        return _scheduleNeedsPlanSheet();
      }
      if (_offersPhoneVerification(subscription)) {
        return _phoneVerificationSheet();
      }
      return _activeDraftUploadedMedia == null
          ? _postCreditsSheet(
              subscription, _postCreditsCharged(subscription, platforms))
          : null;
    }

    if (refusal(saved) == null) return false;
    final SubscriptionStatusResult fresh;
    try {
      fresh = await _loadSubscription();
    } catch (_) {
      return false;
    }
    if (!mounted) return true;
    final sheet = refusal(fresh);
    if (sheet == null) {
      // The saved count was old; show the new one.
      unawaited(_loadPostQuota());
      return false;
    }
    await _showPlansSheet(sheet);
    return true;
  }

  /// The send's own credit check found [channels] channels that
  /// [subscription] cannot pay for (the saved count was missing or old).
  /// The card shows once the send screen closes. False when the credits
  /// cover them.
  bool _stopSendForPostCredits(
      SubscriptionStatusResult subscription, int channels) {
    final available = _spendablePostCredits(subscription);
    if (available == null || available >= channels) return false;
    if (!mounted) return true;
    final sheet = _postCreditsSheet(subscription, channels);
    if (sheet == null) {
      // A phone still to verify keeps its own message.
      setState(() => _errorMessage =
          freeWelcomePostBlockedMessage(subscription) ??
              postCreditShortageMessageFor(
                  business: subscription.isBusiness));
    } else {
      _pendingStatusSheet = sheet;
      _pendingInlineError = null;
      _pickVideoAfterStatus = false;
    }
    return true;
  }

  /// A send of a schedule the plan does not include, found by the send's
  /// own check: the card shows once the send screen closes.
  void _stopSendForSchedulePlan() {
    _pendingStatusSheet = _scheduleNeedsPlanSheet();
    _pendingInlineError = null;
    _pickVideoAfterStatus = false;
  }

  /// `402 POST_LIMIT_REACHED` that is not about the free welcome credits:
  /// nothing was created and no credit was used. The saved plan tells a
  /// Business member apart.
  void _setPostCreditsRefusedStatus() {
    final business = _postQuota?.isBusiness == true;
    final body = _withSeparatePartialPrefix(
        postCreditShortageMessageFor(business: business));
    _pendingStatusSheet = business
        ? _businessCreditsSheet(title: postCreditsShortTitle, body: body)
        : _plansSheet(title: postCreditsShortTitle, body: body);
    _pendingInlineError = null;
    _pickVideoAfterStatus = false;
    unawaited(_loadPostQuota());
  }
}
