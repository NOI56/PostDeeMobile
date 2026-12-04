import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_extractor.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

// Real-phone timing (POCO M6 Pro, 2026-11-27) showed the AI caption limit
// spent on work that could run earlier or side by side: preparing the clip
// only started after the tap, and the frames waited for the clip upload.

const _action = ValueKey('uploader-ai-generate-button');

RealClipCaptionResult _generated() => RealClipCaptionResult.fromJson({
      'caption': 'แคปชั่นจากเสียง',
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': '',
      'source': {
        'videoS3Key': 'uploads/owner-a/audio/clip.m4a',
        'mode': 'AUDIO_WITH_FRAMES',
        'selectedFrameCount': 2
      },
      'quota': {
        'limit': 50,
        'usedThisMonth': 13,
        'remainingThisMonth': 37,
        'addonRemaining': 0,
        'availableGenerations': 37,
        'usageRefreshPending': false,
      },
    });

CaptionAudioArtifact _audioFixture() {
  final directory = Directory.systemTemp.createTempSync('caption-audio-');
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  final file = File('${directory.path}/postdee-ai-edit-audio.m4a')
    ..writeAsBytesSync(List.filled(512, 7));
  return CaptionAudioArtifact(file: file, workingDirectory: directory);
}

List<File> _frameFixtures(int count) {
  final directory = Directory.systemTemp.createTempSync('caption-frames-');
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  return [
    for (var index = 1; index <= count; index++)
      File('${directory.path}/frame_$index.jpg')
        ..writeAsBytesSync(List.filled(64, index)),
  ];
}

