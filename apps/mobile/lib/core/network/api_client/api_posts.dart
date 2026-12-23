part of '../postdee_api_client.dart';

class CreatePostRequest {
  const CreatePostRequest({
    required this.clientRequestId,
    required this.caption,
    required this.videoS3Key,
    required this.platforms,
    this.platformSettings = const {},
    this.scheduledAt,
    this.coverImageS3Key,
    this.coverFrameTimeMs,
    this.mediaContentFingerprint,
    this.accountSet,
    this.thumbnailS3Key,
    this.platformVideoS3Keys = const {},
    this.sendGroupId,
  });

  final String clientRequestId;
  final String caption;
  final String videoS3Key;

  /// Platform API value to that platform's own uploaded copy (API
  /// 2026-11-22+). Platforms not listed get [videoS3Key]. Only entries for
  /// this request's [platforms] are sent, and nothing when none remain, so a
  /// post without copies keeps the original payload.
  final Map<String, String> platformVideoS3Keys;
  final List<String> platforms;
  final Map<String, Object?> platformSettings;
  final DateTime? scheduledAt;
  final String? coverImageS3Key;
  final int? coverFrameTimeMs;
  final String? mediaContentFingerprint;

  /// The numbered account set this post goes to. Null keeps the original
  /// payload, so the server uses the member's primary set.
  final int? accountSet;

  /// The post's small display-only still, uploaded separately (API
  /// 2026-11-18+). It is never sent to a platform and is not part of the
  /// publishing intent, so a retry may carry another one or none.
  final String? thumbnailS3Key;

  /// Shared by the posts of one send that goes as one post per channel, so
  /// post lists can show them as one row (API 2026-12-08+). Display only and
  /// not part of the publishing intent. Null for a send that is one post.
  final String? sendGroupId;

  /// The same request with [key] as its thumbnail (null removes it).
  CreatePostRequest withThumbnail(String? key) => CreatePostRequest(
        clientRequestId: clientRequestId,
        caption: caption,
        videoS3Key: videoS3Key,
        platforms: platforms,
        platformSettings: platformSettings,
        scheduledAt: scheduledAt,
        coverImageS3Key: coverImageS3Key,
        coverFrameTimeMs: coverFrameTimeMs,
        mediaContentFingerprint: mediaContentFingerprint,
        accountSet: accountSet,
        thumbnailS3Key: key,
        platformVideoS3Keys: platformVideoS3Keys,
        sendGroupId: sendGroupId,
      );

  /// [platformVideoS3Keys] limited to this request's platforms.
  Map<String, String> get sentPlatformVideoS3Keys => {
        for (final platform in platforms)
          if (platformVideoS3Keys[platform] case final key?) platform: key,
      };

  Map<String, Object?> toJson() {
    final platformVideos = sentPlatformVideoS3Keys;
    return {
        'clientRequestId': clientRequestId,
        'caption': caption,
        'videoS3Key': videoS3Key,
        if (mediaContentFingerprint != null) 'mediaContentFingerprint': mediaContentFingerprint,
        'platforms': platforms,
        if (platformVideos.isNotEmpty) 'platformVideoS3Keys': platformVideos,
        if (platformSettings.isNotEmpty) 'platformSettings': platformSettings,
        if (accountSet != null) 'accountSet': accountSet,
        if (scheduledAt != null)
          'scheduledAt': scheduledAt!.toUtc().toIso8601String(),
        if (coverImageS3Key != null) 'coverImageS3Key': coverImageS3Key,
        if (coverFrameTimeMs != null) 'coverFrameTimeMs': coverFrameTimeMs,
        if (thumbnailS3Key != null) 'thumbnailS3Key': thumbnailS3Key,
        if (sendGroupId != null) 'sendGroupId': sendGroupId,
      };
  }
}

/// One post about to be created, as the daily-limit preflight reads it
/// (`POST /posts/daily-limit-check`, API 2026-11-24+).
class PlatformDailyLimitCheckPost {
  const PlatformDailyLimitCheckPost({
    required this.platforms,
    this.scheduledAt,
    this.accountSet,
    this.tikTokInboxDraft = false,
  });

