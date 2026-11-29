import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import '../auth/auth_session.dart';
import '../auth/postdee_app_check.dart';
import '../config/app_config.dart';
import '../localization/language_controller.dart';
import '../models/caption_writing_style.dart';
import '../models/link_in_bio_appearance.dart';
import '../models/profile_template_catalog.generated.dart';
import '../monitoring/postdee_sentry_monitoring.dart';
import 'browser_http_client_factory.dart';
import 'upload_source.dart';

export 'upload_source.dart';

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
      this.alreadyLinkedPlace});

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

typedef AuthTokenProvider = Future<String?> Function();

/// Returns the current App Check token, or null when there is none.
typedef AppCheckTokenProvider = Future<String?> Function();

/// The header the PostDee API reads the App Check token from. Only requests
/// to the PostDee API carry it, never signed storage upload URLs.
const appCheckTokenHeader = 'X-Firebase-AppCheck';

/// The longest a request waits for an App Check token before it goes out
/// without one; the server decides whether to accept it.
const appCheckTokenWait = Duration(seconds: 3);

typedef ApiServerErrorReporter = Future<void> Function({
  required String operation,
  required int statusCode,
});

// Owns only this request, so timing out never closes a shared HTTP client.
class _ApiRequestScope {
  Object? _cancellationError;
  HttpClientRequest? _request;
  StreamSubscription<String>? _bodySubscription;
  Completer<String>? _bodyResult;
  StreamSubscription<List<int>>? _binaryBodySubscription;
  Completer<Uint8List>? _binaryBodyResult;

  void checkActive() {
    final error = _cancellationError;
    if (error != null) throw error;
  }

  Future<HttpClientRequest> open(Future<HttpClientRequest> pending) async {
    final request = await pending;
    // A late connection may be aborted before close() has an error listener.
    unawaited(
        request.done.then<void>((_) {}, onError: (Object _, StackTrace __) {}));
    _request = request;
    final error = _cancellationError;
    if (error != null) request.abort(error);
    checkActive();
    return request;
  }

  Future<String> readBody(HttpClientResponse response) async {
    final error = _cancellationError;
    if (error != null) {
      // abort() has no effect after response headers have been received.
      try {
        await response.listen((_) {}).cancel();
      } catch (_) {
        // Preserve the original deadline error if transport cleanup also fails.
      }
      throw error;
    }
    final result = Completer<String>();
    final buffer = StringBuffer();
    _bodyResult = result;
    _bodySubscription = response.transform(utf8.decoder).listen(
      buffer.write,
      onError: (Object error, StackTrace stack) {
        if (!result.isCompleted) result.completeError(error, stack);
      },
      onDone: () {
        if (!result.isCompleted) result.complete(buffer.toString());
      },
      cancelOnError: true,
    );
    try {
      return await result.future;
    } finally {
      _bodyResult = null;
      _bodySubscription = null;
    }
  }

  Future<Uint8List> readBytes(HttpClientResponse response,
      {required int maxBytes}) async {
    final error = _cancellationError;
    if (error != null) {
      try {
        await response.listen((_) {}).cancel();
      } catch (_) {
        // Preserve the deadline error when transport cleanup fails.
      }
      throw error;
    }
    final result = Completer<Uint8List>();
    final buffer = BytesBuilder(copy: false);
    var length = 0;
    _binaryBodyResult = result;
    _binaryBodySubscription = response.listen((chunk) {
      if (result.isCompleted) return;
      length += chunk.length;
      if (length > maxBytes) {
        cancel(const ApiException('Profile image exceeds the allowed size'));
        return;
      }
      buffer.add(chunk);
    }, onError: (Object error, StackTrace stack) {
      if (!result.isCompleted) result.completeError(error, stack);
    }, onDone: () {
      if (!result.isCompleted) result.complete(buffer.takeBytes());
    }, cancelOnError: true);
    try {
      return await result.future;
    } finally {
      _binaryBodyResult = null;
      _binaryBodySubscription = null;
    }
  }

  void cancel(Object error) {
    _cancellationError ??= error;
    _request?.abort(error);
    final subscription = _bodySubscription;
    if (subscription != null) {
      unawaited(subscription.cancel().catchError((Object _) {}));
    }
    final result = _bodyResult;
    if (result != null && !result.isCompleted) result.completeError(error);
    final binarySubscription = _binaryBodySubscription;
    if (binarySubscription != null) {
      unawaited(binarySubscription.cancel().catchError((Object _) {}));
    }
    final binaryResult = _binaryBodyResult;
    if (binaryResult != null && !binaryResult.isCompleted) {
      binaryResult.completeError(error);
    }
  }
}

class ClipTranscriptSegment {
  const ClipTranscriptSegment({
    required this.text,
    required this.start,
    required this.end,
    this.words,
    this.avgLogprob,
    this.noSpeechProbability,
    this.compressionRatio,
  });

  final String text;
  final double start;
  final double end;
  final List<AiEditTranscriptWordResult>? words;
  final double? avgLogprob;
  final double? noSpeechProbability;
  final double? compressionRatio;

  factory ClipTranscriptSegment.fromJson(Map<String, Object?> json) {
    final hasValidatedWords = json.containsKey('words');
    return ClipTranscriptSegment(
      text: json['text'] as String? ?? '',
      start: (json['start'] as num?)?.toDouble() ?? 0,
      end: (json['end'] as num?)?.toDouble() ?? 0,
      words:
          hasValidatedWords ? _readValidatedSubtitleWords(json['words']) : null,
      avgLogprob: (json['avgLogprob'] as num?)?.toDouble(),
      noSpeechProbability: (json['noSpeechProbability'] as num?)?.toDouble(),
      compressionRatio: (json['compressionRatio'] as num?)?.toDouble(),
    );
  }
}

List<AiEditTranscriptWordResult> _readValidatedSubtitleWords(Object? rawWords) {
  if (rawWords is! List<dynamic>) {
    return const <AiEditTranscriptWordResult>[];
  }

  final words = <AiEditTranscriptWordResult>[];
  for (final rawWord in rawWords) {
    if (rawWord is! Map<String, Object?>) {
      return const <AiEditTranscriptWordResult>[];
    }
    final word = rawWord['word'];
    final rawStart = rawWord['start'];
    final rawEnd = rawWord['end'];
    if (word is! String || rawStart is! num || rawEnd is! num) {
      return const <AiEditTranscriptWordResult>[];
    }
    final start = rawStart.toDouble();
    final end = rawEnd.toDouble();
    if (!start.isFinite || !end.isFinite) {
      return const <AiEditTranscriptWordResult>[];
    }
    words.add(
      AiEditTranscriptWordResult(word: word, start: start, end: end),
    );
  }
  return List<AiEditTranscriptWordResult>.unmodifiable(words);
}

List<ClipTranscriptSegment> _readStrictBoundarySegments(
  Object? rawSegments, {
  required double durationSeconds,
}) {
  if (rawSegments is! List<dynamic> ||
      !durationSeconds.isFinite ||
      durationSeconds <= 0) {
    return const <ClipTranscriptSegment>[];
  }

  final segments = <ClipTranscriptSegment>[];
  for (final rawSegment in rawSegments) {
    if (rawSegment is! Map<String, Object?>) {
      return const <ClipTranscriptSegment>[];
    }
    final text = rawSegment['text'];
    final rawStart = rawSegment['start'];
    final rawEnd = rawSegment['end'];
    if (text is! String ||
        text.trim().isEmpty ||
        rawStart is! num ||
        rawEnd is! num) {
      return const <ClipTranscriptSegment>[];
    }
    final start = rawStart.toDouble();
    final end = rawEnd.toDouble();
    if (!start.isFinite ||
        !end.isFinite ||
        start < 0 ||
        end <= start ||
        end > durationSeconds) {
      return const <ClipTranscriptSegment>[];
    }

    final metrics = <String, double?>{};
    for (final key in const [
      'avgLogprob',
      'noSpeechProbability',
      'compressionRatio',
    ]) {
      final rawMetric = rawSegment[key];
      if (rawMetric != null && rawMetric is! num) {
        return const <ClipTranscriptSegment>[];
      }
      final metric = rawMetric is num ? rawMetric.toDouble() : null;
      if (metric != null && !metric.isFinite) {
        return const <ClipTranscriptSegment>[];
      }
      metrics[key] = metric;
    }

    List<AiEditTranscriptWordResult>? words;
    if (rawSegment.containsKey('words')) {
      final rawWords = rawSegment['words'];
      if (rawWords is! List<dynamic>) {
        return const <ClipTranscriptSegment>[];
      }
      words = _readValidatedSubtitleWords(rawWords);
      if (words.length != rawWords.length ||
          words.any((word) =>
              word.word.trim().isEmpty ||
              word.start < start ||
              word.end <= word.start ||
              word.end > end)) {
        return const <ClipTranscriptSegment>[];
      }
    }

    segments.add(
      ClipTranscriptSegment(
        text: text,
        start: start,
        end: end,
        words: words,
        avgLogprob: metrics['avgLogprob'],
        noSpeechProbability: metrics['noSpeechProbability'],
        compressionRatio: metrics['compressionRatio'],
      ),
    );
  }
  return List<ClipTranscriptSegment>.unmodifiable(segments);
}

class AiEditQuota {
  const AiEditQuota({
    required this.limitMinutes,
    required this.usedMinutes,
    required this.remainingMinutes,
  });

  final int limitMinutes;
  final int usedMinutes;
  final int remainingMinutes;

  factory AiEditQuota.fromJson(Map<String, Object?> json) {
    return AiEditQuota(
      limitMinutes: (json['limitMinutes'] as num?)?.round() ?? 0,
      usedMinutes: (json['usedMinutes'] as num?)?.round() ?? 0,
      remainingMinutes: (json['remainingMinutes'] as num?)?.round() ?? 0,
    );
  }
}

class AiEditCut {
  const AiEditCut({required this.start, required this.end});

  final double start;
  final double end;

  factory AiEditCut.fromJson(Map<String, Object?> json) {
    return AiEditCut(
      start: (json['start'] as num?)?.toDouble() ?? 0,
      end: (json['end'] as num?)?.toDouble() ?? 0,
    );
  }
}

class AiEditSpeechReductionGroupResult {
  const AiEditSpeechReductionGroupResult({
    required this.id,
    required this.text,
    required this.normalizedText,
    required this.totalOccurrences,
    required this.occurrenceIds,
  });

  final String id;
  final String text;
  final String normalizedText;
  final int totalOccurrences;
  final List<String> occurrenceIds;

  factory AiEditSpeechReductionGroupResult.fromJson(
    Map<String, Object?> json,
  ) {
    final rawOccurrenceIds = json['occurrenceIds'];
    final parsedTotal = (json['totalOccurrences'] as num?)?.round() ?? 0;
    return AiEditSpeechReductionGroupResult(
      id: (json['id'] as String? ?? '').trim(),
      text: (json['text'] as String? ?? '').trim(),
      normalizedText: (json['normalizedText'] as String? ?? '').trim(),
      totalOccurrences: parsedTotal < 0 ? 0 : parsedTotal,
      occurrenceIds: rawOccurrenceIds is List<dynamic>
          ? rawOccurrenceIds
              .whereType<String>()
              .map((id) => id.trim())
              .where((id) => id.isNotEmpty)
              .toList(growable: false)
          : const <String>[],
    );
  }
}

class AiEditSpeechReductionOccurrenceResult {
  const AiEditSpeechReductionOccurrenceResult({
    required this.id,
    required this.groupId,
    required this.text,
    required this.normalizedText,
    required this.start,
    required this.end,
    required this.occurrenceIndex,
    required this.occurrenceCount,
    required this.kind,
    required this.recommendation,
    required this.selectedByDefault,
    required this.confidence,
    required this.contextBefore,
    required this.contextAfter,
    required this.canAutoRemove,
  });

  final String id;
  final String groupId;
  final String text;
  final String normalizedText;
  final double start;
  final double end;
  final int occurrenceIndex;
  final int occurrenceCount;
  final String kind;
  final String recommendation;
  final bool selectedByDefault;
  final double confidence;
  final String contextBefore;
  final String contextAfter;
  final bool canAutoRemove;

  factory AiEditSpeechReductionOccurrenceResult.fromJson(
    Map<String, Object?> json,
  ) {
    const supportedKinds = {
      'adjacent-word',
      'adjacent-phrase',
      'frequent-only',
    };
    final rawKind = json['kind'] as String? ?? '';
    final hasSupportedKind = supportedKinds.contains(rawKind);
    final kind = hasSupportedKind ? rawKind : 'frequent-only';
    final canAutoRemove = hasSupportedKind &&
        kind != 'frequent-only' &&
        (json['canAutoRemove'] as bool? ?? false);
    final rawConfidence = (json['confidence'] as num?)?.toDouble() ?? 0.0;
    final confidence =
        rawConfidence.isFinite ? rawConfidence.clamp(0.0, 1.0).toDouble() : 0.0;
    final rawOccurrenceIndex = (json['occurrenceIndex'] as num?)?.round() ?? 0;
    final rawOccurrenceCount = (json['occurrenceCount'] as num?)?.round() ?? 0;

    return AiEditSpeechReductionOccurrenceResult(
      id: (json['id'] as String? ?? '').trim(),
      groupId: (json['groupId'] as String? ?? '').trim(),
      text: (json['text'] as String? ?? '').trim(),
      normalizedText: (json['normalizedText'] as String? ?? '').trim(),
      start: (json['start'] as num?)?.toDouble() ?? 0,
      end: (json['end'] as num?)?.toDouble() ?? 0,
      occurrenceIndex: rawOccurrenceIndex < 0 ? 0 : rawOccurrenceIndex,
      occurrenceCount: rawOccurrenceCount < 0 ? 0 : rawOccurrenceCount,
      kind: kind,
      recommendation:
          canAutoRemove && json['recommendation'] == 'cut' ? 'cut' : 'keep',
      selectedByDefault:
          canAutoRemove && (json['selectedByDefault'] as bool? ?? false),
      confidence: confidence,
      contextBefore: json['contextBefore'] as String? ?? '',
      contextAfter: json['contextAfter'] as String? ?? '',
      canAutoRemove: canAutoRemove,
    );
  }
}

class AiEditSpeechReductionCutResult {
  const AiEditSpeechReductionCutResult({
    required this.occurrenceId,
    required this.start,
    required this.end,
  });

  final String occurrenceId;
  final double start;
  final double end;

  factory AiEditSpeechReductionCutResult.fromJson(
    Map<String, Object?> json,
  ) {
    return AiEditSpeechReductionCutResult(
      occurrenceId: (json['occurrenceId'] as String? ?? '').trim(),
      start: (json['start'] as num?)?.toDouble() ?? 0,
      end: (json['end'] as num?)?.toDouble() ?? 0,
    );
  }
}

class AiEditSpeechReductionResult {
  const AiEditSpeechReductionResult({
    required this.version,
    required this.status,
    required this.groups,
    required this.occurrences,
    required this.defaultCutRanges,
    this.unavailableReason,
  });

  const AiEditSpeechReductionResult.unavailable({
    this.unavailableReason,
  })  : version = 1,
        status = 'unavailable',
        groups = const <AiEditSpeechReductionGroupResult>[],
        occurrences = const <AiEditSpeechReductionOccurrenceResult>[],
        defaultCutRanges = const <AiEditSpeechReductionCutResult>[];

  final int version;
  final String status;
  final String? unavailableReason;
  final List<AiEditSpeechReductionGroupResult> groups;
  final List<AiEditSpeechReductionOccurrenceResult> occurrences;
  final List<AiEditSpeechReductionCutResult> defaultCutRanges;

  bool get isReady => status == 'ready';

  factory AiEditSpeechReductionResult.fromJson(Map<String, Object?> json) {
    final status = json['status'] as String?;
    final unavailableReason = json['unavailableReason'] as String?;
    if (status != 'ready') {
      return AiEditSpeechReductionResult.unavailable(
        unavailableReason: unavailableReason,
      );
    }

    final rawGroups = json['groups'];
    final rawOccurrences = json['occurrences'];
    final rawDefaultCutRanges = json['defaultCutRanges'];
    final parsedVersion = (json['version'] as num?)?.round() ?? 1;

    return AiEditSpeechReductionResult(
      version: parsedVersion < 1 ? 1 : parsedVersion,
      status: 'ready',
      unavailableReason: unavailableReason,
      groups: rawGroups is List<dynamic>
          ? rawGroups
              .whereType<Map<String, Object?>>()
              .map(AiEditSpeechReductionGroupResult.fromJson)
              .toList(growable: false)
          : const <AiEditSpeechReductionGroupResult>[],
      occurrences: rawOccurrences is List<dynamic>
          ? rawOccurrences
              .whereType<Map<String, Object?>>()
              .map(AiEditSpeechReductionOccurrenceResult.fromJson)
              .toList(growable: false)
          : const <AiEditSpeechReductionOccurrenceResult>[],
      defaultCutRanges: rawDefaultCutRanges is List<dynamic>
          ? rawDefaultCutRanges
              .whereType<Map<String, Object?>>()
              .map(AiEditSpeechReductionCutResult.fromJson)
              .toList(growable: false)
          : const <AiEditSpeechReductionCutResult>[],
    );
  }
}

class AiEditPlanResult {
  const AiEditPlanResult({
    required this.cuts,
    required this.summary,
    required this.model,
  });

  final List<AiEditCut> cuts;
  final String summary;
  final String model;

  factory AiEditPlanResult.fromJson(Map<String, Object?> json) {
    final rawCuts = json['cuts'];
    final cuts = rawCuts is List<dynamic>
        ? rawCuts
            .whereType<Map<String, Object?>>()
            .map(AiEditCut.fromJson)
            .toList()
        : <AiEditCut>[];

    return AiEditPlanResult(
      cuts: cuts,
      summary: json['summary'] as String? ?? '',
      model: json['model'] as String? ?? '',
    );
  }
}

class AiEditPlanRequest {
  const AiEditPlanRequest({
    required this.segments,
    required this.durationSeconds,
    this.targetDurationSeconds,
    this.styleId,
    this.prompt,
    this.visualProxyS3Key,
  });

  final List<ClipTranscriptSegment> segments;
  final double durationSeconds;
  final double? targetDurationSeconds;
  final String? styleId;
  final String? prompt;
  final String? visualProxyS3Key;

  Map<String, Object?> toJson() => {
        'durationSeconds': durationSeconds,
        if (targetDurationSeconds != null)
          'targetDurationSeconds': targetDurationSeconds,
        if (styleId != null) 'styleId': styleId,
        if (prompt != null) 'prompt': prompt,
        if (visualProxyS3Key != null) 'visualProxyS3Key': visualProxyS3Key,
        'segments': [
          for (final segment in segments)
            {
              'text': segment.text,
              'start': segment.start,
              'end': segment.end,
              if (segment.avgLogprob != null) 'avgLogprob': segment.avgLogprob,
              if (segment.noSpeechProbability != null)
                'noSpeechProbability': segment.noSpeechProbability,
              if (segment.compressionRatio != null)
                'compressionRatio': segment.compressionRatio,
            },
        ],
      };
}

class AiEditMusicDuckingSettings {
  const AiEditMusicDuckingSettings({
    this.enabled = true,
    this.musicVolumeDuringSpeech = 0.12,
  });

  final bool enabled;
  final double musicVolumeDuringSpeech;

  Map<String, Object?> toJson() => {
        'enabled': enabled,
        'musicVolumeDuringSpeech': musicVolumeDuringSpeech,
      };
}

class AiEditMusicSettings {
  const AiEditMusicSettings({
    required this.source,
    this.genre,
    this.trackId,
    this.beatIntensity = 'balanced',
    this.volume = 0.25,
    this.ducking = const AiEditMusicDuckingSettings(),
  });

  final String source;
  final String? genre;
  final String? trackId;
  final String beatIntensity;
  final double volume;
  final AiEditMusicDuckingSettings ducking;

  Map<String, Object?> toJson() => {
        'source': source,
        if (genre != null) 'genre': genre,
        if (trackId != null) 'trackId': trackId,
        'beatIntensity': beatIntensity,
        'volume': volume,
        'ducking': ducking.toJson(),
      };
}

class AiEditPrepareSettings {
  const AiEditPrepareSettings({
    this.subtitleStyle,
    this.subtitleColor,
    this.subtitleOutlineColor,
    this.subtitleWordsPerLine,
    this.subtitlePosition,
    this.subtitleNormalizedX,
    this.subtitleNormalizedY,
    this.ctaText,
    this.ctaDesign,
    this.priceText,
    this.watermarkText,
    this.toneFilter,
    this.zoomLevel,
    this.silencePreset,
    this.fillerWords,
    this.speechReductionMode,
    this.music,
  });

  final String? subtitleStyle;
  final String? subtitleColor;
  final String? subtitleOutlineColor;
  final int? subtitleWordsPerLine;
  final String? subtitlePosition;
  final double? subtitleNormalizedX;
  final double? subtitleNormalizedY;
  final String? ctaText;
  final String? ctaDesign;
  final String? priceText;
  final String? watermarkText;
  final String? toneFilter;
  final String? zoomLevel;
  final String? silencePreset;
  final List<String>? fillerWords;
  final String? speechReductionMode;
  final AiEditMusicSettings? music;