class _Harness {
  final uploads = <CreateUploadRequest>[];
  final requests = <GenerateRealClipCaptionRequest>[];
  var audioExtractions = 0;
  var frameExtractions = 0;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  Future<_Harness> pumpComposer(
    WidgetTester tester, {
    String plan = 'STARTER',
    int frameCount = 2,
    Future<void> Function(UploadResult upload)? uploadFile,
    Future<RealClipCaptionResult> Function()? answer,
    Future<void>? quotaReloadGate,
  }) async {
    final harness = _Harness();
    var quotaLoads = 0;
    final frames = _frameFixtures(frameCount);
    final directory = Directory.systemTemp.createTempSync('caption-prep-ui-');
    final video = File('${directory.path}/clip.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
            body: UploaderScreen(
          loadCaptionQuota: () async {
            // Only reloads after the first load wait for the gate.
            if (quotaLoads++ > 0) await quotaReloadGate;
            return CaptionQuotaResult(
              plan: plan,
              quota: const RealClipCaptionQuota(
                  limit: 50,
                  usedThisMonth: 12,
                  remainingThisMonth: 38,
                  addonRemaining: 0,
                  availableGenerations: 38));
          },
          draftStore: TestPublishDraftStore(ownerUserId: 'owner-a'),
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          initialVideoPath: video.path,
          initialVideoName: 'clip.mp4',
          // Above the whole-clip budget, so Standard sends the clip's audio.
          initialVideoSizeBytes: 20000000,
          initialVideoWidth: 1080,
          initialVideoHeight: 1920,
          loadSocialConnections: () async => const [],
          enableRevenueCatBilling: false,
          loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'owner-a',
              plan: 'STARTER',
              status: 'ACTIVE',
              canUseAiCaptions: true,
              canSchedule: true,
              canUseAnalytics: false),
          extractCaptionAudio: (_) async {
            harness.audioExtractions += 1;
            return _audioFixture();
          },
          extractFrames: (_, {int maxFrames = 10}) async {
            harness.frameExtractions += 1;
            return frames;
          },
          createUpload: (request) async {
            harness.uploads.add(request);
            return UploadResult(
                id: 'upload-${harness.uploads.length}',
                videoS3Key: request.contentType == 'audio/mp4'
                    ? 'uploads/owner-a/audio/clip.m4a'
                    : 'uploads/owner-a/frames/${request.fileName}',
                storageProvider: 'mock');
          },
          uploadVideoFile: (upload, _) async => uploadFile?.call(upload),
          generateRealClipCaption: (request) async {
            harness.requests.add(request);
            return answer == null ? _generated() : answer();
          },
        ))));
    await tester.pumpAndSettle();
    return harness;
  }

  Future<void> tapGenerate(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(_action), 160,
        scrollable: uploaderMainScroll);
    await tester.ensureVisible(find.byKey(_action));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_action));
  }

  bool isFrame(CreateUploadRequest request) =>
      request.contentType == 'image/jpeg';

  testWidgets('opening the caption step prepares on the phone and uploads nothing',
      (tester) async {
    final harness = await pumpComposer(tester);
    expect(harness.audioExtractions, 0);

    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    expect(harness.audioExtractions, 1);
    expect(harness.frameExtractions, 1);
    expect(harness.uploads, isEmpty);

    await tapGenerate(tester);
    await tester.pumpAndSettle();

    // The tap reuses the preparation instead of starting it again.
    expect(harness.audioExtractions, 1);
    expect(harness.frameExtractions, 1);
    expect(harness.uploads.where((upload) => !isFrame(upload)).single.contentType,
        'audio/mp4');
    expect(harness.uploads.where(isFrame), hasLength(2));
    expect(harness.requests.single.selectedFrameKeys, hasLength(2));
  });

  testWidgets('a free plan prepares nothing when the caption step opens',
      (tester) async {
    final harness = await pumpComposer(tester, plan: 'BASIC');

    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    expect(harness.audioExtractions, 0);
    expect(harness.frameExtractions, 0);
    expect(harness.uploads, isEmpty);
  });

  testWidgets(
      'a run the busy AI ended prepares again at once for the retry, without '
      'waiting for the balance', (tester) async {
    final harness = await pumpComposer(tester,
        answer: () async => throw const ApiException(
            'AI caption is busy right now. Please try again in a moment.',
            statusCode: 503,
            code: 'AI_MEDIA_BUSY'),
        // The balance read after the run is slow (or fails on a weak
        // network); the retry's preparation does not wait for it.
        quotaReloadGate: Completer<void>().future);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.audioExtractions, 1);

    await tapGenerate(tester);
    await tester.pumpAndSettle();

    expect(find.text(aiCaptionBusyMessage), findsOneWidget);
    expect(harness.requests, hasLength(1));
    // The run used its preparation; the next one starts without a tap.
    expect(harness.audioExtractions, 2);
    expect(harness.frameExtractions, 2);
    expect(harness.uploads.where((upload) => !isFrame(upload)), hasLength(1));
  });

  testWidgets('a caption that arrived prepares nothing more', (tester) async {
    final harness = await pumpComposer(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    await tapGenerate(tester);
    await tester.pumpAndSettle();

    expect(harness.requests, hasLength(1));
    expect(harness.audioExtractions, 1);
    expect(harness.frameExtractions, 1);
  });

  testWidgets('frames upload while the clip is still uploading', (tester) async {
    final clipSent = Completer<void>();
    final harness = await pumpComposer(tester, uploadFile: (upload) async {
      if (upload.videoS3Key.contains('/audio/')) await clipSent.future;
    });
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    await tapGenerate(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(clipSent.isCompleted, isFalse);
    expect(harness.uploads.where(isFrame), hasLength(2));
    expect(harness.requests, isEmpty);

    clipSent.complete();
    await tester.pumpAndSettle();

    expect(harness.requests.single.audioS3Key, 'uploads/owner-a/audio/clip.m4a');
    expect(harness.requests.single.selectedFrameKeys, [
      'uploads/owner-a/frames/frame_1.jpg',
      'uploads/owner-a/frames/frame_2.jpg',
    ]);
  });

  testWidgets('a frame the server refuses is retried once, then only it is skipped',
      (tester) async {
    final refusals = <String, int>{};
    final harness = await pumpComposer(tester, frameCount: 3,
        uploadFile: (upload) async {
      final name = upload.videoS3Key.split('/').last;
      // frame_1 is refused once, frame_2 every time.
      final limit = switch (name) { 'frame_1.jpg' => 1, 'frame_2.jpg' => 99, _ => 0 };
      final count = refusals[name] = (refusals[name] ?? 0) + 1;
      if (count <= limit) {
        throw const ApiException('Upload transaction conflict', statusCode: 500);
      }
    });
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    await tapGenerate(tester);
    await tester.pumpAndSettle();

    expect(refusals['frame_1.jpg'], 2);
    expect(refusals['frame_2.jpg'], 2);
    expect(harness.requests.single.selectedFrameKeys, [
      'uploads/owner-a/frames/frame_1.jpg',
      'uploads/owner-a/frames/frame_3.jpg',
    ]);
  });

  testWidgets('frames stop at the next file when the clip upload fails',
      (tester) async {
    final framesHeld = Completer<void>();
    final harness = await pumpComposer(tester, frameCount: 8,
        uploadFile: (upload) async {
      if (upload.videoS3Key.contains('/audio/')) {
        throw const ApiException('Upload failed');
      }
      await framesHeld.future;
    });
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    await tapGenerate(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // Five lanes started next to the clip before it failed.
    expect(harness.uploads.where(isFrame), hasLength(5));

    framesHeld.complete();
    await tester.pumpAndSettle();

    expect(harness.uploads.where(isFrame), hasLength(5));
    expect(harness.requests, isEmpty);
  });
}
