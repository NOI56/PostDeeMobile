typedef AnalyticsEventLogger = Future<void> Function(
  RecordedAnalyticsEvent event,
);

class RecordedAnalyticsEvent {
  const RecordedAnalyticsEvent({
    required this.name,
    this.parameters = const {},
  });

  final String name;
  final Map<String, Object> parameters;
}

class PostDeeAnalytics {
  PostDeeAnalytics({
    bool isEnabled = false,
    AnalyticsEventLogger? logEvent,
  })  : _isEnabled = isEnabled,
        _logEvent = logEvent;

  static final instance = PostDeeAnalytics();

  bool _isEnabled;
  AnalyticsEventLogger? _logEvent;

  bool get isEnabled => _isEnabled;

  void configure({
    required bool isEnabled,
    AnalyticsEventLogger? logEvent,
  }) {
    _isEnabled = isEnabled;
    _logEvent = logEvent;
  }

  Future<void> logSignInStarted(String provider) => _log(
        'auth_sign_in_started',
        {'provider': provider},
      );

  Future<void> logSignInSucceeded(String provider) => _log(
        'auth_sign_in_succeeded',
        {'provider': provider},
      );

  Future<void> logSignInFailed({
    required String provider,
    required String reason,
  }) =>
      _log(
        'auth_sign_in_failed',
        {
          'provider': provider,
          'reason': _categoricalReason(reason),
        },
      );

  Future<void> logSignOut() => _log('auth_sign_out');

  Future<void> logVideoSelected({
    required bool hasDimensions,
  }) =>
      _log(
        'video_selected',
        {'has_dimensions': hasDimensions},
      );

  Future<void> logPublishStarted({
    required int platformCount,
    required bool isScheduled,
  }) =>
      _log(
        'post_publish_started',
        {
          'platform_count': platformCount,
          'is_scheduled': isScheduled,
        },
      );

  Future<void> logPublishSucceeded({
    required int platformCount,
    required bool isScheduled,
  }) =>
      _log(
        'post_publish_succeeded',
        {
          'platform_count': platformCount,
          'is_scheduled': isScheduled,
        },
      );

  /// How much a seller changed an AI caption before leaving the caption step,
  /// to see whether remembered examples mean fewer edits. Sizes and counts
  /// only: never the caption, the examples or the clip.
  Future<void> logCaptionStyleEdit({
    required int editLetters,
    required int exampleCount,
    required bool rememberEdits,
    required String mode,
    required bool learned,
  }) =>
      _log(
        'caption_ai_edit',
        {
          'edit_size': _editSizeBucket(editLetters),
          'example_count': exampleCount.clamp(0, 3),
          'remember_edits': rememberEdits,
          'caption_mode':
              const {'shared', 'per_channel', 'clip_set'}.contains(mode)
                  ? mode
                  : 'unknown',
          'learned': learned,
        },
      );

  /// Which engine split a clip into parts and why a faster one was skipped
  /// or abandoned, so slow fallbacks can be traced to phone models (Firebase
  /// adds the model itself). Counts and short codes only: never file names,
  /// durations or clip content.
  Future<void> logClipSplitEngine({
    required String firstEngine,
    required int copyParts,
    required int transcodeParts,
    required int ffmpegParts,
    required int joinedParts,
    required String skipReason,
    required String fallbackReason,
    required bool succeeded,
    String? optimization,
    Duration elapsed = Duration.zero,
    double splitSeconds = 0,
  }) =>
      _log(
        'clip_split_engine',
        {
          'first_engine': _code(firstEngine),
          'copy_parts': copyParts.clamp(0, 64),
          'transcode_parts': transcodeParts.clamp(0, 64),
          'ffmpeg_parts': ffmpegParts.clamp(0, 64),
          'joined_parts': joinedParts.clamp(0, 64),
          'skip_reason': _code(skipReason),
          'fallback_reason': _code(fallbackReason),
          'outcome': succeeded ? 'ok' : 'failed',
          'optimization': _code(optimization ?? 'none'),
          'elapsed_bucket': _secondsBucket(elapsed.inMilliseconds / 1000),
          'speed_bucket':
              _speedBucket(splitSeconds, elapsed.inMilliseconds / 1000),
        },
      );

