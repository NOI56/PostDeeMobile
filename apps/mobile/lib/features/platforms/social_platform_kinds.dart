import '../../core/network/postdee_api_client.dart';
import '../reminders/reminder_status.dart';
import 'social_platform.dart';

// Several kinds of one brand (owner request 2026-12-17). An account set may
// hold an automatic Instagram account (Reels) and an Instagram personal
// account, and a Facebook Page (Reels) with a Facebook profile and a
// Facebook group. The personal account, the profile and the group are
// reminder kinds: PostDee cannot post to them, so it reminds the member to
// post by hand in the brand's app. Each kind is a platform of its own, so
// presets, drafts, captions, schedules and credits stay keyed by platform.
// A reminder kind takes its brand's media, duration and caption rules, has
// no settings sheet and never goes to an automatic-only path (the caption
// API, provider settings, daily limits).

/// The channels the create-post screens list, in display order: every
/// automatic platform followed by its reminder kinds. Shopee Video and
/// Lazada Video are future targets and not listed.
const composerChannelOrder = <SocialPlatform>[
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.instagramPersonal,
  SocialPlatform.facebookReels,
  SocialPlatform.facebookProfile,
  SocialPlatform.facebookGroup,
  SocialPlatform.threads,
];

/// The kinds of [brand] in display order: the automatic platform first,
/// then its reminder kinds. A platform without reminder kinds is alone.
List<SocialPlatform> kindsOf(SocialPlatform brand) => [
      for (final platform in SocialPlatform.values)
        if (platform.brand == brand.brand) platform,
    ];

/// The [SocialPlatform] whose API value is [apiValue], or null.
SocialPlatform? socialPlatformFromApiValue(String apiValue) {
  for (final platform in SocialPlatform.values) {
    if (platform.apiValue == apiValue) return platform;
  }
  return null;
}

/// The distinct brands of [platforms], in the order they first appear.
/// Counts such as "connected 3/5" count brands, not kinds.
List<SocialPlatform> brandsOf(Iterable<SocialPlatform> platforms) {
  final brands = <SocialPlatform>[];
  for (final platform in platforms) {
    if (!brands.contains(platform.brand)) brands.add(platform.brand);
  }
  return brands;
}

/// One connection entry per brand, keyed by the brand's API value, for
/// views that count or list brands ("connected 3/5"): the brand's own entry
/// when it can post, else the first kind of it that can, else the brand's
/// own entry.
Map<String, SocialConnectionResult> connectionsByBrand(
    Iterable<SocialConnectionResult> results) {
  final byBrand = <String, SocialConnectionResult>{};
  for (final result in results) {
    final brand = platformBrandCode(result.platform);
    final kept = byBrand[brand];
    final own = result.platform == brand;
    if (kept == null ||
        (result.usable && !kept.usable) ||
        (own && result.usable == kept.usable)) {
      byBrand[brand] = result;
    }
  }
  return byBrand;
}

/// The name of [platform] inside a Thai source message that a localizer
/// translates later, such as "เพิ่มแคปชั่น {name} ก่อนโพสต์": the platform
/// name for an automatic platform, the Thai kind for a reminder kind
/// ("Instagram ส่วนตัว"), never the English fallback [SocialPlatform.label].
String thaiChannelLabel(SocialPlatform platform) =>
    platform.localizedLabel('th');

/// Every name [thaiChannelLabel] gives, for the localizers' patterns.
Iterable<String> get thaiChannelLabels =>
    SocialPlatform.values.map(thaiChannelLabel);

/// A channel [label] read from a Thai source message ([thaiChannelLabel]),
/// in [languageCode]: a reminder kind's Thai name becomes its name in that
/// language; a platform name stays as it is.
String channelLabelInLanguage(String label, String languageCode) {
  for (final platform in SocialPlatform.values) {
    if (platform.isReminder && label == thaiChannelLabel(platform)) {
      return platform.localizedLabel(languageCode);
    }
  }
  return label;
}

extension SocialPlatformKinds on SocialPlatform {
  /// A reminder kind: PostDee reminds the member instead of posting.
  bool get isReminder => switch (this) {
        SocialPlatform.instagramPersonal ||
        SocialPlatform.facebookProfile ||
        SocialPlatform.facebookGroup =>
          true,
        _ => false,
      };

  /// The automatic platform whose rules and app a kind follows: Instagram
  /// Reels for an Instagram personal account, Facebook Reels for a Facebook
  /// profile or group, the platform itself otherwise.
  SocialPlatform get brand => switch (this) {
        SocialPlatform.instagramPersonal => SocialPlatform.instagramReels,
        SocialPlatform.facebookProfile ||
        SocialPlatform.facebookGroup =>
          SocialPlatform.facebookReels,
        _ => this,
      };

  /// The reminder kind of this platform; null for an automatic one.
  ReminderAccountKind? get reminderKind =>
      ReminderAccountKind.fromPlatform(apiValue);

  /// The name shown for this channel in [languageCode]: the platform name
  /// for an automatic platform (never translated), the kind in a few words
  /// for a reminder kind, for example "Instagram ส่วนตัว".
  String localizedLabel(String languageCode) {
    final kind = reminderKind;
    return kind == null
        ? label
        : reminderKindLabel(languageCode, kind, platform: apiValue);
  }

  /// [shortLabel] where space is tight, except that a reminder kind keeps
  /// its kind ([localizedLabel]): "Facebook, Facebook" would not tell a
  /// profile from a group.
  String localizedShortLabel(String languageCode) =>
      isReminder ? localizedLabel(languageCode) : shortLabel;
}
