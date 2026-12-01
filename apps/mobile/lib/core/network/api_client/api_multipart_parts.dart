part of '../postdee_api_client.dart';

/// How many parts of one multipart upload travel at once (2026-12-02). One
/// request rarely fills a phone's uplink, and each part's signing request
/// then overlaps the other parts' bytes. Kept small so a weak connection is
/// not split too thin and a failed part costs little.
const multipartPartConcurrency = 3;

/// Sends parts 1 to [partCount], at most [concurrency] at a time and always
/// the lowest part not yet started next, and returns them in part order.
///
/// [isCancelled] is read before each part starts; a cancel there fails with
/// [UploadCancelledException]. The first failure stops the rest: no part
/// starts after it and [watch] is fired, so parts on their way are closed at
/// once instead of finishing or retrying. Once every part has settled, that
/// first failure is rethrown, so a part closed only because of it never
/// hides the real reason.
Future<List<_CompletedMultipartPart>> _sendMultipartParts({
  required int partCount,
  required _UploadCancelWatch watch,
  required bool Function() isCancelled,
  required Future<_CompletedMultipartPart> Function(int partNumber) send,
  int concurrency = multipartPartConcurrency,
}) async {
  final completed = <_CompletedMultipartPart>[];
  var nextPart = 1;
  Object? failure;
  StackTrace? failureStackTrace;

  void fail(Object error, StackTrace stackTrace) {
    if (failure != null) return;
    failure = error;
    failureStackTrace = stackTrace;
    watch.fire();
  }

  Future<void> sendInTurn() async {
    while (failure == null && nextPart <= partCount) {
      if (isCancelled()) {
        fail(const UploadCancelledException(), StackTrace.current);
        return;
      }
      final partNumber = nextPart++;
      try {
        completed.add(await send(partNumber));
      } catch (error, stackTrace) {
        fail(error, stackTrace);
        return;
      }
    }
  }

  final lanes = concurrency < partCount ? concurrency : partCount;
  await Future.wait([for (var lane = 0; lane < lanes; lane += 1) sendInTurn()]);
  final error = failure;
  if (error != null) Error.throwWithStackTrace(error, failureStackTrace!);
  return completed..sort((a, b) => a.partNumber.compareTo(b.partNumber));
}

/// The bytes of one multipart upload handed to the network so far: each
/// part's own count summed, a stored part counting whole. A part sent again
/// starts its count over, so the total goes back by that attempt's bytes.
class _MultipartProgress {
  _MultipartProgress(this._report);

  final void Function(int sentBytes) _report;
  final _partBytes = <int, int>{};
  int? _reported;

  /// Reports zero before any part starts.
  void start() => _emit(0);

  /// [bytes] of [partNumber] are on their way (zero when it is sent again).
  /// Always reported, as each chunk moves the count.
  void part(int partNumber, int bytes) {
    _partBytes[partNumber] = bytes;
    _emit(_total());
  }

  /// [partNumber] is stored whole. Its end shows even when its bytes were
  /// never counted on their way; an unchanged total is not repeated.
  void stored(int partNumber, int bytes) {
    _partBytes[partNumber] = bytes;
    final total = _total();
    if (total != _reported) _emit(total);
  }

  int _total() {
    var total = 0;
    for (final partTotal in _partBytes.values) {
      total += partTotal;
    }
    return total;
  }

  void _emit(int total) {
    _reported = total;
    _report(total);
  }
}
