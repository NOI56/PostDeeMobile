part of '../postdee_api_client.dart';

class GenerateCaptionRequest {
  const GenerateCaptionRequest({
    required this.keywords,
  });

  final List<String> keywords;

  Map<String, Object?> toJson() => {
        'keywords': keywords,
      };
}

class CaptionResult {
  const CaptionResult({
    required this.caption,
    required this.hashtags,
  });

  final String caption;
  final List<String> hashtags;

  factory CaptionResult.fromJson(Map<String, Object?> json) => CaptionResult(
        caption: json['caption'] as String,
        hashtags: (json['hashtags'] as List<dynamic>)
            .map((value) => '$value')
            .toList(),
      );
}

/// One part of a split set, for an opening line per part (2026-12-10).
/// [id] is `p1`, `p2`, ... in source order; the times are in the clip the AI
/// sees, which for a split set is the whole original clip.
class RealClipCaptionPart {
  const RealClipCaptionPart(
      {required this.id, required this.startSeconds, required this.endSeconds});

  final String id;
  final double startSeconds;
  final double endSeconds;

  Map<String, Object?> toJson() =>
      {'id': id, 'startSeconds': startSeconds, 'endSeconds': endSeconds};
}

class GenerateRealClipCaptionRequest {
  const GenerateRealClipCaptionRequest({
    this.audioS3Key,
    this.videoS3Key,
    this.guidance,
    this.captionLanguage = 'auto',
    this.appLanguage,
    this.selectedFrameKeys = const [],
    this.deleteAfterUse = false,
    this.writingStyle,
    this.platforms = const [],
    this.expectedCredits,
    this.pricingModel,
    this.captionTier = captionTierStandard,
    this.clientTimeout,
    this.cancelSignal,
    this.clientRequestId,
    this.parts = const [],
    this.selectedFrameSeconds = const [],
  }) : assert(
          (audioS3Key == null) != (videoS3Key == null),
          'Provide exactly one of audioS3Key or videoS3Key',
        );

  /// `standard` (1 credit per generation) or `smart` (2 per generation). Standard is
  /// omitted from the request so older servers see the original payload.
  final String captionTier;

  /// How long the app still waits for this request. The client closes the
  /// connection at the deadline, and sends it as `clientTimeoutMs` so the
  /// server stops a few seconds earlier with an uncharged timeout instead of
  /// a charged answer that arrives after the app has given up. Older servers
  /// ignore the field and rely on the closed connection.
  final Duration? clientTimeout;

  /// Completing this closes the request at once. Never sent to the server;
  /// like [clientTimeout], a connection that closes before the answer lets the
  /// server refund the reserved credits. A seller's confirmed Cancel goes
  /// through [PostDeeApiClient.cancelCaptionGeneration] first, which keeps
  /// the charge, and completes this only after that call has answered.
  final Future<void>? cancelSignal;

  /// The app's id for this one generation (16-64 URL-safe characters), so a
  /// confirmed Cancel can name it. Older servers ignore it.
  final String? clientRequestId;

  /// A split set's parts (2 to 30): the AI also writes one opening line for
  /// each ([RealClipCaptionResult.partOpenings]) at no extra cost. Older
  /// servers ignore it and answer without lines.
  final List<RealClipCaptionPart> parts;

  /// The second in the clip each of [selectedFrameKeys] was taken at, so the
  /// AI can tell which part a frame shows. Sent only with [parts] and only
  /// when it names every frame.
  final List<double> selectedFrameSeconds;

  /// Extracted M4A audio; preferred over uploading the full video.
  final String? audioS3Key;
  final String? videoS3Key;
  final String? guidance;

  /// Requested caption output language; auto follows the clip's language.
  final String captionLanguage;
  /// UI language is only the last fallback for Automatic caption output.
  final String? appLanguage;
  final List<String> selectedFrameKeys;
  final bool deleteAfterUse;
  final CaptionWritingStyle? writingStyle;
  final List<String> platforms;
  final int? expectedCredits;
  /// Explicitly confirms the generation price. Omit for legacy callers.
  final String? pricingModel;

