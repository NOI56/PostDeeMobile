part of '../postdee_api_client.dart';

/// Reminder channels (API 2026-12-16, "Reminder channels" in API.md).
///
/// Meta's APIs cannot post to an Instagram personal account, a Facebook
/// personal profile or a Facebook group. A member may still add one as a
/// reminder channel, by name only. When a post to it is due the server
/// sends one push (`post_reminder`); the member opens PostDee, hands the
/// clip and caption to the Instagram or Facebook app, posts there, then
/// tells PostDee the result.
///
/// Since 2026-12-17 each reminder kind is a platform of its own
/// ([reminderPlatformCodes]), so an account set may hold an automatic
/// Instagram account next to a personal one, and a Facebook Page next to a
/// profile and a group, one of each kind per set. The app names every kind
/// in [postDeePlatformsHeader], so the server lists them (with
/// [SocialConnectionResult.deliveryMode] `REMINDER`) and accepts posts to
/// them. Everything here is additive: an older server sends none of it. A
/// server of 2026-12-16 listed a reminder channel under `INSTAGRAM_REELS` or
/// `FACEBOOK_REELS` with `deliveryMode` `REMINDER`; [reminderEntryPlatform]
/// reads such an entry as its kind.

/// `deliveryMode` of a reminder channel, a reminder post and its rows.
const reminderDeliveryMode = 'REMINDER';

/// The API platform values of the reminder kinds (2026-12-17), in display
/// order: an Instagram personal account, a Facebook profile and a Facebook
/// group.
const reminderPlatformCodes = [
  'INSTAGRAM_PERSONAL',
  'FACEBOOK_PROFILE',
  'FACEBOOK_GROUP',
];

/// Whether [platform] (an API value) is a reminder kind.
bool isReminderPlatformCode(String platform) =>
    reminderPlatformCodes.contains(platform);

/// The automatic platform whose app a reminder kind is posted in:
/// `INSTAGRAM_REELS` for an Instagram personal account, `FACEBOOK_REELS` for
/// a Facebook profile or group. Any other value comes back as it is.
String platformBrandCode(String platform) => switch (platform) {
      'INSTAGRAM_PERSONAL' => 'INSTAGRAM_REELS',
      'FACEBOOK_PROFILE' || 'FACEBOOK_GROUP' => 'FACEBOOK_REELS',
      _ => platform,
    };

/// The platform value of a connection or readiness entry. A reminder kind
/// keeps its own value. An entry of a server from before 2026-12-17 put a
/// reminder channel under its brand with `deliveryMode` `REMINDER`; it is
/// read as its kind ([ReminderAccountKind.platform]): `accountKind` when it
/// belongs to that brand, else the brand's first kind. Every other entry
/// keeps its value.
Object? reminderEntryPlatform(
    Object? platform, Object? deliveryMode, Object? accountKind) {
  if (deliveryMode != reminderDeliveryMode ||
      (platform != 'INSTAGRAM_REELS' && platform != 'FACEBOOK_REELS')) {
    return platform;
  }
  final kind = ReminderAccountKind.fromApi(accountKind);
  if (kind != null && kind.brandPlatform == platform) return kind.platform;
  return platform == 'INSTAGRAM_REELS'
      ? ReminderAccountKind.personal.platform
      : ReminderAccountKind.profile.platform;
}

/// The `POST /devices` capability of an app that shows the reminder screen
/// for the reminder platforms (2026-12-18; the `reminders` of 2026-12-16
/// builds no longer counts). A device without it gets a push that asks the
/// member to update PostDee.
const reminderDeviceCapability = 'reminder_platforms';

/// What this build tells `POST /devices` it can show: the reminder screen
/// only in the Android app, which can hand a clip to another app. The
/// website and the iPhone app send nothing, so they get the "update" push.
List<String>? reminderDeviceCapabilities({
  bool isWeb = kIsWeb,
  bool Function()? isAndroid,
}) =>
    !isWeb && (isAndroid ?? _platformIsAndroid)()
        ? const [reminderDeviceCapability]
        : null;

bool _platformIsAndroid() => Platform.isAndroid;

// Answers of the reminder channel routes and of POST /posts.
const reminderChannelsDisabledCode = 'REMINDER_CHANNELS_DISABLED';
const reminderChannelSeparatePostCode = 'REMINDER_CHANNEL_SEPARATE_POST';
const reminderChannelAppUpdateRequiredCode =
    'REMINDER_CHANNEL_APP_UPDATE_REQUIRED';
