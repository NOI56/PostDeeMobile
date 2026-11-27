import 'dart:math' as math;

import 'package:clock/clock.dart';

import 'publish_flow_screen.dart';

/// Where the publishing screen's main bar stands at each stage, from 0 to 1.
///
/// The bar never moves back. The checks take the first tenth. The renders
/// made on the phone (watermark, trimmed cuts, each destination's file)
/// share [rendersStart]-[rendersEnd] evenly by how many this post needs
/// (see [PublishRenderBudget]). The upload moves [uploadStart]-[uploadEnd]
/// by the bytes of every video file actually sent, each weighted by its size
/// (see [PublishUploadMeter]). The cover, the post request and the final
/// save take the rest. A post whose files were uploaded earlier jumps from
/// the checks to the post request.
abstract final class PublishProgressBudget {
  /// The publishing screen opens at this value, so nothing reports less.
  static const preparing = 0.05;
  static const checkingAvailability = 0.07;
  static const checkingPlan = 0.09;
  static const rendersStart = 0.10;
  static const rendersEnd = 0.45;
  static const uploadStart = 0.45;
  static const uploadEnd = 0.88;
  static const uploadingCover = 0.90;
  static const creatingPost = 0.93;
  static const finalizing = 0.97;
}

/// One render's part of the main bar: from [start] over [span].
typedef PublishRenderSlice = ({double start, double span});

/// Hands out the main bar's render share, one slice per render.
///
/// A send announces its renders with [expect] as soon as it knows them. A
/// source whose files are not planned yet is announced as one render and
/// [adjust]ed once its real count is known. Each [next] render gets an even
/// part of what is left for the renders still expected, so the share is
/// never used up early and the bar never moves back. A render nobody
/// announced takes half of what is left.
class PublishRenderBudget {
  PublishRenderBudget({
    this.start = PublishProgressBudget.rendersStart,
    this.end = PublishProgressBudget.rendersEnd,
  }) : _cursor = start;

  final double start;
  final double end;
  double _cursor;
  int _expected = 0;

  /// Renders announced and not started yet.
  int get expected => _expected;

  /// Where the next render starts.
  double get cursor => _cursor;

  /// Announces [count] more renders.
  void expect(int count) {
    if (count > 0) _expected += count;
  }

  /// Changes the renders still expected by [delta] (a placeholder becoming
  /// its real count, or none).
  void adjust(int delta) => _expected = math.max(0, _expected + delta);

  /// The slice of the render starting now.
  PublishRenderSlice next() {
    final left = math.max(0.0, end - _cursor);
    final span = _expected > 0 ? left / _expected : left / 2;
    final slice = (start: _cursor, span: span);
    _cursor += span;
    if (_expected > 0) _expected -= 1;
    return slice;
  }
}

/// Shows one upload update: [stage] is [PublishFlowStage.retryingUpload]
/// while a retry note is showing, else [PublishFlowStage.uploadingVideo].
typedef PublishUploadReport = void Function(
    PublishFlowStage stage, double fraction, String detail);

/// Moves the main bar through the upload share by the bytes actually sent,
/// across every video file of a send, each weighted by its size, and writes
/// the line under the stage title ("อัปโหลดแล้ว 120 MB จาก 300 MB").
///
/// Updates are throttled: at most one per [minInterval], and only when the
/// percent or the line changes. The start and end of each file, and every
/// retry, show at once. When a part is sent again its bytes are taken back,
/// so the line shows the real count while the bar holds where it was.
class PublishUploadMeter {
  PublishUploadMeter({
    required Iterable<int> fileBytes,
    required this.report,
    this.start = PublishProgressBudget.uploadStart,
    this.end = PublishProgressBudget.uploadEnd,
    this.minInterval = const Duration(milliseconds: 250),
    this.retryNoteMinimum = const Duration(seconds: 3),
    DateTime Function()? now,
  })  : totalBytes = fileBytes.fold(0, (sum, bytes) => sum + math.max(0, bytes)),
        _now = now ?? clock.now;

  /// Every video file of the send together.
  final int totalBytes;
  final PublishUploadReport report;
  final double start;
  final double end;
  final Duration minInterval;

  /// A retry note stays at least this long, so it can be read.
  final Duration retryNoteMinimum;
  final DateTime Function() _now;

  int _doneBytes = 0;
  int _fileBytes = 0;
  int _sentBytes = 0;
  // The most bytes the current file reached before something was sent again.
  int _highWater = 0;
  String? _note;
  DateTime? _noteSince;
  DateTime? _lastAt;
  int _lastPercent = -1;
  String? _lastDetail;

