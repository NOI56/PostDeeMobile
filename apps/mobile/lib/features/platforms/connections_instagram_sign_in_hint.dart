part of 'connections_screen.dart';

/// An Instagram or Threads connect attempt that ends without an account
/// (owner question 2026-12-13). Instagram's pages refuse a personal account
/// and often ask for the password again, and when the seller gives up there
/// the check finds no new account and the screen used to say nothing; a
/// refused account may also come back as a failed link. The screen cannot
/// tell which happened, so it says what usually causes it
/// ([instagramSignInHint]). The next connect or refresh clears it, like
/// [_ConnectionsYouTubeChannelHint].
extension _ConnectionsInstagramSignInHint on _ConnectedPlatformsCardState {
  /// The channel whose hint shows after a finished check of the seller's
  /// attempt on [platform]: an Instagram or Threads attempt that was not
  /// completed and left that channel unable to post, or null. Call after the
  /// new statuses are applied and known.
  ///
  /// [explicitCheck] and [shown] work like
  /// [_ConnectionsYouTubeChannelHint._youTubeChannelHintAfterCheck]: the
  /// website's check when the seller only looked back at this tab keeps the
  /// hint as it was.
  SocialPlatform? _instagramSignInHintAfterCheck(SocialPlatform? platform,
      {required bool consumed,
      required bool explicitCheck,
      required SocialPlatform? shown}) {
    if (platform == null || !signsInWithInstagram(platform)) return null;
    final missing = !consumed && !(_statusFor(platform)?.usable ?? false);
    if (!missing) return null;
    return explicitCheck || shown == platform ? platform : null;
  }

  /// Whether a failed link of the seller's attempt on [platform] shows a hint
  /// instead of the failed check: YouTube's channel hint, or this one.
  bool _hasFailedLinkHint(SocialPlatform? platform) =>
      platform == SocialPlatform.youtubeShorts ||
      (platform != null && signsInWithInstagram(platform));

  Widget _buildInstagramSignInHint(SocialPlatform platform) => PostDeeNotice(
        key: const ValueKey('connections-instagram-sign-in-hint'),
        message: keepWordsTogether(instagramSignInHint(context, platform)),
        icon: Icons.info_outline,
        color: AppTheme.warning,
      );
}
