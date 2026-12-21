import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/monitoring/postdee_handled_problems.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_light_copy.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_screen.dart';
import 'package:postdee_mobile/features/uploader/preview_video_decoder.dart';
// The fake replaces the platform interface already used by video_player.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// What the phone's player answered for a 4K clip on a Galaxy A12, which has
/// the OPPO A15's video chip.
PlatformException _refused() => PlatformException(
    code: 'VideoError',
    message: 'Video player had error androidx.media3.exoplayer.'
        'ExoPlaybackException: MediaCodecVideoRenderer error, index=0, '
        'format=Format(1, null, video/mp4, video/avc, avc1.640033, 109159900, '
        'und, [2160, 3840, 30.0, ColorInfo(Unset color space, Unset color '
        'range, Unset color transfer, false, 8bit Luma, 8bit Chroma)], '
        '[-1, -1]), format_supported=NO_EXCEEDS_CAPABILITIES');

/// Opens only the files in [plays]; every other clip fails with [failure].
class _PickyPlayer extends VideoPlayerPlatform {
  _PickyPlayer(
      {this.plays = const {'copy.mp4'},
      this.size = const Size(720, 1280),
      this.duration = const Duration(seconds: 30),
      PlatformException? failure})
      : failure = failure ?? _refused();

  final Set<String> plays;
  final Size size;
  final Duration duration;
  final PlatformException failure;
  final opened = <String>[];
  final viewTypes = <VideoViewType>[];
  final events = <int, StreamController<VideoEvent>>{};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final name = Uri.parse(options.dataSource.uri!).pathSegments.last;
    opened.add(name);
    viewTypes.add(options.viewType);
    final id = opened.length;
    events[id] = StreamController<VideoEvent>(onListen: () {
      if (plays.contains(name)) {
        events[id]!.add(VideoEvent(
            eventType: VideoEventType.initialized,
            duration: duration,
            size: size));
      } else {
        events[id]!.addError(failure);
      }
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
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> seekTo(int playerId, Duration position) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.blue);
}

/// A copy the test finishes by hand.
class _CopyWork {
  final sources = <String>[];
  final result = Completer<File?>();
  void Function(double share)? report;
  var cancelled = false;