  Map<String, Object?> toJson() => {
        if (subtitleStyle != null) 'subtitleStyle': subtitleStyle,
        if (subtitleColor != null) 'subtitleColor': subtitleColor,
        if (subtitleOutlineColor != null)
          'subtitleOutlineColor': subtitleOutlineColor,
        if (subtitleWordsPerLine != null)
          'subtitleWordsPerLine': subtitleWordsPerLine,
        if (subtitlePosition != null) 'subtitlePosition': subtitlePosition,
        if (subtitleNormalizedX != null)
          'subtitleNormalizedX': subtitleNormalizedX,
        if (subtitleNormalizedY != null)
          'subtitleNormalizedY': subtitleNormalizedY,
        if (ctaText != null) 'ctaText': ctaText,
        if (ctaDesign != null) 'ctaDesign': ctaDesign,
        if (priceText != null) 'priceText': priceText,
        if (watermarkText != null) 'watermarkText': watermarkText,
        if (toneFilter != null) 'toneFilter': toneFilter,
        if (zoomLevel != null) 'zoomLevel': zoomLevel,
        if (silencePreset != null) 'silencePreset': silencePreset,
        if (fillerWords != null) 'fillerWords': fillerWords,
        if (speechReductionMode != null)
          'speechReductionMode': speechReductionMode,
        if (music != null) 'music': music!.toJson(),
      };
}

class AiEditAudioChunkRequest {
  const AiEditAudioChunkRequest({
    required this.audioS3Key,
    required this.startSeconds,
  });

  final String audioS3Key;
  final double startSeconds;

  Map<String, Object?> toJson() => {
        'audioS3Key': audioS3Key,
        'startSeconds': startSeconds,
      };
}

class AiEditPrepareRequest {
  const AiEditPrepareRequest({
    this.audioS3Key,
    this.audioChunks,
    this.videoS3Key,
    required this.durationSeconds,
    this.targetDurationSeconds,
    this.styleId,
    this.prompt,
    this.capabilities = const <String, bool>{},
    this.settings = const AiEditPrepareSettings(),
  }) : assert(
          (audioS3Key != null && audioChunks == null && videoS3Key == null) ||
              (audioS3Key == null &&
                  audioChunks != null &&
                  videoS3Key == null) ||
              (audioS3Key == null && audioChunks == null && videoS3Key != null),
          'Provide exactly one of audioS3Key, audioChunks, or videoS3Key',
        );

  final String? audioS3Key;
  final List<AiEditAudioChunkRequest>? audioChunks;
  final String? videoS3Key;
  final double durationSeconds;
  final double? targetDurationSeconds;
  final String? styleId;
  final String? prompt;
  final Map<String, bool> capabilities;
  final AiEditPrepareSettings settings;

  Map<String, Object?> toJson() => {
        if (audioS3Key != null) 'audioS3Key': audioS3Key,
        if (audioChunks != null)
          'audioChunks': audioChunks!
              .map((chunk) => chunk.toJson())
              .toList(growable: false),
        if (videoS3Key != null) 'videoS3Key': videoS3Key,
        'durationSeconds': durationSeconds,
        if (targetDurationSeconds != null)
          'targetDurationSeconds': targetDurationSeconds,
        if (styleId != null) 'styleId': styleId,
        if (prompt != null) 'prompt': prompt,
        'capabilities': capabilities,
        'settings': settings.toJson(),
      };
}

class AiEditTranscriptWordResult {
  const AiEditTranscriptWordResult({
    required this.word,
    required this.start,
    required this.end,
  });

  final String word;
  final double start;
  final double end;

  factory AiEditTranscriptWordResult.fromJson(Map<String, Object?> json) {
    return AiEditTranscriptWordResult(
      word: json['word'] as String? ?? '',
      start: (json['start'] as num?)?.toDouble() ?? 0,
      end: (json['end'] as num?)?.toDouble() ?? 0,
    );
  }
}

class AiEditTranscriptResult {
  const AiEditTranscriptResult({
    required this.text,
    required this.language,
    required this.durationSeconds,
    required this.segments,
    this.boundarySegments = const [],
    required this.words,
    required this.model,
  });

  final String text;
  final String language;
  final double durationSeconds;
  final List<ClipTranscriptSegment> segments;
  final List<ClipTranscriptSegment> boundarySegments;
  final List<AiEditTranscriptWordResult> words;
  final String model;

  factory AiEditTranscriptResult.fromJson(Map<String, Object?> json) {
    final rawSegments = json['segments'];
    final rawBoundarySegments = json['boundarySegments'];
    final rawWords = json['words'];
    final durationSeconds = (json['durationSeconds'] as num?)?.toDouble() ?? 0;

    return AiEditTranscriptResult(
      text: json['text'] as String? ?? '',
      language: json['language'] as String? ?? '',
      durationSeconds: durationSeconds,
      segments: rawSegments is List<dynamic>
          ? rawSegments
              .whereType<Map<String, Object?>>()
              .map(ClipTranscriptSegment.fromJson)
              .toList()
          : <ClipTranscriptSegment>[],
      boundarySegments: _readStrictBoundarySegments(
        rawBoundarySegments,
        durationSeconds: durationSeconds,
      ),
      words: rawWords is List<dynamic>
          ? rawWords
              .whereType<Map<String, Object?>>()
              .map(AiEditTranscriptWordResult.fromJson)
              .toList()
          : <AiEditTranscriptWordResult>[],
      model: json['model'] as String? ?? '',
    );
  }
}

class AiEditSubtitleStyleResult {
  const AiEditSubtitleStyleResult({
    required this.mode,
    required this.color,
    required this.wordsPerLine,
    required this.position,
    this.outlineColor = '#000000',
    this.normalizedX,
    this.normalizedY,
  });

  final String mode;
  final String color;
  final int wordsPerLine;
  final String position;
  final String outlineColor;
  final double? normalizedX;
  final double? normalizedY;

  AiEditSubtitleStyleResult withWordsPerLine(int updatedWordsPerLine) =>
      AiEditSubtitleStyleResult(
        mode: mode,
        color: color,
        wordsPerLine: updatedWordsPerLine,
        position: position,
        outlineColor: outlineColor,
        normalizedX: normalizedX,
        normalizedY: normalizedY,
      );

  factory AiEditSubtitleStyleResult.fromJson(Map<String, Object?> json) {
    final position = json['position'] as String? ?? 'bottom';
    double? readNormalized(String key) {
      final rawValue = json[key];
      if (rawValue is! num) {
        return null;
      }
      final value = rawValue.toDouble();
      return value.isFinite && value >= 0 && value <= 1 ? value : null;
    }

    final rawOutlineColor = json['outlineColor'];
    final outlineColor = rawOutlineColor is String &&
            RegExp(r'^#[0-9A-F]{6}$').hasMatch(rawOutlineColor)
        ? rawOutlineColor
        : '#000000';

    return AiEditSubtitleStyleResult(
      mode: json['mode'] as String? ?? 'bold',
      color: json['color'] as String? ?? '#FFFFFF',
      wordsPerLine: (json['wordsPerLine'] as num?)?.round() ?? 2,
      position: position,
      outlineColor: outlineColor,
      normalizedX: readNormalized('normalizedX'),
      normalizedY: readNormalized('normalizedY'),
    );
  }
}

class AiEditSubtitlesResult {
  const AiEditSubtitlesResult({
    required this.enabled,
    required this.segments,
    required this.style,
    this.variants = const <int, List<ClipTranscriptSegment>>{},
  });

  final bool enabled;
  final List<ClipTranscriptSegment> segments;
  final AiEditSubtitleStyleResult style;
  final Map<int, List<ClipTranscriptSegment>> variants;

  AiEditSubtitlesResult? withWordsPerLine(int wordsPerLine) {
    if (!enabled || style.wordsPerLine == wordsPerLine) return this;
    final variant = variants[wordsPerLine];
    if (variant == null) return null;

    return AiEditSubtitlesResult(
      enabled: enabled,
      segments: variant,
      style: style.withWordsPerLine(wordsPerLine),
      variants: variants,
    );
  }

  factory AiEditSubtitlesResult.fromJson(Map<String, Object?> json) {
    final rawSegments = json['segments'];
    final rawStyle = json['style'];
    final rawVariants = json['variants'];
    final variants = <int, List<ClipTranscriptSegment>>{};
    if (rawVariants is Map<String, Object?>) {
      for (final entry in rawVariants.entries) {
        final wordsPerLine = int.tryParse(entry.key);
        final rawVariantSegments = entry.value;
        if (wordsPerLine == null || rawVariantSegments is! List<dynamic>) {
          continue;
        }
        variants[wordsPerLine] = rawVariantSegments
            .whereType<Map<String, Object?>>()
            .map(ClipTranscriptSegment.fromJson)
            .toList(growable: false);
      }
    }

    return AiEditSubtitlesResult(
      enabled: json['enabled'] as bool? ?? false,
      segments: rawSegments is List<dynamic>
          ? rawSegments
              .whereType<Map<String, Object?>>()
              .map(ClipTranscriptSegment.fromJson)
              .toList()
          : <ClipTranscriptSegment>[],
      style: AiEditSubtitleStyleResult.fromJson(
        rawStyle is Map<String, Object?> ? rawStyle : const <String, Object?>{},
      ),
      variants: variants,
    );
  }
}

class AiEditCapabilityStatusResult {
  const AiEditCapabilityStatusResult({
    required this.enabled,
    required this.state,
    required this.message,
  });

  final bool enabled;
  final String state;
  final String message;

  bool get isApplied => state == 'applied';

  factory AiEditCapabilityStatusResult.fromJson(Map<String, Object?> json) {
    return AiEditCapabilityStatusResult(
      enabled: json['enabled'] as bool? ?? false,
      state: json['state'] as String? ?? 'skipped',
      message: json['message'] as String? ?? '',
    );
  }
}

class AiEditMusicDuckingResult {
  const AiEditMusicDuckingResult({
    required this.enabled,
    required this.musicVolumeDuringSpeech,
  });

  final bool enabled;
  final double musicVolumeDuringSpeech;

  factory AiEditMusicDuckingResult.fromJson(Map<String, Object?> json) {
    return AiEditMusicDuckingResult(
      enabled: json['enabled'] as bool? ?? true,
      musicVolumeDuringSpeech:
          (json['musicVolumeDuringSpeech'] as num?)?.toDouble() ??
              (json['speechVolume'] as num?)?.toDouble() ??
              0.12,
    );
  }
}

class AiEditMusicResult {
  const AiEditMusicResult({
    required this.source,
    required this.beatIntensity,
    required this.volume,
    required this.ducking,
    this.genre,
    this.trackId,
  });

  final String source;
  final String? genre;
  final String? trackId;
  final String beatIntensity;
  final double volume;
  final AiEditMusicDuckingResult ducking;

  factory AiEditMusicResult.fromJson(Map<String, Object?> json) {
    final rawDucking = json['ducking'];
    return AiEditMusicResult(
      source: json['source'] as String? ?? 'original',
      genre: json['genre'] as String?,
      trackId: json['trackId'] as String?,
      beatIntensity: json['beatIntensity'] as String? ?? 'balanced',
      volume: (json['volume'] as num?)?.toDouble() ?? 0.25,
      ducking: AiEditMusicDuckingResult.fromJson(
        rawDucking is Map<String, Object?>
            ? rawDucking
            : const <String, Object?>{},
      ),
    );
  }
}

const maxAiEditRecipeSoundEffectsPerVideo = 8;

/// IDs the mobile renderer can resolve to bundled, rights-safe WAV assets.
///
/// Keep this allowlist in lockstep with the catalog in
/// `features/ai_editing/ai_edit_sound_effects.dart`. A focused asset test
/// protects against either side drifting independently.
const aiEditRecipeKnownSoundEffectIds = <String>{
  'soft_pop',
  'clean_tap',
  'short_whoosh',
  'medium_whoosh',
  'sparkle',
  'success_ding',
  'coin_ping',
  'soft_impact',
  'short_riser',
  'attention_boop',
};

class AiEditSoundEffectSuggestionResult {
  const AiEditSoundEffectSuggestionResult({
    required this.soundId,
    required this.sourceSeconds,
  });

  final String soundId;

  /// Anchor on the original source timeline. Mobile maps this through the
  /// final accepted cuts before handing it to the local renderer.
  final double sourceSeconds;
}

List<AiEditSoundEffectSuggestionResult> _readAiEditSoundEffects(
  Object? value, {
  required double sourceDurationSeconds,
}) {
  if (value == null) {
    return const <AiEditSoundEffectSuggestionResult>[];
  }
  if (value is! List<dynamic> ||
      value.length > maxAiEditRecipeSoundEffectsPerVideo ||
      !sourceDurationSeconds.isFinite ||
      sourceDurationSeconds <= 0) {
    return const <AiEditSoundEffectSuggestionResult>[];
  }

  final suggestions = <AiEditSoundEffectSuggestionResult>[];
  final seenSourceAnchors = <double>{};
  for (final item in value) {
    if (item is! Map<String, Object?>) {
      return const <AiEditSoundEffectSuggestionResult>[];
    }
    if (item.length != 2 ||
        !item.containsKey('soundId') ||
        !item.containsKey('sourceSeconds')) {
      return const <AiEditSoundEffectSuggestionResult>[];
    }
    final soundId = item['soundId'];
    final rawSourceSeconds = item['sourceSeconds'];
    final sourceSeconds =
        rawSourceSeconds is num ? rawSourceSeconds.toDouble() : null;
    if (soundId is! String ||
        !aiEditRecipeKnownSoundEffectIds.contains(soundId) ||
        sourceSeconds == null ||
        !sourceSeconds.isFinite ||
        sourceSeconds < 0 ||
        sourceSeconds >= sourceDurationSeconds) {
      // Sound effects are an executable recipe. Never keep a seemingly safe
      // subset when one item proves that the server contract is malformed.
      return const <AiEditSoundEffectSuggestionResult>[];
    }
    if (!seenSourceAnchors.add(sourceSeconds)) {
      return const <AiEditSoundEffectSuggestionResult>[];
    }
    suggestions.add(
      AiEditSoundEffectSuggestionResult(
        soundId: soundId,
        sourceSeconds: sourceSeconds,
      ),
    );
  }
  return List<AiEditSoundEffectSuggestionResult>.unmodifiable(suggestions);
}

class AiEditRecipeResult {
  const AiEditRecipeResult({
    required this.version,
    required this.status,
    required this.renderMode,
    required this.transcript,
    required this.subtitles,
    required this.cutRanges,
    required this.silenceRanges,
    required this.fillerRanges,
    required this.capabilities,
    this.plan = const AiEditPlanResult(
      cuts: [],
      summary: '',
      model: 'none',
    ),
    this.music = const AiEditMusicResult(
      source: 'original',
      beatIntensity: 'balanced',
      volume: 0.25,
      ducking: AiEditMusicDuckingResult(
        enabled: true,
        musicVolumeDuringSpeech: 0.12,
      ),
    ),
    this.speechReduction = const AiEditSpeechReductionResult.unavailable(),
    this.soundEffects = const <AiEditSoundEffectSuggestionResult>[],
    this.styleId,
    this.prompt,
  });

  final int version;
  final String status;
  final String renderMode;
  final String? styleId;
  final String? prompt;
  final AiEditTranscriptResult transcript;
  final AiEditSubtitlesResult subtitles;
  final List<AiEditCut> cutRanges;
  final List<AiEditCut> silenceRanges;
  final List<AiEditCut> fillerRanges;
  final AiEditPlanResult plan;
  final AiEditMusicResult music;
  final AiEditSpeechReductionResult speechReduction;
  final List<AiEditSoundEffectSuggestionResult> soundEffects;
  final Map<String, AiEditCapabilityStatusResult> capabilities;

  AiEditRecipeResult? withSubtitleWordsPerLine(int wordsPerLine) {
    final updatedSubtitles = subtitles.withWordsPerLine(wordsPerLine);
    if (updatedSubtitles == null) return null;
    if (identical(updatedSubtitles, subtitles)) return this;

    return AiEditRecipeResult(
      version: version,
      status: status,
      renderMode: renderMode,
      styleId: styleId,
      prompt: prompt,
      transcript: transcript,
      subtitles: updatedSubtitles,
      cutRanges: cutRanges,
      silenceRanges: silenceRanges,
      fillerRanges: fillerRanges,
      plan: plan,
      music: music,
      speechReduction: speechReduction,
      soundEffects: soundEffects,
      capabilities: capabilities,
    );
  }

  AiEditRecipeResult withPlan(AiEditPlanResult updatedPlan) {
    return AiEditRecipeResult(
      version: version,
      status: status,
      renderMode: renderMode,
      styleId: styleId,
      prompt: prompt,
      transcript: transcript,
      subtitles: subtitles,
      cutRanges: [
        ...updatedPlan.cuts,
        ...fillerRanges,
      ],
      silenceRanges: silenceRanges,
      fillerRanges: fillerRanges,
      plan: updatedPlan,
      music: music,
      speechReduction: speechReduction,
      soundEffects: soundEffects,
      capabilities: capabilities,
    );
  }

  factory AiEditRecipeResult.fromJson(Map<String, Object?> json) {
    List<AiEditCut> parseRanges(Object? value) => value is List<dynamic>
        ? value
            .whereType<Map<String, Object?>>()
            .map(AiEditCut.fromJson)
            .toList()
        : <AiEditCut>[];

    final rawTranscript = json['transcript'];
    final rawSubtitles = json['subtitles'];
    final rawCapabilities = json['capabilities'];
    final rawPlan = json['plan'];
    final rawMusic = json['music'];
    final rawSpeechReduction = json['speechReduction'];
    final capabilities = <String, AiEditCapabilityStatusResult>{};

    if (rawCapabilities is Map<String, Object?>) {
      for (final entry in rawCapabilities.entries) {
        final status = entry.value;
        if (status is Map<String, Object?>) {
          capabilities[entry.key] =
              AiEditCapabilityStatusResult.fromJson(status);
        }
      }
    }

    final transcript = AiEditTranscriptResult.fromJson(
      rawTranscript is Map<String, Object?>
          ? rawTranscript
          : const <String, Object?>{},
    );
    return AiEditRecipeResult(
      version: (json['version'] as num?)?.round() ?? 1,
      status: json['status'] as String? ?? '',
      renderMode: json['renderMode'] as String? ?? '',
      styleId: json['styleId'] as String?,
      prompt: json['prompt'] as String?,
      transcript: transcript,
      subtitles: AiEditSubtitlesResult.fromJson(
        rawSubtitles is Map<String, Object?>
            ? rawSubtitles
            : const <String, Object?>{},
      ),
      cutRanges: parseRanges(json['cutRanges']),
      silenceRanges: parseRanges(json['silenceRanges']),
      fillerRanges: parseRanges(json['fillerRanges']),
      plan: AiEditPlanResult.fromJson(
        rawPlan is Map<String, Object?> ? rawPlan : const <String, Object?>{},
      ),
      music: AiEditMusicResult.fromJson(
        rawMusic is Map<String, Object?> ? rawMusic : const <String, Object?>{},
      ),
      speechReduction: rawSpeechReduction is Map<String, Object?>
          ? AiEditSpeechReductionResult.fromJson(rawSpeechReduction)
          : const AiEditSpeechReductionResult.unavailable(),
      soundEffects: _readAiEditSoundEffects(
        json['soundEffects'],
        sourceDurationSeconds: transcript.durationSeconds,
      ),
      capabilities: capabilities,
    );
  }
}

class AiEditPrepareResult {
  const AiEditPrepareResult({
    required this.recipe,
    required this.quota,
  });

  final AiEditRecipeResult recipe;
  final AiEditQuota quota;
}

class ClipTranscriptResult {
  const ClipTranscriptResult({
    required this.text,
    required this.segments,
    required this.durationSeconds,
  });

  final String text;
  final List<ClipTranscriptSegment> segments;
  final double durationSeconds;

