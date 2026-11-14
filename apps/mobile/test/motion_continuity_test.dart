import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/shared/post_video_thumbnail.dart';
import 'package:postdee_mobile/features/shared/postdee_motion.dart';
import 'package:postdee_mobile/features/shared/postdee_shared_clip.dart';
import 'package:video_player/video_player.dart';

class _FrameController extends VideoPlayerController {
  _FrameController({this.gate}) : super.asset('fake-continuity.mp4');

  final Completer<void>? gate;
  bool disposed = false;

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
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> seekTo(Duration position) async {}

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    await super.dispose();
  }
}

PostSummaryResult _post() => PostSummaryResult(
      id: 'clip-post',
      caption: 'คลิปที่เดินทาง',
      videoS3Key: 'uploads/clip.mp4',
      platforms: const ['TIKTOK'],
      status: 'PUBLISHED',
      createdAt: DateTime.utc(2026, 11, 1),
      videoUrl: Uri.parse('https://media.test/clip.mp4'),
    );

Widget _app(Widget home, {bool reducedMotion = false}) => MaterialApp(
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: reducedMotion),
        child: child!,
      ),
      home: home,
    );

class _Players {
  _Players({this.gateHome = false, this.gateDetail = false});

  final bool gateHome;
  final bool gateDetail;
  final created = <_FrameController>[];
  final _gates = <Completer<void>>[];

  _FrameController get home => created[0];
  _FrameController get detail => created[1];

  VideoPlayerController create(Uri url) {
    final gated = created.isEmpty ? gateHome : gateDetail;
    final gate = gated ? Completer<void>() : null;
    if (gate != null) _gates.add(gate);
    final controller = _FrameController(gate: gate);
    created.add(controller);
    return controller;
  }

  /// Lets gated players finish so no load timeout outlives the test.
  Future<void> release(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    for (final gate in _gates) {
      if (!gate.isCompleted) gate.complete();
    }
    await tester.pumpAndSettle();
  }
}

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

Future<void> _settleHome(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _flight() => find.byKey(const ValueKey('postdee-shared-clip-flight'));

Finder _inFlight(Finder matching) =>
    find.descendant(of: _flight(), matching: matching);

Rect _clipRect(WidgetTester tester) =>
    tester.getRect(find.byType(PostDeeSharedClip));

double _flightRadius(WidgetTester tester) =>
    (tester.widget<ClipRRect>(_flight()).borderRadius as BorderRadius)
        .topLeft
        .x;

void _expectStrictlyBetween(double value, double a, double b, String what) {
  final low = a < b ? a : b;
  final high = a < b ? b : a;
  expect(value, inExclusiveRange(low, high), reason: what);
}

Future<void> _goBack(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator)).pop();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
}

