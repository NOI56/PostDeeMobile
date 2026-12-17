part of 'connections_screen.dart';

/// What opens before a channel's connection page. Instagram and Facebook ask
/// which kind of account the seller has ([showConnectAccountTypeSheet], owner
/// pick 2026-12-16); the other channels show the connect guide
/// ([showConnectGuideSheet]). While the server offers reminder channels, a
/// kind that cannot post automatically may become one instead: no
/// connection page opens, the seller only names it
/// (connections_reminder_channels.dart). The sheet marks the kinds the
/// selected set already has (one of each kind per set, 2026-12-18).
extension _ConnectionsConnectChoice on _ConnectedPlatformsCardState {
  /// Null when the seller closed the sheet; otherwise whether Instagram
  /// connects through Facebook.
  Future<bool?> _askBeforeConnect(SocialPlatform platform,
      {required bool returnsAutomatically, required bool isWeb}) async {
    final anotherSet = (_selectedSet?.setNumber ?? 1) > 1;
    if (asksConnectAccountType(platform)) {
      final type = await showConnectAccountTypeSheet(
        context: context,
        platform: platform,
        connectsAnotherAccountSet: anotherSet,
        offersFacebookLogin: _offersFacebookLogin(platform),
        offersReminder: _reminderChannelsEnabled,
        // The free plan adds reminder channels only (owner rule 2026-12-16).
        automaticNeedsPlan: _planLockedOffersReminder(_statusFor(platform)),
        addedKinds: _addedKindNames(platform),
      );
      if (type?.reminderKind case final kind?) {
        final kindPlatform = socialPlatformFromApiValue(kind.platform);
        if (mounted && kindPlatform != null) {
          unawaited(_addReminderChannel(kindPlatform));
        }
        return null;
      }
      if (type == ConnectAccountType.plans) {
        if (mounted) unawaited(_openPlans());
        return null;
      }
      return type == null ? null : type == ConnectAccountType.throughFacebook;
    }
    final continued = await showConnectGuideSheet(
      context: context,
      platform: platform,
      returnsAutomatically: returnsAutomatically,
      opensInBrowserTab: isWeb,
      connectsAnotherAccountSet: anotherSet,
    );
    return continued ? false : null;
  }
}
