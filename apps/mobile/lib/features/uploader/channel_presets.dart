import '../../core/network/postdee_api_client.dart';
import '../platforms/social_platform.dart';
import 'platform_publish_defaults_store.dart';
import 'platform_publish_settings.dart';

/// Saved channel presets ("บันทึก 1", "บันทึก 2", ...): a member saves the
/// channels, the account per channel and the reusable channel settings of a
/// post on their account, then applies them to a later post in one tap.
///
/// A preset holds the same allowlisted values the device already remembers
/// per channel ([PlatformPublishDefaults]). Per-clip choices (TikTok audience
/// and interactions, YouTube title and declarations, AI labels) are never
/// stored, because the platforms require the member to make them per clip.

/// Longest preset name, counted in Unicode code points (the server's limit).
const channelPresetNameMaxLength = 40;

/// How many presets an account keeps when the server does not say.
const channelPresetDefaultLimit = 5;

/// Channels a preset can hold, in the app's channel order.
const channelPresetPlatforms = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
];

/// The account-scoped preset routes. Injectable so tests never reach a server.
abstract interface class ChannelPresetApi {
  Future<ChannelPresetListResult> list();

  Future<ChannelPresetResult> create({
    required String name,
    required List<ChannelPresetChannel> channels,
  });

  Future<ChannelPresetResult> update(
    String presetId, {
    required String name,
    required List<ChannelPresetChannel> channels,
  });

  Future<void> delete(String presetId);
}

class PostDeeChannelPresetApi implements ChannelPresetApi {
  const PostDeeChannelPresetApi(this.client);

  final PostDeeApiClient client;

  @override
  Future<ChannelPresetListResult> list() => client.listChannelPresets();

  @override
  Future<ChannelPresetResult> create({
    required String name,
    required List<ChannelPresetChannel> channels,
  }) =>
      client.createChannelPreset(name: name, channels: channels);

  @override
  Future<ChannelPresetResult> update(
    String presetId, {
    required String name,
    required List<ChannelPresetChannel> channels,
  }) =>
      client.updateChannelPreset(presetId, name: name, channels: channels);

  @override
  Future<void> delete(String presetId) => client.deleteChannelPreset(presetId);
}

/// True when a failed preset request means this server has no preset routes
/// (an older API), so the feature stays hidden instead of showing an error.
bool channelPresetsUnsupported(Object error) =>
    error is ApiException &&
    const {400, 404, 405, 501}.contains(error.statusCode);

/// The trimmed name when it fits the server's rules, otherwise null.
String? normalizeChannelPresetName(String raw) {
  final name = raw.trim();
  if (name.isEmpty || name.runes.length > channelPresetNameMaxLength) {
    return null;
  }
  if (name.runes.any((rune) => rune < 0x20 || rune == 0x7f)) return null;
  return name;
}

/// `nameFor(1)`, `nameFor(2)`, ...: the first such name not already taken.
String nextChannelPresetName(
    String Function(int number) nameFor, Iterable<String> existing) {
  final taken = existing.map((name) => name.trim()).toSet();
  for (var number = 1;; number += 1) {
    final candidate = nameFor(number);
    if (!taken.contains(candidate)) return candidate;
  }
}

SocialPlatform? channelPresetPlatform(String apiValue) {
  for (final platform in channelPresetPlatforms) {
    if (platform.apiValue == apiValue) return platform;
  }
  return null;
}

/// The preset channels for the post being composed: every chosen channel a
/// preset supports, its account and its reusable settings.
List<ChannelPresetChannel> channelPresetChannelsFor({
  required Iterable<SocialPlatform> platforms,
  required String? Function(SocialPlatform platform) connectionIdFor,
  required PlatformPublishSettings settings,
}) {
  final chosen = platforms.toSet();
  return [
    for (final platform in channelPresetPlatforms)
      if (chosen.contains(platform))
        ChannelPresetChannel(
          platform: platform.apiValue,
          connectionId: connectionIdFor(platform),
          settings: Map<String, Object?>.unmodifiable(
            PlatformPublishDefaults.fromSettings(platform, settings)
                .toJson()['values'] as Map<String, Object?>,
          ),
        ),
  ];
}