  /// The same post as [request] would create.
  factory PlatformDailyLimitCheckPost.fromCreatePostRequest(
      CreatePostRequest request) {
    final tikTok = request.platformSettings['TIKTOK'];
    return PlatformDailyLimitCheckPost(
      platforms: request.platforms,
      scheduledAt: request.scheduledAt,
      accountSet: request.accountSet,
      tikTokInboxDraft: request.platforms.contains('TIKTOK') &&
          tikTok is Map &&
          tikTok['publishMode'] == 'INBOX_DRAFT',
    );
  }

  /// Platform API values, for example `TIKTOK`.
  final List<String> platforms;

  /// Null for "post now".
  final DateTime? scheduledAt;

  /// Null means the member's primary account set.
  final int? accountSet;

  /// True when TikTok gets an inbox draft, which has its own lower limit.
  final bool tikTokInboxDraft;

  /// This post without its reminder kinds ([reminderPlatformCodes]), which
  /// have no daily limit (the member posts them by hand); null when nothing
  /// else is left to check.
  PlatformDailyLimitCheckPost? get automaticOnly {
    final automatic = [
      for (final platform in platforms)
        if (!isReminderPlatformCode(platform)) platform,
    ];
    if (automatic.isEmpty) return null;
    if (automatic.length == platforms.length) return this;
    return PlatformDailyLimitCheckPost(
      platforms: automatic,
      scheduledAt: scheduledAt,
      accountSet: accountSet,
      tikTokInboxDraft: tikTokInboxDraft,
    );
  }

  Map<String, Object?> toJson() => {
        'platforms': platforms,
        if (scheduledAt != null)
          'scheduledAt': scheduledAt!.toUtc().toIso8601String(),
        if (accountSet != null) 'accountSet': accountSet,
        // Only TikTok's delivery choice matters to the check.
        if (tikTokInboxDraft)
          'platformSettings': {
            'TIKTOK': {'publishMode': 'INBOX_DRAFT'},
          },
      };
}

/// The most posts one daily-limit preflight request may list.
const maxPlatformDailyLimitCheckPosts = 50;

/// Finds the uploaded thumbnail key to send with a new post, or null. Set
/// once at app start (see `main.dart`); unset in tests, so their requests
/// stay unchanged. It must answer within a few seconds and never throw for
/// an ordinary failure: a missing thumbnail never stops a post.
typedef PostThumbnailKeyResolver = Future<String?> Function(
  CreatePostRequest request,
);

/// The API's answer when the optional post thumbnail cannot be used. The
/// post is sent again without it.
const postThumbnailInvalidCode = 'POST_THUMBNAIL_INVALID';

class QueuedPostResult {
  const QueuedPostResult({
    required this.id,
    required this.videoS3Key,
    required this.platforms,
    required this.status,
    this.idempotentReplay = false,
    this.platformResults = const [],
    this.platformVideoS3Keys = const {},
    this.deliveryMode,
  });

  final String id;
  final String videoS3Key;
  final List<String> platforms;
  final String status;
  final bool idempotentReplay;
  final List<PostPlatformResult> platformResults;

  /// `REMINDER` for a post to reminder channels (API 2026-12-16): PostDee
  /// only reminds the member to post it by hand. Null otherwise and from
  /// older servers.
  final String? deliveryMode;

  /// A post the member posts by hand: the server says so, or every row is a
  /// reminder row.
  bool get isReminder =>
      deliveryMode == reminderDeliveryMode ||
      (platformResults.isNotEmpty &&
          platformResults.every((result) => result.isReminder));

  /// The post's per-platform copies when the server echoes them; empty from
  /// older APIs and for posts without copies.
  final Map<String, String> platformVideoS3Keys;

  factory QueuedPostResult.fromJson(
    Map<String, Object?> json, {
    bool idempotentReplay = false,
  }) {
    final rawPlatformVideos = json['platformVideoS3Keys'];
    return QueuedPostResult(
      id: json['id'] as String,
      videoS3Key: json['videoS3Key'] as String,
      platforms: (json['platforms'] as List<dynamic>)
          .map((value) => '$value')
          .toList(),
      status: json['status'] as String,
      idempotentReplay: idempotentReplay,
      platformResults: (json['platformResults'] as List<dynamic>? ?? const [])
          .whereType<Map<String, Object?>>()
          .map(PostPlatformResult.fromJson)
          .toList(),
      platformVideoS3Keys: rawPlatformVideos is Map
          ? {
              for (final entry in rawPlatformVideos.entries)
                if (entry.key is String &&
                    entry.value is String &&
                    (entry.value as String).isNotEmpty)
                  entry.key as String: entry.value as String,
            }
          : const {},
      deliveryMode: json['deliveryMode'] == reminderDeliveryMode
          ? reminderDeliveryMode
          : null,
    );
  }
}

