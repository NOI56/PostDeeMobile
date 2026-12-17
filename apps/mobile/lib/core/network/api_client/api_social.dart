part of '../postdee_api_client.dart';

/// One channel inside a saved channel preset (API 2026-11-14+).
///
/// [settings] holds only the reusable values the server allowlists for the
/// platform (the same values the device remembers per channel, including the
/// YouTube, Instagram and Facebook AI answers since 2026-11-15). Per-clip
/// choices such as TikTok audience, interactions and confirmations are never
/// stored.
class ChannelPresetChannel {
  const ChannelPresetChannel({
    required this.platform,
    required this.settings,
    this.connectionId,
  });

  /// API platform value, for example `TIKTOK`.
  final String platform;

  /// The account the preset posts to, or null for the channel's account in
  /// the account set the post goes to.
  final String? connectionId;
  final Map<String, Object?> settings;

  Map<String, Object?> toJson() => {
        'platform': platform,
        'connectionId': connectionId,
        'settings': settings,
      };

  static ChannelPresetChannel? tryParse(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final platform = raw['platform'];
    final connectionId = raw['connectionId'];
    final settings = raw['settings'];
    if (platform is! String || platform.isEmpty || settings is! Map) {
      return null;
    }
    if (connectionId != null &&
        (connectionId is! String ||
            connectionId.trim().isEmpty ||
            connectionId.length > 256)) {
      return null;
    }
    return ChannelPresetChannel(
      platform: platform,
      connectionId: connectionId as String?,
      settings: Map<String, Object?>.unmodifiable(
          settings.map((key, value) => MapEntry('$key', value))),
    );
  }
}

