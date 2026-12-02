part of '../postdee_api_client.dart';

/// How long an upload request may hand over no body bytes before it counts
/// as stalled (see [PostDeeApiClient.uploadIdleTimeout]). A minute rides out
/// a cell handover or a short signal loss, where TCP's own resends back off
/// to tens of seconds, yet a dead connection is closed and its part sent
/// again well before the old three-minute deadline.
const defaultUploadIdleTimeout = Duration(seconds: 60);

/// What a request that ran out of time reports, so every deadline shows the
/// same message and the multipart retry rule (408) treats it alike.
const _requestTimeoutError = ApiException(
  'ระบบตอบกลับช้าเกินไป กรุณาลองใหม่อีกครั้ง',
  statusCode: HttpStatus.requestTimeout,
  code: apiRequestTimeoutCode,
);

/// The deadline of one upload request, which follows progress instead of
/// bounding the whole request: it expires only when no body bytes moved for
/// [idle] while the body is handed over, or when the answer has not come
/// within the answer window after the last byte.
class _UploadDeadline {
  _UploadDeadline({required this.idle, required this.answer});

  final Duration idle;
  final Duration answer;
  final _expired = Completer<void>();
  final _clock = Stopwatch();
  Timer? _timer;
  var _sending = true;

  Future<void> get expired => _expired.future;

  /// Starts the idle window; opening the connection counts as sending.
  void start() {
    _clock.start();
    _arm(idle);
  }

  /// A chunk of the body was taken by the connection (it reads the next one
  /// only once the last is written), so the idle window starts over.
  void moved() {
    if (_sending) _arm(idle);
  }

  /// The last byte was handed over. Bytes still queued in the phone's send
  /// buffer leave at the speed the body went at, so the answer may take as
  /// long as the hand-over itself, and never less than [answer].
  void bodySent() {
    if (!_sending) return;
    _sending = false;
    final handOver = _clock.elapsed;
    _arm(handOver > answer ? handOver : answer);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _clock.stop();
  }

  void _arm(Duration window) {
    _timer?.cancel();
    if (_expired.isCompleted) return;
    _timer = Timer(window, () {
      if (!_expired.isCompleted) _expired.complete();
    });
  }
}

extension _UploadDeadlineRequests on PostDeeApiClient {
  /// A browser hands the whole body to fetch at once and reports no upload
  /// progress, so there the idle rule cannot see a slow body; only the
  /// answer window bounds such a request.
  bool get _uploadBodyIsBuffered => _httpClient is BrowserHttpClient;

  /// Runs one upload request under an [_UploadDeadline]: [idle] while the
  /// body moves (the caller reports each chunk and the last byte), then
  /// [answer] or longer for the answer. An expiry or [cancelSignal] closes
  /// the connection at once, as [PostDeeApiClient._withRequestDeadline] does.
  Future<T> _withUploadDeadline<T>(
    Duration answer,
    Future<T> Function(_ApiRequestScope scope, _UploadDeadline deadline)
        operation, {
    Future<void>? cancelSignal,
  }) async {
    final scope = _ApiRequestScope();
    final deadline = _UploadDeadline(idle: uploadIdleTimeout, answer: answer)
      ..start();
    try {
      _sessionBinding?.ensureCurrent();
      final result = await Future.any([
        operation(scope, deadline),
        deadline.expired.then<T>((_) {
          scope.cancel(_requestTimeoutError);
          throw _requestTimeoutError;
        }),
        if (cancelSignal != null)
          cancelSignal.then<T>((_) {
            const error = ApiRequestCancelledException();
            scope.cancel(error);
            throw error;
          }),
      ]);
      _sessionBinding?.ensureCurrent();
      return result;
    } catch (error) {
      scope.cancel(error);
      rethrow;
    } finally {
      deadline.stop();
    }
  }
}
