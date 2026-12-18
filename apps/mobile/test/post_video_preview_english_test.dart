import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_post_preview.dart';
// Replaces video_player's native platform implementation for these tests.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class PreviewEnglishPlatform extends VideoPlayerPlatform {
  bool failFirstInitialization = false;

  /// The first this many players fail to open.
  int failedInitializations = 0;
  bool failNextPlay = false;
  bool failNextVolume = false;
  Completer<void>? firstCreationGate;
  Completer<void>? volumeGate;
  Completer<void>? seekGate;
  Duration duration = const Duration(seconds: 30);
  // The stored size the player reports, as Android's player does.
  Size size = const Size(1080, 1920);
  final sources = <DataSource>[];
  final events = <int, StreamController<VideoEvent>>{};
  final disposeCounts = <int, int>{};
  final positions = <int, Duration>{};
  final played = <int>[];
  final paused = <int>[];
  final seeks = <Duration>[];
  final volumes = <({int playerId, double volume})>[];

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final playerId = sources.length + 1;
    sources.add(options.dataSource);
    if (playerId == 1) await firstCreationGate?.future;
    positions[playerId] = Duration.zero;
    events[playerId] = StreamController<VideoEvent>(onListen: () {
      if ((failFirstInitialization && playerId == 1) ||
          playerId <= failedInitializations) {
        events[playerId]!.addError(PlatformException(
            code: 'fake-invalid-video', message: 'Fake invalid video'));
      } else {
        events[playerId]!.add(VideoEvent(
            eventType: VideoEventType.initialized,
            duration: duration,
            size: size));
      }
    });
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
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {
    volumes.add((playerId: playerId, volume: volume));
    if (failNextVolume) {
      failNextVolume = false;
      throw StateError('fake volume unavailable');
    }
    await volumeGate?.future;
  }

  @override
  Future<void> play(int playerId) async {
    played.add(playerId);
    if (failNextPlay) {
      failNextPlay = false;
      throw StateError('fake play unavailable');
    }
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
      key: ValueKey('preview-english-player-${options.playerId}'),
      color: Colors.blue);
}

final previewEnglishData =
    PublishPostPreviewData(caption: 'แคปชั่นหลักของลูกค้า', channels: [
  PublishPostPreviewChannel(
      platform: SocialPlatform.tiktok,
      caption: 'แคปชั่น TikTok ของลูกค้า',
      displayName: 'ร้าน TikTok ภาษาไทย'),
  PublishPostPreviewChannel(
      platform: SocialPlatform.youtubeShorts,
      caption: 'คำอธิบาย YouTube ภาษาไทย',
      displayName: 'ช่องของลูกค้า',
      title: 'ชื่อวิดีโอที่ลูกค้าตั้งเอง'),
]);

class PreviewEnglishFixture {
  PreviewEnglishFixture(
      {Locale locale = const Locale('en'),
      this.dark = false,
      this.scale = 1,
      this.immersive = false})
      : language = ValueNotifier(locale);
  final ValueNotifier<Locale> language;
  final bool dark;
  final double scale;
  final bool immersive;
  final platform = PreviewEnglishPlatform();
  String localPath = 'fake-selected-preview.mp4';
  String videoName = 'คลิปสินค้าของฉัน.mp4';
  Uri? networkUrl;
  AuthSessionBinding? ownerSession;
  bool reducedMotion = true;
  bool tickerEnabled = true;
  bool bareMaterialApp = false;
  PublishPostPreviewData data = previewEnglishData;
  VideoPlayerPlatform? _previousPlatform;

  Widget screen() => networkUrl == null
      ? PostVideoPreviewScreen(
          videoFile: File(localPath),
          videoName: videoName,
          postPreview: immersive ? data : null,
          ownerSession: ownerSession)
      : PostVideoPreviewScreen.network(
          videoUrl: networkUrl!, videoName: videoName);

  Widget app() => ValueListenableBuilder<Locale>(
      valueListenable: language,
      builder: (_, locale, __) {
        AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
        return MaterialApp(
            locale: locale,
            supportedLocales: PostDeeLocalizations.supportedLocales,
            localizationsDelegates: [
              if (!bareMaterialApp) PostDeeLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: reducedMotion),
                child: TickerMode(enabled: tickerEnabled, child: child!)),
            home: screen());
      });

  Future<void> mount(WidgetTester tester, {bool settle = true}) async {
    _previousPlatform ??= VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform;
    await tester.pumpWidget(app());
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }

  void dispose() {
    if (_previousPlatform != null) {
      VideoPlayerPlatform.instance = _previousPlatform!;
    }
    language.dispose();
  }
}

