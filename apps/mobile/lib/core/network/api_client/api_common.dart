part of '../postdee_api_client.dart';

const socialPublishingUnavailableCode = 'SOCIAL_PUBLISHING_UNAVAILABLE';
const platformSettingsUnsupportedCode = 'PLATFORM_SETTINGS_UNSUPPORTED';
const scheduledPostNotFoundCode = 'SCHEDULED_POST_NOT_FOUND';
const publishQueueUnavailableCode = 'PUBLISH_QUEUE_UNAVAILABLE';
const idempotentPostFailedCode = 'IDEMPOTENT_POST_FAILED';
const idempotencyKeyReusedCode = 'IDEMPOTENCY_KEY_REUSED';
const apiRequestTimeoutCode = 'API_REQUEST_TIMEOUT';

/// The client deadline for `DELETE /account`. The server answers only after
/// all of its cleanup: up to 5 s waiting for the owner's running work, then
/// removing queued posts, every connected social account at the publishing
/// services (each call may take up to 30 s), all stored media, the database
/// rows and the sign-in identity. That can take well over a minute on a slow
/// service, so the ordinary 20 s deadline would report "too slow" while the
/// deletion still runs. Each step is safe to repeat, so a retry after this
/// deadline is still correct.
const accountDeletionRequestTimeout = Duration(seconds: 120);

/// The pause before a read-only request that met a sleeping server tries once
/// more (see [PostDeeApiClient.coldStartReadRetryDelay]).
const defaultColdStartReadRetryDelay = Duration(seconds: 2);

/// How often an upload reads its `isCancelled` check while a request is on
/// its way, so Cancel closes that request within about this long.
const uploadCancelPollInterval = Duration(milliseconds: 200);

class ApiException implements Exception {
  const ApiException(this.message,
      {this.statusCode,
      this.code,
      this.postId,
      this.transferAvailable = false,
      this.facebookPages = const [],
      this.retryAfterSeconds,
      this.platformDailyLimit,
      this.alreadyLinkedPlace,
      this.freeWelcomeStatus,
      this.maxScheduleAheadDays});

  final String message;
  final int? statusCode;
  final String? code;
  final String? postId;

  /// True when `SOCIAL_ACCOUNT_ALREADY_LINKED` may be resolved by moving the
  /// social account here with the same connect nonce (API 2026-11-12+).
  final bool transferAvailable;

  /// The Pages a `SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED` answer offers; empty
  /// for every other answer.
  final List<SocialFacebookPageOption> facebookPages;

  /// How long a `SOCIAL_CONNECTION_PENDING` answer asks the app to wait
  /// before checking again; null for every other answer.
  final int? retryAfterSeconds;

  /// What a `PLATFORM_DAILY_LIMIT_REACHED` answer names; null for every
  /// other answer.
  final PlatformDailyLimitDetails? platformDailyLimit;

  /// Where a `SOCIAL_ACCOUNT_ALREADY_LINKED` answer says the account already
  /// is (API 2026-11-25+); null for every other answer and for older APIs,
  /// which meant another PostDee account.
  final SocialAccountLinkedPlace? alreadyLinkedPlace;

  /// The free plan's welcome grant as a `402 POST_LIMIT_REACHED` or
  /// `402 PAID_PLAN_REQUIRED` answer names it (API 2026-12-07+): used up
  /// (`ACTIVE`), expired, or the phone number already had one. Null for
  /// every other answer and for older APIs.
  final FreeWelcomeStatus? freeWelcomeStatus;

  /// The days a `SCHEDULE_LIMIT_EXCEEDED` answer allows
  /// (`maxScheduleAheadDays`, API 2026-12-09+). Null for every other answer,
  /// for older APIs and for a malformed value.
  final int? maxScheduleAheadDays;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Where the connect service keeps an account it refused to connect again.
/// [setNumber] is set only when it is one of the member's own account sets;
/// otherwise PostDee cannot say where it is.
class SocialAccountLinkedPlace {
  const SocialAccountLinkedPlace._(this.setNumber);

