import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/home/home_draft_thumbnail.dart';
import 'package:postdee_mobile/features/shared/post_thumbnail_store.dart';
import 'package:video_player/video_player.dart';

import 'support/post_thumbnail_fakes.dart';

class _DraftController extends VideoPlayerController {
  _DraftController() : super.asset('test-draft-still.mp4');

  @override
  Future<void> initialize() async {
    value = const VideoPlayerValue(
      duration: Duration(seconds: 32),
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

Widget _app(HomeDraftThumbnail child) => MaterialApp(
      home: Scaffold(body: SizedBox(width: 320, height: 128, child: child)),
    );

final _still = find.byKey(const ValueKey('home-draft-still'));
final _frame = find.byKey(const ValueKey('home-draft-video-frame'));

void main() {
  late Directory directory;
  late File clip;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('draft-still-test-');
    clip = File('${directory.path}${Platform.pathSeparator}clip.mp4');
    await clip.writeAsBytes(List.filled(64, 1));
  });

  tearDown(() async {
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } on FileSystemException {
      // Windows keeps a file that an image is still reading; the OS temp
      // folder is cleaned later.
    }
  });

  // File checks are real I/O, so wait (up to about 3 s under load) until
  // the draft shows a picture, then a little longer for late work.
  Future<void> settle(WidgetTester tester) async {
    bool shown() =>
        _still.evaluate().isNotEmpty ||
        _frame.evaluate().isNotEmpty ||
        find.byKey(const ValueKey('home-draft-cover')).evaluate().isNotEmpty;
    for (var i = 0; i < 150 && !shown(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  testWidgets('makes the clip still once and shows it without a player',
      (tester) async {
    final maker = FakePostThumbnailMaker();
    final storage = MemoryPostThumbnailStorage();
    final store = enabledThumbnailStore(storage: storage, maker: maker);
    var players = 0;
    HomeDraftThumbnail thumbnail() => HomeDraftThumbnail(
          videoPath: clip.path,
          thumbnailStore: store,
          createController: (_) {
            players++;
            return _DraftController();
          },
        );

    await tester.pumpWidget(_app(thumbnail()));
    await settle(tester);
    expect(_still, findsOneWidget);
    expect(maker.local, [(clip.path, null)]);
    expect(players, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_app(thumbnail()));
    // Known this session: drawn in the first frame.
    expect(_still, findsOneWidget);
    await settle(tester);
    expect(maker.local, hasLength(1));
    expect(storage.writes, 1);
    expect(players, 0);
  });

  testWidgets('an edited clip gets a new still', (tester) async {
    final maker = FakePostThumbnailMaker();
    final store = enabledThumbnailStore(maker: maker);
    await tester.pumpWidget(
        _app(HomeDraftThumbnail(videoPath: clip.path, thumbnailStore: store)));
    await settle(tester);
    expect(maker.local, hasLength(1));

    await tester.runAsync(() async {
      await clip.writeAsBytes(List.filled(128, 2));
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
        _app(HomeDraftThumbnail(videoPath: clip.path, thumbnailStore: store)));
    // The old still shows at once; the changed file is noticed after I/O.
    for (var i = 0; i < 150 && maker.local.length < 2; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(maker.local, hasLength(2));
    expect(_still, findsOneWidget);
  });

  testWidgets('falls back to the paused frame when no still can be made',
      (tester) async {
    final maker = FakePostThumbnailMaker()..result = null;
    final store = enabledThumbnailStore(maker: maker);
    var players = 0;
    await tester.pumpWidget(_app(HomeDraftThumbnail(
      videoPath: clip.path,
      thumbnailStore: store,
      createController: (_) {
        players++;
        return _DraftController();
      },
    )));
    await settle(tester);

    expect(players, 1);
    expect(_frame, findsOneWidget);
    expect(_still, findsNothing);
  });

  testWidgets('a draft with a cover keeps showing its cover', (tester) async {
    final maker = FakePostThumbnailMaker();
    final store = enabledThumbnailStore(maker: maker);
    final cover = File('${directory.path}${Platform.pathSeparator}cover.png');
    await tester.runAsync(() => cover.writeAsBytes(tinyStill));
    await tester.pumpWidget(_app(HomeDraftThumbnail(
      videoPath: clip.path,
      coverPath: cover.path,
      thumbnailStore: store,
    )));
    await settle(tester);

    expect(find.byKey(const ValueKey('home-draft-cover')), findsOneWidget);
    expect(maker.local, isEmpty);
  });

  testWidgets('without an enabled store the draft opens its player as before',
      (tester) async {
    final maker = FakePostThumbnailMaker();
    final store = PostThumbnailStore(
      storage: MemoryPostThumbnailStorage(),
      maker: maker,
      currentOwner: () => 'owner-a',
    );
    var players = 0;
    await tester.pumpWidget(_app(HomeDraftThumbnail(
      videoPath: clip.path,
      thumbnailStore: store,
      createController: (_) {
        players++;
        return _DraftController();
      },
    )));
    await settle(tester);

    expect(players, 1);
    expect(maker.local, isEmpty);
  });
}
