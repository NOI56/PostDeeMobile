import '../../core/network/postdee_api_client.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import 'platform_publish_settings.dart';

// Where a post's first comment goes (round 2 and round 3, 2026-12-17).
//
// Round 1 gave the first comment to reminder channels only: the seller
// pastes it under the post by hand. Since round 2 an automatic Instagram
// professional account or Facebook Page also takes it when its connection
// says `firstCommentEnabled` (the server posts those channels through the
// provider that adds the comment right after the post goes up). Round 3
// adds TikTok, YouTube Shorts and Threads on the same terms, with two more
// conditions from the post's own settings: TikTok only as a Direct Post
// that allows comments, YouTube only when the clip is not made for kids.
// TikTok and Threads also take shorter comments (150 and 500), so the
// field's limit is the smallest of the channels that take it. Older
// servers never say `firstCommentEnabled`, so they are never sent one. The
// note to self stays with reminder channels.

/// The automatic platforms whose posts can carry a first comment.
const automaticFirstCommentBrands = {
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.threads,
};

/// The longest first comment TikTok takes, counted like
/// [firstCommentMaxLength].
const tikTokFirstCommentMaxLength = 150;

/// The longest first comment Threads takes, counted like
/// [firstCommentMaxLength].
const threadsFirstCommentMaxLength = 500;

/// Why a send stops while the first comment is longer than TikTok takes.
/// Kept in Thai like the composer's other messages and localized where it
/// is shown.
const tikTokFirstCommentTooLongMessage =
    'คอมเมนต์แรกสำหรับ TikTok ยาวได้ไม่เกิน 150 ตัวอักษร';
const tikTokFirstCommentTooLongEnglishMessage =
    'A first comment for TikTok can be at most 150 characters.';

/// Why a send stops while the first comment is longer than Threads takes.
const threadsFirstCommentTooLongMessage =
    'คอมเมนต์แรกสำหรับ Threads ยาวได้ไม่เกิน 500 ตัวอักษร';
const threadsFirstCommentTooLongEnglishMessage =
    'A first comment for Threads can be at most 500 characters.';

/// Whether [settings] let an automatic [platform] take the first comment:
/// TikTok only as a Direct Post that allows comments (TikTok adds none to an
/// inbox draft or a post with comments off), YouTube only when the clip is
/// not made for kids (comments are off then). Every other automatic
/// platform always may; anything else never does.
bool firstCommentAllowedBySettings(
        SocialPlatform platform, PlatformPublishSettings settings) =>
    switch (platform) {
      // TikTok adds it only once the post is public, and the API refuses it
      // on any other audience; an audience not picked yet does not hide it.
      SocialPlatform.tiktok =>
        settings.tiktokPublishMode == TikTokPublishMode.directPost &&
            settings.tiktokAllowComment &&
            (settings.tiktokPrivacyLevel == null ||
                settings.tiktokPrivacyLevel ==
                    TikTokPrivacyLevel.publicToEveryone),
      SocialPlatform.youtubeShorts => settings.youtubeMadeForKids != true,
      _ => automaticFirstCommentBrands.contains(platform),
    };

/// The automatic channels among [selected] whose connection
/// ([connectionFor]) says PostDee posts their first comment, before any
/// post's settings are looked at. A clip set's review passes this on and
/// applies each part's own settings.
Set<SocialPlatform> firstCommentEnabledConnections(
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

/// The automatic channels among [selected] that take the post's first
/// comment: their connection ([connectionFor]) says PostDee posts it and
/// the post's [settings] allow it ([firstCommentAllowedBySettings]). Pass
/// the settings the send uses, so the caption step, review and the send
/// agree. The send records the result in
/// [PlatformPublishSettings.firstCommentAutomaticPlatforms].
Set<SocialPlatform> automaticFirstCommentPlatforms(
  Iterable<SocialPlatform> selected,
  SocialConnectionResult? Function(SocialPlatform platform) connectionFor, {
  required PlatformPublishSettings settings,
}) =>
    {
      for (final platform
          in firstCommentEnabledConnections(selected, connectionFor))
        if (firstCommentAllowedBySettings(platform, settings)) platform,
    };

/// The channel among the automatic ones that take the comment
/// ([automatic]) whose own limit is the field's: TikTok, else Threads; null
/// when the shared [firstCommentMaxLength] applies.
SocialPlatform? firstCommentLimitPlatform(Iterable<SocialPlatform> automatic) {
  if (automatic.contains(SocialPlatform.tiktok)) return SocialPlatform.tiktok;
  if (automatic.contains(SocialPlatform.threads)) {
    return SocialPlatform.threads;
  }
  return null;
}

/// The longest first comment the post may carry while the automatic
/// channels in [automatic] take it: the smallest of their limits. Reminder
/// channels and the other automatic ones take [firstCommentMaxLength].
int firstCommentMaxLengthFor(Iterable<SocialPlatform> automatic) =>
    switch (firstCommentLimitPlatform(automatic)) {
      SocialPlatform.tiktok => tikTokFirstCommentMaxLength,
      SocialPlatform.threads => threadsFirstCommentMaxLength,
      _ => firstCommentMaxLength,
    };

/// The channel whose limit [comment] (trimmed, as the API counts it) goes
/// past while [automatic] take it; null while it fits.
SocialPlatform? firstCommentTooLongFor(
    String comment, Iterable<SocialPlatform> automatic) {
  if (comment.trim().length <= firstCommentMaxLengthFor(automatic)) {
    return null;
  }
  return firstCommentLimitPlatform(automatic);
}

/// The Thai message that stops a send while [comment] is longer than one of
/// [automatic] takes; null while it fits.
String? firstCommentTooLongMessage(
        String comment, Iterable<SocialPlatform> automatic) =>
    switch (firstCommentTooLongFor(comment, automatic)) {
      SocialPlatform.tiktok => tikTokFirstCommentTooLongMessage,
      SocialPlatform.threads => threadsFirstCommentTooLongMessage,
      _ => null,
    };

/// Which kinds of chosen channel take the post's first comment. The caption
/// step and review word the comment by it: a card title only for reminder
/// channels alone, and the note to self only with a reminder channel.
enum FirstCommentTargets {
  /// Only reminder channels: the seller pastes it by hand (round 1).
  reminder,

  /// Only automatic channels: PostDee posts it.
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
