import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';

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

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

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