/// The largest lead a change rule may name (one year). Anything above it is
/// treated as malformed so a nonsense number cannot overflow a [Duration].
const _maxChangeRuleSeconds = 366 * 24 * 60 * 60;

/// How long before its scheduled time each change to a waiting post closes,
/// as the server reports it per post (`changeRules`). The server still owns
/// the final check; the app hides or disables an action once it closes.
///
/// A post without rules comes from an older server. The app then keeps the
/// rules it had before per-post rules existed (see `post_change_window.dart`).
class PostChangeRules {
  const PostChangeRules({
    required this.captionEditLead,
    this.rescheduleLead,
    this.cancelLead,
  });

  /// The caption can change while more than this is left.
  final Duration captionEditLead;

  /// The time can change while more than this is left; null means it never
  /// closes for a waiting post, including an overdue one.
  final Duration? rescheduleLead;

  /// The post can be canceled while more than this is left; null means it
  /// never closes for a waiting post, including an overdue one.
  final Duration? cancelLead;

  /// Reads `changeRules`. Null when it is missing, not an object, or any of
  /// its three fields is missing or malformed: a partly readable object is
  /// not trusted at all.
  static PostChangeRules? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    const rescheduleKey = 'rescheduleClosesSecondsBefore';
    const cancelKey = 'cancelClosesSecondsBefore';
    final caption = raw['captionEditClosesSecondsBefore'];
    final reschedule = raw[rescheduleKey];
    final cancel = raw[cancelKey];
    // Every field must be present. The caption always closes at some point,
    // so only the reschedule and cancel leads may be null.
    if (!raw.containsKey(rescheduleKey) ||
        !raw.containsKey(cancelKey) ||
        !_isLeadSeconds(caption) ||
        (reschedule != null && !_isLeadSeconds(reschedule)) ||
        (cancel != null && !_isLeadSeconds(cancel))) {
      return null;
    }
    Duration? lead(Object? seconds) =>
        seconds is int ? Duration(seconds: seconds) : null;
    return PostChangeRules(
      captionEditLead: lead(caption)!,
      rescheduleLead: lead(reschedule),
      cancelLead: lead(cancel),
    );
  }

  /// A whole, non-negative number of seconds within [_maxChangeRuleSeconds].
  static bool _isLeadSeconds(Object? value) =>
      value is int && value >= 0 && value <= _maxChangeRuleSeconds;

  @override
  bool operator ==(Object other) =>
      other is PostChangeRules &&
      other.captionEditLead == captionEditLead &&
      other.rescheduleLead == rescheduleLead &&
      other.cancelLead == cancelLead;

  @override
  int get hashCode => Object.hash(captionEditLead, rescheduleLead, cancelLead);

  @override
  String toString() =>
      'PostChangeRules(caption: $captionEditLead, reschedule: $rescheduleLead, cancel: $cancelLead)';
}

class ScheduledPostResult {
  const ScheduledPostResult({
    required this.id,
    required this.caption,
    required this.videoS3Key,
    required this.platforms,
    required this.scheduledAt,
    required this.status,
    required this.createdAt,
    this.updatedAt,
    this.platformSettings = const {},
    this.userId,
    this.publishedAt,
    this.platformResults = const [],
    this.changeRules,
    this.sendGroupId,
  });

  final String id;
  final String caption;
  final String videoS3Key;
  final List<String> platforms;
  final DateTime scheduledAt;
  final String status;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final Map<String, Object?> platformSettings;
  final String? userId;
  final DateTime? publishedAt;
  final List<PostPlatformResult> platformResults;

  /// The server's change windows for this post; null from older servers.
  final PostChangeRules? changeRules;

  /// See [PostSummaryResult.sendGroupId].
  final String? sendGroupId;

