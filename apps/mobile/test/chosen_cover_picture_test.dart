import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/picture_content_box.dart';
import 'package:postdee_mobile/features/uploader/picture_content_cover.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';

// Owner request 2026-12-15: when a post fills the screen from a picture
// between black bars, its uploaded cover is cut from that picture, and the
// app shows the chosen cover cut the same way.
void main() {
  final png = File('assets/images/brand/postdee_mark.png').readAsBytesSync();
  const bars = PictureContentBox(left: 0, top: .4, width: 1, height: .2);
  const imageKey = ValueKey('cover-image');

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(width: 90, height: 160, child: child),
            ),
          ),
        ),
      );

  testWidgets('without a picture to cut, the cover is drawn as it is',
      (tester) async {
    await pump(
        tester,
        ChosenCoverPicture(
            bytes: png, fit: BoxFit.contain, imageKey: imageKey));

    expect(find.byType(PictureContentCover), findsNothing);
    expect(tester.widget<Image>(find.byKey(imageKey)).fit, BoxFit.contain);
  });

  testWidgets('with the picture, the cover is cut from it as the upload is',
      (tester) async {
    await pump(tester,
        ChosenCoverPicture(bytes: png, content: bars, imageKey: imageKey));

    final cover =
        tester.widget<PictureContentCover>(find.byType(PictureContentCover));
    expect(cover.content, bars);
    expect(cover.frameAspectRatio, pictureCoverShape);
    expect(tester.widget<Image>(find.byKey(imageKey)).fit, BoxFit.fill);
  });

  testWidgets('review cuts only a chosen cover, never the clip still',
      (tester) async {
    final chosen = CoverEditorResult(
      localImagePath: 'cover.jpg',
      sizeBytes: png.length,
      design: const CoverDesign(coverFrameTimeMs: 1200),
      imageBytes: png,
    );
    await pump(tester,
        PublishReviewThumbnail(coverResult: chosen, coverContent: bars));
    expect(
        tester
            .widget<PictureContentCover>(find.byType(PictureContentCover))
            .content,
        bars);

    await pump(
        tester,
        PublishReviewThumbnail(
            coverResult: null, previewImageBytes: png, coverContent: bars));
    expect(find.byType(PictureContentCover), findsNothing);
  });
}