  /// The app ended while Android's own media engine was working, so this app
  /// build stops using it on this phone (`Media3CrashGuard`); Firebase adds
  /// the phone model. A count only.
  Future<void> logMedia3CrashGuard({required int unfinishedJobs}) => _log(
        'media3_crash_guard',
        {'unfinished_jobs': unfinishedJobs.clamp(0, 16)},
      );

  /// How one render on Android's own media engine ended (the watermark, a
  /// publish copy or a clip editor export), so slow or rejected renders can
  /// be traced to phone models (Firebase adds the model itself). Codes and
  /// buckets only: never file names, paths, encoder names or clip content.
  Future<void> logMedia3Render({
    required String renderKind,
    required String engine,
    required String outcome,
    String? failure,
    String? nativeError,
    Duration elapsed = Duration.zero,
    double videoSeconds = 0,
  }) =>
      _log(
        'media3_render',
        {
          'render_kind': _code(renderKind),
          'engine': _code(engine),
          'outcome': const {'ok', 'failed', 'cancelled'}.contains(outcome)
              ? outcome
              : 'unknown',
          'failure': _code(failure ?? 'none'),
          'native_error': _code(nativeError ?? 'none'),
          'elapsed_bucket': _secondsBucket(elapsed.inMilliseconds / 1000),
          'video_bucket': _secondsBucket(videoSeconds),
          'speed_bucket':
              _speedBucket(videoSeconds, elapsed.inMilliseconds / 1000),
        },
      );

  String _secondsBucket(double seconds) {
    if (seconds < 10) return '0-10';
    if (seconds < 30) return '10-30';
    if (seconds < 60) return '30-60';
    if (seconds < 180) return '60-180';
    if (seconds < 600) return '180-600';
    return '600+';
  }

  /// Seconds of video made per second of waiting.
  String _speedBucket(double videoSeconds, double elapsedSeconds) {
    if (videoSeconds <= 0 || elapsedSeconds <= 0) return 'unknown';
    final speed = videoSeconds / elapsedSeconds;
    if (speed < 0.5) return '<0.5x';
    if (speed < 1) return '0.5-1x';
    if (speed < 2) return '1-2x';
    if (speed < 5) return '2-5x';
    if (speed < 20) return '5-20x';
    return '20x+';
  }

  /// A short lower-case code made of letters, digits and underscores.
  String _code(String value) {
    final code =
        value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    if (code.isEmpty) return 'unknown';
    return code.length > 60 ? code.substring(0, 60) : code;
  }

  String _editSizeBucket(int letters) {
    if (letters <= 0) return '0';
    if (letters < 4) return '1-3';
    if (letters <= 20) return '4-20';
    if (letters <= 80) return '21-80';
    return '81+';
  }

  Future<void> logPublishFailed({required String reason}) => _log(
        'post_publish_failed',
        {'reason': _categoricalReason(reason)},
      );

  Future<void> _log(
    String name, [
    Map<String, Object> parameters = const {},
  ]) async {
    final logEvent = _logEvent;

    if (!_isEnabled || logEvent == null) {
      return;
    }

    try {
      await logEvent(
        RecordedAnalyticsEvent(
          name: name,
          parameters: Map.unmodifiable(parameters),
        ),
      );
    } catch (_) {
      // Analytics must never break the product flow.
    }
  }

  String _categoricalReason(String reason) {
    final normalized = reason.trim().toLowerCase();
    const allowedReasons = {
      'api',
      'auth',
      'cover',
      'network',
      'platform_limit',
      'tiktok_preparation',
      'unavailable',
      'unknown',
    };

    return allowedReasons.contains(normalized) ? normalized : 'unknown';
  }
}