  Map<String, Object?> toJson() => {
        if (audioS3Key != null) 'audioS3Key': audioS3Key,
        if (videoS3Key != null) 'videoS3Key': videoS3Key,
        if (guidance != null && guidance!.trim().isNotEmpty)
          'guidance': guidance,
        if (captionLanguage != 'auto') 'captionLanguage': captionLanguage,
        if (appLanguage != null) 'appLanguage': appLanguage,
        if (selectedFrameKeys.isNotEmpty)
          'selectedFrameKeys': selectedFrameKeys,
        if (deleteAfterUse) 'deleteAfterUse': true,
        if (writingStyle != null) 'writingStyle': writingStyle!.toJson(),
        if (platforms.isNotEmpty) 'platforms': platforms,
        if (expectedCredits != null) 'expectedCredits': expectedCredits,
        if (pricingModel != null) 'pricingModel': pricingModel,
        if (captionTier != captionTierStandard) 'captionTier': captionTier,
        if (clientRequestId != null) 'clientRequestId': clientRequestId,
        if (parts.length >= 2) ...{
          'parts': [for (final part in parts) part.toJson()],
          if (selectedFrameSeconds.isNotEmpty &&
              selectedFrameSeconds.length == selectedFrameKeys.length)
            'selectedFrameSeconds': selectedFrameSeconds,
        },
        if (clientTimeout != null && clientTimeout! > Duration.zero)
          'clientTimeoutMs': clientTimeout!.inMilliseconds,
      };
}

/// The server's answer to a seller's confirmed Cancel of an AI caption.
/// [cancelled] is false when there was nothing to cancel under that id (the
/// answer was already sent, or the request ended another way).
class CaptionGenerationCancelResult {
  const CaptionGenerationCancelResult({
    required this.cancelled,
    this.chargedCredits = 0,
  });

  final bool cancelled;

  /// Credits the cancelled generation kept; 0 when nothing had been reserved.
  final int chargedCredits;

  factory CaptionGenerationCancelResult.fromJson(Map<String, Object?> json) {
    final quota = json['quota'];
    return CaptionGenerationCancelResult(
      cancelled: json['cancelled'] == true,
      chargedCredits: quota is Map<String, Object?>
          ? _readOptionalNonNegativeInt(quota['chargedCredits']) ?? 0
          : 0,
    );
  }
}

/// A Cancel that has not answered by then falls back to closing the request.
const captionCancelRequestTimeout = Duration(seconds: 5);

const captionTierStandard = 'standard';
const captionTierSmart = 'smart';
const captionPricingPerGeneration = 'per_generation';

/// One AI generation costs the same for one or several selected channels.
int captionCreditsPerGeneration(String tier) => tier == captionTierSmart ? 2 : 1;

class RealClipCaptionContext {
  const RealClipCaptionContext({
    required this.selectedCaptionLanguage,
    required this.selectedTargetMarket,
    required this.selectedTone,
    required this.detectedSpokenLanguage,
    required this.suggestedCaptionLanguage,
    required this.suggestedTargetMarket,
  });

  static const fallback = RealClipCaptionContext(
    selectedCaptionLanguage: 'auto',
    selectedTargetMarket: 'auto',
    selectedTone: 'auto',
    detectedSpokenLanguage: 'auto',
    suggestedCaptionLanguage: 'auto',
    suggestedTargetMarket: 'auto',
  );

  final String selectedCaptionLanguage;
  final String selectedTargetMarket;
  final String selectedTone;
  final String detectedSpokenLanguage;
  final String suggestedCaptionLanguage;
  final String suggestedTargetMarket;

