import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/calendar/calendar_cover_preview_cache.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/shared/postdee_date_format.dart';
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
  String status = 'PUBLISHED',
  DateTime? updatedAt,
  List<PostPlatformResult> platformResults = const [],
}) =>
    PostSummaryResult(
      id: _postId,
      caption: 'คลิปรีวิวสินค้า',
      videoS3Key: _videoKey,
      platforms: const ['TIKTOK'],
      status: status,
      createdAt: DateTime(2026, 10, 20, 9),
      updatedAt: updatedAt,
      publishedAt: status == 'PUBLISHED' ? DateTime(2026, 10, 20, 9, 5) : null,
      platformResults: platformResults,
      thumbnailUrl: thumbnailUrl,
      coverImageUrl: coverImageUrl,
      videoUrl: videoUrl,
      mediaDeletedAt: mediaDeletedAt,
    );

const _failedTikTok = [
  PostPlatformResult(postId: _postId, platform: 'TIKTOK', status: 'FAILED'),
];

Widget _failedDetail(PostSummaryResult post) => MaterialApp(
      home: PostDetailScreen(
        post: post,
        refreshOnOpen: false,
        onPostAgain: (_) async {},
      ),
    );

const _deletedThai = 'ลบสำเนาในแอปแล้ว';
const _noticeThai = 'PostDee ลบสำเนาคลิปและหน้าปกของโพสต์นี้แล้ว (เก็บไว้ 7 วันหลังโพสต์เสร็จ)';
final _notice = find.byKey(const ValueKey('post-detail-media-deleted'));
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
    testWidgets('says the files were removed and where to watch when no still is kept',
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
      expect(_notice, findsOneWidget);
      expect(find.text(_noticeThai), findsOneWidget);
      // The box is text only, no info icon (owner decision 2026-12-01).
      expect(find.descendant(of: _notice, matching: find.byType(Icon)),
          findsNothing);
      expect(find.text('ดูคลิปได้ที่ช่องทางที่โพสต์แล้วด้านล่าง'), findsOneWidget);
      expect(find.byKey(const ValueKey('post-detail-preview-play')), findsNothing);
      expect(find.byKey(const ValueKey('post-detail-preview-unavailable')),
          findsOneWidget);
    });

    testWidgets('shows the server still, the notice and no play button',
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
      // The picture is not covered; the text is under the summary row.
      expect(_deletedMessage, findsNothing);
      expect(find.text(_unavailableThai), findsNothing);
      expect(_notice, findsOneWidget);
      expect(find.byKey(const ValueKey('post-detail-preview-play')), findsNothing);
      tester.takeException();
    });

    testWidgets('with no channel posted, points to the clip on the phone',
        (tester) async {
      await tester.pumpWidget(_failedDetail(_post(
        status: 'FAILED',
        platformResults: _failedTikTok,
        mediaDeletedAt: DateTime.utc(2026, 11, 17, 15),
      )));
      await tester.pumpAndSettle();

      expect(
          tester
              .widget<Text>(
                  find.byKey(const ValueKey('post-detail-media-deleted-where')))
              .data,
          'ดูคลิปต้นฉบับได้จากเครื่องที่ใช้ส่ง');
      // Post again still works: it takes the clip from the phone.
      expect(find.byKey(const ValueKey('post-detail-post-again')),
          findsOneWidget);
      expect(
          find.text('ส่งใหม่ได้ โดยเลือกคลิปเดิมจากเครื่องอีกครั้ง'), findsOneWidget);
      expect(find.byKey(const ValueKey('post-detail-post-again-retention')),
          findsNothing);
    });

    testWidgets('a failed post whose files are kept says until when',
        (tester) async {
      final finishedAt = DateTime.now().subtract(const Duration(days: 2));
      await tester.pumpWidget(_failedDetail(_post(
        status: 'FAILED',
        platformResults: _failedTikTok,
        updatedAt: finishedAt,
      )));
      await tester.pumpAndSettle();

      final date = postDeeDate(finishedAt.add(const Duration(days: 7)),
          languageCode: 'th');
      expect(
          tester
              .widget<Text>(
                  find.byKey(const ValueKey('post-detail-post-again-retention')))
              .data,
          'PostDee เก็บสำเนาคลิปไว้ถึงประมาณ $date (7 วันหลังโพสต์เสร็จ) '
          'คลิปที่โพสต์แล้วไม่หาย เก็บคลิปต้นฉบับไว้ในเครื่องด้วย');
      expect(_notice, findsNothing);
      expect(find.byKey(const ValueKey('post-detail-post-again-media-deleted')),
          findsNothing);
    });

    testWidgets('without a finish time, or past it, the hint has no date',
        (tester) async {
      for (final updatedAt in [
        null,
        DateTime.now().subtract(const Duration(days: 8)),
      ]) {
        await tester.pumpWidget(_failedDetail(_post(
          status: 'PARTIAL_PUBLISHED',
          platformResults: _failedTikTok,
          updatedAt: updatedAt,
        )));
        await tester.pumpAndSettle();

        expect(
            tester
                .widget<Text>(find
                    .byKey(const ValueKey('post-detail-post-again-retention')))
                .data,
            'PostDee เก็บสำเนาคลิปไว้ 7 วันหลังโพสต์เสร็จ คลิปที่โพสต์แล้วไม่หาย เก็บคลิปต้นฉบับไว้ในเครื่องด้วย');
        await tester.pumpWidget(const SizedBox.shrink());
      }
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
      expect(_notice, findsOneWidget);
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
      expect(_notice, findsNothing);
    });

    test('every new line has Vietnamese and Filipino copy', () {
      for (final english in [
        'App copy removed',
        'Video and cover files were removed from PostDee (kept for 7 days after the post finished).',
        'Watch it on the posted channels below.',
        'Watch the original video on the phone you sent it from.',
        'You can post again by choosing the original video from your phone.',
        'PostDee keeps its copy of this video for 7 days after posting. Your posted videos stay up. Keep the original video on your phone.',
      ]) {
        for (final code in ['vi', 'tl']) {
          final translated = translatePostDeeEnglish(code, english);
          expect(translated, isNot(english), reason: '$code: $english');
        }
      }
      expect(
          translatePostDeeEnglish('vi',
              'PostDee keeps its copy of this video until about 25 thg 11 2026 (7 days after posting). Your posted videos stay up. Keep the original video on your phone.'),
          'PostDee giữ bản sao video này đến khoảng 25 thg 11 2026 (7 ngày sau khi đăng xong). Video đã đăng vẫn còn nguyên. Hãy giữ video gốc trên điện thoại.');
      expect(
          translatePostDeeEnglish('tl',
              'PostDee keeps its copy of this video until about 25 Nob 2026 (7 days after posting). Your posted videos stay up. Keep the original video on your phone.'),
          'Itinatago ng PostDee ang kopya nito ng video hanggang mga 25 Nob 2026 (7 araw matapos ang post). Hindi nawawala ang na-post na video. Itago ang orihinal na video sa phone mo.');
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