  factory ScheduledPostResult.fromJson(Map<String, Object?> json) {
    String? optionalString(Object? value) {
      if (value is! String || value.trim().isEmpty) return null;
      return value.trim();
    }

    DateTime? optionalDate(Object? value) {
      final date = optionalString(value);
      return date == null ? null : DateTime.tryParse(date);
    }

    final scheduledAt = json['scheduledAt'];
    final createdAt = json['createdAt'];

    if (scheduledAt is! String || scheduledAt.trim().isEmpty) {
      throw const ApiException('Scheduled post is missing scheduledAt');
    }

    if (createdAt is! String || createdAt.trim().isEmpty) {
      throw const ApiException('Scheduled post is missing createdAt');
    }

    return ScheduledPostResult(
      id: json['id'] as String,
      caption: json['caption'] as String,
      videoS3Key: json['videoS3Key'] as String,
      platforms: (json['platforms'] as List<dynamic>)
          .map((value) => '$value')
          .toList(),
      scheduledAt: DateTime.parse(scheduledAt),
      status: json['status'] as String,
      createdAt: DateTime.parse(createdAt),
      updatedAt: optionalDate(json['updatedAt']),
      platformSettings: json['platformSettings'] is Map<String, Object?>
          ? json['platformSettings'] as Map<String, Object?>
          : const {},
      userId: optionalString(json['userId']),
      publishedAt: optionalDate(json['publishedAt']),
      platformResults: (json['platformResults'] as List<dynamic>? ?? const [])
          .whereType<Map<String, Object?>>()
          .map(PostPlatformResult.fromJson)
          .toList(),
      changeRules: PostChangeRules.tryFromJson(json['changeRules']),
      sendGroupId:
          PostSummaryResult._readSendGroupId(json['sendGroupId']),
    );
  }
}

/// What the server found about the first comment it posts under an
/// automatic channel's post (API 2026-12-18, `firstComment.status` on a
/// platform result): it checks the comments under the post after it goes up
/// and pins the comment on TikTok.
enum PostFirstCommentStatus {
  /// Still checking: the comment is not under the post yet.
  waiting('WAITING'),

  /// The comment is under the post.
  posted('POSTED'),

  /// The comment is under the TikTok post and pinned.
  pinned('PINNED'),

  /// The comment is under the TikTok post, but pinning it failed.
  pinFailed('PIN_FAILED'),

  /// The platform refused the comment; the member can paste it by hand.
  notPosted('NOT_POSTED'),

  /// The comment was not found under the post by the deadline.
  unconfirmed('UNCONFIRMED');

  const PostFirstCommentStatus(this.apiValue);

  final String apiValue;

  /// The status of a platform result's `firstComment` object; null when it
  /// is missing (no first comment, not checked, an older server) or names a
  /// status this build does not know.
  static PostFirstCommentStatus? tryParse(Object? value) {
    if (value is! Map) return null;
    final status = value['status'];
    if (status is! String) return null;
    final normalized = status.trim().toUpperCase();
    for (final candidate in values) {
      if (candidate.apiValue == normalized) return candidate;
    }
    return null;
  }
}

/// A post in any state (queued, publishing, published, failed). Unlike
/// [ScheduledPostResult] the schedule and publish times are optional so it also
/// represents post-now items, which the Home dashboard lists as latest posts.
class PostPlatformResult {
  const PostPlatformResult({
    required this.postId,
    required this.platform,
    required this.status,
    this.externalPostId,
    this.errorMessage,
    this.deliveryOutcome,
    this.publishedAt,
    this.views = 0,
    this.likes = 0,
    this.refunded = false,
    this.stats,
    this.deliveryMode,
    this.memberAction,
    this.memberNotifiedAt,
    this.memberConfirmedAt,
    this.firstCommentStatus,
  });

  final String postId;
  final String platform;
  final String status;
  final String? externalPostId;
  final String? errorMessage;
  final String? deliveryOutcome;
  final DateTime? publishedAt;
  final int views;
  final int likes;

  /// The post credit for this platform was given back because the post never
  /// reached it. Only an explicit `true` counts; older servers omit it.
  final bool refunded;

  /// Post stats for this channel (paid plans, while stats are on); null
  /// otherwise and from older servers.
  final PostPlatformStats? stats;

  /// `REMINDER` for a row of a reminder post (API 2026-12-16): the member
  /// posts it by hand. Such a row stays PENDING until the member says
  /// POSTED, so nothing reads as published before that. Null otherwise.
  final String? deliveryMode;

  /// A reminder row's step: waiting for its time, pushed and waiting for
  /// the member, or the member's answer / expiry. Null on a reminder row
  /// PostDee could not send ([ReminderState.notSent]) and on other rows.
  final ReminderState? memberAction;
  final DateTime? memberNotifiedAt;
  final DateTime? memberConfirmedAt;