const reminderChannelPlatformUnsupportedCode =
    'REMINDER_CHANNEL_PLATFORM_UNSUPPORTED';
const reminderChannelNameInvalidCode = 'REMINDER_CHANNEL_NAME_INVALID';
const reminderChannelKindInvalidCode = 'REMINDER_CHANNEL_KIND_INVALID';
const reminderChannelChangeEmptyCode = 'REMINDER_CHANNEL_CHANGE_EMPTY';
const reminderChannelNotFoundCode = 'REMINDER_CHANNEL_NOT_FOUND';
const socialSlotOccupiedCode = 'SOCIAL_SLOT_OCCUPIED';

// Answers of the member's reminder routes.
const reminderPostNotFoundCode = 'REMINDER_POST_NOT_FOUND';
const reminderResultInvalidCode = 'REMINDER_RESULT_INVALID';
const reminderNotDueCode = 'REMINDER_NOT_DUE';
const reminderAlreadyFinishedCode = 'REMINDER_ALREADY_FINISHED';

// A reminder row's platform result `errorMessage`.
const reminderNotPostedError = 'REMINDER_NOT_POSTED';
const reminderExpiredError = 'REMINDER_EXPIRED';
const reminderChannelRemovedError = 'REMINDER_CHANNEL_REMOVED';
const reminderNotSentError = 'REMINDER_NOT_SENT';

/// The longest reminder channel name the API accepts, in characters.
const reminderChannelNameMaxLength = 60;

/// The member's name for a reminder channel as the API checks it: trimmed,
/// 1-60 characters, no control characters. Null when it is not usable.
String? readReminderChannelName(String value) {
  final name = value.trim();
  if (name.isEmpty ||
      name.runes.length > reminderChannelNameMaxLength ||
      RegExp('[\u0000-\u001f\u007f]').hasMatch(name)) {
    return null;
  }
  return name;
}

/// Which kind of account a reminder channel is.
enum ReminderAccountKind {
  /// An Instagram personal account.
  personal('PERSONAL'),

  /// A Facebook personal profile.
  profile('PROFILE'),

  /// A Facebook group the member posts in.
  group('GROUP');

  const ReminderAccountKind(this.apiValue);

  final String apiValue;

  /// The API platform value of this kind (2026-12-17), for example
  /// `INSTAGRAM_PERSONAL`.
  String get platform => switch (this) {
        personal => 'INSTAGRAM_PERSONAL',
        profile => 'FACEBOOK_PROFILE',
        group => 'FACEBOOK_GROUP',
      };

  /// The automatic platform whose app this kind is posted in
  /// ([platformBrandCode]).
  String get brandPlatform => platformBrandCode(platform);

  static ReminderAccountKind? fromApi(Object? value) {
    for (final kind in values) {
      if (kind.apiValue == value) return kind;
    }
    return null;
  }

  /// The kind whose [platform] is [value]; null for any other value.
  static ReminderAccountKind? fromPlatform(Object? value) {
    for (final kind in values) {
      if (kind.platform == value) return kind;
    }
    return null;
  }
}

/// Where a reminder row is: before its time, pushed and waiting for the
/// member, or finished. [notSent] means PostDee could not send the reminder
/// (its credit came back); a platform result says so by having no
/// `memberAction`.
enum ReminderState {
  waiting('WAITING'),
  due('DUE'),
  posted('POSTED'),
  notPosted('NOT_POSTED'),
  expired('EXPIRED'),
  notSent('NOT_SENT');

  const ReminderState(this.apiValue);

  final String apiValue;

  /// No answer can change it any more.
  bool get isFinal => this != waiting && this != due;

  static ReminderState? fromApi(Object? value) {
    for (final state in values) {
      if (state.apiValue == value) return state;
    }
    return null;
  }
}

/// The member's answer to a reminder.
enum ReminderResult {
  posted('POSTED'),
  notPosted('NOT_POSTED');

  const ReminderResult(this.apiValue);

  final String apiValue;
}

/// A platform result's `memberAction`: every state but [ReminderState.notSent],
/// which the API says by leaving it out.
ReminderState? _readMemberAction(Object? value) {
  final state = ReminderState.fromApi(value);
  return state == ReminderState.notSent ? null : state;
}

DateTime? _readReminderTime(Object? value) =>
    value is String && value.trim().isNotEmpty
        ? DateTime.tryParse(value.trim())
        : null;

