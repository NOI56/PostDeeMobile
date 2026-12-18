import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/monitoring/postdee_handled_problems.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/post_video_immersive_frame.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_post_preview.dart';
import 'package:postdee_mobile/features/uploader/video_hdr_probe.dart';
import 'package:video_player/video_player.dart';
// The fake replaces the platform interface already used by video_player.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _PreviewVideoPlatform extends VideoPlayerPlatform {
  _PreviewVideoPlatform({
    this.failFirstInitialization = false,
    this.failedInitializations = 0,
    this.failFirstPlay = false,
    this.firstCreationGate,
  });

  final bool failFirstInitialization;

  /// The first this many players fail to open, as on a phone whose video
  /// engine cannot open the clip.
  final int failedInitializations;
  final bool failFirstPlay;
  final Completer<void>? firstCreationGate;
  final List<DataSource> sources = [];
  final List<VideoViewType> viewTypes = [];
  final Map<int, StreamController<VideoEvent>> events = {};
  final Map<int, int> disposeCounts = {};
  final Map<int, Duration> positions = {};
  final List<int> played = [];
  final List<int> paused = [];
  final List<Duration> seeks = [];
  final List<({int playerId, double volume})> volumes = [];
  Completer<void>? seekGate;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final playerId = sources.length + 1;
    sources.add(options.dataSource);
    viewTypes.add(options.viewType);
    if (playerId == 1) await firstCreationGate?.future;
    positions[playerId] = Duration.zero;
    events[playerId] = StreamController<VideoEvent>(
      onListen: () {
        if ((failFirstInitialization && playerId == 1) ||
            playerId <= failedInitializations) {
          events[playerId]!.addError(
            PlatformException(code: 'invalid-video', message: 'Invalid video'),
          );
        } else {
          events[playerId]!.add(
            VideoEvent(
              eventType: VideoEventType.initialized,
              duration: const Duration(seconds: 30),
              size: const Size(1080, 1920),
            ),
          );
        }
      },
    );
    return playerId;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    disposeCounts.update(playerId, (count) => count + 1, ifAbsent: () => 1);
    await events[playerId]?.close();
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {
    volumes.add((playerId: playerId, volume: volume));
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> play(int playerId) async {
    played.add(playerId);
    if (failFirstPlay && played.length == 1) throw StateError('Play failed');
  }

  @override
  Future<void> pause(int playerId) async => paused.add(playerId);

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    seeks.add(position);
    await seekGate?.future;
    positions[playerId] = position;
  }

  @override
  Future<Duration> getPosition(int playerId) async => positions[playerId]!;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => ColoredBox(
        key: ValueKey('fake-preview-video-${options.playerId}'),
        color: Colors.blue,
      );
}

Widget _testApp({
  ThemeData? theme,
  double textScale = 1,
  String videoPath = 'local-selected-clip.mp4',
  bool reducedMotion = false,
  bool tickerEnabled = true,
  PublishPostPreviewData? postPreview,
  AuthSessionBinding? ownerSession,
  VideoHdrProbe? probeHdr,
  bool fillsScreen = false,
  double? pictureAspectRatio,
  Future<void>? videoEngineFree,
}) =>
    MaterialApp(
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reducedMotion,
        ),
        child: TickerMode(enabled: tickerEnabled, child: child!),
      ),
      home: PostVideoPreviewScreen(
        videoFile: File(videoPath),
        videoName: 'คลิปสินค้าของฉัน.mp4',
        postPreview: postPreview,
        ownerSession: ownerSession,
        probeHdr: probeHdr,
        fillsScreen: fillsScreen,
        pictureAspectRatio: pictureAspectRatio,
        videoEngineFree: videoEngineFree,
      ),
    );

Future<void> _settleNativeDisposal(WidgetTester tester) async {
  // video_player cancels its event subscription asynchronously on disposal.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

// A finished clip restarts with a seek before playing, which lets a test hold
// a play command in flight.
Future<void> _moveToClipEnd(WidgetTester tester) async {
  final controller = tester
      .widget<VideoPlayer>(
          find.byKey(const ValueKey('post-video-preview-player')))
      .controller;
  await controller.seekTo(const Duration(seconds: 30));
  await tester.pump();
}

final _seekBar = find.byKey(const ValueKey('post-video-preview-seek'));

const _stalledMessage =
    'คลิปยังไม่เล่น ถ้ากำลังคุยสายอยู่ ให้วางสายแล้วกดเล่นอีกครั้ง';

VideoPlayerController _previewController(WidgetTester tester) => tester
    .widget<VideoPlayer>(
        find.byKey(const ValueKey('post-video-preview-player')))
    .controller;

void _resumePreviewMotion(WidgetTester tester) {
  final binding = tester.binding;
  if (binding.lifecycleState == AppLifecycleState.paused) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }
  if (binding.lifecycleState == AppLifecycleState.hidden) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }
  if (binding.lifecycleState != AppLifecycleState.resumed) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
}