  /// What the server found about this automatic channel's first comment
  /// (2026-12-18); null when the channel carries none, the server could not
  /// check it, or the server is older.
  final PostFirstCommentStatus? firstCommentStatus;

  /// A row the member posts by hand: the server says so, or the row is a
  /// reminder kind's (2026-12-17, [reminderPlatformCodes]).
  bool get isReminder =>
      deliveryMode == reminderDeliveryMode || isReminderPlatformCode(platform);

  /// A reminder row's state, [ReminderState.notSent] when PostDee could not
  /// send it; null for other rows.
  ReminderState? get reminderState => !isReminder
      ? null
      : memberAction ?? ReminderState.notSent;

  factory PostPlatformResult.fromJson(Map<String, Object?> json) {
    String? optionalString(Object? value) {
      if (value is! String || value.trim().isEmpty) return null;
      return value.trim();
    }

    final rawPublishedAt = optionalString(json['publishedAt']);

    return PostPlatformResult(
      postId: json['postId'] as String? ?? '',
      platform: json['platform'] as String? ?? '',
      status: json['status'] as String? ?? '',
      externalPostId: optionalString(json['externalPostId']),
      errorMessage: optionalString(json['errorMessage']),
      deliveryOutcome: optionalString(json['deliveryOutcome']),
      publishedAt:
          rawPublishedAt == null ? null : DateTime.tryParse(rawPublishedAt),
      views: json['views'] as int? ?? 0,
      likes: json['likes'] as int? ?? 0,
      refunded: json['refunded'] == true,
      stats: PostPlatformStats.tryParse(json['stats']),
      deliveryMode: json['deliveryMode'] == reminderDeliveryMode
          ? reminderDeliveryMode
          : null,
      memberAction: _readMemberAction(json['memberAction']),
      memberNotifiedAt: _readReminderTime(json['memberNotifiedAt']),
      memberConfirmedAt: _readReminderTime(json['memberConfirmedAt']),
      firstCommentStatus:
          PostFirstCommentStatus.tryParse(json['firstComment']),
    );
  }
}

class PostSummaryResult {
  const PostSummaryResult({
    required this.id,
    required this.caption,
    required this.videoS3Key,
    required this.platforms,
    required this.status,
    required this.createdAt,
    this.updatedAt,
    this.platformSettings = const {},
    this.scheduledAt,
    this.publishedAt,
    this.platformResults = const [],
    this.videoUrl,
    this.coverImageUrl,
    this.coverImageS3Key,
    this.coverFrameTimeMs,
    this.platformAccountNames = const {},
    this.thumbnailUrl,
    this.mediaDeletedAt,
    this.changeRules,
    this.accountSet,
    this.sendGroupId,
  });

  final String id;
  final String caption;
  final String videoS3Key;
  final List<String> platforms;
  final String status;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final Map<String, Object?> platformSettings;
  final DateTime? scheduledAt;
  final DateTime? publishedAt;
  final List<PostPlatformResult> platformResults;

  /// Shared by the posts of one send that went as one post per channel
  /// (`post_send_groups.dart` shows those sent at the same time as one row).
  /// Null for a post sent on its own, and from older APIs.
  final String? sendGroupId;

  /// The account set (1..10) this post goes to, when the server knows it.
  /// Null from older APIs and for posts made without a connected account;
  /// such a post belongs to the member's primary set.
  final int? accountSet;
  final Uri? videoUrl;
  final Uri? coverImageUrl;
  final String? coverImageS3Key;
  final int? coverFrameTimeMs;

  /// The server's change windows for this post; null from older servers,
  /// which keep the app's earlier rules.
  final PostChangeRules? changeRules;

  /// Signed link to the post's small still kept on the server. Unlike the
  /// cover and clip links it stays after [mediaDeletedAt]. Null for older
  /// posts and APIs.
  final Uri? thumbnailUrl;

  /// When the server deleted the post's clip and cover (7 days after the
  /// post finished). Null while they are kept, and from older APIs.
  final DateTime? mediaDeletedAt;

  /// Display names of the social accounts this post was bound to, by
  /// platform, when the server knows them. Empty for older APIs.
  final Map<String, String> platformAccountNames;