/// One reminder channel of a reminder post (`GET /posts/:id/reminders`).
class PostReminder {
  const PostReminder({
    required this.platform,
    required this.caption,
    required this.state,
    this.displayName,
    this.accountKind,
    this.videoDownloadUrl,
    this.notifiedAt,
    this.expiresAt,
    this.confirmedAt,
    this.firstComment,
    this.note,
  });

  /// API platform value as the server sent it: a reminder kind such as
  /// `INSTAGRAM_PERSONAL`, or `INSTAGRAM_REELS` / `FACEBOOK_REELS` from a
  /// server before 2026-12-17. The result route takes it back unchanged.
  final String platform;

  /// The platform's own caption, ready to paste.
  final String caption;
  final ReminderState state;

  /// The member's name for the channel; the member's own data.
  final String? displayName;
  final ReminderAccountKind? accountKind;

  /// A short-lived https link to this platform's video file while PostDee
  /// keeps it. Never sent by the result answer.
  final Uri? videoDownloadUrl;
  final DateTime? notifiedAt;

  /// When the member's time to answer ends (only while [state] is due).
  final DateTime? expiresAt;
  final DateTime? confirmedAt;

  /// The text the member pastes as the first comment under the post
  /// (2026-12-18); null when the post has none, and from older servers.
  final String? firstComment;

  /// The member's private note to self for this post (2026-12-18), never
  /// posted or copied; null when the post has none, and from older servers.
  final String? note;

  /// Null when the entry has no platform or no known state.
  static PostReminder? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final platform = raw['platform'];
    final state = ReminderState.fromApi(raw['state']);
    if (platform is! String || platform.isEmpty || state == null) return null;
    final name = raw['displayName'];
    final caption = raw['caption'];
    return PostReminder(
      platform: platform,
      caption: caption is String ? caption : '',
      state: state,
      displayName: name is String && name.trim().isNotEmpty ? name.trim() : null,
      accountKind: ReminderAccountKind.fromPlatform(platform) ??
          ReminderAccountKind.fromApi(raw['accountKind']),
      videoDownloadUrl: _readDownloadUrl(raw['videoDownloadUrl']),
      notifiedAt: _readReminderTime(raw['notifiedAt']),
      expiresAt: _readReminderTime(raw['expiresAt']),
      confirmedAt: _readReminderTime(raw['confirmedAt']),
      firstComment: _readReminderText(raw['firstComment']),
      note: _readReminderText(raw['note']),
    );
  }

  /// A first comment or note as the server sent it; null when it is missing,
  /// not text or blank.
  static String? _readReminderText(Object? raw) =>
      raw is String && raw.trim().isNotEmpty ? raw : null;

  /// A plain https link only: the clip goes to a file on the phone.
  static Uri? _readDownloadUrl(Object? raw) {
    if (raw is! String) return null;
    final uri = Uri.tryParse(raw.trim());
    return uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri
        : null;
  }
}

/// `GET /posts/:id/reminders`.
class PostReminders {
  const PostReminders({
    required this.postId,
    required this.postStatus,
    required this.reminders,
  });

  final String postId;
  final String postStatus;
  final List<PostReminder> reminders;

  factory PostReminders.fromJson(Map<String, Object?> json) {
    final raw = json['reminders'];
    final postId = json['postId'];
    final status = json['postStatus'];
    if (raw is! List || postId is! String) {
      throw const ApiException('Reminder answer is missing its reminders',
          code: reminderPostNotFoundCode);
    }
    return PostReminders(
      postId: postId,
      postStatus: status is String ? status : '',
      reminders: List.unmodifiable(
          raw.map(PostReminder.tryParse).whereType<PostReminder>()),
    );
  }
}

/// `POST /posts/:id/reminders/:platform/result`.
class ReminderResultAnswer {
  const ReminderResultAnswer({
    required this.postId,
    required this.postStatus,
    this.reminder,
  });

  final String postId;
  final String postStatus;

  /// The row as it is now; null when the answer carried none.
  final PostReminder? reminder;

  factory ReminderResultAnswer.fromJson(Map<String, Object?> json) {
    final postId = json['postId'];
    final status = json['postStatus'];
    return ReminderResultAnswer(
      postId: postId is String ? postId : '',
      postStatus: status is String ? status : '',
      reminder: PostReminder.tryParse(json['reminder']),
    );
  }
}

/// A reminder post's first comment and note to self (2026-12-18): one of
/// each per post, kept in the `platformSettings` of every reminder platform
/// of the post. Automatic platforms never get them.
class ReminderPostTexts {
  const ReminderPostTexts({this.firstComment = '', this.note = ''});

