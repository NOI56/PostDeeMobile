import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../../core/network/postdee_api_client.dart';
import '../shared/post_thumbnail_store.dart';
import 'calendar_legacy_cover_frame.dart';

typedef _CoverKey = ({
  String postId,
  String coverKey,
  String videoKey,
  int? frameTimeMs,
});

typedef CalendarLegacyCoverFrameLoader = Future<Uint8List?> Function(
  Uri videoUrl, {
  required int frameTimeMs,
  required bool Function() isCurrent,
});

class CalendarCoverPreview {
  const CalendarCoverPreview.image(this.imageUrl) : frameBytes = null;
  const CalendarCoverPreview.frame(this.frameBytes) : imageUrl = null;

  final Uri? imageUrl;
  final Uint8List? frameBytes;
}

/// Keeps selected covers and legacy saved-frame images for this view/session.
/// Legacy sampling shares the read limit and never creates a video player.
///
/// With an enabled [PostThumbnailStore], a post's still saved on the phone
/// is shown instead (see [peek]), without asking the server for the post;
/// a missing still is made once from the server still, the cover or the
/// clip, in that order, and kept.
class CalendarCoverPreviewCache {
  CalendarCoverPreviewCache({
    required Future<PostSummaryResult?> Function(String) loadPost,
    required bool Function() isCurrent,
    CalendarLegacyCoverFrameLoader? extractFrame,
    int maxConcurrent = 3,
    PostThumbnailStore? thumbnails,
  })  : _loadPost = loadPost,
        _isCurrent = isCurrent,
        _extractFrame = extractFrame ?? FfmpegCalendarLegacyCoverFrame().call,
        _thumbnails = thumbnails ?? PostThumbnailStore.instance,
        _maxConcurrent = maxConcurrent {
    if (maxConcurrent < 1) {
      throw ArgumentError.value(
          maxConcurrent, 'maxConcurrent', 'Must be positive');
    }
  }

  final Future<PostSummaryResult?> Function(String) _loadPost;
  final bool Function() _isCurrent;
  final CalendarLegacyCoverFrameLoader _extractFrame;
  final PostThumbnailStore _thumbnails;
  final int _maxConcurrent;
  final _entries = <_CoverKey, _CoverEntry>{};
  final _pending = Queue<_CoverEntry>();
  int _running = 0;
  bool _disposed = false;
  bool _drainScheduled = false;

  bool get _canLoad => !_disposed && _isCurrent();

  static String? _stillKeyOf(_CoverKey key) => PostThumbnailKeys.forPost(
        videoS3Key: key.videoKey,
        coverImageS3Key: key.coverKey,
        frameTimeMs: key.frameTimeMs,
      );

  /// The post's saved still if it is in memory now, so its tile draws in
  /// its first frame.
  Uint8List? peek(PostSummaryResult post) {
    if (!_canLoad || !_thumbnails.isEnabled) return null;
    final stillKey = PostThumbnailKeys.forPost(
      videoS3Key: post.videoS3Key,
      coverImageS3Key: post.coverImageS3Key,
      frameTimeMs: post.coverFrameTimeMs,
    );
    return stillKey == null ? null : _thumbnails.peek(stillKey);
  }

  Future<CalendarCoverPreview?> load(PostSummaryResult post) {
    if (!_canLoad) {
      _discardAll();
      return Future.value();
    }
    if (post.id.trim().isEmpty) {
      return Future.value();
    }

    final key = (
      postId: post.id,
      coverKey: post.coverImageS3Key?.trim() ?? '',
      videoKey: post.videoS3Key,
      frameTimeMs: post.coverFrameTimeMs,
    );
    for (final entry in _entries.values.toList()) {
      if (entry.key.postId == key.postId && entry.key != key) {
        _discard(entry);
      }
    }

    final providedUrl = _pictureOf(post);
    final existing = _entries[key];
    // A saved still is read (or made from the cover) in the queue below.
    final useStill = _thumbnails.isEnabled && _stillKeyOf(key) != null;
    if (providedUrl != null && !useStill) {
      if (existing != null && existing.providedUrl == providedUrl) {
        return existing.result.future;
      }
      if (existing != null) {
        _discard(existing);
      }
      final entry = _CoverEntry(key, providedUrl: providedUrl);
      _entries[key] = entry;
      entry.complete(CalendarCoverPreview.image(providedUrl));
      return entry.result.future;
    }

    // Older posts may have no cover metadata; use their owned clip's first frame.
    if (key.coverKey.isEmpty && key.videoKey.trim().isEmpty) {
      if (existing != null) {
        _discard(existing);
      }
      return Future.value();
    }
    // A saved still does not depend on the signed link, so a refreshed link
    // keeps the entry.
    if (existing != null) {
      return existing.result.future;
    }

    final entry = _CoverEntry(key, providedUrl: providedUrl);
    _entries[key] = entry;
    _pending.add(entry);
    _drain();
    return entry.result.future;
  }