  factory ClipTranscriptResult.fromJson(Map<String, Object?> json) {
    final rawSegments = json['segments'];
    final segments = rawSegments is List<dynamic>
        ? rawSegments
            .whereType<Map<String, Object?>>()
            .map(ClipTranscriptSegment.fromJson)
            .toList()
        : <ClipTranscriptSegment>[];

    return ClipTranscriptResult(
      text: json['text'] as String? ?? '',
      segments: segments,
      durationSeconds: (json['durationSeconds'] as num?)?.toDouble() ?? 0,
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

/// One message in the member's support chat. `sender` is `MEMBER`, `TEAM`,
/// or `BOT` for Dot, the AI helper.
class SupportMessageResult {
  const SupportMessageResult({
    required this.id,
    required this.sender,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String sender;
  final String body;
  final DateTime createdAt;

  bool get isFromTeam => sender == 'TEAM';
  bool get isFromBot => sender == 'BOT';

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
    return SupportMessageResult(
      id: id,
      sender: sender as String,
      body: body,
      createdAt: createdAt.toLocal(),
    );
  }
}

/// The member's support chat, or only the messages after a polling cursor.
class SupportChatResult {
  const SupportChatResult({
    required this.messages,
    this.threadStatus,
    this.cursor,
    this.botAvailable = false,
    this.botEnabled = true,
    this.teamRequested = false,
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
  });

  static const openStages = {'INVESTIGATING', 'IDENTIFIED', 'MONITORING'};
  static const knownPlatforms = {
    'TIKTOK',
    'YOUTUBE_SHORTS',
    'INSTAGRAM_REELS',
    'FACEBOOK_REELS',
  };

  final String id;
  final String title;
  final String message;

  /// Affected platform API values; empty means the whole app.
  final List<String> platforms;
  final String stage;
  final DateTime updatedAt;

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
    return ServiceIncidentResult(
      id: id,
      title: title.trim(),
      message: message.trim(),
      platforms: platforms
          .whereType<String>()
          .where(knownPlatforms.contains)
          .toList(growable: false),
      stage: stage,
      updatedAt: updatedAt.toLocal(),
    );
  }
}

class PostDeeApiAuthHeaders {
  PostDeeApiAuthHeaders({
    AuthTokenProvider? authTokenProvider,
    PostDeeAuthSessionStore? sessionStore,
    this.sessionBinding,
    this.mockUserId = AppConfig.mockUserId,
    this.mockSubscriptionPlan = AppConfig.mockSubscriptionPlan,
    this.enableFirebaseAuth = AppConfig.enableFirebaseAuth,
    this.allowLocalMockAuth = AppConfig.allowLocalMockAuth,
    this.appCheckTokenProvider,
    this.appCheckTokenTimeout = appCheckTokenWait,
  }) : authTokenProvider = authTokenProvider ?? sessionBinding?.currentIdToken ??
            (sessionStore ?? PostDeeAuthSessionStore.instance).currentIdToken,
       _sessionStore = sessionStore ?? PostDeeAuthSessionStore.instance;

  final AuthTokenProvider authTokenProvider;

  /// Null uses the app's App Check token once App Check is switched on.
  final AppCheckTokenProvider? appCheckTokenProvider;
  final Duration appCheckTokenTimeout;
  final AuthSessionBinding? sessionBinding;
  final String mockUserId;
  final String mockSubscriptionPlan;
  final bool enableFirebaseAuth;
  final bool allowLocalMockAuth;
  final PostDeeAuthSessionStore _sessionStore;

  Future<Map<String, String>> load() async {
    sessionBinding?.ensureCurrent();
    // Started first so it overlaps the ID token lookup; it never throws.
    final appCheckToken = _loadAppCheckToken();
    final headers = <String, String>{
      'Accept': 'application/json',
    };

    // Dev-only subscription plan override. Sent alongside whichever auth method
    // is used so it also applies when signed in with a real token. The API
    // expects an uppercase plan code (e.g. PRO, STARTER). Empty in production.
    if (mockSubscriptionPlan.isNotEmpty) {
      headers['x-postdee-subscription-plan'] =
          mockSubscriptionPlan.trim().toUpperCase();
    }

    final token = (await authTokenProvider())?.trim();
    sessionBinding?.ensureCurrent();

    final appCheck = await appCheckToken;
    sessionBinding?.ensureCurrent();
    if (appCheck != null) headers[appCheckTokenHeader] = appCheck;

    if (token != null && token.isNotEmpty) {
      if (!enableFirebaseAuth && allowLocalMockAuth && token == 'local-mock-id-token') {
        final owner = mockUserId.trim();
        final binding = sessionBinding;
        final sessionOwner = binding != null ? binding.userId?.trim() : _sessionStore.session.stableUserId;
        if (owner.isEmpty || sessionOwner != owner) {
          throw const ApiException('ระบบบัญชีทดสอบยังไม่พร้อม', code: 'LOCAL_MOCK_IDENTITY_UNAVAILABLE');
        }
        headers['x-postdee-user-id'] = owner;
      }
      headers['Authorization'] = 'Bearer $token';
      return headers;
    }

    if (mockUserId.isNotEmpty) {
      headers['x-postdee-user-id'] = mockUserId;
    }

    return headers;
  }

  // The SDK caches the token, so this is normally instant. A slow, failed or
  // empty answer sends the request without the header instead of holding it.
  Future<String?> _loadAppCheckToken() async {
    final provider = appCheckTokenProvider ??
        (PostDeeAppCheck.isActive ? PostDeeAppCheck.currentToken : null);
    if (provider == null) return null;
    try {
      final token =
          await Future<String?>.sync(provider).timeout(appCheckTokenTimeout);
      final trimmed = token?.trim();
      return trimmed == null || trimmed.isEmpty ? null : trimmed;
    } catch (_) {
      return null;
    }
  }
}

class CreateUploadRequest {
  const CreateUploadRequest({
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
    this.purpose,
    this.width,
    this.height,
  });

  final String fileName;
  final String contentType;
  final int sizeBytes;
  final String? purpose;
  final int? width;
  final int? height;

  Map<String, Object?> toJson() => {
        'fileName': fileName,
        'contentType': contentType,
        'sizeBytes': sizeBytes,
        'uploadProtocol': _multipartUploadProtocol,
        if (purpose != null) 'purpose': purpose,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
      };
}

class UploadResult {
  const UploadResult({
    required this.id,
    required this.videoS3Key,
    required this.storageProvider,
    this.uploadUrl,
    this.uploadMethod,
    this.uploadHeaders = const {},
    this.uploadExpiresAt,
    this.uploadProtocol,
    this.partSizeBytes,
    this.partCount,
    this.sessionExpiresAt,
  });

  final String id;
  final String videoS3Key;
  final String storageProvider;
  final String? uploadUrl;
  final String? uploadMethod;
  final Map<String, String> uploadHeaders;
  final DateTime? uploadExpiresAt;
  final String? uploadProtocol;
  final int? partSizeBytes;
  final int? partCount;
  final DateTime? sessionExpiresAt;

  factory UploadResult.fromJson(Map<String, Object?> json) {
    final rawHeaders = json['uploadHeaders'];

    return UploadResult(
      id: json['id'] as String,
      videoS3Key: json['videoS3Key'] as String,
      storageProvider: json['storageProvider'] as String? ?? 'private',
      uploadUrl: json['uploadUrl'] as String?,
      uploadMethod: json['uploadMethod'] as String?,
      uploadHeaders: rawHeaders is Map
          ? rawHeaders.map((key, value) => MapEntry('$key', '$value'))
          : const {},
      uploadExpiresAt: json['uploadExpiresAt'] is String
          ? DateTime.tryParse(json['uploadExpiresAt'] as String)
          : null,
      uploadProtocol: json['uploadProtocol'] as String?,
      partSizeBytes: (json['partSizeBytes'] as num?)?.toInt(),
      partCount: (json['partCount'] as num?)?.toInt(),
      sessionExpiresAt: json['sessionExpiresAt'] is String
          ? DateTime.tryParse(json['sessionExpiresAt'] as String)
          : null,
    );
  }
}

const _uploadUrlExpirySafetyMargin = Duration(seconds: 30);
const _uploadUrlExpiredCode = 'UPLOAD_URL_EXPIRED';
const _uploadCompletionInProgressCode = 'UPLOAD_COMPLETION_IN_PROGRESS';
const _multipartUploadProtocol = 'multipart-v1';
const _multipartPartMaxAttempts = 3;
const _multipartCompletionPollDelays = <Duration>[
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 4),
];

enum _MultipartCompletionResolution {
  completed,
  stillCompleting,
  notCompleted,
}

class _MultipartCompletionStillInProgress implements Exception {
  const _MultipartCompletionStillInProgress({
    required this.originalError,
    required this.originalStackTrace,
  });

  final Object originalError;
  final StackTrace originalStackTrace;
}

class _MultipartUploadPart {
  const _MultipartUploadPart({
    required this.partNumber,
    required this.sizeBytes,
    required this.uploadUrl,
    required this.uploadMethod,
    required this.uploadHeaders,
    this.uploadExpiresAt,
  });

  final int partNumber;
  final int sizeBytes;
  final String uploadUrl;
  final String uploadMethod;
  final Map<String, String> uploadHeaders;
  final DateTime? uploadExpiresAt;

  factory _MultipartUploadPart.fromJson(Map<String, Object?> json) {
    final rawHeaders = json['uploadHeaders'];

    return _MultipartUploadPart(
      partNumber: (json['partNumber'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      uploadUrl: json['uploadUrl'] as String? ?? '',
      uploadMethod: json['uploadMethod'] as String? ?? '',
      uploadHeaders: rawHeaders is Map
          ? rawHeaders.map((key, value) => MapEntry('$key', '$value'))
          : const {},
      uploadExpiresAt: json['uploadExpiresAt'] is String
          ? DateTime.tryParse(json['uploadExpiresAt'] as String)
          : null,
    );
  }
}

class _CompletedMultipartPart {
  const _CompletedMultipartPart({
    required this.partNumber,
    required this.etag,
  });

  final int partNumber;
  final String etag;

  Map<String, Object?> toJson() => {
        'partNumber': partNumber,
        'etag': etag,
      };
}

typedef UploadCreator = Future<UploadResult> Function(
  CreateUploadRequest request,
);
typedef UploadFileSender = Future<void> Function(
  UploadResult upload,
  File file,
);
typedef UploadSourceSender = Future<void> Function(
  UploadResult upload,
  UploadSource source,
);

/// How much of one file [PostDeeApiClient.uploadVideoSource] has handed to
/// the network: [sentBytes] of [totalBytes]. It goes back when a part (or a
/// legacy single request) is sent again, by the bytes of that attempt, and it
/// reaches each multipart part's end once that part is stored.
typedef UploadProgressCallback = void Function(int sentBytes, int totalBytes);

/// A multipart part failed and is sent again: [attempt] (2 or later) of
/// [maxAttempts] for [partNumber]. Its bytes were already taken back from
/// the [UploadProgressCallback] count.
typedef UploadRetryCallback = void Function(
    int partNumber, int attempt, int maxAttempts);

/// Thrown by [PostDeeApiClient.uploadVideoFile] when its `isCancelled` check
/// asks it to stop. The check is read before each part and while a request
/// is on its way, which is then closed. A multipart upload is aborted on the
/// server before this is thrown, so no half-finished upload is left open.
class UploadCancelledException implements Exception {
  const UploadCancelledException();

  @override
  String toString() => 'UploadCancelledException';
}

// Turns a polled `isCancelled` check into a signal that fires once, so a
// request on its way can be closed instead of waiting for its answer.
class _UploadCancelWatch {
  _UploadCancelWatch(this._isCancelled) {
    _timer = Timer.periodic(uploadCancelPollInterval, (_) => check());
  }

  final bool Function() _isCancelled;
  final _fired = Completer<void>();
  Timer? _timer;

  Future<void> get signal => _fired.future;

  /// Reads the check now; true once it has asked to stop.
  bool check() {
    if (_fired.isCompleted) return true;
    var cancelled = false;
    try {
      cancelled = _isCancelled();
    } catch (_) {/* The checks before each part still report this. */}
    if (cancelled) {
      _fired.complete();
      stop();
    }
    return cancelled;
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Thrown when the caller's cancel signal closes a request before it answered.
/// The connection is closed at once, so the server sees the client leave and
/// releases any AI caption credits it reserved for the request.
class ApiRequestCancelledException implements Exception {
  const ApiRequestCancelledException();

  @override
  String toString() => 'ApiRequestCancelledException';
}

/// Creates an upload and retries a legacy signed URL once only when R2 says
/// that the first URL expired. Managed multipart uploads refresh and retry each
/// part inside [PostDeeApiClient.uploadVideoFile] instead.
Future<UploadResult> createAndUploadFileWithRetry({
  required CreateUploadRequest request,
  required File file,
  required UploadCreator createUpload,
  required UploadFileSender uploadFile,
  void Function()? onRetry,
}) =>
    createAndUploadSourceWithRetry(
      request: request,
      source: FileUploadSource(file),
      createUpload: createUpload,
      // The caller's sender still receives the very same File object.
      uploadSource: (upload, _) => uploadFile(upload, file),
      onRetry: onRetry,
    );

/// [createAndUploadFileWithRetry] for any [UploadSource], such as a video
/// picked in a browser, where there is no `dart:io` file.
Future<UploadResult> createAndUploadSourceWithRetry({
  required CreateUploadRequest request,
  required UploadSource source,
  required UploadCreator createUpload,
  required UploadSourceSender uploadSource,
  void Function()? onRetry,
}) async {
  for (var attempt = 0; attempt < 2; attempt += 1) {
    final upload = await createUpload(request);

    try {
      await uploadSource(upload, source);
      return upload;
    } on ApiException catch (error) {
      if (upload.uploadProtocol == _multipartUploadProtocol ||
          error.code != _uploadUrlExpiredCode ||
          attempt > 0) {
        rethrow;
      }

      onRetry?.call();
    }
  }

  throw const ApiException(
    'ลิงก์อัปโหลดหมดอายุ กรุณาลองอีกครั้ง',
    code: _uploadUrlExpiredCode,
  );
}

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

/// Legacy quote helper, retained for old response compatibility.
int captionCreditsPerChannel(String tier) => captionCreditsPerGeneration(tier);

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
  });

  final String plan;
  final RealClipCaptionQuota quota;

  /// Only a server that advertises an enabled Smart tier gets the mode picker;
  /// older servers and a disabled switch keep Standard only.
  final bool smartTierEnabled;

  /// Typed current fixtures default to the current contract. Network responses
  /// must explicitly advertise the model and its prices; old APIs parse false.
  final bool perGenerationPricing;

  bool get isPaid => plan == 'STARTER' || plan == 'PRO' || plan == 'BUSINESS';

  int get availableCount => !isPaid
      ? 0
      : quota.availableGenerations ??
          quota.remainingThisMonth + quota.addonRemaining;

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
  });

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

class LinkInBioLinkResult {
  const LinkInBioLinkResult(
      {required this.id,
      required this.title,
      required this.url,
      this.category = '',
      this.icon = 'auto',
      this.font,
      this.textColor,
      this.buttonColor});
  final String id;
  final String title;
  final String url;
  final String category;
  final String icon;
  final String? font;
  final String? textColor;
  final String? buttonColor;
  Map<String, Object?> toJson() {
    try {
      validateLinkInBioLinkOptions(
          category: category,
          icon: icon,
          font: font,
          textColor: textColor,
          buttonColor: buttonColor);
    } on FormatException {
      throw const ApiException('Link in Bio contains invalid link styles');
    }
    return {
      'id': id,
      'title': title,
      'url': url,
      if (category.trim().isNotEmpty) 'category': category,
      if (icon != 'auto') 'icon': icon,
      if (font != null) 'font': font,
      if (textColor != null) 'textColor': textColor,
      if (buttonColor != null) 'buttonColor': buttonColor
    };
  }

  factory LinkInBioLinkResult.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final title = json['title'];
    final url = json['url'];
    if (id is! String ||
        id.trim().isEmpty ||
        id.length > 80 ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 80 ||
        url is! String ||
        url.length > 2048 ||
        RegExp(r'\s').hasMatch(url)) {
      throw const ApiException('Link in Bio response contains invalid links');
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.isAbsolute ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.userInfo.isNotEmpty) {
      throw const ApiException('Link in Bio response contains an unsafe URL');
    }
    for (final key in const [
      'category',
      'icon',
      'font',
      'textColor',
      'buttonColor'
    ]) {
      if (json.containsKey(key) && json[key] is! String) {
        throw const ApiException(
            'Link in Bio response contains invalid link styles');
      }
    }
    final link = LinkInBioLinkResult(
        id: id,
        title: title,
        url: url,
        category: json['category'] as String? ?? '',
        icon: json['icon'] as String? ?? 'auto',
        font: json['font'] as String?,
        textColor: json['textColor'] as String?,
        buttonColor: json['buttonColor'] as String?);
    link.toJson();
    return link;
  }
}

class LinkInBioProfileResult {
  const LinkInBioProfileResult({
    required this.storeName,
    required this.slug,
    required this.links,
    required this.isPublished,
    required this.updatedAt,
    this.publishedAt,
    this.publicPath,
    this.publicUrl,
    this.appearance = const LinkInBioAppearance(),
  });
  final String storeName;
  final String slug;
  final List<LinkInBioLinkResult> links;
  final bool isPublished;
  final DateTime? publishedAt;
  final DateTime updatedAt;
  final String? publicPath;
  final Uri? publicUrl;
  final LinkInBioAppearance appearance;

  factory LinkInBioProfileResult.fromJson(Map<String, Object?> json,
      {required Uri apiBaseUri,
      String publicStoreLinkHost = AppConfig.publicStoreLinkHost}) {
    final name = json['storeName'];
    final slug = json['slug'];
    final rawLinks = json['links'];
    final published = json['isPublished'];
    final updatedAt = json['updatedAt'] is String
        ? DateTime.tryParse(json['updatedAt'] as String)
        : null;
    final publishedAt = json['publishedAt'] is String
        ? DateTime.tryParse(json['publishedAt'] as String)
        : null;
    final path = json['publicPath'];
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > 80 ||
        slug is! String ||
        slug.length < 3 ||
        slug.length > 40 ||
        !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(slug) ||
        rawLinks is! List ||
        rawLinks.isEmpty ||
        rawLinks.length > 50 ||
        published is! bool ||
        updatedAt == null ||
        (published && (publishedAt == null || path != '/p/$slug')) ||
        (!published && path != null) ||
        !const {'http', 'https'}.contains(apiBaseUri.scheme) ||
        apiBaseUri.host.isEmpty ||
        apiBaseUri.userInfo.isNotEmpty) {
      throw const ApiException('Link in Bio response is incomplete or unsafe');
    }
    final links = rawLinks.map((item) {
      if (item is! Map<String, Object?>) {
        throw const ApiException('Link in Bio response contains invalid links');
      }
      return LinkInBioLinkResult.fromJson(item);
    }).toList(growable: false);
    if (links.map((link) => link.id).toSet().length != links.length) {
      throw const ApiException('Link in Bio response contains duplicate links');
    }
    var appearance = const LinkInBioAppearance();
    if (json.containsKey('appearance')) {
      final rawAppearance = json['appearance'];
      if (rawAppearance is! Map<String, Object?>) {
        throw const ApiException(
            'Link in Bio response contains invalid appearance');
      }
      try {
        appearance = LinkInBioAppearance.fromJson(rawAppearance);
      } on FormatException {
        throw const ApiException(
            'Link in Bio response contains invalid appearance');
      }
    }
    if (appearance.featuredLinkId != null &&
        !links.any((link) => link.id == appearance.featuredLinkId)) {
      throw const ApiException(
          'Link in Bio response references an unknown featured link');
    }
    final apiPublicUrl =
        published ? Uri.parse(apiBaseUri.origin).resolve(path as String) : null;
    return LinkInBioProfileResult(
      storeName: name,
      slug: slug,
      links: links,
      isPublished: published,
      updatedAt: updatedAt,
      publishedAt: publishedAt,
      publicPath: path as String?,
      publicUrl: apiPublicUrl == null
          ? null
          : _trustedPublicUrl(json['publicUrl'],
                  slug: slug,
                  apiPublicUrl: apiPublicUrl,
                  publicStoreLinkHost: publicStoreLinkHost) ??
              apiPublicUrl,
      appearance: appearance,
    );
  }

  static final _publicStoreLinkHostPattern = RegExp(
      r'^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?$');

  // Newer servers may also send a full `publicUrl` on the short store-link
  // host. It is shown only when it is exactly one of the expected addresses
  // for this slug; any other value is ignored and the verified API-host link
  // above is shown instead, so a server on a host this build does not know
  // still leaves the store link working.
  static Uri? _trustedPublicUrl(Object? raw,
      {required String slug,
      required Uri apiPublicUrl,
      required String publicStoreLinkHost}) {
    if (raw is! String) return null;
    final host = publicStoreLinkHost;
    final trusted = <String>{
      apiPublicUrl.toString(),
      if (_publicStoreLinkHostPattern.hasMatch(host)) ...[
        'https://$host/$slug',
        'https://$host/p/$slug',
      ],
    };
    return trusted.contains(raw) ? Uri.parse(raw) : null;
  }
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

class SubscriptionStatusResult {
  const SubscriptionStatusResult({
    required this.userId,
    required this.plan,
    this.purchasedPlan,
    required this.status,
    int? maxProfileLinks,
    this.monthlyPostLimit,
    this.monthlyAiCaptionLimit,
    this.businessPlanAvailable = false,
    this.canUsePremiumProfileThemes = false,
    this.usedPostsThisMonth,
    this.remainingPostsThisMonth,
    this.monthlyQuotaResetsAt,
    this.baseMonthlyPostLimit,
    this.addonPostUnits = 0,
    this.addonAiCaptions = 0,
    this.addonExpiresAt,
    this.addonCreditsExpire = false,
    this.availablePostUnits,
    required this.canSchedule,
    required this.canUseAiCaptions,
    required this.canUseAnalytics,
    this.phoneVerified = false,
    this.requiresPhoneVerification = false,
    this.canUseFreePostQuota = false,
    this.canUseAiAudioReview = false,
    this.canUseAiVideoReview = false,
    this.socialAccountSets = 1,
    this.socialAccountSetsByPlan,
    this.socialAccountSetsIncluded,
    this.socialAccountSetsBought,
    this.socialAccountSetsMax,
    this.extraAccountSetsAvailable = false,
    this.unlimitedPosts = false,
    this.platformDailyPostLimits,
    this.platformDailyDraftLimits,
  }) : _maxProfileLinks = maxProfileLinks;

