import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_copy_posts.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/calendar/calendar_cover_preview_cache.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/shared/post_thumbnail_store.dart';
import 'package:postdee_mobile/features/shared/post_video_thumbnail.dart';
import 'package:video_player/video_player.dart';

import 'support/post_thumbnail_fakes.dart';

class _FrameController extends VideoPlayerController {
  _FrameController() : super.asset('fake-server-thumbnail.mp4');

  @override
  Future<void> initialize() async {
    value = const VideoPlayerValue(
      duration: Duration(seconds: 10),
      size: Size(1080, 1920),
      isInitialized: true,
    );
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seekTo(Duration position) async {}
}

const _postId = 'thumb-post';
const _videoKey = 'uploads/owner-a/clip/video.mp4';
final _thumbnailUrl =
    Uri.parse('https://media.test/uploads/owner-a/thumb/postdee-thumbnail.jpg');
final _coverUrl = Uri.parse('https://media.test/uploads/owner-a/cover.jpg');
final _videoUrl = Uri.parse('https://media.test/uploads/owner-a/clip.mp4');

Widget _tile({
  PostThumbnailStore? store,
  Uri? thumbnailUrl,
  Uri? coverUrl,
  Uri? videoUrl,
  List<Uri>? players,
}) =>
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 48,
          height: 48,
          child: PostVideoThumbnail(
            postId: _postId,
            thumbnailUrl: thumbnailUrl,
            coverUrl: coverUrl,
            videoUrl: videoUrl,
            frameTimeMs: null,
            isActive: true,
            createController: (url) {
              players?.add(url);
              return _FrameController();
            },
            keyPrefix: 'tile',
            thumbnailStore: store,
            stillKey: PostThumbnailKeys.forPost(videoS3Key: _videoKey),
          ),
        ),
      ),
    );

String? _networkUrlOf(WidgetTester tester, Finder finder) {
  final image = tester.widget<Image>(finder);
  final provider = image.image;
  final network = provider is ResizeImage ? provider.imageProvider : provider;
  return network is NetworkImage ? network.url : null;
}

PostSummaryResult _post({
  Uri? thumbnailUrl,
  Uri? coverImageUrl,
  Uri? videoUrl,
  DateTime? mediaDeletedAt,
}) =>
    PostSummaryResult(
      id: _postId,
      caption: 'คลิปรีวิวสินค้า',
      videoS3Key: _videoKey,
      platforms: const ['TIKTOK'],
      status: 'PUBLISHED',
      createdAt: DateTime(2026, 10, 20, 9),
      publishedAt: DateTime(2026, 10, 20, 9, 5),
      thumbnailUrl: thumbnailUrl,
      coverImageUrl: coverImageUrl,
      videoUrl: videoUrl,
      mediaDeletedAt: mediaDeletedAt,
    );

const _deletedThai = 'คลิปถูกลบแล้ว ระบบลบไฟล์ 7 วันหลังโพสต์';
const _unavailableThai = 'ตัวอย่างยังไม่พร้อม';
final _deletedMessage =
    find.byKey(const ValueKey('post-detail-preview-deleted'));