/// A named channel setup the member saved on their account.
class ChannelPresetResult {
  const ChannelPresetResult({
    required this.id,
    required this.name,
    required this.channels,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final List<ChannelPresetChannel> channels;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Null when the entry is unusable. Unknown channel entries are dropped so
  /// one bad entry never hides the rest of the preset.
  static ChannelPresetResult? tryParse(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final id = raw['id'];
    final name = raw['name'];
    final channels = raw['channels'];
    if (id is! String ||
        id.trim().isEmpty ||
        name is! String ||
        name.trim().isEmpty ||
        channels is! List) {
      return null;
    }
    DateTime? time(Object? value) =>
        value is String ? DateTime.tryParse(value) : null;
    return ChannelPresetResult(
      id: id,
      name: name,
      channels: List.unmodifiable(
          channels.map(ChannelPresetChannel.tryParse).whereType<ChannelPresetChannel>()),
      createdAt: time(raw['createdAt']),
      updatedAt: time(raw['updatedAt']),
    );
  }
}

class ChannelPresetListResult {
  const ChannelPresetListResult({required this.presets, required this.limit});

  final List<ChannelPresetResult> presets;

  /// How many presets the account may keep.
  final int limit;
}

enum SocialPublishingState {
  ready,
  connected,
  reconnectRequired,
  permissionMissing,
  notConnected,
  unavailable,
}

class SocialPublishingConnectionReadiness {
  const SocialPublishingConnectionReadiness({
    required this.platform,
    required this.state,
    this.connectionId,
    this.connectionRevision,
    this.reasonCode,
  });

  final String platform;
  final SocialPublishingState state;
  final String? connectionId;
  final String? connectionRevision;
  final String? reasonCode;

  bool get blocksPublishing => state != SocialPublishingState.ready &&
      state != SocialPublishingState.connected;

  factory SocialPublishingConnectionReadiness.fromJson(Map<String, Object?> json) {
    // A reminder channel of a server before 2026-12-17 reads as its kind,
    // the same platform its connection entry reads as.
    final platform = reminderEntryPlatform(
        json['platform'], json['deliveryMode'], json['accountKind']);
    if (platform is! String || !_socialPlatformCodes.contains(platform)) {
      throw const ApiException(_socialPublishingReadinessMessage,
          code: 'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
    }
    final state = switch (json['state']) {
      'ready' => SocialPublishingState.ready,
      'connected' => SocialPublishingState.connected,
      'reconnect_required' => SocialPublishingState.reconnectRequired,
      'permission_missing' => SocialPublishingState.permissionMissing,
      'not_connected' => SocialPublishingState.notConnected,
      _ => SocialPublishingState.unavailable,
    };
    final connectionId = json['connectionId'];
    final revision = json['connectionRevision'];
    final reason = json['reasonCode'];
    return SocialPublishingConnectionReadiness(
      platform: platform,
      state: state,
      connectionId: connectionId is String && connectionId.isNotEmpty &&
          connectionId.length <= 256 ? connectionId : null,
      connectionRevision: revision is String &&
          _tikTokCreatorRevisionPattern.hasMatch(revision) ? revision : null,
      reasonCode: reason is String && _socialPublishingReadinessReasons.contains(reason)
          ? reason : null,
    );
  }
}

/// The publishing readiness of one numbered account set.
class SocialAccountSetReadiness {
  const SocialAccountSetReadiness({
    required this.setNumber,
    this.locked = false,
    this.connections = const [],
  });

  final int setNumber;
  final bool locked;
  final List<SocialPublishingConnectionReadiness> connections;
}

/// The publishing readiness answer: the primary set's per-platform entries,
/// exactly as older APIs send them, plus every account set's entries when the
/// API sends `accountSets` (2026-11-14+). Empty [accountSets] means the API
/// did not send them.
class SocialPublishingReadinessList
    extends UnmodifiableListView<SocialPublishingConnectionReadiness> {
  SocialPublishingReadinessList(
    super.source, {
    this.accountSets = const [],
  });

  final List<SocialAccountSetReadiness> accountSets;

  /// The readiness entries of [setNumber], or null when the API did not list
  /// that set.
  List<SocialPublishingConnectionReadiness>? forSet(int setNumber) {
    for (final set in accountSets) {
      if (set.setNumber == setNumber) return set.connections;
    }
    return null;
  }

  static List<SocialAccountSetReadiness> _readSets(Object? raw) {
    if (raw is! List) return const [];
    final sets = <SocialAccountSetReadiness>[];
    final numbers = <int>{};
    for (final item in raw.take(_maxSocialAccountSets)) {
      if (item is! Map<String, Object?>) continue;
      final number = _readSocialAccountSetNumber(item['setNumber']);
      final connections = item['connections'];
      if (number == null || connections is! List || !numbers.add(number)) {
        continue;
      }
      final entries = <SocialPublishingConnectionReadiness>[];
      final platforms = <String>{};
      for (final connection in connections.take(_socialPlatformCodes.length)) {
        if (connection is! Map<String, Object?>) continue;
        try {
          final parsed =
              SocialPublishingConnectionReadiness.fromJson(connection);
          if (platforms.add(parsed.platform)) entries.add(parsed);
        } on ApiException {
          continue;
        }
      }
      sets.add(SocialAccountSetReadiness(
        setNumber: number,
        locked: item['locked'] == true,
        connections: List.unmodifiable(entries),
      ));
    }
    return List.unmodifiable(sets);
  }
}

/// Defensive cap on how many account sets the app reads.
const _maxSocialAccountSets = 10;

int? _readSocialAccountSetNumber(Object? value) =>
    value is int && value >= 1 && value <= _maxSocialAccountSets ? value : null;

const _socialPublishingReadinessMessage =
    'ตรวจสอบความพร้อมของช่องทางไม่สำเร็จ กรุณาลองอีกครั้ง';
const _socialPublishingReadinessReasons = {
  'NOT_CONNECTED', 'PROVIDER_PROFILE_MISSING', 'PROVIDER_INTEGRATION_MISSING',
  'PROVIDER_RECONNECT_REQUIRED', 'PUBLISH_PERMISSION_MISSING',
  'PUBLISH_CAPABILITY_UNCONFIRMED',
};

/// The API answers `403 TIKTOK_DIRECT_POST_DISABLED` for TikTok Direct Post
/// options or a Direct Post request while Direct Post is switched off.
const tikTokDirectPostDisabledCode = 'TIKTOK_DIRECT_POST_DISABLED';

/// The API answers `409 POST_EDIT_WINDOW_CLOSED` when a scheduled post's
/// caption or time is changed after that post's edit window closed (see
/// [PostChangeRules]; 6 minutes before for the newer publishing path).
const postEditWindowClosedCode = 'POST_EDIT_WINDOW_CLOSED';

/// The API answers `409 POST_CANCEL_WINDOW_CLOSED` when a waiting post is
/// canceled once it is about to go out (after its cancel window closed, or a
/// "post now" that was already handed over).
const postCancelWindowClosedCode = 'POST_CANCEL_WINDOW_CLOSED';

/// The API answers `400 FACEBOOK_PAGE_DRAFT_UNAVAILABLE` when a Facebook Reel
/// asks for the Page-draft delivery while Page drafts are not available.
const facebookPageDraftUnavailableCode = 'FACEBOOK_PAGE_DRAFT_UNAVAILABLE';

/// The API answers `409 FIRST_COMMENT_NOT_AVAILABLE` when an Instagram or
/// Facebook post carries a first comment but this member's posts there go
/// through a provider that cannot add it. Nothing was queued or charged.
const firstCommentNotAvailableCode = 'FIRST_COMMENT_NOT_AVAILABLE';

class SocialConnectionResult {
  const SocialConnectionResult({
    required this.platform,
    required this.connected,
    this.displayName,
    this.externalAccountId,
    this.connectedAt,
    this.connectionId,
    this.connectionRevision,
    this.movedAwayAt,
    this.movedAwayDisplayName,
    this.directPostEnabled = false,
    this.directPostPublicOnly = false,
    this.inboxDraftCaptionIncluded = true,
    this.pageDraftEnabled = true,
    this.facebookLoginAvailable = false,
    this.firstCommentEnabled = false,
    this.reconnectRequired = false,
    this.reconnectReason,
    this.planLocked = false,
    this.deliveryMode,
    this.accountKind,
  });

  final String platform;
  final bool connected;
  final String? displayName;
  final String? externalAccountId;
  final DateTime? connectedAt;
  final String? connectionId;
  final String? connectionRevision;

  /// When this platform's account recently moved to another PostDee account.
  /// Only set for a platform that is not connected now.
  final DateTime? movedAwayAt;
  final String? movedAwayDisplayName;

  /// Whether the server currently offers TikTok Direct Post. Fails closed:
  /// older servers that do not send the field, and any value other than
  /// exactly `true`, mean Direct Post is not available.
  final bool directPostEnabled;

  /// TikTok only: Direct Post videos are always public, so the settings sheet
  /// shows the audience as fixed instead of a choice. Sent as `true` only by
  /// servers whose TikTok accounts post this way; missing means the account's
  /// own audience choices (today's behaviour).
  final bool directPostPublicOnly;

  /// TikTok only: whether the caption goes with an inbox draft. Only an
  /// explicit `false` tells the member to write the caption in TikTok.
  final bool inboxDraftCaptionIncluded;

  /// Whether the server currently offers the Facebook Page-draft delivery.
  /// Only an explicit `false` turns it off: older servers that do not send
  /// the field kept offering Page drafts.
  final bool pageDraftEnabled;

  /// INSTAGRAM_REELS only (API 2026-12-16): Instagram can also be connected
  /// by signing in through Facebook, for an account linked to a Facebook
  /// Page the seller manages
  /// ([PostDeeApiClient.createInstagramConnectionLinkThroughFacebook]).
  /// Fails closed: older servers and the free plan's provider say nothing.
  final bool facebookLoginAvailable;

  /// INSTAGRAM_REELS and FACEBOOK_REELS (API 2026-12-17), and TIKTOK,
  /// YOUTUBE_SHORTS and THREADS since round 3: PostDee posts the post's
  /// first comment after the post goes up, so the composer offers it and
  /// sends it in this platform's settings (TikTok only as a Direct Post that
  /// allows comments, YouTube only when not made for kids). Fails closed:
  /// older servers and the free plan's provider say nothing, and a first
  /// comment is then never sent to this platform.
  final bool firstCommentEnabled;

  /// Whether this connected account was saved through the earlier publishing
  /// service and must be connected again before it can post. Sent as `true`
  /// only for such an account; missing (older servers) and any other value
  /// mean false. Connecting the platform again in the same account set
  /// replaces the account.
  final bool reconnectRequired;

  /// Why [reconnectRequired] is set, when the server says (2026-12-01+):
  /// [socialReconnectReasonPlanChanged] means the member's plan moved them to
  /// another posting service. Null from older servers and for any value that
  /// is not a short lower-case code.
  final String? reconnectReason;

  /// Whether the member's plan does not include this platform (2026-12-01+,
  /// sent only while the free plan posts through its own service). A locked
  /// platform cannot be connected or posted to until the member buys a plan.
  /// Only an explicit `true` locks; missing (older servers, the switch off)
  /// means false.
  final bool planLocked;

  /// `REMINDER` for a reminder channel (API 2026-12-16): an Instagram
  /// personal account or a Facebook profile or group the member posts to by
  /// hand when PostDee reminds them. Null for an automatic account and from
  /// older servers.
  final String? deliveryMode;

  /// A reminder channel's kind; null for every other connection. Read from
  /// [platform] when that is a reminder kind (2026-12-17).
  final ReminderAccountKind? accountKind;

  /// A connected reminder channel: PostDee reminds the member instead of
  /// posting. Since 2026-12-17 every entry of a reminder kind's platform is
  /// one ([reminderPlatformCodes]).
  bool get isReminder =>
      connected &&
      (deliveryMode == reminderDeliveryMode || isReminderPlatformCode(platform));

  /// A connected account that must be connected again before it can post.
  bool get needsReconnect => connected && reconnectRequired;

  /// A connected account that must be connected again because the member's
  /// plan changed.
  bool get needsPlanChangeReconnect =>
      needsReconnect && reconnectReason == socialReconnectReasonPlanChanged;

  /// A connected account that can post as it is. A platform the plan does
  /// not include cannot post.
  bool get usable => connected && !reconnectRequired && !planLocked;

  /// Reads one connections entry. A reminder channel of a server before
  /// 2026-12-17 (`INSTAGRAM_REELS` or `FACEBOOK_REELS` with `deliveryMode`
  /// `REMINDER`) is read as its kind's platform ([reminderEntryPlatform]), so
  /// the app sees the same entries from either server.
  factory SocialConnectionResult.fromJson(Map<String, Object?> json) {
    final platform = reminderEntryPlatform(
        json['platform'], json['deliveryMode'], json['accountKind']) as String;
    final reminder = json['deliveryMode'] == reminderDeliveryMode ||
        isReminderPlatformCode(platform);
    return SocialConnectionResult(
        platform: platform,
        connected: json['connected'] as bool? ?? false,
        displayName: json['displayName'] as String?,
        externalAccountId: json['externalAccountId'] as String?,
        connectedAt: json['connectedAt'] is String
            ? DateTime.tryParse(json['connectedAt'] as String)
            : null,
        connectionId: json['connectionId'] is String &&
                (json['connectionId'] as String).trim().isNotEmpty
            ? json['connectionId'] as String
            : null,
        connectionRevision: json['connectionRevision'] is String &&
                _tikTokCreatorRevisionPattern
                    .hasMatch(json['connectionRevision'] as String)
            ? json['connectionRevision'] as String
            : null,
        movedAwayAt: _readMovedAwayAt(json),
        movedAwayDisplayName: _readMovedAwayDisplayName(json),
        directPostEnabled: json['directPostEnabled'] == true,
        directPostPublicOnly: json['directPostPublicOnly'] == true,
        inboxDraftCaptionIncluded: json['inboxDraftCaptionIncluded'] != false,
        pageDraftEnabled: json['pageDraftEnabled'] != false,
        facebookLoginAvailable: json['facebookLoginAvailable'] == true,
        firstCommentEnabled: json['firstCommentEnabled'] == true,
        reconnectRequired: json['reconnectRequired'] == true,
        reconnectReason: _readReconnectReason(json['reconnectReason']),
        planLocked: json['planLocked'] == true,
        deliveryMode: reminder ? reminderDeliveryMode : null,
        accountKind: reminder
            ? ReminderAccountKind.fromPlatform(platform) ??
                ReminderAccountKind.fromApi(json['accountKind'])
            : null,
      );
  }

  static String? _readReconnectReason(Object? raw) =>
      raw is String && RegExp(r'^[a-z_]{1,40}$').hasMatch(raw) ? raw : null;

  static DateTime? _readMovedAwayAt(Map<String, Object?> json) {
    final movedAway = json['movedAway'];
    if (json['connected'] == true || movedAway is! Map<String, Object?>) {
      return null;
    }
    final movedAt = movedAway['movedAt'];
    return movedAt is String ? DateTime.tryParse(movedAt) : null;
  }

  static String? _readMovedAwayDisplayName(Map<String, Object?> json) {
    final movedAway = json['movedAway'];
    if (_readMovedAwayAt(json) == null || movedAway is! Map<String, Object?>) {
      return null;
    }
    final name = movedAway['displayName'];
    return name is String && name.trim().isNotEmpty ? name : null;
  }
}

/// One numbered account set (shown as "Account 1", "Account 2" ...). A set
/// holds at most one account per platform. A locked set is beyond the
/// member's plan: its accounts stay connected but cannot post until the set
/// is chosen again or the plan is upgraded.
class SocialAccountSet {
  const SocialAccountSet({
    required this.setNumber,
    this.name,
    this.locked = false,
    this.primary = false,
    this.connections = const [],
  });

  final int setNumber;

  /// The member's own name for the set, or null for the default label.
  final String? name;
  final bool locked;

  /// The first ranked set: posts go here when no set is named.
  final bool primary;
  final List<SocialConnectionResult> connections;

  SocialConnectionResult? connectionFor(String platform) {
    for (final connection in connections) {
      if (connection.platform == platform) return connection;
    }
    return null;
  }

  /// Whether any platform in this set has a connected account.
  bool get hasAccounts => connections.any((connection) => connection.connected);

  static SocialAccountSet? _read(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final number = _readSocialAccountSetNumber(raw['setNumber']);
    final rawConnections = raw['connections'];
    if (number == null || rawConnections is! List) return null;
    final connections = <SocialConnectionResult>[];
    final platforms = <String>{};
    for (final item in rawConnections.take(_socialPlatformCodes.length)) {
      if (item is! Map<String, Object?>) continue;
      final platform = item['platform'];
      if (platform is! String || !_socialPlatformCodes.contains(platform)) {
        continue;
      }
      try {
        // Deduplicated after an older reminder entry moved to its kind.
        final parsed = SocialConnectionResult.fromJson(item);
        if (platforms.add(parsed.platform)) connections.add(parsed);
      } on TypeError {
        continue;
      }
    }
    final name = raw['name'];
    final trimmed = name is String ? name.trim() : '';
    return SocialAccountSet(
      setNumber: number,
      name: trimmed.isNotEmpty && trimmed.length <= socialAccountSetNameMaxLength
          ? trimmed
          : null,
      locked: raw['locked'] == true,
      primary: raw['primary'] == true,
      connections: List.unmodifiable(connections),
    );
  }
}

/// `reconnectReason` of an account saved through the posting service of the
/// member's earlier plan (2026-12-01+).
const socialReconnectReasonPlanChanged = 'plan_changed';

/// Whether any account in [connections] (the primary list and, when the API
/// sent them, every account set) must be connected again because the
/// member's plan changed. False whenever the server sends no reason.
bool socialConnectionsNeedPlanChangeReconnect(
    List<SocialConnectionResult> connections) {
  if (connections.any((connection) => connection.needsPlanChangeReconnect)) {
    return true;
  }
  return connections is SocialConnectionList &&
      connections.accountSets.any((set) => set.connections
          .any((connection) => connection.needsPlanChangeReconnect));
}

/// The longest account set name the API accepts.
const socialAccountSetNameMaxLength = 40;

/// Why automatic cleanup will disconnect an account set's channels.
enum SocialAccountSetCleanupReason {
  /// The set is beyond the member's plan.
  setLocked,

  /// The free account was not used for a while (covers every set).
  inactive,

  /// The set's channels lost their connection.
  connectionsUnhealthy,

  /// The set was a bought extra set that ended or was lowered.
  extraSetEnded,
}

/// A standing cleanup warning from GET /social-connections
/// (`cleanupWarnings`), so the member sees it on Connect channels even when
/// the warning push never arrived.
class SocialAccountSetCleanupWarning {
  const SocialAccountSetCleanupWarning({
    required this.setNumber,
    required this.reason,
    required this.deleteAfter,
  });

  final int setNumber;
  final SocialAccountSetCleanupReason reason;

  /// The earliest time the channels may be disconnected.
  final DateTime deleteAfter;

  static SocialAccountSetCleanupWarning? _read(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final number = _readSocialAccountSetNumber(raw['setNumber']);
    final reason = switch (raw['reason']) {
      'set_locked' => SocialAccountSetCleanupReason.setLocked,
      'inactive' => SocialAccountSetCleanupReason.inactive,
      'connections_unhealthy' =>
        SocialAccountSetCleanupReason.connectionsUnhealthy,
      'extra_set_ended' => SocialAccountSetCleanupReason.extraSetEnded,
      _ => null,
    };
    final deleteAfter = raw['deleteAfter'];
    final time = deleteAfter is String ? DateTime.tryParse(deleteAfter) : null;
    if (number == null || reason == null || time == null) return null;
    return SocialAccountSetCleanupWarning(
        setNumber: number, reason: reason, deleteAfter: time);
  }

  static List<SocialAccountSetCleanupWarning> _readAll(Object? raw) {
    if (raw is! List) return const [];
    final warnings = <SocialAccountSetCleanupWarning>[];
    final numbers = <int>{};
    for (final item in raw.take(_maxSocialAccountSets)) {
      final warning = _read(item);
      if (warning != null && numbers.add(warning.setNumber)) {
        warnings.add(warning);
      }
    }
    warnings.sort((a, b) => a.setNumber.compareTo(b.setNumber));
    return List.unmodifiable(warnings);
  }
}

/// The connections answer: the primary set's per-platform list, exactly as
/// older APIs send it, plus the numbered account sets when the API sends them
/// (2026-11-14+). A plain list, or this list with [multiAccountEnabled]
/// false, means one account per platform as before.
class SocialConnectionList extends ListBase<SocialConnectionResult> {
  SocialConnectionList(
    Iterable<SocialConnectionResult> connections, {
    bool multiAccountEnabled = false,
    this.accountSetLimit = 1,
    int? accountSetMax,
    this.accountSets = const [],
    this.cleanupWarnings = const [],
    this.accountSetIncluded,
    this.accountSetBought,
    this.extraSetsPurchasable = false,
    this.reminderChannelsEnabled = false,
  })  : _connections = connections.toList(),
        multiAccountEnabled = multiAccountEnabled && accountSets.isNotEmpty,
        accountSetMax = accountSetMax ?? accountSets.length;

  // Older callers received a growable list, so this one stays growable.
  final List<SocialConnectionResult> _connections;

  @override
  int get length => _connections.length;

  @override
  set length(int value) => _connections.length = value;

  @override
  SocialConnectionResult operator [](int index) => _connections[index];

  @override
  void operator []=(int index, SocialConnectionResult value) =>
      _connections[index] = value;

  @override
  void add(SocialConnectionResult element) => _connections.add(element);

  @override
  void addAll(Iterable<SocialConnectionResult> iterable) =>
      _connections.addAll(iterable);

  /// Whether the member may keep several account sets (the server switch).
  /// False whenever no set was sent.
  final bool multiAccountEnabled;

  /// How many sets the member's plan may use.
  final int accountSetLimit;

  /// How many sets exist at most.
  final int accountSetMax;
  final List<SocialAccountSet> accountSets;

  /// Standing automatic-cleanup warnings, by set number. Empty when the API
  /// sends none (older APIs never do).
  final List<SocialAccountSetCleanupWarning> cleanupWarnings;

  /// Sets included in the plan. Sent only while extra account sets are
  /// switched on; null otherwise (and from older APIs).
  final int? accountSetIncluded;

  /// Bought extra sets that count now (0 to 9). Sent only while extra
  /// account sets are switched on; null otherwise.
  final int? accountSetBought;

  /// Whether the member may buy extra account sets now. False whenever the
  /// API does not say so.
  final bool extraSetsPurchasable;

  /// Whether the member may add reminder channels now (the server's
  /// `REMINDER_CHANNELS` switch, API 2026-12-16). Reminder channels already
  /// saved keep working while it is off; false whenever the API says
  /// nothing.
  final bool reminderChannelsEnabled;

  /// Whether the API sent the extra account sets fields, so the screen may
  /// offer and explain bought sets. False keeps today's screen.
  bool get extraSetsEnabled =>
      multiAccountEnabled &&
      accountSetIncluded != null &&
      accountSetBought != null;

  /// Sets that may post, the primary first.
  List<SocialAccountSet> get activeSets => [
        ...accountSets.where((set) => !set.locked && set.primary),
        ...accountSets.where((set) => !set.locked && !set.primary),
      ];

  /// The set posts go to by default: the primary set, else the first active
  /// set, else null.
  SocialAccountSet? get primarySet => activeSets.firstOrNull;

  SocialAccountSet? setNumbered(int setNumber) {
    for (final set in accountSets) {
      if (set.setNumber == setNumber) return set;
    }
    return null;
  }

  static List<SocialAccountSet> _readSets(Object? raw) {
    if (raw is! List) return const [];
    final sets = <SocialAccountSet>[];
    final numbers = <int>{};
    for (final item in raw.take(_maxSocialAccountSets)) {
      final set = SocialAccountSet._read(item);
      if (set != null && numbers.add(set.setNumber)) sets.add(set);
    }
    sets.sort((a, b) => a.setNumber.compareTo(b.setNumber));
    return List.unmodifiable(sets);
  }
}

/// The account sets that came with [connections], or null when the API sent
/// none or keeps one account per platform.
SocialConnectionList? socialAccountSetsOf(
        List<SocialConnectionResult>? connections) =>
    connections is SocialConnectionList && connections.multiAccountEnabled
        ? connections
        : null;

class SocialConnectLinkResult {
  const SocialConnectLinkResult({
    required this.connectUrl,
    this.nonce,
    this.expiresAt,
  });

  /// Keep the provider URL exactly as returned by the API so security checks
  /// can detect syntax (such as an empty `userinfo@`) that [Uri] normalizes.
  final String connectUrl;
  final String? nonce;
  final DateTime? expiresAt;

  Uri get connectUri => Uri.parse(connectUrl);

  factory SocialConnectLinkResult.fromJson(Map<String, Object?> json) =>
      SocialConnectLinkResult(
        connectUrl: json['connectUrl'] as String,
        nonce: json['nonce'] is String ? json['nonce'] as String : null,
        expiresAt: json['expiresAt'] is String
            ? DateTime.tryParse(json['expiresAt'] as String)
            : null,
      );
}

class SocialConnectionsRefreshResult {
  const SocialConnectionsRefreshResult({
    required this.connections,
    required this.connectAttemptConsumed,
  });

  final List<SocialConnectionResult> connections;
  final bool connectAttemptConsumed;
}

/// Refresh answer: the Facebook login just connected can post to several
/// Pages, and the member picks one with [PostDeeApiClient.chooseSocialFacebookPage].
const socialFacebookPageChoiceRequiredCode =
    'SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED';

/// Refresh answer: the new connection is still being read; check again after
/// [ApiException.retryAfterSeconds].
const socialConnectionPendingCode = 'SOCIAL_CONNECTION_PENDING';

/// A post would go over a platform's daily limit for one connected account
/// (409, see [PlatformDailyLimitDetails]).
const platformDailyLimitReachedCode = 'PLATFORM_DAILY_LIMIT_REACHED';

/// Refresh answer: the Facebook login shared no Page.
const socialFacebookPageMissingCode = 'SOCIAL_FACEBOOK_PAGE_MISSING';

/// Page choice answer: the chosen Page is not one the attempt offered.
const socialFacebookPageInvalidCode = 'SOCIAL_FACEBOOK_PAGE_INVALID';

const _maxFacebookPageOptions = 100;

/// A Facebook Page offered by a `SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED`
/// answer.
class SocialFacebookPageOption {
  const SocialFacebookPageOption({
    required this.id,
    required this.name,
    this.avatarUrl,
  });

  final String id;
  final String name;

  /// An https picture of the Page, or null when the API sent none or sent
  /// something else.
  final String? avatarUrl;

  /// Reads one Page; null when it has no usable id or name.
  static SocialFacebookPageOption? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String ||
        id.trim().isEmpty ||
        id.length > 256 ||
        name is! String ||
        name.trim().isEmpty) {
      return null;
    }
    return SocialFacebookPageOption(
      id: id,
      name: name.trim(),
      avatarUrl: _readHttpsUrl(raw['avatarUrl']),
    );
  }

  /// Reads the offered Pages, skipping unusable entries and repeated ids.
  static List<SocialFacebookPageOption> listFromJson(Object? raw) {
    if (raw is! List) return const [];
    final pages = <SocialFacebookPageOption>[];
    final ids = <String>{};
    for (final item in raw.take(_maxFacebookPageOptions)) {
      final page = tryFromJson(item);
      if (page != null && ids.add(page.id)) pages.add(page);
    }
    return List.unmodifiable(pages);
  }

  static String? _readHttpsUrl(Object? raw) {
    if (raw is! String || raw.contains('\\')) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        !uri.isAbsolute ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty) {
      return null;
    }
    return raw;
  }
}