  final String userId;
  final String plan;
  // Separate verified paid access from effective access augmented by a trial.
  final String? purchasedPlan;
  final String status;
  final int? _maxProfileLinks;
  final int? monthlyPostLimit;
  final int? monthlyAiCaptionLimit;
  /// Explicit server readiness for new Business sales. Old APIs default off.
  final bool businessPlanAvailable;
  /// Server-owned paid membership. Older APIs fail closed for member themes.
  final bool canUsePremiumProfileThemes;
  final int? usedPostsThisMonth;
  final int? remainingPostsThisMonth;
  /// Server-owned UTC month boundary, independent of purchased credit lifetime.
  final DateTime? monthlyQuotaResetsAt;
  final int? baseMonthlyPostLimit;
  final int addonPostUnits;
  final int addonAiCaptions;
  final DateTime? addonExpiresAt;
  final bool addonCreditsExpire;
  final int? availablePostUnits;
  final bool canSchedule;
  final bool canUseAiCaptions;
  final bool canUseAnalytics;
  final bool phoneVerified;
  final bool requiresPhoneVerification;
  final bool canUseFreePostQuota;
  final bool canUseAiAudioReview;
  final bool canUseAiVideoReview;

  /// How many numbered account sets the current plan may use. Older APIs,
  /// and the API while account sets are switched off, mean 1.
  final int socialAccountSets;

  /// Account sets for each plan code, sent only while account sets are
  /// switched on. Null otherwise.
  final Map<String, int>? socialAccountSetsByPlan;

  /// Sets included in the plan, sent only while extra account sets are on;
  /// [socialAccountSets] then also counts the bought sets. Null otherwise.
  final int? socialAccountSetsIncluded;

  /// Bought extra sets that count now (0 to 9), sent only while extra
  /// account sets are on. Null otherwise.
  final int? socialAccountSetsBought;

  /// The most sets a member can have, sent only while extra account sets
  /// are on. Null otherwise.
  final int? socialAccountSetsMax;

  /// Whether this member may buy extra account sets now. Older APIs, and the
  /// API while extra sets are switched off, mean false.
  final bool extraAccountSetsAvailable;

  /// True when the plan has no monthly post limit (Business since
  /// 2026-11-24). [monthlyPostLimit], [baseMonthlyPostLimit],
  /// [remainingPostsThisMonth] and [availablePostUnits] are null then, and
  /// the app never blocks on the monthly quota. Older APIs mean false.
  final bool unlimitedPosts;

  /// Posts each connected account may publish in any rolling 24 hours, by
  /// platform API value (for example `TIKTOK`). Null from older APIs.
  final Map<String, int>? platformDailyPostLimits;

  /// Inbox drafts each connected account may send in any rolling 24 hours,
  /// by platform API value (today only `TIKTOK`). Null from older APIs.
  final Map<String, int>? platformDailyDraftLimits;

  bool get isStarter => plan == 'STARTER';
  bool get isPro => plan == 'PRO';
  bool get isBusiness => plan == 'BUSINESS';
  bool get isPaid => isStarter || isPro || isBusiness;
  bool get hasProFeatures => isPro || isBusiness;

  /// The effective plan includes active trial access. Missing or invalid values
  /// from older servers must never mean unlimited links or grant a higher tier.
  int get maxProfileLinks {
    final planLimit = switch (plan.toUpperCase()) {
      'STARTER' => 7,
      'PRO' => 20,
      'BUSINESS' => 50,
      _ => 2,
    };
    final serverLimit = _maxProfileLinks;
    return serverLimit != null && serverLimit >= 1 && serverLimit <= 50 &&
            serverLimit < planLimit
        ? serverLimit
        : planLimit;
  }

  factory SubscriptionStatusResult.fromJson(Map<String, Object?> json) =>
      SubscriptionStatusResult(
        userId: json['userId'] as String,
        plan: json['plan'] as String,
        purchasedPlan: json['purchasedPlan'] as String?,
        status: json['status'] as String,
        maxProfileLinks: json['maxProfileLinks'] is int
            ? json['maxProfileLinks'] as int : null,
        monthlyPostLimit: json['monthlyPostLimit'] as int?,
        monthlyAiCaptionLimit: json['monthlyAiCaptionLimit'] is int
            ? json['monthlyAiCaptionLimit'] as int : null,
        businessPlanAvailable: json['businessPlanAvailable'] == true,
        canUsePremiumProfileThemes: json['canUsePremiumProfileThemes'] == true,
        usedPostsThisMonth: json['usedPostsThisMonth'] as int?,
        remainingPostsThisMonth: json['remainingPostsThisMonth'] as int?,
        monthlyQuotaResetsAt: DateTime.tryParse(
            json['monthlyQuotaResetsAt'] as String? ?? '')?.toUtc(),
        baseMonthlyPostLimit: json['baseMonthlyPostLimit'] as int?,
        addonPostUnits: json['addonPostUnits'] as int? ?? 0,
        addonAiCaptions: json['addonAiCaptions'] as int? ?? 0,
        addonExpiresAt: DateTime.tryParse(json['addonExpiresAt'] as String? ?? ''),
        addonCreditsExpire: json['addonCreditsExpire'] as bool? ?? (json['addonExpiresAt'] != null),
        availablePostUnits: json['availablePostUnits'] as int?,
        phoneVerified: json['phoneVerified'] as bool? ?? false,
        requiresPhoneVerification:
            json['requiresPhoneVerification'] as bool? ?? false,
        canUseFreePostQuota: json['canUseFreePostQuota'] as bool? ?? false,
        canSchedule: json['canSchedule'] as bool,
        canUseAiCaptions: json['canUseAiCaptions'] as bool,
        canUseAnalytics: json['canUseAnalytics'] as bool,
        canUseAiAudioReview: json['canUseAiAudioReview'] as bool? ?? false,
        canUseAiVideoReview: json['canUseAiVideoReview'] as bool? ?? false,
        socialAccountSets:
            readSocialAccountSetCount(json['socialAccountSets']) ?? 1,
        socialAccountSetsByPlan:
            _readAccountSetsPerPlan(json['socialAccountSetsByPlan']),
        socialAccountSetsIncluded:
            readSocialAccountSetCount(json['socialAccountSetsIncluded']),
        socialAccountSetsBought:
            readExtraAccountSetCount(json['socialAccountSetsBought']),
        socialAccountSetsMax:
            readSocialAccountSetCount(json['socialAccountSetsMax']),
        extraAccountSetsAvailable: json['extraAccountSetsAvailable'] == true,
        unlimitedPosts: json['unlimitedPosts'] == true,
        platformDailyPostLimits:
            _readPlatformDailyLimits(json['platformDailyPostLimits']),
        platformDailyDraftLimits:
            _readPlatformDailyLimits(json['platformDailyDraftLimits']),
      );

  /// A platform-keyed map of positive whole numbers; anything malformed is
  /// dropped, and an empty or missing map reads as null.
  static Map<String, int>? _readPlatformDailyLimits(Object? value) {
    if (value is! Map) return null;
    final result = <String, int>{};
    for (final entry in value.entries) {
      final key = entry.key;
      final limit = entry.value;
      if (key is String && key.isNotEmpty && limit is int && limit > 0) {
        result[key] = limit;
      }
    }
    return result.isEmpty ? null : Map.unmodifiable(result);
  }

  static Map<String, int>? _readAccountSetsPerPlan(Object? value) {
    if (value is! Map) return null;
    final result = <String, int>{};
    for (final plan in const ['BASIC', 'STARTER', 'PRO', 'BUSINESS']) {
      final limit = readSocialAccountSetCount(value[plan]);
      if (limit != null) result[plan] = limit;
    }
    return result.isEmpty ? null : Map.unmodifiable(result);
  }
}

/// A count of account sets: a whole number from 1 to 10, or null for
/// anything else so a malformed value never widens a limit.
int? readSocialAccountSetCount(Object? value) =>
    value is int && value >= 1 && value <= 10 ? value : null;

/// A count of bought extra account sets: a whole number from 0 to 9, or null
/// for anything else so a malformed value never widens a limit.
int? readExtraAccountSetCount(Object? value) =>
    value is int && value >= 0 && value <= 9 ? value : null;

/// Why a member cannot buy extra account sets now.
enum ExtraAccountSetsIneligibleReason {
  /// Selling is switched off on the server.
  disabled,

  /// The Basic plan cannot use extra sets.
  basicPlan,

  /// A trial alone (no bought plan) cannot buy extra sets.
  trialOnly,

  /// The member already has the most sets.
  atMaximum,

  /// A reason this app version does not know.
  other,
}

/// The state of the member's extra account sets add-on in the store.
enum ExtraAccountSetsSubscriptionStatus {
  active,

  /// The store could not take the renewal payment; the sets still count
  /// during the store's grace period.
  billingIssue,
  expired,
}

/// The member's extra account sets add-on as PostDee last read it.
class ExtraAccountSetsSubscription {
  const ExtraAccountSetsSubscription({
    required this.productId,
    required this.boughtSets,
    required this.status,
    this.periodEnd,
    this.willRenew = true,
    this.store,
  });

  final String productId;

  /// Sets the product buys (1 to 9).
  final int boughtSets;
  final ExtraAccountSetsSubscriptionStatus status;

  /// When the paid access ends, including any grace period.
  final DateTime? periodEnd;
  final bool willRenew;

  /// The store it was bought in, as the server names it (for example
  /// `PLAY_STORE`); only for support, never shown.
  final String? store;

  static ExtraAccountSetsSubscription? _read(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final productId = raw['productId'];
    final boughtSets = raw['boughtSets'];
    if (productId is! String ||
        boughtSets is! int ||
        _extraAccountSetsQuantityOf(productId) != boughtSets) {
      return null;
    }
    final status = switch (raw['status']) {
      'ACTIVE' => ExtraAccountSetsSubscriptionStatus.active,
      'BILLING_ISSUE' => ExtraAccountSetsSubscriptionStatus.billingIssue,
      'EXPIRED' => ExtraAccountSetsSubscriptionStatus.expired,
      _ => null,
    };
    if (status == null) return null;
    final periodEnd = raw['periodEnd'];
    final store = raw['store'];
    return ExtraAccountSetsSubscription(
      productId: productId,
      boughtSets: boughtSets,
      status: status,
      periodEnd: periodEnd is String ? DateTime.tryParse(periodEnd) : null,
      willRenew: raw['willRenew'] != false,
      store: store is String && store.trim().isNotEmpty ? store : null,
    );
  }
}

/// One quantity the member may choose. Prices come only from the store.
class ExtraAccountSetsProduct {
  const ExtraAccountSetsProduct({
    required this.productId,
    required this.boughtSets,
    required this.totalSets,
    this.current = false,
  });

  final String productId;

  /// Sets this product buys (1 to 9).
  final int boughtSets;

  /// All the member's sets with this product: plan sets plus bought sets.
  final int totalSets;

  /// Whether the member pays for this quantity now.
  final bool current;

  static ExtraAccountSetsProduct? _read(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final productId = raw['productId'];
    final boughtSets = raw['boughtSets'];
    final totalSets = raw['totalSets'];
    if (productId is! String ||
        boughtSets is! int ||
        _extraAccountSetsQuantityOf(productId) != boughtSets ||
        totalSets is! int ||
        totalSets <= boughtSets ||
        totalSets > _maxSocialAccountSets) {
      return null;
    }
    return ExtraAccountSetsProduct(
      productId: productId,
      boughtSets: boughtSets,
      totalSets: totalSets,
      current: raw['current'] == true,
    );
  }
}

/// GET /billing/extra-account-sets and its refresh answer.
class ExtraAccountSetsStatus {
  const ExtraAccountSetsStatus({
    required this.enabled,
    this.eligible = false,
    this.ineligibleReason,
    this.entitlementId,
    this.includedSets = 1,
    this.boughtSets = 0,
    this.paidSets = 0,
    int? accountSetLimit,
    this.maxSets = _maxSocialAccountSets,
    this.maxBoughtSets = 0,
    this.subscription,
    this.products = const [],
  }) : accountSetLimit = accountSetLimit ?? includedSets + boughtSets;

  final bool enabled;
  final bool eligible;

  /// Null while [eligible].
  final ExtraAccountSetsIneligibleReason? ineligibleReason;

  /// The store entitlement the server reads; the app buys only when it
  /// matches [AppConfig.extraAccountSetsEntitlementId].
  final String? entitlementId;

  /// Sets included in the plan.
  final int includedSets;

  /// Bought sets that count now.
  final int boughtSets;

  /// Bought sets the member pays for now; more than [boughtSets] when some
  /// cannot be used (on Basic, or above [maxSets]).
  final int paidSets;
  final int accountSetLimit;
  final int maxSets;
  final int maxBoughtSets;
  final ExtraAccountSetsSubscription? subscription;

  /// The quantities on sale, fewest first. Empty when the member cannot buy.
  final List<ExtraAccountSetsProduct> products;

  /// Whether the member may choose a quantity now.
  bool get canBuy =>
      enabled &&
      eligible &&
      products.isNotEmpty &&
      (entitlementId == null ||
          entitlementId == AppConfig.extraAccountSetsEntitlementId);

  /// Paid sets that do not count now.
  int get unusedPaidSets => paidSets > boughtSets ? paidSets - boughtSets : 0;

  /// The quantity the member pays for now, if it is on sale.
  ExtraAccountSetsProduct? get currentProduct {
    for (final product in products) {
      if (product.current) return product;
    }
    return null;
  }

  ExtraAccountSetsProduct? productFor(int boughtSets) {
    for (final product in products) {
      if (product.boughtSets == boughtSets) return product;
    }
    return null;
  }

  factory ExtraAccountSetsStatus.fromJson(Map<String, Object?> json) {
    if (json['status'] != 'ok' || json['enabled'] is! bool) {
      throw const ApiException('Extra account sets response is invalid',
          code: extraAccountSetsInvalidCode);
    }
    final enabled = json['enabled'] == true;
    final eligible = enabled && json['eligible'] == true;
    final includedSets = readSocialAccountSetCount(json['includedSets']) ?? 1;
    final boughtSets = readExtraAccountSetCount(json['boughtSets']) ?? 0;
    final products = <ExtraAccountSetsProduct>[];
    final seen = <String>{};
    final rawProducts = json['products'];
    if (rawProducts is List) {
      for (final item
          in rawProducts.take(AppConfig.extraAccountSetsProductIds.length)) {
        final product = ExtraAccountSetsProduct._read(item);
        if (product != null && seen.add(product.productId)) {
          products.add(product);
        }
      }
    }
    products.sort((a, b) => a.boughtSets.compareTo(b.boughtSets));
    final entitlementId = json['entitlementId'];
    return ExtraAccountSetsStatus(
      enabled: enabled,
      eligible: eligible,
      ineligibleReason: eligible
          ? null
          : switch (json['ineligibleReason']) {
              'DISABLED' => ExtraAccountSetsIneligibleReason.disabled,
              'BASIC_PLAN' => ExtraAccountSetsIneligibleReason.basicPlan,
              'TRIAL_ONLY' => ExtraAccountSetsIneligibleReason.trialOnly,
              'AT_MAXIMUM' => ExtraAccountSetsIneligibleReason.atMaximum,
              _ when !enabled => ExtraAccountSetsIneligibleReason.disabled,
              _ => ExtraAccountSetsIneligibleReason.other,
            },
      entitlementId: entitlementId is String ? entitlementId : null,
      includedSets: includedSets,
      boughtSets: boughtSets,
      paidSets: readExtraAccountSetCount(json['paidSets']) ?? boughtSets,
      accountSetLimit: readSocialAccountSetCount(json['accountSetLimit']) ??
          (includedSets + boughtSets).clamp(1, _maxSocialAccountSets),
      maxSets:
          readSocialAccountSetCount(json['maxSets']) ?? _maxSocialAccountSets,
      maxBoughtSets: readExtraAccountSetCount(json['maxBoughtSets']) ?? 0,
      subscription: ExtraAccountSetsSubscription._read(json['subscription']),
      products: eligible ? List.unmodifiable(products) : const [],
    );
  }
}

/// The code of an extra account sets answer the app cannot read.
const extraAccountSetsInvalidCode = 'EXTRA_ACCOUNT_SETS_INVALID';

/// Sets an extra account sets product buys, or null for any other id. The
/// API sends base product ids, so the match is exact.
int? _extraAccountSetsQuantityOf(String productId) {
  final index = AppConfig.extraAccountSetsProductIds.indexOf(productId);
  return index < 0 ? null : index + 1;
}

/// A sale offer for an immutable credit grant. Store-localized prices remain
/// separate from this Thai reference price and never determine credited units.
class AddonCatalogProduct {
  const AddonCatalogProduct({required this.id, required this.productId,
    required this.postUnits, required this.aiCaptions, required this.priceThb,
    required this.enabled, required this.eligible});

  final String id;
  final String productId;
  final int postUnits;
  final int aiCaptions;
  final int priceThb;
  final bool enabled;
  final bool eligible;

  static const approvedDefinitions = <AddonCatalogProduct>[
    AddonCatalogProduct(id: 'small',
      productId: AppConfig.storeSmallPostCaptionAddonProductId,
      postUnits: 40, aiCaptions: 25, priceThb: 49,
      enabled: false, eligible: false),
    AddonCatalogProduct(id: 'medium',
      productId: AppConfig.storeMediumPostCaptionAddonProductId,
      postUnits: 90, aiCaptions: 50, priceThb: 99,
      enabled: false, eligible: false),
    AddonCatalogProduct(id: 'large',
      productId: AppConfig.storeLargePostCaptionAddonProductId,
      postUnits: 190, aiCaptions: 100, priceThb: 199,
      enabled: false, eligible: false),
  ];

  static AddonCatalogProduct? definitionFor(String productId) {
    for (final product in approvedDefinitions) {
      if (product.productId == productId) return product;
    }
    return null;
  }

  bool get hasApprovedDefinition {
    final definition = definitionFor(productId);
    return definition != null && id == definition.id &&
        postUnits == definition.postUnits && aiCaptions == definition.aiCaptions &&
        priceThb == definition.priceThb;
  }

  bool sameOfferAs(AddonCatalogProduct other) =>
      id == other.id && productId == other.productId &&
      postUnits == other.postUnits && aiCaptions == other.aiCaptions &&
      priceThb == other.priceThb && enabled == other.enabled && eligible == other.eligible;

  factory AddonCatalogProduct.fromJson(Map<String, Object?> json) {
    if (json['id'] is! String || json['productId'] is! String ||
        json['postUnits'] is! int || json['aiCaptions'] is! int ||
        json['priceThb'] is! int || json['enabled'] is! bool ||
        json['eligible'] is! bool ||
        (json['eligible'] == true && json['enabled'] != true)) {
      throw const ApiException('Invalid add-on product response');
    }
    final product = AddonCatalogProduct(id: json['id'] as String,
        productId: json['productId'] as String, postUnits: json['postUnits'] as int,
        aiCaptions: json['aiCaptions'] as int, priceThb: json['priceThb'] as int,
        enabled: json['enabled'] as bool, eligible: json['eligible'] as bool);
    if (!product.hasApprovedDefinition) {
      throw const ApiException('Unknown or changed add-on product');
    }
    return product;
  }
}

class AddonCatalogResult {
  const AddonCatalogResult({required this.enabled, required this.eligible,
    required this.productId, required this.postUnits, required this.aiCaptions,
    required this.priceThb, required this.policyVersion, required this.creditsExpire,
    this.expiresAt, required this.purchasedPacks,
    this.addonPostUnits = 0, this.addonAiCaptions = 0,
    this.catalogVersion, this.products});
  final bool enabled;
  final bool eligible;
  final String productId;
  final int postUnits;
  final int aiCaptions;
  final int priceThb;
  final int policyVersion;
  final bool creditsExpire;
  final DateTime? expiresAt;
  final int purchasedPacks;
  final int addonPostUnits;
  final int addonAiCaptions;
  final int? catalogVersion;
  /// Null means the legacy single-product API. An empty list is an explicit
  /// multi-product catalog with no sale offers, never a legacy fallback.
  final List<AddonCatalogProduct>? products;
  bool get hasNonExpiringPolicy => policyVersion == 2 && !creditsExpire && expiresAt == null;