  factory RealClipCaptionContext.fromJson(Map<String, Object?> json) =>
      RealClipCaptionContext(
        selectedCaptionLanguage:
            json['selectedCaptionLanguage'] as String? ?? 'auto',
        selectedTargetMarket: json['selectedTargetMarket'] as String? ?? 'auto',
        selectedTone: json['selectedTone'] as String? ?? 'auto',
        detectedSpokenLanguage:
            json['detectedSpokenLanguage'] as String? ?? 'auto',
        suggestedCaptionLanguage:
            json['suggestedCaptionLanguage'] as String? ?? 'auto',
        suggestedTargetMarket:
            json['suggestedTargetMarket'] as String? ?? 'auto',
      );
}

class RealClipCaptionSource {
  const RealClipCaptionSource({
    required this.videoS3Key,
    required this.mode,
    required this.selectedFrameCount,
  });

  final String videoS3Key;
  final String mode;
  final int selectedFrameCount;

  factory RealClipCaptionSource.fromJson(Map<String, Object?> json) =>
      RealClipCaptionSource(
        videoS3Key: json['videoS3Key'] as String,
        mode: json['mode'] as String,
        selectedFrameCount: json['selectedFrameCount'] as int,
      );
}

class RealClipCaptionQuota {
  const RealClipCaptionQuota({
    required this.limit,
    required this.usedThisMonth,
    required this.remainingThisMonth,
    this.charged = true,
    this.usageRefreshPending = false,
    this.addonRemaining = 0,
    this.availableGenerations,
    this.requestedCredits,
    this.chargedCredits,
    this.expiresAt,
  });

  final int limit;
  final int usedThisMonth;
  final int remainingThisMonth;
  final bool charged;
  final bool usageRefreshPending;
  final int addonRemaining;
  final int? availableGenerations;

  /// Present on generation responses; older servers omit them.
  final int? requestedCredits;
  final int? chargedCredits;

  /// When a Basic member's welcome caption credits end (2026-12-07+); null
  /// for paid plans and older servers.
  final DateTime? expiresAt;

  factory RealClipCaptionQuota.fromJson(Map<String, Object?> json) =>
      RealClipCaptionQuota(
        limit: json['limit'] as int,
        usedThisMonth: json['usedThisMonth'] as int,
        remainingThisMonth: json['remainingThisMonth'] as int,
        charged: json['charged'] as bool? ?? true,
        usageRefreshPending: json['usageRefreshPending'] as bool? ?? false,
        addonRemaining: json['addonRemaining'] as int? ?? 0,
        availableGenerations: json['availableGenerations'] as int?,
        requestedCredits: _readOptionalNonNegativeInt(json['requestedCredits']),
        chargedCredits: _readOptionalNonNegativeInt(json['chargedCredits']),
        expiresAt: json['expiresAt'] is String
            ? DateTime.tryParse(json['expiresAt'] as String)?.toUtc()
            : null,
      );
}

int? _readOptionalNonNegativeInt(Object? value) =>
    value is int && value >= 0 ? value : null;

class CaptionQuotaResult {
  const CaptionQuotaResult({
    required this.plan,
    required this.quota,
    this.smartTierEnabled = false,
    this.perGenerationPricing = true,
    this.freeWelcome,
  });

  final String plan;
  final RealClipCaptionQuota quota;

  /// The Basic member's welcome credits (2026-12-07+); null for paid plans
  /// and older servers.
  final FreeWelcome? freeWelcome;

  /// Only a server that advertises an enabled Smart tier gets the mode picker;
  /// older servers and a disabled switch keep Standard only.
  final bool smartTierEnabled;

  /// Typed current fixtures default to the current contract. Network responses
  /// must explicitly advertise the model and its prices; old APIs parse false.
  final bool perGenerationPricing;

  bool get isPaid => plan == 'STARTER' || plan == 'PRO' || plan == 'BUSINESS';

  /// Whether the AI caption flow is open: every paid plan, and a Basic
  /// member while the welcome grant runs (the server decides it; Basic
  /// without an active grant stays paid-only, as before).
  bool get canUseCaptions =>
      isPaid || (plan == 'BASIC' && freeWelcome?.isActive == true);

  /// A Basic member using the welcome caption credits.
  bool get usesFreeWelcome => !isPaid && canUseCaptions;

