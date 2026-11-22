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
    required bool watermarkEnabled,
  }) =>
      _log(
        'post_publish_started',
        {
          'platform_count': platformCount,
          'is_scheduled': isScheduled,
          'watermark_enabled': watermarkEnabled,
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
          'caption_mode': const {'shared', 'per_channel', 'clip_set'}
                  .contains(mode)
              ? mode
              : 'unknown',
          'learned': learned,
        },
      );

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
      'watermark',
    };

    return allowedReasons.contains(normalized) ? normalized : 'unknown';
  }
}