/// Whether [current] (from [channelPresetChannelsFor]) uses exactly this
/// preset's channels, accounts and reusable settings. The preset's chip shows
/// as chosen only then, so a later change never looks like the saved set.
bool channelPresetMatches(
    ChannelPresetResult preset, List<ChannelPresetChannel> current) {
  if (preset.channels.length != current.length) return false;
  final byPlatform = {for (final channel in current) channel.platform: channel};
  for (final channel in preset.channels) {
    final other = byPlatform[channel.platform];
    if (other == null) return false;
    if (channel.connectionId != null &&
        channel.connectionId != other.connectionId) {
      return false;
    }
    if (channel.settings.length != other.settings.length ||
        channel.settings.entries.any((entry) =>
            !other.settings.containsKey(entry.key) ||
            other.settings[entry.key] != entry.value)) {
      return false;
    }
  }
  return true;
}

/// Why a preset channel was left out when the preset was applied.
enum ChannelPresetSkipReason {
  /// The channel is not connected now.
  notConnected,

  /// The saved account is gone or locked by the plan; posting to another
  /// account of the channel would be a surprise, so the channel is left out.
  accountUnavailable,

  /// The chosen video is too long for the channel.
  videoTooLong,
}

/// What applying a preset does to the post being composed.
class ChannelPresetPlan {
  const ChannelPresetPlan({
    required this.platforms,
    required this.accounts,
    required this.values,
    required this.skipped,
  });

  /// Channels to choose, in the app's channel order. Every other channel is
  /// cleared.
  final List<SocialPlatform> platforms;

  /// The account each chosen channel posts to; null means its primary one.
  final Map<SocialPlatform, String?> accounts;

  /// Reusable settings per chosen channel. Null when the stored values could
  /// not be read; that channel keeps the settings it has.
  final Map<SocialPlatform, PlatformPublishDefaults?> values;

  /// Preset channels that were left out, with the reason.
  final Map<SocialPlatform, ChannelPresetSkipReason> skipped;
}

ChannelPresetPlan planChannelPreset(
  ChannelPresetResult preset, {
  required Set<SocialPlatform> connected,
  required List<SocialConnectionAccount> Function(SocialPlatform platform)
      usableAccounts,
  // Receives the preset's own values: the TikTok length limit depends on the
  // send mode the preset chooses, not the one the post has now.
  required bool Function(
          SocialPlatform platform, PlatformPublishDefaults? values)
      videoTooLong,
}) {
  final byPlatform = <SocialPlatform, ChannelPresetChannel>{};
  for (final channel in preset.channels) {
    final platform = channelPresetPlatform(channel.platform);
    if (platform != null) byPlatform.putIfAbsent(platform, () => channel);
  }
  final platforms = <SocialPlatform>[];
  final accounts = <SocialPlatform, String?>{};
  final values = <SocialPlatform, PlatformPublishDefaults?>{};
  final skipped = <SocialPlatform, ChannelPresetSkipReason>{};
  for (final platform in channelPresetPlatforms) {
    final channel = byPlatform[platform];
    if (channel == null) continue;
    if (!connected.contains(platform)) {
      skipped[platform] = ChannelPresetSkipReason.notConnected;
      continue;
    }
    final accountId = channel.connectionId;
    if (accountId != null &&
        !usableAccounts(platform)
            .any((account) => account.connectionId == accountId)) {
      skipped[platform] = ChannelPresetSkipReason.accountUnavailable;
      continue;
    }
    final stored = PlatformPublishDefaults.fromJson({
      'version': 1,
      'platform': platform.apiValue,
      'values': channel.settings,
    });
    if (videoTooLong(platform, stored)) {
      skipped[platform] = ChannelPresetSkipReason.videoTooLong;
      continue;
    }
    platforms.add(platform);
    accounts[platform] = accountId;
    values[platform] = stored;
  }
  return ChannelPresetPlan(
    platforms: List.unmodifiable(platforms),
    accounts: Map.unmodifiable(accounts),
    values: Map.unmodifiable(values),
    skipped: Map.unmodifiable(skipped),
  );
}
