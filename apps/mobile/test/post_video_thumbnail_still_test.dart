import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/shared/post_thumbnail_store.dart';
import 'package:postdee_mobile/features/shared/post_video_thumbnail.dart';
import 'package:video_player/video_player.dart';

import 'support/post_thumbnail_fakes.dart';

class _FrameController extends VideoPlayerController {
  _FrameController() : super.asset('fake-still-fallback.mp4');

  bool disposed = false;

  @override
  Future<void> initialize() async {
    if (disposed) return;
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

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    await super.dispose();
  }
}

class _Players {
  final created = <Uri>[];

  VideoPlayerController create(Uri url) {
    created.add(url);
    return _FrameController();
  }
}

const _postId = 'clip-post';
const _videoKey = 'uploads/clip.mp4';
final _videoUrl = Uri.parse('https://media.test/clip.mp4');
final _coverUrl = Uri.parse('https://media.test/cover.jpg');

Widget _tile(
  PostThumbnailStore store,
  _Players players, {
  Uri? coverUrl,
  Uri? videoUrl,
  int? frameTimeMs,
  bool isActive = true,
  String? stillKey,
}) =>
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 48,
          height: 48,
          child: PostVideoThumbnail(
            postId: _postId,
            coverUrl: coverUrl,
            videoUrl: videoUrl ?? _videoUrl,
            frameTimeMs: frameTimeMs,
            isActive: isActive,
            createController: players.create,
            keyPrefix: 'tile',
            thumbnailStore: store,
            stillKey: stillKey ??
                PostThumbnailKeys.forPost(
                  videoS3Key: _videoKey,
                  coverImageS3Key: coverUrl == null ? null : 'uploads/c.jpg',
                  frameTimeMs: frameTimeMs,
                ),
          ),
        ),
      ),
    );

final _still = find.byKey(const ValueKey('tile-still-$_postId'));
final _video = find.byKey(const ValueKey('tile-video-$_postId'));
final _placeholder = find.byKey(const ValueKey('tile-placeholder-$_postId'));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump();
  }
}

