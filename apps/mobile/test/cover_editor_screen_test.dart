import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/cover_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';

Future<void> _dragUntilBuilt(WidgetTester tester, Finder finder) async {
  for (var attempt = 0;
      attempt < 8 && finder.evaluate().isEmpty;
      attempt += 1) {
    await tester.drag(find.byType(ListView), const Offset(0, -260));
    await tester.pumpAndSettle();
  }
  expect(finder, findsOneWidget);
}

const _removedDecorationKeys = [
  'cover-text-field',
  'cover-draggable-text',
  'cover-font-prompt',
  'cover-font-anuphan',
  'cover-weight-400',
  'cover-weight-700',
  'cover-size-52',
  'cover-text-color-0',
  'cover-background-color-0',
  'cover-position-top',
  'cover-position-center',
  'cover-position-bottom',
  'cover-source-gallery',
];

void main() {
  testWidgets('chooses only a video frame and exports it without decoration',
      (tester) async {
    final root = Directory.systemTemp.createTempSync('postdee-cover-ui-');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final video = File('${root.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync(List<int>.filled(16, 1));
    final cover = File('${root.path}${Platform.pathSeparator}cover.png')
      ..writeAsBytesSync(const [137, 80, 78, 71]);
    CoverImageRequest? processedRequest;
    CoverEditorResult? savedResult;

    await tester.pumpWidget(
      MaterialApp(
        home: CoverEditorScreen(
          videoFile: video,
          videoName: 'clip.mp4',
          initialResult: CoverEditorResult(
            localImagePath: cover.path,
            sizeBytes: cover.lengthSync(),
            design: const CoverDesign(coverFrameTimeMs: 20000),
            durationMs: 20000,
          ),
          platforms: const [
            SocialPlatform.tiktok,
            SocialPlatform.youtubeShorts,
            SocialPlatform.instagramReels,
            SocialPlatform.facebookReels,
          ],
          probeDuration: (_) async => 20,
          readFrameStill: (_, __) async => null,
          processCover: (request) async {
            processedRequest = request;
            return CoverEditorResult(
              localImagePath: cover.path,
              sizeBytes: cover.lengthSync(),
              design: request.design,
              durationMs: request.durationMs,
            );
          },
          onSaved: (result) => savedResult = result,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('เลือกหน้าปก'), findsOneWidget);
    expect(find.text('แต่งหน้าปก'), findsNothing);
    await _dragUntilBuilt(
      tester,
      find.byKey(const ValueKey('cover-frame-instruction')),
    );
    expect(find.text('เลื่อนเลือกภาพจากคลิป'), findsOneWidget);
    await _dragUntilBuilt(
      tester,
      find.byKey(const ValueKey('cover-frame-slider')),
    );

    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('cover-frame-slider')),
    );
    expect(slider.max, 19900);
    expect(slider.value, 19900);
    slider.onChanged!(20000);
    await tester.pump();

    await _dragUntilBuilt(
      tester,
      find.byKey(const ValueKey('cover-platform-capability-notice')),
    );
    for (final key in _removedDecorationKeys) {
      expect(find.byKey(ValueKey(key), skipOffstage: false), findsNothing,
          reason: key);
    }
    expect(find.byType(TextField, skipOffstage: false), findsNothing);
    expect(find.byType(ChoiceChip, skipOffstage: false), findsNothing);
    for (final removedLabel in [
      'ข้อความบนหน้าปก (ไม่ใส่ก็ได้)',
      'ฟอนต์',
      'ความหนาและขนาด',
      'สีข้อความ',
      'พื้นหลังข้อความ',
      'ตำแหน่งข้อความ',
    ]) {
      expect(find.text(removedLabel, skipOffstage: false), findsNothing,
          reason: removedLabel);
    }

    expect(
        find.textContaining('Instagram Reels: ใช้เฟรมที่เลือกเป็นหน้าปก'),
        findsOneWidget);
    expect(
        find.textContaining(
            'Facebook Reels: Facebook อาจใช้เฟรมอื่นเป็นหน้าปก'),
        findsOneWidget);
    expect(
        find.textContaining(
            'TikTok: โพสต์ตรงใช้เฟรมที่เลือก ถ้าส่งเป็นร่างใน TikTok ให้เลือกหน้าปกใน TikTok'),
        findsOneWidget);
    expect(find.textContaining('YouTube Shorts: เลือกหน้าปกในแอป YouTube'),
        findsOneWidget);
    expect(find.textContaining('แต่ง'), findsNothing);
    expect(find.textContaining('Facebook Video'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('cover-save-button')));
    await tester.tap(find.byKey(const ValueKey('cover-save-button')));
    await tester.pumpAndSettle();

    expect(processedRequest, isNotNull);
    expect(processedRequest!.design.coverFrameTimeMs, 19900);
    expect(processedRequest!.durationMs, 20000);
    expect(processedRequest!.sourceKind, CoverSourceKind.videoFrame);
    expect(processedRequest!.sourceImageFile, isNull);
    expect(processedRequest!.design.text, isEmpty);
    expect(savedResult?.localImagePath, cover.path);
  });

  testWidgets(
      'a cover decorated by an earlier build reopens on its frame and saves '
      'without its old text', (tester) async {
    final root = Directory.systemTemp.createTempSync('postdee-cover-legacy-');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final video = File('${root.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync(List<int>.filled(16, 1));
    final cover = File('${root.path}${Platform.pathSeparator}cover.jpg')
      ..writeAsBytesSync(const [255, 216, 255]);
    CoverImageRequest? processedRequest;

    await tester.pumpWidget(
      MaterialApp(
        home: CoverEditorScreen(
          videoFile: video,
          videoName: 'clip.mp4',
          initialResult: CoverEditorResult(
            localImagePath: cover.path,
            sizeBytes: cover.lengthSync(),
            design: const CoverDesign(
              coverFrameTimeMs: 4200,
              text: 'ข้อความเดิม',
              fontFamily: CoverFontFamily.anuphan,
              fontWeight: 600,
              fontSize: 40,
              textColor: Color(0xFF123456),
              backgroundColor: Color(0x88112233),
              dx: .33,
              dy: .66,
            ),
            durationMs: 20000,
          ),
          platforms: const [SocialPlatform.instagramReels],
          probeDuration: (_) async => 20,
          readFrameStill: (_, __) async => null,
          processCover: (request) async {
            processedRequest = request;
            return CoverEditorResult(
              localImagePath: cover.path,
              sizeBytes: cover.lengthSync(),
              design: request.design,
              durationMs: request.durationMs,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ข้อความเดิม', skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('cover-draggable-text')), findsNothing);
    await _dragUntilBuilt(
      tester,
      find.byKey(const ValueKey('cover-frame-slider')),
    );
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('cover-frame-slider')))
          .value,
      4200,
    );

    await tester.ensureVisible(find.byKey(const ValueKey('cover-save-button')));
    await tester.tap(find.byKey(const ValueKey('cover-save-button')));
    await tester.pumpAndSettle();

    final design = processedRequest!.design;
    expect(design.coverFrameTimeMs, 4200);
    expect(design.text, isEmpty);
    expect(design.fontFamily, const CoverDesign().fontFamily);
    expect(design.fontWeight, const CoverDesign().fontWeight);
    expect(design.fontSize, const CoverDesign().fontSize);
    expect(design.textColor, const CoverDesign().textColor);
    expect(design.backgroundColor, const CoverDesign().backgroundColor);
    expect(design.dx, const CoverDesign().dx);
    expect(design.dy, const CoverDesign().dy);
  });
}