  /// The bar's value: the most that was sent so far. Bytes taken back for a
  /// retry hold it until the retry passes them.
  double get fraction => _furthest;
  late double _furthest = start;

  double get _sentFraction => totalBytes <= 0
      ? start
      : start +
          (end - start) *
              math.min(1.0, (_doneBytes + _sentBytes) / totalBytes);

  /// The next file, of [sizeBytes], starts.
  void beginFile(int sizeBytes) {
    _fileBytes = math.max(0, sizeBytes);
    _sentBytes = 0;
    _highWater = 0;
    _clearNote();
    _show(force: true);
  }

  /// The upload's own count for the current file. A count that goes back
  /// is a part sent again.
  void progress(int sentBytes, int fileTotalBytes) {
    final sent = sentBytes.clamp(0, _fileBytes).toInt();
    if (sent < _sentBytes) _highWater = math.max(_highWater, _sentBytes);
    _sentBytes = sent;
    final since = _noteSince;
    if (_note != null &&
        _sentBytes > _highWater &&
        since != null &&
        _now().difference(since) >= retryNoteMinimum) {
      _clearNote();
    }
    _show();
  }

  /// Part [partNumber] of the current file is sent again, [attempt] of
  /// [maxAttempts].
  void retryPart(int partNumber, int attempt, int maxAttempts) {
    _highWater = math.max(_highWater, _sentBytes);
    _setNote(publishUploadRetryNote(attempt, maxAttempts));
    _show(force: true);
  }

  /// The whole current file is sent again with a new upload link.
  void restartFile() {
    _highWater = math.max(_highWater, _sentBytes);
    _sentBytes = 0;
    _setNote(publishUploadLinkExpiredNote);
    _show(force: true);
  }

  /// The current file is uploaded.
  void endFile() {
    _doneBytes += _fileBytes;
    _fileBytes = 0;
    _sentBytes = 0;
    _highWater = 0;
    _clearNote();
    _show(force: true);
  }

  void _setNote(String note) {
    _note = note;
    _noteSince = _now();
  }

  void _clearNote() {
    _note = null;
    _noteSince = null;
  }

  void _show({bool force = false}) {
    final now = _now();
    _furthest = math.max(_furthest, _sentFraction);
    final value = _furthest;
    final percent = (value * 100).floor();
    final note = _note;
    final bytes =
        publishUploadedBytesLine(_doneBytes + _sentBytes, totalBytes);
    final detail = note == null ? bytes : '$bytes · $note';
    final last = _lastAt;
    if (!force) {
      if (percent == _lastPercent && detail == _lastDetail) return;
      if (last != null && now.difference(last) < minInterval) return;
    }
    _lastAt = now;
    _lastPercent = percent;
    _lastDetail = detail;
    report(
        note == null
            ? PublishFlowStage.uploadingVideo
            : PublishFlowStage.retryingUpload,
        value,
        detail);
  }
}

/// "อัปโหลดแล้ว 120 MB จาก 300 MB": both sizes in the unit that suits
/// [totalBytes], rounded down, so the line reads full only when it is.
String publishUploadedBytesLine(int sentBytes, int totalBytes) {
  const kib = 1024;
  const mib = 1024 * kib;
  final total = math.max(0, totalBytes);
  final sent = sentBytes.clamp(0, total).toInt();
  final (divisor, unit, decimals) = total >= 10 * mib
      ? (mib, 'MB', 0)
      : total >= mib
          ? (mib, 'MB', 1)
          : (kib, 'KB', 1);
  String format(int bytes) {
    final scale = math.pow(10, decimals).toInt();
    final value = (bytes * scale ~/ divisor) / scale;
    return value.toStringAsFixed(decimals);
  }

  return 'อัปโหลดแล้ว ${format(sent)} $unit จาก ${format(total)} $unit';
}

/// A part is sent again after a dropped connection: "(ครั้งที่ 2 จาก 3)".
String publishUploadRetryNote(int attempt, int maxAttempts) =>
    'สัญญาณไม่เสถียร กำลังส่งใหม่ (ครั้งที่ $attempt จาก $maxAttempts)';

/// The whole file is sent again because its upload link expired.
const publishUploadLinkExpiredNote = 'ลิงก์อัปโหลดหมดอายุ กำลังลองใหม่...';
