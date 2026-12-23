import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/platform/postdee_screen_awake.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/clip_crop_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_export.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_project.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_style.dart';
import 'package:postdee_mobile/features/shared/postdee_notice_card.dart';
import 'package:postdee_mobile/features/uploader/clip_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/device_storage_full.dart';
import 'package:postdee_mobile/features/uploader/preview_video_decoder.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:postdee_mobile/features/uploader/video_strip_stills.dart';
import 'package:video_player/video_player.dart';
// Reuses video_player's existing platform fake; no native player is started.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'post_video_preview_english_test.dart' show PreviewEnglishPlatform;
import 'support/line_break_expectations.dart';

final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

const _video = PickedVideoFile(
  name: 'clip.mp4',
  path: 'clip-source.mp4',
  sizeBytes: 4096,
  width: 1080,
  height: 1920,
  durationSeconds: 60,
);

/// The shared player fake, with a gate that keeps a player from opening.
class _GatedPlatform extends PreviewEnglishPlatform {
  final gates = <int, Completer<void>>{};

  /// Like Android's player: a seek reports "buffering" before it answers.
  bool buffersOnSeek = false;

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    if (buffersOnSeek) {
      events[playerId]!
          .add(VideoEvent(eventType: VideoEventType.bufferingStart));
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    await super.seekTo(playerId, position);
    if (buffersOnSeek) {
      events[playerId]!.add(VideoEvent(eventType: VideoEventType.bufferingEnd));
    }
  }

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final playerId = await super.createWithOptions(options);
    await gates[playerId]?.future;
    return playerId;
  }
}

class _Harness {
  _Harness(this.tester);

  final WidgetTester tester;
  final results = <ClipEditorResult?>[];
  final exports = <ClipEditProject>[];
  final crops = <ClipCropRequest>[];
  final platform = _GatedPlatform()..duration = const Duration(seconds: 60);
  ClipEditCrop? cropAnswer;
  PickedVideoFile? pickAnswer;
  Object? pickError;
  Object? exportError;
  Completer<void>? exportGate;
  int picks = 0;

  /// The composer's still, and a gate that holds the editor's own stills.
  ImageProvider? poster;
  Completer<void>? stillGate;

