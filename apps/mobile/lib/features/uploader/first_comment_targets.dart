import '../../core/network/postdee_api_client.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';

// Where a post's first comment goes (round 2, 2026-12-17).
//
// Round 1 gave the first comment to reminder channels only: the seller
// pastes it under the post by hand. Since round 2 an automatic Instagram
// professional account or Facebook Page also takes it when its connection
// says `firstCommentEnabled` (the server posts those channels through the
// provider that adds the comment right after the Reel goes up). Older
// servers never say so, so they are never sent one. The note to self stays
// with reminder channels.

/// The automatic platforms whose posts can carry a first comment.
const automaticFirstCommentBrands = {
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
};

/// The automatic Instagram and Facebook channels among [selected] whose
/// connection ([connectionFor]) says PostDee posts their first comment.
/// Pass the result to [PlatformPublishSettings.toApiJson].
Set<SocialPlatform> automaticFirstCommentPlatforms(
  Iterable<SocialPlatform> selected,
  SocialConnectionResult? Function(SocialPlatform platform) connectionFor,
) =>
    {
      for (final platform in selected)
        if (automaticFirstCommentBrands.contains(platform) &&
            (connectionFor(platform)?.connected ?? false) &&
            (connectionFor(platform)?.firstCommentEnabled ?? false))
          platform,
    };

/// Which kinds of chosen channel take the post's first comment. The caption
/// step and review word the comment by it: a card title only for reminder
/// channels alone, and the note to self only with a reminder channel.
enum FirstCommentTargets {
  /// Only reminder channels: the seller pastes it by hand (round 1).
  reminder,

  /// Only automatic Instagram or Facebook channels: PostDee posts it.
  automatic,

  /// Both kinds.
  both;

  /// Whether the note to self goes with the post: only reminder channels
  /// take it.
  bool get takesNote => this != automatic;

  /// The targets of a choice of [selected] channels, where [automatic] is
  /// [automaticFirstCommentPlatforms]' answer. Null when no chosen channel
  /// takes a first comment.
  static FirstCommentTargets? of(Iterable<SocialPlatform> selected,
      {required Set<SocialPlatform> automatic}) {
    final reminder = selected.any((platform) => platform.isReminder);
    final posted = selected.any((platform) =>
        automaticFirstCommentBrands.contains(platform) &&
        automatic.contains(platform));
    if (reminder && posted) return both;
    if (reminder) return FirstCommentTargets.reminder;
    if (posted) return FirstCommentTargets.automatic;
    return null;
  }
}
