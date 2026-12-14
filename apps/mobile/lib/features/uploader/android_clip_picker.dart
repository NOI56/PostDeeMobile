import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import 'clip_gallery/clip_gallery_screen.dart';
import 'clip_gallery/clip_gallery_source.dart';
import 'played_video_stream.dart' show PlayedVideoCopyRunner;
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
    this.source = PickedClipSource.phone,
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

  /// Where the clip was kept. An online clip is downloaded during the copy,
  /// so its wait depends on the internet connection.
  final PickedClipSource source;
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

/// Where a picked clip was kept before it was copied into the app.
enum PickedClipSource {
  /// On the phone, or a place this code cannot tell apart from it.
  phone,

  /// Only online in Google Photos: the copy downloads it.
  googlePhotos,

  /// Only online with another storage app: the copy downloads it.
  online,
}

/// The Android photo picker's own provider for clips on the phone.
const _localPickerProvider = 'com.android.providers.media.photopicker';

/// Google Photos' providers start with its package name.
const _googlePhotosPackage = 'com.google.android.apps.photos';

/// Reads where a clip lives from the link the Android photo picker gives:
/// `content://media/picker/<user>/<provider>/media/<id>` (or
/// `picker_get_content`), where `<provider>` is the photo picker itself for a
/// clip on the phone and the cloud storage app for a clip kept only online.
/// Any other link says [PickedClipSource.phone], so the app never claims a
/// download it cannot see.
PickedClipSource pickedClipSourceFromUri(String uri) {
  final parsed = Uri.tryParse(uri);
  if (parsed == null || parsed.scheme != 'content' || parsed.host != 'media') {
    return PickedClipSource.phone;
  }
  final segments = parsed.pathSegments;
  if (segments.length < 3 ||
      (segments[0] != 'picker' && segments[0] != 'picker_get_content')) {
    return PickedClipSource.phone;
  }
  // A provider of another phone user is written "<user>@<provider>".
  final provider = segments[2].substring(segments[2].indexOf('@') + 1);
  if (provider.isEmpty || provider == _localPickerProvider) {
    return PickedClipSource.phone;
  }
  return provider == _googlePhotosPackage ||
          provider.startsWith('$_googlePhotosPackage.')
      ? PickedClipSource.googlePhotos
      : PickedClipSource.online;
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
    PlayedVideoCopyRunner? copyPlayedVideo,
  })  : _readVideoDimensions = readVideoDimensions,
        _metadataRetryDelay = metadataRetryDelay,
        _copyPlayedVideo = copyPlayedVideo;

  static const channelName = 'com.postdee.postdee_mobile/clip_picker';
  static const _channel = MethodChannel(channelName);
  static final _progressById = <String, ValueNotifier<double?>>{};
  static var _handlerInstalled = false;
  static var _copyCount = 0;

  final VideoMetadataReader? _readVideoDimensions;
  final Duration _metadataRetryDelay;

  /// Copies a clip holding more than one video down to the one it plays
  /// ([keepPlayedVideoOnly]); FFmpeg when null.
  final PlayedVideoCopyRunner? _copyPlayedVideo;

  Future<PendingPickedClip?> pick() async {
    _installProgressHandler();
    final picked = await _channel.invokeMapMethod<String, Object?>('pickVideo');
    if (picked == null) return null;
    final uri = picked['uri'] as String?;
    final name = (picked['name'] as String?)?.trim() ?? '';
    if (uri == null || uri.isEmpty || name.isEmpty) {
      throw PlatformException(
          code: 'read_failed', message: 'The picked clip has no name');
    }
    return _prepare(
      uri: uri,
      name: name,
      sizeBytes: (picked['size'] as num?)?.toInt(),
      durationMs: (picked['durationMs'] as num?)?.toInt(),
    );
  }

  /// Opens PostDee's own grid of the phone's videos when this build can
  /// list them (owner request 2026-12-13), else the phone's own picker. The
  /// grid's "pick from elsewhere" also opens the phone's picker.
  Future<PendingPickedClip?> pickWithGallery(
    BuildContext context, {
    ClipGallerySource gallery = const MethodChannelClipGallerySource(),
  }) async {
    var available = false;
    try {
      available = await gallery.isAvailable();
    } catch (_) {
      // An older native side: keep the phone's picker.
    }
    if (!available || !context.mounted) return pick();
    final chosen = await ClipGalleryScreen.open(context, source: gallery);
    switch (chosen) {
      case null:
        return null;
      case ClipGalleryUseSystemPicker():
        return pick();
      case ClipGalleryPicked(:final item):
        _installProgressHandler();
        return _prepare(
          uri: item.uri,
          name: item.name.isEmpty ? 'video.mp4' : item.name,
          sizeBytes: item.sizeBytes,
          durationMs: item.durationMs,
        );
    }
  }

  PendingPickedClip _prepare({
    required String uri,
    required String name,
    required int? sizeBytes,
    required int? durationMs,
  }) {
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
      source: pickedClipSourceFromUri(uri),
      ready: ready,
      onCancel: () => unawaited(_channel.invokeMethod<void>(
          'cancelCopy', {'id': id}).catchError((Object _) {})),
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
    if (path == null ||
        path.isEmpty ||
        copiedBytes == null ||
        copiedBytes < 1) {
      throw PlatformException(
          code: 'copy_failed', message: 'The copied clip is missing');
    }
    final dimensions = await readVideoMetadataWithRetry(
      path,
      readVideoDimensions:
          _readVideoDimensions ?? const FfmpegVideoMetadataReader().call,
      retryDelay: _metadataRetryDelay,
    );
    return keepPlayedVideoOnly(
      PickedVideoFile(
        name: name,
        path: path,
        sizeBytes: copiedBytes,
        width: dimensions?.width,
        height: dimensions?.height,
        durationSeconds: dimensions?.durationSeconds ?? durationSeconds,
      ),
      dimensions,
      runCopy: _copyPlayedVideo,
      // [path] is this picker's own copy of the clip.
      deletePicked: true,
    );
  }

  Future<String?> _thumbnail(String uri) =>
      _channel.invokeMethod<String>('thumbnail', {'uri': uri}).then<String?>(
          (path) => path,
          onError: (Object _) => null);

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