Future<void> _openRow(WidgetTester tester) async {
  await tester.ensureVisible(find.text('คลิปที่เดินทาง'));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(find.text('คลิปที่เดินทาง'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
}

void main() {
  setUp(() {
    PostDeeAuthSessionStore.instance.signIn(
      AuthSession.authenticated(userId: 'clip-owner', idToken: 'clip-token'),
    );
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  testWidgets('the Home thumbnail grows into the preview and shrinks back',
      (tester) async {
    final players = _Players();
    await tester.pumpWidget(_app(_home(players)));
    await _settleHome(tester);
    await tester.ensureVisible(find.text('คลิปที่เดินทาง'));
    await tester.pump(const Duration(milliseconds: 200));
    final source = _clipRect(tester);
    expect(players.created, hasLength(1));

    await _openRow(tester);
    expect(_flight(), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 90));
    final midOpen = tester.getRect(_flight());
    final midOpenRadius = _flightRadius(tester);
    // The flight shows the frame Home already had, not a new player's.
    expect(_inFlight(find.byKey(const ValueKey('postdee-shared-clip-video'))),
        findsWidgets);
    expect(_inFlight(find.byType(PostVideoThumbnailPlaceholder)), findsNothing);
    expect(_inFlight(find.byKey(const ValueKey('post-detail-preview-play'))),
        findsNothing,
        reason: 'The play button arrives with the page, not with the clip.');
    // The play button waits under the clip and fades in once it has landed.
    RenderPostDeeFade playFade() => tester.renderObject<RenderPostDeeFade>(
        find.descendant(
            of: find.byType(PostDeeSharedClipOverlay),
            matching: find.byType(PostDeeFade)));
    expect(playFade().opacity, 0);
    await tester.pump(const Duration(milliseconds: 400));
    expect(_flight(), findsNothing);
    await tester.pump(const Duration(milliseconds: 60));
    expect(playFade().opacity, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(playFade().opacity, 1);
    expect(_flight(), findsNothing);
    final destination = _clipRect(tester);
    expect(destination.size, isNot(source.size));
    _expectStrictlyBetween(
        midOpen.width, source.width, destination.width, 'width mid-open');
    _expectStrictlyBetween(
        midOpen.height, source.height, destination.height, 'height mid-open');
    // Both ends use the medium radius, so the flight keeps it exactly.
    expect(midOpenRadius, AppTheme.radiusMd);
    expect(players.created, hasLength(2),
        reason: 'Home and Post details each keep their own one player.');
    expect(players.home.disposed, isFalse);

    await _goBack(tester);
    expect(_flight(), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 80));
    final midBack = tester.getRect(_flight());
    _expectStrictlyBetween(
        midBack.width, source.width, destination.width, 'width mid-back');
    _expectStrictlyBetween(
        midBack.height, source.height, destination.height, 'height mid-back');
    expect(_inFlight(find.byKey(const ValueKey('postdee-shared-clip-video'))),
        findsWidgets);
    expect(players.detail.disposed, isFalse,
        reason: 'The detail frame stays alive while it flies back.');
    expect(players.home.disposed, isFalse);
    await tester.pumpAndSettle();
    expect(_flight(), findsNothing);
    expect(find.byType(PostDetailScreen), findsNothing);
    expect(_clipRect(tester), source);
    expect(players.created, hasLength(2),
        reason: 'Landing back on Home does not recreate its player.');
    expect(players.home.disposed, isFalse);
    expect(find.byKey(const ValueKey('home-latest-post-video-clip-post')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a destination that is not ready flies with the source frame',
      (tester) async {
    final players = _Players(gateDetail: true);
    await tester.pumpWidget(_app(_home(players)));
    await _settleHome(tester);
    await _openRow(tester);
    await tester.pump(const Duration(milliseconds: 120));
    final videos =
        _inFlight(find.byKey(const ValueKey('postdee-shared-clip-video')));
    // Only the Home frame is ready: the arriving preview shows that same
    // frame, so both sides of the flight draw the Home player.
    expect(videos, findsNWidgets(2),
        reason: 'Only the Home frame is ready; nothing blank covers it.');
    for (final element in find
        .descendant(of: videos, matching: find.byType(VideoPlayer))
        .evaluate()) {
      expect((element.widget as VideoPlayer).controller, same(players.home));
    }
    expect(_inFlight(find.byType(PostVideoThumbnailPlaceholder)), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await players.release(tester);
  });

  testWidgets('a detail showing the Home frame flies back with that frame',
      (tester) async {
    final players = _Players(gateDetail: true);
    await tester.pumpWidget(_app(_home(players)));
    await _settleHome(tester);
    await _openRow(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-detail-preview-video-clip-post')),
        findsOneWidget,
        reason: 'The detail has no frame of its own and shows the Home one.');

    await _goBack(tester);
    await tester.pump(const Duration(milliseconds: 80));
    expect(_flight(), findsOneWidget);
    // The leaving side is the detail; it starts with a picture, not the
    // empty placeholder surface.
    expect(_inFlight(find.byType(PostVideoThumbnailPlaceholder)), findsNothing);
    final videos = _inFlight(find.descendant(
        of: find.byKey(const ValueKey('postdee-shared-clip-video')),
        matching: find.byType(VideoPlayer)));
    expect(videos, findsNWidgets(2));
    for (final element in videos.evaluate()) {
      expect((element.widget as VideoPlayer).controller, same(players.home));
    }
    await tester.pumpAndSettle();
    expect(find.byType(PostDetailScreen), findsNothing);
    expect(players.created, hasLength(2));
    expect(players.home.disposed, isFalse);
    expect(tester.takeException(), isNull);
    await players.release(tester);
  });

  testWidgets('a source still on its placeholder flies as that placeholder',
      (tester) async {
    final players = _Players(gateHome: true, gateDetail: true);
    await tester.pumpWidget(_app(_home(players)));
    await _settleHome(tester);
    expect(find.byKey(const ValueKey('home-latest-post-placeholder-clip-post')),
        findsOneWidget);
    await _openRow(tester);
    await tester.pump(const Duration(milliseconds: 120));
    expect(_inFlight(find.byType(PostVideoThumbnailPlaceholder)),
        findsOneWidget);
    final surface = tester.widget<ColoredBox>(find
        .descendant(of: _flight(), matching: find.byType(ColoredBox))
        .first);
    expect(surface.color, AppTheme.glassDeep,
        reason: 'The flight is never a transparent or black tile.');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await players.release(tester);
  });

  testWidgets('reduced motion opens Post details without a flight',
      (tester) async {
    final players = _Players();
    await tester.pumpWidget(_app(_home(players), reducedMotion: true));
    await _settleHome(tester);
    await _openRow(tester);
    for (var i = 0; i < 8; i++) {
      expect(_flight(), findsNothing);
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
    expect(find.byType(PostDetailScreen), findsOneWidget);
    await _goBack(tester);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_flight(), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('All posts opens Post details with no shared clip',
      (tester) async {
    await tester.pumpWidget(_app(PostsScreen(loadPosts: () async => [_post()])));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('all-post-clip-post')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_flight(), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(PostDetailScreen), findsOneWidget);
    expect(find.byType(PostDeeSharedClip), findsNothing);
    expect(find.byType(Hero), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a shared clip tag leaves the resting preview layout unchanged',
      (tester) async {
    Future<Map<String, Rect>> layout({Object? tag}) async {
      final players = _Players();
      await tester.pumpWidget(_app(PostDetailScreen(
        post: _post(),
        refreshOnOpen: false,
        createVideoThumbnailController: players.create,
        sharedClipTag: tag,
      )));
      await tester.pumpAndSettle();
      return {
        for (final key in const [
          'post-detail-preview',
          'post-detail-preview-frame',
          'post-detail-preview-play',
          'post-detail-preview-video-clip-post',
        ])
          key: tester.getRect(find.byKey(ValueKey(key))),
      };
    }

    final plain = await layout();
    final shared =
        await layout(tag: const PostDeeSharedClipTag('home-latest-post', 'x'));
    expect(shared, plain);
    expect(tester.takeException(), isNull);
  });

  group('animated rows', () {
    Widget rows(List<String> items, {bool reduced = false}) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Scaffold(
              body: PostDeeAnimatedRows<String>(
                items: items,
                idOf: (item) => item,
                builder: (context, slots) => Column(children: [
                  for (final slot in slots)
                    PostDeeRowPresence.of(slot,
                        child: SizedBox(
                            key: ValueKey('row-${slot.item}'),
                            height: 56,
                            child: Text(slot.item))),
                ]),
              ),
            ),
          ),
        );

    double shown(WidgetTester tester, String item) => tester
        .renderObject<RenderBox>(find
            .ancestor(
                of: find.byKey(ValueKey('row-$item')),
                matching: find.byType(ClipRect))
            .first)
        .size
        .height;

    testWidgets('a returning row expands again from where it was',
        (tester) async {
      await tester.pumpWidget(rows(['a', 'b', 'c']));
      expect(shown(tester, 'b'), 56);
      await tester.pumpWidget(rows(['a', 'c']));
      await tester.pump(const Duration(milliseconds: 80));
      final mid = shown(tester, 'b');
      expect(mid, inExclusiveRange(0, 56));
      expect(tester.getTopLeft(find.byKey(const ValueKey('row-c'))).dy,
          lessThan(112),
          reason: 'The rows below close the gap as it collapses.');
      await tester.pumpWidget(rows(['a', 'b', 'c']));
      await tester.pump(const Duration(milliseconds: 60));
      expect(shown(tester, 'b'), greaterThan(mid));
      await tester.pumpAndSettle();
      expect(shown(tester, 'b'), 56);
      expect(find.byType(Text), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion removes a row at once', (tester) async {
      await tester.pumpWidget(rows(['a', 'b'], reduced: true));
      await tester.pumpWidget(rows(['a'], reduced: true));
      expect(find.byKey(const ValueKey('row-b')), findsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}
