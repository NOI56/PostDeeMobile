import '../../core/network/postdee_api_client.dart';
import '../platforms/social_platform.dart';
import 'platform_publish_defaults_store.dart';
import 'platform_publish_settings.dart';

/// Saved channel presets ("ชุดช่องทาง 1", "ชุดช่องทาง 2", ...): a member saves the
/// channels, the account per channel and the reusable channel settings of a
/// post on their account, then applies them to a later post in one tap.
///
/// A preset holds the same allowlisted values the device already remembers
/// per channel ([PlatformPublishDefaults]), including the AI answers: YouTube's
/// answer about AI-made images or audio that look real and the Instagram and
/// Facebook AI labels (since 2026-11-15; older presets hold no AI answer).
/// Per-clip choices (TikTok audience, interactions and confirmations, the
/// YouTube title) are never stored: TikTok's rules require the member to make
/// them for every clip, and the title follows each clip's caption.

/// Longest preset name, counted in Unicode code points (the server's limit).
const channelPresetNameMaxLength = 40;

/// How many presets an account keeps when the server does not say: 3 on
/// every plan since 2026-11-15 (was 5). An account that saved more before
/// keeps them all, but cannot save another until it is below the limit.
const channelPresetDefaultLimit = 3;

/// Channels a preset can hold, in the app's channel order.
const channelPresetPlatforms = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.threads,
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
    final otherSettings = _comparableChannelSettings(channel, other.settings);
    if (channel.settings.length != otherSettings.length ||
        channel.settings.entries.any((entry) =>
            !otherSettings.containsKey(entry.key) ||
            otherSettings[entry.key] != entry.value)) {
      return false;
    }
  }
  return true;
}

/// The AI answer each channel's preset settings hold since 2026-11-15.
const _channelPresetAiKeys = {
  'YOUTUBE_SHORTS': 'containsSyntheticMedia',
  'INSTAGRAM_REELS': 'isAiGenerated',
  'FACEBOOK_REELS': 'isAiGenerated',
};

/// A preset saved before 2026-11-15 holds no AI answer, and applying it
/// leaves the post's answer as it was, so that answer is not compared.
Map<String, Object?> _comparableChannelSettings(
    ChannelPresetChannel preset, Map<String, Object?> current) {
  final aiKey = _channelPresetAiKeys[preset.platform];
  if (aiKey == null || preset.settings.containsKey(aiKey)) return current;
  return {
    for (final entry in current.entries)
      if (entry.key != aiKey) entry.key: entry.value,
  };
}

/// Whether [channels] send TikTok as a Direct Post. TikTok's rules leave who
/// can view, interactions and confirmations to each clip, so the member is
/// told so when such a preset is saved (owner decision 2026-11-15). A draft
/// sent to the TikTok inbox has nothing to choose in PostDee.
bool channelPresetSendsTikTokDirectPost(
        Iterable<ChannelPresetChannel> channels) =>
    channels.any((channel) =>
        channel.platform == SocialPlatform.tiktok.apiValue &&
        channel.settings['mode'] == TikTokPublishMode.directPost.name);

/// Why a preset channel was left out when the preset was applied.
enum ChannelPresetSkipReason {
  /// The channel is not connected now (in the account set the post goes to).
  notConnected,

  /// The saved account is gone, locked by the plan, or sits in another
  /// account set than the one the post goes to (a post never mixes sets);
  /// posting to another account would be a surprise, so the channel is left
  /// out.
  accountUnavailable,

  /// The chosen video is too long for the channel.
  videoTooLong,

  /// The member's plan does not include the channel (`planLocked`, sent
  /// only while the free plan posts through its own service).
  planLocked,
}

/// One account set a preset can be applied to, reduced to what the plan
/// needs: its number (null while account sets are off) and the connected
/// account of each channel.
class ChannelPresetAccountSet {
  const ChannelPresetAccountSet({this.setNumber, required this.accounts});

  /// The connected channels of [set] and their accounts.
  factory ChannelPresetAccountSet.of(SocialAccountSet set) =>
      ChannelPresetAccountSet(setNumber: set.setNumber, accounts: {
        for (final connection in set.connections)
          if (connection.connected)
            if (channelPresetPlatform(connection.platform) case final platform?)
              platform: connection.connectionId,
      });

  final int? setNumber;

  /// Every connected channel and its account; the account is null when the
  /// API did not name it.
  final Map<SocialPlatform, String?> accounts;
}

/// What applying a preset does to the post being composed.
class ChannelPresetPlan {
  const ChannelPresetPlan({
    required this.setNumber,
    required this.platforms,
    required this.values,
    required this.skipped,
  });

  /// The account set the post goes to after the preset is applied. Null
  /// while account sets are off.
  final int? setNumber;

  /// Channels to choose, in the app's channel order. Every other channel is
  /// cleared.
  final List<SocialPlatform> platforms;

  /// Reusable settings per chosen channel. Null when the stored values could
  /// not be read; that channel keeps the settings it has.
  final Map<SocialPlatform, PlatformPublishDefaults?> values;

  /// Preset channels that were left out, with the reason.
  final Map<SocialPlatform, ChannelPresetSkipReason> skipped;

  /// Whether the preset chooses TikTok and sends it as a Direct Post, whose
  /// per-clip choices the member still makes (see
  /// [channelPresetSendsTikTokDirectPost]).
  bool get tikTokDirectPost =>
      values[SocialPlatform.tiktok]
          ?.applyTo(const PlatformPublishSettings())
          .tiktokPublishMode ==
      TikTokPublishMode.directPost;
}

/// Plans applying [preset] to a post that goes to account set [current].
///
/// [activeSets] lists the sets that may post now, in the server's order;
/// it is empty while account sets are off. The post goes to the active set
/// holding the first saved account (in the preset's channel order) that is
/// found in one, else it stays in [current]. A channel is chosen when it
/// saved no account, or saved exactly the account that set has for it.
ChannelPresetPlan planChannelPreset(
  ChannelPresetResult preset, {
  required ChannelPresetAccountSet current,
  List<ChannelPresetAccountSet> activeSets = const [],
  // Channels the member's plan does not include; empty unless the server
  // marks them `planLocked`.
  Set<SocialPlatform> planLocked = const {},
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
  var target = current;
  search:
  for (final MapEntry(key: platform, value: channel) in byPlatform.entries) {
    final accountId = channel.connectionId;
    if (accountId == null) continue;
    for (final set in activeSets) {
      if (set.accounts.containsKey(platform) &&
          set.accounts[platform] == accountId) {
        target = set;
        break search;
      }
    }
  }
  final platforms = <SocialPlatform>[];
  final values = <SocialPlatform, PlatformPublishDefaults?>{};
  final skipped = <SocialPlatform, ChannelPresetSkipReason>{};
  for (final platform in channelPresetPlatforms) {
    final channel = byPlatform[platform];
    if (channel == null) continue;
    if (planLocked.contains(platform)) {
      skipped[platform] = ChannelPresetSkipReason.planLocked;
      continue;
    }
    if (!target.accounts.containsKey(platform)) {
      skipped[platform] = ChannelPresetSkipReason.notConnected;
      continue;
    }
    final accountId = channel.connectionId;
    if (accountId != null && target.accounts[platform] != accountId) {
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
    values[platform] = stored;
  }
  return ChannelPresetPlan(
    setNumber: target.setNumber,
    platforms: List.unmodifiable(platforms),
    values: Map.unmodifiable(values),
    skipped: Map.unmodifiable(skipped),
  );
}
