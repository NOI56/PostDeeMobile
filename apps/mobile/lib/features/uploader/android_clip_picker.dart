import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'video_picker_service.dart';

/// A clip the member picked, shown at once while it is copied into the app.
///
/// [ready] completes with the copied file and its real size and length, or
/// fails with [ClipPreparationCancelled] after [cancel], or with the copy error.
class PendingPickedClip {
  PendingPickedClip({
    required this.name,
    this.sizeBytes,
    this.durationSeconds,
    required this.ready,
    this.thumbnailPath,
    ValueListenable<double?>? progress,
    VoidCallback? onCancel,
  })  : progress = progress ?? ValueNotifier<double?>(null),
        _onCancel = onCancel;

  /// A clip that is already in the app, such as from the iOS picker.
  factory PendingPickedClip.ready(PickedVideoFile video) => PendingPickedClip(
        name: video.name,
        sizeBytes: video.sizeBytes,
        durationSeconds: video.durationSeconds,
        ready: Future.value(video),
        progress: ValueNotifier<double?>(1),
      );

  final String name;
  final int? sizeBytes;
  final double? durationSeconds;

  /// Share of the clip copied so far, from 0 to 1, or null while unknown.
  final ValueListenable<double?> progress;

  /// A still of the clip, when the phone can make one quickly.
  final Future<String?>? thumbnailPath;
  final Future<PickedVideoFile> ready;
  final VoidCallback? _onCancel;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _onCancel?.call();
  }
}

class ClipPreparationCancelled implements Exception {
  const ClipPreparationCancelled();

  @override
  String toString() => 'The clip preparation was cancelled';
}

typedef UploaderClipPicker = Future<PendingPickedClip?> Function();

/// Opens the Android photo picker through MainActivity's clip picker channel.
///
/// The picker answers as soon as the member taps a clip. The copy into the
/// app, which image_picker did before answering, runs afterwards with
/// progress, and FFprobe reads the copied file's real size and length.
class AndroidClipPicker {
  const AndroidClipPicker({
    VideoMetadataReader? readVideoDimensions,
    Duration metadataRetryDelay = const Duration(milliseconds: 200),
  })  : _readVideoDimensions = readVideoDimensions,
        _metadataRetryDelay = metadataRetryDelay;

  static const channelName = 'com.postdee.postdee_mobile/clip_picker';
  static const _channel = MethodChannel(channelName);
  static final _progressById = <String, ValueNotifier<double?>>{};
  static var _handlerInstalled = false;
  static var _copyCount = 0;

  final VideoMetadataReader? _readVideoDimensions;
  final Duration _metadataRetryDelay;

  Future<PendingPickedClip?> pick() async {
    _installProgressHandler();
    final picked =
        await _channel.invokeMapMethod<String, Object?>('pickVideo');
    if (picked == null) return null;
    final uri = picked['uri'] as String?;
    final name = (picked['name'] as String?)?.trim() ?? '';
    if (uri == null || uri.isEmpty || name.isEmpty) {
      throw PlatformException(
          code: 'read_failed', message: 'The picked clip has no name');
    }
    final sizeBytes = (picked['size'] as num?)?.toInt();
    final durationMs = (picked['durationMs'] as num?)?.toInt();
    final id = 'clip-${DateTime.now().microsecondsSinceEpoch}-${_copyCount++}';
    final progress = ValueNotifier<double?>(sizeBytes == null ? null : 0);
    _progressById[id] = progress;

    final ready = _copy(
      uri: uri,
      id: id,
      name: name,
      sizeBytes: sizeBytes,
      durationSeconds: durationMs == null ? null : durationMs / 1000,
    ).whenComplete(() => _progressById.remove(id));
    // The composer may drop the clip before the copy ends; a late failure
    // must not surface as an unhandled error.
    unawaited(ready.then<void>((_) {}, onError: (Object _) {}));

    return PendingPickedClip(
      name: name,
      sizeBytes: sizeBytes,
      durationSeconds: durationMs == null ? null : durationMs / 1000,
      progress: progress,
      thumbnailPath: _thumbnail(uri),
      ready: ready,
      onCancel: () => unawaited(_channel
          .invokeMethod<void>('cancelCopy', {'id': id})
          .catchError((Object _) {})),
    );
  }

  Future<PickedVideoFile> _copy({
    required String uri,
    required String id,
    required String name,
    required int? sizeBytes,
    required double? durationSeconds,
  }) async {
    final Map<String, Object?>? copied;
    try {
      copied = await _channel.invokeMapMethod<String, Object?>(
          'copyClip', {'uri': uri, 'id': id, 'name': name});
    } on PlatformException catch (error) {
      if (error.code == 'cancelled') throw const ClipPreparationCancelled();
      rethrow;
    }
    final path = copied?['path'] as String?;
    final copiedBytes = (copied?['size'] as num?)?.toInt();
    if (path == null || path.isEmpty || copiedBytes == null || copiedBytes < 1) {
      throw PlatformException(
          code: 'copy_failed', message: 'The copied clip is missing');
    }
    final dimensions = await readVideoMetadataWithRetry(
      path,
      readVideoDimensions:
          _readVideoDimensions ?? const FfmpegVideoMetadataReader().call,
      retryDelay: _metadataRetryDelay,
    );
    return PickedVideoFile(
      name: name,
      path: path,
      sizeBytes: copiedBytes,
      width: dimensions?.width,
      height: dimensions?.height,
      durationSeconds: dimensions?.durationSeconds ?? durationSeconds,
    );
  }

  Future<String?> _thumbnail(String uri) => _channel
      .invokeMethod<String>('thumbnail', {'uri': uri})
      .then<String?>((path) => path, onError: (Object _) => null);

  static void _installProgressHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'copyProgress') return null;
      final arguments = call.arguments;
      if (arguments is! Map) return null;
      final progress = _progressById[arguments['id']];
      final copied = (arguments['copied'] as num?)?.toDouble();
      final total = (arguments['total'] as num?)?.toDouble();
      if (progress == null || copied == null) return null;
      progress.value =
          total == null || total <= 0 ? null : (copied / total).clamp(0, 1);
      return null;
    });
  }

  @visibleForTesting
  static void resetForTest() {
    _handlerInstalled = false;
    _progressById.clear();
  }
}