  factory AddonCatalogResult.fromJson(Map<String, Object?> json) {
    if (json['status'] != 'ok' || json['enabled'] is! bool ||
        json['eligible'] is! bool || json['productId'] is! String ||
        json['postUnits'] is! int || json['aiCaptions'] is! int ||
        json['priceThb'] is! int || json['policyVersion'] != 2 ||
        json['creditsExpire'] != false || !json.containsKey('expiresAt') || json['expiresAt'] != null ||
        json['addonPostUnits'] is! int || json['addonAiCaptions'] is! int ||
        (json['addonPostUnits'] as int) < 0 || (json['addonAiCaptions'] as int) < 0 ||
        json['purchasedPacks'] is! int) {
      throw const ApiException('Invalid add-on catalog response');
    }
    List<AddonCatalogProduct>? products;
    if (json.containsKey('catalogVersion') || json['products'] != null) {
      final rawProducts = json['products'];
      if (json['catalogVersion'] != 3 || rawProducts is! List) {
        throw const ApiException('Invalid add-on catalog version');
      }
      final ids = <String>{};
      final productIds = <String>{};
      products = [];
      for (final raw in rawProducts) {
        if (raw is! Map<String, Object?>) {
          throw const ApiException('Invalid add-on catalog product');
        }
        final product = AddonCatalogProduct.fromJson(raw);
        if (!ids.add(product.id) || !productIds.add(product.productId)) {
          throw const ApiException('Duplicate add-on catalog product');
        }
        products.add(product);
      }
      products = List.unmodifiable(products);
    }
    return AddonCatalogResult(enabled: json['enabled'] as bool,
      eligible: json['eligible'] as bool, productId: json['productId'] as String,
      postUnits: json['postUnits'] as int, aiCaptions: json['aiCaptions'] as int,
      priceThb: json['priceThb'] as int, policyVersion: 2, creditsExpire: false,
      expiresAt: null, purchasedPacks: json['purchasedPacks'] as int,
      addonPostUnits: json['addonPostUnits'] as int, addonAiCaptions: json['addonAiCaptions'] as int,
      catalogVersion: products == null ? null : 3, products: products);
  }
}

class AddonConfirmationResult {
  const AddonConfirmationResult({required this.confirmed,
    required this.transactionId, this.transactionIdKind = 'STORE', this.postUnits = 0, this.aiCaptions = 0,
    required this.policyVersion, required this.creditsExpire, this.expiresAt,
    this.productId});
  final bool confirmed;
  final String transactionId;
  final String transactionIdKind;
  final int postUnits;
  final int aiCaptions;
  final String? productId;
  final DateTime? expiresAt;
  final int policyVersion;
  final bool creditsExpire;
  bool get hasNonExpiringPolicy => policyVersion == 2 && !creditsExpire && expiresAt == null;

  factory AddonConfirmationResult.fromJson(Map<String, Object?> json) {
    final transactionIdKind = json.containsKey('transactionIdKind') ? json['transactionIdKind'] : 'STORE';
    if (json['status'] != 'ok' || json['confirmed'] is! bool ||
        json['transactionId'] is! String ||
        (json['transactionId'] as String).isEmpty || json['policyVersion'] != 2 ||
        json['creditsExpire'] != false || !json.containsKey('expiresAt') || json['expiresAt'] != null ||
        (transactionIdKind != 'STORE' && transactionIdKind != 'REVENUECAT') ||
        (json.containsKey('productId') && (json['productId'] is! String ||
            (json['productId'] as String).isEmpty ||
            (json['productId'] as String).trim() != json['productId']))) {
      throw const ApiException('Invalid add-on confirmation response');
    }
    final confirmed = json['confirmed'] as bool;
    if (confirmed && (json['postUnits'] is! int ||
        json['aiCaptions'] is! int)) {
      throw const ApiException('Add-on confirmation is missing verified credits');
    }
    return AddonConfirmationResult(confirmed: confirmed,
      transactionId: json['transactionId'] as String,
      transactionIdKind: transactionIdKind as String,
      postUnits: json['postUnits'] as int? ?? 0,
      aiCaptions: json['aiCaptions'] as int? ?? 0,
      productId: json['productId'] as String?,
      policyVersion: 2, creditsExpire: false, expiresAt: null);
  }
}

class VerifyStorePurchaseRequest {
  const VerifyStorePurchaseRequest({
    required this.platform,
    this.productId = AppConfig.storeProMonthlyProductId,
    this.purchaseToken,
    this.transactionId,
  });

  const VerifyStorePurchaseRequest.android({
    required String purchaseToken,
    String productId = AppConfig.storeProMonthlyProductId,
  }) : this(
          platform: 'ANDROID',
          productId: productId,
          purchaseToken: purchaseToken,
        );

  const VerifyStorePurchaseRequest.ios({
    required String transactionId,
    String productId = AppConfig.storeProMonthlyProductId,
  }) : this(
          platform: 'IOS',
          productId: productId,
          transactionId: transactionId,
        );

  final String platform;
  final String productId;
  final String? purchaseToken;
  final String? transactionId;

  Map<String, Object?> toJson() => {
        'platform': platform,
        'productId': productId,
        if (purchaseToken != null) 'purchaseToken': purchaseToken,
        if (transactionId != null) 'transactionId': transactionId,
      };
}

class StorePurchaseResult {
  const StorePurchaseResult({
    required this.provider,
    required this.platform,
    required this.productId,
    required this.verifiedAt,
    this.purchaseToken,
    this.transactionId,
  });

  final String provider;
  final String platform;
  final String productId;
  final DateTime verifiedAt;
  final String? purchaseToken;
  final String? transactionId;

  factory StorePurchaseResult.fromJson(Map<String, Object?> json) =>
      StorePurchaseResult(
        provider: json['provider'] as String,
        platform: json['platform'] as String,
        productId: json['productId'] as String,
        verifiedAt: DateTime.parse(json['verifiedAt'] as String),
        purchaseToken: json['purchaseToken'] as String?,
        transactionId: json['transactionId'] as String?,
      );
}

/// When a confirmed store purchase changes the member's paid plan.
enum SubscriptionChangeTiming {
  /// The purchased product (and its plan) applies now.
  immediate,

  /// The store accepted the change, but the current product stays in effect
  /// until its paid period ends; the server plan does not change yet.
  nextRenewal,
}

class StoreSubscriptionVerificationResult {
  const StoreSubscriptionVerificationResult({
    required this.purchase,
    required this.subscription,
    this.changeTiming = SubscriptionChangeTiming.immediate,
  });

  final StorePurchaseResult purchase;
  final SubscriptionStatusResult subscription;
  final SubscriptionChangeTiming changeTiming;

  factory StoreSubscriptionVerificationResult.fromJson(
    Map<String, Object?> json,
  ) {
    final purchase = json['purchase'];
    final subscription = json['subscription'];

    if (purchase is! Map<String, Object?>) {
      throw const ApiException('Store response is missing purchase data');
    }

    if (subscription is! Map<String, Object?>) {
      throw const ApiException('Store response is missing subscription data');
    }

    return StoreSubscriptionVerificationResult(
      purchase: StorePurchaseResult.fromJson(purchase),
      subscription: SubscriptionStatusResult.fromJson(subscription),
    );
  }
}

class QueuedPostResult {
  const QueuedPostResult({
    required this.id,
    required this.videoS3Key,
    required this.platforms,
    required this.status,
    this.idempotentReplay = false,
    this.platformResults = const [],
    this.platformVideoS3Keys = const {},
  });

  final String id;
  final String videoS3Key;
  final List<String> platforms;
  final String status;
  final bool idempotentReplay;
  final List<PostPlatformResult> platformResults;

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
    );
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
    );
  }
}