Future<void> loadPreviewEnglishFonts() async {
  final loader = FontLoader('Anuphan');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/anuphan/Anuphan-$weight.ttf'));
  }
  await loader.load();
}

void expectPreviewEnglishReadable(WidgetTester tester, Finder finder) {
  expect(finder, findsOneWidget);
  final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: finder, matching: find.byType(RichText)).first);
  final details =
      '${tester.widget<Text>(finder).data}: size=${paragraph.size}, '
      'intrinsicWidth=${paragraph.getMaxIntrinsicWidth(double.infinity)}, '
      'rect=${tester.getRect(finder)}';
  expect(paragraph.didExceedMaxLines, isFalse, reason: details);
  expect(
      paragraph.size.height,
      greaterThanOrEqualTo(
          paragraph.getMinIntrinsicHeight(paragraph.size.width) - .5),
      reason: details);
}

void main() {
  late AuthSession previous;
  setUpAll(loadPreviewEnglishFonts);
  setUp(() {
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'preview-english-owner'));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.signIn(previous));

  testWidgets('English clip-only preview uses the review look and labels',
      (tester) async {
    final fixture = PreviewEnglishFixture();
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('Watch video'), findsNothing);
    expect(find.byTooltip('Play video'), findsOneWidget);
    expect(find.byTooltip('Restart video'), findsNothing);
    expect(find.byTooltip('Mute preview'), findsNothing);
    expect(find.byTooltip('Adjust preview volume'), findsNothing);
    // Owner 2026-12-14: the only slider is the seek bar along the bottom.
    expect(find.byType(Slider), findsOneWidget);
    expect(
        tester.getSemantics(
            find.byKey(const ValueKey('post-video-preview-seek'))),
        isSemantics(
            label: 'Seek video', value: '0:00 / 0:30', isSlider: true));
    expect(fixture.platform.sources.single.sourceType, DataSourceType.file);
    expect(fixture.platform.played, isEmpty);
  });

  testWidgets('English loading follows locale without creating another player',
      (tester) async {
    final gate = Completer<void>();
    final fixture = PreviewEnglishFixture(locale: const Locale('th'));
    fixture.platform.firstCreationGate = gate;
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester, settle: false);
    expect(find.text('กำลังเปิดคลิป…'), findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pump();
    expect(find.text('Opening video…'), findsOneWidget);
    expect(fixture.platform.sources, hasLength(1));
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('post-video-preview-player')),
        findsOneWidget);
  });

  testWidgets('English initialization failure offers an actionable local retry',
      (tester) async {
    final fixture = PreviewEnglishFixture();
    // A local clip is tried twice by itself before the failure shows.
    fixture.platform.failedInitializations = 2;
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Could not open this video'), findsOneWidget);
    expect(
        find.text('Try opening it again, or go back and choose another video.'),
        findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('post-video-preview-retry')));
    await tester.pumpAndSettle();
    expect(fixture.platform.sources, hasLength(3));
    expect(find.byKey(const ValueKey('post-video-preview-player')),
        findsOneWidget);
    expect(fixture.platform.played, isEmpty);
  });

  testWidgets(
      'English play and pause names follow actual playback without autoplay',
      (tester) async {
    final fixture = PreviewEnglishFixture();
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    await tester.tap(find.byTooltip('Play video'));
    await tester.pump();
    expect(fixture.platform.played, [1]);
    expect(find.byTooltip('Pause video'), findsOneWidget);
    await tester.tap(find.byTooltip('Pause video'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Play video'), findsOneWidget);
    expect(fixture.platform.paused, contains(1));
    expect(fixture.platform.sources, hasLength(1));
  });

  testWidgets('ready preview changes locale while keeping the same player',
      (tester) async {
    final fixture = PreviewEnglishFixture(locale: const Locale('th'));
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    expect(find.byTooltip('เล่นคลิป'), findsOneWidget);
    expect(find.text('พรีวิว'), findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Play video'), findsOneWidget);
    expect(find.text('Preview'), findsOneWidget);
    expect(fixture.platform.sources, hasLength(1));
    expect(fixture.platform.disposeCounts, isEmpty);
    expect(fixture.platform.played, isEmpty);
  });

  testWidgets(
      'stored play failure changes language without another play command',
      (tester) async {
    final fixture = PreviewEnglishFixture(locale: const Locale('th'));
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    fixture.platform.failNextPlay = true;
    await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
    await tester.pumpAndSettle();
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Could not play this video. Try again.'), findsOneWidget);
    expect(fixture.platform.played, [1]);
    expect(fixture.platform.sources, hasLength(1));
    expect(find.byTooltip('Play video'), findsOneWidget);
  });

  testWidgets('plain MaterialApp retains the original Thai preview labels',
      (tester) async {
    final fixture = PreviewEnglishFixture()..bareMaterialApp = true;
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    expect(find.text('พรีวิว'), findsOneWidget);
    expect(find.byTooltip('เล่นคลิป'), findsOneWidget);
    expect(find.text('Preview'), findsNothing);
  });

  testWidgets(
      'immersive English preview keeps the raw first channel caption only',
      (tester) async {
    final fixture = PreviewEnglishFixture(immersive: true);
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('แคปชั่น TikTok ของลูกค้า'), findsOneWidget);
    expect(find.text('ร้าน TikTok ภาษาไทย'), findsOneWidget);
    expect(find.text('คำอธิบาย YouTube ภาษาไทย'), findsNothing);
    expect(find.byKey(const ValueKey('preview-platform-YOUTUBE_SHORTS')),
        findsNothing);
    expect(find.byTooltip('Adjust preview volume'), findsNothing);
    expect(find.byKey(const ValueKey('preview-info-toggle')), findsNothing);
    expect(fixture.platform.sources, hasLength(1));
    expect(fixture.platform.played, isEmpty);
  });

  testWidgets('immersive English preview keeps a raw YouTube title',
      (tester) async {
    final fixture = PreviewEnglishFixture(immersive: true)
      ..data = PublishPostPreviewData(
          caption: 'แคปชั่นหลักของลูกค้า',
          channels: [previewEnglishData.channels.last]);
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    expect(find.text('คำอธิบาย YouTube ภาษาไทย'), findsOneWidget);
    expect(find.text('ชื่อวิดีโอที่ลูกค้าตั้งเอง'), findsOneWidget);
  });

  testWidgets('immersive locale switch preserves the playing state',
      (tester) async {
    final fixture =
        PreviewEnglishFixture(locale: const Locale('th'), immersive: true);
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    await tester.tap(find.byKey(const ValueKey('post-video-preview-play')));
    await tester.pump();
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Preview'), findsOneWidget);
    expect(fixture.platform.played, [1]);
    expect(fixture.platform.sources, hasLength(1));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is Semantics && widget.properties.label == 'Pause video'),
        findsOneWidget);
  });

  testWidgets(
      'a raw caption equal to a Thai interface key is never translated',
      (tester) async {
    final fixture = PreviewEnglishFixture(immersive: true)
      ..data = PublishPostPreviewData(caption: 'พรีวิว', channels: const [
        PublishPostPreviewChannel(
            platform: SocialPlatform.tiktok,
            caption: 'พรีวิว',
            displayName: 'ร้านของลูกค้า'),
      ]);
    addTearDown(fixture.dispose);
    addTearDown(() => fixture.close(tester));
    await fixture.mount(tester);
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('พรีวิว'), findsOneWidget);
    expect(fixture.platform.sources.single.uri, contains(fixture.localPath));
  });

  for (final dark in [false, true]) {
    for (final immersive in [false, true]) {
      testWidgets(
          'narrow real-font 2x ${immersive ? 'post' : 'clip-only'} preview remains readable ${dark ? 'dark' : 'light'}',
          (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final fixture =
            PreviewEnglishFixture(dark: dark, scale: 2, immersive: immersive);
        addTearDown(fixture.dispose);
        addTearDown(() => fixture.close(tester));
        await fixture.mount(tester);
        expectPreviewEnglishReadable(tester, find.text('Preview'));
        final title = tester.getRect(find.text('Preview'));
        expect(title.left, greaterThanOrEqualTo(0));
        expect(title.right, lessThanOrEqualTo(320));
        final play = find.byKey(const ValueKey('post-video-preview-play'));
        expect(play.hitTestable(), findsOneWidget);
        await tester.tap(play);
        await tester.pump();
        expect(fixture.platform.played, [1]);
        expect(fixture.platform.sources, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
        'narrow real-font 2x initialization error is actionable ${dark ? 'dark' : 'light'}',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = PreviewEnglishFixture(dark: dark, scale: 2);
      fixture.platform.failedInitializations = 2;
      addTearDown(fixture.dispose);
      addTearDown(() => fixture.close(tester));
      await fixture.mount(tester);
      // The clip's own second try comes first.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      for (final value in [
        'Could not open this video',
        'Try opening it again, or go back and choose another video.',
        'Try again'
      ]) {
        final text = find.text(value);
        await tester.ensureVisible(text);
        await tester.pumpAndSettle();
        expectPreviewEnglishReadable(tester, text);
      }
      final retry = find.byKey(const ValueKey('post-video-preview-retry'));
      expect(retry.hitTestable(), findsOneWidget);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('post-video-preview-player')),
          findsOneWidget);
      expect(fixture.platform.sources, hasLength(3));
      expect(tester.takeException(), isNull);
    });
  }
}
