import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/shared/post_video_thumbnail.dart';
import 'package:video_player/video_player.dart';

/// A paused-frame player that is ready at once, or only once [gate] opens,
/// and records every command it receives.
class _FrameController extends VideoPlayerController {
  _FrameController({this.gate}) : super.asset('fake-shared-frame.mp4');

  final Completer<void>? gate;
  bool disposed = false;
  int setVolumeCalls = 0;
  int pauseCalls = 0;
  int playCalls = 0;
  int disposeCalls = 0;
  final seeks = <Duration>[];

  @override
  Future<void> initialize() async {
    await gate?.future;
    if (disposed) return;
    value = const VideoPlayerValue(
      duration: Duration(seconds: 10),
      size: Size(1080, 1920),
      isInitialized: true,
    );
  }

  @override
  Future<void> setVolume(double volume) async => setVolumeCalls += 1;

  @override
  Future<void> pause() async => pauseCalls += 1;

  @override
  Future<void> play() async => playCalls += 1;

  @override
  Future<void> seekTo(Duration position) async => seeks.add(position);

  @override
  Future<void> dispose() async {
    disposeCalls += 1;
    if (disposed) return;
    disposed = true;
    await super.dispose();
  }
}

/// Creates the players one factory hands out; [gated] lists the creation
/// indexes whose player only becomes ready when released.
class _Players {
  _Players({this.gated = const {}});

  final Set<int> gated;
  final created = <_FrameController>[];
  final _gates = <Completer<void>>[];

  VideoPlayerController create(Uri url) {
    final gate = gated.contains(created.length) ? Completer<void>() : null;
    if (gate != null) _gates.add(gate);
    final controller = _FrameController(gate: gate);
    created.add(controller);
    return controller;
  }

  void openGates() {
    for (final gate in _gates) {
      if (!gate.isCompleted) gate.complete();
    }
  }
}

/// Unmounts everything, then lets gated players finish so no load timeout
/// outlives the test.
Future<void> _release(WidgetTester tester, List<_Players> players) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (final factory in players) {
    factory.openGates();
  }
  await tester.pumpAndSettle();
}

final _videoUrl = Uri.parse('https://media.test/shared.mp4');

Widget _tile(
  String prefix,
  _Players players, {
  String postId = 'shared-post',
  int? frameTimeMs,
  bool isActive = true,
  Uri? videoUrl,
}) =>
    SizedBox(
      key: ValueKey('slot-$prefix'),
      width: 48,
      height: 48,
      child: PostVideoThumbnail(
        postId: postId,
        coverUrl: null,
        videoUrl: videoUrl ?? _videoUrl,
        frameTimeMs: frameTimeMs,
        isActive: isActive,
        createController: players.create,
        keyPrefix: prefix,
      ),
    );

Widget _tiles(List<Widget> tiles) => MaterialApp(
      home: Scaffold(body: Column(children: tiles)),
    );

Finder _video(String prefix, [String postId = 'shared-post']) =>
    find.byKey(ValueKey('$prefix-video-$postId'));

Finder _placeholder(String prefix, [String postId = 'shared-post']) =>
    find.byKey(ValueKey('$prefix-placeholder-$postId'));

VideoPlayerController _drawn(WidgetTester tester, Finder video) => tester
    .widget<VideoPlayer>(
        find.descendant(of: video, matching: find.byType(VideoPlayer)))
    .controller;

// Home -> Post details through the real screens.

const _postId = 'clip-post';

PostSummaryResult _post({Uri? videoUrl}) => PostSummaryResult(
      id: _postId,
      caption: 'คลิปที่เดินทาง',
      videoS3Key: 'uploads/clip.mp4',
      platforms: const ['TIKTOK'],
      status: 'PUBLISHED',
      createdAt: DateTime.utc(2026, 11, 1),
      videoUrl: videoUrl ?? Uri.parse('https://media.test/clip.mp4'),
    );

