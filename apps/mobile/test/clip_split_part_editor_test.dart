import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_style.dart';
import 'package:postdee_mobile/features/uploader/clip_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_split_plan.dart';
import 'package:postdee_mobile/features/uploader/clip_split_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
// Reuses video_player's existing platform fake; no native player is started.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'post_video_preview_english_test.dart' show PreviewEnglishPlatform;
import 'support/line_break_expectations.dart';

/// "ปรับ" on a part of a split clip opens the clip editor exactly as it
/// looks for "ตัดคลิปให้พอดี" (owner request 2026-12-04: the old
/// frame-button screen was hard to use; use the editor as it is). The part's
/// edges stay between the parts beside it and Next needs one piece.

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

Finder _key(String value) => find.byKey(ValueKey(value));

Widget _app({required String locale, required Widget home}) => MaterialApp(
      locale: Locale(locale),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      home: home,
    );

class _EditorHarness {
  _EditorHarness(this.tester);

  final WidgetTester tester;
  final results = <ClipEditorResult?>[];
  final platform = PreviewEnglishPlatform()
    ..duration = const Duration(seconds: 60);
  int picks = 0;

  Future<void> open({
    String locale = 'th',
    double start = 20,
    double end = 40,
    double earliest = 10,
    double latest = 50,
    double maximum = 44.5,
    bool everyChannel = false,
    String? Function(BuildContext context, ChannelTrimRange range)? check,
  }) async {
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform;
    addTearDown(() => VideoPlayerPlatform.instance = previous);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(
      locale: locale,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                results.add(await showClipEditor(
                  context,
                  ClipEditorRequest(
                    video: _video,
                    durationSeconds: 60,
                    frameSource: (file, timeMs) async => _png,
                    // A picker is offered on purpose: a part never adds clips.
                    pickVideo: () async {
                      picks++;
                      return null;
                    },
                    exportClip: (request) =>
                        throw StateError('a part is never exported'),
                    section: ClipEditorSection(
                      channels: const ['Facebook Reels'],
                      initialRange: ChannelTrimRange.snapped(
                          startSeconds: start, endSeconds: end),
                      minimumSeconds: 1,
                      maximumSeconds: maximum,
                      part: ClipEditorPart(
                        earliestStartSeconds: earliest,
                        latestEndSeconds: latest,
                        everyChannel: everyChannel,
                        check: check,
                      ),
                    ),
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

  Future<void> tap(String value) async {
    await tester.tap(_key(value));
    await tester.pumpAndSettle();
  }

  String get time => tester.widget<Text>(_key('clip-editor-time')).data!;

  /// Slides the strip slowly (no fling) by [dx] pixels.
  Future<void> slide(double dx) async {
    final strip = tester.getRect(_key('clip-editor-strip'));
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
}

class _SplitHarness {
  _SplitHarness(this.tester);

  final WidgetTester tester;
  final requests = <ClipEditorRequest>[];
  final previews = <ClipSplitSegment>[];
  BuildContext? editorContext;

  /// What the editor gives back for the request it was opened with.
  ClipEditorResult? Function(ClipEditorRequest request)? answer;

  Future<void> mount({
    Set<SocialPlatform> platforms = const {SocialPlatform.youtubeShorts},
    double duration = 360,
    bool withVideo = true,
  }) async {
    await tester.pumpWidget(_app(
      locale: 'th',
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push<ClipSplitPlan>(
                MaterialPageRoute(
                  builder: (_) => ClipSplitScreen(
                    sourceDurationSeconds: duration,
                    videoName: 'คลิปสินค้าของฉัน.mp4',
                    videoFile: withVideo ? File('split-source.mp4') : null,
                    videoWidth: 1080,
                    videoHeight: 1920,
                    initialPlatforms: platforms,
                    frameSource: (_, __) async => null,
                    previewSegment: (segment) async => previews.add(segment),
                    openClipEditor: (context, request) async {
                      requests.add(request);
                      editorContext = context;
                      return answer?.call(request);
                    },
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(String key) async {
    final finder = _key(key);
    if (finder.evaluate().isEmpty) {
      final parts = _key('clip-split-parts-list');
      final scrollable = parts.evaluate().isNotEmpty
          ? find.descendant(of: parts, matching: find.byType(Scrollable)).first
          : find
              .descendant(
                  of: _key('clip-split-scroll'),
                  matching: find.byType(Scrollable))
              .first;
      await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openParts(SocialPlatform platform) =>
      tap('clip-split-channel-row-${platform.apiValue}');

  Future<List<(double, double)>> partRanges(int count) async {
    previews.clear();
    for (var index = 0; index < count; index++) {
      await tap('clip-split-preview-$index');
    }
    return [
      for (final part in previews) (part.startSeconds, part.endSeconds),
    ];
  }
}

void main() {
  late AuthSession previous;
  setUp(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: 'part-owner', idToken: 'part-token'));
  });
  tearDown(() {
    final sessions = PostDeeAuthSessionStore.instance;
    previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
  });

  group('the clip editor on one part', () {
    testWidgets('opens on the part with the editor\'s own tools',
        (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open();

      expect(harness.time, '0:00 / 0:20');
      expect(_key('clip-editor-handle-start'), findsOneWidget);
      expect(_key('clip-editor-handle-end'), findsOneWidget);
      for (final tool in ['deselect', 'split', 'crop', 'delete']) {
        expect(_key('clip-editor-tool-$tool'), findsOneWidget, reason: tool);
      }
      ClipEditToolTile tile(String tool) =>
          tester.widget<ClipEditToolTile>(_key('clip-editor-tool-$tool'));
      expect(tile('crop').onPressed, isNull,
          reason: 'a split set cannot crop one part');
      expect(tile('delete').onPressed, isNull, reason: 'one piece');
      expect(_key('clip-editor-add'), findsNothing);
      expect(find.text('คลิป 1 · ยาว 0:20.0'), findsOneWidget);
      expect(findDisplayText('พอดีกับ Facebook Reels (ไม่เกิน 0:44.5)'),
          findsOneWidget);
      expect(findDisplayText('ใช้ช่วงเวลานี้กับทุกช่องทางที่เลือก'),
          findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('deselecting and tapping the part work as in the editor',
        (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open();
      await harness.tap('clip-editor-tool-deselect');
      expect(_key('clip-editor-handle-start'), findsNothing);
      expect(_key('clip-editor-tool-add'), findsNothing,
          reason: 'a part never adds clips');
      final strip = tester.getRect(_key('clip-editor-strip'));
      await tester.tapAt(strip.center);
      await tester.pumpAndSettle();
      expect(_key('clip-editor-handle-start'), findsOneWidget);
    });

    testWidgets('the edges stop at the parts beside it', (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open();

      await tester.drag(
          _key('clip-editor-handle-start'), const Offset(-800, 0));
      await tester.pumpAndSettle();
      expect(find.text('คลิป 1 · ยาว 0:30.0'), findsOneWidget);

      await harness.slide(-2000);
      await tester.drag(_key('clip-editor-handle-end'), const Offset(800, 0));
      await tester.pumpAndSettle();
      expect(find.text('คลิป 1 · ยาว 0:40.0'), findsOneWidget);

      await harness.tap('clip-editor-done');
      final result = harness.results.single!;
      expect(result.edited, isFalse);
      expect(result.video.path, _video.path);
      expect(result.section!.startSeconds, 10);
      expect(result.section!.endSeconds, 50);
      expect(harness.picks, 0);
    });

    testWidgets('split and delete one side gives the rest back',
        (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open();
      await harness.slide(-200);
      expect(harness.time, startsWith('0:05'));
      await harness.tap('clip-editor-tool-split');
      expect(find.text('แยกคลิปแล้ว'), findsOneWidget);
      await harness.tap('clip-editor-tool-delete');
      await tester.pump(const Duration(seconds: 2));

      await harness.tap('clip-editor-done');
      final range = harness.results.single!.section!;
      expect(range.startSeconds, 20);
      expect(range.endSeconds, inInclusiveRange(24, 27));
    });

    testWidgets('a part left in two pieces waits on Next', (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open();
      await harness.slide(-200);
      await harness.tap('clip-editor-tool-split');
      await tester.pump(const Duration(seconds: 2));

      await harness.tap('clip-editor-done');
      expect(harness.results, isEmpty);
      expect(_key('clip-editor-every-channel-confirm'), findsNothing,
          reason: 'a part is never turned into a new clip');
      expect(find.text('ตอนหนึ่งเก็บได้ช่วงเดียว ลบส่วนที่เกินก่อน'),
          findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('trimming the head inside the part gives the part back',
        (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open();
      await tester.drag(_key('clip-editor-handle-start'), const Offset(130, 0));
      await tester.pumpAndSettle();
      await harness.tap('clip-editor-done');
      final range = harness.results.single!.section!;
      expect(range.startSeconds, greaterThan(20));
      expect(range.endSeconds, 40);
    });

    testWidgets('an untouched part comes back to the microsecond',
        (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open(
          start: 20.033333, end: 40.066667, earliest: 20.033333);
      await harness.tap('clip-editor-done');
      final range = harness.results.single!.section!;
      expect(range.startSeconds, 20.033333);
      expect(range.endSeconds, 40.066667);
    });

    testWidgets('a part the set refuses keeps the editor open',
        (tester) async {
      String? reason = 'ช่วงเวลาต้องอยู่ในต้นฉบับ';
      final checked = <ChannelTrimRange>[];
      final harness = _EditorHarness(tester);
      await harness.open(check: (context, range) {
        checked.add(range);
        return reason;
      });

      await harness.tap('clip-editor-done');
      expect(harness.results, isEmpty);
      expect(find.text('ช่วงเวลาต้องอยู่ในต้นฉบับ'), findsOneWidget);
      expect((checked.single.startSeconds, checked.single.endSeconds),
          (20, 40));

      reason = null;
      await tester.pump(const Duration(seconds: 2));
      await harness.tap('clip-editor-done');
      expect(harness.results.single!.section!.endSeconds, 40);
    });

    testWidgets('a part over the limit is kept until it is trimmed',
        (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open(start: 0, end: 50, earliest: 0, latest: 60);
      await harness.tap('clip-editor-done');
      expect(harness.results, isEmpty);
      expect(find.text('ยาวเกินไป 0:05.5 ตัดออกอีกหน่อย'), findsOneWidget);
    });

    testWidgets('shared parts say they go to every selected channel',
        (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open(everyChannel: true);
      expect(findDisplayText('ใช้ช่วงเวลานี้กับทุกช่องทางที่เลือก'),
          findsOneWidget);
    });

    testWidgets('closing after a trim asks first', (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open();
      await tester.drag(_key('clip-editor-handle-start'), const Offset(130, 0));
      await tester.pumpAndSettle();
      await harness.tap('clip-editor-close');
      expect(_key('clip-editor-discard'), findsOneWidget);
      await harness.tap('clip-editor-discard');
      expect(harness.results.single, isNull);
    });

    testWidgets('says why Next waits in English', (tester) async {
      final harness = _EditorHarness(tester);
      await harness.open(locale: 'en');
      await harness.slide(-200);
      await harness.tap('clip-editor-tool-split');
      await tester.pump(const Duration(seconds: 2));
      await harness.tap('clip-editor-done');
      expect(
          find.text(
              'A part keeps only one section. Delete the extra piece first.'),
          findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    test('the one-section message is translated in every catalog', () {
      const english =
          'A part keeps only one section. Delete the extra piece first.';
      for (final code in ['vi', 'tl', 'ja', 'es', 'pt']) {
        final text = translatePostDeeEnglish(code, english);
        expect(text, isNot(english), reason: code);
        expect(text.trim(), isNotEmpty, reason: code);
      }
    });
  });

  group('Adjust on the split screen', () {
    testWidgets('opens the clip editor on the part and keeps its answer',
        (tester) async {
      final harness = _SplitHarness(tester)
        ..answer = (request) => ClipEditorResult(
              video: request.video,
              edited: false,
              section: ChannelTrimRange.snapped(
                  startSeconds: 5, endSeconds: 175),
            );
      await harness.mount();
      await harness.openParts(SocialPlatform.youtubeShorts);
      await harness.tap('clip-split-range-0');

      final request = harness.requests.single;
      expect(request.video.path, 'split-source.mp4');
      expect(request.video.width, 1080);
      expect(request.video.height, 1920);
      expect(request.durationSeconds, 360);
      expect(request.pickVideo, isNull);
      expect(request.ownerSession, isNotNull);
      final section = request.section!;
      expect(section.channels, ['YouTube Shorts']);
      expect((section.initialRange.startSeconds, section.initialRange.endSeconds),
          (0, 180));
      final part = section.part!;
      expect(part.earliestStartSeconds, 0);
      expect(part.latestEndSeconds, 180, reason: 'the next part starts at 3:00');
      expect(part.everyChannel, isFalse);

      // The set's own rules still apply when the seller taps Next.
      final context = harness.editorContext!;
      expect(
          part.check!(context,
              const ChannelTrimRange(startSeconds: 0, endSeconds: 200)),
          isNotNull);
      expect(
          part.check!(context,
              const ChannelTrimRange(startSeconds: 5, endSeconds: 175)),
          isNull);

      expect(_key('clip-split-range-dialog'), findsNothing);
      expect(_key('clip-split-parts-sheet'), findsOneWidget);
      expect(await harness.partRanges(2), [(5, 175), (180, 360)]);
    });

    testWidgets('closing the editor never moves a part', (tester) async {
      final harness = _SplitHarness(tester);
      await harness.mount();
      await harness.openParts(SocialPlatform.youtubeShorts);
      await harness.tap('clip-split-range-1');
      final part = harness.requests.single.section!.part!;
      expect(part.earliestStartSeconds, 180);
      expect(part.latestEndSeconds, 360);
      expect(await harness.partRanges(2), [(0, 180), (180, 360)]);
    });

    testWidgets('shared parts name every selected channel', (tester) async {
      final harness = _SplitHarness(tester);
      await harness.mount(platforms: const {
        SocialPlatform.youtubeShorts,
        SocialPlatform.instagramReels,
      });
      await harness.tap('clip-split-same-parts');
      await harness.openParts(SocialPlatform.youtubeShorts);
      await harness.tap('clip-split-range-0');
      final section = harness.requests.single.section!;
      expect(section.channels, ['YouTube Shorts', 'Instagram Reels']);
      expect(section.part!.everyChannel, isTrue);
    });

    testWidgets('without the clip file the old part screen still opens',
        (tester) async {
      final harness = _SplitHarness(tester);
      await harness.mount(withVideo: false);
      await harness.openParts(SocialPlatform.youtubeShorts);
      await harness.tap('clip-split-range-0');
      expect(harness.requests, isEmpty);
      expect(_key('clip-split-range-dialog'), findsOneWidget);
    });
  });
}