void main() {
  group('a post tile with a server still', () {
    testWidgets('shows the server still before the cover and never loads the clip',
        (tester) async {
      final players = <Uri>[];
      await tester.pumpWidget(_tile(
        thumbnailUrl: _thumbnailUrl,
        coverUrl: _coverUrl,
        videoUrl: _videoUrl,
        players: players,
      ));

      final thumbnail = find.byKey(const ValueKey('tile-thumbnail-$_postId'));
      expect(thumbnail, findsOneWidget);
      expect(_networkUrlOf(tester, thumbnail), _thumbnailUrl.toString());
      expect(find.byKey(const ValueKey('tile-cover-$_postId')), findsNothing);
      expect(players, isEmpty);
    });

    testWidgets('without a server still the cover and clip work as before',
        (tester) async {
      await tester.pumpWidget(_tile(coverUrl: _coverUrl, videoUrl: _videoUrl));

      expect(find.byKey(const ValueKey('tile-thumbnail-$_postId')), findsNothing);
      expect(find.byKey(const ValueKey('tile-cover-$_postId')), findsOneWidget);
    });

    testWidgets('a still saved on the phone comes before the server still',
        (tester) async {
      final storage = MemoryPostThumbnailStorage()
        ..files['owner-a|video:$_videoKey@auto'] = tinyStill;
      final maker = FakePostThumbnailMaker();
      await tester.pumpWidget(_tile(
        store: enabledThumbnailStore(storage: storage, maker: maker),
        thumbnailUrl: _thumbnailUrl,
        coverUrl: _coverUrl,
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }

      expect(find.byKey(const ValueKey('tile-still-$_postId')), findsOneWidget);
      expect(maker.remote, isEmpty);
    });

    testWidgets('a missing phone still is made from the server still first',
        (tester) async {
      final maker = FakePostThumbnailMaker();
      await tester.pumpWidget(_tile(
        store: enabledThumbnailStore(maker: maker),
        thumbnailUrl: _thumbnailUrl,
        coverUrl: _coverUrl,
        videoUrl: _videoUrl,
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }

      expect(maker.remote, [(_thumbnailUrl, 0)]);
      expect(find.byKey(const ValueKey('tile-still-$_postId')), findsOneWidget);
    });
  });

  group('Post details after the clip was deleted', () {
    testWidgets('says the files are deleted 7 days after posting when no still is kept',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: PostDetailScreen(
          post: _post(mediaDeletedAt: DateTime.utc(2026, 11, 17, 15)),
          refreshOnOpen: false,
        ),
      ));
      await tester.pumpAndSettle();

      expect(_deletedMessage, findsOneWidget);
      expect(find.text(_deletedThai), findsOneWidget);
      expect(find.text(_unavailableThai), findsNothing);
      expect(find.byKey(const ValueKey('post-detail-preview-play')), findsNothing);
      expect(find.byKey(const ValueKey('post-detail-preview-unavailable')),
          findsOneWidget);
    });

    testWidgets('shows the server still without a message or play button',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: PostDetailScreen(
          post: _post(
            thumbnailUrl: _thumbnailUrl,
            mediaDeletedAt: DateTime.utc(2026, 11, 17, 15),
          ),
          refreshOnOpen: false,
        ),
      ));
      await tester.pump();

      final thumbnail =
          find.byKey(const ValueKey('post-detail-preview-thumbnail-$_postId'));
      expect(thumbnail, findsOneWidget);
      expect(_networkUrlOf(tester, thumbnail), _thumbnailUrl.toString());
      expect(_deletedMessage, findsNothing);
      expect(find.text(_unavailableThai), findsNothing);
      expect(find.byKey(const ValueKey('post-detail-preview-play')), findsNothing);
      tester.takeException();
    });

    testWidgets('a post whose files are kept still offers its clip',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: PostDetailScreen(
          post: _post(thumbnailUrl: _thumbnailUrl, videoUrl: _videoUrl),
          refreshOnOpen: false,
          createVideoThumbnailController: (_) => _FrameController(),
        ),
      ));
      await tester.pump();

      expect(
          find.byKey(const ValueKey('post-detail-preview-thumbnail-$_postId')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('post-detail-preview-play')),
          findsOneWidget);
      expect(_deletedMessage, findsNothing);
      tester.takeException();
    });

    testWidgets('a still saved on this phone is still shown, with the message',
        (tester) async {
      final previous = PostThumbnailStore.instance;
      final storage = MemoryPostThumbnailStorage()
        ..files['owner-a|video:$_videoKey@auto'] = tinyStill;
      PostThumbnailStore.instance = enabledThumbnailStore(storage: storage);
      addTearDown(() => PostThumbnailStore.instance = previous);

      await tester.pumpWidget(MaterialApp(
        home: PostDetailScreen(
          post: _post(mediaDeletedAt: DateTime.utc(2026, 11, 17, 15)),
          refreshOnOpen: false,
        ),
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }

      expect(find.byKey(const ValueKey('post-detail-preview-still-$_postId')),
          findsOneWidget);
      expect(_deletedMessage, findsOneWidget);
      // The picture is visible, so no "no video" icon covers it.
      expect(find.byIcon(Icons.videocam_off_outlined), findsNothing);
    });

    testWidgets('a post without deleted media keeps the older message',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: PostDetailScreen(post: _post(), refreshOnOpen: false),
      ));
      await tester.pumpAndSettle();

      expect(find.text(_unavailableThai), findsOneWidget);
      expect(_deletedMessage, findsNothing);
    });

    test('the deleted message has Vietnamese and Filipino copy', () {
      final (vietnamese, filipino) = postUiTranslations[
          'Video deleted. Files are removed 7 days after posting.']!;
      expect(vietnamese, contains('7'));
      expect(filipino, contains('7'));
    });
  });

  group('Calendar previews with a server still', () {
    PostSummaryResult calendarPost({Uri? thumbnailUrl, Uri? coverUrl}) =>
        PostSummaryResult(
          id: _postId,
          caption: 'Clip',
          videoS3Key: _videoKey,
          coverImageS3Key: 'uploads/owner-a/cover.jpg',
          thumbnailUrl: thumbnailUrl,
          coverImageUrl: coverUrl,
          platforms: const ['TIKTOK'],
          status: 'PUBLISHED',
          createdAt: DateTime.utc(2026, 10, 20),
        );

    test('a provided server still is shown before the cover', () async {
      final cache = CalendarCoverPreviewCache(
          loadPost: (_) async => fail('no read expected'),
          isCurrent: () => true);
      addTearDown(cache.dispose);

      final preview = await cache.load(
          calendarPost(thumbnailUrl: _thumbnailUrl, coverUrl: _coverUrl));

      expect(preview?.imageUrl, _thumbnailUrl);
    });

    test('a post read for its picture after its clip was deleted shows the server still',
        () async {
      var reads = 0;
      final cache = CalendarCoverPreviewCache(
          loadPost: (_) async {
            reads++;
            // Media links are gone; only the server still remains.
            return calendarPost(thumbnailUrl: _thumbnailUrl);
          },
          isCurrent: () => true);
      addTearDown(cache.dispose);

      final preview = await cache.load(calendarPost());

      expect(reads, 1);
      expect(preview?.imageUrl, _thumbnailUrl);
    });

    test('with saved stills on, the phone still is made from the server still',
        () async {
      final maker = FakePostThumbnailMaker();
      final cache = CalendarCoverPreviewCache(
          loadPost: (_) async => calendarPost(thumbnailUrl: _thumbnailUrl),
          isCurrent: () => true,
          thumbnails: enabledThumbnailStore(maker: maker));
      addTearDown(cache.dispose);

      final preview = await cache.load(calendarPost());

      expect(preview?.frameBytes, tinyStill);
      expect(maker.remote, [(_thumbnailUrl, 0)]);
    });
  });
}
