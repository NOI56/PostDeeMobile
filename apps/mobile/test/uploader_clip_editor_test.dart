import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/uploader_wizard_test_navigation.dart';

PickedVideoFile _video(String name, {int width = 1080, int height = 1920}) {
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
    width: width,
    height: height,
    durationSeconds: 30,
  );
}

Finder _key(String value) => find.byKey(ValueKey(value), skipOffstage: false);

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

Future<void> _pump(
  WidgetTester tester, {
  required PickedVideoFile picked,
  required _Editor editor,
  bool enabled = true,
}) async {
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
        openClipEditor: editor.open,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester) async {
  final picker = _key('uploader-video-preview-picker');
  await tester.ensureVisible(picker);
  await tester.tap(picker);
  await tester.pumpAndSettle();
}

Future<void> _tapEditButton(WidgetTester tester) async {
  final button = _key('uploader-clip-edit-button');
  await tester.scrollUntilVisible(button, 300, scrollable: uploaderMainScroll);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a picked clip opens the editor; closing it keeps the clip',
      (tester) async {
    final picked = _video('clip.mp4');
    final editor = _Editor();
    await _pump(tester, picked: picked, editor: editor);

    await _pick(tester);
    expect(editor.requests, hasLength(1));
    final request = editor.requests.single;
    expect(request.video.path, picked.path);
    expect(request.video.width, 1080);
    expect(request.video.height, 1920);
    expect(request.pickVideo, isNotNull);
    expect(_key('uploader-step-video'), findsOneWidget);
    expect(_key('uploader-clip-edit-button'), findsOneWidget);
  });

  testWidgets('"ตัดต่อคลิป" has its own row right under the clip',
      (tester) async {
    // Pixel_8, 2026-11-29: as the third button in one row it wrapped onto a
    // third line, under the bottom bar whenever a length warning showed.
    final picked = _video('clip.mp4');
    final editor = _Editor();
    await _pump(tester, picked: picked, editor: editor);

    await _pick(tester);
    final edit = tester.getRect(_key('uploader-clip-edit-button'));
    final cover = tester.getRect(_key('uploader-cover-edit-button'));
    final change = tester.getRect(_key('uploader-video-preview-picker'));
    expect(edit.bottom, lessThanOrEqualTo(cover.top));
    expect(edit.bottom, lessThanOrEqualTo(change.top));
    expect(edit.width, greaterThan(cover.width));
    expect(edit.width, greaterThan(change.width));
  });

  testWidgets('next without edits moves on with the same clip', (tester) async {
    final picked = _video('clip.mp4');
    final editor = _Editor()
      ..answers.add(
          (request) => ClipEditorResult(video: request.video, edited: false));
    await _pump(tester, picked: picked, editor: editor);

    await _pick(tester);
    expect(_key('uploader-step-caption'), findsOneWidget);
    await goToUploaderStep(tester, 0);
    expect(find.text('clip.mp4'), findsWidgets);
  });

  testWidgets('an edited clip replaces the picked one', (tester) async {
    final picked = _video('clip.mp4');
    final first = _video('clip-edit.mp4', height: 1080);
    final second = _video('clip-edit-2.mp4');
    final editor = _Editor();
    editor.answers
      ..add((_) => editor.edited(first))
      ..add((_) => editor.edited(second));
    await _pump(tester, picked: picked, editor: editor);

    await _pick(tester);
    expect(_key('uploader-step-caption'), findsOneWidget);
    await goToUploaderStep(tester, 0);
    expect(find.text('clip-edit.mp4'), findsWidgets);
    expect(find.text('clip.mp4'), findsNothing);

    // Editing again starts from the edited clip; the older edit is removed
    // once the newer one is in place.
    await _tapEditButton(tester);
    expect(editor.requests, hasLength(2));
    expect(editor.requests.last.video.path, first.path);
    expect(editor.cleanups, ['clip-edit.mp4']);
    await goToUploaderStep(tester, 0);
    expect(find.text('clip-edit-2.mp4'), findsWidgets);
  });

  testWidgets('without the editor nothing opens and no button shows',
      (tester) async {
    final picked = _video('clip.mp4');
    final editor = _Editor();
    await _pump(tester, picked: picked, editor: editor, enabled: false);

    await _pick(tester);
    expect(editor.requests, isEmpty);
    expect(_key('uploader-clip-edit-button'), findsNothing);
    expect(_key('uploader-step-video'), findsOneWidget);
  });
}
