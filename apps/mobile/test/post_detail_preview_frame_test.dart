import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/shared/post_status_pill.dart';
import 'package:postdee_mobile/features/shared/post_video_thumbnail.dart';
import 'package:video_player/video_player.dart';

class _FrameController extends VideoPlayerController {
  _FrameController() : super.asset('fake-frame.mp4');

  int initializeCalls = 0;
  int playCalls = 0;
  bool disposed = false;

  @override
  Future<void> initialize() async {
    initializeCalls += 1;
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
  Future<void> play() async {
    playCalls += 1;
  }

  final seeks = <Duration>[];

  @override
  Future<void> seekTo(Duration position) async => seeks.add(position);

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    await super.dispose();
  }
}

PostSummaryResult _post({Uri? coverImageUrl, Uri? videoUrl}) =>
    PostSummaryResult(
      id: 'frame-post',
      caption: 'คลิปรีวิวสินค้า',
      videoS3Key: 'uploads/frame.mp4',
      platforms: const ['TIKTOK'],
      status: 'FAILED',
      createdAt: DateTime(2026, 11, 1, 9),
      coverImageUrl: coverImageUrl,
      videoUrl: videoUrl,
    );

void main() {
  testWidgets(
      'no cover but a preview URL shows a real frame through the injected factory',
      (tester) async {
    final requested = <Uri>[];
    final controllers = <_FrameController>[];
    final videoUrl = Uri.parse('https://media.test/frame.mp4');
    await tester.pumpWidget(MaterialApp(
      home: PostDetailScreen(
        post: _post(videoUrl: videoUrl),
        refreshOnOpen: false,
        createVideoThumbnailController: (url) {
          requested.add(url);
          final controller = _FrameController();
          controllers.add(controller);
          return controller;
        },
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(PostVideoThumbnail), findsOneWidget);
    expect(requested, [videoUrl]);
    expect(controllers.single.initializeCalls, 1);
    expect(controllers.single.playCalls, 0);
    // No cover time: a frame 1 s in, not the often black first frame.
    expect(controllers.single.seeks, [const Duration(milliseconds: 1000)]);
    expect(find.byKey(const ValueKey('post-detail-preview-video-frame-post')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('post-detail-preview-play')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('post-detail-preview')), findsOneWidget);
    // The failed status pill carries its icon, as on Home and All posts.
    expect(
        find.descendant(
            of: find.byType(PostStatusPill),
            matching: find.byIcon(Icons.error_outline)),
        findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(controllers.single.disposed, isTrue);
  });

  testWidgets('a cover image still wins over the video frame', (tester) async {
    var controllers = 0;
    final coverUrl = Uri.parse('https://media.test/cover.jpg');
    await tester.pumpWidget(MaterialApp(
      home: PostDetailScreen(
        post: _post(
            coverImageUrl: coverUrl,
            videoUrl: Uri.parse('https://media.test/frame.mp4')),
        refreshOnOpen: false,
        createVideoThumbnailController: (_) {
          controllers += 1;
          return _FrameController();
        },
      ),
    ));
    await tester.pump();

    final image = tester.widget<Image>(find.descendant(
        of: find.byKey(const ValueKey('post-detail-preview')),
        matching: find.byType(Image)));
    expect((image.image as NetworkImage).url, coverUrl.toString());
    expect(find.byType(PostVideoThumbnail), findsNothing);
    expect(controllers, 0);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-detail-preview-play')),
        findsOneWidget);
    tester.takeException();
  });

  testWidgets('no cover and no preview keeps the unavailable state',
      (tester) async {
    var controllers = 0;
    await tester.pumpWidget(MaterialApp(
      home: PostDetailScreen(
        post: _post(),
        refreshOnOpen: false,
        createVideoThumbnailController: (_) {
          controllers += 1;
          return _FrameController();
        },
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('post-detail-preview-unavailable')),
        findsOneWidget);
    expect(find.text('ตัวอย่างยังไม่พร้อม'), findsOneWidget);
    expect(find.byType(PostVideoThumbnail), findsNothing);
    expect(find.byKey(const ValueKey('post-detail-preview-play')),
        findsNothing);
    expect(controllers, 0);
    expect(tester.takeException(), isNull);
  });
}