const _socialPlatformCodes = {
  'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS',
};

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
    this.privateOnlyUntilReview = false,
  });

  final String connectionId;
  final String creatorInfoRevision;
  final TikTokCreatorInfo creatorInfo;

  /// The server posts to this TikTok account through PostDee's own TikTok
  /// app, which TikTok has not approved yet: posts stay visible only to the
  /// creator ("Only me") and TikTok needs the account set to private. Only an
  /// explicit `true` counts; older servers do not send it.
  final bool privateOnlyUntilReview;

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
      privateOnlyUntilReview: json['privateOnlyUntilReview'] == true,
    );
  }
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
    final platform = json['platform'];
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
    this.reconnectRequired = false,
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

  /// Whether this connected account was saved through the earlier publishing
  /// service and must be connected again before it can post. Sent as `true`
  /// only for such an account; missing (older servers) and any other value
  /// mean false. Connecting the platform again in the same account set
  /// replaces the account.
  final bool reconnectRequired;

  /// A connected account that must be connected again before it can post.
  bool get needsReconnect => connected && reconnectRequired;

  /// A connected account that can post as it is.
  bool get usable => connected && !reconnectRequired;

  factory SocialConnectionResult.fromJson(Map<String, Object?> json) =>
      SocialConnectionResult(
        platform: json['platform'] as String,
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
        reconnectRequired: json['reconnectRequired'] == true,
      );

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
      if (platform is! String ||
          !_socialPlatformCodes.contains(platform) ||
          !platforms.add(platform)) {
        continue;
      }
      try {
        connections.add(SocialConnectionResult.fromJson(item));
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

int? _readRetryAfterSeconds(Object? raw) {
  if (raw is! num || !raw.isFinite || raw <= 0) return null;
  // The screen clamps the wait; this only keeps the number sane.
  return raw > 3600 ? 3600 : raw.ceil();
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

class PostDeeApiClient {
  PostDeeApiClient({
    HttpClient? httpClient,
    String baseUrl = AppConfig.apiBaseUrl,
    AuthTokenProvider? authTokenProvider,
    PostDeeApiAuthHeaders? authHeaders,
    AuthSessionBinding? sessionBinding,
    Future<void> Function(Duration)? multipartCompletionPollDelay,
    ApiServerErrorReporter? reportServerError,
    this.requestTimeout = const Duration(seconds: 20),
    this.aiRequestTimeout = const Duration(seconds: 120),
    this.uploadRequestTimeout = const Duration(seconds: 180),
    this.coldStartReadRetryDelay = defaultColdStartReadRetryDelay,
    bool releaseMode = AppConfig.isReleaseBuild,
    bool enableFirebaseAuth = AppConfig.enableFirebaseAuth,
  })  : assert(requestTimeout > Duration.zero),
        assert(aiRequestTimeout > Duration.zero),
        assert(uploadRequestTimeout > Duration.zero),
        _customHttpClient = httpClient,
        _baseUri = Uri.parse(baseUrl),
        _refusesCleartextApi = releaseMode &&
            enableFirebaseAuth &&
            Uri.parse(baseUrl).scheme != 'https',
        _reportServerError = reportServerError ?? reportPostDeeApiServerError,
        _sessionBinding = sessionBinding,
        _authHeaders = authHeaders ??
            PostDeeApiAuthHeaders(
              authTokenProvider: authTokenProvider,
              sessionBinding: sessionBinding,
            ),
        _multipartCompletionPollDelay = multipartCompletionPollDelay ??
            ((duration) => Future<void>.delayed(duration));

  final HttpClient? _customHttpClient;
  final Duration requestTimeout;
  final Duration aiRequestTimeout;
  final Duration uploadRequestTimeout;

  /// The pause before a read-only `GET` tries once more after it timed out
  /// or could not connect, as happens while a just-deployed or sleeping
  /// server wakes up; null never tries again. Only plain reads of the PostDee
  /// API do this: never a request that changes something, an upload, an AI
  /// operation, a billing or store call, or one with its own deadline or
  /// cancel signal. An answer from the server (any status) is never retried
  /// by this rule. The wait is at most two [requestTimeout]s plus this pause
  /// (about 42 s by default) instead of one, and a changed sign-in between
  /// the tries stops it with [AuthSessionChangedException].
  final Duration? coldStartReadRetryDelay;

  // Instances without an injected client share one HttpClient (and so one
  // pool of warm connections) per requestTimeout, which stays its connect
  // timeout. Connections carry no identity: every request sets its own
  // Authorization and App Check headers. Nothing may ever close a shared
  // client; each request is aborted on its own by its _ApiRequestScope.
  static final Map<Duration, ({HttpOverrides? overrides, HttpClient client})>
      _sharedHttpClients = {};

  HttpClient get _httpClient =>
      _customHttpClient ?? _sharedHttpClient(requestTimeout);

  static HttpClient _sharedHttpClient(Duration connectionTimeout) {
    // A client made under other HttpOverrides (a test's fake network) is
    // never reused; the app itself always runs without overrides.
    final overrides = HttpOverrides.current;
    final shared = _sharedHttpClients[connectionTimeout];
    if (shared != null && identical(shared.overrides, overrides)) {
      return shared.client;
    }
    final client = _createHttpClientSafe(connectionTimeout);
    _sharedHttpClients[connectionTimeout] =
        (overrides: overrides, client: client);
    return client;
  }

  /// Forgets the shared clients so the next request creates a new one. It
  /// never closes them: requests that another test started keep running and
  /// their idle connections close on Dart's own idle timeout.
  @visibleForTesting
  static void resetSharedHttpClientsForTesting() => _sharedHttpClients.clear();

  static HttpClient _createHttpClientSafe(Duration connectionTimeout) {
    try {
      // dart:io cannot open connections in a browser; send through fetch.
      final client = kIsWeb ? createBrowserHttpClient() : HttpClient();
      return client..connectionTimeout = connectionTimeout;
    } catch (_) {
      throw const ApiException(
          'Network requests are not supported on this platform without a custom client.');
    }
  }

  final Uri _baseUri;
  final bool _refusesCleartextApi;
  final ApiServerErrorReporter _reportServerError;
  final PostDeeApiAuthHeaders _authHeaders;
  final AuthSessionBinding? _sessionBinding;
  final Future<void> Function(Duration) _multipartCompletionPollDelay;

  // Release Firebase builds send ID tokens on every call, so a cleartext base
  // URL (such as the localhost default) must fail before any request is made.
  void _ensureSecureApiTransport() {
    if (_refusesCleartextApi) {
      throw const ApiException(
        'API base URL must use HTTPS in release builds.',
        code: 'INSECURE_API_BASE_URL',
      );
    }
  }

  Future<LinkInBioProfileResult?> loadLinkInBioProfile() async {
    final response = await _getJson('/link-in-bio');
    if (response['status'] != 'ok' || !response.containsKey('profile')) {
      throw const ApiException('Link in Bio response is missing profile data');
    }
    if (response['profile'] == null) return null;
    return _readLinkInBioProfile(response);
  }

  Future<LinkInBioProfileResult> publishLinkInBioProfile({
    required String storeName,
    required String slug,
    required List<LinkInBioLinkResult> links,
    LinkInBioAppearance? appearance,
  }) async {
    Map<String, Object?>? appearanceJson;
    try {
      appearanceJson = appearance?.toJson();
    } on FormatException {
      throw const ApiException('Link in Bio contains invalid appearance');
    }
    if (appearance?.featuredLinkId != null &&
        !links.any((link) => link.id == appearance!.featuredLinkId)) {
      throw const ApiException(
          'Link in Bio references an unknown featured link');
    }
    final response = await _postJson('/link-in-bio/publish', {
      'storeName': storeName,
      'slug': slug,
      'links': links.map((link) => link.toJson()).toList(growable: false),
      if (appearanceJson != null) 'appearance': appearanceJson,
    });
    final profile = _readLinkInBioProfile(response);
    if (!profile.isPublished) {
      throw const ApiException(
          'Link in Bio response did not confirm publication');
    }
    return profile;
  }

  Future<LinkInBioProfileResult> unpublishLinkInBioProfile() async {
    final profile =
        _readLinkInBioProfile(await _deleteJson('/link-in-bio/publish'));
    if (profile.isPublished) {
      throw const ApiException(
          'Link in Bio response did not confirm unpublishing');
    }
    return profile;
  }

  LinkInBioProfileResult _readLinkInBioProfile(Map<String, Object?> response) {
    final profile = response['profile'];
    if (response['status'] != 'ok' || profile is! Map<String, Object?>) {
      throw const ApiException('Link in Bio response is missing profile data');
    }
    return LinkInBioProfileResult.fromJson(profile, apiBaseUri: _baseUri);
  }

  Future<void> protectLinkInBioDraftImages({required String draftId, required Set<String> keys, required String mode}) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]{8,80}$').hasMatch(draftId) || keys.length > 3 ||
        keys.any((key) => !isSafeLinkInBioImageKey(key)) || !const {'add', 'replace'}.contains(mode)) {
      throw const ApiException('Invalid profile draft image references');
    }
    final response = await _requestJson('PUT', '/link-in-bio/draft-images', body: {
      'draftId': draftId, 'keys': keys.toList()..sort(), 'mode': mode,
    });
    if (response['status'] != 'ok') {
      throw const ApiException('Profile draft image protection was not confirmed');
    }
  }

  Future<String> uploadLinkInBioImage(
      {required String slot, required Uint8List bytes, String? draftId}) async {
    if (!const {'logo', 'cover', 'background'}.contains(slot) ||
        !_isProfilePng(bytes) || (draftId != null && !RegExp(r'^[a-zA-Z0-9_-]{8,80}$').hasMatch(draftId))) {
      throw const ApiException(
          'Profile images must be PNG files up to 512 KiB and 1280 pixels');
    }
    final response = await _postJson('/link-in-bio/images',
        {'slot': slot, 'imageBase64': base64Encode(bytes), if (draftId != null) 'draftId': draftId});
    final image = response['image'];
    final key = image is Map<String, Object?> ? image['key'] : null;
    if (response['status'] != 'ok' ||
        key is! String ||
        !isSafeLinkInBioImageKey(key)) {
      throw const ApiException(
          'Profile image upload did not return a valid storage key');
    }
    return key;
  }

  Future<Uint8List> loadLinkInBioImage(String key) {
    if (!isSafeLinkInBioImageKey(key)) {
      return Future<Uint8List>.error(
          const ApiException('Invalid profile image storage key'));
    }
    return _withRequestDeadline(requestTimeout, (scope) async {
      _ensureSecureApiTransport();
      final headers = await _authHeaders.load();
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      final uri = _baseUri
          .resolve('/link-in-bio/image')
          .replace(queryParameters: {'key': key});
      final request = await scope.open(_httpClient.openUrl('GET', uri));
      _sessionBinding?.ensureCurrent();
      for (final header in headers.entries) {
        request.headers.set(header.key, header.value);
      }
      request.headers.set(HttpHeaders.acceptHeader, 'image/png');
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      final response = await request.close();
      final bytes = await scope.readBytes(response, maxBytes: 512 * 1024);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        Object? error;
        try {
          error = jsonDecode(utf8.decode(bytes));
        } on FormatException {
          error = null;
        }
        final json =
            error is Map<String, Object?> ? error : <String, Object?>{};
        throw ApiException(
            json['message'] is String
                ? json['message'] as String
                : 'Profile image request failed',
            statusCode: response.statusCode,
            code: json['code'] is String ? json['code'] as String : null);
      }
      if (response.headers.contentType?.mimeType != 'image/png' ||
          !_isProfilePng(bytes)) {
        throw const ApiException('Profile image response is not a valid PNG');
      }
      return bytes;
    });
  }

  static bool _isProfilePng(Uint8List bytes) {
    const signature = [137, 80, 78, 71, 13, 10, 26, 10];
    if (bytes.length < 33 || bytes.length > 512 * 1024) return false;
    for (var index = 0; index < signature.length; index++) {
      if (bytes[index] != signature[index]) return false;
    }
    final data = ByteData.sublistView(bytes);
    if (data.getUint32(8) != 13 ||
        String.fromCharCodes(bytes.sublist(12, 16)) != 'IHDR') {
      return false;
    }
    final width = data.getUint32(16);
    final height = data.getUint32(20);
    return width > 0 && width <= 1280 && height > 0 && height <= 1280;
  }

  Future<T> _withRequestDeadline<T>(
    Duration timeout,
    Future<T> Function(_ApiRequestScope) operation, {
    Future<void>? cancelSignal,
  }) async {
    final scope = _ApiRequestScope();
    try {
      _sessionBinding?.ensureCurrent();
      var pending = operation(scope).timeout(timeout, onTimeout: () {
        const error = ApiException(
          'ระบบตอบกลับช้าเกินไป กรุณาลองใหม่อีกครั้ง',
          statusCode: HttpStatus.requestTimeout,
          code: apiRequestTimeoutCode,
        );
        scope.cancel(error);
        throw error;
      });
      if (cancelSignal != null) {
        // Cancel closes the connection like the deadline does; a request that
        // has not opened yet is never sent. A signal after the answer is a no-op.
        pending = Future.any([
          pending,
          cancelSignal.then<T>((_) {
            const error = ApiRequestCancelledException();
            scope.cancel(error);
            throw error;
          }),
        ]);
      }
      final result = await pending;
      _sessionBinding?.ensureCurrent();
      return result;
    } catch (error) {
      scope.cancel(error);
      rethrow;
    }
  }

  Future<ApiHealthResult> checkHealth() async {
    final response = await _getJson('/health');

    return ApiHealthResult.fromJson(response);
  }

  Future<List<ServiceIncidentResult>> loadServiceStatus() async {
    final response = await _getJson('/support/status');
    final incidents = response['incidents'];

    if (incidents is! List<Object?>) {
      throw const ApiException('Service status response is missing incidents');
    }

    return incidents
        .map(ServiceIncidentResult.tryParse)
        .whereType<ServiceIncidentResult>()
        .toList(growable: false);
  }

  Future<SupportChatResult> loadSupportChat({String? after}) async {
    final query =
        after == null ? '' : '?after=${Uri.encodeQueryComponent(after)}';
    final response = await _getJson('/support/chat$query');
    final messages = response['messages'];
    if (messages is! List<Object?>) {
      throw const ApiException('Support chat response is missing messages');
    }
    final thread = response['thread'];
    final cursor = response['cursor'];
    final bot = response['bot'];
    return SupportChatResult(
      threadStatus: thread is Map<String, Object?> && thread['status'] is String
          ? thread['status'] as String
          : null,
      botAvailable: bot is Map<String, Object?> && bot['available'] == true,
      botEnabled: !(thread is Map<String, Object?> && thread['botEnabled'] == false),
      teamRequested: thread is Map<String, Object?> && thread['teamRequested'] == true,
      messages: messages
          .map(SupportMessageResult.tryParse)
          .whereType<SupportMessageResult>()
          .toList(growable: false),
      cursor: cursor is String ? cursor : after,
    );
  }

  /// Asks the team to look at the chat; they answer in the same chat and Dot
  /// keeps helping meanwhile.
  Future<void> requestSupportTeam() async {
    final response = await _postJson('/support/chat/handoff', const {});
    if (response['status'] != 'ok') {
      throw const ApiException('Support chat handoff was not confirmed');
    }
  }

  /// Sends one support message. Reuse the same [id] to retry after a failure;
  /// the server returns the stored message instead of a duplicate.
  Future<SupportMessageResult> sendSupportMessage({
    required String id,
    required String body,
  }) async {
    final response =
        await _postJson('/support/chat/messages', {'id': id, 'body': body});
    final message = SupportMessageResult.tryParse(response['message']);
    if (message == null) {
      throw const ApiException('Support chat response is missing the message');
    }
    return message;
  }

  Future<void> prepareSubscriptionPurchase() async {
    final response = await _postJson('/billing/purchase-readiness', {
      'purchaseConfirmationProtocol': 2,
    });
    if (response['status'] != 'ok' || response['purchaseReady'] != true ||
        response['preparationProtocol'] is! int || response['preparationProtocol'] != 1) {
      throw const ApiException('Purchase preparation is not supported by this API.', code: 'PURCHASE_READINESS_UNSUPPORTED');
    }
  }

  Future<void> prepareBusinessSubscriptionPurchase() async {
    final response = await _postJson('/billing/purchase-readiness', {
      'purchaseConfirmationProtocol': 2,
      'plan': 'BUSINESS',
    });
    if (response['status'] != 'ok' || response['purchaseReady'] != true ||
        response['preparationProtocol'] is! int ||
        response['preparationProtocol'] != 1 || response['plan'] != 'BUSINESS') {
      throw const ApiException('Business purchase preparation is not supported by this API.',
          code: 'PURCHASE_READINESS_UNSUPPORTED');
    }
  }

  Future<void> checkPublishingReadiness() async {
    final response = await _getJson('/publishing/readiness');

    if (response['acceptingPosts'] != true) {
      throw const ApiException(
        'Social publishing is temporarily unavailable. Please try again later.',
        statusCode: HttpStatus.serviceUnavailable,
        code: socialPublishingUnavailableCode,
      );
    }

    final platformSettingsVersion = response['platformSettingsVersion'];
    if (platformSettingsVersion is! int || platformSettingsVersion < 1) {
      throw const ApiException(
        'ระบบโพสต์ยังไม่รองรับการตั้งค่าช่องทางรุ่นนี้ กรุณาอัปเดต PostDee API ก่อนลองใหม่',
        code: platformSettingsUnsupportedCode,
      );
    }
  }

  Future<UploadResult> createUpload(CreateUploadRequest request) async {
    final response = await _postJson('/uploads', request.toJson());
    final upload = response['upload'];

    if (upload is! Map<String, Object?>) {
      throw const ApiException('Upload response is missing upload data');
    }

    return UploadResult.fromJson(upload);
  }

  /// Adds the post's small still to new posts; see [PostThumbnailKeyResolver].
  static PostThumbnailKeyResolver? postThumbnailKeyResolver;

  /// The longest a new post waits for its still before it is sent without.
  static const postThumbnailWait = Duration(seconds: 5);

  Future<CreatePostRequest> _withPostThumbnail(
      CreatePostRequest request) async {
    final resolver = postThumbnailKeyResolver;
    if (request.thumbnailS3Key != null || resolver == null) return request;
    try {
      // Widened first: a resolver's Future<String> would refuse a null
      // timeout answer at run time.
      final pending = resolver(request).then<String?>((key) => key);
      final key = (await pending.timeout(postThumbnailWait,
              onTimeout: () => null))
          ?.trim();
      return key == null || key.isEmpty ? request : request.withThumbnail(key);
    } catch (_) {
      return request;
    }
  }

  Future<QueuedPostResult> createPost(CreatePostRequest request) async {
    final sent = await _withPostThumbnail(request);
    Map<String, Object?> response;
    try {
      response = await _postJson('/posts', sent.toJson());
    } on ApiException catch (error) {
      // The server checks the thumbnail before it accepts anything, so the
      // same post is sent again without it: a still never stops a post.
      if (sent.thumbnailS3Key == null || error.code != postThumbnailInvalidCode) {
        rethrow;
      }
      response = await _postJson('/posts', sent.withThumbnail(null).toJson());
    }
    final post = response['post'];

    if (post is! Map<String, Object?>) {
      throw const ApiException('Post response is missing post data');
    }

    return QueuedPostResult.fromJson(
      post,
      idempotentReplay: response['idempotentReplay'] == true,
    );
  }

  /// Asks whether [posts], all created now, would stay within each
  /// platform's daily limit per connected account. Read-only: nothing is
  /// queued or charged. Lists longer than [maxPlatformDailyLimitCheckPosts]
  /// are checked in chunks, and every chunk must pass.
  ///
  /// Returns true when every post was checked and fits, and false when this
  /// server cannot check (an older API without the route, or a request it
  /// does not read): the check is advisory, and each post is still checked
  /// when it is created. Throws the server's [ApiException], for example
  /// `409 PLATFORM_DAILY_LIMIT_REACHED`, and network errors as they come.
  Future<bool> checkPlatformDailyLimits(
      List<PlatformDailyLimitCheckPost> posts) async {
    if (posts.isEmpty) return true;
    for (var start = 0;
        start < posts.length;
        start += maxPlatformDailyLimitCheckPosts) {
      final chunk = posts.sublist(
          start,
          (start + maxPlatformDailyLimitCheckPosts).clamp(0, posts.length));
      final Map<String, Object?> response;
      try {
        response = await _postJson('/posts/daily-limit-check', {
          'posts': [for (final post in chunk) post.toJson()],
        });
      } on ApiException catch (error) {
        if (error.statusCode == HttpStatus.notFound ||
            error.statusCode == HttpStatus.methodNotAllowed ||
            error.code == 'INVALID_DAILY_LIMIT_CHECK') {
          return false;
        }
        rethrow;
      }
      if (response['status'] != 'ok') return false;
    }
    return true;
  }

  /// Looks up an already accepted immutable submission. This endpoint never
  /// creates or requeues a post, even when its previous response was lost.
  Future<QueuedPostResult?> recoverPostSubmission(CreatePostRequest request) async {
    const safeMessage =
        'ตรวจสอบผลการส่งเดิมไม่สำเร็จ เก็บร่างเดิมไว้แล้ว กรุณาลองใหม่ภายหลัง';
    try {
      final response = await _postJson('/posts/submissions/recover', request.toJson());
      final post = response['post'];
      if (response['status'] != 'ok' || response['recovered'] != true ||
          response['idempotentReplay'] != true || post is! Map<String, Object?>) {
        throw const ApiException(safeMessage,
            code: 'POST_SUBMISSION_RECOVERY_UNAVAILABLE');
      }
      final result = QueuedPostResult.fromJson(post, idempotentReplay: true);
      if (result.id.trim().isEmpty || result.videoS3Key != request.videoS3Key ||
          result.platforms.isEmpty ||
          result.platforms.length != request.platforms.length ||
          result.platforms.toSet().length != result.platforms.length ||
          !result.platforms.toSet().containsAll(request.platforms)) {
        throw const ApiException(safeMessage,
            code: 'POST_SUBMISSION_RECOVERY_UNAVAILABLE');
      }
      return result;
    } on AuthSessionChangedException {
      rethrow;
    } on ApiException catch (error) {
      _sessionBinding?.ensureCurrent();
      if (error.statusCode == HttpStatus.notFound &&
          error.code == 'POST_SUBMISSION_NOT_FOUND') {
        return null;
      }
      if (error.code == 'IDEMPOTENCY_KEY_REUSED') {
        throw ApiException('ข้อมูลโพสต์เปลี่ยนจากการส่งครั้งเดิม '
            'กรุณาตรวจสอบผลเดิมก่อนเริ่มการส่งใหม่',
            statusCode: error.statusCode, code: 'IDEMPOTENCY_KEY_REUSED');
      }
      throw ApiException(safeMessage, statusCode: error.statusCode,
          code: error.code == apiRequestTimeoutCode ? apiRequestTimeoutCode :
              'POST_SUBMISSION_RECOVERY_UNAVAILABLE');
    } catch (_) {
      _sessionBinding?.ensureCurrent();
      throw const ApiException(safeMessage,
          code: 'POST_SUBMISSION_RECOVERY_UNAVAILABLE');
    }
  }

  Future<void> publishPostNow(String postId) async {
    final response = await _postJson(
      '/posts/${Uri.encodeComponent(postId)}/publish-now',
      const <String, Object?>{},
    );

    if (response['status'] != 'ok') {
      throw const ApiException('Publish-now response is missing ok status');
    }
  }

  Future<ScheduledPostResult> reschedulePost(
      String postId, DateTime scheduledAt) async {
    final response = await _patchJson('/posts/$postId', {
      'scheduledAt': scheduledAt.toUtc().toIso8601String(),
    });
    final post = response['post'];

    if (post is! Map<String, Object?>) {
      throw const ApiException('Reschedule response is missing post data');
    }

    return ScheduledPostResult.fromJson(post);
  }

  Future<void> cancelPost(String postId) async {
    await _deleteJson('/posts/$postId');
  }

  Future<PostSummaryResult> updatePostCaption(
    String postId, {
    required String caption,
    Map<String, String?>? platformCaptions,
    String? youtubeTitle,
    DateTime? expectedUpdatedAt,
  }) async {
    try {
      final response = await _patchJson(
          '/posts/${Uri.encodeComponent(postId)}/caption', {
        'caption': caption,
        if (platformCaptions != null) 'platformCaptions': platformCaptions,
        if (youtubeTitle != null) 'youtubeTitle': youtubeTitle,
        if (expectedUpdatedAt != null)
          'expectedUpdatedAt': expectedUpdatedAt.toUtc().toIso8601String(),
      });
      final post = response['post'];
      if (response['status'] != 'ok' ||
          post is! Map<String, Object?> ||
          post['id'] != postId) {
        throw const ApiException('บันทึกแคปชั่นไม่สำเร็จ กรุณาลองใหม่',
            code: 'POST_CAPTION_RESPONSE_INVALID');
      }
      return PostSummaryResult.fromJson(post);
    } on ApiException catch (error) {
      _sessionBinding?.ensureCurrent();
      if (error.statusCode == HttpStatus.notFound &&
          error.code != 'POST_NOT_FOUND') {
        throw const ApiException('ตอนนี้ยังแก้แคปชั่นไม่ได้ กรุณาลองใหม่ภายหลัง',
            statusCode: 404, code: 'POST_CAPTION_EDIT_UNAVAILABLE');
      }
      rethrow;
    }
  }

  /// Checks deletion prerequisites and reports whether Firebase identity
  /// deletion already completed during an earlier request.
  Future<bool> checkAccountDeletionReady() async {
    final response = await _getJson('/account/deletion-readiness');

    return response['identityAlreadyDeleted'] == true;
  }

  /// Permanently deletes the signed-in user's account and all of their data.
  /// Backed by `DELETE /account`. Used by the profile account-deletion flow.
  /// It waits up to [accountDeletionRequestTimeout] for the server's cleanup;
  /// past that it throws an [ApiException] with [apiRequestTimeoutCode]
  /// (status 408) while the server may still be finishing.
  Future<void> deleteAccount() async {
    await _requestJson('DELETE', '/account',
        ownTimeout: accountDeletionRequestTimeout);
  }

  /// Reads whether the signed-in member has confirmed the age requirement.
  /// Backed by `GET /account/age-confirmation`; an older server answers 404.
  Future<AgeConfirmationStatusResult> loadAgeConfirmation() async {
    final response = await _getJson('/account/age-confirmation');

    return AgeConfirmationStatusResult.fromJson(response);
  }

  /// Records the member's age self-declaration. Backed by
  /// `POST /account/age-confirmation`; the first confirmation wins.
  Future<AgeConfirmationStatusResult> confirmAge() async {
    final response =
        await _postJson('/account/age-confirmation', {'confirmed': true});

    return AgeConfirmationStatusResult.fromJson(response);
  }

  /// Registers this device's FCM token so the backend can target it with push
  /// notifications. Backed by `POST /devices`.
  Future<void> registerDeviceToken(String token,
      {String? platform, required String language}) async {
    await _postJson('/devices', {
      'token': token,
      if (platform != null) 'platform': platform,
      'language': language,
    });
  }

  /// Removes only this caller's binding; an old account cannot remove a token
  /// that has already been rebound to another account on a shared device.
  Future<void> unregisterDeviceToken(String token) async {
    await _requestJson('DELETE', '/devices', body: {'token': token});
  }

  Future<List<SocialConnectionResult>> listSocialConnections() async {
    final response = await _getJson('/social-connections');
    return _readRefreshedSocialConnections(response);
  }

  /// [connectionId] picks one of the member's TikTok accounts; null reads the
  /// primary account, exactly like older API versions.
  Future<TikTokPublishingOptionsResult> loadTikTokPublishingOptions(
      {String? connectionId}) async {
    final query = connectionId == null
        ? ''
        : '?connectionId=${Uri.encodeQueryComponent(connectionId)}';
    try {
      return TikTokPublishingOptionsResult.fromJson(
        await _getJson('/social-connections/TIKTOK/publishing-options$query'),
      );
    } on AuthSessionChangedException {
      rethrow;
    } on ApiException catch (error) {
      throw ApiException(
        _tikTokPublishingOptionsMessage,
        statusCode: error.statusCode,
        code: error.code ?? 'TIKTOK_PUBLISHING_OPTIONS_UNAVAILABLE',
      );
    } catch (_) {
      throw const ApiException(
        _tikTokPublishingOptionsMessage,
        code: 'TIKTOK_PUBLISHING_OPTIONS_UNAVAILABLE',
      );
    }
  }

  Future<List<SocialPublishingConnectionReadiness>>
      loadSocialPublishingReadiness() async {
    try {
      final response = await _getJson('/social-connections/publishing-readiness');
      final connections = response['connections'];
      if (response['status'] != 'ok' || connections is! List ||
          connections.length > 4) {
        throw const ApiException(_socialPublishingReadinessMessage,
            code: 'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
      }
      final results = <SocialPublishingConnectionReadiness>[];
      final platforms = <String>{};
      for (final connection in connections) {
        if (connection is! Map<String, Object?>) {
          throw const ApiException(_socialPublishingReadinessMessage,
              code: 'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
        }
        final parsed = SocialPublishingConnectionReadiness.fromJson(connection);
        if (!platforms.add(parsed.platform)) {
          throw const ApiException(_socialPublishingReadinessMessage,
              code: 'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
        }
        results.add(parsed);
      }
      return SocialPublishingReadinessList(results,
          accountSets:
              SocialPublishingReadinessList._readSets(response['accountSets']));
    } on AuthSessionChangedException {
      rethrow;
    } on ApiException catch (error) {
      _sessionBinding?.ensureCurrent();
      throw ApiException(_socialPublishingReadinessMessage,
          statusCode: error.statusCode,
          code: error.code == apiRequestTimeoutCode ? apiRequestTimeoutCode :
              'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
    } catch (_) {
      _sessionBinding?.ensureCurrent();
      throw const ApiException(_socialPublishingReadinessMessage,
          code: 'SOCIAL_PUBLISHING_READINESS_UNAVAILABLE');
    }
  }

  /// [setNumber] names the account set the new account joins; null keeps the
  /// original request, so the server uses set 1.
  Future<SocialConnectLinkResult> createSocialConnectionLink(
    String platform, {
    String? returnTarget,
    int? setNumber,
  }) async {
    final response = await _postJson('/social-connections/$platform/connect', {
      if (returnTarget != null) 'returnTarget': returnTarget,
      if (setNumber != null) 'setNumber': setNumber,
    });

    return SocialConnectLinkResult.fromJson(response);
  }

  /// Without [connectionId] the primary set's account is disconnected, as
  /// before; with it, only that account (in any set).
  Future<void> disconnectSocialConnection(String platform,
      {String? connectionId}) async {
    final query = connectionId == null
        ? ''
        : '?connectionId=${Uri.encodeQueryComponent(connectionId)}';
    await _deleteJson('/social-connections/$platform$query');
  }

  /// Makes [setNumbers] the active account sets, in that order. The other
  /// sets rank after them and are locked when over the plan.
  Future<List<SocialConnectionResult>> setActiveSocialAccountSets(
      List<int> setNumbers) async {
    final response = await _putJson('/social-connections/account-sets/active',
        {'setNumbers': setNumbers});
    return _readRefreshedSocialConnections(response);
  }

  /// Renames account set [setNumber]; a null or blank [name] restores the
  /// default label.
  Future<List<SocialConnectionResult>> renameSocialAccountSet(
      int setNumber, String? name) async {
    final trimmed = name?.trim() ?? '';
    final response = await _patchJson(
        '/social-connections/account-sets/$setNumber',
        {'name': trimmed.isEmpty ? null : trimmed});
    return _readRefreshedSocialConnections(response);
  }

  /// Moves a social account that another PostDee member holds to this
  /// account, after refresh answered `transferAvailable` for this nonce and the
  /// user confirmed.
  Future<SocialConnectionsRefreshResult> transferSocialConnection({
    required String nonce,
  }) async {
    final response = await _postJson('/social-connections/transfer', {
      'nonce': nonce,
    });
    return SocialConnectionsRefreshResult(
      connections: _readRefreshedSocialConnections(response),
      connectAttemptConsumed: response['connectAttemptConsumed'] == true,
    );
  }

  Future<List<SocialConnectionResult>> refreshSocialConnections() async {
    final response = await _postJson('/social-connections/refresh', {});
    return _readRefreshedSocialConnections(response);
  }

  Future<SocialConnectionsRefreshResult> refreshSocialConnectionsWithAttempt({
    required String nonce,
  }) async {
    final response = await _postJson('/social-connections/refresh', {
      'nonce': nonce,
    });
    return SocialConnectionsRefreshResult(
      connections: _readRefreshedSocialConnections(response),
      connectAttemptConsumed: response['connectAttemptConsumed'] == true,
    );
  }

  /// Finishes a Facebook connect attempt that answered
  /// `SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED` with the Page the member picked.
  /// Answers like a successful attempt refresh; a Page the attempt did not
  /// offer fails with `SOCIAL_FACEBOOK_PAGE_INVALID`.
  Future<SocialConnectionsRefreshResult> chooseSocialFacebookPage({
    required String nonce,
    required String pageId,
  }) async {
    final response = await _postJson('/social-connections/FACEBOOK/page', {
      'nonce': nonce,
      'pageId': pageId,
    });
    return SocialConnectionsRefreshResult(
      connections: _readRefreshedSocialConnections(response),
      connectAttemptConsumed: response['connectAttemptConsumed'] == true,
    );
  }

  List<SocialConnectionResult> _readRefreshedSocialConnections(
    Map<String, Object?> response,
  ) {
    final connections = response['connections'];

    if (connections is! List<dynamic>) {
      throw const ApiException(
          'Social connections response is missing connections');
    }

    final accountSets = SocialConnectionList._readSets(response['accountSets']);
    return SocialConnectionList(
      connections.map((connection) =>
          SocialConnectionResult.fromJson(connection as Map<String, Object?>)),
      multiAccountEnabled: response['multiAccountEnabled'] == true,
      accountSetLimit:
          readSocialAccountSetCount(response['accountSetLimit']) ?? 1,
      accountSetMax: readSocialAccountSetCount(response['accountSetMax']),
      accountSets: accountSets,
      cleanupWarnings:
          SocialAccountSetCleanupWarning._readAll(response['cleanupWarnings']),
      accountSetIncluded:
          readSocialAccountSetCount(response['accountSetIncluded']),
      accountSetBought: readExtraAccountSetCount(response['accountSetBought']),
      extraSetsPurchasable: response['extraSetsPurchasable'] == true,
    );
  }

  Future<AiEditQuota> fetchAiEditQuota() async {
    final response = await _getJson('/ai-edits/quota');
    final quota = response['quota'];

    if (quota is! Map<String, Object?>) {
      throw const ApiException('Quota response is missing quota data');
    }

    return AiEditQuota.fromJson(quota);
  }

  Future<ClipTranscriptResult> transcribeClip(String videoS3Key) async {
    final response = await _postJson('/ai-edits/transcribe', {
      'videoS3Key': videoS3Key,
    });
    final transcript = response['transcript'];

    if (transcript is! Map<String, Object?>) {
      throw const ApiException(
          'Transcription response is missing transcript data');
    }

    return ClipTranscriptResult.fromJson(transcript);
  }

  Future<AiEditPrepareResult> prepareAiEdit(
    AiEditPrepareRequest request,
  ) async {
    final response = await _postJson('/ai-edits/prepare', request.toJson());
    final recipe = response['recipe'];
    final quota = response['quota'];

    if (recipe is! Map<String, Object?>) {
      throw const ApiException(
          'AI edit prepare response is missing recipe data');
    }

    if (quota is! Map<String, Object?>) {
      throw const ApiException(
          'AI edit prepare response is missing quota data');
    }

    return AiEditPrepareResult(
      recipe: AiEditRecipeResult.fromJson(recipe),
      quota: AiEditQuota.fromJson(quota),
    );
  }

  Future<void> cleanupAiEditAudio(String audioS3Key) async {
    await _postJson('/ai-edits/audio/cleanup', {
      'audioS3Key': audioS3Key,
    });
  }

  Future<void> cleanupAiEditVisualProxy(String visualProxyS3Key) async {
    await _postJson('/ai-edits/visual-proxy/cleanup', {
      'visualProxyS3Key': visualProxyS3Key,
    });
  }

  Future<AiEditPlanResult> requestAiEditPlan(AiEditPlanRequest request) async {
    final response = await _postJson('/ai-edits/plan', request.toJson());
    final plan = response['plan'];

    if (plan is! Map<String, Object?>) {
      throw const ApiException('AI edit plan response is missing plan data');
    }

    return AiEditPlanResult.fromJson(plan);
  }

  Future<List<ScheduledPostResult>> listScheduledPosts() async {
    final response = await _getJson('/posts?scheduled=true');
    final posts = response['posts'];

    if (posts is! List<dynamic>) {
      throw const ApiException(
          'Scheduled posts response is missing posts data');
    }

    return posts
        .map((post) =>
            ScheduledPostResult.fromJson(post as Map<String, Object?>))
        .toList();
  }

  /// Home's next-post card: only the owner's waiting future posts, earliest
  /// first. An older server ignores `upcoming` and returns the full scheduled
  /// list, so callers must still filter by status and time. No `limit` on
  /// purpose: an older server would apply it to the newest-created posts.
  Future<List<ScheduledPostResult>> listUpcomingScheduledPosts() async {
    final response = await _getJson('/posts?scheduled=true&upcoming=true');
    final posts = response['posts'];

    if (posts is! List<dynamic>) {
      throw const ApiException(
          'Scheduled posts response is missing posts data');
    }

    return posts
        .map((post) =>
            ScheduledPostResult.fromJson(post as Map<String, Object?>))
        .toList();
  }

  /// Reads one authenticated owner's post without downloading their history.
  /// A generic route 404 (for example before the API is deployed) is not absence.
  Future<PostSummaryResult?> getPostById(String postId,
      {bool includeMedia = false}) async {
    if (postId.trim().isEmpty) throw const ApiException('Post id is required');
    Map<String, Object?> response;
    try {
      response = await _getJson('/posts/${Uri.encodeComponent(postId)}'
          '${includeMedia ? '?includeMedia=true' : ''}');
    } on ApiException catch (error) {
      if (error.statusCode == 404 && error.code == 'POST_NOT_FOUND') return null;
      rethrow;
    }
    final post = response['post'];
    if (response['status'] != 'ok' ||
        post is! Map<String, Object?> ||
        post['id'] != postId) {
      throw const ApiException('Post response does not match the requested post');
    }
    return PostSummaryResult.fromJson(post);
  }

  /// Lists all of the authenticated owner's activity without preview limits.
  static const calendarPostPageSize = 100;
  static const calendarPostMaxPages = 20;

  /// Reads one Calendar page from `GET /posts?pageSize=...`. An older API that
  /// ignores paging returns the full history without `nextCursor`.
  Future<CalendarPostPage> listCalendarPostsPage({
    String? cursor,
    DateTime? activeSince,
  }) async {
    final query = Uri(queryParameters: {
      'pageSize': '$calendarPostPageSize',
      if (activeSince != null)
        'activeSince': activeSince.toUtc().toIso8601String(),
      if (cursor != null) 'cursor': cursor,
    }).query;
    final response = await _getJson('/posts?$query');
    final posts = response['posts'];
    final nextCursor = response['nextCursor'];

    if (posts is! List<dynamic>) {
      throw const ApiException('Calendar posts response is missing posts data');
    }
    if (nextCursor != null && (nextCursor is! String || nextCursor.isEmpty)) {
      throw const ApiException('Calendar posts response has an invalid cursor');
    }

    return CalendarPostPage(
      posts: posts
          .map((post) =>
              CalendarPostResult.fromJson(post as Map<String, Object?>))
          .toList(),
      nextCursor: nextCursor as String?,
    );
  }

  /// Loads Calendar activity one bounded page at a time, newest created first,
  /// until the last page or [maxPages]. With [activeSince] the API returns only
  /// posts created, scheduled or published at or after it, which covers posts
  /// rescheduled far beyond their creation date.
  Future<List<CalendarPostResult>> listCalendarPosts({
    DateTime? activeSince,
    int maxPages = calendarPostMaxPages,
  }) async {
    final posts = <CalendarPostResult>[];
    final seenIds = <String>{};
    String? cursor;
    for (var page = 0; page < maxPages; page += 1) {
      final result =
          await listCalendarPostsPage(cursor: cursor, activeSince: activeSince);
      for (final post in result.posts) {
        if (seenIds.add(post.id)) posts.add(post);
      }
      cursor = result.nextCursor;
      if (cursor == null) break;
    }
    return posts;
  }

  /// Lists the user's posts (any state), newest first, with up to 50 previews.
  /// Used by the Home dashboard's latest-post list.
  Future<List<PostSummaryResult>> listRecentPosts({int limit = 3}) async {
    final previewLimit = limit.clamp(1, 50);
    final response = await _getJson(
        limit > 0 ? '/posts?includeMedia=true&limit=$previewLimit' : '/posts');
    final posts = response['posts'];

    if (posts is! List<dynamic>) {
      throw const ApiException('Posts response is missing posts data');
    }

    final parsed = posts
        .map((post) => PostSummaryResult.fromJson(post as Map<String, Object?>))
        .toList()
      ..sort((left, right) => right.createdAt.compareTo(left.createdAt));

    if (limit > 0 && parsed.length > previewLimit) {
      return parsed.sublist(0, previewLimit);
    }

    return parsed;
  }

  Future<CaptionResult> generateCaption(List<String> keywords) async {
    final response = await _postJson(
      '/captions/generate',
      GenerateCaptionRequest(keywords: keywords).toJson(),
    );

    return CaptionResult.fromJson(response);
  }

  Future<CaptionQuotaResult> fetchAiCaptionQuota() async {
    final response = await _getJson('/captions/quota');
    return CaptionQuotaResult.fromJson(response);
  }

  Future<RealClipCaptionResult> generateCaptionFromClip(
    GenerateRealClipCaptionRequest request,
  ) async {
    final response = await _requestJson(
      'POST',
      '/captions/generate-from-clip',
      body: {
        ...request.toJson(),
        'appLanguage': request.appLanguage ??
            PostDeeLanguageController.instance.locale?.languageCode ?? 'en',
      },
      // The caption time limit counts from the tap, so the caller passes only
      // what is left. Closing the request at that point lets the server refund.
      timeout: request.clientTimeout,
      cancelSignal: request.cancelSignal,
    );

    return RealClipCaptionResult.fromJson(response);
  }

  /// Asks the server to stop the generation named [clientRequestId]. Unlike a
  /// closed connection, a cancel the server confirms keeps the price of the
  /// generation's mode. [requestSent] is false when the paid request never
  /// left the phone; the server then charges [expectedCredits] for
  /// [captionTier] only if that is the mode's real price.
  Future<CaptionGenerationCancelResult> cancelCaptionGeneration(
    String clientRequestId, {
    required bool requestSent,
    required String captionTier,
    required int expectedCredits,
  }) async {
    final response = await _requestJson(
      'POST',
      '/captions/generate-from-clip/cancel',
      body: {
        'clientRequestId': clientRequestId,
        'requestSent': requestSent,
        'captionTier': captionTier,
        'expectedCredits': expectedCredits,
        'pricingModel': captionPricingPerGeneration,
      },
      timeout: captionCancelRequestTimeout,
    );
    return CaptionGenerationCancelResult.fromJson(response);
  }

  Future<List<TextTemplateResult>> listTemplates() async {
    final response = await _getJson('/templates');
    final templates = response['templates'];

    if (templates is! List<dynamic>) {
      throw const ApiException('Templates response is missing templates data');
    }

    return templates
        .map((template) =>
            TextTemplateResult.fromJson(template as Map<String, Object?>))
        .toList();
  }

  Future<TextTemplateResult> createTemplate({
    required String title,
    required String body,
  }) async {
    final response = await _postJson(
      '/templates',
      CreateTemplateRequest(title: title, body: body).toJson(),
    );
    final template = response['template'];

    if (template is! Map<String, Object?>) {
      throw const ApiException('Template response is missing template data');
    }

    return TextTemplateResult.fromJson(template);
  }

  Future<void> deleteTemplate(String templateId) async {
    await _deleteJson('/templates/${Uri.encodeComponent(templateId)}');
  }

  /// The member's saved channel presets, oldest first (API 2026-11-14+).
  /// An older API answers 404, which callers treat as "not available".
  Future<ChannelPresetListResult> listChannelPresets() async {
    final response = await _getJson('/channel-presets');
    final presets = response['presets'];
    if (presets is! List<dynamic>) {
      throw const ApiException(
          'Channel presets response is missing presets data');
    }
    final limit = response['limit'];
    return ChannelPresetListResult(
      presets: List.unmodifiable(
          presets.map(ChannelPresetResult.tryParse).whereType<ChannelPresetResult>()),
      // Same as channelPresetDefaultLimit: 3 on every plan since 2026-11-15.
      limit: limit is int && limit > 0 ? limit : 3,
    );
  }

  Future<ChannelPresetResult> createChannelPreset({
    required String name,
    required List<ChannelPresetChannel> channels,
  }) async {
    final response = await _postJson('/channel-presets', {
      'name': name,
      'channels': [for (final channel in channels) channel.toJson()],
    });
    return _readChannelPreset(response);
  }

  Future<ChannelPresetResult> updateChannelPreset(
    String presetId, {
    required String name,
    required List<ChannelPresetChannel> channels,
  }) async {
    final response = await _putJson(
        '/channel-presets/${Uri.encodeComponent(presetId)}', {
      'name': name,
      'channels': [for (final channel in channels) channel.toJson()],
    });
    return _readChannelPreset(response);
  }

  Future<void> deleteChannelPreset(String presetId) async {
    await _deleteJson('/channel-presets/${Uri.encodeComponent(presetId)}');
  }

  /// The account copy of the AI caption writing style, one slot per account
  /// set and caption language (API 2026-11-22+). An older API answers 404,
  /// which the style store treats as "keep it on this phone".
  Future<CaptionStyleMemoryResult> loadCaptionStyleMemory() async =>
      _readCaptionStyleMemory(await _getJson('/caption-style-memory'));

  Future<CaptionStyleMemoryResult> saveCaptionStyleSlot(
      CaptionStyleSlot slot, CaptionWritingStyle style) async {
    final response = await _putJson(
        '/caption-style-memory/slots/${slot.accountSet}/'
        '${Uri.encodeComponent(slot.captionLanguage)}',
        style.toStoredJson());
    return _readCaptionStyleMemory(response);
  }

  Future<CaptionStyleMemoryResult> saveCaptionStyleSettings(
      {required bool rememberEdits}) async {
    final response = await _putJson(
        '/caption-style-memory/settings', {'rememberEdits': rememberEdits});
    return _readCaptionStyleMemory(response);
  }

  /// Uploads this phone's older copy once. The server keeps it only when the
  /// account has no copy yet, and answers with whatever the account holds.
  Future<CaptionStyleMemoryResult> importCaptionStyleMemory(
      CaptionStyleSlot slot, CaptionWritingStyleProfile profile) async {
    final response = await _postJson('/caption-style-memory/import', {
      'rememberEdits': profile.rememberEdits,
      'slot': {
        'accountSet': slot.accountSet,
        'captionLanguage': slot.captionLanguage,
        ...profile.style.toStoredJson(),
      },
    });
    return _readCaptionStyleMemory(response);
  }

  CaptionStyleMemoryResult _readCaptionStyleMemory(
      Map<String, Object?> response) {
    final memory = CaptionStyleMemoryResult.tryParse(response['memory']);
    if (memory == null) {
      throw const ApiException(
          'Caption style response is missing memory data');
    }
    return memory;
  }

  ChannelPresetResult _readChannelPreset(Map<String, Object?> response) {
    final preset = ChannelPresetResult.tryParse(response['preset']);
    if (preset == null) {
      throw const ApiException(
          'Channel preset response is missing preset data');
    }
    return preset;
  }

  Future<AnalyticsSummaryResult> loadAnalyticsSummary({
    String range = '30d',
  }) async {
    final response = await _getJson('/analytics/summary?range=$range');
    final summary = response['summary'];

    if (summary is! Map<String, Object?>) {
      throw const ApiException('Analytics response is missing summary data');
    }

    return AnalyticsSummaryResult.fromJson(summary);
  }

  Future<SubscriptionStatusResult> loadCurrentSubscription() async {
    final response = await _getJson('/billing/subscription');
    final subscription = response['subscription'];

    if (subscription is! Map<String, Object?>) {
      throw const ApiException(
          'Subscription response is missing subscription data');
    }

    return SubscriptionStatusResult.fromJson(subscription);
  }

  Future<AddonCatalogResult> loadAddonCatalog() async =>
      AddonCatalogResult.fromJson(await _getJson('/billing/addons'));

  /// The member's extra account sets: what counts, what is paid for, the
  /// quantities on sale and the store subscription PostDee last read.
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async =>
      ExtraAccountSetsStatus.fromJson(
          await _getJson('/billing/extra-account-sets'));

  /// Asks the server to read the member's extra account sets from the store
  /// again (after a purchase), then answers like [loadExtraAccountSets].
  Future<ExtraAccountSetsStatus> refreshExtraAccountSets() async =>
      ExtraAccountSetsStatus.fromJson(
          await _postJson('/billing/extra-account-sets/refresh', const {}));

  Future<AddonConfirmationResult> confirmAddonPurchase(
    String productId, String transactionId, {String transactionIdKind = 'STORE'}
  ) async {
    if (transactionIdKind != 'STORE' && transactionIdKind != 'REVENUECAT') {
      throw const ApiException('Unsupported add-on transaction identifier namespace');
    }
    return AddonConfirmationResult.fromJson(await _postJson('/billing/addons/confirm',
      {'productId': productId, 'transactionId': transactionId, 'transactionIdKind': transactionIdKind}));
  }

  Future<String> resyncRevenueCatSubscription() async {
    return _resyncRevenueCatPlan(purchasedOnly: false);
  }

  Future<String> resyncRevenueCatPurchasedSubscription() async {
    return _resyncRevenueCatPlan(purchasedOnly: true);
  }

  Future<String> _resyncRevenueCatPlan({required bool purchasedOnly}) async {
    final response = await _postJson('/billing/revenuecat/resync', const {});
    final plan = purchasedOnly && response.containsKey('purchasedPlan')
        ? response['purchasedPlan']
        : !purchasedOnly && response.containsKey('effectivePlan')
            ? response['effectivePlan']
            : response['plan'];

    if (plan is! String || plan.trim().isEmpty) {
      throw const ApiException(
        'RevenueCat resync response is missing the subscription plan',
      );
    }

    return plan.trim().toUpperCase();
  }

  Future<StoreSubscriptionVerificationResult> verifyStoreSubscription(
    VerifyStorePurchaseRequest request,
  ) async {
    final response = await _postJson(
      '/billing/store/verify',
      request.toJson(),
    );

    return StoreSubscriptionVerificationResult.fromJson(response);
  }

  /// Sends [videoFile] to the storage target described by [upload].
  ///
  /// The phone app's entry point; it is [uploadVideoSource] reading the file
  /// through a [FileUploadSource], so both share one implementation.
  Future<void> uploadVideoFile(
    UploadResult upload,
    File videoFile, {
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) =>
      uploadVideoSource(upload, FileUploadSource(videoFile),
          isCancelled: isCancelled, onProgress: onProgress, onRetry: onRetry);

  /// Sends [source]'s bytes to the storage target described by [upload].
  /// A multipart upload reads [source] one part range at a time.
  ///
  /// [isCancelled] is read before each multipart part (and before a legacy
  /// single request starts), before a failed part is tried again, and every
  /// [uploadCancelPollInterval] while a request is on its way. When it returns
  /// true the request on its way is closed at once, no further part or retry
  /// starts, and the upload stops with [UploadCancelledException] (a multipart
  /// upload is aborted on the server first). Once every part is sent, the
  /// completion request runs to its end as before.
  ///
  /// [onProgress] counts the bytes written to the request as the file is
  /// read, so a slow connection shows real movement; a failed part's bytes
  /// are taken back before [onRetry] announces its next attempt. A source
  /// that yields a whole range at once (a browser Blob slice) still moves
  /// [onProgress] part by part, as each part's end is reported once stored.
  /// Neither callback can stop or fail the upload.
  Future<void> uploadVideoSource(
    UploadResult upload,
    UploadSource source, {
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) async {
    if (upload.uploadProtocol == _multipartUploadProtocol) {
      await _uploadMultipartVideoSource(upload, source,
          isCancelled: isCancelled, onProgress: onProgress, onRetry: onRetry);
      return;
    }

    if (isCancelled?.call() ?? false) throw const UploadCancelledException();
    final cancelWatch =
        isCancelled == null ? null : _UploadCancelWatch(isCancelled);
    try {
      await _uploadLegacyVideoSource(upload, source,
          onProgress: onProgress, cancelSignal: cancelWatch?.signal);
    } on ApiRequestCancelledException {
      throw const UploadCancelledException();
    } finally {
      cancelWatch?.stop();
    }
  }

  /// [source]'s bytes from [start] to [end]; each chunk's size goes to
  /// [sent] as the chunk is handed to the request.
  Stream<List<int>> _countedSourceStream(
    UploadSource source, {
    required int start,
    required int end,
    required void Function(int chunkBytes) sent,
  }) =>
      source.openRange(start, end).map((chunk) {
        sent(chunk.length);
        return chunk;
      });

  void _reportUploadProgress(
      UploadProgressCallback? onProgress, int sentBytes, int totalBytes) {
    if (onProgress == null) return;
    try {
      onProgress(sentBytes, totalBytes);
    } catch (_) {/* A progress display must never stop an upload. */}
  }

  Future<void> _uploadMultipartVideoSource(
    UploadResult upload,
    UploadSource source, {
    bool Function()? isCancelled,
    UploadProgressCallback? onProgress,
    UploadRetryCallback? onRetry,
  }) async {
    final cancelWatch =
        isCancelled == null ? null : _UploadCancelWatch(isCancelled);
    try {
      final partSizeBytes = upload.partSizeBytes;
      final partCount = upload.partCount;
      final fileSizeBytes = await source.length();
      final sessionExpiresAt = upload.sessionExpiresAt?.toUtc();

      if (sessionExpiresAt != null &&
          !sessionExpiresAt.isAfter(
            DateTime.now().toUtc().add(_uploadUrlExpirySafetyMargin),
          )) {
        throw const ApiException(
          'Upload session has expired',
          statusCode: HttpStatus.conflict,
          code: 'UPLOAD_SESSION_EXPIRED',
        );
      }

      if (partSizeBytes == null ||
          partSizeBytes <= 0 ||
          partCount == null ||
          partCount <= 0 ||
          fileSizeBytes <= 0) {
        throw const ApiException('Multipart upload metadata is invalid');
      }

      final expectedPartCount =
          (fileSizeBytes + partSizeBytes - 1) ~/ partSizeBytes;
      if (expectedPartCount != partCount) {
        throw ApiException(
          'Multipart upload expected $partCount parts but the file requires '
          '$expectedPartCount',
        );
      }

      final completedParts = <_CompletedMultipartPart>[];
      var reportedBytes = 0;
      void reportProgress(int sentBytes) {
        reportedBytes = sentBytes;
        _reportUploadProgress(onProgress, sentBytes, fileSizeBytes);
      }

      reportProgress(0);
      for (var partNumber = 1; partNumber <= partCount; partNumber += 1) {
        // Stopping here lets the catch below abort the server-side upload.
        if (isCancelled?.call() ?? false) {
          throw const UploadCancelledException();
        }
        final start = (partNumber - 1) * partSizeBytes;
        final proposedEnd = start + partSizeBytes;
        final end = proposedEnd < fileSizeBytes ? proposedEnd : fileSizeBytes;

        completedParts.add(
          await _uploadMultipartPartWithRetry(
            upload: upload,
            source: source,
            partNumber: partNumber,
            start: start,
            end: end,
            // Earlier parts are done, so this part counts from [start].
            onPartBytes: onProgress == null
                ? null
                : (partBytes) => reportProgress(start + partBytes),
            onRetry: onRetry,
            cancelWatch: cancelWatch,
          ),
        );
        // The part is stored, so its end always shows even when the bytes
        // were never counted on their way; an equal count is not repeated.
        if (onProgress != null && reportedBytes != end) reportProgress(end);
      }

      // Every part is sent: completion is not interrupted by a late cancel.
      cancelWatch?.stop();
      await _completeMultipartUpload(upload, completedParts);
    } on _MultipartCompletionStillInProgress catch (pendingCompletion) {
      Error.throwWithStackTrace(
        pendingCompletion.originalError,
        pendingCompletion.originalStackTrace,
      );
    } catch (_) {
      await _abortMultipartUpload(upload.id);
      rethrow;
    } finally {
      cancelWatch?.stop();
    }
  }

  Future<_CompletedMultipartPart> _uploadMultipartPartWithRetry({
    required UploadResult upload,
    required UploadSource source,
    required int partNumber,
    required int start,
    required int end,
    void Function(int partBytes)? onPartBytes,
    UploadRetryCallback? onRetry,
    _UploadCancelWatch? cancelWatch,
  }) async {
    for (var attempt = 0; attempt < _multipartPartMaxAttempts; attempt += 1) {
      if (attempt > 0) {
        // A cancel during the failed attempt starts no retry.
        if (cancelWatch?.check() ?? false) {
          throw const UploadCancelledException();
        }
        // The failed attempt's bytes are sent again, so they no longer count.
        onPartBytes?.call(0);
        if (onRetry != null) {
          try {
            onRetry(partNumber, attempt + 1, _multipartPartMaxAttempts);
          } catch (_) {/* A progress display must never stop an upload. */}
        }
      }
      try {
        final part = await _createMultipartPart(upload.id, partNumber,
            cancelSignal: cancelWatch?.signal);
        final expectedSizeBytes = end - start;

        if (part.partNumber != partNumber ||
            part.sizeBytes != expectedSizeBytes) {
          throw ApiException(
            'Multipart part $partNumber has unexpected metadata',
          );
        }

        final etag = await _putMultipartPart(
          part: part,
          source: source,
          start: start,
          end: end,
          onPartBytes: onPartBytes,
          cancelSignal: cancelWatch?.signal,
        );

        return _CompletedMultipartPart(
          partNumber: partNumber,
          etag: etag,
        );
      } catch (error) {
        // Closed by Cancel, or failed after Cancel: stop without a retry.
        if (error is ApiRequestCancelledException ||
            (cancelWatch?.check() ?? false)) {
          throw const UploadCancelledException();
        }
        final canRetry = _isRetryableMultipartFailure(error);
        final hasAttemptRemaining = attempt + 1 < _multipartPartMaxAttempts;
        if (!canRetry || !hasAttemptRemaining) {
          rethrow;
        }
      }
    }

    throw ApiException('Multipart part $partNumber could not be uploaded');
  }

  Future<_MultipartUploadPart> _createMultipartPart(
    String uploadId,
    int partNumber, {
    Future<void>? cancelSignal,
  }) async {
    final response = await _requestJson(
      'POST',
      '${_managedUploadPath(uploadId)}/parts/$partNumber',
      body: const <String, Object?>{},
      cancelSignal: cancelSignal,
    );
    final rawPart = response['part'];

    if (rawPart is! Map<String, Object?>) {
      throw const ApiException('Upload part response is missing part data');
    }

    final part = _MultipartUploadPart.fromJson(rawPart);
    final uploadUri = Uri.tryParse(part.uploadUrl);
    if (part.partNumber <= 0 ||
        part.sizeBytes <= 0 ||
        uploadUri == null ||
        !uploadUri.hasScheme ||
        part.uploadMethod.toUpperCase() != 'PUT') {
      throw const ApiException('Upload part response is invalid');
    }

    return part;
  }

  Future<String> _putMultipartPart({
    required _MultipartUploadPart part,
    required UploadSource source,
    required int start,
    required int end,
    void Function(int partBytes)? onPartBytes,
    Future<void>? cancelSignal,
  }) async {
    final expiresAt = part.uploadExpiresAt?.toUtc();
    if (expiresAt != null &&
        !expiresAt.isAfter(
          DateTime.now().toUtc().add(_uploadUrlExpirySafetyMargin),
        )) {
      throw const ApiException(
        'Upload part URL has expired',
        statusCode: HttpStatus.forbidden,
        code: _uploadUrlExpiredCode,
      );
    }

    return _withRequestDeadline(uploadRequestTimeout, (scope) async {
      final request = await scope.open(_httpClient.openUrl(
        part.uploadMethod.toUpperCase(),
        Uri.parse(part.uploadUrl),
      ));
      for (final header in part.uploadHeaders.entries) {
        request.headers.set(header.key, header.value);
      }

      request
        ..contentLength = end - start
        ..bufferOutput = false;
      var partBytes = 0;
      await request.addStream(onPartBytes == null
          ? source.openRange(start, end)
          : _countedSourceStream(source, start: start, end: end,
              sent: (chunkBytes) {
              partBytes += chunkBytes;
              onPartBytes(partBytes);
            }));
      scope.checkActive();

      final response = await request.close();
      final etag = response.headers.value(HttpHeaders.etagHeader)?.trim();
      final responseBody = await scope.readBody(response);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final isExpired = _isExpiredUploadResponse(
          response.statusCode,
          responseBody,
        );
        throw ApiException(
          isExpired
              ? 'Upload part URL has expired'
              : (responseBody.isEmpty
                  ? 'Multipart part upload failed'
                  : responseBody),
          statusCode: response.statusCode,
          code: isExpired ? _uploadUrlExpiredCode : null,
        );
      }

      if (etag == null || etag.isEmpty) {
        throw const ApiException('Multipart part response is missing ETag');
      }

      return etag;
    }, cancelSignal: cancelSignal);
  }

  Future<void> _completeMultipartUpload(
    UploadResult upload,
    List<_CompletedMultipartPart> completedParts,
  ) async {
    try {
      final response = await _postJson(
        '${_managedUploadPath(upload.id)}/complete',
        {
          'parts': [
            for (final part in completedParts) part.toJson(),
          ],
        },
      );
      final completedUpload = _readMultipartUploadResponse(
        response,
        'Complete upload response is missing upload data',
      );

      if (completedUpload.id != upload.id) {
        throw const ApiException('Complete upload response has the wrong id');
      }
    } catch (error, stackTrace) {
      if (!_shouldResolveMultipartCompletion(error)) {
        rethrow;
      }

      final resolution = await _resolveMultipartCompletion(
        upload.id,
        completionAlreadyInProgress: _isMultipartCompletionInProgress(error),
      );
      if (resolution == _MultipartCompletionResolution.completed) {
        return;
      }
      if (resolution == _MultipartCompletionResolution.stillCompleting) {
        throw _MultipartCompletionStillInProgress(
          originalError: error,
          originalStackTrace: stackTrace,
        );
      }

      rethrow;
    }
  }

  Future<_MultipartCompletionResolution> _resolveMultipartCompletion(
    String uploadId, {
    required bool completionAlreadyInProgress,
  }) async {
    var lastResolution = completionAlreadyInProgress
        ? _MultipartCompletionResolution.stillCompleting
        : _MultipartCompletionResolution.notCompleted;

    for (var attempt = 0;
        attempt <= _multipartCompletionPollDelays.length;
        attempt += 1) {
      Map<String, Object?>? response;
      try {
        response = await _getJson(_managedUploadPath(uploadId));
      } catch (_) {
        if (lastResolution != _MultipartCompletionResolution.stillCompleting) {
          return _MultipartCompletionResolution.notCompleted;
        }
      }

      if (response != null) {
        final sessionStatus = response['sessionStatus'];
        if (sessionStatus == 'COMPLETED') {
          try {
            final completedUpload = _readMultipartUploadResponse(
              response,
              'Upload status response is missing upload data',
            );
            return completedUpload.id == uploadId
                ? _MultipartCompletionResolution.completed
                : lastResolution;
          } catch (_) {
            return lastResolution;
          }
        }
        if (sessionStatus != 'COMPLETING') {
          return lastResolution;
        }

        lastResolution = _MultipartCompletionResolution.stillCompleting;
      }

      if (attempt < _multipartCompletionPollDelays.length) {
        await _multipartCompletionPollDelay(
          _multipartCompletionPollDelays[attempt],
        );
      }
    }

    return lastResolution;
  }

  UploadResult _readMultipartUploadResponse(
    Map<String, Object?> response,
    String missingMessage,
  ) {
    final rawUpload = response['upload'];
    if (rawUpload is! Map<String, Object?>) {
      throw ApiException(missingMessage);
    }

    return UploadResult.fromJson(rawUpload);
  }

  Future<void> _abortMultipartUpload(String uploadId) async {
    try {
      await _deleteJson(_managedUploadPath(uploadId));
    } catch (_) {
      // Best effort only: preserve the upload error that triggered the abort.
    }
  }

  String _managedUploadPath(String uploadId) =>
      '/uploads/${Uri.encodeComponent(uploadId)}';

  bool _isRetryableMultipartFailure(Object error) {
    if (error is ApiException) {
      final statusCode = error.statusCode;
      return error.code == _uploadUrlExpiredCode ||
          statusCode == HttpStatus.requestTimeout ||
          statusCode == HttpStatus.tooManyRequests ||
          (statusCode != null && statusCode >= 500 && statusCode < 600);
    }

    return error is SocketException ||
        error is HttpException ||
        error is HandshakeException;
  }

  bool _isMultipartCompletionInProgress(Object error) =>
      error is ApiException &&
      error.statusCode == HttpStatus.conflict &&
      error.code == _uploadCompletionInProgressCode;

  bool _shouldResolveMultipartCompletion(Object error) =>
      _isRetryableMultipartFailure(error) ||
      _isMultipartCompletionInProgress(error);

  bool _isExpiredUploadResponse(int statusCode, String responseBody) {
    final normalizedBody = responseBody.toLowerCase();
    return (statusCode == HttpStatus.badRequest ||
            statusCode == HttpStatus.forbidden) &&
        (normalizedBody.contains('expiredrequest') ||
            normalizedBody.contains('requestexpired') ||
            normalizedBody.contains('request has expired') ||
            normalizedBody.contains('expiredtoken'));
  }

  Future<void> _uploadLegacyVideoSource(
    UploadResult upload,
    UploadSource source, {
    UploadProgressCallback? onProgress,
    Future<void>? cancelSignal,
  }) async {
    if (upload.uploadUrl == null) {
      return;
    }

    if (upload.uploadMethod != null && upload.uploadMethod != 'PUT') {
      throw ApiException('Unsupported upload method: ${upload.uploadMethod}');
    }

    final expiresAt = upload.uploadExpiresAt?.toUtc();
    if (expiresAt != null &&
        !expiresAt.isAfter(
          DateTime.now().toUtc().add(_uploadUrlExpirySafetyMargin),
        )) {
      throw const ApiException(
        'ลิงก์อัปโหลดหมดอายุ กรุณาลองอีกครั้ง',
        statusCode: HttpStatus.forbidden,
        code: _uploadUrlExpiredCode,
      );
    }

    await _withRequestDeadline(uploadRequestTimeout, (scope) async {
      final request =
          await scope.open(_httpClient.putUrl(Uri.parse(upload.uploadUrl!)));

      for (final header in upload.uploadHeaders.entries) {
        request.headers.set(header.key, header.value);
      }

      final totalBytes = await source.length();
      request.contentLength = totalBytes;
      scope.checkActive();
      var sentBytes = 0;
      _reportUploadProgress(onProgress, 0, totalBytes);
      // A legacy signed URL takes the whole source in one request.
      await request.addStream(onProgress == null
          ? source.openRange(0, totalBytes)
          : _countedSourceStream(source, start: 0, end: totalBytes,
              sent: (chunkBytes) {
              sentBytes += chunkBytes;
              _reportUploadProgress(onProgress, sentBytes, totalBytes);
            }));
      scope.checkActive();

      final response = await request.close();
      final responseBody = await scope.readBody(response);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final isExpired = _isExpiredUploadResponse(
          response.statusCode,
          responseBody,
        );

        throw ApiException(
          isExpired
              ? 'ลิงก์อัปโหลดหมดอายุ กรุณาลองอีกครั้ง'
              : (responseBody.isEmpty ? 'Video upload failed' : responseBody),
          statusCode: response.statusCode,
          code: isExpired ? _uploadUrlExpiredCode : null,
        );
      }
    }, cancelSignal: cancelSignal);
  }

  Future<Map<String, Object?>> _postJson(
          String path, Map<String, Object?> body) =>
      _requestJson('POST', path, body: body);

  Future<Map<String, Object?>> _getJson(String path) =>
      _requestJson('GET', path);

  Future<Map<String, Object?>> _patchJson(
          String path, Map<String, Object?> body) =>
      _requestJson('PATCH', path, body: body);

  Future<Map<String, Object?>> _putJson(
          String path, Map<String, Object?> body) =>
      _requestJson('PUT', path, body: body);

  Future<Map<String, Object?>> _deleteJson(String path) =>
      _requestJson('DELETE', path);

  /// [timeout] can only shorten the usual deadline; [ownTimeout] replaces it
  /// for a request whose server work is known to take longer.
  Future<Map<String, Object?>> _requestJson(
    String method,
    String path, {
    Map<String, Object?>? body,
    Duration? timeout,
    Duration? ownTimeout,
    Future<void>? cancelSignal,
  }) async {
    Future<Map<String, Object?>> once() => _requestJsonOnce(method, path,
        body: body,
        timeout: timeout,
        ownTimeout: ownTimeout,
        cancelSignal: cancelSignal);
    final retryDelay = coldStartReadRetryDelay;
    if (retryDelay == null ||
        timeout != null ||
        ownTimeout != null ||
        cancelSignal != null ||
        !_isColdStartRetryableRead(method, path)) {
      return once();
    }
    try {
      return await once();
    } catch (error) {
      if (!_isColdStartFailure(error)) rethrow;
      // A changed sign-in never sends the second try.
      _sessionBinding?.ensureCurrent();
      await Future<void>.delayed(retryDelay);
      _sessionBinding?.ensureCurrent();
      return once();
    }
  }

  // Plain reads only: uploads, AI work and billing or store calls never
  // repeat by themselves.
  static bool _isColdStartRetryableRead(String method, String path) {
    if (method != 'GET') return false;
    final resource = path.split('?').first.split('/').elementAtOrNull(1);
    return !const {
      'uploads',
      'ai-edits',
      'billing',
      'subscriptions',
      'analytics',
    }.contains(resource);
  }

  // No answer came: the deadline passed or the connection failed. A status
  // from the server (4xx or 5xx) is an answer and is never retried here.
  static bool _isColdStartFailure(Object error) =>
      (error is ApiException && error.code == apiRequestTimeoutCode) ||
      error is SocketException ||
      error is HttpException ||
      error is HandshakeException;

  Future<Map<String, Object?>> _requestJsonOnce(
    String method,
    String path, {
    Map<String, Object?>? body,
    Duration? timeout,
    Duration? ownTimeout,
    Future<void>? cancelSignal,
  }) {
    final isAiOperation = method == 'POST' &&
        const {
          '/ai-edits/transcribe',
          '/ai-edits/prepare',
          '/ai-edits/plan',
          '/captions/generate',
          '/captions/generate-from-clip',
        }.contains(path);
    final defaultTimeout = isAiOperation ? aiRequestTimeout : requestTimeout;
    final effectiveTimeout = ownTimeout != null && ownTimeout > Duration.zero
        ? ownTimeout
        : timeout != null && timeout > Duration.zero && timeout < defaultTimeout
            ? timeout
            : defaultTimeout;
    return _withRequestDeadline(effectiveTimeout, (scope) async {
      _ensureSecureApiTransport();
      final headers = await _authHeaders.load();
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      final request =
          await scope.open(_httpClient.openUrl(method, _baseUri.resolve(path)));
      _sessionBinding?.ensureCurrent();
      if (body != null) request.headers.contentType = ContentType.json;

      for (final header in headers.entries) {
        request.headers.set(header.key, header.value);
      }
      if (path == '/link-in-bio' || path == '/link-in-bio/publish') {
        request.headers.set('X-PostDee-Profile-Catalog',
            profileTemplateCatalogVersion.toString());
      }
      if (body != null) request.write(jsonEncode(body));
      _sessionBinding?.ensureCurrent();
      scope.checkActive();
      return _readJsonResponse(request, scope,
          operation: _monitoringOperation(method, path));
    }, cancelSignal: cancelSignal);
  }

  Future<Map<String, Object?>> _readJsonResponse(
      HttpClientRequest request, _ApiRequestScope scope,
      {required String operation}) async {
    final response = await request.close();
    if (response.statusCode >= 500 && response.statusCode < 600) {
      unawaited(Future<void>.sync(() => _reportServerError(
          operation: operation, statusCode: response.statusCode))
          .catchError((Object _) {}));
    }
    final responseBody = await scope.readBody(response);
    Object? decoded;

    try {
      decoded =
          responseBody.isEmpty ? <String, Object?>{} : jsonDecode(responseBody);
    } on FormatException {
      throw ApiException(
        response.statusCode < 200 || response.statusCode >= 300
            ? 'Request failed'
            : 'Unexpected API response',
        statusCode: response.statusCode,
      );
    }

    if (decoded is! Map<String, Object?>) {
      throw ApiException('Unexpected API response',
          statusCode: response.statusCode);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (decoded['code'] == 'PLATFORM_CAPTION_INVALID') {
        final message = switch (decoded['reason']) {
          'YOUTUBE_DESCRIPTION_TOO_LONG' =>
            'คำอธิบาย YouTube ต้องไม่เกิน 5,000 ไบต์ กรุณาย่อแคปชั่นก่อนโพสต์',
          'YOUTUBE_DESCRIPTION_INVALID_CHARACTERS' =>
            'คำอธิบาย YouTube ห้ามมี < หรือ > กรุณาแก้แคปชั่นก่อนโพสต์',
          'INSTAGRAM_CAPTION_TOO_LONG' =>
            'แคปชั่น Instagram ต้องไม่เกิน 2,200 ตัวอักษร',
          'FACEBOOK_CAPTION_TOO_LONG' =>
            'แคปชั่น Facebook ต้องไม่เกิน 63,206 ตัวอักษร',
          _ => 'ตรวจสอบแคปชั่นให้ตรงกับข้อจำกัดของช่องทางก่อนโพสต์',
        };
        throw ApiException(message, statusCode: response.statusCode,
            code: 'PLATFORM_CAPTION_INVALID');
      }
      throw ApiException(
        decoded['message'] as String? ?? 'Request failed',
        statusCode: response.statusCode,
        code: decoded['code'] as String?,
        postId:
            decoded['postId'] is String ? decoded['postId'] as String : null,
        transferAvailable: decoded['transferAvailable'] == true,
        facebookPages: decoded['code'] == socialFacebookPageChoiceRequiredCode
            ? SocialFacebookPageOption.listFromJson(decoded['pages'])
            : const [],
        retryAfterSeconds: decoded['code'] == socialConnectionPendingCode
            ? _readRetryAfterSeconds(decoded['retryAfterSeconds'])
            : null,
        platformDailyLimit: decoded['code'] == platformDailyLimitReachedCode
            ? PlatformDailyLimitDetails.fromJson(decoded)
            : null,
        alreadyLinkedPlace: decoded['code'] == 'SOCIAL_ACCOUNT_ALREADY_LINKED'
            ? SocialAccountLinkedPlace.fromJson(decoded)
            : null,
      );
    }

    return decoded;
  }

  // Never report the path itself: it may contain owner IDs or query values.
  String _monitoringOperation(String method, String path) {
    final resource = path.split('?').first.split('/').elementAtOrNull(1);
    if (method == 'POST' && resource == 'posts') return 'publish';
    return switch (resource) {
      'posts' || 'scheduled-posts' => 'calendar',
      'uploads' => 'publish',
      'captions' => 'caption',
      'ai-edits' => 'ai_edit',
      'subscriptions' || 'billing' => 'billing',
      'link-in-bio' || 'profile' => 'profile',
      'social' => 'social',
      _ => 'api',
    };
  }
}