  /// Evicted rows may load again when revisited. Queued work is not dispatched.
  void retain(Iterable<String> postIds) {
    if (!_canLoad) {
      _discardAll();
      return;
    }
    final retained = postIds.toSet();
    for (final entry in _entries.values.toList()) {
      if (!retained.contains(entry.key.postId)) {
        _discard(entry);
      }
    }
    _pending.removeWhere((entry) => entry.cancelled);
    _drain();
  }

  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _discardAll();
  }

  void _discard(_CoverEntry entry) {
    entry.cancelled = true;
    if (identical(_entries[entry.key], entry)) {
      _entries.remove(entry.key);
    }
    entry.complete(null);
  }

  void _discardAll() {
    for (final entry in _entries.values.toList()) {
      _discard(entry);
    }
    _pending.clear();
  }

  bool _ownsEntry(_CoverEntry entry) =>
      !entry.cancelled && identical(_entries[entry.key], entry);

  void _drain() {
    if (!_canLoad) {
      _discardAll();
      return;
    }
    while (_running < _maxConcurrent && _pending.isNotEmpty) {
      if (!_canLoad) {
        _discardAll();
        return;
      }
      final entry = _pending.removeFirst();
      if (!_ownsEntry(entry)) {
        continue;
      }
      _running++;
      unawaited(_read(entry));
    }
  }

  // Reads the saved still, or makes it from [source] and keeps it.
  Future<Uint8List?> _still(
    _CoverEntry entry,
    String stillKey,
    Uri source, {
    int? frameTimeMs,
  }) {
    bool isCurrent() => _canLoad && _ownsEntry(entry);
    return _thumbnails.obtain(
      stillKey,
      () => _thumbnails.maker.fromRemote(
        source,
        frameTimeMs: frameTimeMs,
        isCurrent: isCurrent,
      ),
      isCurrent: isCurrent,
    );
  }

  Future<void> _read(_CoverEntry entry) async {
    try {
      final stillKey = _thumbnails.isEnabled ? _stillKeyOf(entry.key) : null;
      if (stillKey != null) {
        final saved = await _thumbnails.read(stillKey);
        if (!_canLoad || !_ownsEntry(entry)) {
          _discard(entry);
          return;
        }
        if (saved != null) {
          entry.complete(CalendarCoverPreview.frame(saved));
          return;
        }
        final providedUrl = entry.providedUrl;
        if (providedUrl != null) {
          final bytes =
              await _still(entry, stillKey, providedUrl, frameTimeMs: 0);
          if (!_canLoad || !_ownsEntry(entry)) {
            _discard(entry);
            return;
          }
          entry.complete(bytes == null
              ? CalendarCoverPreview.image(providedUrl)
              : CalendarCoverPreview.frame(bytes));
          return;
        }
      }
      final post = await _loadPost(entry.key.postId);
      if (!_canLoad || !_ownsEntry(entry)) {
        _discard(entry);
        return;
      }
      if (post == null || post.id != entry.key.postId) {
        entry.complete(null);
        return;
      }
      final imageUrl = _pictureOf(post);
      if (imageUrl != null) {
        if (stillKey != null) {
          final bytes = await _still(entry, stillKey, imageUrl, frameTimeMs: 0);
          if (!_canLoad || !_ownsEntry(entry)) {
            _discard(entry);
            return;
          }
          if (bytes != null) {
            entry.complete(CalendarCoverPreview.frame(bytes));
            return;
          }
        }
        entry.complete(CalendarCoverPreview.image(imageUrl));
        return;
      }
      final videoUrl = _safeCover(post.videoUrl);
      final frame = entry.key.frameTimeMs ?? 0;
      if (entry.key.coverKey.isNotEmpty ||
          (post.coverImageS3Key?.trim().isNotEmpty ?? false) ||
          videoUrl == null) {
        entry.complete(null);
        return;
      }
      // The saved still uses the same frame as Home's tile.
      final bytes = stillKey != null
          ? await _still(entry, stillKey, videoUrl,
              frameTimeMs: entry.key.frameTimeMs)
          : await _extractFrame(
              videoUrl,
              frameTimeMs: post.coverFrameTimeMs ?? frame,
              isCurrent: () => _canLoad && _ownsEntry(entry),
            );
      if (!_canLoad || !_ownsEntry(entry)) {
        _discard(entry);
        return;
      }
      entry.complete(bytes == null || bytes.isEmpty
          ? null
          : CalendarCoverPreview.frame(bytes));
    } catch (_) {
      // Remember failures until explicit refresh or eviction, avoiding rebuild
      // retry loops. A cancelled owner/view never gets even the failed entry.
      if (_canLoad && _ownsEntry(entry)) {
        entry.complete(null);
      } else {
        _discard(entry);
      }
    } finally {
      _running--;
      if (!_canLoad) {
        _discardAll();
      } else if (!_drainScheduled) {
        _drainScheduled = true;
        scheduleMicrotask(() {
          _drainScheduled = false;
          _drain();
        });
      }
    }
  }

  // The post's small still kept on the server comes first: it stays after
  // the server deletes the clip and cover (7 days after the post finished).
  static Uri? _pictureOf(PostSummaryResult post) =>
      _safeCover(post.thumbnailUrl) ?? _safeCover(post.coverImageUrl);

  static Uri? _safeCover(Uri? url) => url != null &&
          (url.scheme == 'https' || url.scheme == 'http') &&
          url.host.isNotEmpty &&
          url.userInfo.isEmpty
      ? url
      : null;
}

class _CoverEntry {
  _CoverEntry(this.key, {this.providedUrl});

  final _CoverKey key;
  final Uri? providedUrl;
  final result = Completer<CalendarCoverPreview?>();
  bool cancelled = false;

  void complete(CalendarCoverPreview? value) {
    if (!result.isCompleted) {
      result.complete(value);
    }
  }
}