  final int? setNumber;

  bool get ownSet => setNumber != null;

  /// Reads `linkedTo` / `setNumber`. Null when the answer names no place
  /// (older APIs) or names one this app does not know.
  static SocialAccountLinkedPlace? fromJson(Map<String, Object?> json) {
    switch (json['linkedTo']) {
      case 'OWN_SET':
        final setNumber = json['setNumber'];
        return setNumber is int && setNumber > 0
            ? SocialAccountLinkedPlace._(setNumber)
            : const SocialAccountLinkedPlace._(null);
      case 'ELSEWHERE':
        return const SocialAccountLinkedPlace._(null);
      default:
        return null;
    }
  }
}

/// The API answers `409 PLATFORM_DAILY_LIMIT_REACHED` when a post would put
/// more posts (or TikTok inbox drafts, when [draft] is true) on one
/// connected account inside a rolling 24 hours than the platform allows.
/// Nothing was queued or charged.
class PlatformDailyLimitDetails {
  const PlatformDailyLimitDetails(
      {this.platform, this.limit, this.accountSet, this.draft = false});

  /// Platform API value, for example `TIKTOK`; null when the server sent
  /// none or an unreadable one.
  final String? platform;

  /// The platform's daily limit; null when missing or malformed.
  final int? limit;

  /// The account set the refused channel belongs to.
  final int? accountSet;

  /// True when the TikTok inbox draft limit was reached.
  final bool draft;

  factory PlatformDailyLimitDetails.fromJson(Map<String, Object?> json) {
    final platform = json['platform'];
    final limit = json['limit'];
    final accountSet = json['accountSet'];
    return PlatformDailyLimitDetails(
      platform: platform is String && platform.trim().isNotEmpty
          ? platform.trim()
          : null,
      limit: limit is int && limit > 0 ? limit : null,
      accountSet: readSocialAccountSetCount(accountSet),
      draft: json['draft'] == true,
    );
  }
}

class ApiHealthResult {
  const ApiHealthResult({
    required this.status,
    required this.service,
  });

  final String status;
  final String service;

  bool get isOk => status == 'ok';

  factory ApiHealthResult.fromJson(Map<String, Object?> json) =>
      ApiHealthResult(
        status: json['status'] as String,
        service: json['service'] as String,
      );
}

/// A picture a member sent in support chat. Its file is deleted after the
/// retention period; [expired] is then true and only the message stays.
class SupportImageResult {
  const SupportImageResult({
    required this.id,
    required this.width,
    required this.height,
    this.expired = false,
  });

  final String id;
  final int width;
  final int height;
  final bool expired;

  static SupportImageResult? tryParse(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final width = json['width'];
    final height = json['height'];
    if (id is! String || width is! int || height is! int || width < 1 || height < 1) {
      return null;
    }
    return SupportImageResult(
        id: id, width: width, height: height, expired: json['expired'] == true);
  }
}

/// One message in the member's support chat. `sender` is `MEMBER`, `TEAM`,
/// or `BOT` for Dot, the AI helper. [kind] is `TEXT`, `STICKER` (one of the
/// app's stickers, [stickerId]) or `IMAGE` (a member picture, [image]); an
/// older server sends text only.
class SupportMessageResult {
  const SupportMessageResult({
    required this.id,
    required this.sender,
    required this.body,
    required this.createdAt,
    this.kind = 'TEXT',
    this.stickerId,
    this.image,
  });

  final String id;
  final String sender;
  final String body;
  final DateTime createdAt;
  final String kind;
  final String? stickerId;
  final SupportImageResult? image;

  bool get isFromTeam => sender == 'TEAM';
  bool get isFromBot => sender == 'BOT';
  bool get isSticker => kind == 'STICKER';
  bool get isImage => kind == 'IMAGE';

