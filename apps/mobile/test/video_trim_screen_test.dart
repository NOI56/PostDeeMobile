import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/video_scrubbing.dart';
import 'package:postdee_mobile/features/uploader/video_trim_screen.dart';
// Reuses video_player's existing platform fake; no native player is started.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'post_video_preview_english_test.dart' show PreviewEnglishPlatform;

/// A 1×1 transparent PNG, enough for an [Image.memory] still.
final videoTrimTestPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

PlatformVideoDurationRule _rule(SocialPlatform platform) =>
    platformVideoDurationRule(platform)!;

final _shorts = {
  SocialPlatform.youtubeShorts: _rule(SocialPlatform.youtubeShorts)
};
final _facebook = {
  SocialPlatform.facebookReels: _rule(SocialPlatform.facebookReels)
};
final _both = {..._shorts, ..._facebook};

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

class VideoTrimHarness {
  VideoTrimHarness(this.tester);

  final WidgetTester tester;
  final results = <Map<SocialPlatform, ChannelTrimRange>?>[];
  final platform = PreviewEnglishPlatform()
    ..duration = const Duration(seconds: 252);
  final frameRequests = <int>[];
  VideoPlayerPlatform? _previousPlatform;

  Future<void> open({
    String locale = 'th',
    bool dark = false,
    double scale = 1,
    Size size = const Size(390, 844),
    double source = 252,
    Map<SocialPlatform, PlatformVideoDurationRule>? rules,
    Map<SocialPlatform, ChannelTrimRange> initialRanges = const {},
    SocialPlatform? initialPlatform,
    double? frameRate,
    VideoTrimFrameSource? frameSource,
  }) async {
    _previousPlatform = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = _previousPlatform!);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
    addTearDown(() => AppTheme.applyThemeMode(ThemeMode.light));
    await tester.pumpWidget(MaterialApp(
      locale: Locale(locale),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                results.add(await showVideoTrimScreen(
                  context,
                  videoFile: File('trim-source.mp4'),
                  sourceDurationSeconds: source,
                  rules: rules ?? _both,
                  initialRanges: initialRanges,
                  initialPlatform: initialPlatform,
                  frameRate: frameRate,
                  frameSource: frameSource ??
                      (file, timeMs) async {
                        frameRequests.add(timeMs);
                        return videoTrimTestPng;
                      },
                ));
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(String value) async {
    await tester.ensureVisible(key(value));
    await tester.pumpAndSettle();
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  Future<void> drag(String value, double dx) async {
    await tester.ensureVisible(key('video-trim-window'));
    await tester.pumpAndSettle();
    await tester.drag(key(value), Offset(dx, 0));
    await tester.pumpAndSettle();
  }

  String text(String value) {
    final widget = tester.widget<Text>(key(value));
    return _plain(widget.data ?? widget.textSpan!.toPlainText());
  }

  bool enabled(String value) =>
      tester.widget<ButtonStyleButton>(key(value)).onPressed != null;

  bool iconEnabled(String value) =>
      tester.widget<IconButton>(key(value)).onPressed != null;

  Future<Map<SocialPlatform, ChannelTrimRange>> confirm() async {
    await tap('video-trim-confirm');
    expect(results, hasLength(1));
    return results.single!;
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {});
    await tester.pump();
  }
}

void main() {
  late AuthSession previous;
  setUp(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: 'trim-owner', idToken: 'trim-token'));
  });
  tearDown(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
  });

  testWidgets('ranges start automatic and confirm returns every channel',
      (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open();
    expect(h.key('video-trim-screen'), findsOneWidget);
    // The first channel in SocialPlatform.values order is shown first.
    expect(h.text('video-trim-range-label'), 'เริ่ม 0:00.0 · จบ 2:59.5');
    expect(h.text('video-trim-length-label'), 'ใช้ 2:59.5 จากสูงสุด 2:59.5');
    expect(h.key('video-trim-channel-YOUTUBE_SHORTS'), findsOneWidget);
    await h.tap('video-trim-channel-FACEBOOK_REELS');
    expect(h.text('video-trim-range-label'), 'เริ่ม 0:00.0 · จบ 1:29.5');
    expect(h.text('video-trim-length-label'), 'ใช้ 1:29.5 จากสูงสุด 1:29.5');
    final result = await h.confirm();
    expect(result, {
      SocialPlatform.youtubeShorts:
          const ChannelTrimRange(startSeconds: 0, endSeconds: 179.5),
      SocialPlatform.facebookReels:
          const ChannelTrimRange(startSeconds: 0, endSeconds: 89.5),
    });
    await h.close();
  });

  testWidgets('a valid initial range is kept and an invalid one is replaced',
      (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open(
      initialPlatform: SocialPlatform.facebookReels,
      initialRanges: {
        SocialPlatform.facebookReels:
            const ChannelTrimRange(startSeconds: 30, endSeconds: 100),
        SocialPlatform.youtubeShorts:
            const ChannelTrimRange(startSeconds: 0, endSeconds: 200),
      },
    );
    expect(h.text('video-trim-range-label'), 'เริ่ม 0:30.0 · จบ 1:40.0');
    final result = await h.confirm();
    expect(result[SocialPlatform.facebookReels],
        const ChannelTrimRange(startSeconds: 30, endSeconds: 100));
    expect(result[SocialPlatform.youtubeShorts],
        const ChannelTrimRange(startSeconds: 0, endSeconds: 179.5));
    await h.close();
  });

  testWidgets('the end handle stops at the limit and never moves the start',
      (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open(rules: _shorts);
    expect(h.key('video-trim-same-range'), findsNothing);
    expect(h.key('video-trim-channel-YOUTUBE_SHORTS'), findsNothing);
    await h.drag('video-trim-handle-start', 60);
    final afterStart = h.text('video-trim-range-label');
    expect(afterStart, isNot('เริ่ม 0:00.0 · จบ 2:59.5'));
    expect(afterStart, endsWith('จบ 2:59.5'));
    await h.drag('video-trim-handle-end', 2000);
    expect(h.text('video-trim-length-label'), 'ใช้ 2:59.5 จากสูงสุด 2:59.5');
    final result = (await h.confirm())[SocialPlatform.youtubeShorts]!;
    expect(result.startSeconds, greaterThan(0));
    expect(result.durationSeconds, closeTo(179.5, 0.000001));
    expect(result.endSeconds, lessThan(252));
    expect(
        validateChannelTrimRange(result,
            sourceDurationSeconds: 252,
            rule: _rule(SocialPlatform.youtubeShorts)),
        isNull);
    await h.close();
  });

  testWidgets('the start handle stops at the shortest part', (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open(rules: _facebook);
    await h.drag('video-trim-handle-start', 2000);
    final result = (await h.confirm())[SocialPlatform.facebookReels]!;
    // Facebook needs at least 3 seconds; the end stays where it was.
    expect(result.endSeconds, 89.5);
    expect(result.durationSeconds, closeTo(3, 0.000001));
    await h.close();
  });

  testWidgets('dragging the window moves both ends and stops at the clip end',
      (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open(rules: _shorts);
    await h.drag('video-trim-window', 2000);
    expect(h.text('video-trim-range-label'), 'เริ่ม 1:12.5 · จบ 4:12.0');
    expect(h.text('video-trim-length-label'), 'ใช้ 2:59.5 จากสูงสุด 2:59.5');
    await h.drag('video-trim-window', -40);
    final moved = h.text('video-trim-range-label');
    expect(moved, isNot('เริ่ม 1:12.5 · จบ 4:12.0'));
    await h.drag('video-trim-window', -2000);
    expect(h.text('video-trim-range-label'), 'เริ่ม 0:00.0 · จบ 2:59.5');
    await h.close();
  });

  testWidgets('nudges move one frame and stop at the limits', (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open(rules: _facebook, frameRate: 25);
    // Automatic 0–89.5: the start cannot go earlier and the end is at the
    // longest part already.
    expect(h.iconEnabled('video-trim-start-earlier'), isFalse);
    expect(h.iconEnabled('video-trim-end-later'), isFalse);
    expect(h.iconEnabled('video-trim-start-later'), isTrue);
    expect(h.iconEnabled('video-trim-end-earlier'), isTrue);
    await h.tap('video-trim-end-earlier');
    await h.tap('video-trim-end-earlier');
    expect(h.text('video-trim-range-label'), 'เริ่ม 0:00.0 · จบ 1:29.4');
    expect(h.iconEnabled('video-trim-end-later'), isTrue);
    await h.tap('video-trim-end-later');
    await h.tap('video-trim-start-later');
    await h.tap('video-trim-start-later');
    await h.tap('video-trim-start-earlier');
    final result = (await h.confirm())[SocialPlatform.facebookReels]!;
    expect(result.startSeconds, closeTo(0.04, 0.000001));
    expect(result.endSeconds, closeTo(89.46, 0.000001));
    await h.close();
  });

  testWidgets('an unknown frame rate nudges by a 30 fps frame', (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open(rules: _facebook, frameRate: double.nan);
    await h.tap('video-trim-start-later');
    final result = (await h.confirm())[SocialPlatform.facebookReels]!;
    expect(result.startSeconds, closeTo(1 / 30, 0.000001));
    await h.close();
  });

  testWidgets('the same-part switch shares one range within the smallest max',
      (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open();
    final toggle =
        tester.widget<SwitchListTile>(h.key('video-trim-same-range'));
    expect(toggle.value, isFalse);
    await h.tap('video-trim-same-range');
    expect(tester.widget<SwitchListTile>(h.key('video-trim-same-range')).value,
        isTrue);
    expect(h.key('video-trim-channel-YOUTUBE_SHORTS'), findsNothing);
    expect(h.text('video-trim-length-label'), 'ใช้ 1:29.5 จากสูงสุด 1:29.5');
    await h.drag('video-trim-handle-end', 2000);
    expect(h.text('video-trim-length-label'), 'ใช้ 1:29.5 จากสูงสุด 1:29.5');
    await h.drag('video-trim-window', 80);
    final result = await h.confirm();
    final shorts = result[SocialPlatform.youtubeShorts]!;
    expect(result[SocialPlatform.facebookReels], shorts);
    expect(shorts.startSeconds, greaterThan(0));
    expect(shorts.durationSeconds, closeTo(89.5, 0.000001));
    for (final entry in result.entries) {
      expect(
          validateChannelTrimRange(entry.value,
              sourceDurationSeconds: 252, rule: _both[entry.key]!),
          isNull);
    }
    await h.close();
  });

  testWidgets('equal initial ranges open with the same-part switch on',
      (tester) async {
    final h = VideoTrimHarness(tester);
    const shared = ChannelTrimRange(startSeconds: 5, endSeconds: 60);
    await h.open(initialRanges: {
      SocialPlatform.youtubeShorts: shared,
      SocialPlatform.facebookReels: shared,
    });
    expect(tester.widget<SwitchListTile>(h.key('video-trim-same-range')).value,
        isTrue);
    await h.tap('video-trim-same-range');
    expect(h.key('video-trim-channel-FACEBOOK_REELS'), findsOneWidget);
    final result = await h.confirm();
    expect(result.values.toSet(), {shared});
    await h.close();
  });

  testWidgets('close returns null', (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open();
    await h.tap('video-trim-close');
    expect(h.results, [null]);
    expect(h.key('video-trim-screen'), findsNothing);
  });

  testWidgets('an account change blocks confirming', (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open();
    expect(h.enabled('video-trim-confirm'), isTrue);
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'another-owner', idToken: 'another-token'));
    await tester.pumpAndSettle();
    expect(h.key('video-trim-owner-changed'), findsOneWidget);
    expect(find.text('บัญชี PostDee ที่ใช้งานเปลี่ยนแล้ว กรุณาเปิดคลิปอีกครั้ง'),
        findsOneWidget);
    expect(h.enabled('video-trim-confirm'), isFalse);
    expect(h.key('video-trim-play'), findsNothing);
    expect(
        find.byKey(const ValueKey('preview-english-player-1')), findsNothing);
    expect(h.iconEnabled('video-trim-start-later'), isFalse);
    // The stills belong to the previous account and are cleared.
    expect(h.key('video-trim-frame-0'), findsNothing);
    await tester.tap(h.key('video-trim-confirm'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(h.results, isEmpty);
    await h.tap('video-trim-close');
    expect(h.results, [null]);
    await h.close();
  });

  testWidgets('a binding that is already stale never offers ranges',
      (tester) async {
    final stale = PostDeeAuthSessionStore.instance.captureSession();
    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'later', idToken: 'later-token'));
    final h = VideoTrimHarness(tester);
    _previousPlatformGuard(tester);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      locale: const Locale('th'),
      home: VideoTrimScreen(
        videoFile: File('trim-source.mp4'),
        sourceDurationSeconds: 252,
        rules: _both,
        ownerSession: stale,
        frameSource: (_, __) async => videoTrimTestPng,
      ),
    ));
    await tester.pumpAndSettle();
    expect(h.key('video-trim-owner-changed'), findsOneWidget);
    expect(h.enabled('video-trim-confirm'), isFalse);
    expect(h.key('video-trim-frame-0'), findsNothing);
    await h.close();
  });

  testWidgets('stills load across the whole clip; failures stay placeholders',
      (tester) async {
    final h = VideoTrimHarness(tester);
    final requested = <int>[];
    await h.open(frameSource: (file, timeMs) async {
      requested.add(timeMs);
      // The slot of this time: stills are read from the middle outwards.
      final index = (timeMs / 252000 * 9).floor();
      if (index.isEven) throw StateError('no still');
      return index == 3 ? null : videoTrimTestPng;
    });
    expect(requested, hasLength(9));
    expect(requested.reduce(math.min), lessThan(20000));
    expect(requested.reduce(math.max), greaterThan(230000));
    for (var i = 0; i < 9; i++) {
      final loaded = i.isOdd && i != 3;
      expect(
          h.key('video-trim-frame-$i'), loaded ? findsOneWidget : findsNothing,
          reason: 'still $i');
      expect(h.key('video-trim-frame-placeholder-$i'),
          loaded ? findsNothing : findsOneWidget,
          reason: 'placeholder $i');
    }
    expect(tester.takeException(), isNull);
    await h.close();
  });

  testWidgets('stills load three at a time and each lands in its own slot',
      (tester) async {
    final h = VideoTrimHarness(tester);
    final pending = <int, Completer<Uint8List?>>{};
    var inFlight = 0;
    var maxInFlight = 0;
    await h.open(frameSource: (file, timeMs) {
      inFlight++;
      maxInFlight = math.max(maxInFlight, inFlight);
      final answer = Completer<Uint8List?>();
      pending[timeMs] = answer;
      return answer.future.whenComplete(() => inFlight--);
    });
    expect(pending, hasLength(3));
    expect(inFlight, 3);

    // Answer the newest request first each time, so stills finish out of
    // order and must still land in the slot of their own time.
    final answered = <int>{};
    while (answered.length < pending.length) {
      final timeMs = pending.keys.where((t) => !answered.contains(t)).last;
      answered.add(timeMs);
      pending[timeMs]!.complete(videoTrimTestPng);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(pending, hasLength(9));
    expect(maxInFlight, 3);
    final times = pending.keys.toList()..sort();
    expect(times.first, lessThan(20000));
    expect(times.last, greaterThan(230000));
    for (var i = 0; i < 9; i++) {
      expect(h.key('video-trim-frame-$i'), findsOneWidget, reason: 'still $i');
    }
    expect(tester.takeException(), isNull);
    await h.close();
  });

  testWidgets('one failing still leaves only its own slot empty',
      (tester) async {
    final h = VideoTrimHarness(tester);
    // The fifth still (index 4) sits at the middle of the 252 s clip.
    const failingTimeMs = 126000;
    var requests = 0;
    await h.open(frameSource: (file, timeMs) async {
      requests++;
      if (timeMs == failingTimeMs) throw StateError('no still');
      return videoTrimTestPng;
    });
    await tester.pumpAndSettle();

    expect(requests, 9);
    for (var i = 0; i < 9; i++) {
      expect(h.key('video-trim-frame-$i'), i == 4 ? findsNothing : findsOneWidget,
          reason: 'still $i');
    }
    expect(h.key('video-trim-frame-placeholder-4'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await h.close();
  });

  testWidgets('closing the screen mid-load starts no further stills',
      (tester) async {
    final h = VideoTrimHarness(tester);
    final pending = <Completer<Uint8List?>>[];
    await h.open(frameSource: (file, timeMs) {
      final answer = Completer<Uint8List?>();
      pending.add(answer);
      return answer.future;
    });
    expect(pending, hasLength(3));

    await h.close();
    for (final answer in pending.toList()) {
      answer.complete(videoTrimTestPng);
      await tester.pump();
    }

    expect(pending, hasLength(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the preview plays only the chosen part and loops it',
      (tester) async {
    final h = VideoTrimHarness(tester);
    await h.open(rules: _shorts, initialRanges: {
      SocialPlatform.youtubeShorts:
          const ChannelTrimRange(startSeconds: 10, endSeconds: 100),
    });
    expect(
        find.byKey(const ValueKey('preview-english-player-1')), findsOneWidget);
    expect(h.platform.seeks.last, const Duration(seconds: 10));
    await h.tap('video-trim-play');
    expect(h.platform.played, [1]);
    final seeks = h.platform.seeks.length;
    h.platform.positions[1] = const Duration(seconds: 101);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(h.platform.seeks.length, greaterThan(seeks));
    expect(h.platform.seeks.last, const Duration(seconds: 10));
    // Moving the end shows the end frame; letting go returns to the start.
    await h.tap('video-trim-end-earlier');
    expect(h.platform.paused, isNotEmpty);
    expect(h.platform.seeks.last.inMilliseconds, closeTo(99933, 1));
    await h.drag('video-trim-handle-end', -30);
    expect(h.platform.seeks.last, const Duration(seconds: 10));
    await h.close();
    expect(h.platform.disposeCounts[1], 1);
  });

  testWidgets('a handle drag seeks in scrubbing mode, then exactly',
      (tester) async {
    // Owner, 2026-12-16: dragging the frames did not feel smooth.
    final switches = <bool>[];
    final previous = videoScrubbingSwitch;
    videoScrubbingSwitch = (player, on) async {
      switches.add(on);
      return true;
    };
    addTearDown(() => videoScrubbingSwitch = previous);
    final h = VideoTrimHarness(tester);
    await h.open(rules: _shorts, initialRanges: {
      SocialPlatform.youtubeShorts:
          const ChannelTrimRange(startSeconds: 10, endSeconds: 100),
    });
    expect(switches, isEmpty);

    await h.drag('video-trim-handle-end', -30);
    // On for the drag, off for the start frame shown when it ends.
    expect(switches, [true, false]);
    expect(h.platform.seeks.last, const Duration(seconds: 10));

    await h.tap('video-trim-play');
    expect(h.platform.played, [1]);
    expect(switches, [true, false]);
    await h.close();
  });

  testWidgets('a preview that cannot open leaves the trimmer working',
      (tester) async {
    final h = VideoTrimHarness(tester);
    h.platform.failFirstInitialization = true;
    await h.open(rules: _facebook);
    expect(h.key('video-trim-preview-failed'), findsOneWidget);
    expect(h.key('video-trim-play'), findsNothing);
    await h.tap('video-trim-start-later');
    expect((await h.confirm())[SocialPlatform.facebookReels]!.startSeconds,
        greaterThan(0));
    await h.close();
  });

  testWidgets('handles expose a value and nudge actions to screen readers',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final h = VideoTrimHarness(tester);
    await h.open(rules: _facebook, frameRate: 10);
    final start = tester.getSemantics(h.key('video-trim-handle-start'));
    expect(start.label, 'จุดเริ่ม');
    expect(start.value, '0:00.0');
    final data = start.getSemanticsData();
    expect(data.hasAction(SemanticsAction.increase), isTrue);
    expect(data.hasAction(SemanticsAction.decrease), isFalse);
    start.owner!.performAction(start.id, SemanticsAction.increase);
    await tester.pumpAndSettle();
    expect(
        tester.getSemantics(h.key('video-trim-handle-start')).value, '0:00.1');
    final end = tester.getSemantics(h.key('video-trim-handle-end'));
    expect(end.label, 'จุดจบ');
    expect(end.value, '1:29.5');
    await h.close();
    semantics.dispose();
  });

  testWidgets('disposal cancels the preview and ignores late stills',
      (tester) async {
    final h = VideoTrimHarness(tester);
    final slow = Completer<Uint8List?>();
    await h.open(frameSource: (_, __) => slow.future);
    await h.close();
    slow.complete(videoTrimTestPng);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(h.platform.disposeCounts[1], 1);
  });

  for (final dark in [false, true]) {
    for (final scale in [1.3, 2.0]) {
      testWidgets('fits 360 dp at ${scale}x text (dark: $dark)',
          (tester) async {
        final h = VideoTrimHarness(tester);
        await h.open(dark: dark, scale: scale, size: const Size(360, 640));
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(h.key('video-trim-end-later'), 200,
            scrollable: find
                .descendant(
                    of: h.key('video-trim-scroll'),
                    matching: find.byType(Scrollable))
                .first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final handle = tester.getSize(h.key('video-trim-handle-start'));
        expect(handle.width, greaterThanOrEqualTo(48));
        expect(handle.height, greaterThanOrEqualTo(48));
        expect(tester.getSize(h.key('video-trim-end-later')).height,
            greaterThanOrEqualTo(48));
        await h.close();
      });
    }
  }
}

void _previousPlatformGuard(WidgetTester tester) {
  final previous = VideoPlayerPlatform.instance;
  VideoPlayerPlatform.instance = PreviewEnglishPlatform();
  addTearDown(() => VideoPlayerPlatform.instance = previous);
}
