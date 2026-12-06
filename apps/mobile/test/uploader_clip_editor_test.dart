import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Replaces the native interface already used by video_player.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';

// Choosing a channel's part in the editor is covered by
// uploader_trim_flow_test.dart ("the clip editor chooses the part on
// phones").

PickedVideoFile _video(String name) {
  final directory = Directory.systemTemp.createTempSync('postdee-clip-editor-');
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  final file = File('${directory.path}${Platform.pathSeparator}$name')
    ..writeAsBytesSync(List<int>.filled(2048, 1));
  return PickedVideoFile(
    name: name,
    path: file.path,
    sizeBytes: file.lengthSync(),
    width: 1080,
    height: 1920,
    durationSeconds: 30,
  );
}

Finder _key(String value) => find.byKey(ValueKey(value), skipOffstage: false);

/// Lets "watch clip" open a player without the native plugin.
class _PreviewVideoPlatform extends VideoPlayerPlatform {
  final events = <int, StreamController<VideoEvent>>{};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = events.length + 1;
    events[id] = StreamController<VideoEvent>(onListen: () {
      events[id]!.add(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 30),
        size: const Size(1080, 1920),
      ));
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
  Future<void> play(int playerId) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.blue);
}

/// Answers the editor in turn; with no answer left it closes empty.
class _Editor {
  final requests = <ClipEditorRequest>[];
  final cleanups = <String>[];
  final answers = <ClipEditorResult? Function(ClipEditorRequest request)>[];

  Future<ClipEditorResult?> open(
      BuildContext context, ClipEditorRequest request) async {
    requests.add(request);
    if (answers.isEmpty) return null;
    return answers.removeAt(0)(request);
  }

  ClipEditorResult edited(PickedVideoFile video) => ClipEditorResult(
        video: video,
        edited: true,
        cleanup: () async => cleanups.add(video.name),
      );
}

Future<void> _pumpComposer(
  WidgetTester tester, {
  required PickedVideoFile picked,
  required _Editor editor,
  bool enabled = true,
}) async {
  tester.view.physicalSize = const Size(430, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final previousPlatform = VideoPlayerPlatform.instance;
  VideoPlayerPlatform.instance = _PreviewVideoPlatform();
  addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: UploaderScreen(
        probePublishMedia: probeValidPublishMedia,
        loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
        loadSocialConnections: () => SynchronousFuture(const []),
        pickVideo: () async => picked,
        enableClipEditor: enabled,
        openClipEditor: editor.open,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  // A new post opens on the channels step; the picker is on the clip step.
  await goToUploaderStep(tester, 0);
  final picker = _key('uploader-video-preview-picker');
  await tester.ensureVisible(picker);
  await tester.tap(picker);
  await tester.pumpAndSettle();
}

Future<void> _openWatchClip(WidgetTester tester) async {
  final watch = _key('uploader-video-preview-open');
  await tester.ensureVisible(watch);
  await tester.pumpAndSettle();
  await tester.tap(watch);
  await tester.pumpAndSettle();
  expect(find.byType(PostVideoPreviewScreen), findsOneWidget);
}

/// "Watch clip", then the scissors in the preview's top-right corner.
Future<void> _editFromPreview(WidgetTester tester) async {
  await _openWatchClip(tester);
  await tester.tap(_key('post-video-preview-edit-clip'));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
  expect(find.byType(PostVideoPreviewScreen), findsNothing);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
      'the preview scissors edit a clip of any length; the edit replaces it',
      (tester) async {
    // Owner, 2026-12-02: a shortcut in the preview's top-right corner, so a
    // seller can cut parts out even when no channel finds the clip too long.
    final picked = _video('clip.mp4');
    final first = _video('clip-edit.mp4');
    final second = _video('clip-edit-2.mp4');
    final editor = _Editor();
    editor.answers
      ..add((_) => editor.edited(first))
      ..add((_) => editor.edited(second));
    await _pumpComposer(tester, picked: picked, editor: editor);

    await _editFromPreview(tester);
    expect(editor.requests, hasLength(1));
    final request = editor.requests.single;
    expect(request.section, isNull);
    expect(request.video.path, picked.path);
    expect(request.pickVideo, isNotNull);
    expect(request.ownerSession, isNotNull);
    expect(_key('uploader-step-video'), findsOneWidget);
    expect(find.text('clip-edit.mp4'), findsWidgets);
    expect(find.text('clip.mp4'), findsNothing);

    // Editing again starts from the edited clip; the older edit is removed
    // once the newer one is in place.
    await _editFromPreview(tester);
    expect(editor.requests, hasLength(2));
    expect(editor.requests.last.video.path, first.path);
    expect(editor.cleanups, ['clip-edit.mp4']);
    expect(find.text('clip-edit-2.mp4'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the editor or keeping the clip changes nothing',
      (tester) async {
    final picked = _video('clip.mp4');
    final editor = _Editor();
    editor.answers
      ..add((_) => null)
      ..add((request) => ClipEditorResult(video: request.video, edited: false));
    await _pumpComposer(tester, picked: picked, editor: editor);

    await _editFromPreview(tester);
    await _editFromPreview(tester);
    expect(editor.requests, hasLength(2));
    expect(editor.cleanups, isEmpty);
    expect(_key('uploader-step-video'), findsOneWidget);
    expect(find.text('clip.mp4'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without the editor the preview has no scissors',
      (tester) async {
    final picked = _video('clip.mp4');
    final editor = _Editor();
    await _pumpComposer(tester, picked: picked, editor: editor, enabled: false);

    await _openWatchClip(tester);
    expect(_key('post-video-preview-edit-clip'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(editor.requests, isEmpty);
  });

  for (final enabled in [true, false]) {
    testWidgets(
        'a picked clip stays on the clip step with no editor and no edit '
        'button (editor ${enabled ? 'on' : 'off'})', (tester) async {
      // Owner, 2026-11-30: picking a clip must not jump into the editor,
      // and "ตัดต่อคลิป" is gone; the editor replaces "เลือกช่วงคลิป".
      final picked = _video('clip.mp4');
      final requests = <ClipEditorRequest>[];
      tester.view.physicalSize = const Size(430, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: () => SynchronousFuture(const []),
            pickVideo: () async => picked,
            enableClipEditor: enabled,
            openClipEditor: (context, request) async {
              requests.add(request);
              return null;
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await goToUploaderStep(tester, 0);

      final picker = _key('uploader-video-preview-picker');
      await tester.ensureVisible(picker);
      await tester.tap(picker);
      await tester.pumpAndSettle();

      expect(requests, isEmpty);
      expect(_key('uploader-step-video'), findsOneWidget);
      expect(find.text('clip.mp4'), findsWidgets);
      expect(_key('uploader-clip-edit-button'), findsNothing);
      expect(find.text('ตัดต่อคลิป'), findsNothing);
    });
  }
}
