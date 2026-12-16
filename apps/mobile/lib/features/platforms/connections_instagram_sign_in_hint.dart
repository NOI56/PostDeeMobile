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

  /// Whether the account type sheet and this hint offer Instagram's sign-in
  /// through Facebook: only where the server says it can (2026-12-16).
  bool _offersFacebookLogin(SocialPlatform platform) =>
      platform == SocialPlatform.instagramReels &&
      (_statusFor(platform)?.facebookLoginAvailable ?? false);

  Widget _buildInstagramSignInHint(SocialPlatform platform) {
    final throughFacebook = platform == SocialPlatform.instagramReels &&
        _lastAttemptThroughFacebook;
    final message = [
      throughFacebook
          ? instagramFacebookSignInHint(context)
          : instagramSignInHint(context, platform),
      // The website is the computer this line points to.
      if (!PostDeeLayout.isWeb) connectOnComputerHint(context),
    ].join('\n');
    final notice = PostDeeNotice(
      key: const ValueKey('connections-instagram-sign-in-hint'),
      message: keepWordsTogether(message),
      icon: Icons.info_outline,
      color: AppTheme.warning,
    );
    // Threads has no professional-account step, so only Instagram gets the
    // check (owner pick 2026-12-14), and only Instagram has a second way in.
    if (platform != SocialPlatform.instagramReels) return notice;
    Widget action(String key, String label, VoidCallback onPressed) =>
        TextButton(
          key: ValueKey(key),
          onPressed: onPressed,
          child: PostDeeBalancedWrap(child: Text(keepWordsTogether(label))),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        notice,
        const SizedBox(height: AppTheme.spaceXs),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppTheme.spaceXs,
          children: [
            if (throughFacebook)
              action(
                  'connections-instagram-own-login',
                  instagramOwnLoginLabel(context),
                  () => unawaited(_connect(SocialPlatform.instagramReels,
                      throughFacebook: false)))
            else if (_offersFacebookLogin(platform))
              action(
                  'connections-instagram-facebook-login',
                  instagramFacebookLoginLabel(context),
                  () => unawaited(_connect(SocialPlatform.instagramReels,
                      throughFacebook: true))),
            action(
                'connections-instagram-pro-check',
                _text('ดูวิธีเปลี่ยนเป็นบัญชีมืออาชีพ',
                    'How to switch to a professional account'),
                _openInstagramProAccountGuide),
          ],
        ),
      ],
    );
  }

  /// The professional-account check; connecting from there starts a new
  /// Instagram connect with Instagram's own sign-in. The check already
  /// settled the account type, so the account type sheet does not open
  /// again (2026-12-16).
  Future<void> _openInstagramProAccountGuide() async {
    final connect = await showInstagramProAccountGuide(context);
    if (!connect || !mounted) return;
    // A check that finished while the sheet was open may have connected it.
    if (_statusFor(SocialPlatform.instagramReels)?.usable ?? false) return;
    await _connect(SocialPlatform.instagramReels, throughFacebook: false);
  }
}