Widget _app(Widget home) => MaterialApp(
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

Widget _home(_Players players) => Scaffold(
      body: HomeScreen(
        loadRecentPosts: () async => [_post()],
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
    );

Future<void> _pumpFor(WidgetTester tester, Duration total,
    {Duration step = const Duration(milliseconds: 100),
    void Function()? eachFrame}) async {
  var elapsed = Duration.zero;
  while (elapsed < total) {
    await tester.pump(step);
    elapsed += step;
    eachFrame?.call();
  }
}

Future<void> _openRow(WidgetTester tester) async {
  await tester.ensureVisible(find.text('คลิปที่เดินทาง'));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(find.text('คลิปที่เดินทาง'));
  await tester.pump();
}

final _detailVideo =
    find.byKey(const ValueKey('post-detail-preview-video-$_postId'));
final _detailPlaceholder =
    find.byKey(const ValueKey('post-detail-preview-placeholder-$_postId'));
final _flight = find.byKey(const ValueKey('postdee-shared-clip-flight'));

void main() {
  group('a tile without its own frame', () {
    testWidgets('shows the ready frame of another tile of the same post',
        (tester) async {
      final lender = _Players();
      final borrower = _Players(gated: {0});
      await tester
          .pumpWidget(_tiles([_tile('a', lender), _tile('b', borrower)]));
      await tester.pump();
      await tester.pump();

      expect(_video('a'), findsOneWidget);
      expect(_placeholder('b'), findsNothing);
      expect(_video('b'), findsOneWidget);
      expect(_drawn(tester, _video('b')), same(lender.created.single));
      // The borrowed frame is laid out exactly like an own one.
      expect(tester.getSize(_video('b')), tester.getSize(_video('a')));
      expect(borrower.created, hasLength(1),
          reason: 'The tile still starts its own player.');
      final lent = lender.created.single;
      expect(lent.setVolumeCalls, 1);
      expect(lent.pauseCalls, 1);
      expect(lent.seeks, hasLength(1));
      expect(tester.takeException(), isNull);
      await _release(tester, [lender, borrower]);
    });

    testWidgets('switches to its own frame once that is ready', (tester) async {
      final lender = _Players();
      final borrower = _Players(gated: {0});
      await tester
          .pumpWidget(_tiles([_tile('a', lender), _tile('b', borrower)]));
      await tester.pump();
      expect(_drawn(tester, _video('b')), same(lender.created.single));

      borrower.openGates();
      await tester.pump();
      await tester.pump();
      expect(_video('b'), findsOneWidget);
      expect(_drawn(tester, _video('b')), same(borrower.created.single));
      expect(_drawn(tester, _video('a')), same(lender.created.single));
      expect(tester.takeException(), isNull);
      await _release(tester, [lender, borrower]);
    });

    testWidgets('falls back to its placeholder when the lender is removed',
        (tester) async {
      final lender = _Players();
      final borrower = _Players(gated: {0});
      await tester
          .pumpWidget(_tiles([_tile('a', lender), _tile('b', borrower)]));
      await tester.pump();
      expect(_drawn(tester, _video('b')), same(lender.created.single));

      await tester.pumpWidget(_tiles([_tile('b', borrower)]));
      expect(tester.takeException(), isNull);
      expect(lender.created.single.disposed, isTrue);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(_placeholder('b'), findsOneWidget);
      expect(_video('b'), findsNothing);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_placeholder('b'), findsOneWidget);
      expect(borrower.created.single.disposed, isFalse);
      expect(tester.takeException(), isNull);
      await _release(tester, [lender, borrower]);
    });

    testWidgets('falls back to its placeholder when the lender stops',
        (tester) async {
      final lender = _Players();
      final borrower = _Players(gated: {0});
      await tester
          .pumpWidget(_tiles([_tile('a', lender), _tile('b', borrower)]));
      await tester.pump();
      expect(_drawn(tester, _video('b')), same(lender.created.single));

      await tester.pumpWidget(
          _tiles([_tile('a', lender, isActive: false), _tile('b', borrower)]));
      expect(tester.takeException(), isNull);
      expect(lender.created.single.disposed, isTrue);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(_placeholder('a'), findsOneWidget);
      expect(_placeholder('b'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_placeholder('b'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _release(tester, [lender, borrower]);
    });

    testWidgets('a lender that becomes ready later is picked up',
        (tester) async {
      final lender = _Players(gated: {0});
      final borrower = _Players(gated: {0});
      await tester
          .pumpWidget(_tiles([_tile('a', lender), _tile('b', borrower)]));
      await tester.pump();
      // Neither has a frame, so neither can lend one.
      expect(_placeholder('a'), findsOneWidget);
      expect(_placeholder('b'), findsOneWidget);

      lender.openGates();
      await tester.pump();
      await tester.pump();
      expect(_drawn(tester, _video('a')), same(lender.created.single));
      expect(_drawn(tester, _video('b')), same(lender.created.single));
      expect(tester.takeException(), isNull);
      await _release(tester, [lender, borrower]);
    });

    testWidgets('never shares across posts or frame times', (tester) async {
      final lender = _Players();
      final otherPost = _Players(gated: {0});
      final otherTime = _Players(gated: {0});
      await tester.pumpWidget(_tiles([
        _tile('a', lender, frameTimeMs: 1200),
        _tile('b', otherPost, postId: 'other-post', frameTimeMs: 1200),
        _tile('c', otherTime, frameTimeMs: 3400),
      ]));
      await tester.pump();
      await tester.pump();
      expect(_video('a'), findsOneWidget);
      expect(_placeholder('b', 'other-post'), findsOneWidget);
      expect(_placeholder('c'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _release(tester, [lender, otherPost, otherTime]);
    });
  });

  group('Home to Post details', () {
    setUp(() {
      PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'clip-owner', idToken: 'clip-token'),
      );
    });
    tearDown(PostDeeAuthSessionStore.instance.clear);

    testWidgets('the preview keeps the frame that flew in after landing',
        (tester) async {
      final players = _Players(gated: {1});
      await tester.pumpWidget(_app(_home(players)));
      await _pumpFor(tester, const Duration(milliseconds: 500));
      expect(players.created, hasLength(1));
      final home = players.created.single;
      final homeCommands =
          (home.setVolumeCalls, home.pauseCalls, home.seeks.length);

      await _openRow(tester);
      // Well past the page transition, and past the own player's load timeout.
      await _pumpFor(tester, const Duration(seconds: 10));
      expect(_flight, findsNothing);
      expect(find.byType(PostDetailScreen), findsOneWidget);
      expect(_detailPlaceholder, findsNothing,
          reason: 'The preview must not go blank when the clip lands.');
      expect(_detailVideo, findsOneWidget);
      expect(_drawn(tester, _detailVideo), same(home));

      // The borrowed player is left alone and no extra player exists.
      expect(players.created, hasLength(2));
      expect((home.setVolumeCalls, home.pauseCalls, home.seeks.length),
          homeCommands);
      expect(home.playCalls, 0);
      expect(home.disposeCalls, 0);

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(PostDetailScreen), findsNothing);
      expect(players.created, hasLength(2));
      expect(players.created[1].disposed, isTrue);
      expect((home.setVolumeCalls, home.pauseCalls, home.seeks.length),
          homeCommands);
      expect(home.playCalls, 0);
      expect(home.disposeCalls, 0);
      expect(home.disposed, isFalse);
      expect(find.byKey(const ValueKey('home-latest-post-video-$_postId')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      await _release(tester, [players]);
    });

    for (final detailReady in [false, true]) {
      testWidgets(
          'a new preview URL keeps a frame on every frame '
          '(detail frame ${detailReady ? 'ready' : 'never ready'})',
          (tester) async {
        // Home is player 0; the detail's first player is 1, its restarted
        // player after the new URL is 2.
        final players = _Players(gated: {if (!detailReady) 1, 2});
        await tester.pumpWidget(_app(_home(players)));
        await _pumpFor(tester, const Duration(milliseconds: 500));
        final home = players.created.single;

        final loaded = Completer<PostSummaryResult?>();
        final newUrl = Uri.parse('https://media.test/clip-renewed.mp4');
        unawaited(tester.state<NavigatorState>(find.byType(Navigator)).push(
              MaterialPageRoute<bool>(
                builder: (_) => PostDetailScreen(
                  post: _post(),
                  loadPost: (_) => loaded.future,
                  createVideoThumbnailController: players.create,
                  sharedClipTag: homeLatestPostClipTag(_postId),
                ),
              ),
            ));
        await tester.pump();
        await _pumpFor(tester, const Duration(seconds: 1));
        expect(_flight, findsNothing);
        expect(_detailVideo, findsOneWidget);
        expect(_drawn(tester, _detailVideo),
            same(detailReady ? players.created[1] : home));

        loaded.complete(_post(videoUrl: newUrl));
        void expectFrame() {
          expect(_detailPlaceholder, findsNothing);
          expect(_detailVideo, findsOneWidget);
        }

        await tester.pump();
        expectFrame();
        await _pumpFor(tester, const Duration(milliseconds: 500),
            step: const Duration(milliseconds: 16), eachFrame: expectFrame);
        expect(players.created, hasLength(3),
            reason: 'The new URL restarts the detail player.');
        expect(players.created[1].disposed, isTrue);
        expect(_drawn(tester, _detailVideo), same(home));
        expect(home.disposeCalls, 0);
        expect(tester.takeException(), isNull);
        await _release(tester, [players]);
      });
    }
  });
}