  /// Empty when the post has none. The API takes up to 2,200 and 1,000
  /// UTF-16 code units ([String.length]) after trimming.
  final String firstComment;
  final String note;

  /// What [post] keeps, read from its first reminder platform's settings;
  /// null when the post has no reminder platform.
  static ReminderPostTexts? of(PostSummaryResult post) {
    for (final platform in post.platforms) {
      if (!isReminderPlatformCode(platform)) continue;
      final settings = post.platformSettings[platform];
      String read(String key) {
        final value = settings is Map ? settings[key] : null;
        return value is String ? value : '';
      }

      return ReminderPostTexts(
          firstComment: read('firstComment'), note: read('note'));
    }
    return null;
  }

  /// The `PATCH /posts/:id/caption` fields that turn [saved] into these
  /// texts: only the ones that changed, trimmed, and an emptied one as null,
  /// which removes it from every reminder platform of the post.
  Map<String, String?> changesFrom(ReminderPostTexts saved) {
    String? value(String text) {
      final trimmed = text.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    return {
      if (value(firstComment) != value(saved.firstComment))
        'firstComment': value(firstComment),
      if (value(note) != value(saved.note)) 'note': value(note),
    };
  }
}

/// What saving a reminder channel answers: the channel and the whole
/// connections list, as `GET /social-connections` gives it.
class ReminderChannelSaveResult {
  const ReminderChannelSaveResult({
    required this.connections,
    this.channel,
    this.setNumber,
  });

  final List<SocialConnectionResult> connections;
  final SocialConnectionResult? channel;

  /// The account set the channel was saved into.
  final int? setNumber;
}

/// The reminder channel and reminder post calls. A mixin of
/// [PostDeeApiClient] only, so test fakes that extend the client can answer
/// them.
mixin ReminderApiCalls {
  PostDeeApiClient get _client => this as PostDeeApiClient;

  /// Saves a reminder channel named [displayName] on [platform], a reminder
  /// kind's API value ([reminderPlatformCodes], which says the kind), into
  /// account set [setNumber], else the primary set. Answers
  /// `409 SOCIAL_SLOT_OCCUPIED` ([socialSlotOccupiedCode]) when the set
  /// already holds an account of that kind.
  Future<ReminderChannelSaveResult> createReminderChannel(
    String platform, {
    required String displayName,
    int? setNumber,
  }) async =>
      _readReminderChannelSave(await _client._postJson(
          '/social-connections/${Uri.encodeComponent(platform)}/reminder', {
        'displayName': displayName.trim(),
        if (setNumber != null) 'setNumber': setNumber,
      }));

  /// Renames the reminder channel of [platform] (a reminder kind's API
  /// value) in account set [setNumber], else the primary set. Its kind
  /// never changes.
  Future<ReminderChannelSaveResult> updateReminderChannel(
    String platform, {
    required String displayName,
    int? setNumber,
  }) async =>
      _readReminderChannelSave(await _client._patchJson(
          '/social-connections/${Uri.encodeComponent(platform)}/reminder', {
        'displayName': displayName.trim(),
        if (setNumber != null) 'setNumber': setNumber,
      }));

  /// The reminder channels of post [postId], with fresh clip links.
  Future<PostReminders> loadPostReminders(String postId) async =>
      PostReminders.fromJson(await _client._getJson(
          '/posts/${Uri.encodeComponent(postId)}/reminders'));

  /// Tells PostDee whether the member posted [platform] of [postId]. The
  /// same answer again is accepted; "not posted" cannot be undone.
  Future<ReminderResultAnswer> sendReminderResult(
    String postId,
    String platform,
    ReminderResult result,
  ) async =>
      ReminderResultAnswer.fromJson(await _client._postJson(
          '/posts/${Uri.encodeComponent(postId)}/reminders/'
          '${Uri.encodeComponent(platform)}/result',
          {'result': result.apiValue}));

  ReminderChannelSaveResult _readReminderChannelSave(
      Map<String, Object?> response) {
    final raw = response['reminderChannel'];
    SocialConnectionResult? channel;
    int? setNumber;
    if (raw is Map<String, Object?> && raw['platform'] is String) {
      try {
        channel = SocialConnectionResult.fromJson(raw);
      } on TypeError {
        channel = null;
      }
      setNumber = _readSocialAccountSetNumber(raw['setNumber']);
    }
    return ReminderChannelSaveResult(
      connections: _client._readRefreshedSocialConnections(response),
      channel: channel,
      setNumber: setNumber,
    );
  }
}
