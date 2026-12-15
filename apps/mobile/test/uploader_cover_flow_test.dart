import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/cover_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/picture_content_box.dart';
import 'package:postdee_mobile/features/uploader/picture_content_cover.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_tiktok_video_preparer.dart';
import 'support/uploader_wizard_test_navigation.dart';

PickedVideoFile _pickedVideo({int width = 1080, int height = 1920}) {
  final directory = Directory.systemTemp.createTempSync('postdee-cover-flow-');
  addTearDown(() {
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  });
  final file = File('${directory.path}${Platform.pathSeparator}clip.mp4')
    ..writeAsBytesSync(List<int>.filled(2048, 1));
  return PickedVideoFile(
    name: 'clip.mp4',
    path: file.path,
    sizeBytes: file.lengthSync(),
    width: width,
    height: height,
  );
}

Future<void> _pickVideo(WidgetTester tester) async {
  // A new post opens on the channels step; the picker is on the clip step.
  await goToUploaderStep(tester, 0);
  final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
  await tester.ensureVisible(picker);
  await tester.tap(picker);
  await tester.pumpAndSettle();
}

Future<void> _openCoverEditor(WidgetTester tester) async {
  final editCover = find.byKey(const ValueKey('uploader-cover-edit-button'));
  await tester.scrollUntilVisible(
    editCover,
    300,
    scrollable: uploaderMainScroll,
  );
  await tester.ensureVisible(editCover);
  await tester.tap(editCover);
  await tester.pumpAndSettle();
}

Future<void> _enterCaption(WidgetTester tester) async {
  await goToUploaderStep(tester, 1);
  final caption = find.byKey(const ValueKey('uploader-caption-field'));
  await tester.scrollUntilVisible(
    caption,
    300,
    scrollable: uploaderMainScroll,
  );
  await tester.enterText(caption, 'โพสต์พร้อมหน้าปก');
  await tester.pumpAndSettle();
}

Future<void> _selectAllPlatforms(WidgetTester tester) async {
  await goToUploaderStep(tester, 2);
  final scrollable = uploaderMainScroll;
  final selectAll = find.byKey(const ValueKey('uploader-select-all-platforms'));
  await tester.scrollUntilVisible(
    selectAll,
    300,
    scrollable: scrollable,
  );
  await tester.tap(selectAll);
  await tester.pumpAndSettle();
  await tester.drag(scrollable, const Offset(0, 3000));
  await tester.pumpAndSettle();
  await goToUploaderStep(tester, 0);
}