void main() {
  group('a post tile with a saved still', () {
    testWidgets('shows the still from the phone without loading the clip',
        (tester) async {
      final storage = MemoryPostThumbnailStorage()
        ..files['owner-a|video:$_videoKey@auto'] = tinyStill;
      final maker = FakePostThumbnailMaker();
      final store = enabledThumbnailStore(storage: storage, maker: maker);
      final players = _Players();

      await tester.pumpWidget(_tile(store, players));
      expect(_placeholder, findsOneWidget);
      await _settle(tester);

      expect(_still, findsOneWidget);
      expect(players.created, isEmpty);
      expect(maker.remote, isEmpty);
    });

    testWidgets('a still already in memory draws in the first frame',
        (tester) async {
      final store = enabledThumbnailStore();
      final players = _Players();
      await tester.runAsync(
          () => store.obtain('video:$_videoKey@auto', () async => tinyStill));

      await tester.pumpWidget(_tile(store, players));

      expect(_still, findsOneWidget);
      expect(_placeholder, findsNothing);
      expect(players.created, isEmpty);
    });

    testWidgets('makes a missing still once from the clip, then reuses it',
        (tester) async {
      final storage = MemoryPostThumbnailStorage();
      final maker = FakePostThumbnailMaker();
      final store = enabledThumbnailStore(storage: storage, maker: maker);
      final players = _Players();

      await tester.pumpWidget(_tile(store, players, frameTimeMs: 2500));
      await _settle(tester);
      expect(_still, findsOneWidget);
      expect(maker.remote, [(_videoUrl, 2500)]);
      expect(storage.writes, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_tile(store, players, frameTimeMs: 2500));
      expect(_still, findsOneWidget);
      expect(maker.remote, hasLength(1));
      expect(players.created, isEmpty);
    });

    testWidgets('reads a cover image as one picture', (tester) async {
      final maker = FakePostThumbnailMaker();
      final store = enabledThumbnailStore(maker: maker);
      final players = _Players();

      await tester.pumpWidget(_tile(store, players,
          coverUrl: _coverUrl, videoUrl: _videoUrl, frameTimeMs: 4200));
      await _settle(tester);

      expect(maker.remote, [(_coverUrl, 0)]);
      expect(_still, findsOneWidget);
      expect(find.byKey(const ValueKey('tile-cover-$_postId')), findsNothing);
    });

    testWidgets('falls back to a paused frame when no still can be made',
        (tester) async {
      final maker = FakePostThumbnailMaker()..result = null;
      final store = enabledThumbnailStore(maker: maker);
      final players = _Players();

      await tester.pumpWidget(_tile(store, players));
      await _settle(tester);

      expect(maker.remote, hasLength(1));
      expect(players.created, [_videoUrl]);
      expect(_video, findsOneWidget);
      expect(_still, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('a hidden tile waits to make its still until it is shown',
        (tester) async {
      final maker = FakePostThumbnailMaker();
      final store = enabledThumbnailStore(maker: maker);
      final players = _Players();

      await tester.pumpWidget(_tile(store, players, isActive: false));
      await _settle(tester);
      expect(maker.remote, isEmpty);
      expect(_placeholder, findsOneWidget);

      await tester.pumpWidget(_tile(store, players));
      await _settle(tester);
      expect(maker.remote, hasLength(1));
      expect(_still, findsOneWidget);
    });

    testWidgets('keeps the placeholder while the still is being made',
        (tester) async {
      final gate = Completer<void>();
      final maker = FakePostThumbnailMaker(gate: gate);
      final store = enabledThumbnailStore(maker: maker);
      final players = _Players();

      await tester.pumpWidget(_tile(store, players));
      await _settle(tester);
      expect(_placeholder, findsOneWidget);
      expect(players.created, isEmpty);

      gate.complete();
      await _settle(tester);
      expect(_still, findsOneWidget);
    });
  });

  testWidgets('without an enabled store the tile loads its frame as before',
      (tester) async {
    final maker = FakePostThumbnailMaker();
    final store = PostThumbnailStore(
      storage: MemoryPostThumbnailStorage(),
      maker: maker,
      currentOwner: () => 'owner-a',
    );
    final players = _Players();

    await tester.pumpWidget(_tile(store, players));
    await _settle(tester);

    expect(players.created, [_videoUrl]);
    expect(_video, findsOneWidget);
    expect(maker.remote, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  group('Home to Post details', () {
    late PostThumbnailStore previous;

    setUp(() => previous = PostThumbnailStore.instance);
    tearDown(() => PostThumbnailStore.instance = previous);

    testWidgets('the row, the flight and the preview all draw the saved still',
        (tester) async {
      final storage = MemoryPostThumbnailStorage()
        ..files['owner-a|video:$_videoKey@auto'] = tinyStill;
      final maker = FakePostThumbnailMaker();
      PostThumbnailStore.instance =
          enabledThumbnailStore(storage: storage, maker: maker);
      final players = _Players();

      await tester.pumpWidget(MaterialApp(
        locale: const Locale('th'),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: HomeScreen(
            loadRecentPosts: () async => [
              PostSummaryResult(
                id: _postId,
                caption: 'คลิปที่เดินทาง',
                videoS3Key: _videoKey,
                platforms: const ['TIKTOK'],
                status: 'PUBLISHED',
                createdAt: DateTime.utc(2026, 11, 1),
                videoUrl: _videoUrl,
              ),
            ],
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'clip-owner',
              plan: 'PRO',
              status: 'ACTIVE',
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            loadDrafts: () async => [],
            loadConnections: () async => [],
            loadScheduledPosts: () async => [],
            loadLinkProfile: () async => null,
            onCreatePost: () async {},
            createVideoThumbnailController: players.create,
          ),
        ),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byKey(const ValueKey('home-latest-post-still-$_postId')),
          findsOneWidget);

      await tester.ensureVisible(find.text('คลิปที่เดินทาง'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('คลิปที่เดินทาง'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final flight = find.byKey(const ValueKey('postdee-shared-clip-flight'));
      expect(flight, findsOneWidget);
      expect(
          find.descendant(
              of: flight,
              matching:
                  find.byKey(const ValueKey('postdee-shared-clip-still'))),
          findsWidgets);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byKey(const ValueKey('post-detail-preview-still-$_postId')),
          findsOneWidget);
      expect(players.created, isEmpty);
      expect(maker.remote, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