  static Map<String, String> _readPlatformAccountNames(Object? value) {
    if (value is! Map) return const {};
    final result = <String, String>{};
    for (final entry in value.entries) {
      final platform = entry.key;
      final name = entry.value;
      if (platform is! String ||
          !_socialPlatformCodes.contains(platform) ||
          name is! String) {
        continue;
      }
      final trimmed = name.trim();
      if (trimmed.isNotEmpty && trimmed.length <= 256) {
        result[platform] = trimmed;
      }
    }
    return result.isEmpty ? const {} : Map.unmodifiable(result);
  }

  String effectiveCaption(String platform) {
    final settings = platformSettings[platform];
    return settings is Map && settings['caption'] is String
        ? settings['caption'] as String
        : caption;
  }

  bool get hasPlatformCaptions => platforms.any((platform) {
        final settings = platformSettings[platform];
        return settings is Map && settings['caption'] is String;
      });

  /// Lists keep a short preview; the detail shows each selected channel.
  String get captionPreview {
    if (hasPlatformCaptions) {
      for (final platform in platforms) {
        final text = effectiveCaption(platform).trim();
        if (text.isNotEmpty) return text;
      }
      return '';
    }
    return caption;
  }

  factory PostSummaryResult.fromJson(Map<String, Object?> json) {
    DateTime? parseDate(Object? value) =>
        value is String && value.trim().isNotEmpty
            ? DateTime.tryParse(value)
            : null;

    final createdAt = parseDate(json['createdAt']);
    Uri? parsePreviewUrl(Object? value) {
      if (value is! String) return null;
      final uri = Uri.tryParse(value.trim());
      return uri != null &&
              (uri.scheme == 'https' || uri.scheme == 'http') &&
              uri.host.isNotEmpty &&
              uri.userInfo.isEmpty
          ? uri
          : null;
    }

    final rawFrameTimeMs = json['coverFrameTimeMs'];
    final rawCoverKey = json['coverImageS3Key'];

    if (createdAt == null) {
      throw const ApiException('Post is missing createdAt');
    }

    return PostSummaryResult(
      id: json['id'] as String,
      caption: json['caption'] as String? ?? '',
      videoS3Key: json['videoS3Key'] as String? ?? '',
      platforms: (json['platforms'] as List<dynamic>? ?? const [])
          .map((value) => '$value')
          .toList(),
      status: json['status'] as String? ?? '',
      createdAt: createdAt,
      updatedAt: parseDate(json['updatedAt']),
      platformSettings: json['platformSettings'] is Map<String, Object?>
          ? json['platformSettings'] as Map<String, Object?>
          : const {},
      scheduledAt: parseDate(json['scheduledAt']),
      publishedAt: parseDate(json['publishedAt']),
      platformResults: (json['platformResults'] as List<dynamic>? ?? const [])
          .whereType<Map<String, Object?>>()
          .map(PostPlatformResult.fromJson)
          .toList(),
      videoUrl: parsePreviewUrl(json['videoUrl']),
      coverImageUrl: parsePreviewUrl(json['coverImageUrl']),
      coverImageS3Key: rawCoverKey is String && rawCoverKey.trim().isNotEmpty
          ? rawCoverKey.trim()
          : null,
      coverFrameTimeMs:
          rawFrameTimeMs is int && rawFrameTimeMs >= 0 ? rawFrameTimeMs : null,
      platformAccountNames:
          _readPlatformAccountNames(json['platformAccountNames']),
      thumbnailUrl: parsePreviewUrl(json['thumbnailUrl']),
      mediaDeletedAt: parseDate(json['mediaDeletedAt']),
      changeRules: PostChangeRules.tryFromJson(json['changeRules']),
      accountSet: _readSocialAccountSetNumber(json['accountSet']),
      sendGroupId: _readSendGroupId(json['sendGroupId']),
    );
  }

  static String? _readSendGroupId(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty || trimmed.length > 128 ? null : trimmed;
  }
}

// THREADS (2026-12-01) is listed by the API only for an app that sends
// [postDeePlatformsHeader]; it is always the last automatic entry. The
// reminder kinds (2026-12-17, [reminderPlatformCodes]) come after it, only
// for an app that names them.
const _socialPlatformCodes = {
  'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS',
  ...reminderPlatformCodes,
};