  int get availableCount => !canUseCaptions
      ? 0
      : quota.availableGenerations ??
          quota.remainingThisMonth + quota.addonRemaining;

  /// The credits after a caption answered with its own [quota]. What that
  /// answer does not carry stays, the welcome grant included: without it a
  /// Basic member's remaining free credits read as none.
  CaptionQuotaResult afterCaption(String plan, RealClipCaptionQuota quota) =>
      CaptionQuotaResult(
        plan: plan,
        quota: quota,
        smartTierEnabled: smartTierEnabled,
        perGenerationPricing: perGenerationPricing,
        freeWelcome: plan == 'BASIC' ? freeWelcome : null,
      );

  factory CaptionQuotaResult.fromJson(Map<String, Object?> json) {
    final plan = json['plan'];
    final quota = json['quota'];
    if (plan is! String ||
        !const ['BASIC', 'STARTER', 'PRO', 'BUSINESS'].contains(plan) ||
        quota is! Map<String, Object?>) {
      throw const ApiException('Caption quota response is missing quota data');
    }
    final limit = quota['limit'];
    final used = quota['usedThisMonth'];
    final remaining = quota['remainingThisMonth'];
    final addon = quota['addonRemaining'];
    final available = quota['availableGenerations'];
    final charged = quota['charged'];
    final usageRefreshPending = quota['usageRefreshPending'];
    if (limit is! int ||
        used is! int ||
        remaining is! int ||
        limit < 0 ||
        used < 0 ||
        remaining < 0 ||
        remaining > limit ||
        (addon != null && (addon is! int || addon < 0)) ||
        (available != null && (available is! int || available < 0)) ||
        (charged != null && charged is! bool) ||
        (usageRefreshPending != null && usageRefreshPending is! bool)) {
      throw const ApiException('Caption quota response is invalid');
    }
    final perGenerationPricing = _readPerGenerationPricing(json);
    return CaptionQuotaResult(
      plan: plan,
      quota: RealClipCaptionQuota.fromJson(quota),
      smartTierEnabled: _readSmartTierEnabled(json['captionTiers'],
          perGenerationPricing: perGenerationPricing),
      perGenerationPricing: perGenerationPricing,
      freeWelcome: plan == 'BASIC' ? FreeWelcome.read(json['freeWelcome']) : null,
    );
  }
}

// Tolerant on purpose: an unknown or malformed tier list hides Smart instead
// of failing the whole quota read.
bool _readPerGenerationPricing(Map<String, Object?> json) {
  final tiers = json['captionTiers'];
  if (json['captionPricingModel'] != captionPricingPerGeneration ||
      tiers is! List) {
    return false;
  }
  final standard = tiers.whereType<Map>().where((tier) =>
      tier['id'] == captionTierStandard).toList();
  final smart = tiers.whereType<Map>().where((tier) =>
      tier['id'] == captionTierSmart).toList();
  return standard.length == 1 &&
      standard.single['enabled'] == true &&
      standard.single['creditsPerGeneration'] == 1 &&
      smart.length <= 1 &&
      smart.every((tier) => tier['enabled'] == false ||
          (tier['enabled'] == true && tier['creditsPerGeneration'] == 2));
}

bool _readSmartTierEnabled(Object? value, {bool perGenerationPricing = false}) {
  if (value is! List) return false;
  for (final tier in value) {
    if (tier is Map &&
        tier['id'] == captionTierSmart &&
        tier['enabled'] == true &&
        tier[perGenerationPricing ? 'creditsPerGeneration' : 'creditsPerChannel'] ==
            captionCreditsPerGeneration(captionTierSmart)) {
      return true;
    }
  }
  return false;
}

class RealClipCaptionResult {
  const RealClipCaptionResult({
    required this.caption,
    required this.captionOptions,
    required this.hooks,
    required this.hashtags,
    required this.seoKeywords,
    required this.searchTitle,
    required this.source,
    required this.quota,
    this.context = RealClipCaptionContext.fallback,
    this.model,
    this.isFallback = false,
    this.platformCaptions = const {},
    this.fallbackReason,
    this.captionTier,
    this.answeredBy,
    this.youtubeTitle,
    this.partOpenings = const {},
  });