  static SupportMessageResult? tryParse(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final sender = json['sender'];
    final body = json['body'];
    final createdAt = json['createdAt'] is String
        ? DateTime.tryParse(json['createdAt'] as String)
        : null;
    if (id is! String ||
        (sender != 'MEMBER' && sender != 'TEAM' && sender != 'BOT') ||
        body is! String ||
        createdAt == null) {
      return null;
    }
    // A sticker or picture message missing its details shows as text.
    final sticker = json['kind'] == 'STICKER' && json['sticker'] is String
        ? json['sticker'] as String
        : null;
    final image =
        json['kind'] == 'IMAGE' ? SupportImageResult.tryParse(json['image']) : null;
    return SupportMessageResult(
      id: id,
      sender: sender as String,
      body: body,
      createdAt: createdAt.toLocal(),
      kind: sticker != null ? 'STICKER' : image != null ? 'IMAGE' : 'TEXT',
      stickerId: sticker,
      image: image,
    );
  }
}

/// The team's email when the API names none; the support pages keep their
/// own `postDeeSupportEmail` with the same address.
const supportChatFallbackEmail = 'postdee.support@gmail.com';

/// A writing support chat route refused the member's plan (403): the chat is
/// for paid plans and the free plan emails [supportChatFallbackEmail].
const supportChatPaidPlanRequiredCode = 'SUPPORT_CHAT_PAID_PLAN_REQUIRED';

/// The member's support chat, or only the messages after a polling cursor.
class SupportChatResult {
  const SupportChatResult({
    required this.messages,
    this.threadStatus,
    this.cursor,
    this.botAvailable = false,
    this.botEnabled = true,
    this.teamRequested = false,
    this.teamTyping = false,
    this.canSend = true,
    this.supportEmail = supportChatFallbackEmail,
  });

  /// `WAITING_TEAM`, `WAITING_MEMBER` or `CLOSED`; null before the first message.
  final String? threadStatus;
  final List<SupportMessageResult> messages;

  /// Pass back as `after` to fetch only newer messages.
  final String? cursor;

  /// Dot is switched on for the app right now.
  final bool botAvailable;

  /// Dot may answer this conversation; only an administrator switches it off.
  final bool botEnabled;

  /// The member or Dot asked the team to look at this chat.
  final bool teamRequested;

  /// A team member typed a reply in the last few seconds.
  final bool teamTyping;

  /// The member's plan includes the chat (paid plans, 2026-12-09). When
  /// false the chat is read-only and the app shows [supportEmail] instead.
  /// A server from before then sends nothing, which means true.
  final bool canSend;

  /// The team's email address, shown when [canSend] is false.
  final String supportEmail;

  bool get botActive => botAvailable && botEnabled;
}

/// An open service notice that administrators publish while the app has a
/// problem. Resolved notices are never shown, so they are not parsed.
class ServiceIncidentResult {
  const ServiceIncidentResult({
    required this.id,
    required this.title,
    required this.message,
    required this.platforms,
    required this.stage,
    required this.updatedAt,
    this.titleEn,
    this.messageEn,
  });

  static const openStages = {'INVESTIGATING', 'IDENTIFIED', 'MONITORING'};
  static const knownPlatforms = {
    'TIKTOK',
    'YOUTUBE_SHORTS',
    'INSTAGRAM_REELS',
    'FACEBOOK_REELS',
    'THREADS',
  };

  final String id;
  final String title;
  final String message;

  /// Affected platform API values; empty means the whole app.
  final List<String> platforms;
  final String stage;
  final DateTime updatedAt;

  /// Optional English version (2026-12-08), present only when the
  /// administrator wrote both; null on older notices and older servers.
  final String? titleEn;
  final String? messageEn;

  bool get hasEnglish => titleEn != null && messageEn != null;

  /// What the notice says in [languageCode]: the text as written for a Thai
  /// app, the English version for any other language when there is one.
  String titleFor(String languageCode) =>
      languageCode != 'th' && hasEnglish ? titleEn! : title;

  String messageFor(String languageCode) =>
      languageCode != 'th' && hasEnglish ? messageEn! : message;