Future<void> _completePlatformSettings(
    WidgetTester tester, String platform) async {
  if (platform != 'YOUTUBE_SHORTS' && platform != 'FACEBOOK_REELS') return;
  await goToUploaderStep(tester, 2);
  final settings = find.byKey(ValueKey('uploader-platform-settings-$platform'));
  await tester.ensureVisible(settings);
  await tester.pumpAndSettle();
  await tester.tap(settings);
  await tester.pumpAndSettle();
  for (final key in platform == 'YOUTUBE_SHORTS'
      ? const [
          'uploader-youtube-made-for-kids-no',
          'uploader-youtube-synthetic-no',
        ]
      : const ['uploader-facebook-publish', 'uploader-facebook-ai-no']) {
    final control = find.byKey(ValueKey(key));
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }
  final save = find.byKey(const ValueKey('uploader-platform-settings-save'));
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'a game recording read as its stored portrait frame takes the shape of '
      'its decoded still: the landscape switch shows and the cover picker '
      'draws it landscape', (tester) async {
    // Owner, 2026-12-14: a landscape game screen recording read as
    // 720 x 1600 had no switch beside the card, and the cover picker
    // squeezed it, while the card's still (what FFmpeg decodes) was landscape.
    final pickedVideo = _pickedVideo(width: 720, height: 1600);
    final still = File('assets/images/brand/postdee_mark.png').absolute;
    CoverEditorRequest? editorRequest;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: () => SynchronousFuture(
              const [
                SocialConnectionResult(
                  platform: 'FACEBOOK_REELS',
                  connected: true,
                  externalAccountId: 'facebook-seller',
                ),
              ],
            ),
            pickVideo: () async => pickedVideo,
            coverImageProcessor: (request) async => CoverEditorResult(
              localImagePath: still.path,
              sizeBytes: still.lengthSync(),
              design: request.design,
              pictureWidth: request.fullFrame ? 1080 : null,
              pictureHeight: request.fullFrame ? 486 : null,
            ),
            openCoverEditor: (context, request) async {
              editorRequest = request;
              return null;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _pickVideo(tester);
    await _selectAllPlatforms(tester);

    expect(find.textContaining('1600 × 720 px'), findsOneWidget);
    expect(find.textContaining('720 × 1600'), findsNothing);
    final fitChoice =
        find.byKey(const ValueKey('uploader-picture-fit-choice'));
    await tester.scrollUntilVisible(fitChoice, -200,
        scrollable: uploaderMainScroll);
    expect(fitChoice, findsOneWidget);

    await _openCoverEditor(tester);
    expect(editorRequest?.pictureAspectRatio, closeTo(1600 / 720, 1e-9));
  });

  testWidgets('a still of the same shape leaves the read size alone',
      (tester) async {
    final pickedVideo = _pickedVideo(width: 720, height: 1600);
    final still = File('assets/images/brand/postdee_mark.png').absolute;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: () => SynchronousFuture(const []),
            pickVideo: () async => pickedVideo,
            coverImageProcessor: (request) async => CoverEditorResult(
              localImagePath: still.path,
              sizeBytes: still.lengthSync(),
              design: request.design,
              pictureWidth: 864,
              pictureHeight: 1920,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _pickVideo(tester);

    expect(find.textContaining('720 × 1600 px'), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-picture-fit-choice')),
        findsNothing);
  });

  group('a portrait clip with a landscape picture between black bars', () {
    // Owner request 2026-12-15: such a clip gets the same switch, and fill
    // shows the middle of the picture, not of the frame.
    const bars = PictureContentBox(left: 0, top: .4, width: 1, height: .2);

    Future<List<String>> mountWith(
        WidgetTester tester, PictureContentBox? content,
        {UploaderCoverEditorLauncher? openCoverEditor}) async {
      final pickedVideo = _pickedVideo(width: 720, height: 1600);
      final still = File('assets/images/brand/postdee_mark.png').absolute;
      final reads = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UploaderScreen(
              probePublishMedia: probeValidPublishMedia,
              loadSocialPublishingReadiness:
                  connectedPublishingReadinessForTests,
              loadSocialConnections: () => SynchronousFuture(const []),
              pickVideo: () async => pickedVideo,
              openCoverEditor: openCoverEditor,
              readPictureContent: (path, {durationSeconds}) async {
                reads.add(path);
                return content;
              },
              coverImageProcessor: (request) async => CoverEditorResult(
                localImagePath: still.path,
                sizeBytes: still.lengthSync(),
                design: request.design,
                pictureWidth: 864,
                pictureHeight: 1920,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _pickVideo(tester);
      return reads;
    }

    testWidgets('gets the switch, and fill shows the picture\'s middle',
        (tester) async {
      final reads = await mountWith(tester, bars);

      expect(reads, isNotEmpty);
      expect(find.textContaining('720 × 1600 px'), findsOneWidget);
      final fitChoice =
          find.byKey(const ValueKey('uploader-picture-fit-choice'));
      expect(fitChoice, findsOneWidget);
      // Only the switch's small "fill" screen draws the picture's middle;
      // the card still shows the whole frame.
      expect(find.byType(PictureContentCover), findsOneWidget);

      final fill = find.byKey(const ValueKey('uploader-picture-fit-fill'));
      await tester.ensureVisible(fill);
      await tester.pumpAndSettle();
      await tester.tap(fill);
      await tester.pumpAndSettle();

      // Now the card too.
      final covers = tester
          .widgetList<PictureContentCover>(find.byType(PictureContentCover))
          .toList();
      expect(covers, hasLength(2));
      for (final cover in covers) {
        expect(cover.content, bars);
        expect(cover.frameAspectRatio, closeTo(720 / 1600, 1e-9));
      }
    });

    testWidgets(
        'with fill, the cover picker and a chosen cover show the picture '
        'cut as the send uploads it', (tester) async {
      final coverFile = File('assets/images/brand/postdee_mark.png').absolute;
      final requests = <CoverEditorRequest>[];
      await mountWith(tester, bars, openCoverEditor: (context, request) async {
        requests.add(request);
        return CoverEditorResult(
          localImagePath: coverFile.path,
          sizeBytes: coverFile.lengthSync(),
          design: const CoverDesign(coverFrameTimeMs: 1200),
        );
      });
      final fill = find.byKey(const ValueKey('uploader-picture-fit-fill'));
      await tester.ensureVisible(fill);
      await tester.pumpAndSettle();
      await tester.tap(fill);
      await tester.pumpAndSettle();
      await _openCoverEditor(tester);

      expect(requests.single.pictureContent, bars);
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('uploader-video-preview-open')), -300,
          scrollable: uploaderMainScroll);
      await tester.pumpAndSettle();
      final inCover = pictureContentInCover(bars, frameShape: 720 / 1600);
      final card = find.ancestor(
          of: find.byKey(const ValueKey('uploader-cover-preview-image')),
          matching: find.byType(PictureContentCover));
      expect(tester.widget<PictureContentCover>(card).content, inCover);
      expect(tester.widget<PictureContentCover>(card).frameAspectRatio,
          pictureCoverShape);

      // The whole picture shows the chosen cover as it is.
      final whole = find.byKey(const ValueKey('uploader-picture-fit-whole'));
      await tester.ensureVisible(whole);
      await tester.pumpAndSettle();
      await tester.tap(whole);
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(find.byKey(const ValueKey('uploader-cover-preview-image')),
          findsOneWidget);
    });

    testWidgets('a portrait clip without bars still has no switch',
        (tester) async {
      await mountWith(
          tester, const PictureContentBox(left: 0, top: 0, width: 1, height: 1));
      expect(find.byKey(const ValueKey('uploader-picture-fit-choice')),
          findsNothing);
    });
  });

  testWidgets('opens the cover editor and previews the saved cover',
      (tester) async {
    final pickedVideo = _pickedVideo();
    final coverFile = File('assets/images/brand/postdee_mark.png').absolute;
    CoverEditorRequest? editorRequest;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: () => SynchronousFuture(
              const [
                SocialConnectionResult(
                  platform: 'INSTAGRAM_REELS',
                  connected: true,
                  externalAccountId: 'instagram-seller',
                ),
              ],
            ),
            pickVideo: () async => pickedVideo,
            openCoverEditor: (context, request) async {
              editorRequest = request;
              return CoverEditorResult(
                localImagePath: coverFile.path,
                sizeBytes: coverFile.lengthSync(),
                design: const CoverDesign(coverFrameTimeMs: 4500),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _pickVideo(tester);
    await _selectAllPlatforms(tester);
    await _openCoverEditor(tester);

    expect(editorRequest?.videoFile.path, pickedVideo.path);
    expect(editorRequest?.platforms.single.apiValue, 'INSTAGRAM_REELS');
    // The picker draws the clip in the shape the composer read, not the
    // player's stored shape (owner, 2026-12-11: a squeezed landscape clip).
    expect(editorRequest?.pictureAspectRatio, closeTo(1080 / 1920, 1e-9));
    // The saved cover shows in the preview only: no "cover saved" notice and
    // no selected-frame time under the buttons.
    expect(find.text('บันทึกหน้าปกแล้ว'), findsNothing);
    expect(find.byKey(const ValueKey('uploader-cover-time')), findsNothing);
    expect(find.textContaining('เลือกเฟรมที่'), findsNothing);
    // The longer clip step can dispose the offscreen preview. Reveal that
    // separate list item before checking the saved image.
    final preview = find.byKey(const ValueKey('uploader-video-preview-open'));
    await tester.scrollUntilVisible(preview, -200, scrollable: uploaderMainScroll);
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-cover-preview-image')),
        findsOneWidget);
  });

  for (final landscape in const [true, false]) {
    testWidgets(
        landscape
            ? 'a landscape clip previews its whole frame on black'
            : 'a 9:16 clip keeps the full-bleed preview',
        (tester) async {
      final pickedVideo = landscape
          ? _pickedVideo(width: 1920, height: 1080)
          : _pickedVideo();
      final still = File('assets/images/brand/postdee_mark.png').absolute;
      final posterRequests = <CoverImageRequest>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UploaderScreen(
              probePublishMedia: probeValidPublishMedia,
              loadSocialPublishingReadiness:
                  connectedPublishingReadinessForTests,
              loadSocialConnections: () => SynchronousFuture(const []),
              pickVideo: () async => pickedVideo,
              coverImageProcessor: (request) async {
                posterRequests.add(request);
                return CoverEditorResult(
                  localImagePath: still.path,
                  sizeBytes: still.lengthSync(),
                  design: request.design,
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _pickVideo(tester);
      await tester.pumpAndSettle();

      expect(posterRequests, isNotEmpty);
      expect(posterRequests.last.fullFrame, isTrue,
          reason: 'the preview still keeps the whole frame');
      final preview = find.byKey(const ValueKey('uploader-video-preview-open'));
      await tester.scrollUntilVisible(preview, -200,
          scrollable: uploaderMainScroll);
      await tester.pumpAndSettle();

      final image = tester.widget<Image>(
          find.byKey(const ValueKey('uploader-cover-preview-image')));
      expect(image.fit, landscape ? BoxFit.contain : BoxFit.cover);
      expect(find.byKey(const ValueKey('uploader-cover-preview-letterboxed')),
          landscape ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('a chosen 9:16 cover of a landscape clip fills the card as it is',
      (tester) async {
    final pickedVideo = _pickedVideo(width: 1920, height: 1080);
    final coverFile = File('assets/images/brand/postdee_mark.png').absolute;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: () => SynchronousFuture(
              const [
                SocialConnectionResult(
                  platform: 'INSTAGRAM_REELS',
                  connected: true,
                  externalAccountId: 'instagram-seller',
                ),
              ],
            ),
            pickVideo: () async => pickedVideo,
            openCoverEditor: (context, request) async => CoverEditorResult(
              localImagePath: coverFile.path,
              sizeBytes: coverFile.lengthSync(),
              design: const CoverDesign(coverFrameTimeMs: 4500),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _pickVideo(tester);
    await _selectAllPlatforms(tester);
    await _openCoverEditor(tester);

    final preview = find.byKey(const ValueKey('uploader-video-preview-open'));
    await tester.scrollUntilVisible(preview, -200,
        scrollable: uploaderMainScroll);
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();

    final image = tester.widget<Image>(
        find.byKey(const ValueKey('uploader-cover-preview-image')));
    expect(image.fit, BoxFit.cover);
    expect(find.byKey(const ValueKey('uploader-cover-preview-letterboxed')),
        findsNothing);
  });

  for (final platform in const [
    'INSTAGRAM_REELS',
    'FACEBOOK_REELS',
    'TIKTOK',
    'YOUTUBE_SHORTS',
  ]) {
    testWidgets('uploads the selected cover for $platform post history',
        (tester) async {
      final pickedVideo = _pickedVideo();
      final coverFile = File('assets/images/brand/postdee_mark.png').absolute;
      final uploadRequests = <CreateUploadRequest>[];
      final uploadedPaths = <String>[];
      CreatePostRequest? postRequest;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UploaderScreen(
              probePublishMedia: probeValidPublishMedia,
              loadSocialPublishingReadiness:
                  connectedPublishingReadinessForTests,
              draftStore: TestPublishDraftStore(),
              prepareTikTokVideo: testPrepareTikTokVideo,
              loadSocialConnections: () => SynchronousFuture(
                [
                  SocialConnectionResult(
                    platform: platform,
                    connected: true,
                    externalAccountId: 'cover-seller-$platform',
                  ),
                ],
              ),
              checkPublishingReadiness: () async {},
              pickVideo: () async => pickedVideo,
              openCoverEditor: (context, request) async => CoverEditorResult(
                localImagePath: coverFile.path,
                sizeBytes: coverFile.lengthSync(),
                design: const CoverDesign(coverFrameTimeMs: 4500),
              ),
              loadSubscription: () => SynchronousFuture(
                const SubscriptionStatusResult(
                  userId: 'seller-pro',
                  plan: 'PRO',
                  status: 'ACTIVE',
                  phoneVerified: true,
                  requiresPhoneVerification: false,
                  canUseFreePostQuota: false,
                  canSchedule: true,
                  canUseAiCaptions: true,
                  canUseAnalytics: true,
                ),
              ),
              createUpload: (request) {
                uploadRequests.add(request);
                final isCover = request.contentType == 'image/jpeg';
                return SynchronousFuture(
                  UploadResult(
                    id: isCover ? 'cover-upload' : 'video-upload',
                    videoS3Key: isCover
                        ? 'uploads/seller/postdee-cover.jpg'
                        : 'uploads/seller/clip.mp4',
                    storageProvider: 'mock',
                  ),
                );
              },
              uploadVideoFile: (_, file) {
                uploadedPaths.add(file.path);
                return SynchronousFuture<void>(null);
              },
              createPost: (request) {
                postRequest = request;
                return SynchronousFuture(
                  QueuedPostResult(
                    id: 'post-with-cover',
                    videoS3Key: request.videoS3Key,
                    platforms: request.platforms,
                    status: 'QUEUED',
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _pickVideo(tester);
      await _selectAllPlatforms(tester);
      await _openCoverEditor(tester);
      await _enterCaption(tester);
      await _completePlatformSettings(tester, platform);
      await goToUploaderStep(tester, 3);
      expect(
        find.byKey(const ValueKey('publish-review-cover-image')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('publish-review-cover-time')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('publish-review-confirm')));
      for (var attempt = 0; attempt < 10 && postRequest == null; attempt += 1) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(uploadRequests, hasLength(2));
      expect(uploadRequests.last.contentType, 'image/jpeg');
      expect(uploadRequests.last.width, 1080);
      expect(uploadRequests.last.height, 1920);
      expect(uploadedPaths, containsAll([pickedVideo.path, coverFile.path]));
      expect(postRequest?.coverImageS3Key, 'uploads/seller/postdee-cover.jpg');
      expect(postRequest?.coverFrameTimeMs, 4500);
      expect(postRequest?.platforms, [platform]);
    });
  }
}
