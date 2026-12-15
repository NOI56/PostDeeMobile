part of 'uploader_screen.dart';

// Every post goes out public (owner decision 2026-12-15): YouTube is public,
// Facebook publishes on the Page, and TikTok posts directly whenever the
// server offers Direct Post, so the seller is never asked for a draft or a
// private post. The settings of the post being written, and of each part of
// a clip set still to be sent, follow that rule after every state change
// ([_UploaderScreenState.setState]), whatever an older remembered setting,
// channel preset, restored draft or "post again" asked for. Kept out of
// uploader_screen.dart so that file does not grow.

extension _UploaderPublicPosting on _UploaderScreenState {
  /// Fails closed: a connected TikTok account without the server's explicit
  /// `directPostEnabled: true` cannot use Direct Post.
  bool get _tikTokDirectPostAvailable =>
      _connectionDetails[SocialPlatform.tiktok]?.directPostEnabled ?? false;

  /// Whether a TikTok inbox draft keeps the caption; review says when not.
  bool get _tikTokDraftCaptionIncluded =>
      _connectionDetails[SocialPlatform.tiktok]?.inboxDraftCaptionIncluded ??
      true;

  /// The current seller's connections are loaded and include TikTok.
  bool get _tikTokConnectionKnown =>
      !_isLoadingConnections &&
      _connectionsErrorMessage == null &&
      _connectionsOwnerUserId ==
          PostDeeAuthSessionStore.instance.session.stableUserId &&
      _connectionDetails.containsKey(SocialPlatform.tiktok);

  bool get _tikTokDirectPostKnownOpen =>
      _tikTokConnectionKnown && _tikTokDirectPostAvailable;

  bool get _tikTokDirectPostKnownClosed =>
      _tikTokConnectionKnown && !_tikTokDirectPostAvailable;

  /// Applies the public-posting rule, and moves a Direct Post choice back
  /// to the TikTok draft while connections say Direct Post is closed.
  void _applyPublicPosting() {
    final directOpen = _tikTokDirectPostKnownOpen;
    final next =
        _platformSettings.withPublicPosting(tikTokDirectPost: directOpen);
    if (!identical(next, _platformSettings)) {
      final toDirect = next.tiktokPublishMode != _platformSettings.tiktokPublishMode;
      _platformSettings = next;
      if (toDirect) _clearTikTokFreshness();
    }
    final composer = _clipCaptionComposer;
    if (composer != null) {
      for (final item in composer.group.items.where(composer.editable)) {
        final settings = composer.settings[item.draftId];
        if (settings == null) continue;
        final public = settings.withPublicPosting(tikTokDirectPost: directOpen);
        if (!identical(public, settings)) {
          composer.settings[item.draftId] = public;
        }
      }
    }
    _switchClosedTikTokDirectPost();
  }

  void _switchClosedTikTokDirectPost() {
    if (!_tikTokDirectPostKnownClosed) return;
    var switched = false;
    if (_platformSettings.tiktokPublishMode == TikTokPublishMode.directPost) {
      _platformSettings = _platformSettings.copyWith(
          tiktokPublishMode: TikTokPublishMode.inboxDraft);
      _clearTikTokFreshness();
      switched = true;
    }
    final composer = _clipCaptionComposer;
    if (composer != null) {
      for (final item in composer.group.items.where(composer.editable)) {
        final settings = composer.settings[item.draftId];
        if (settings?.tiktokPublishMode != TikTokPublishMode.directPost) {
          continue;
        }
        composer.settings[item.draftId] = settings!.copyWith(
            tiktokPublishMode: TikTokPublishMode.inboxDraft,
            tiktokMusicUsageConfirmed: false,
            tiktokBrandedContentPolicyConfirmed: false,
            tiktokCreatorInfoRevision: null,
            tiktokVideoDurationSeconds: null);
        switched = true;
      }
    }
    if (switched) _tikTokDirectPostSwitched = true;
  }

  Map<SocialPlatform, String> get _tikTokDirectPostNotes => {
        if (_tikTokDirectPostSwitched && !_tikTokDirectPostAvailable)
          SocialPlatform.tiktok: tikTokDirectPostSwitchedMessage,
      };
}
