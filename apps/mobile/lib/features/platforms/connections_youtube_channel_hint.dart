part of 'connections_screen.dart';

/// A YouTube connect attempt that ends without an account (owner report
/// 2026-12-06). Google lets a Google account with no YouTube channel approve
/// PostDee, but there is then no channel to save, and the connection service
/// does not say why: the check finds no new account or, on paid plans, may
/// report that linking failed. The screen cannot tell a missing channel from
/// a page the seller closed, so it says what usually causes it and offers
/// YouTube's own page for creating a channel. The next connect or refresh
/// clears it, like [_ConnectedPlatformsCardState._attemptNotice].
extension _ConnectionsYouTubeChannelHint on _ConnectedPlatformsCardState {
  /// Whether the hint shows after a finished check of the seller's attempt
  /// on [platform]: a YouTube attempt that was not completed and left
  /// YouTube unable to post. Call after the new statuses are applied and
  /// known.
  ///
  /// [explicitCheck] is false for the website's check when the seller only
  /// looked back at this tab, maybe before finishing in the other one (or
  /// after making a channel there); only "Done connecting" says the seller
  /// is finished. Such a check keeps the hint as it was ([wasShown]) while
  /// YouTube still has no account.
  bool _youTubeChannelHintAfterCheck(SocialPlatform? platform,
      {required bool consumed,
      required bool explicitCheck,
      required bool wasShown}) {
    final missing = platform == SocialPlatform.youtubeShorts &&
        !consumed &&
        !(_statusFor(platform!)?.usable ?? false);
    return missing && (explicitCheck || wasShown);
  }

  Widget _buildYouTubeChannelHint() => Column(
        key: const ValueKey('connections-youtube-channel-hint'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeNotice(
            message: keepWordsTogether(_text(
                'ยังเชื่อม YouTube ไม่สำเร็จ ถ้าบัญชี Google ที่เลือกยังไม่มีช่อง YouTube ให้สร้างช่องก่อน แล้วกดเชื่อมต่ออีกครั้ง',
                'YouTube is not connected yet. If the Google account you chose has no YouTube channel, create one first, then connect again.')),
            icon: Icons.info_outline,
            color: AppTheme.warning,
          ),
          const SizedBox(height: AppTheme.spaceXs),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              key: const ValueKey('connections-youtube-create-channel'),
              onPressed: _openYouTubeChannelCreation,
              icon: const Icon(Icons.open_in_new, size: 18),
              label: PostDeeBalancedWrap(child: Text(_text('สร้างช่อง YouTube', 'Create a YouTube channel'))),
            ),
          ),
        ],
      );

  Future<void> _openYouTubeChannelCreation() async {
    if (await launchYouTubeChannelCreation()) return;
    _showMessage(_text('เปิดหน้าสร้างช่อง YouTube ไม่ได้ กรุณาลองใหม่อีกครั้ง',
        'Could not open the YouTube channel page. Please try again.'),
        about: SocialPlatform.youtubeShorts);
  }
}
