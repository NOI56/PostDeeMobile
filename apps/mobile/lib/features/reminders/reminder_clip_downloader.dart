import 'dart:async';
import 'dart:io';

import '../uploader/device_storage_full.dart';
import 'reminder_share_channel.dart';

/// Reports a download's progress: 0-1, or null while the size is unknown.
typedef ReminderClipProgress = void Function(double? progress);

/// The clip could not be downloaded; [expired] when its link no longer
/// works (the screen then reads the reminders again for a fresh one).
class ReminderClipDownloadException implements Exception {
  const ReminderClipDownloadException(
      {this.expired = false, this.storageFull = false});

  final bool expired;

  /// The phone ran out of space, so another try alone cannot help.
  final bool storageFull;

  @override
  String toString() => 'ReminderClipDownloadException(expired: $expired)';
}

/// Brings a reminder post's clip onto the phone so it can be handed to the
/// Instagram or Facebook app (reminder channels, 2026-12-16).
abstract class ReminderClipDownloader {
  /// Downloads [url] into a new folder of [reminderClipsRoot] as
  /// [fileName]. Throws [ReminderClipDownloadException]; a download that
  /// fails leaves nothing behind.
  Future<File> download(
    Uri url, {
    required String fileName,
    ReminderClipProgress? onProgress,
  });

  /// Removes [clip] and its folder once its reminder is finished.
  Future<void> delete(File clip);
}

/// [ReminderClipDownloader] over HTTPS into the folder the share provider
/// exposes ([createReminderClipDirectory]).
class HttpReminderClipDownloader implements ReminderClipDownloader {
  HttpReminderClipDownloader({
    HttpClient Function()? createClient,
    Future<Directory> Function()? createDirectory,
    this.idleTimeout = const Duration(seconds: 30),
  })  : _createClient = createClient ?? HttpClient.new,
        _createDirectory = createDirectory ?? createReminderClipDirectory;

  final HttpClient Function() _createClient;
  final Future<Directory> Function() _createDirectory;

  /// The longest wait for the next piece of the file.
  final Duration idleTimeout;

  @override
  Future<File> download(
    Uri url, {
    required String fileName,
    ReminderClipProgress? onProgress,
  }) async {
    if (url.scheme != 'https') throw const ReminderClipDownloadException();
    final client = _createClient()..connectionTimeout = idleTimeout;
    Directory? folder;
    IOSink? sink;
    try {
      final request = await client.getUrl(url).timeout(idleTimeout);
      final response = await request.close().timeout(idleTimeout);
      if (response.statusCode != HttpStatus.ok) {
        // Drain so the connection closes cleanly.
        unawaited(response.drain<void>().catchError((_) {}));
        throw ReminderClipDownloadException(
            expired: response.statusCode == HttpStatus.forbidden ||
                response.statusCode == HttpStatus.notFound ||
                response.statusCode == HttpStatus.gone);
      }
      folder = await _createDirectory();
      final file = File('${folder.path}${Platform.pathSeparator}'
          '${_safeFileName(fileName)}');
      sink = file.openWrite();
      final total = response.contentLength;
      var received = 0;
      onProgress?.call(total > 0 ? 0 : null);
      // addStream reports a failed write (a full phone); after a failed
      // `add`, `flush` never ends and the screen stayed at 100%.
      await sink.addStream(response.timeout(idleTimeout).map((chunk) {
        received += chunk.length;
        if (total > 0) onProgress?.call((received / total).clamp(0.0, 1.0));
        return chunk;
      }));
      await sink.flush();
      await sink.close();
      sink = null;
      if (received == 0 || (total > 0 && received != total)) {
        throw const ReminderClipDownloadException();
      }
      onProgress?.call(1);
      return file;
    } on ReminderClipDownloadException {
      await _discard(sink, folder);
      rethrow;
    } catch (error) {
      await _discard(sink, folder);
      throw ReminderClipDownloadException(
          storageFull: isDeviceStorageFull(error));
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> delete(File clip) async {
    try {
      final folder = clip.parent;
      // Only a download folder of reminderClipsFolder is removed whole.
      if (folder.parent.path.endsWith(reminderClipsFolder)) {
        await folder.delete(recursive: true);
      } else if (await clip.exists()) {
        await clip.delete();
      }
    } catch (_) {
      // Left for the 8-day cleanup in createReminderClipDirectory.
    }
  }

  Future<void> _discard(IOSink? sink, Directory? folder) async {
    try {
      await sink?.close();
    } catch (_) {}
    try {
      await folder?.delete(recursive: true);
    } catch (_) {}
  }

  /// Letters, digits, dot, dash and underscore only; never a path.
  static String _safeFileName(String name) {
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return safe.isEmpty || safe.startsWith('.') ? 'postdee_clip.mp4' : safe;
  }
}
