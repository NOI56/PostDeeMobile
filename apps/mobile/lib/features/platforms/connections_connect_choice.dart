part of 'connections_screen.dart';

/// What opens before a channel's connection page. Instagram and Facebook ask
/// which kind of account the seller has ([showConnectAccountTypeSheet], owner
/// pick 2026-12-16); the other channels show the connect guide
/// ([showConnectGuideSheet]).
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
      );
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
