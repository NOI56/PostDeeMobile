import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/calendar/calendar_cover_preview_cache.dart';

import 'support/post_thumbnail_fakes.dart';

PostSummaryResult _post(
  String id, {
  String? coverKey,
  Uri? coverUrl,
  Uri? videoUrl,
  int? frameTimeMs,
}) =>
    PostSummaryResult(
      id: id,
      caption: 'ภาพปกที่เลือก',
      videoS3Key: 'uploads/owner/$id/video.mp4',
      coverImageS3Key: coverKey,
      coverImageUrl: coverUrl,
      videoUrl: videoUrl,
      coverFrameTimeMs: frameTimeMs,
      platforms: const ['TIKTOK'],
      status: 'PUBLISHED',
      createdAt: DateTime.utc(2026, 10, 21),
    );

Matcher _hasFrame() => isA<CalendarCoverPreview>()
    .having((preview) => preview.frameBytes, 'frameBytes', tinyStill);

void main() {
  test('a saved still is shown without asking the server for the post',
      () async {
    final storage = MemoryPostThumbnailStorage()
      ..files['owner-a|video:uploads/owner/one/video.mp4@auto'] = tinyStill;
    final maker = FakePostThumbnailMaker();
    var reads = 0;
    final cache = CalendarCoverPreviewCache(
      loadPost: (_) async {
        reads++;
        return null;
      },
      isCurrent: () => true,
      thumbnails: enabledThumbnailStore(storage: storage, maker: maker),
    );
    addTearDown(cache.dispose);

    expect(await cache.load(_post('one')), _hasFrame());
    expect(cache.peek(_post('one')), tinyStill);
    expect(reads, 0);
    expect(maker.remote, isEmpty);
  });

  test('a missing still is made once from the clip and kept', () async {
    final storage = MemoryPostThumbnailStorage();
    final maker = FakePostThumbnailMaker();
    final videoUrl = Uri.https('private-media.test', '/two/video.mp4');
    var reads = 0;
    final cache = CalendarCoverPreviewCache(
      loadPost: (id) async {
        reads++;
        return _post(id, videoUrl: videoUrl, frameTimeMs: 3000);
      },
      isCurrent: () => true,
      extractFrame: (url, {required frameTimeMs, required isCurrent}) =>
          throw StateError('the saved still replaces this'),
      thumbnails: enabledThumbnailStore(storage: storage, maker: maker),
    );
    addTearDown(cache.dispose);

    expect(await cache.load(_post('two', frameTimeMs: 3000)), _hasFrame());
    expect(maker.remote, [(videoUrl, 3000)]);
    expect(
        storage.files.keys, ['owner-a|video:uploads/owner/two/video.mp4@3000']);

    final again = CalendarCoverPreviewCache(
      loadPost: (_) async {
        reads++;
        return null;
      },
      isCurrent: () => true,
      thumbnails: enabledThumbnailStore(storage: storage, maker: maker),
    );
    addTearDown(again.dispose);
    expect(await again.load(_post('two', frameTimeMs: 3000)), _hasFrame());
    expect(reads, 1);
    expect(maker.remote, hasLength(1));
  });

  test('a listed cover is read once into a still', () async {
    final maker = FakePostThumbnailMaker();
    final coverUrl = Uri.https('private-media.test', '/three/cover.jpg');
    var reads = 0;
    final cache = CalendarCoverPreviewCache(
      loadPost: (_) async {
        reads++;
        return null;
      },
      isCurrent: () => true,
      thumbnails: enabledThumbnailStore(maker: maker),
    );
    addTearDown(cache.dispose);

    expect(
        await cache.load(_post('three',
            coverKey: 'uploads/owner/three/cover.jpg', coverUrl: coverUrl)),
        _hasFrame());
    expect(maker.remote, [(coverUrl, 0)]);
    expect(reads, 0);
  });

  test('a cover that cannot be read still shows the cover link', () async {
    final maker = FakePostThumbnailMaker()..result = null;
    final coverUrl = Uri.https('private-media.test', '/four/cover.jpg');
    final cache = CalendarCoverPreviewCache(
      loadPost: (_) async => null,
      isCurrent: () => true,
      thumbnails: enabledThumbnailStore(maker: maker),
    );
    addTearDown(cache.dispose);

    final preview = await cache.load(_post('four',
        coverKey: 'uploads/owner/four/cover.jpg', coverUrl: coverUrl));
    expect(preview?.imageUrl, coverUrl);
    expect(preview?.frameBytes, isNull);
  });
}