  /// Returns null for a malformed or closed notice so one bad entry cannot
  /// hide the others.
  static ServiceIncidentResult? tryParse(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final title = json['title'];
    final message = json['message'];
    final stage = json['stage'];
    final platforms = json['platforms'];
    final updatedAt =
        json['updatedAt'] is String ? DateTime.tryParse(json['updatedAt'] as String) : null;
    if (id is! String ||
        title is! String ||
        title.trim().isEmpty ||
        message is! String ||
        stage is! String ||
        !openStages.contains(stage) ||
        platforms is! List<Object?> ||
        updatedAt == null) {
      return null;
    }
    // The English pair is used only when both parts are there.
    final titleEn = json['titleEn'];
    final messageEn = json['messageEn'];
    final englishTitle = titleEn is String ? titleEn.trim() : '';
    final englishMessage = messageEn is String ? messageEn.trim() : '';
    final english = englishTitle.isNotEmpty && englishMessage.isNotEmpty;
    return ServiceIncidentResult(
      id: id,
      title: title.trim(),
      message: message.trim(),
      titleEn: english ? englishTitle : null,
      messageEn: english ? englishMessage : null,
      platforms: platforms
          .whereType<String>()
          .where(knownPlatforms.contains)
          .toList(growable: false),
      stage: stage,
      updatedAt: updatedAt.toLocal(),
    );
  }
}

class PlatformAnalyticsResult {
  const PlatformAnalyticsResult({
    required this.platform,
    required this.label,
    required this.views,
    required this.likes,
  });

  final String platform;
  final String label;
  final int views;
  final int likes;

  factory PlatformAnalyticsResult.fromJson(Map<String, Object?> json) =>
      PlatformAnalyticsResult(
        platform: json['platform'] as String,
        label: json['label'] as String,
        views: json['views'] as int,
        likes: json['likes'] as int,
      );
}

class DailyAnalyticsResult {
  const DailyAnalyticsResult({
    required this.date,
    required this.views,
    required this.likes,
  });

  final DateTime date;
  final int views;
  final int likes;

  factory DailyAnalyticsResult.fromJson(Map<String, Object?> json) =>
      DailyAnalyticsResult(
        date: DateTime.parse(json['date'] as String),
        views: json['views'] as int,
        likes: json['likes'] as int,
      );
}

class AnalyticsSummaryResult {
  const AnalyticsSummaryResult({
    required this.totalViews,
    required this.totalLikes,
    required this.platforms,
    this.range = '30d',
    this.daily = const [],
  });

  final String range;
  final int totalViews;
  final int totalLikes;
  final List<PlatformAnalyticsResult> platforms;
  final List<DailyAnalyticsResult> daily;

  factory AnalyticsSummaryResult.fromJson(Map<String, Object?> json) {
    final platforms = json['platforms'];

    if (platforms is! List<dynamic>) {
      throw const ApiException(
          'Analytics response is missing platform metrics');
    }

    return AnalyticsSummaryResult(
      range: json['range'] as String? ?? '30d',
      totalViews: json['totalViews'] as int,
      totalLikes: json['totalLikes'] as int,
      platforms: platforms
          .map((platform) => PlatformAnalyticsResult.fromJson(
              platform as Map<String, Object?>))
          .toList(),
      daily: (json['daily'] as List<dynamic>? ?? const [])
          .map((metric) =>
              DailyAnalyticsResult.fromJson(metric as Map<String, Object?>))
          .toList(),
    );
  }
}

/// The member's self-declared age confirmation (no date of birth). Anything
/// but an explicit `confirmed: true` reads as not confirmed.
class AgeConfirmationStatusResult {
  const AgeConfirmationStatusResult({
    required this.confirmed,
    this.confirmedAt,
  });

  final bool confirmed;
  final DateTime? confirmedAt;

  factory AgeConfirmationStatusResult.fromJson(Map<String, Object?> json) {
    final confirmed = json['confirmed'] == true;
    final confirmedAt = json['confirmedAt'];
    return AgeConfirmationStatusResult(
      confirmed: confirmed,
      confirmedAt: confirmed && confirmedAt is String
          ? DateTime.tryParse(confirmedAt)
          : null,
    );
  }
}
