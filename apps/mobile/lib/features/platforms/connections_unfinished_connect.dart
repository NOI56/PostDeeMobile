part of 'connections_screen.dart';

/// A TikTok or Facebook connect attempt that ends without an account
/// (notification audit 2026-12-22). YouTube, Instagram and Threads have
/// their own hints with a likely cause; for the others the screen used to
/// say nothing when the seller gave up, and hid every channel behind "could
/// not check your channels" when linking failed. Neither page says why, so
/// this says only what happened and what to press. Shown as
/// [_ConnectedPlatformsCardState._attemptNotice]; the next connect or
/// refresh clears it.
extension _ConnectionsUnfinishedConnect on _ConnectedPlatformsCardState {
  String _unfinishedConnectNotice(SocialPlatform platform) => _text(
      'ยังไม่ได้เชื่อม ${platform.label} กดเชื่อมต่อเพื่อลองอีกครั้ง',
      '${platform.label} is not connected yet. Press Connect to try again.');

  String _failedConnectNotice(SocialPlatform platform) => _text(
      'เชื่อม ${platform.label} ไม่สำเร็จ กดเชื่อมต่อเพื่อลองอีกครั้ง',
      'Could not connect ${platform.label}. Press Connect to try again.');

  /// The notice after a finished check of the seller's attempt on
  /// [platform], or null when it was completed, the channel can post, or the
  /// channel has its own hint. Call after the new statuses are applied.
  ///
  /// [explicitCheck] works like
  /// [_ConnectionsYouTubeChannelHint._youTubeChannelHintAfterCheck]: the
  /// website's check when the seller only looked back at this tab keeps the
  /// notice that was [shown] and never adds one.
  String? _unfinishedConnectNoticeAfterCheck(SocialPlatform platform,
      {required bool consumed,
      required bool explicitCheck,
      required String? shown}) {
    if (_hasFailedLinkHint(platform) ||
        consumed ||
        (_statusFor(platform)?.usable ?? false)) {
      return null;
    }
    final notice = _unfinishedConnectNotice(platform);
    if (explicitCheck || shown == notice) return notice;
    final failed = _failedConnectNotice(platform);
    return shown == failed ? failed : null;
  }
}