  Future<File?> make(
    File source, {
    required void Function(double share) onProgress,
    required Future<void> cancelled,
  }) {
    sources.add(source.path);
    report = onProgress;
    unawaited(cancelled.then((_) => this.cancelled = true));
    return result.future;
  }
}

Widget _app({
  PreviewLightCopyMaker? makeLightCopy,
  String clip = 'clip.mp4',
  bool hdr = false,
  Locale? locale,
}) =>
    MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: locale == null
          ? const [Locale('en', 'US')]
          : PostDeeLocalizations.supportedLocales,
      localizationsDelegates: locale == null
          ? null
          : [
              PostDeeLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
      home: PostVideoPreviewScreen(
        videoFile: File(clip),
        videoName: 'clip.mp4',
        probeHdr: (_) async => hdr,
        makeLightCopy: makeLightCopy,
      ),
    );

final _player = find.byKey(const ValueKey('post-video-preview-player'));
final _percent = find.byKey(const ValueKey('post-video-preview-copy-percent'));
final _watchOriginal =
    find.byKey(const ValueKey('post-video-preview-watch-original'));

void main() {
  late VideoPlayerPlatform previous;
  late List<PostDeeHandledProblem> reported;

  _PickyPlayer use(_PickyPlayer player) {
    VideoPlayerPlatform.instance = player;
    return player;
  }

  setUp(() {
    previous = VideoPlayerPlatform.instance;
    reported = [];
    PostDeeHandledProblems.configure((problem, _) async => reported.add(problem));
  });
  tearDown(() {
    VideoPlayerPlatform.instance = previous;
    PostDeeHandledProblems.configure(null);
    previewVideoDecoderReader = null;
  });

  /// What the player answers on an OPPO A15 whose chip refused the clip.
  void decodedBy(String decoder, {bool software = true, List<int>? asked}) {
    previewVideoDecoderReader = (player) async {
      asked?.add(1);
      return PreviewVideoDecoder.fromMap({
        'decoder': decoder,
        'software': software,
        'surface': 'image_reader',
        'refused': 'OMX.MTK.VIDEO.DECODER.AVC',
        'refusal': 'android.media.MediaCodec.error_neg_1010',
      });
    };
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }

  testWidgets('a clip beyond the phone is shown through a small copy',
      (tester) async {
    final player = use(_PickyPlayer());
    final work = _CopyWork();
    await tester.pumpWidget(_app(makeLightCopy: work.make));
    await tester.pump();
    await tester.pump();

    expect(player.opened, ['clip.mp4'],
        reason: 'The phone said no, so the same clip is not tried again');
    expect(tester.widget<Text>(_percent).data, '0%');
    expect(find.textContaining('กำลังเตรียมตัวอย่างให้ดู'), findsOneWidget);
    expect(find.text('คลิปที่จะโพสต์ไม่เปลี่ยน'), findsOneWidget);
    expect(_watchOriginal, findsNothing,
        reason: 'This phone cannot play the original at all');

    work.report!(.426);
    await tester.pump();
    expect(tester.widget<Text>(_percent).data, '42%');

    work.result.complete(File('copy.mp4'));
    await tester.pumpAndSettle();
    expect(player.opened, ['clip.mp4', 'copy.mp4']);
    expect(player.viewTypes.last, VideoViewType.textureView);
    expect(_player, findsOneWidget);
    expect(_percent, findsNothing);
    expect(reported.single.details['shown_as_copy'], 'yes');
    expect(reported.single.details['size'], '2160x3840');
    expect(reported.single.details['attempts'], '1');
    await close(tester);
  });

  testWidgets('an HDR clip is tried in a texture before a copy is made',
      (tester) async {
    final player = use(_PickyPlayer());
    final work = _CopyWork();
    await tester.pumpWidget(_app(makeLightCopy: work.make, hdr: true));
    await tester.pump();
    await tester.pump();
    expect(player.viewTypes, [VideoViewType.platformView]);
    expect(work.sources, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump();
    expect(player.viewTypes,
        [VideoViewType.platformView, VideoViewType.textureView]);
    expect(work.sources, ['clip.mp4']);
    work.result.complete(File('copy.mp4'));
    await tester.pumpAndSettle();
    expect(_player, findsOneWidget);
    await close(tester);
  });

  testWidgets('another failure is tried twice before a copy is made',
      (tester) async {
    final player = use(
        _PickyPlayer(failure: PlatformException(code: 'x', message: 'busy')));
    final work = _CopyWork();
    await tester.pumpWidget(_app(makeLightCopy: work.make));
    await tester.pump();
    await tester.pump();
    expect(work.sources, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump();
    expect(player.opened, ['clip.mp4', 'clip.mp4']);
    expect(work.sources, ['clip.mp4']);
    work.result.complete(File('copy.mp4'));
    await tester.pumpAndSettle();
    expect(_player, findsOneWidget);
    await close(tester);
  });

  testWidgets('a clip that breaks while open is shown through a copy',
      (tester) async {
    final player = use(_PickyPlayer(plays: {'clip.mp4', 'copy.mp4'}));
    final work = _CopyWork();
    await tester.pumpWidget(_app(makeLightCopy: work.make));
    await tester.pumpAndSettle();
    expect(_player, findsOneWidget);

    player.events[1]!.addError(_refused());
    await tester.pump();
    await tester.pump();
    expect(_percent, findsOneWidget);
    work.result.complete(File('copy.mp4'));
    await tester.pumpAndSettle();
    expect(player.opened, ['clip.mp4', 'copy.mp4']);
    expect(reported.single.details['stage'], 'playing');
    await close(tester);
  });

  testWidgets('a clip the chip left to software plays as a smooth copy',
      (tester) async {
    final player = use(_PickyPlayer(
        plays: {'clip.mp4', 'copy.mp4'}, size: const Size(1920, 1080)));
    decodedBy('OMX.google.h264.decoder');
    final work = _CopyWork();
    await tester.pumpWidget(_app(makeLightCopy: work.make));
    await tester.pump();
    await tester.pump();
    expect(_percent, findsOneWidget);
    expect(_player, findsNothing);

    work.result.complete(File('copy.mp4'));
    await tester.pumpAndSettle();
    expect(player.opened, ['clip.mp4', 'copy.mp4']);
    expect(_player, findsOneWidget);
    expect(reported.single.kind, 'preview_software_decoder');
    expect(reported.single.details, {
      'decoder': 'OMX.google.h264.decoder',
      'chip': 'OMX.MTK.VIDEO.DECODER.AVC',
      'chip_error': 'android.media.MediaCodec.error_neg_1010',
      'surface': 'image_reader',
      'size': '1920x1080',
      'copied': 'yes',
    });
    await close(tester);
  });

  for (final (failure, retry, breaksDuringPlay) in [
    ('cannot open', false, false),
    ('cannot open after the original needed a retry', true, false),
    ('breaks during playback', false, true),
  ]) {
    testWidgets('a smooth copy that $failure falls back to the original once',
        (tester) async {
      final plays = <String>{
        if (!retry) 'clip.mp4',
        if (breaksDuringPlay) 'copy.mp4',
      };
      final player =
          use(_PickyPlayer(plays: plays, size: const Size(1920, 1080)));
      final asked = <int>[];
      decodedBy('OMX.google.h264.decoder', asked: asked);
      final work = _CopyWork();
      await tester.pumpWidget(_app(makeLightCopy: work.make, hdr: true));
      await tester.pump();
      await tester.pump();
      if (retry) {
        plays.add('clip.mp4');
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
      }
      expect(work.sources, ['clip.mp4']);
      work.result.complete(File('copy.mp4'));
      await tester.pumpAndSettle();
      if (breaksDuringPlay) {
        expect(_player, findsOneWidget);
        player.events[2]!.addError(_refused());
        await tester.pumpAndSettle();
      }
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(player.opened,
          ['clip.mp4', if (retry) 'clip.mp4', 'copy.mp4', 'clip.mp4']);
      expect(player.viewTypes.last,
          retry ? VideoViewType.textureView : VideoViewType.platformView,
          reason: 'Reuse the view that played the HDR original');
      expect(work.sources, ['clip.mp4']);
      expect(asked, hasLength(1));
      expect(_player, findsOneWidget);
      expect(_percent, findsNothing);
      expect(find.text('ยังเปิดคลิปไม่ได้'), findsNothing);
      expect(reported.single.kind, 'preview_software_decoder');
      await close(tester);
    });
  }

  testWidgets('a smooth copy says the clip may stutter and can be skipped',
      (tester) async {
    final player = use(_PickyPlayer(
        plays: {'clip.mp4', 'copy.mp4'}, size: const Size(1920, 1080)));
    final asked = <int>[];
    decodedBy('OMX.google.h264.decoder', asked: asked);
    final work = _CopyWork();
    await tester.pumpWidget(_app(makeLightCopy: work.make));
    await tester.pump();
    await tester.pump();
    expect(_percent, findsOneWidget);
    // The original plays, so the phone is not said to be unable to play it.
    expect(find.textContaining('เล่นคลิปนี้โดยตรงไม่ได้'), findsNothing);
    expect(
        find.text('คลิปนี้อาจกระตุกบนมือถือเครื่องนี้ '
            'กำลังเตรียมตัวอย่างที่เล่นลื่นกว่า'),
        findsOneWidget);
    expect(find.text('คลิปที่จะโพสต์ไม่เปลี่ยน'), findsOneWidget);

    await tester.tap(_watchOriginal);
    await tester.pumpAndSettle();
    expect(work.cancelled, isTrue);
    expect(player.opened, ['clip.mp4', 'clip.mp4']);
    expect(_player, findsOneWidget);
    expect(_percent, findsNothing);

    // A copy that still arrives is not shown, and no new copy is asked for.
    work.result.complete(File('copy.mp4'));
    await tester.pumpAndSettle();
    expect(player.opened, ['clip.mp4', 'clip.mp4']);
    expect(work.sources, hasLength(1));
    expect(asked, hasLength(1));
    expect(_player, findsOneWidget);
    await close(tester);
  });

  testWidgets('the smooth copy wait reads in English', (tester) async {
    use(_PickyPlayer(
        plays: {'clip.mp4', 'copy.mp4'}, size: const Size(1920, 1080)));
    decodedBy('OMX.google.h264.decoder');
    final work = _CopyWork();
    await tester.pumpWidget(
        _app(makeLightCopy: work.make, locale: const Locale('en')));
    await tester.pump();
    await tester.pump();
    expect(
        find.text('This video may stutter on this phone. '
            'Getting a smoother preview ready.'),
        findsOneWidget);
    expect(find.text('Watch the original now'), findsOneWidget);
    work.result.complete(null);
    await close(tester);
  });

  testWidgets('a stuttering clip still shows when no copy can be made',
      (tester) async {
    final player = use(
        _PickyPlayer(plays: {'clip.mp4'}, size: const Size(1920, 1080)));
    final asked = <int>[];
    decodedBy('c2.android.avc.decoder', asked: asked);
    final work = _CopyWork();
    await tester.pumpWidget(_app(makeLightCopy: work.make));
    await tester.pump();
    await tester.pump();
    work.result.complete(null);
    await tester.pumpAndSettle();
    expect(player.opened, ['clip.mp4', 'clip.mp4']);
    expect(_player, findsOneWidget);
    expect(asked, hasLength(1));
    expect(work.sources, hasLength(1));
    await close(tester);
  });

  for (final (name, decoder, software, size, duration, reports) in [
    ('the chip plays', 'OMX.MTK.VIDEO.DECODER.AVC', false, const Size(1920, 1080), 30, 0),
    ('software plays smoothly', 'OMX.google.h264.decoder', true, const Size(442, 958), 30, 1),
    ('is AV1', 'c2.android.av1.decoder', true, const Size(1080, 1920), 30, 0),
    ('is too long to copy', 'OMX.google.h264.decoder', true, const Size(1920, 1080), 61, 1),
  ]) {
    testWidgets('a clip that $name is shown as it is', (tester) async {
      final player = use(_PickyPlayer(
          plays: {'clip.mp4'},
          size: size,
          duration: Duration(seconds: duration)));
      decodedBy(decoder, software: software);
      final work = _CopyWork();
      await tester.pumpWidget(_app(makeLightCopy: work.make));
      await tester.pumpAndSettle();
      expect(player.opened, ['clip.mp4']);
      expect(work.sources, isEmpty);
      expect(_player, findsOneWidget);
      expect(reported, hasLength(reports));
      for (final problem in reported) {
        expect(problem.details['copied'], 'no');
      }
      await close(tester);
    });
  }

  testWidgets('no copy shows the failure, and the retry makes one again',
      (tester) async {
    use(_PickyPlayer());
    final works = [_CopyWork(), _CopyWork()];
    var next = 0;
    await tester.pumpWidget(_app(
        makeLightCopy: (source, {required onProgress, required cancelled}) =>
            works[next++].make(source,
                onProgress: onProgress, cancelled: cancelled)));
    await tester.pump();
    await tester.pump();
    works.first.result.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('ยังเปิดคลิปไม่ได้'), findsOneWidget);
    expect(reported.single.details, isNot(contains('shown_as_copy')));

    await tester.tap(find.text('ลองอีกครั้ง'));
    await tester.pump();
    await tester.pump();
    expect(_percent, findsOneWidget);
    works.last.result.complete(File('copy.mp4'));
    await tester.pumpAndSettle();
    expect(_player, findsOneWidget);
    await close(tester);
  });

  testWidgets('a copy that does not open shows the failure', (tester) async {
    final player = use(_PickyPlayer(plays: const {}));
    final work = _CopyWork()..result.complete(File('copy.mp4'));
    await tester.pumpWidget(_app(makeLightCopy: work.make));
    await tester.pumpAndSettle();

    expect(player.opened, ['clip.mp4', 'copy.mp4']);
    expect(work.sources, hasLength(1));
    expect(find.text('ยังเปิดคลิปไม่ได้'), findsOneWidget);
    expect(reported.single.details, isNot(contains('shown_as_copy')));
    expect(reported.single.details['attempts'], '1',
        reason: "The report is about the member's own clip");
    await close(tester);
  });

  testWidgets('leaving stops the copy and opens nothing later', (tester) async {
    final player = use(_PickyPlayer());
    final work = _CopyWork();
    await tester.pumpWidget(_app(makeLightCopy: work.make));
    await tester.pump();
    await tester.pump();
    expect(_percent, findsOneWidget);

    await close(tester);
    expect(work.cancelled, isTrue);
    work.report!(.9);
    work.result.complete(File('copy.mp4'));
    await tester.pumpAndSettle();
    expect(player.opened, ['clip.mp4']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('another clip drops the copy being made', (tester) async {
    final player = use(_PickyPlayer(plays: {'other.mp4'}));
    final work = _CopyWork();
    await tester.pumpWidget(_app(makeLightCopy: work.make));
    await tester.pump();
    await tester.pump();

    await tester
        .pumpWidget(_app(makeLightCopy: work.make, clip: 'other.mp4'));
    await tester.pumpAndSettle();
    expect(work.cancelled, isTrue);
    work.result.complete(File('copy.mp4'));
    await tester.pumpAndSettle();
    expect(player.opened, ['clip.mp4', 'other.mp4']);
    expect(_player, findsOneWidget);
    await close(tester);
  });

  for (final smooth in [false, true]) {
    testWidgets(
        'the ${smooth ? 'smooth copy ' : ''}wait stays readable on a narrow '
        'phone with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (smooth) {
        use(_PickyPlayer(
            plays: {'clip.mp4', 'copy.mp4'}, size: const Size(1920, 1080)));
        decodedBy('OMX.google.h264.decoder');
      } else {
        use(_PickyPlayer());
      }
      final work = _CopyWork();
      await tester.pumpWidget(MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: _app(makeLightCopy: work.make)));
      await tester.pump();
      await tester.pump();
      expect(_percent, findsOneWidget);
      expect(_watchOriginal, smooth ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
      work.result.complete(null);
      await close(tester);
    });
  }
}
