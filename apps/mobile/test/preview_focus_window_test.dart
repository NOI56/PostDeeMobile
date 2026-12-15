import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_screen.dart';
import 'package:video_player/video_player.dart';
// Replaces the native interface already used by video_player.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'video_trim_screen_test.dart' show VideoTrimHarness;

// Android reports `inactive` while another window has focus over the app: a
// call's floating window, a chat bubble or a floating app window. The owner
// could not play a preview from the Play Store app with nothing but such a
// window on screen (2026-12-15), so every clip viewer treats it as on screen.

PostSummaryResult _post({Uri? videoUrl}) => PostSummaryResult(
      id: 'focus-window-post',
      caption: 'Product video',
      videoS3Key: '',
      platforms: const ['YOUTUBE_SHORTS'],
      status: 'PUBLISHED',
      createdAt: DateTime(2026, 12, 15, 9),
      platformResults: const [],
      videoUrl: videoUrl,
    );

class _Client extends PostDeeApiClient {
  _Client(this.latest);
  final PostSummaryResult latest;
  final reads = <bool>[];

  @override
  Future<PostSummaryResult?> getPostById(String postId,
      {bool includeMedia = false}) async {
    reads.add(includeMedia);
    return latest;
  }
}

class _VideoPlatform extends VideoPlayerPlatform {
  final sources = <DataSource>[];
  final events = <int, StreamController<VideoEvent>>{};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = sources.length + 1;
    sources.add(options.dataSource);
    events[id] = StreamController<VideoEvent>(onListen: () {
      events[id]!.add(VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 10),
          size: const Size(1080, 1920)));
    });
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async => events[playerId]?.close();

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.blue);
}

/// Keeps the detail page's still frame off the fake platform.
class _FrameController extends VideoPlayerController {
  _FrameController() : super.asset('fake-frame.mp4');

  @override
  Future<void> initialize() async {}
}

Widget _app(Widget home) => MaterialApp(
      locale: const Locale('en'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: home,
    );

void _focusElsewhere(WidgetTester tester) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  addTearDown(() =>
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
}

void main() {
  final sessions = PostDeeAuthSessionStore.instance;
  late AuthSession previous;
  setUp(() {
    previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: 'focus-owner', idToken: 'focus-token'));
  });
  tearDown(() {
    previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
  });

  testWidgets('a sent post opens its video under another window',
      (tester) async {
    final oldPlatform = VideoPlayerPlatform.instance;
    final player = _VideoPlatform();
    VideoPlayerPlatform.instance = player;
    addTearDown(() => VideoPlayerPlatform.instance = oldPlatform);
    final fresh = Uri.parse('https://fixture.invalid/fresh.mp4');
    final api = _Client(_post(videoUrl: fresh));
    await tester.pumpWidget(_app(PostDetailScreen(
        post: _post(videoUrl: Uri.parse('https://fixture.invalid/old.mp4')),
        apiClient: api,
        createVideoThumbnailController: (_) => _FrameController())));
    await tester.pumpAndSettle();
    _focusElsewhere(tester);
    await tester.pump();

    final preview = find.byKey(const ValueKey('post-detail-preview'));
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await tester.tap(preview);
    await tester.pumpAndSettle();

    // One read on opening, one fresh re-sign for the tap.
    expect(api.reads, [true, true]);
    expect(find.byType(PostVideoPreviewScreen), findsOneWidget);
    expect(player.sources.map((source) => source.uri), [fresh.toString()]);
    expect(find.textContaining('not ready'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the part trimmer keeps playing under another window',
      (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open(rules: {
      SocialPlatform.youtubeShorts:
          platformVideoDurationRule(SocialPlatform.youtubeShorts)!,
    }, initialRanges: {
      SocialPlatform.youtubeShorts:
          const ChannelTrimRange(startSeconds: 10, endSeconds: 100),
    });
    await h.tap('video-trim-play');
    expect(h.platform.played, [1]);
    final pauses = h.platform.paused.length;

    _focusElsewhere(tester);
    await tester.pump();
    expect(h.platform.paused, hasLength(pauses),
        reason: 'a window on top is not leaving the app');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(h.platform.paused.length, greaterThan(pauses));
    await h.close();
  });
}