  /// One opening line per part id of the request's `parts` (2026-12-10).
  /// Empty when none was asked for, the server is older, or the AI had
  /// nothing it could ground for a part.
  final Map<String, String> partOpenings;

  /// A separate YouTube Shorts title the AI wrote for this clip (2026-11-27).
  /// Null when the server sent none or one that fails the app's own check.
  final String? youtubeTitle;

  /// The requested mode and which model answered; older servers omit them.
  final String? captionTier;
  final String? answeredBy;

  /// Smart answered by the backup model (still charged the Smart price).
  bool get smartAnsweredByBackup =>
      captionTier == captionTierSmart && answeredBy == 'backup' && !isFallback;

  final String caption;
  final List<String> captionOptions;
  final List<String> hooks;
  final List<String> hashtags;
  final List<String> seoKeywords;
  final String searchTitle;
  final RealClipCaptionSource source;
  final RealClipCaptionQuota quota;
  final RealClipCaptionContext context;
  final String? model;
  final bool isFallback;
  final Map<String, CaptionResult> platformCaptions;
  final String? fallbackReason;

  factory RealClipCaptionResult.fromJson(Map<String, Object?> json) {
    final source = json['source'];
    final quota = json['quota'];

    if (source is! Map<String, Object?>) {
      throw const ApiException('Real-clip caption response is missing source');
    }

    if (quota is! Map<String, Object?>) {
      throw const ApiException('Real-clip caption response is missing quota');
    }

    final context = json['context'];

    return RealClipCaptionResult(
      caption: json['caption'] as String,
      captionOptions: _readStringList(json['captionOptions']),
      fallbackReason: json['fallbackReason'] as String?,
      captionTier: json['captionTier'] is String ? json['captionTier'] as String : null,
      answeredBy: json['answeredBy'] is String ? json['answeredBy'] as String : null,
      hooks: _readStringList(json['hooks']),
      hashtags: _readStringList(json['hashtags']),
      seoKeywords: _readStringList(json['seoKeywords']),
      searchTitle: json['searchTitle'] as String,
      youtubeTitle: readAiYoutubeTitle(json['youtubeTitle']),
      partOpenings: readAiPartOpenings(json['partOpenings']),
      model: json['model'] as String?,
      isFallback: json['isFallback'] as bool? ?? false,
      platformCaptions: json.containsKey('platformCaptions')
          ? _readPlatformCaptionResults(json['platformCaptions'])
          : const {},
      source: RealClipCaptionSource.fromJson(source),
      quota: RealClipCaptionQuota.fromJson(quota),
      context: context is Map<String, Object?>
          ? RealClipCaptionContext.fromJson(context)
          : RealClipCaptionContext.fallback,
    );
  }
}

/// The usable opening lines in a caption answer's `partOpenings`: string
/// values of `p1`-style ids, one line, at most 80 characters. Anything else
/// is dropped, never an error, because the caption itself is still good.
Map<String, String> readAiPartOpenings(Object? value) {
  if (value is! Map) return const {};
  final lines = <String, String>{};
  for (final entry in value.entries) {
    final id = entry.key;
    final text = entry.value;
    if (id is! String || !RegExp(r'^p[0-9]{1,2}$').hasMatch(id) ||
        text is! String) {
      continue;
    }
    final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (line.isEmpty || line.runes.length > 80 || line.contains('#')) continue;
    lines[id] = line;
  }
  return Map.unmodifiable(lines);
}

/// A usable AI YouTube title, or null. Whitespace is collapsed; the title must
/// not be empty, exceed 100 Unicode code points or contain `<` or `>` (the
/// same rule as a title the seller types). A bad value is dropped, never an
/// error, because the caption itself is still good.
String? readAiYoutubeTitle(Object? value) {
  if (value is! String) return null;
  final title = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (title.isEmpty ||
      title.runes.length > 100 ||
      title.contains('<') ||
      title.contains('>')) {
    return null;
  }
  return title;
}