  Future<void> open({
    String locale = 'th',
    bool canAdd = true,
    double? deviceTouchSlop,
    ClipEditorSection? section,
    PickedVideoFile video = _video,
    bool ownStills = true,
  }) async {
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previous);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    if (deviceTouchSlop != null) {
      // Android reports its own (smaller) touch slop; scroll views use it.
      tester.view.gestureSettings =
          ui.GestureSettings(physicalTouchSlop: deviceTouchSlop);
    }
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(locale),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                results.add(await showClipEditor(
                  context,
                  ClipEditorRequest(
                    video: video,
                    durationSeconds: 60,
                    frameSource: ownStills
                        ? (file, timeMs) async {
                            final gate = stillGate;
                            if (gate != null) await gate.future;
                            return _png;
                          }
                        : null,
                    poster: poster,
                    section: section,
                    readVideoMetadata: (path) async => const VideoDimensions(
                        width: 1920, height: 1080, durationSeconds: 15),
                    pickVideo: canAdd
                        ? () async {
                            picks++;
                            final error = pickError;
                            if (error != null) throw error;
                            return pickAnswer;
                          }
                        : null,
                    openCrop: (context, request) async {
                      crops.add(request);
                      return cropAnswer;
                    },
                    exportClip: (request) async {
                      exports.add(request.project);
                      request.onProgress?.call(0.5);
                      if (exportGate != null) await exportGate!.future;
                      if (request.isCancelled?.call() ?? false) {
                        throw const ClipEditExportException('stopped',
                            isCancelled: true);
                      }
                      final error = exportError;
                      if (error != null) throw error;
                      return ClipEditExportResult(
                        file: File('edited.mp4'),
                        fileName: 'edited.mp4',
                        sizeBytes: 2048,
                        width: 1080,
                        height: 1920,
                        durationSeconds: request.project.durationSeconds,
                      );
                    },
                  ),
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
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  String get time => tester.widget<Text>(key('clip-editor-time')).data!;

  /// Slides the strip slowly (no fling) by [dx] pixels.
  Future<void> slide(double dx) async {
    final strip = tester.getRect(key('clip-editor-strip'));
    final gesture =
        await tester.startGesture(Offset(strip.left + 40, strip.center.dy));
    const steps = 10;
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(Offset(dx / steps, 0));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Future<void> tapPieceUnderLine() async {
    final strip = tester.getRect(key('clip-editor-strip'));
    await tester.tapAt(Offset(strip.center.dx, strip.center.dy));
    await tester.pumpAndSettle();
  }

  Iterable<String> get pieceKeys => tester
      .widgetList(find.byWidgetPredicate((widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>)
              .value
              .startsWith('clip-editor-piece-')))
      .map((widget) => (widget.key! as ValueKey<String>).value);
}

void main() {
  late AuthSession previous;
  setUp(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: 'editor-owner', idToken: 'editor-token'));
  });
  tearDown(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
  });

  testWidgets('opens with the whole clip and moves on unchanged',
      (tester) async {
    final harness = _Harness(tester);
    await harness.open();

    expect(harness.key('clip-editor-screen'), findsOneWidget);
    expect(harness.time, '0:00 / 1:00');
    expect(harness.pieceKeys, ['clip-editor-piece-p0']);
    expect(harness.key('clip-editor-tool-add'), findsOneWidget);
    expect(harness.key('clip-editor-tool-split'), findsNothing);
    expect(find.text('แตะคลิปในแถบเพื่อตัดหัวท้าย แยก ครอบตัด หรือลบ'),
        findsOneWidget);
    expect(
        tester
            .widget<ClipEditRoundButton>(harness.key('clip-editor-done'))
            .primary,
        isTrue);

    await harness.tap('clip-editor-done');
    expect(harness.exports, isEmpty);
    final result = harness.results.single!;
    expect(result.edited, isFalse);
    expect(result.video.path, _video.path);
  });

  testWidgets('while playing, the strip runs on between the player reports',
      (tester) async {
    // Owner, 2026-12-16: the strip stepped a tenth of a second at a time
    // while the clip played (the player reports its position ten times a
    // second).
    final harness = _Harness(tester);
    await harness.open();
    final scroll = tester
        .state<ScrollableState>(find.descendant(
            of: harness.key('clip-editor-strip'),
            matching: find.byType(Scrollable)))
        .position;

    await tester.tap(harness.key('clip-editor-play'));
    await tester.pump();
    await tester.pump();
    final player = harness.platform.played.last;
    harness.platform.positions[player] = const Duration(seconds: 5);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    final atReport = scroll.pixels;
    expect(harness.time, '0:05 / 1:00');

    // No new report: the strip still moves on, frame by frame.
    await tester.pump(const Duration(milliseconds: 16));
    final next = scroll.pixels;
    expect(next, greaterThan(atReport));
    await tester.pump(const Duration(milliseconds: 16));
    expect(scroll.pixels, greaterThan(next));

    await tester.tap(harness.key('clip-editor-play'));
    await tester.pumpAndSettle();
    final paused = scroll.pixels;
    await tester.pump(const Duration(milliseconds: 200));
    expect(scroll.pixels, paused);
  });

  group('playing across a seam', () {
    // Owner, 2026-12-22: playing across a cut hitched a little in the editor,
    // while the finished clip played smoothly. Every seam was a seek, a tenth
    // of a second late, even where the clip carries straight on.

    int playerOf(_Harness harness, String path, {int nth = 0}) {
      final ids = [
        for (var i = 0; i < harness.platform.sources.length; i++)
          if (harness.platform.sources[i].uri!.endsWith(path)) i + 1,
      ];
      return ids[nth];
    }

    Future<void> report(_Harness harness, int player, double seconds) async {
      harness.platform.positions[player] =
          Duration(microseconds: (seconds * 1e6).round());
      await harness.tester.pump(const Duration(milliseconds: 100));
      await harness.tester.pump();
    }

    /// Splits the clip and trims the second piece's head, which cuts a part
    /// out between the two, then plays from the start.
    Future<void> playAcrossCutOutPart(_Harness harness) async {
      final tester = harness.tester;
      await harness.slide(-120);
      await harness.tapPieceUnderLine();
      await harness.tap('clip-editor-tool-split');
      await tester.drag(
          harness.key('clip-editor-handle-start'), const Offset(60, 0));
      await tester.pumpAndSettle();
      await harness.slide(400);
      await tester.tap(harness.key('clip-editor-play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
    }

    for (final buffers in [false, true]) {
      testWidgets(
          'play again after the end starts at the first piece'
          '${buffers ? ' on a player that buffers first' : ''}',
          (tester) async {
        // Whole-code check 2026-12-23, item 11: Android reports buffering
        // while the player still stands at the end, which read as the first
        // piece having ended.
        final harness = _Harness(tester);
        await harness.open();
        await playAcrossCutOutPart(harness);
        await report(harness, playerOf(harness, _video.path), 59.99);
        await report(harness, playerOf(harness, _video.path, nth: 1), 59.99);
        await tester.pumpAndSettle();

        harness.platform.buffersOnSeek = buffers;
        final before = harness.platform.seeks.length;
        await tester.tap(harness.key('clip-editor-play'));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(harness.platform.seeks[before], Duration.zero);
        expect(harness.time, startsWith('0:00 / '));

        await tester.tap(harness.key('clip-editor-play'));
        await tester.pumpAndSettle();
      });
    }

    testWidgets('a split plays straight on across the cut, with no seek',
        (tester) async {
      final harness = _Harness(tester);
      await harness.open();
      await harness.slide(-120);
      await harness.tapPieceUnderLine();
      await harness.tap('clip-editor-tool-split');
      expect(
          harness.pieceKeys, ['clip-editor-piece-p0', 'clip-editor-piece-p1']);
      await harness.slide(400); // back to the start, before the cut

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pump();
      await tester.pump();
      final player = harness.platform.played.last;
      final seeks = harness.platform.seeks.length;
      final paused = harness.platform.paused.length;

      await report(harness, player, 59);
      expect(harness.time, '0:59 / 1:00');
      expect(harness.platform.seeks, hasLength(seeks));
      expect(harness.platform.paused, hasLength(paused));
      expect(harness.platform.played.last, player);
      // No second player for a split.
      expect(harness.platform.sources, hasLength(1));

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
    });

    testWidgets(
        'after a cut-out part a second player of the clip waits and takes '
        'over at the seam', (tester) async {
      final harness = _Harness(tester);
      await harness.open();
      await playAcrossCutOutPart(harness);
      final first = playerOf(harness, _video.path);
      final spare = playerOf(harness, _video.path, nth: 1);
      expect(harness.platform.played, [first]);
      final seeks = harness.platform.seeks.length;

      await report(harness, first, 59.99);
      expect(harness.platform.played.last, spare);
      expect(harness.platform.paused.last, first);
      expect(harness.platform.seeks, hasLength(seeks),
          reason: 'the spare already waits at the seam');
      expect(harness.key('preview-english-player-$spare'), findsOneWidget);
      expect(harness.key('preview-english-player-$first'), findsNothing);

      // Played to the end, it stops there, and the paused editor keeps one
      // player for the clip.
      await report(harness, spare, 59.99);
      await tester.pumpAndSettle();
      expect(harness.platform.paused.last, spare);
      final [shown, total] = harness.time.split(' / ');
      expect(shown, total);
      // A player's native side lets go outside the test's fake clock.
      await tester.runAsync(() async {});
      await tester.pump();
      expect(harness.platform.disposeCounts[first], 1);
      expect(harness.platform.disposeCounts[spare], isNull);
    });

    testWidgets('an added clip waits at its start and takes over at the seam',
        (tester) async {
      final harness = _Harness(tester);
      harness.pickAnswer = const PickedVideoFile(
          name: 'second.mp4', path: 'second.mp4', sizeBytes: 10);
      await harness.open();
      await harness.tap('clip-editor-add');
      await harness.slide(400);

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      final first = playerOf(harness, _video.path);
      final second = playerOf(harness, 'second.mp4');
      expect(harness.platform.played, [first]);
      final seeks = harness.platform.seeks.length;

      await report(harness, first, 59.99);
      expect(harness.platform.played.last, second);
      expect(harness.platform.paused.last, first);
      expect(harness.platform.seeks, hasLength(seeks));
      expect(harness.key('preview-english-player-$second'), findsOneWidget);
      expect(harness.time, startsWith('1:00 / '));

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
    });

    testWidgets(
        'the seam comes on the frame it is due, but only once the player is '
        'seen moving', (tester) async {
      // Review 2026-12-22: a player just started or sought may report a place
      // for a while before it moves; guessing ahead then cut the end of a
      // piece short.
      final harness = _Harness(tester);
      harness.pickAnswer = const PickedVideoFile(
          name: 'second.mp4', path: 'second.mp4', sizeBytes: 10);
      await harness.open();
      await harness.tap('clip-editor-add');
      await harness.slide(400);
      await tester.tap(harness.key('clip-editor-play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      final first = playerOf(harness, _video.path);
      final second = playerOf(harness, 'second.mp4');

      // Far from the last report: a seek, not playing on. The player
      // reports nothing new while it stands still.
      await report(harness, first, 59.85);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(harness.platform.played.last, first);

      // Seen moving, it moves on at the seam before the player's next report
      // (59.9 alone is not yet the seam).
      await report(harness, first, 59.9);
      expect(harness.platform.played.last, second);

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
    });

    testWidgets('Play pressed while the clip still opens starts once it has',
        (tester) async {
      final harness = _Harness(tester);
      final opening = harness.platform.gates[1] = Completer<void>();
      await harness.open();
      await tester.tap(harness.key('clip-editor-play'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(harness.platform.played, isEmpty);

      opening.complete();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(harness.platform.played, [1]);

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
    });

    testWidgets('only the latest Play counts while the clip still opens',
        (tester) async {
      final harness = _Harness(tester);
      final opening = harness.platform.gates[1] = Completer<void>();
      await harness.open();
      for (var i = 0; i < 3; i++) {
        await tester.tap(harness.key('clip-editor-play'));
        await tester.pump(const Duration(milliseconds: 50));
      }
      opening.complete();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(harness.platform.played, [1]);

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
    });

    testWidgets('a pause and Play while the spare opens still gets a spare',
        (tester) async {
      final harness = _Harness(tester);
      final opening = harness.platform.gates[2] = Completer<void>();
      await harness.open();
      await playAcrossCutOutPart(harness);
      for (var i = 0; i < 2; i++) {
        await tester.tap(harness.key('clip-editor-play'));
        await tester.pump(const Duration(milliseconds: 50));
      }
      opening.complete();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final seeks = harness.platform.seeks.length;

      await report(harness, 1, 59.99);
      expect(harness.platform.played.last, 2);
      expect(harness.platform.seeks, hasLength(seeks));
      expect(harness.platform.sources, hasLength(2));

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
    });

    testWidgets('a pause lets the waiting spare go, unplayed', (tester) async {
      final harness = _Harness(tester);
      await harness.open();
      await playAcrossCutOutPart(harness);
      final spare = playerOf(harness, _video.path, nth: 1);

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {});
      await tester.pump();
      expect(harness.platform.played, isNot(contains(spare)));
      expect(harness.platform.disposeCounts, {spare: 1});
    });

    testWidgets(
        'a next clip still opening at the seam: the clip before it stops and '
        'the next starts once', (tester) async {
      final harness = _Harness(tester);
      harness.pickAnswer = const PickedVideoFile(
          name: 'second.mp4', path: 'second.mp4', sizeBytes: 10);
      final opening = harness.platform.gates[2] = Completer<void>();
      await harness.open();
      await harness.tap('clip-editor-add');
      await harness.slide(400);
      await tester.tap(harness.key('clip-editor-play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final second = playerOf(harness, 'second.mp4');
      expect(harness.platform.played, [1]);

      // Nothing past the seam is shown or heard while it opens.
      final paused = harness.platform.paused.length;
      await report(harness, 1, 59.97);
      expect(harness.platform.paused.skip(paused), [1]);
      await report(harness, 1, 59.98);
      await report(harness, 1, 59.99);
      expect(harness.time, startsWith('1:00 / '));
      expect(harness.platform.played, [1]);

      opening.complete();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(harness.platform.played, [1, second]);

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
    });

    testWidgets('a crop of the next piece shows on the frame of the cut',
        (tester) async {
      // Review 2026-12-22: between two reports only the clock was redrawn, so
      // the next piece showed with the crop before it for a moment.
      final harness = _Harness(tester);
      harness.cropAnswer = const ClipEditCrop(
          left: 0,
          top: 0,
          width: 1,
          height: 0.5625,
          ratio: ClipCropRatio.square);
      await harness.open();
      await harness.slide(-120);
      final cut = harness.platform.positions[1]!.inMicroseconds / 1e6;
      await harness.tapPieceUnderLine();
      await harness.tap('clip-editor-tool-split');
      await harness.tap('clip-editor-tool-crop');
      await harness.slide(400);
      await tester.tap(harness.key('clip-editor-play'));
      await tester.pump();
      await tester.pump();
      Rect picture() =>
          tester.getRect(harness.key('preview-english-player-1'));

      await report(harness, 1, cut - 0.2);
      final whole = picture();
      await report(harness, 1, cut - 0.12);
      expect(picture(), whole);
      // The cut is due before the player's next report.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      final cropped = picture();
      expect(cropped, isNot(whole));
      await report(harness, 1, cut + 0.2);
      expect(picture(), cropped);

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
    });

    testWidgets('a trim by screen reader stops playing, like every edit',
        (tester) async {
      // Review 2026-12-22: the next piece's player waited at the old start.
      final harness = _Harness(tester);
      await harness.open();
      await playAcrossCutOutPart(harness);
      final start = harness.platform.positions[2]!;
      final handle = tester.widget<Semantics>(find
          .ancestor(
              of: harness.key('clip-editor-handle-start'),
              matching: find.byType(Semantics))
          .first);

      handle.properties.onIncrease!();
      await tester.pumpAndSettle();
      expect(harness.platform.paused.last, 1);

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      await report(harness, 1, 59.99);
      final spare = harness.platform.played.last;
      expect(spare, 3);
      expect(harness.platform.positions[spare]! - start,
          const Duration(milliseconds: 100));

      await tester.tap(harness.key('clip-editor-play'));
      await tester.pumpAndSettle();
    });

    for (final (name, decoderOf) in <(String,
        PreviewVideoDecoder? Function(bool spare))>[
      (
        'drawn in software',
        (spare) => PreviewVideoDecoder(
            name: spare ? 'c2.android.avc.decoder' : 'c2.qti.avc.decoder',
            software: spare),
      ),
      (
        'whose decoder the phone does not report',
        (spare) => spare
            ? null
            : const PreviewVideoDecoder(
                name: 'c2.qti.avc.decoder', software: false),
      ),
    ]) {
      testWidgets('a spare $name does not take over; the seam seeks',
          (tester) async {
        // Review 2026-12-22: a phone with no video chip left for a second
        // player draws it in software, which would play on slowly.
        final previousReader = previewVideoDecoderReader;
        addTearDown(() => previewVideoDecoderReader = previousReader);
        previewVideoDecoderReader =
            (player) async => decoderOf(player.playerId != 1);
        final harness = _Harness(tester);
        await harness.open();
        await playAcrossCutOutPart(harness);
        final first = playerOf(harness, _video.path);
        final spare = playerOf(harness, _video.path, nth: 1);
        final seeks = harness.platform.seeks.length;

        await report(harness, first, 59.99);
        expect(harness.platform.played, [first, first]);
        expect(harness.platform.seeks, hasLength(seeks + 1));
        await tester.runAsync(() async {});
        await tester.pump();
        expect(harness.platform.disposeCounts[spare], 1);

        await tester.tap(harness.key('clip-editor-play'));
        await tester.pumpAndSettle();
      });
    }
  });

  testWidgets(
      'without a reader of its own the strip asks the phone for small stills',
      (tester) async {
    // Owner, 2026-12-16: the strip filled slowly. A 60 s clip has 20 stills,
    // 3 s apart, so a key frame up to 1.5 s away may stand in for each.
    final asked = <NativeVideoStillRequest>[];
    final previousReader = nativeVideoStillReader;
    addTearDown(() {
      nativeVideoStillReader = previousReader;
      resetNativeVideoStillMemory();
    });
    nativeVideoStillReader = (request) async {
      asked.add(request);
      return _png;
    };
    final harness = _Harness(tester);
    await harness.open(ownStills: false);

    // From the middle of the strip outwards; stills asked while the phone's
    // reader is busy go to FFmpeg (none in tests).
    expect(asked, isNotEmpty);
    expect(asked.first.frameTimeMs, 31500);
    expect({for (var i = 0; i < 20; i++) 1500 + i * 3000},
        containsAll(asked.map((request) => request.frameTimeMs)));
    for (final request in asked) {
      expect(request.path, File(_video.path).absolute.path);
      expect(request.width, stripStillWidth);
      expect(request.height, stripStillHeight);
      expect(request.toleranceMs, 1500);
    }    // FFmpeg (absent here) gives up on its own after its 8 s limit.
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('the add button sits on its own dock at the end of the strip',
      (tester) async {
    // Pixel_8, 2026-11-30: with nothing selected the + floated over the
    // clips at the right end of the strip.
    final harness = _Harness(tester);
    await harness.open();

    final dock = harness.key('clip-editor-add-dock');
    expect(dock, findsOneWidget);
    final dockRect = tester.getRect(dock);
    final strip = tester.getRect(harness.key('clip-editor-strip'));
    final add = tester.getRect(harness.key('clip-editor-add'));
    expect(dockRect.right, strip.right);
    expect(dockRect.top, lessThanOrEqualTo(strip.top));
    expect(dockRect.bottom, greaterThanOrEqualTo(strip.bottom));
    expect(dockRect.left, lessThan(add.left));
    expect(dockRect.contains(add.center), isTrue);
    final gradient =
        (tester.widget<DecoratedBox>(dock).decoration as BoxDecoration)
            .gradient! as LinearGradient;
    expect(gradient.colors.last, ClipEditStyle.background);

    // A selected clip shows its tools, and the + and its dock go away.
    await harness.tapPieceUnderLine();
    expect(harness.key('clip-editor-add'), findsNothing);
    expect(dock, findsNothing);
  });

  testWidgets('tapping a clip shows its tools; one clip cannot be deleted',
      (tester) async {
    final harness = _Harness(tester);
    await harness.open();

    await harness.tapPieceUnderLine();
    expect(harness.key('clip-editor-tool-deselect'), findsOneWidget);
    expect(harness.key('clip-editor-tool-split'), findsOneWidget);
    expect(harness.key('clip-editor-tool-crop'), findsOneWidget);
    expect(harness.key('clip-editor-tool-delete'), findsOneWidget);
    expect(harness.key('clip-editor-tool-add'), findsNothing);
    expect(harness.key('clip-editor-handle-start'), findsOneWidget);
    expect(find.text('คลิป 1 · ยาว 1:00.0'), findsOneWidget);
    // The play line sits on the clip's first frame: too close to split.
    expect(tester.getSemantics(harness.key('clip-editor-tool-split')),
        isNot(matchesSemantics(isEnabled: true)));
    expect(tester.getSemantics(harness.key('clip-editor-tool-delete')),
        isNot(matchesSemantics(isEnabled: true)));

    await harness.tap('clip-editor-tool-deselect');
    expect(harness.key('clip-editor-tool-add'), findsOneWidget);
    expect(harness.key('clip-editor-handle-start'), findsNothing);
  });

  testWidgets('split, delete, undo and redo', (tester) async {
    final harness = _Harness(tester);
    await harness.open();

    await harness.slide(-120);
    expect(harness.time, isNot('0:00 / 1:00'));
    final cut = harness.time.split(' / ').first;
    await harness.tapPieceUnderLine();
    await harness.tap('clip-editor-tool-split');
    expect(harness.pieceKeys, ['clip-editor-piece-p0', 'clip-editor-piece-p1']);
    expect(harness.key('clip-editor-toast'), findsOneWidget);
    expect(find.text('แยกคลิปแล้ว'), findsOneWidget);
    // The second half is selected and can be deleted.
    expect(
        tester.getSemantics(harness.key('clip-editor-tool-delete')),
        matchesSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'ลบ'));

    await harness.tap('clip-editor-tool-delete');
    expect(harness.pieceKeys, ['clip-editor-piece-p0']);
    // Only the part before the cut is left.
    expect(harness.time, '$cut / $cut');

    await harness.tap('clip-editor-undo');
    expect(harness.pieceKeys, ['clip-editor-piece-p0', 'clip-editor-piece-p1']);
    await harness.tap('clip-editor-undo');
    expect(harness.pieceKeys, ['clip-editor-piece-p0']);
    expect(harness.time.endsWith('/ 1:00'), isTrue);
    await harness.tap('clip-editor-redo');
    expect(harness.pieceKeys, ['clip-editor-piece-p0', 'clip-editor-piece-p1']);

    await tester.pump(const Duration(seconds: 2));
    await harness.tap('clip-editor-done');
    expect(harness.exports.single.pieces, hasLength(2));
    final result = harness.results.single!;
    expect(result.edited, isTrue);
    expect(result.video.path, 'edited.mp4');
    expect(result.video.durationSeconds, 60);
  });

  testWidgets('adds a clip at the end', (tester) async {
    final harness = _Harness(tester);
    harness.pickAnswer = const PickedVideoFile(
        name: 'second.mp4', path: 'second.mp4', sizeBytes: 10);
    await harness.open();

    await harness.tap('clip-editor-add');
    expect(harness.picks, 1);
    expect(harness.pieceKeys, ['clip-editor-piece-p0', 'clip-editor-piece-p2']);
    expect(harness.time.endsWith('/ 1:15'), isTrue, reason: harness.time);
    expect(find.text('เพิ่มคลิปแล้ว'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await harness.tap('clip-editor-done');
    final project = harness.exports.single;
    expect(project.sources.map((source) => source.path),
        ['clip-source.mp4', 'second.mp4']);
    // The size and length were read for the added clip.
    expect(project.sources.last.width, 1920);
    expect(project.sources.last.durationSeconds, 15);
  });

  testWidgets('a cancelled pick adds nothing', (tester) async {
    final harness = _Harness(tester);
    await harness.open();
    await harness.tap('clip-editor-tool-add');
    expect(harness.picks, 1);
    expect(harness.pieceKeys, ['clip-editor-piece-p0']);
  });

  testWidgets('the composer still fills the strip until stills load',
      (tester) async {
    // Pixel_8, 2026-11-29: the editor opened blank for 3-5 s.
    final harness = _Harness(tester)
      ..poster = MemoryImage(_png)
      ..stillGate = Completer<void>();
    await harness.open();
    expect(harness.key('clip-editor-strip-poster'), findsWidgets);

    harness.stillGate!.complete();
    await tester.pumpAndSettle();
    expect(harness.key('clip-editor-strip-poster'), findsNothing);
  });

  testWidgets('without a composer still the strip waits as before',
      (tester) async {
    final harness = _Harness(tester)..stillGate = Completer<void>();
    await harness.open();
    expect(harness.key('clip-editor-strip-poster'), findsNothing);
    harness.stillGate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('the editor follows the app theme, light and dark',
      (tester) async {
    // Owner 2026-11-29: the editor matches the app, not an always-black page.
    addTearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      AppTheme.applyThemeMode(mode);
      final harness = _Harness(tester);
      await harness.open();
      final scaffold =
          tester.widget<Scaffold>(harness.key('clip-editor-screen'));
      expect(scaffold.backgroundColor, AppTheme.pitchBlack, reason: '$mode');
      expect(
          scaffold.backgroundColor,
          mode == ThemeMode.light
              ? const Color(0xFFF2F5F2)
              : const Color(0xFF0A0A0A));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  group('the picture sits on a black upright stage', () {
    // Owner 2026-12-02 ("แบบ 1"): a landscape clip floated on the page; the
    // picture now sits on a phone-shaped black stage like the clip card.
    Rect rectOf(WidgetTester tester, String key) =>
        tester.getRect(find.byKey(ValueKey(key)));

    void expectStage(WidgetTester tester) {
      final stage = rectOf(tester, 'clip-editor-stage');
      expect(stage.width / stage.height, closeTo(9 / 16, 0.01));
      final black = tester.widget<ColoredBox>(find
          .descendant(
              of: find.byKey(const ValueKey('clip-editor-stage')),
              matching: find.byType(ColoredBox))
          .first);
      expect(black.color, Colors.black);
      // As tall as the area allows, centred between the round buttons.
      final close = rectOf(tester, 'clip-editor-close');
      final done = rectOf(tester, 'clip-editor-done');
      expect(stage.left, greaterThan(close.right));
      expect(stage.right, lessThan(done.left));
      expect(stage.center.dx, closeTo(390 / 2, 1));
    }

    testWidgets('an upright clip fills the stage', (tester) async {
      final harness = _Harness(tester);
      await harness.open();
      expectStage(tester);
      final stage = rectOf(tester, 'clip-editor-stage');
      final canvas = rectOf(tester, 'clip-editor-canvas');
      expect(canvas.width, closeTo(stage.width, 1));
      expect(canvas.height, closeTo(stage.height, 1));
      expect(harness.key('clip-editor-frame-edge'), findsNothing);
    });

    testWidgets('a landscape clip sits in the middle with black bands',
        (tester) async {
      final harness = _Harness(tester);
      await harness.open(
          video: const PickedVideoFile(
        name: 'wide.mp4',
        path: 'wide-source.mp4',
        sizeBytes: 4096,
        width: 1920,
        height: 1080,
        durationSeconds: 60,
      ));
      expectStage(tester);
      final stage = rectOf(tester, 'clip-editor-stage');
      final canvas = rectOf(tester, 'clip-editor-canvas');
      expect(canvas.width / canvas.height, closeTo(16 / 9, 0.01));
      expect(canvas.width, closeTo(stage.width, 1));
      expect(canvas.center.dy, closeTo(stage.center.dy, 1));
      // Bands above and below; the frame edge marks where the clip ends.
      expect(canvas.top - stage.top, greaterThan(stage.height / 4));
      expect(harness.key('clip-editor-frame-edge'), findsOneWidget);
      final preview = rectOf(tester, 'clip-editor-preview');
      expect(preview, canvas);
    });

    testWidgets('a clip stored squeezed shows in its real shape',
        (tester) async {
      // Owner, 2026-12-12: a landscape game clip stored 1080 x 2400 in
      // non-square pixels showed narrow here. The player reports the stored
      // size; the clip's own size is its real (square-pixel) shape.
      final harness = _Harness(tester);
      harness.platform.size = const Size(1080, 2400);
      await harness.open(
          video: const PickedVideoFile(
        name: 'game.mp4',
        path: 'game-source.mp4',
        sizeBytes: 4096,
        width: 5333,
        height: 2400,
        durationSeconds: 60,
      ));
      final player = tester.getRect(find.byType(VideoPlayer));
      expect(player.width / player.height, closeTo(5333 / 2400, 0.01));
      final canvas = rectOf(tester, 'clip-editor-canvas');
      expect(canvas.width / canvas.height, closeTo(5333 / 2400, 0.01));
    });

    testWidgets('the stage stays black and outlined in the dark theme',
        (tester) async {
      addTearDown(() => AppTheme.applyThemeMode(ThemeMode.dark));
      AppTheme.applyThemeMode(ThemeMode.dark);
      final harness = _Harness(tester);
      await harness.open();
      expectStage(tester);
      final outline = tester.widget<DecoratedBox>(find
          .descendant(
              of: find.byKey(const ValueKey('clip-editor-stage')),
              matching: find.byType(DecoratedBox))
          .first);
      final border = (outline.decoration as BoxDecoration).border! as Border;
      expect(border.top.color, AppTheme.border);
    });
  });

  testWidgets('dragging the start handle trims the head', (tester) async {
    final harness = _Harness(tester);
    await harness.open();
    await harness.tapPieceUnderLine();

    await tester.drag(
        harness.key('clip-editor-handle-start'), const Offset(130, 0));
    await tester.pumpAndSettle();
    final piece = harness.time;
    expect(piece.endsWith('/ 1:00'), isFalse, reason: piece);

    await harness.tap('clip-editor-done');
    final exported = harness.exports.single.pieces.single;
    expect(exported.startSeconds, greaterThan(0));
    expect(exported.endSeconds, 60);
  });

  testWidgets(
      'with the phone touch slop the trim handles still win over the strip '
      'scroll', (tester) async {
    // Pixel_8, 2026-11-29: Android's slop (8 dp) let the strip scroll take
    // every handle drag, because the handles used the default 18 px slop.
    // A finger moves a few pixels per event, so the strip scroll reaches its
    // 8 px slop before a handle using the default 18 px would; tester.drag
    // jumps past both slops in one event and hides that.
    final harness = _Harness(tester);
    await harness.open(deviceTouchSlop: 8);
    await harness.tapPieceUnderLine();

    final gesture = await tester.startGesture(
        tester.getCenter(harness.key('clip-editor-handle-start')));
    for (var moved = 0; moved < 130; moved += 2) {
      await gesture.moveBy(const Offset(2, 0));
      await tester.pump(const Duration(milliseconds: 8));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    await harness.tap('clip-editor-done');
    expect(harness.exports, hasLength(1),
        reason: 'the handle drag did not trim; the strip took it');
    final exported = harness.exports.single.pieces.single;
    expect(exported.startSeconds, greaterThan(0));
    expect(exported.endSeconds, 60);
  });

  testWidgets('crop applies to the selected clip', (tester) async {
    final harness = _Harness(tester);
    harness.cropAnswer = const ClipEditCrop(
        left: 0,
        top: 0.21875,
        width: 1,
        height: 0.5625,
        ratio: ClipCropRatio.square);
    await harness.open();
    await harness.tapPieceUnderLine();
    await harness.tap('clip-editor-tool-crop');

    final request = harness.crops.single;
    expect(request.videoFile.path, 'clip-source.mp4');
    expect(request.sourceWidth, 1080);
    expect(request.sourceHeight, 1920);
    expect(request.title, 'ครอบตัด · คลิป 1');
    expect(find.text('ครอบตัดแล้ว'), findsOneWidget);

    final preview =
        tester.widget<AspectRatio>(harness.key('clip-editor-canvas'));
    expect(preview.aspectRatio, closeTo(1, 1e-6));

    await tester.pump(const Duration(seconds: 2));
    await harness.tap('clip-editor-done');
    expect(
        harness.exports.single.pieces.single.effectiveCrop, harness.cropAnswer);
  });

  testWidgets('closing with edits asks first', (tester) async {
    final harness = _Harness(tester);
    await harness.open();
    await harness.slide(-120);
    await harness.tapPieceUnderLine();
    await harness.tap('clip-editor-tool-split');
    await tester.pump(const Duration(seconds: 2));

    await harness.tap('clip-editor-close');
    expect(find.text('ทิ้งการตัดต่อนี้ไหม'), findsOneWidget);
    await harness.tap('clip-editor-keep-editing');
    expect(harness.key('clip-editor-screen'), findsOneWidget);
    expect(harness.results, isEmpty);

    await harness.tap('clip-editor-close');
    await harness.tap('clip-editor-discard');
    expect(harness.key('clip-editor-screen'), findsNothing);
    expect(harness.results.single, isNull);
    expect(harness.exports, isEmpty);
  });

  testWidgets('closing without edits leaves at once', (tester) async {
    final harness = _Harness(tester);
    await harness.open();
    await harness.tap('clip-editor-close');
    expect(harness.results.single, isNull);
  });

  testWidgets('a failed export can be tried again', (tester) async {
    final harness = _Harness(tester);
    harness.exportError = const ClipEditExportException('failed');
    await harness.open();
    await harness.slide(-120);
    await harness.tapPieceUnderLine();
    await harness.tap('clip-editor-tool-split');
    await tester.pump(const Duration(seconds: 2));

    await harness.tap('clip-editor-done');
    expect(harness.key('clip-editor-export-failed'), findsOneWidget);
    expect(harness.results, isEmpty);

    harness.exportError = null;
    await harness.tap('clip-editor-export-retry');
    expect(harness.exports, hasLength(2));
    expect(harness.results.single!.edited, isTrue);
  });

  group('screen stays on while the new file is made (launch audit B12)', () {
    late List<bool> screenCalls;
    setUp(() {
      final setter = PostDeeScreenAwake.setter;
      screenCalls = [];
      PostDeeScreenAwake.resetHoldsForTest();
      PostDeeScreenAwake.setter = (keepOn) async => screenCalls.add(keepOn);
      addTearDown(() {
        PostDeeScreenAwake.setter = setter;
        PostDeeScreenAwake.resetHoldsForTest();
      });
    });

    Future<_Harness> splitClip(WidgetTester tester,
        {Object? exportError, Completer<void>? gate}) async {
      final harness = _Harness(tester)
        ..exportError = exportError
        ..exportGate = gate;
      await harness.open();
      await harness.slide(-120);
      await harness.tapPieceUnderLine();
      await harness.tap('clip-editor-tool-split');
      await tester.pump(const Duration(seconds: 2));
      expect(PostDeeScreenAwake.activeHolds, 0);
      return harness;
    }

    testWidgets('held during the export and released when it is done',
        (tester) async {
      final gate = Completer<void>();
      final harness = await splitClip(tester, gate: gate);
      await tester.tap(harness.key('clip-editor-done'));
      await tester.pump();
      expect(find.text('กำลังเตรียมคลิป 50%'), findsOneWidget);
      expect(PostDeeScreenAwake.activeHolds, 1);
      expect(screenCalls, [true]);

      gate.complete();
      await tester.pumpAndSettle();
      expect(harness.results.single!.edited, isTrue);
      expect(PostDeeScreenAwake.activeHolds, 0);
      expect(screenCalls, [true, false]);
    });

    testWidgets('released after a failure and after a retry', (tester) async {
      final harness = await splitClip(tester,
          exportError: const ClipEditExportException('failed'));
      await harness.tap('clip-editor-done');
      expect(harness.key('clip-editor-export-failed'), findsOneWidget);
      expect(PostDeeScreenAwake.activeHolds, 0);

      harness.exportError = null;
      await harness.tap('clip-editor-export-retry');
      expect(harness.results.single!.edited, isTrue);
      expect(PostDeeScreenAwake.activeHolds, 0);
      expect(screenCalls, [true, false, true, false]);
    });

    testWidgets('released after a cancel', (tester) async {
      final gate = Completer<void>();
      final harness = await splitClip(tester, gate: gate);
      await tester.tap(harness.key('clip-editor-done'));
      await tester.pump();
      expect(PostDeeScreenAwake.activeHolds, 1);
      await tester.tap(harness.key('clip-editor-export-cancel'));
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(harness.results, isEmpty);
      expect(PostDeeScreenAwake.activeHolds, 0);
    });
  });

  testWidgets('a full phone asks to free space instead of trying again',
      (tester) async {
    // Launch audit B11.
    final harness = _Harness(tester);
    harness.exportError = const ClipEditExportException(
        deviceStorageFullMessage,
        isStorageFull: true);
    await harness.open();
    await harness.slide(-120);
    await harness.tapPieceUnderLine();
    await harness.tap('clip-editor-tool-split');
    await tester.pump(const Duration(seconds: 2));

    await harness.tap('clip-editor-done');
    expect(harness.key('clip-editor-export-failed'), findsOneWidget);
    expect(find.text(deviceStorageFullMessage), findsOneWidget);
    expect(find.text('เตรียมคลิปไม่สำเร็จ กรุณาลองใหม่'), findsNothing);

    // A later failure of another kind goes back to the plain message.
    harness.exportError = const ClipEditExportException('failed');
    await harness.tap('clip-editor-export-retry');
    expect(find.text(deviceStorageFullMessage), findsNothing);
    expect(find.text('เตรียมคลิปไม่สำเร็จ กรุณาลองใหม่'), findsOneWidget);
  });

  testWidgets('adding a clip on a full phone says the phone is full',
      (tester) async {
    final harness = _Harness(tester)
      ..pickError = PlatformException(code: clipPickerNoSpaceCode);
    await harness.open();
    await harness.tap('clip-editor-tool-add');
    expect(harness.picks, 1);
    expect(find.text(deviceStorageFullMessage), findsOneWidget);
    expect(find.text('เพิ่มคลิปไม่สำเร็จ ลองเลือกคลิปอื่น'), findsNothing);
    // A failure never carries the green check.
    expect(
        tester.widget<PostDeeNoticeBadge>(find.byType(PostDeeNoticeBadge)).mark,
        PostDeeNoticeMark.failure);
  });

  testWidgets('an export can be cancelled', (tester) async {
    final harness = _Harness(tester);
    harness.exportGate = Completer<void>();
    await harness.open();
    await harness.slide(-120);
    await harness.tapPieceUnderLine();
    await harness.tap('clip-editor-tool-split');
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(harness.key('clip-editor-done'));
    await tester.pump();
    expect(find.text('กำลังเตรียมคลิป 50%'), findsOneWidget);
    await tester.tap(harness.key('clip-editor-export-cancel'));
    await tester.pump();
    harness.exportGate!.complete();
    await tester.pumpAndSettle();

    expect(harness.key('clip-editor-export'), findsNothing);
    expect(harness.key('clip-editor-screen'), findsOneWidget);
    expect(harness.results, isEmpty);
  });

  testWidgets('shows English copy', (tester) async {
    final harness = _Harness(tester);
    await harness.open(locale: 'en');
    expect(
        find.text('Tap a clip in the strip to trim, split, crop or delete it'),
        findsOneWidget);
    expect(find.text('Add clip'), findsOneWidget);
    await harness.tapPieceUnderLine();
    expect(find.text('Deselect'), findsOneWidget);
    expect(find.text('Split'), findsOneWidget);
    expect(find.text('Crop'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('without a picker there is nothing to add', (tester) async {
    final harness = _Harness(tester);
    await harness.open(canAdd: false);
    expect(harness.key('clip-editor-tool-add'), findsNothing);
    expect(harness.key('clip-editor-add'), findsNothing);
    expect(harness.key('clip-editor-add-dock'), findsNothing);
  });

  group('choosing a channel part', () {
    ClipEditorSection section(double start, double end) => ClipEditorSection(
          channels: const ['Facebook Reels'],
          initialRange:
              ChannelTrimRange.snapped(startSeconds: start, endSeconds: end),
          minimumSeconds: 1,
          maximumSeconds: 44.5,
        );

    testWidgets('opens on the part, selected, and gives the part back',
        (tester) async {
      final harness = _Harness(tester);
      await harness.open(section: section(0, 40));

      expect(harness.time, '0:00 / 0:40');
      expect(harness.key('clip-editor-handle-start'), findsOneWidget);
      expect(harness.key('clip-editor-tool-split'), findsOneWidget);
      expect(findDisplayText('พอดีกับ Facebook Reels (ไม่เกิน 0:44.5)'),
          findsOneWidget);
      expect(harness.key('clip-editor-section-every-channel'), findsNothing);

      await tester.drag(
          harness.key('clip-editor-handle-start'), const Offset(130, 0));
      await tester.pumpAndSettle();
      await harness.tap('clip-editor-done');

      expect(harness.exports, isEmpty);
      final result = harness.results.single!;
      expect(result.edited, isFalse);
      expect(result.video.path, _video.path);
      expect(result.section!.startSeconds, greaterThan(0));
      expect(result.section!.endSeconds, 40);
    });

    testWidgets('a part over the limit is kept until it is trimmed',
        (tester) async {
      final harness = _Harness(tester);
      await harness.open(section: section(0, 60));

      expect(
          findDisplayText(
              'ยาวเกินไป 0:15.5 · Facebook Reels รับได้ไม่เกิน 0:44.5'),
          findsOneWidget);
      await harness.tap('clip-editor-done');
      expect(harness.results, isEmpty);
      expect(find.text('ยาวเกินไป 0:15.5 ตัดออกอีกหน่อย'), findsOneWidget);

      await tester.drag(
          harness.key('clip-editor-handle-start'), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(findDisplayText('พอดีกับ Facebook Reels (ไม่เกิน 0:44.5)'),
          findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await harness.tap('clip-editor-done');
      final range = harness.results.single!.section!;
      expect(range.durationSeconds, lessThanOrEqualTo(44.5));
      expect(range.endSeconds, 60);
    });

    testWidgets('a split goes to every channel once the seller agrees',
        (tester) async {
      final harness = _Harness(tester);
      await harness.open(section: section(0, 40));
      await harness.slide(-120);
      await harness.tap('clip-editor-tool-split');
      expect(harness.key('clip-editor-section-every-channel'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));

      await harness.tap('clip-editor-done');
      expect(find.text('ใช้คลิปนี้กับทุกช่องทางไหม'), findsOneWidget);
      await harness.tap('clip-editor-every-channel-cancel');
      expect(harness.exports, isEmpty);
      expect(harness.key('clip-editor-screen'), findsOneWidget);

      await harness.tap('clip-editor-done');
      await harness.tap('clip-editor-every-channel-confirm');
      expect(harness.exports.single.pieces, hasLength(2));
      final result = harness.results.single!;
      expect(result.edited, isTrue);
      expect(result.section, isNull);
      expect(result.video.path, 'edited.mp4');
    });

    testWidgets('keeping one side of a split is still a part', (tester) async {
      final harness = _Harness(tester);
      await harness.open(section: section(0, 40));
      await harness.slide(-120);
      final cut = harness.time.split(' / ').first;
      await harness.tap('clip-editor-tool-split');
      await harness.tap('clip-editor-tool-delete');
      expect(harness.time, '$cut / $cut');
      expect(harness.key('clip-editor-section-every-channel'), findsNothing);
      await tester.pump(const Duration(seconds: 2));

      await harness.tap('clip-editor-done');
      expect(harness.exports, isEmpty);
      final range = harness.results.single!.section!;
      expect(range.startSeconds, 0);
      expect(range.endSeconds, lessThan(40));
    });

    testWidgets('trying again after a failed export does not ask again',
        (tester) async {
      final harness = _Harness(tester);
      harness.exportError = const ClipEditExportException('failed');
      await harness.open(section: section(0, 40));
      await harness.slide(-120);
      await harness.tap('clip-editor-tool-split');
      await tester.pump(const Duration(seconds: 2));
      await harness.tap('clip-editor-done');
      await harness.tap('clip-editor-every-channel-confirm');
      expect(harness.key('clip-editor-export-failed'), findsOneWidget);

      harness.exportError = null;
      await harness.tap('clip-editor-export-retry');
      expect(find.text('ใช้คลิปนี้กับทุกช่องทางไหม'), findsNothing);
      expect(harness.exports, hasLength(2));
      expect(harness.results.single!.edited, isTrue);
    });

    testWidgets('the picture stays put while the part goes over and back',
        (tester) async {
      // Pixel_8, 2026-11-30: the two-line "too long" status pushed the
      // picture up, and back down once the part fit again.
      final harness = _Harness(tester);
      // Three channels, so the "too long" reading wraps to more lines than
      // the fitting one now that neither has an icon beside it.
      await harness.open(
          section: ClipEditorSection(
        channels: const ['YouTube Shorts', 'Instagram Reels', 'Facebook Reels'],
        initialRange: ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 60),
        minimumSeconds: 1,
        maximumSeconds: 44.5,
      ));
      final preview = harness.key('clip-editor-preview');
      final status = harness.key('clip-editor-section-status');
      final tooLong = tester.getRect(preview);
      final tooLongStatus = tester.getSize(status).height;

      await tester.drag(
          harness.key('clip-editor-handle-start'), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(
          findDisplayText('พอดีกับ YouTube Shorts · Instagram Reels · '
              'Facebook Reels (ไม่เกิน 0:44.5)'),
          findsOneWidget);
      // The two readings wrap differently; the picture does not move.
      expect(tester.getSize(status).height, isNot(tooLongStatus));
      expect(tester.getRect(preview), tooLong);

      // The every-channel line under a split does not move it either.
      await harness.slide(-60);
      await harness.tap('clip-editor-tool-split');
      expect(harness.key('clip-editor-section-every-channel'), findsOneWidget);
      expect(tester.getRect(preview), tooLong);
    });

    testWidgets('the fit line is text only, with no icon beside it',
        (tester) async {
      // Owner, 2026-12-01: the green check before "พอดีกับ ..." looked
      // cluttered and AI-made. Neither reading draws an icon.
      final harness = _Harness(tester);
      await harness.open(section: section(0, 60));
      final line = harness.key('clip-editor-section');
      expect(find.descendant(of: line, matching: find.byType(Icon)),
          findsNothing);

      await tester.drag(
          harness.key('clip-editor-handle-start'), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<ClipEditRoundButton>(harness.key('clip-editor-done'))
              .primary,
          isTrue,
          reason: 'the part fits now');
      expect(find.descendant(of: line, matching: find.byType(Icon)),
          findsNothing);
    });

    testWidgets('Next looks ready only while the part fits', (tester) async {
      // Pixel_8, 2026-11-30: Next stayed green while the part was too long.
      final harness = _Harness(tester);
      await harness.open(section: section(0, 60));
      ClipEditRoundButton next() =>
          tester.widget<ClipEditRoundButton>(harness.key('clip-editor-done'));

      expect(next().primary, isFalse);
      // Still tappable, so it can say why it will not move on.
      expect(next().onPressed, isNotNull);

      await tester.drag(
          harness.key('clip-editor-handle-start'), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(next().primary, isTrue);
    });

    testWidgets('shows the limit in English', (tester) async {
      final harness = _Harness(tester);
      await harness.open(locale: 'en', section: section(0, 60));
      expect(
          findDisplayText(
              '0:15.5 too long · Facebook Reels takes up to 0:44.5'),
          findsOneWidget);
      await tester.drag(
          harness.key('clip-editor-handle-start'), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(findDisplayText('Fits Facebook Reels (up to 0:44.5)'),
          findsOneWidget);
    });
  });

  testWidgets('an account change closes the editor without a result',
      (tester) async {
    final harness = _Harness(tester);
    await harness.open();
    PostDeeAuthSessionStore.instance.signIn(AuthSession.authenticated(
        userId: 'another-owner', idToken: 'another-token'));
    await tester.pumpAndSettle();
    expect(harness.key('clip-editor-screen'), findsNothing);
    expect(harness.results, [null]);
  });
}