/// Request header naming the platforms beyond the original four that this
/// app can show. Installed builds before Threads refuse a fifth platform in
/// publishing readiness, so the API lists `THREADS` only for a request that
/// carries this header (API.md, "Threads"). Since 2026-12-18 it also names
/// each reminder kind ([reminderPlatformCodes]): the API lists, adds and
/// posts to only the reminder platforms an app names (API.md, "Reminder
/// channels"). The `REMINDER` token of 2026-12-16 builds means nothing now.
const postDeePlatformsHeader = 'X-PostDee-Platforms';
const postDeeListedPlatforms =
    'THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP';

/// Owner-scoped Calendar activity, including immediate posts without a schedule.
/// One page of Calendar activity, newest created first.
class CalendarPostPage {
  const CalendarPostPage({required this.posts, this.nextCursor});

  final List<CalendarPostResult> posts;

  /// Null on the last page, or when an older API returned the full history.
  final String? nextCursor;
}

class CalendarPostResult extends PostSummaryResult {
  const CalendarPostResult({
    required super.id,
    required super.caption,
    required super.videoS3Key,
    required super.platforms,
    required super.status,
    required super.createdAt,
    super.updatedAt,
    super.platformSettings,
    super.scheduledAt,
    super.publishedAt,
    super.platformResults,
    super.videoUrl,
    super.coverImageUrl,
    super.coverImageS3Key,
    super.coverFrameTimeMs,
    super.platformAccountNames,
    super.thumbnailUrl,
    super.mediaDeletedAt,
    super.changeRules,
    super.accountSet,
    super.sendGroupId,
    this.userId,
  }) : _scheduledPost = null;

  CalendarPostResult.fromScheduledPost(ScheduledPostResult post)
      : userId = post.userId,
        _scheduledPost = post,
        super(
          id: post.id,
          caption: post.caption,
          videoS3Key: post.videoS3Key,
          platforms: post.platforms,
          status: post.status,
          createdAt: post.createdAt,
          updatedAt: post.updatedAt,
          platformSettings: post.platformSettings,
          scheduledAt: post.scheduledAt,
          publishedAt: post.publishedAt,
          platformResults: post.platformResults,
          changeRules: post.changeRules,
          sendGroupId: post.sendGroupId,
        );

  final String? userId;
  final ScheduledPostResult? _scheduledPost;

  factory CalendarPostResult.fromJson(Map<String, Object?> json) {
    final post = PostSummaryResult.fromJson(json);
    final rawUserId = json['userId'];
    return CalendarPostResult(
      id: post.id,
      caption: post.caption,
      videoS3Key: post.videoS3Key,
      platforms: post.platforms,
      status: post.status,
      createdAt: post.createdAt,
      updatedAt: post.updatedAt,
      platformSettings: post.platformSettings,
      scheduledAt: post.scheduledAt,
      publishedAt: post.publishedAt,
      platformResults: post.platformResults,
      videoUrl: post.videoUrl,
      coverImageUrl: post.coverImageUrl,
      coverImageS3Key: post.coverImageS3Key,
      coverFrameTimeMs: post.coverFrameTimeMs,
      platformAccountNames: post.platformAccountNames,
      thumbnailUrl: post.thumbnailUrl,
      mediaDeletedAt: post.mediaDeletedAt,
      changeRules: post.changeRules,
      accountSet: post.accountSet,
      sendGroupId: post.sendGroupId,
      userId: rawUserId is String && rawUserId.trim().isNotEmpty
          ? rawUserId.trim()
          : null,
    );
  }

  /// Preserve the strict scheduled DTO for legacy callbacks and queue APIs.
  /// Immediate activity has no scheduled equivalent.
  ScheduledPostResult? toScheduledPost() {
    final schedule = scheduledAt;
    if (schedule == null) return null;
    return _scheduledPost ??
        ScheduledPostResult(
          id: id,
          caption: caption,
          videoS3Key: videoS3Key,
          platforms: platforms,
          scheduledAt: schedule,
          status: status,
          createdAt: createdAt,
          updatedAt: updatedAt,
          platformSettings: platformSettings,
          userId: userId,
          publishedAt: publishedAt,
          platformResults: platformResults,
          changeRules: changeRules,
          sendGroupId: sendGroupId,
        );
  }
}

enum TikTokPrivacyLevel {
  publicToEveryone('PUBLIC_TO_EVERYONE'),
  mutualFollowFriends('MUTUAL_FOLLOW_FRIENDS'),
  followerOfCreator('FOLLOWER_OF_CREATOR'),
  selfOnly('SELF_ONLY');

  const TikTokPrivacyLevel(this.apiValue);
  final String apiValue;
}