Map<String, CaptionResult> _readPlatformCaptionResults(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const ApiException('API response has invalid platform captions');
  }
  const platforms = {
    'TIKTOK',
    'YOUTUBE_SHORTS',
    'INSTAGRAM_REELS',
    'FACEBOOK_REELS',
    'THREADS',
  };
  final results = <String, CaptionResult>{};
  for (final entry in value.entries) {
    final result = entry.value;
    if (!platforms.contains(entry.key) ||
        result is! Map<String, Object?> ||
        result['caption'] is! String ||
        result['hashtags'] is! List ||
        (result['hashtags'] as List).any((tag) => tag is! String)) {
      throw const ApiException('API response has invalid platform captions');
    }
    results[entry.key] = CaptionResult.fromJson(result);
  }
  return Map.unmodifiable(results);
}

List<String> _readStringList(Object? value) {
  if (value is! List<dynamic>) {
    throw const ApiException('API response is missing a list value');
  }

  return value.map((item) => '$item').toList();
}

class CreateTemplateRequest {
  const CreateTemplateRequest({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  Map<String, Object?> toJson() => {
        'title': title,
        'body': body,
      };
}

class TextTemplateResult {
  const TextTemplateResult({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;

  factory TextTemplateResult.fromJson(Map<String, Object?> json) =>
      TextTemplateResult(
        id: json['id'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

/// The account copy of the AI caption writing style: one switch for
/// remembering edits and one saved style per account set and caption
/// language.
class CaptionStyleMemoryResult {
  const CaptionStyleMemoryResult({
    required this.stored,
    required this.rememberEdits,
    required this.slots,
  });

  /// False until the account has saved anything.
  final bool stored;
  final bool rememberEdits;
  final Map<CaptionStyleSlot, CaptionWritingStyle> slots;

  /// The style for [slot]; a slot never saved starts from the defaults.
  CaptionWritingStyleProfile profileFor(CaptionStyleSlot slot,
          {bool storedOnAccount = true}) =>
      CaptionWritingStyleProfile(
        style: slots[slot] ?? const CaptionWritingStyle(),
        rememberEdits: rememberEdits,
        storedOnAccount: storedOnAccount,
      );

  CaptionStyleMemoryResult withSlot(
          CaptionStyleSlot slot, CaptionWritingStyleProfile profile) =>
      CaptionStyleMemoryResult(
        stored: true,
        rememberEdits: profile.rememberEdits,
        slots: {...slots, slot: profile.style},
      );

  Map<String, Object?> toJson() => {
        'stored': stored,
        'rememberEdits': rememberEdits,
        'slots': [
          for (final entry in slots.entries)
            {
              'accountSet': entry.key.accountSet,
              'captionLanguage': entry.key.captionLanguage,
              ...entry.value.toStoredJson(),
            },
        ],
      };

  static final _languagePattern =
      RegExp(r'^(auto|[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})?)$');

  static CaptionStyleMemoryResult? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final rawSlots = raw['slots'];
    final slots = <CaptionStyleSlot, CaptionWritingStyle>{};
    if (rawSlots is List) {
      for (final item in rawSlots.take(30)) {
        if (item is! Map) continue;
        final set = item['accountSet'];
        final language = item['captionLanguage'];
        if (set is! int ||
            set < 1 ||
            set > 10 ||
            language is! String ||
            !_languagePattern.hasMatch(language)) {
          continue;
        }
        slots[CaptionStyleSlot(accountSet: set, captionLanguage: language)] =
            CaptionWritingStyle.fromJson(Map<String, Object?>.from(item));
      }
    }
    return CaptionStyleMemoryResult(
      stored: raw['stored'] == true,
      rememberEdits: raw['rememberEdits'] != false,
      slots: Map.unmodifiable(slots),
    );
  }
}
