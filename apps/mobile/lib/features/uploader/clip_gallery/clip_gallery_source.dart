import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether PostDee may list the videos on the phone.
enum ClipGalleryAccess {
  /// Every video on the phone.
  full,

  /// Only the videos the member chose in the system prompt (Android 14+).
  limited,

  /// Not asked yet, or refused once: asking again shows the system prompt.
  notGranted,

  /// Refused for good: only the phone's settings can allow it now.
  blocked,
}

/// One album (a folder of videos on the phone, such as Camera).
@immutable
class ClipGalleryAlbum {
  const ClipGalleryAlbum({
    required this.id,
    required this.name,
    required this.count,
  });

  final String id;
  final String name;
  final int count;
}

/// One video on the phone, as the gallery lists it.
@immutable
class ClipGalleryItem {
  const ClipGalleryItem({
    required this.uri,
    required this.name,
    this.sizeBytes,
    this.durationMs,
  });

  final String uri;
  final String name;
  final int? sizeBytes;
  final int? durationMs;
}

/// What the gallery hands back when it closes.
@immutable
sealed class ClipGalleryResult {
  const ClipGalleryResult();
}

/// The member chose this clip.
final class ClipGalleryPicked extends ClipGalleryResult {
  const ClipGalleryPicked(this.item);

  final ClipGalleryItem item;
}

/// The member asked for the phone's own picker instead.
final class ClipGalleryUseSystemPicker extends ClipGalleryResult {
  const ClipGalleryUseSystemPicker();
}

/// Where the gallery reads the phone's videos from.
abstract class ClipGallerySource {
  const ClipGallerySource();

  /// False when this build cannot list the phone's videos (the permission
  /// is not in its manifest), so the app keeps the phone's own picker.
  Future<bool> isAvailable();

  Future<ClipGalleryAccess> access();

  /// Shows the system prompt and answers what the member allowed. With
  /// limited access it lets the member choose more videos.
  Future<ClipGalleryAccess> requestAccess();

  /// Opens this app's page in the phone's settings.
  Future<void> openSettings();

  /// Albums that hold at least one video, largest first.
  Future<List<ClipGalleryAlbum>> albums();

  /// Videos newest first, from [albumId] or from every album when null.
  Future<List<ClipGalleryItem>> videos({
    String? albumId,
    required int offset,
    required int limit,
  });

  /// A small still of [item] as a file path, or null when none can be made.
  Future<String?> thumbnail(ClipGalleryItem item);
}

/// Reads the phone's videos through MainActivity's clip picker channel
/// (`ClipGallery.kt`).
class MethodChannelClipGallerySource extends ClipGallerySource {
  const MethodChannelClipGallerySource();

  static const _channel =
      MethodChannel('com.postdee.postdee_mobile/clip_picker');

  @override
  Future<bool> isAvailable() async =>
      await _channel.invokeMethod<bool>('galleryAvailable') ?? false;

  @override
  Future<ClipGalleryAccess> access() async =>
      _accessFrom(await _channel.invokeMethod<String>('galleryAccess'));

  @override
  Future<ClipGalleryAccess> requestAccess() async =>
      _accessFrom(await _channel.invokeMethod<String>('requestGalleryAccess'));

  @override
  Future<void> openSettings() => _channel.invokeMethod<void>('openAppSettings');

  @override
  Future<List<ClipGalleryAlbum>> albums() async {
    final rows =
        await _channel.invokeListMethod<Map<Object?, Object?>>('galleryAlbums');
    return [
      for (final row in rows ?? const <Map<Object?, Object?>>[])
        if (row['id'] case final String id)
          ClipGalleryAlbum(
            id: id,
            name: (row['name'] as String?)?.trim() ?? '',
            count: (row['count'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  @override
  Future<List<ClipGalleryItem>> videos({
    String? albumId,
    required int offset,
    required int limit,
  }) async {
    final rows = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'galleryVideos',
        {'albumId': albumId, 'offset': offset, 'limit': limit});
    return [
      for (final row in rows ?? const <Map<Object?, Object?>>[])
        if (row['uri'] case final String uri)
          ClipGalleryItem(
            uri: uri,
            name: (row['name'] as String?)?.trim() ?? '',
            sizeBytes: (row['size'] as num?)?.toInt(),
            durationMs: (row['durationMs'] as num?)?.toInt(),
          ),
    ];
  }

  @override
  Future<String?> thumbnail(ClipGalleryItem item) =>
      _channel.invokeMethod<String>('galleryThumbnail', {'uri': item.uri}).then<
          String?>((path) => path, onError: (Object _) => null);

  static ClipGalleryAccess _accessFrom(String? value) => switch (value) {
        'full' => ClipGalleryAccess.full,
        'limited' => ClipGalleryAccess.limited,
        'blocked' => ClipGalleryAccess.blocked,
        _ => ClipGalleryAccess.notGranted,
      };
}