void main() {
  late VideoPlayerPlatform previousPlatform;
  late _PreviewVideoPlatform platform;

  setUp(() {
    previousPlatform = VideoPlayerPlatform.instance;
    platform = _PreviewVideoPlatform();
    VideoPlayerPlatform.instance = platform;
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  tearDown(() {
    VideoPlayerPlatform.instance = previousPlatform;
  });

  PublishPostPreviewData previewData() => PublishPostPreviewData(
        caption: 'แคปชั่นหลัก',
        channels: [
          const PublishPostPreviewChannel(
            platform: SocialPlatform.tiktok,
            caption: 'ข้อความเฉพาะ TikTok',
            displayName: '@seller',
            publishingNote: 'ส่งเป็นร่างเข้า TikTok',
          ),
          const PublishPostPreviewChannel(
            platform: SocialPlatform.youtubeShorts,
            caption: 'คำอธิบาย YouTube',
            displayName: 'Seller channel',
            title: 'ชื่อคลิป YouTube',
          ),
        ],
      );

  testWidgets(
      'post preview shows the first channel without chips, sound or info',
      (tester) async {
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    expect(find.text('พรีวิว'), findsOneWidget);
    expect(find.text('ข้อความเฉพาะ TikTok'), findsOneWidget);
    expect(find.text('@seller'), findsOneWidget);
    expect(find.text('คำอธิบาย YouTube'), findsNothing);
    for (final channel in SocialPlatform.values) {
      expect(find.byKey(ValueKey('preview-platform-${channel.apiValue}')),
          findsNothing);
    }
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byKey(const ValueKey('preview-info-toggle')), findsNothing);
    expect(find.byIcon(Icons.info_outline), findsNothing);
    expect(find.byIcon(Icons.volume_up_outlined), findsNothing);
    expect(find.byIcon(Icons.volume_off_outlined), findsNothing);
    // The only slider is the seek bar; there is no volume slider.
    expect(find.byType(Slider), findsOneWidget);
    expect(_seekBar, findsOneWidget);
    expect(platform.sources.single.sourceType, DataSourceType.file);
    expect(platform.played, isEmpty);
    await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
    await tester.pump();
    expect(platform.played, [1]);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1});
  });

  testWidgets('a clip the seller fills the screen with plays in a filled 9:16',
      (tester) async {
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-video-preview-filled')),
        findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);

    await tester.pumpWidget(
        _testApp(postPreview: previewData(), fillsScreen: true));
    await tester.pumpAndSettle();
    final filled = find.byKey(const ValueKey('post-video-preview-filled'));
    expect(tester.widget<AspectRatio>(filled).aspectRatio, 9 / 16);
    expect(
        find.descendant(
            of: filled,
            matching: find.byKey(const ValueKey('post-video-preview-player'))),
        findsOneWidget);
    expect(
        tester
            .widget<FittedBox>(
                find.descendant(of: filled, matching: find.byType(FittedBox)))
            .fit,
        BoxFit.cover);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets(
      'a clip with non-square pixels plays in its real shape, whole or '
      'filled', (tester) async {
    // The player reports the stored 1080 x 1920 shape; the composer knows
    // the clip is 2400 x 1080 once its pixels are square (a 400:81 clip).
    const realShape = 2400 / 1080;
    await tester.pumpWidget(_testApp(
        postPreview: previewData(), pictureAspectRatio: realShape));
    await tester.pumpAndSettle();
    final player = find.byKey(const ValueKey('post-video-preview-player'));
    final whole = find.ancestor(of: player, matching: find.byType(AspectRatio));
    expect(tester.widget<AspectRatio>(whole.first).aspectRatio, realShape);
    expect(find.byKey(const ValueKey('post-video-preview-filled')),
        findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);

    await tester.pumpWidget(_testApp(
        postPreview: previewData(),
        fillsScreen: true,
        pictureAspectRatio: realShape));
    await tester.pumpAndSettle();
    final filled = find.byKey(const ValueKey('post-video-preview-filled'));
    expect(tester.widget<AspectRatio>(filled).aspectRatio, 9 / 16);
    final picture = tester.widget<SizedBox>(find.ancestor(
        of: find.byKey(const ValueKey('post-video-preview-player')),
        matching: find.byType(SizedBox)).first);
    expect(picture.width! / picture.height!, closeTo(realShape, 1e-9));
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets('a preview shows no scissors unless the caller offers editing',
      (tester) async {
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-video-preview-edit-clip')),
        findsNothing);
    expect(find.byIcon(Icons.content_cut_rounded), findsNothing);
    expect(find.byTooltip('ตัดต่อคลิป'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets(
      'the scissors sit top-right and close the preview asking for the editor',
      (tester) async {
    // Owner, 2026-12-02: a shortcut to the clip editor in the preview's
    // top-right corner, for a clip of any length.
    PostVideoPreviewAction? action;
    var closed = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                action = await Navigator.of(context)
                    .push<PostVideoPreviewAction>(MaterialPageRoute(
                  builder: (_) => PostVideoPreviewScreen(
                    videoFile: File('local-selected-clip.mp4'),
                    videoName: 'คลิปสินค้าของฉัน.mp4',
                    postPreview: previewData(),
                    offerClipEdit: true,
                  ),
                ));
                closed = true;
              },
              child: const Text('open preview'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open preview'));
    await tester.pumpAndSettle();

    final scissors = find.byKey(const ValueKey('post-video-preview-edit-clip'));
    expect(scissors, findsOneWidget);
    expect(find.byTooltip('ตัดต่อคลิป'), findsOneWidget);
    expect(
        find.descendant(
            of: scissors, matching: find.byIcon(Icons.content_cut_rounded)),
        findsOneWidget);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final corner = tester.getRect(scissors);
    expect(corner.right, greaterThan(screen.width - 64));
    expect(corner.top, lessThan(120));
    // On the title row, which stays centred.
    final title = tester.getRect(find.text('พรีวิว'));
    expect(corner.center.dy, closeTo(title.center.dy, 12));
    expect(title.center.dx, closeTo(screen.width / 2, 1));

    // Tapping it never plays the clip underneath.
    await tester.tap(scissors);
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(closed, isTrue);
    expect(action, PostVideoPreviewAction.editClip);
    expect(find.byType(PostVideoPreviewScreen), findsNothing);
    expect(platform.played, isEmpty);
    expect(platform.disposeCounts, {1: 1});
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the preview with back asks for nothing',
      (tester) async {
    PostVideoPreviewAction? action;
    var closed = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                action = await Navigator.of(context)
                    .push<PostVideoPreviewAction>(MaterialPageRoute(
                  builder: (_) => PostVideoPreviewScreen(
                    videoFile: File('local-selected-clip.mp4'),
                    videoName: 'คลิปสินค้าของฉัน.mp4',
                    offerClipEdit: true,
                  ),
                ));
                closed = true;
              },
              child: const Text('open preview'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open preview'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(closed, isTrue);
    expect(action, isNull);
  });

  testWidgets(
      'post preview fills the screen with only a thin seek bar at the bottom',
      (tester) async {
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    final canvas = find.byKey(const ValueKey('post-video-preview-immersive'));
    final systemBar = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(find
        .ancestor(
            of: canvas,
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>))
        .first);
    expect(
        systemBar.value.statusBarIconBrightness,
        const bool.fromEnvironment('POSTDEE_STAGING_BUILD')
            ? Brightness.dark
            : Brightness.light);
    expect(
        tester.getRect(canvas),
        Offset.zero &
            (tester.view.physicalSize / tester.view.devicePixelRatio));
    // Owner 2026-12-14: a seek bar is back, but no restart button, volume
    // or panel under the clip.
    expect(find.byType(Slider), findsOneWidget);
    expect(_seekBar, findsOneWidget);
    expect(tester.getRect(canvas).bottom - tester.getRect(_seekBar).bottom,
        lessThan(48));
    expect(find.byTooltip('เล่นตั้งแต่ต้น'), findsNothing);
    expect(find.text('0:00 / 0:30'), findsNothing);
    expect(platform.played, isEmpty);
    final tap = find.byKey(const ValueKey('post-video-preview-play'));
    await tester.tap(tap);
    await tester.pump();
    expect(platform.played, [1]);
    final pauses = platform.paused.length;
    await tester.tap(tap);
    await tester.pumpAndSettle();
    expect(platform.paused.length, greaterThan(pauses));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets('immersive status icons remain readable in the outer dark theme',
      (tester) async {
    await tester
        .pumpWidget(_testApp(theme: AppTheme.dark, postPreview: previewData()));
    await tester.pumpAndSettle();
    final canvas = find.byKey(const ValueKey('post-video-preview-immersive'));
    final systemBar = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(find
        .ancestor(
            of: canvas,
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>))
        .first);
    expect(systemBar.value.statusBarIconBrightness, Brightness.light);
    expect(systemBar.value.statusBarBrightness, Brightness.dark);
    expect(systemBar.value.systemNavigationBarIconBrightness, Brightness.light);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets('a tap anywhere toggles playback and never plays on its own',
      (tester) async {
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    final controller = tester
        .widget<VideoPlayer>(
            find.byKey(const ValueKey('post-video-preview-player')))
        .controller;
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await tester.tap(find.text('ข้อความเฉพาะ TikTok'));
    await tester.pump();
    expect(controller.value.isPlaying, isTrue);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
    await tester.pumpAndSettle();
    expect(controller.value.isPlaying, isFalse);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(platform.played, [1]);
    expect(platform.sources, hasLength(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets('immersive metadata disappears after owner revocation',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final original = sessions.session;
    addTearDown(() => sessions.signIn(original));
    sessions
        .signIn(AuthSession.authenticated(userId: 'immersive-a', idToken: 'a'));
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    expect(find.text('ข้อความเฉพาะ TikTok'), findsOneWidget);
    sessions
        .signIn(AuthSession.authenticated(userId: 'immersive-b', idToken: 'b'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-video-preview-immersive')),
        findsNothing);
    expect(find.text('ข้อความเฉพาะ TikTok'), findsNothing);
    expect(platform.played, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets('post preview hides local clip and captions after owner ABA',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final original = sessions.session;
    addTearDown(() => sessions.signIn(original));
    final owner = AuthSession.authenticated(
        userId: 'preview-local-owner', idToken: 'local-token');
    sessions.signIn(owner);
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
    await tester.pump();
    sessions.signIn(AuthSession.authenticated(
        userId: 'preview-other-owner', idToken: 'other-token'));
    sessions.signIn(owner);
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(find.text('ข้อความเฉพาะ TikTok'), findsNothing);
    expect(find.text('@seller'), findsNothing);
    expect(find.byType(PublishPostPreviewPane), findsNothing);
    expect(
        find.byKey(const ValueKey('post-video-preview-player')), findsNothing);
    expect(
        find.byKey(const ValueKey('post-video-preview-retry')), findsNothing);
    expect(platform.disposeCounts, {1: 1});
  });

  testWidgets('post preview rejects a stale caller before creating a player',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final original = sessions.session;
    addTearDown(() => sessions.signIn(original));
    final owner = AuthSession.authenticated(
        userId: 'preview-delayed-owner', idToken: 'local-token');
    sessions.signIn(owner);
    final binding = sessions.captureSession();
    sessions.signIn(AuthSession.authenticated(
        userId: 'preview-other-owner', idToken: 'other-token'));
    sessions.signIn(owner);
    await tester.pumpWidget(
        _testApp(postPreview: previewData(), ownerSession: binding));
    await tester.pumpAndSettle();
    expect(platform.sources, isEmpty);
    expect(find.byType(PublishPostPreviewPane), findsNothing);
    expect(find.text('ข้อความเฉพาะ TikTok'), findsNothing);
    expect(
        find.byKey(const ValueKey('post-video-preview-retry')), findsNothing);
  });

  testWidgets('owner ABA during local post initialization cannot restore media',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final original = sessions.session;
    addTearDown(() => sessions.signIn(original));
    final owner = AuthSession.authenticated(
        userId: 'preview-waiting-owner', idToken: 'local-token');
    sessions.signIn(owner);
    final gate = Completer<void>();
    platform = _PreviewVideoPlatform(firstCreationGate: gate);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pump();
    expect(platform.sources, hasLength(1));
    sessions.signIn(AuthSession.authenticated(
        userId: 'preview-other-owner', idToken: 'other-token'));
    sessions.signIn(owner);
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(find.byType(PublishPostPreviewPane), findsNothing);
    expect(find.text('ข้อความเฉพาะ TikTok'), findsNothing);
    expect(find.text('@seller'), findsNothing);
    expect(
        find.byKey(const ValueKey('post-video-preview-player')), findsNothing);
    expect(
        find.byKey(const ValueKey('post-video-preview-retry')), findsNothing);
    expect(platform.disposeCounts, {1: 1});
    expect(platform.played, isEmpty);
  });

  testWidgets('viewing a cover pauses and resuming restores the actual clip',
      (tester) async {
    final data = previewData();
    await tester.pumpWidget(_testApp(
      postPreview: PublishPostPreviewData(
        channels: data.channels,
        caption: data.caption,
        coverImageBytes: base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLbtAAAAABJRU5ErkJggg=='),
      ),
    ));
    await tester.pumpAndSettle();
    final video = tester.widget<VideoPlayer>(
        find.byKey(const ValueKey('post-video-preview-player')));
    await video.controller.seekTo(const Duration(seconds: 5));
    await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
    await tester.pump();
    expect(video.controller.value.isPlaying, isTrue);
    final pausesBeforeCover = platform.paused.length;
    await tester
        .ensureVisible(find.byKey(const ValueKey('preview-cover-toggle')));
    await tester.tap(find.byKey(const ValueKey('preview-cover-toggle')));
    await tester.pumpAndSettle();
    expect(platform.paused.length, greaterThan(pausesBeforeCover));
    expect(video.controller.value.isPlaying, isFalse);
    expect(find.byKey(const ValueKey('preview-cover-image')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
    await tester.pump();
    expect(video.controller.value.isPlaying, isTrue);
    expect(find.byKey(const ValueKey('preview-cover-image')), findsNothing);
    expect(platform.sources, hasLength(1));
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1});
  });

  testWidgets('rotating a post preview keeps the same playing controller',
      (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
    await tester.pump();
    final controller = tester
        .widget<VideoPlayer>(
            find.byKey(const ValueKey('post-video-preview-player')))
        .controller;
    tester.view.physicalSize = const Size(740, 360);
    await tester.pumpAndSettle();
    expect(platform.sources, hasLength(1));
    expect(
        tester
            .widget<VideoPlayer>(
                find.byKey(const ValueKey('post-video-preview-player')))
            .controller,
        same(controller));
    expect(controller.value.isPlaying, isTrue);
    expect(find.byKey(const ValueKey('preview-caption')), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(430, 900);
    await tester.pumpAndSettle();
    expect(platform.sources, hasLength(1));
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1});
  });

  for (final size in [const Size(320, 568), const Size(740, 360)]) {
    testWidgets('post preview keeps playback reachable at $size and text 2',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester
          .pumpWidget(_testApp(textScale: 2, postPreview: previewData()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('post-video-preview-play')),
          findsOneWidget);
      expect(find.text('พรีวิว'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
      await tester.pump();
      expect(platform.played, [1]);
      await tester.pumpWidget(const SizedBox());
      await _settleNativeDisposal(tester);
    });
  }

  testWidgets(
      'network preview plays a verified URL without autoplay and disposes on exit',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final original = sessions.session;
    addTearDown(() => sessions.signIn(original));
    sessions.signIn(
        AuthSession.authenticated(userId: 'preview-owner', idToken: 'token'));
    final url =
        Uri.parse('https://private-media.test/owned-video?signature=test');
    await tester.pumpWidget(MaterialApp(
        home: PostVideoPreviewScreen.network(
      videoUrl: url,
      videoName: 'คลิปของโพสต์นี้',
    )));
    await tester.pumpAndSettle();
    expect(platform.sources.single.sourceType, DataSourceType.network);
    expect(platform.sources.single.uri, url.toString());
    expect(platform.played, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts[1], 1);
  });

  for (final rawUrl in [
    'javascript:alert(1)',
    'https://user:secret@media.test/video',
    'file:///private/video.mp4'
  ]) {
    testWidgets(
        'network preview refuses unsafe media without creating a player: $rawUrl',
        (tester) async {
      final sessions = PostDeeAuthSessionStore.instance;
      final original = sessions.session;
      addTearDown(() => sessions.signIn(original));
      sessions.signIn(
          AuthSession.authenticated(userId: 'preview-owner', idToken: 'token'));
      await tester.pumpWidget(MaterialApp(
          home: PostVideoPreviewScreen.network(
        videoUrl: Uri.parse(rawUrl),
        videoName: 'Owned preview',
      )));
      await tester.pumpAndSettle();
      expect(platform.sources, isEmpty);
      expect(find.text('ยังเปิดคลิปไม่ได้'), findsOneWidget);
    });
  }

  testWidgets(
      'network preview revokes playback and retry after the owner changes',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final original = sessions.session;
    addTearDown(() => sessions.signIn(original));
    sessions.signIn(
        AuthSession.authenticated(userId: 'preview-owner', idToken: 'token'));
    await tester.pumpWidget(MaterialApp(
        home: PostVideoPreviewScreen.network(
      videoUrl: Uri.parse('https://media.test/owned?signature=test'),
      videoName: 'Owned preview',
    )));
    await tester.pumpAndSettle();
    sessions.signIn(AuthSession.authenticated(
        userId: 'another-owner', idToken: 'other-token'));
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(
        find.byKey(const ValueKey('post-video-preview-player')), findsNothing);
    expect(
        find.byKey(const ValueKey('post-video-preview-retry')), findsNothing);
    expect(platform.disposeCounts[1], 1);
  });

  for (final mode in ['reduced', 'ticker', 'background']) {
    for (final phase in ['waiting', 'created']) {
      testWidgets('motion audit $mode keeps $phase preview loading static',
          (tester) async {
        addTearDown(() => _resumePreviewMotion(tester));
        _resumePreviewMotion(tester);
        final gate = Completer<void>();
        platform = _PreviewVideoPlatform(firstCreationGate: gate);
        VideoPlayerPlatform.instance = platform;
        if (phase == 'created' && mode == 'background') {
          tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          tester.binding
              .handleAppLifecycleStateChanged(AppLifecycleState.paused);
        }
        await tester.pumpWidget(_testApp(
            reducedMotion: phase == 'created' && mode == 'reduced',
            tickerEnabled: phase != 'created' || mode != 'ticker'));
        if (phase == 'created' && mode == 'background') {
          // The binding suppresses new frames while paused. Force only the
          // mounting frame to exercise a screen created in that lifecycle.
          tester.binding.scheduleForcedFrame();
        }
        await tester.pump();
        if (phase == 'waiting') {
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 40));
          if (mode == 'background') {
            tester.binding
                .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
            tester.binding
                .handleAppLifecycleStateChanged(AppLifecycleState.hidden);
            tester.binding
                .handleAppLifecycleStateChanged(AppLifecycleState.paused);
            await tester.pump();
          } else {
            await tester.pumpWidget(_testApp(
                reducedMotion: mode == 'reduced',
                tickerEnabled: mode != 'ticker'));
          }
        }
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.byIcon(Icons.hourglass_empty), findsOneWidget);
        expect(find.text('กำลังเปิดคลิป…'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(platform.sources, hasLength(1));
        expect(platform.played, isEmpty);
        if (mode == 'background') {
          _resumePreviewMotion(tester);
          await tester.pump();
        } else {
          await tester.pumpWidget(_testApp());
        }
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(platform.sources, hasLength(1),
            reason: 'A motion setting must not recreate the video controller.');
        gate.complete();
        await tester.pumpAndSettle();
        expect(
            find.byKey(const ValueKey('fake-preview-video-1')), findsOneWidget);
        expect(platform.played, isEmpty);
        await tester.tap(find.byTooltip('เล่นคลิป'));
        await tester.pump();
        expect(platform.played, [1]);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await _settleNativeDisposal(tester);
        expect(platform.disposeCounts, {1: 1});
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'a clip without post details opens in the same full-screen review look',
      (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(platform.sources.single.sourceType, DataSourceType.file);
    expect(platform.sources.single.uri, contains('local-selected-clip.mp4'));
    expect(platform.played, isEmpty);
    expect(find.text('พรีวิว'), findsOneWidget);
    expect(find.text('ดูคลิป'), findsNothing);
    expect(find.byKey(const ValueKey('post-video-preview-immersive')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('preview-tiktok-social-rail')),
        findsOneWidget);
    expect(_seekBar, findsOneWidget);
    expect(find.byTooltip('เล่นตั้งแต่ต้น'), findsNothing);
    expect(find.text('คลิปสินค้าของฉัน.mp4'), findsNothing);
    expect(find.byKey(const ValueKey('fake-preview-video-1')), findsOneWidget);
    final ratio = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(ratio.aspectRatio, 9 / 16);

    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    expect(platform.played, [1]);
    expect(find.byTooltip('หยุดคลิป'), findsOneWidget);
    await tester.tap(find.byTooltip('หยุดคลิป'));
    await tester.pump();
    expect(find.byTooltip('เล่นคลิป'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1});
  });

  testWidgets('owner ABA revokes the preview during a pending restart',
      (tester) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final original = sessions.session;
    addTearDown(() => sessions.signIn(original));
    final owner = AuthSession.authenticated(
        idToken: 'restart-token', userId: 'restart-owner', displayName: 'A');
    sessions.signIn(owner);
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    await _moveToClipEnd(tester);
    final gate = Completer<void>();
    platform.seekGate = gate;
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    sessions.signIn(AuthSession.authenticated(
        idToken: 'other-token', userId: 'other', displayName: 'B'));
    sessions.signIn(owner);
    gate.complete();
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(find.byKey(const ValueKey('post-video-preview-immersive')),
        findsNothing);
    expect(find.text('ข้อความเฉพาะ TikTok'), findsNothing);
    expect(platform.disposeCounts, {1: 1});
    expect(platform.played, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('a timed out restart cannot start playing later',
      (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await _moveToClipEnd(tester);
    final gate = Completer<void>();
    platform.seekGate = gate;
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('ยังเล่นคลิปไม่ได้ ลองอีกครั้ง'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('ยังเล่นคลิปไม่ได้ ลองอีกครั้ง'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(platform.seeks.last, Duration.zero);
    expect(platform.played, isEmpty);
    expect(find.byTooltip('เล่นคลิป'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'backgrounding permanently cancels a pending playback continuation',
      (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await _moveToClipEnd(tester);
    final gate = Completer<void>();
    platform.seekGate = gate;
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(platform.played, isEmpty);
    expect(find.byTooltip('เล่นคลิป'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('pauses in the background and stays paused after returning',
      (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    final controller = tester
        .widget<VideoPlayer>(
            find.byKey(const ValueKey('post-video-preview-player')))
        .controller;
    expect(controller.value.isPlaying, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(controller.value.isPlaying, isFalse);
    expect(platform.paused, contains(1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byTooltip('เล่นคลิป'), findsOneWidget);
    expect(controller.value.isPlaying, isFalse);
    expect(platform.played, [1]);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('a clip that does not open is tried once more by itself',
      (tester) async {
    platform = _PreviewVideoPlatform(failFirstInitialization: true);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp());
    await tester.pump();
    await tester.pump();
    expect(find.text('ยังเปิดคลิปไม่ได้'), findsNothing,
        reason: 'The first failure waits for the second try');
    expect(find.text('กำลังเปิดคลิป…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-preview-video-2')), findsOneWidget);
    expect(find.text('ยังเปิดคลิปไม่ได้'), findsNothing);
    expect(platform.played, isEmpty);
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1});
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1, 2: 1});
  });

  testWidgets('shows an actionable initialization failure and retries locally',
      (tester) async {
    platform = _PreviewVideoPlatform(failedInitializations: 2);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('ยังเปิดคลิปไม่ได้'), findsOneWidget);
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1, 2: 1});

    await tester.tap(find.text('ลองอีกครั้ง'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-preview-video-3')), findsOneWidget);
    expect(platform.sources, hasLength(3));
    expect(platform.played, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1, 2: 1, 3: 1});
  });

  testWidgets('a pressed retry that fails shows the failure without waiting',
      (tester) async {
    platform = _PreviewVideoPlatform(failedInitializations: 3);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ลองอีกครั้ง'));
    await tester.pump();
    await tester.pump();
    expect(find.text('ยังเปิดคลิปไม่ได้'), findsOneWidget,
        reason: 'Only the first opening tries twice by itself');
    expect(platform.sources, hasLength(3));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
  });

  testWidgets('the retry button reads white on the black preview',
      (tester) async {
    platform = _PreviewVideoPlatform(failedInitializations: 2);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp(theme: AppTheme.light));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final label = tester.element(find.text('ลองอีกครั้ง'));
    expect(DefaultTextStyle.of(label).style.color, Colors.white);
    final button = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('post-video-preview-retry')));
    expect(button.style!.side!.resolve(const {})!.color, Colors.white70);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
  });

  testWidgets('the failure text stays clear of the post side icons',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    platform = _PreviewVideoPlatform(failedInitializations: 2);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final rail = tester
        .getRect(find.byKey(const ValueKey('preview-tiktok-social-rail')));
    for (final text in const [
      'ยังเปิดคลิปไม่ได้',
      'ลองเปิดอีกครั้ง หรือกลับไปเลือกคลิปอื่น',
      'ลองอีกครั้ง',
    ]) {
      expect(tester.getRect(find.text(text)).right, lessThan(rail.left),
          reason: '"$text" must not run under the side icons');
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
  });

  testWidgets(
      'a local clip opens only once the other video work has stopped',
      (tester) async {
    final engineFree = Completer<void>();
    await tester
        .pumpWidget(_testApp(videoEngineFree: engineFree.future));
    await tester.pump(const Duration(seconds: 2));
    expect(platform.sources, isEmpty,
        reason: 'The phone video engine is still busy');
    expect(find.text('กำลังเปิดคลิป…'), findsOneWidget);

    engineFree.complete();
    await tester.pumpAndSettle();
    expect(platform.sources, hasLength(1));
    expect(find.byKey(const ValueKey('fake-preview-video-1')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
  });

  testWidgets('other video work that never stops delays the clip only a while',
      (tester) async {
    final engineFree = Completer<void>();
    await tester
        .pumpWidget(_testApp(videoEngineFree: engineFree.future));
    await tester.pump(const Duration(seconds: 7));
    expect(platform.sources, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(platform.sources, hasLength(1));
    expect(find.byKey(const ValueKey('fake-preview-video-1')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
  });

  testWidgets('closing while the video work stops never creates a player',
      (tester) async {
    final engineFree = Completer<void>();
    await tester
        .pumpWidget(_testApp(videoEngineFree: engineFree.future));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    engineFree.complete();
    await tester.pumpAndSettle();
    expect(platform.sources, isEmpty);
    expect(tester.takeException(), isNull);
  });

  group('error reports', () {
    late List<PostDeeHandledProblem> reported;

    setUp(() {
      reported = [];
      PostDeeHandledProblems.configure(
          (problem, stackTrace) async => reported.add(problem));
    });
    tearDown(() => PostDeeHandledProblems.configure(null));

    testWidgets('a clip that cannot open is reported once with its labels',
        (tester) async {
      platform = _PreviewVideoPlatform(failedInitializations: 3);
      VideoPlayerPlatform.instance = platform;
      final engineFree = Completer<void>()..complete();
      await tester
          .pumpWidget(_testApp(videoEngineFree: engineFree.future));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('ยังเปิดคลิปไม่ได้'), findsOneWidget);

      expect(reported, hasLength(1));
      expect(reported.single.kind, 'preview_open_failed');
      expect(reported.single.details, {
        'stage': 'open',
        'attempts': '2',
        'timed_out': 'no',
        'view': 'texture',
        'hdr': 'no',
        'video_engine': 'free',
        'error': 'invalid-video',
      });

      await tester.tap(find.text('ลองอีกครั้ง'));
      await tester.pumpAndSettle();
      expect(reported, hasLength(1), reason: 'One report per preview');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _settleNativeDisposal(tester);
    });

    testWidgets('a clip that opens on the second try is not reported',
        (tester) async {
      platform = _PreviewVideoPlatform(failFirstInitialization: true);
      VideoPlayerPlatform.instance = platform;
      await tester.pumpWidget(_testApp());
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fake-preview-video-2')), findsOneWidget);
      expect(reported, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _settleNativeDisposal(tester);
    });

    testWidgets('a clip that stops while playing is reported',
        (tester) async {
      await tester.pumpWidget(_testApp());
      await tester.pumpAndSettle();
      platform.events[1]!.addError(
        PlatformException(code: 'decoder-error', message: 'Decoder stopped'),
      );
      await tester.pumpAndSettle();
      expect(reported.single.details['stage'], 'playing');
      expect(reported.single.details['attempts'], '1');
      expect(reported.single.details['video_engine'], 'none');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _settleNativeDisposal(tester);
    });

    testWidgets('a sent post that cannot open is not reported',
        (tester) async {
      final sessions = PostDeeAuthSessionStore.instance;
      final original = sessions.session;
      addTearDown(() => original.isSignedIn
          ? sessions.signIn(original)
          : sessions.clear());
      sessions.signIn(AuthSession.authenticated(
          userId: 'preview-report-owner', idToken: 'local-token'));
      platform = _PreviewVideoPlatform(failFirstInitialization: true);
      VideoPlayerPlatform.instance = platform;
      await tester.pumpWidget(MaterialApp(
        home: PostVideoPreviewScreen.network(
          videoUrl: Uri.parse('https://media.example.test/post.mp4'),
          videoName: 'โพสต์.mp4',
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('ยังเปิดคลิปไม่ได้'), findsOneWidget,
          reason: 'An online preview shows its failure at once');
      expect(platform.sources, hasLength(1));
      expect(reported, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _settleNativeDisposal(tester);
    });
  });

  testWidgets(
      'times out a stalled player, tries again by itself and ignores the '
      'late result', (tester) async {
    final creationGate = Completer<void>();
    platform = _PreviewVideoPlatform(firstCreationGate: creationGate);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp());
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(find.text('ยังเปิดคลิปไม่ได้'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-preview-video-2')), findsOneWidget);

    creationGate.complete();
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(find.byKey(const ValueKey('fake-preview-video-1')), findsNothing);
    expect(find.byKey(const ValueKey('fake-preview-video-2')), findsOneWidget);
    expect(platform.disposeCounts[1], 1);
    expect(platform.played, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1, 2: 1});
  });

  testWidgets('releases a player that finishes initializing after exit once',
      (tester) async {
    final creationGate = Completer<void>();
    platform = _PreviewVideoPlatform(firstCreationGate: creationGate);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp());
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    creationGate.complete();
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1});
    expect(platform.played, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'replaces the local file without allowing a stale player to return',
      (tester) async {
    final creationGate = Completer<void>();
    platform = _PreviewVideoPlatform(firstCreationGate: creationGate);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp());
    await tester.pump();
    await tester.pumpWidget(_testApp(videoPath: 'replacement-clip.mp4'));
    await tester.pumpAndSettle();
    expect(platform.sources.last.uri, contains('replacement-clip.mp4'));
    expect(find.byKey(const ValueKey('fake-preview-video-2')), findsOneWidget);

    creationGate.complete();
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(find.byKey(const ValueKey('fake-preview-video-1')), findsNothing);
    expect(find.byKey(const ValueKey('fake-preview-video-2')), findsOneWidget);
    expect(platform.disposeCounts, {1: 1});
    expect(platform.played, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1, 2: 1});
  });

  testWidgets('recovers from a decoder error while playing without autoplay',
      (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    platform.events[1]!.addError(
      PlatformException(code: 'decoder-error', message: 'Decoder stopped'),
    );
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(find.text('ยังเปิดคลิปไม่ได้'), findsOneWidget);
    expect(platform.disposeCounts, {1: 1});

    await tester.tap(find.text('ลองอีกครั้ง'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-preview-video-2')), findsOneWidget);
    expect(platform.played, [1]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1, 2: 1});
  });

  testWidgets('keeps controls usable when a play command fails',
      (tester) async {
    platform = _PreviewVideoPlatform(failFirstPlay: true);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pumpAndSettle();
    expect(find.text('ยังเล่นคลิปไม่ได้ ลองอีกครั้ง'), findsOneWidget);
    expect(find.byTooltip('เล่นคลิป'), findsOneWidget);

    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    expect(platform.played, [1, 1]);
    expect(find.byTooltip('หยุดคลิป'), findsOneWidget);
    expect(find.text('ยังเล่นคลิปไม่ได้ ลองอีกครั้ง'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(platform.disposeCounts, {1: 1});
  });

  testWidgets(
      'a call window on top keeps the preview playable until the app leaves',
      (tester) async {
    // Owner 2026-12-14: during a Messenger video call the preview would not
    // play. Android reports inactive while another window, such as a call's
    // floating window, has focus and the preview is still on screen.
    addTearDown(() => _resumePreviewMotion(tester));
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
    await tester.pump();
    expect(platform.played, [1]);
    final controller = _previewController(tester);
    expect(controller.value.isPlaying, isTrue);
    // The player pauses once by itself while it opens.
    final pauses = platform.paused.length;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(controller.value.isPlaying, isTrue);
    expect(platform.paused, hasLength(pauses));

    // Leaving the app still pauses.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(controller.value.isPlaying, isFalse);
    expect(platform.paused, contains(1));
    _resumePreviewMotion(tester);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  test('a clip viewer counts as on screen until the app leaves', () {
    expect(postVideoStillOnScreen(null), isTrue);
    expect(postVideoStillOnScreen(AppLifecycleState.resumed), isTrue);
    expect(postVideoStillOnScreen(AppLifecycleState.inactive), isTrue);
    expect(postVideoStillOnScreen(AppLifecycleState.hidden), isFalse);
    expect(postVideoStillOnScreen(AppLifecycleState.paused), isFalse);
    expect(postVideoStillOnScreen(AppLifecycleState.detached), isFalse);
  });

  testWidgets('the seek bar shows up only once the clip is open',
      (tester) async {
    final gate = Completer<void>();
    platform = _PreviewVideoPlatform(firstCreationGate: gate);
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pump();
    expect(find.text('กำลังเปิดคลิป…'), findsOneWidget);
    expect(_seekBar, findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(_seekBar, findsOneWidget);
    expect(find.text('0:00'), findsOneWidget);
    expect(find.text('0:30'), findsOneWidget);
    expect(
        tester.getSemantics(_seekBar),
        isSemantics(
          label: 'เลื่อนเวลาคลิป',
          value: '0:00 / 0:30',
          isSlider: true,
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ));
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets(
      'a tap on the seek bar moves a paused clip there without playing it',
      (tester) async {
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    // The caption and the side icons sit above the bar.
    final barTop = tester.getRect(_seekBar).top;
    expect(tester.getRect(find.text('ข้อความเฉพาะ TikTok')).bottom,
        lessThanOrEqualTo(barTop));
    expect(
        tester
            .getRect(find.byKey(const ValueKey('preview-tiktok-social-rail')))
            .bottom,
        lessThanOrEqualTo(barTop));

    await tester.tap(_seekBar);
    await tester.pumpAndSettle();
    expect(platform.seeks.last, const Duration(seconds: 15));
    expect(find.text('0:15'), findsOneWidget);
    expect(_previewController(tester).value.position,
        const Duration(seconds: 15));
    expect(platform.played, isEmpty);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

    // Play starts from the chosen moment, not from the beginning.
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    expect(platform.played, [1]);
    expect(platform.seeks.last, const Duration(seconds: 15));
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets('dragging the seek bar holds a playing clip, then plays on',
      (tester) async {
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    final controller = _previewController(tester);
    expect(controller.value.isPlaying, isTrue);

    final gesture = await tester.startGesture(tester.getCenter(_seekBar));
    await gesture.moveBy(const Offset(24, 0));
    await tester.pump();
    expect(controller.value.isPlaying, isFalse);
    expect(platform.paused, contains(1));
    // The play mark stays hidden while the finger is down.
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    await gesture.moveBy(const Offset(24, 0));
    await tester.pump();
    final dragged = platform.seeks.last;
    expect(dragged, greaterThan(const Duration(seconds: 15)));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(platform.seeks.last, dragged);
    expect(controller.value.position, dragged);
    expect(controller.value.isPlaying, isTrue);
    expect(platform.played, [1, 1]);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets('a clip that never moves after play explains the call',
      (tester) async {
    // Android keeps a video still while a call holds the sound, yet the
    // player reports playing. The fake player's position never moves.
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    expect(find.byTooltip('หยุดคลิป'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(_stalledMessage), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text(_stalledMessage), findsOneWidget);
    expect(find.byTooltip('เล่นคลิป'), findsOneWidget);
    expect(_previewController(tester).value.isPlaying, isFalse);
    expect(platform.paused, contains(1));

    // Trying again clears the message.
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    expect(find.text(_stalledMessage), findsNothing);
    expect(platform.played, [1, 1]);
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets('a clip that keeps moving never shows the call message',
      (tester) async {
    await tester.pumpWidget(_testApp(postPreview: previewData()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    final pauses = platform.paused.length;
    for (var second = 1; second <= 8; second++) {
      platform.positions[1] = Duration(seconds: second);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text(_stalledMessage), findsNothing);
    expect(_previewController(tester).value.isPlaying, isTrue);
    expect(find.text('0:08'), findsOneWidget);
    expect(platform.paused, hasLength(pauses));
    await tester.pumpWidget(const SizedBox());
    await _settleNativeDisposal(tester);
  });

  testWidgets('stays usable on a narrow phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_testApp(textScale: 2));
    await tester.pumpAndSettle();
    expect(find.byTooltip('เล่นคลิป'), findsOneWidget);
    expect(find.text('พรีวิว'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    expect(platform.played, [1]);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'back returns to the composer and pauses then disposes the player',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => PostVideoPreviewScreen(
                      videoFile: File('local-selected-clip.mp4'),
                      videoName: 'คลิป.mp4',
                    ),
                  )),
                  child: const Text('สร้างโพสต์'),
                ),
              )),
    ));
    await tester.tap(find.text('สร้างโพสต์'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('เล่นคลิป'));
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _settleNativeDisposal(tester);
    expect(find.text('สร้างโพสต์'), findsOneWidget);
    expect(platform.paused, contains(1));
    expect(platform.disposeCounts, {1: 1});
  });

  group('an HDR clip', () {
    // A Flutter texture cannot show HDR, so on Android an HDR local clip
    // plays in a platform view (a SurfaceView) instead.
    final android = TargetPlatformVariant.only(TargetPlatform.android);

    testWidgets('plays in a platform view on Android', (tester) async {
      final probed = <String>[];
      await tester.pumpWidget(_testApp(probeHdr: (file) async {
        probed.add(file.path);
        return true;
      }));
      await tester.pumpAndSettle();
      expect(probed, ['local-selected-clip.mp4']);
      expect(platform.viewTypes, [VideoViewType.platformView]);
      expect(platform.sources.single.sourceType, DataSourceType.file);
      expect(find.byKey(const ValueKey('post-video-preview-player')),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
      await tester.pump();
      expect(platform.played, [1]);
      await tester.pumpWidget(const SizedBox());
      await _settleNativeDisposal(tester);
      expect(platform.disposeCounts, {1: 1});
    }, variant: android);

    testWidgets(
        'a platform view that cannot open tries the texture view next, '
        'and the report says so', (tester) async {
      final reported = <PostDeeHandledProblem>[];
      PostDeeHandledProblems.configure(
          (problem, stackTrace) async => reported.add(problem));
      addTearDown(() => PostDeeHandledProblems.configure(null));
      platform = _PreviewVideoPlatform(failedInitializations: 2);
      VideoPlayerPlatform.instance = platform;
      var probes = 0;
      await tester.pumpWidget(_testApp(probeHdr: (_) async {
        probes++;
        return true;
      }));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(platform.viewTypes,
          [VideoViewType.platformView, VideoViewType.textureView]);
      expect(probes, 1, reason: 'The second try needs no check');
      expect(reported.single.details['view'], 'texture');
      expect(reported.single.details['hdr'], 'yes');

      await tester.tap(find.text('ลองอีกครั้ง'));
      await tester.pumpAndSettle();
      expect(platform.viewTypes.last, VideoViewType.textureView,
          reason: 'A pressed retry keeps the view that can open');
      expect(find.byKey(const ValueKey('fake-preview-video-3')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _settleNativeDisposal(tester);
    }, variant: android);

    testWidgets('an SDR clip keeps the texture view on Android',
        (tester) async {
      var probes = 0;
      await tester.pumpWidget(_testApp(probeHdr: (_) async {
        probes += 1;
        return false;
      }));
      await tester.pumpAndSettle();
      expect(probes, 1);
      expect(platform.viewTypes, [VideoViewType.textureView]);
    }, variant: android);

    testWidgets('iOS keeps the texture view without checking the clip',
        (tester) async {
      var probed = false;
      await tester.pumpWidget(_testApp(probeHdr: (_) async {
        probed = true;
        return true;
      }));
      await tester.pumpAndSettle();
      expect(probed, isFalse);
      expect(platform.viewTypes, [VideoViewType.textureView]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('a network preview keeps the texture view', (tester) async {
      final sessions = PostDeeAuthSessionStore.instance;
      final original = sessions.session;
      addTearDown(() => sessions.signIn(original));
      sessions.signIn(
          AuthSession.authenticated(userId: 'preview-owner', idToken: 'token'));
      await tester.pumpWidget(MaterialApp(
          home: PostVideoPreviewScreen.network(
        videoUrl: Uri.parse('https://private-media.test/owned-video'),
        videoName: 'คลิปของโพสต์นี้',
      )));
      await tester.pumpAndSettle();
      expect(platform.sources.single.sourceType, DataSourceType.network);
      expect(platform.viewTypes, [VideoViewType.textureView]);
      await tester.pumpWidget(const SizedBox.shrink());
      await _settleNativeDisposal(tester);
    }, variant: android);

    testWidgets('a caller-supplied player factory is never second-guessed',
        (tester) async {
      var probed = false;
      await tester.pumpWidget(MaterialApp(
        home: PostVideoPreviewScreen(
          videoFile: File('local-selected-clip.mp4'),
          videoName: 'คลิป.mp4',
          controllerFactory: (file) => VideoPlayerController.file(file),
          probeHdr: (_) async {
            probed = true;
            return true;
          },
        ),
      ));
      await tester.pumpAndSettle();
      expect(probed, isFalse);
      expect(platform.viewTypes, [VideoViewType.textureView]);
      await tester.pumpWidget(const SizedBox());
      await _settleNativeDisposal(tester);
    }, variant: android);

    testWidgets('a failing check falls back to the texture view',
        (tester) async {
      await tester.pumpWidget(
          _testApp(probeHdr: (_) async => throw StateError('probe failed')));
      await tester.pumpAndSettle();
      expect(platform.viewTypes, [VideoViewType.textureView]);
      expect(find.byKey(const ValueKey('post-video-preview-player')),
          findsOneWidget);
    }, variant: android);

    testWidgets('a stalled check falls back to the texture view',
        (tester) async {
      final probe = Completer<bool>();
      await tester.pumpWidget(_testApp(probeHdr: (_) => probe.future));
      await tester.pump();
      expect(platform.sources, isEmpty);
      expect(find.text('กำลังเปิดคลิป…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(platform.viewTypes, [VideoViewType.textureView]);
      expect(find.byKey(const ValueKey('post-video-preview-player')),
          findsOneWidget);
      // A late answer cannot create a second player.
      probe.complete(true);
      await tester.pumpAndSettle();
      expect(platform.viewTypes, [VideoViewType.textureView]);
    }, variant: android);

    testWidgets('closing during the check never creates a player',
        (tester) async {
      final probe = Completer<bool>();
      await tester.pumpWidget(_testApp(probeHdr: (_) => probe.future));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      probe.complete(true);
      await tester.pumpAndSettle();
      expect(platform.sources, isEmpty);
      expect(tester.takeException(), isNull);
    }, variant: android);

    testWidgets('a retry during the check binds only the newest player',
        (tester) async {
      final probes = <Completer<bool>>[];
      Future<bool> probeHdr(File _) {
        final probe = Completer<bool>();
        probes.add(probe);
        return probe.future;
      }

      await tester.pumpWidget(MaterialApp(
        home: PostVideoPreviewScreen(
          key: const ValueKey('screen'),
          videoFile: File('first-clip.mp4'),
          videoName: 'คลิป.mp4',
          probeHdr: probeHdr,
        ),
      ));
      await tester.pump();
      await tester.pumpWidget(MaterialApp(
        home: PostVideoPreviewScreen(
          key: const ValueKey('screen'),
          videoFile: File('second-clip.mp4'),
          videoName: 'คลิป.mp4',
          probeHdr: probeHdr,
        ),
      ));
      await tester.pump();
      expect(probes, hasLength(2));
      probes.first.complete(true);
      await tester.pump();
      expect(platform.sources, isEmpty);
      probes.last.complete(false);
      await tester.pumpAndSettle();
      expect(platform.sources.single.uri, contains('second-clip.mp4'));
      expect(platform.viewTypes, [VideoViewType.textureView]);
      await tester.pumpWidget(const SizedBox());
      await _settleNativeDisposal(tester);
      expect(platform.disposeCounts, {1: 1});
    }, variant: android);

    testWidgets('an owner change during the check never creates a player',
        (tester) async {
      final sessions = PostDeeAuthSessionStore.instance;
      final original = sessions.session;
      addTearDown(() => sessions.signIn(original));
      final owner = AuthSession.authenticated(
          userId: 'preview-hdr-owner', idToken: 'local-token');
      sessions.signIn(owner);
      final probe = Completer<bool>();
      await tester.pumpWidget(_testApp(
          postPreview: PublishPostPreviewData(caption: 'แคปชั่น', channels: [
            const PublishPostPreviewChannel(
              platform: SocialPlatform.tiktok,
              caption: 'ข้อความเฉพาะ TikTok',
              displayName: '@seller',
            ),
          ]),
          probeHdr: (_) => probe.future));
      await tester.pump();
      sessions.signIn(AuthSession.authenticated(
          userId: 'preview-other-owner', idToken: 'other-token'));
      sessions.signIn(owner);
      await tester.pump();
      probe.complete(true);
      await tester.pumpAndSettle();
      expect(platform.sources, isEmpty);
      expect(find.text('ข้อความเฉพาะ TikTok'), findsNothing);
      expect(
          find.byKey(const ValueKey('post-video-preview-player')), findsNothing);
    }, variant: android);
  });
}