const _tikTokPublishingOptionsMessage =
    'ตรวจสอบตัวเลือกการโพสต์ TikTok ไม่สำเร็จ กรุณาลองใหม่';
final _tikTokCreatorRevisionPattern = RegExp(r'^[0-9a-f]{64}$');

ApiException _invalidTikTokPublishingOptions() => const ApiException(
      _tikTokPublishingOptionsMessage,
      code: 'TIKTOK_PUBLISHING_OPTIONS_INVALID',
    );

class TikTokCreatorInfo {
  const TikTokCreatorInfo({
    required this.creatorAvatarUrl,
    required this.creatorUsername,
    required this.creatorNickname,
    required this.privacyLevelOptions,
    required this.commentDisabled,
    required this.duetDisabled,
    required this.stitchDisabled,
    required this.maxVideoPostDurationSec,
  });

  final String creatorAvatarUrl;
  final String creatorUsername;
  final String creatorNickname;
  final List<TikTokPrivacyLevel> privacyLevelOptions;
  final bool commentDisabled;
  final bool duetDisabled;
  final bool stitchDisabled;
  final int maxVideoPostDurationSec;

  factory TikTokCreatorInfo.fromJson(Map<String, Object?> json) {
    final rawPrivacy = json['privacyLevelOptions'];
    final maximum = json['maxVideoPostDurationSec'];
    if (json['creatorAvatarUrl'] is! String ||
        json['creatorUsername'] is! String ||
        json['creatorNickname'] is! String ||
        rawPrivacy is! List ||
        rawPrivacy.isEmpty ||
        json['commentDisabled'] is! bool ||
        json['duetDisabled'] is! bool ||
        json['stitchDisabled'] is! bool ||
        maximum is! int ||
        maximum <= 0) {
      throw _invalidTikTokPublishingOptions();
    }
    if ((json['creatorUsername'] as String).trim().isEmpty ||
        (json['creatorNickname'] as String).trim().isEmpty) {
      throw _invalidTikTokPublishingOptions();
    }
    final privacy = <TikTokPrivacyLevel>[];
    for (final value in rawPrivacy) {
      final matches =
          TikTokPrivacyLevel.values.where((level) => level.apiValue == value);
      if (matches.length != 1 || privacy.contains(matches.first)) {
        throw _invalidTikTokPublishingOptions();
      }
      privacy.add(matches.first);
    }
    return TikTokCreatorInfo(
      creatorAvatarUrl: json['creatorAvatarUrl'] as String,
      creatorUsername: json['creatorUsername'] as String,
      creatorNickname: json['creatorNickname'] as String,
      privacyLevelOptions: List.unmodifiable(privacy),
      commentDisabled: json['commentDisabled'] as bool,
      duetDisabled: json['duetDisabled'] as bool,
      stitchDisabled: json['stitchDisabled'] as bool,
      maxVideoPostDurationSec: maximum,
    );
  }
}

class TikTokPublishingOptionsResult {
  const TikTokPublishingOptionsResult({
    required this.connectionId,
    required this.creatorInfoRevision,
    required this.creatorInfo,
  });

  final String connectionId;
  final String creatorInfoRevision;
  final TikTokCreatorInfo creatorInfo;

  factory TikTokPublishingOptionsResult.fromJson(Map<String, Object?> json) {
    final connectionId = json['connectionId'];
    final revision = json['creatorInfoRevision'];
    final info = json['creatorInfo'];
    if (json['status'] != 'ok' ||
        connectionId is! String ||
        connectionId.trim().isEmpty ||
        revision is! String ||
        !_tikTokCreatorRevisionPattern.hasMatch(revision) ||
        info is! Map<String, Object?>) {
      throw _invalidTikTokPublishingOptions();
    }
    return TikTokPublishingOptionsResult(
      connectionId: connectionId,
      creatorInfoRevision: revision,
      creatorInfo: TikTokCreatorInfo.fromJson(info),
    );
  }
}

/// The newest posts and, read in the same request, the reminder posts that
/// wait for the member wherever they are in the list (server since
/// 2026-12-23): one waits for 7 days while newer posts push it off Home.
class RecentPostList extends UnmodifiableListView<PostSummaryResult> {
  RecentPostList(super.posts, {this.waitingReminderPosts});

  /// Null when the server does not send them.
  final List<PostSummaryResult>? waitingReminderPosts;
}
