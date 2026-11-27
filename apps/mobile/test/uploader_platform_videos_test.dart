import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/platform_schedule_plan.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:postdee_mobile/features/uploader/watermark_video_processor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_publish_media_identity.dart';
import 'support/uploader_wizard_test_navigation.dart';

// Wires the per-destination video plan into the uploader: which files are
// made from which source, what is uploaded, and the platform copy map that
// each post request carries. Native rendering is covered by the preparer
// tests; here the preparer and probe are fakes that follow the plan's specs.

const _owner = 'platform-video-seller';
const _draftId = 'platform-video-draft';
const _caption = 'คลิปทดสอบทุกช่องทาง';
const _container = 'mov,mp4,m4a,3gp,3g2,mj2';
const _all = {'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'};
const _settings = PlatformPublishSettings(
  facebookPublishMode: FacebookPublishMode.pageDraft,
  youtubeTitle: 'คลิปทดสอบ',
  youtubeMadeForKids: false,
  youtubeContainsSyntheticMedia: false,
);
final _now = DateTime(2026, 11, 22, 10);

const _pro = SubscriptionStatusResult(
  userId: _owner,
  plan: 'PRO',
  status: 'ACTIVE',
  monthlyPostLimit: 250,
  usedPostsThisMonth: 0,
  remainingPostsThisMonth: 250,
  availablePostUnits: 250,
  canSchedule: true,
  canUseAiCaptions: false,
  canUseAnalytics: false,
  phoneVerified: true,
  requiresPhoneVerification: false,
);

/// What FFprobe reports for an H.264/AAC MP4 of this size and rate.
PublishMediaMetadata _media(int width, int height,
        {double fps = 30,
        double? realFps,
        int sizeBytes = 512,
        double durationSeconds = 10,
        String? colorTransfer}) =>
    PublishMediaMetadata(
      colorTransfer: colorTransfer,
      durationSeconds: durationSeconds,
      width: width,
      height: height,
      sizeBytes: sizeBytes,
      hasAudio: true,
      videoCodec: 'h264',
      audioCodec: 'aac',
      fps: fps,
      realFps: realFps ?? fps,
      sampleRate: 48000,
      channels: 2,
      container: _container,
      // Well under Instagram's limit, whatever the engine's caps are.
      videoBitRate: instagramReelsMaxVideoBitsPerSecond ~/ 3,
    );

class _Harness {
  _Harness(this.root, {required this.source, this.videoName = 'clip.mp4'});

  /// The clip's name in the draft, such as `clip.MOV` for a QuickTime file.
  final String videoName;

  final Directory root;

  /// The probe of the clip the draft holds (and of its watermarked copy).
  final PublishMediaMetadata source;
  late final File video = File('${root.path}/$videoName')
    ..writeAsBytesSync(List<int>.filled(512, 1));
  late final store = TestPublishDraftStore(ownerUserId: _owner);
  final events = <String>[];
  final prepares = <TikTokVideoPreparationRequest>[];
  final preparedDirectories = <Directory>[];
  final probes = <String>[];
  final uploads = <CreateUploadRequest>[];
  final uploadedFiles = <String>[];
  final posts = <CreatePostRequest>[];
  final rendered = <String, PublishMediaMetadata>{};
  UploaderWatermarkVideoProcessor? watermark;

  /// The video rate every rendered copy measures at, like a hardware encoder
  /// that overshoots its target; null measures the requested rate.
  int? renderedVideoBitRate;

  /// The first post request's response is lost.
  bool loseFirstResponse = false;

  /// The server already holds this draft's request with another copy map.
  bool refuseChangedRequest = false;

  /// Originals asked to be remuxed, and the folders of their copies.
  final remuxes = <String>[];
  final remuxRequests = <TikTokVideoPreparationRequest>[];
  final remuxDirectories = <Directory>[];

  /// The remux answers with the original itself, as the engine does when
  /// its stream copy fails.
  bool remuxFails = false;

  /// Lets a test hold one extra copy's preparation open.
  Future<void> Function(TikTokVideoPreparationRequest request)? onExtra;

  /// Lets a test drive one file's upload: its byte count and part retries.
  Future<void> Function(File file, UploadProgressCallback? onProgress,
      UploadRetryCallback? onRetry)? onUpload;

  /// The stream copy fails and the engine encodes the original as an MP4
  /// that measures like this, as it does for a MOV it cannot copy.
  PublishMediaMetadata? remuxEncodes;

  /// The engine reports its own reading of the file it encoded.
  bool remuxReportsMeasured = false;

  /// Files the engine made without the HDR-to-SDR colour conversion:
  /// 'remux' for the remuxed original, else a variant name ('main',
  /// 'portrait', 'compact').
  final toneMapSkips = <String>{};

  /// Lets a test hold the remux or TikTok's main preparation open.
  Future<void> Function(TikTokVideoPreparationRequest request)? onMain;

  Future<void> seed({
    Set<String> platforms = _all,
    bool watermarkEnabled = false,
    PlatformSchedulePlan? plan,
    PublishDraftUploadedMedia Function(String fingerprint)? receipt,
  }) async {
    PublishDraftSaveRequest request(PublishDraftUploadedMedia? uploaded) =>
        PublishDraftSaveRequest(
          id: _draftId,
          createdAt: _now.toUtc(),
          updatedAt: _now.toUtc(),
          videoFile: video,
          videoName: videoName,
          videoSizeBytes: 512,
          videoWidth: source.width,
          videoHeight: source.height,
          caption: _caption,
          aiGuidance: '',
          watermarkEnabled: watermarkEnabled,
          platformApiValues: platforms,
          platformSettings: _settings,
          platformSchedulePlan: plan,
          uploadedMedia: uploaded,
        );
    final first = request(null);
    await store.saveDraft(receipt == null
        ? first
        : request(receipt(testPublishMediaFingerprint(first))));
    store.savedRequests.clear();
  }

  Future<PublishMediaMetadata> probe(File file) async {
    probes.add(file.path);
    events.add('probe');
    return rendered[file.path] ?? source;
  }

  Future<TikTokPreparedVideoResult> prepare(
      TikTokVideoPreparationRequest request) async {
    if (request.remuxOnly) {
      // Like the engine: a stream copy with the index at the front, or the
      // original itself when that copy fails.
      remuxes.add(request.inputFile.path);
      remuxRequests.add(request);
      await onMain?.call(request);
      final remuxSkipped = toneMapSkips.contains('remux');
      final encoded = remuxEncodes;
      if (encoded != null) {
        final folder = Directory('${root.path}/remux-${remuxes.length}')
          ..createSync();
        remuxDirectories.add(folder);
        final file = File('${folder.path}/clip_tiktok.mp4')
          ..writeAsBytesSync(List<int>.filled(400, 4));
        rendered[file.path] = encoded;
        return TikTokPreparedVideoResult(
          file: file,
          fileName: 'clip_tiktok.mp4',
          sizeBytes: file.lengthSync(),
          width: encoded.width!,
          height: encoded.height!,
          durationSeconds: encoded.durationSeconds,
          measuredMedia: remuxReportsMeasured ? encoded : null,
          hdrToneMapSkipped: remuxSkipped,
          cleanup: () async {
            if (folder.existsSync()) folder.deleteSync(recursive: true);
          },
        );
      }
      if (remuxFails) {
        return TikTokPreparedVideoResult(
          file: request.inputFile,
          fileName: request.fileName,
          sizeBytes: request.inputFile.lengthSync(),
          width: 0,
          height: 0,
          isPassthrough: true,
          // The original in its own container, as the engine reports it.
          contentType: publishVideoContentType(
              container: source.container,
              majorBrand: null,
              fileName: request.fileName),
          hdrToneMapSkipped: remuxSkipped,
          cleanup: () async {},
        );
      }
      final folder = Directory('${root.path}/remux-${remuxes.length}')
        ..createSync();
      remuxDirectories.add(folder);
      final copy = File('${folder.path}/remuxed.mp4')
        ..writeAsBytesSync(request.inputFile.readAsBytesSync());
      final original = rendered[request.inputFile.path] ?? source;
      rendered[copy.path] = original;
      return TikTokPreparedVideoResult(
        file: copy,
        fileName: 'remuxed.mp4',
        sizeBytes: copy.lengthSync(),
        width: original.width!,
        height: original.height!,
        durationSeconds: original.durationSeconds,
        isPassthrough: true,
        hdrToneMapSkipped: remuxSkipped,
        cleanup: () async {
          if (folder.existsSync()) folder.deleteSync(recursive: true);
        },
      );
    }
    prepares.add(request);
    final spec = request.spec;
    events.add('prepare:${spec?.variant.name}');
    if (spec != null && spec.variant != PublishVideoVariant.main) {
      await onExtra?.call(request);
    } else {
      await onMain?.call(request);
    }
    if (spec == null ||
        (spec.variant == PublishVideoVariant.main &&
            request.allowPassthrough)) {
      return TikTokPreparedVideoResult(
        file: request.inputFile,
        fileName: request.fileName,
        sizeBytes: request.inputFile.lengthSync(),
        width: source.width!,
        height: source.height!,
        durationSeconds: 10,
        frameRate: 30,
        isPassthrough: true,
        hdrToneMapSkipped: toneMapSkips.contains('main'),
        cleanup: () async => events.add('cleanup:passthrough'),
      );
    }
    final directory = Directory('${root.path}/prepared-${prepares.length}')
      ..createSync();
    preparedDirectories.add(directory);
    final name = 'clip_${spec.variant.name}.mp4';
    final file = File('${directory.path}/$name')
      ..writeAsBytesSync(List<int>.filled(256 + prepares.length, 2));
    rendered[file.path] = PublishMediaMetadata(
      durationSeconds: 10,
      width: spec.outputWidth,
      height: spec.outputHeight,
      sizeBytes: file.lengthSync(),
      hasAudio: true,
      videoCodec: 'h264',
      audioCodec: 'aac',
      fps: spec.frameRate.toDouble(),
      realFps: spec.frameRate.toDouble(),
      sampleRate: 48000,
      channels: 2,
      container: _container,
      videoBitRate: renderedVideoBitRate ?? spec.videoBitsPerSecond,
    );
    return TikTokPreparedVideoResult(
      file: file,
      fileName: name,
      sizeBytes: file.lengthSync(),
      width: spec.outputWidth,
      height: spec.outputHeight,
      durationSeconds: 10,
      frameRate: spec.frameRate.toDouble(),
      variant: spec.variant,
      hdrToneMapSkipped: toneMapSkips.contains(spec.variant.name),
      // Widget tests run on a fake clock that cannot await file streams, so
      // the fake removes its folder synchronously, like the real cleanup.
      cleanup: () async {
        events.add('cleanup:${spec.variant.name}');
        directory.deleteSync(recursive: true);
      },
    );
  }

  Widget app() => MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            draftStore: store,
            initialDraftId: _draftId,
            enableRevenueCatBilling: false,
            now: () => _now,
            probePublishMedia: probe,
            prepareTikTokVideo: prepare,
            watermarkVideo: watermark,
            readVideoMetadata: (_) async => VideoDimensions(
                width: source.width!,
                height: source.height!,
                durationSeconds: 10),
            loadSubscription: () async => _pro,
            loadPostQuota: () async => _pro,
            loadSocialConnections: () async => const [
              SocialConnectionResult(
                  platform: 'TIKTOK',
                  connected: true,
                  displayName: 'TikTok shop',
                  externalAccountId: 'tiktok-seller'),
              SocialConnectionResult(
                  platform: 'YOUTUBE_SHORTS',
                  connected: true,
                  displayName: 'YouTube shop',
                  externalAccountId: 'youtube-seller'),
              SocialConnectionResult(
                  platform: 'INSTAGRAM_REELS',
                  connected: true,
                  displayName: 'IG shop',
                  externalAccountId: 'ig-seller'),
              SocialConnectionResult(
                  platform: 'FACEBOOK_REELS',
                  connected: true,
                  displayName: 'FB page',
                  externalAccountId: 'fb-page'),
            ],
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            checkPublishingReadiness: () async {},
            createUpload: (request) async {
              uploads.add(request);
              events.add('upload:${request.width}x${request.height}');
              return UploadResult(
                  id: 'upload-${uploads.length}',
                  videoS3Key: 'uploads/file-${uploads.length}.mp4',
                  storageProvider: 'mock');
            },
            uploadVideoFile: (_, file,
                {UploadProgressCallback? onProgress,
                UploadRetryCallback? onRetry}) async {
              uploadedFiles.add(file.path);
              await onUpload?.call(file, onProgress, onRetry);
            },
            createPost: (request) async {
              posts.add(request);
              events.add('post:${request.platforms.join(',')}');
              if (loseFirstResponse && posts.length == 1) {
                throw const SocketException('lost response');
              }
              if (refuseChangedRequest) {
                throw const ApiException('The request changed',
                    statusCode: 409, code: idempotencyKeyReusedCode);
              }
              return QueuedPostResult(
                id: 'post-${posts.length}',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: request.scheduledAt == null ? 'PUBLISHING' : 'QUEUED',
              );
            },
          ),
        ),
      );

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }
}

Future<_Harness> _harness(WidgetTester tester, PublishMediaMetadata source,
    {String videoName = 'clip.mp4'}) async {
  SharedPreferences.setMockInitialValues({});
  final previous = PostDeeAuthSessionStore.instance.session;
  PostDeeAuthSessionStore.instance.signIn(const AuthSession(userId: _owner));
  final root = Directory.systemTemp.createTempSync('platform-videos-');
  addTearDown(() {
    PostDeeAuthSessionStore.instance.signIn(previous);
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _Harness(root, source: source, videoName: videoName);
}

String _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((widget) => widget.data)
    .whereType<String>()
    .join(' | ');

Future<void> _confirm(WidgetTester tester) async {
  await goToUploaderStep(tester, 3);
  await tester.pumpAndSettle();
  final confirm = find.byKey(const ValueKey('publish-review-confirm'));
  expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull,
      reason: _texts(tester));
  await tester.ensureVisible(confirm);
  await tester.tap(confirm);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'a landscape clip for Facebook and YouTube uploads one padded copy for both',
      (tester) async {
    final harness = await _harness(tester, _media(1920, 1080));
    await harness.seed(platforms: const {'FACEBOOK_REELS', 'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await _confirm(tester);

    // Main stays the untouched original; only the 9:16 copy is rendered.
    expect(harness.prepares, hasLength(1), reason: _texts(tester));
    final copy = harness.prepares.single;
    expect(copy.spec!.variant, PublishVideoVariant.portrait);
    expect(copy.spec!.outputWidth, 1080);
    expect(copy.spec!.outputHeight, 1920);
    expect(copy.allowPassthrough, isFalse);
    expect(copy.inputFile.path, harness.video.path);
    // Main is the original rewritten as a fast-start MP4, not re-encoded.
    expect(harness.remuxes, [harness.video.path]);
    // No Instagram, so no Instagram limits on a fallback encode.
    expect(harness.remuxRequests.single.spec, isNull);
    expect(harness.uploads.map((upload) => '${upload.width}x${upload.height}'),
        ['1920x1080', '1080x1920']);
    expect(harness.uploads.every((upload) => upload.contentType == 'video/mp4'),
        isTrue);
    expect(harness.uploads.first.fileName, 'remuxed.mp4');
    expect(harness.uploadedFiles.first, endsWith('remuxed.mp4'));
    expect(harness.remuxDirectories.single.existsSync(), isFalse);
    final post = harness.posts.single;
    expect(post.videoS3Key, 'uploads/file-1.mp4');
    expect(post.toJson()['platformVideoS3Keys'], {
      'YOUTUBE_SHORTS': 'uploads/file-2.mp4',
      'FACEBOOK_REELS': 'uploads/file-2.mp4',
    });
    // The rendered copy is removed after its upload; the original stays.
    expect(harness.preparedDirectories.single.existsSync(), isFalse);
    expect(harness.video.existsSync(), isTrue);
    // The receipt saved before the post request keeps the copy and its check.
    final receipt = harness.store.savedRequests.last.uploadedMedia!;
    expect(receipt.platformVideoS3Keys, {
      'YOUTUBE_SHORTS': 'uploads/file-2.mp4',
      'FACEBOOK_REELS': 'uploads/file-2.mp4',
    });
    expect(receipt.platformVideoMetadata['uploads/file-2.mp4']!.height, 1920);
    expect(receipt.videoMetadata!.width, 1920);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a MOV whose remux fails is uploaded as video/quicktime, never as MP4',
      (tester) async {
    final harness =
        await _harness(tester, _media(1080, 1920), videoName: 'clip.MOV')
          ..remuxFails = true;
    await harness.seed(platforms: const {'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await _confirm(tester);

    final upload = harness.uploads.single;
    expect(upload.fileName, 'clip.MOV', reason: _texts(tester));
    expect(upload.contentType, 'video/quicktime');
    expect(harness.uploadedFiles, [harness.video.path]);
  });

  testWidgets('a MOV the remux rewrites is uploaded as its MP4 copy',
      (tester) async {
    final harness =
        await _harness(tester, _media(1080, 1920), videoName: 'clip.MOV');
    await harness.seed(platforms: const {'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await _confirm(tester);

    final upload = harness.uploads.single;
    expect(upload.fileName, 'remuxed.mp4', reason: _texts(tester));
    expect(upload.contentType, 'video/mp4');
  });

  for (final (label, seconds, note) in const [
    ('a short clip', 10.0, false),
    ('a clip over two minutes', 150.0, true),
  ]) {
    testWidgets('$label shows the copy render percent on the publishing screen',
        (tester) async {
      final harness =
          await _harness(tester, _media(1920, 1080, durationSeconds: seconds));
      final release = Completer<void>();
      var held = false;
      harness.onExtra = (request) {
        held = true;
        request.onProgress?.call(0.2);
        request.onProgress?.call(0.456);
        return release.future;
      };
      await harness.seed(platforms: const {'YOUTUBE_SHORTS'});
      await harness.mount(tester);
      await goToUploaderStep(tester, 3);
      await tester.pumpAndSettle();
      final confirm = find.byKey(const ValueKey('publish-review-confirm'));
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pump();
      for (var attempt = 0; attempt < 40 && !held; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 600));

      final detail = tester
          .widget<Text>(find.byKey(const ValueKey('publish-flow-stage-detail')))
          .data;
      expect(
          detail,
          // The remuxed main was the first file of the send.
          'กำลังเตรียมวิดีโอสำหรับ YouTube... 45% · ขั้นที่ 2/2'
          '${note ? ' · คลิปยาวอาจใช้เวลาหลายนาที' : ''}',
          reason: _texts(tester));

      release.complete();
      await tester.pumpAndSettle();
      expect(harness.posts, hasLength(1));
    });
  }

  testWidgets('a failed remux sends the original itself and never deletes it',
      (tester) async {
    final harness = await _harness(tester, _media(1080, 1920))
      ..remuxFails = true;
    await harness.seed(platforms: const {'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.remuxes, [harness.video.path], reason: _texts(tester));
    expect(harness.prepares, isEmpty);
    expect(harness.uploadedFiles, [harness.video.path]);
    // An unmeasured fallback keeps the clip's own size on the upload.
    expect('${harness.uploads.single.width}x${harness.uploads.single.height}',
        '1080x1920');
    expect(harness.uploads.single.sizeBytes, 512);
    expect(harness.posts.single.toJson().containsKey('platformVideoS3Keys'),
        isFalse);
    expect(harness.video.existsSync(), isTrue);
  });

  testWidgets(
      'a landscape clip for TikTok and Instagram needs no extra file or map',
      (tester) async {
    // 29.97 FPS is not exactly constant at a target rate, so main is rendered.
    final harness =
        await _harness(tester, _media(1920, 1080, fps: 29.97, realFps: 29.97));
    await harness.seed(platforms: const {'TIKTOK', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.prepares, hasLength(1), reason: _texts(tester));
    final main = harness.prepares.single;
    expect(main.spec!.variant, PublishVideoVariant.main);
    expect(main.spec!.frameRate, 30);
    expect(main.allowPassthrough, isFalse);
    expect(harness.uploads.map((upload) => '${upload.width}x${upload.height}'),
        ['1920x1080']);
    // Instagram receives main, so main itself was checked.
    expect(harness.probes, hasLength(2));
    final post = harness.posts.single;
    expect(post.platformVideoS3Keys, isEmpty);
    expect(post.toJson().containsKey('platformVideoS3Keys'), isFalse);
    expect(find.textContaining('30 FPS'), findsNothing);
  });

  testWidgets(
      'a compliant vertical 1080p clip for all four channels uploads exactly once',
      (tester) async {
    final harness = await _harness(tester, _media(1080, 1920));
    await harness.seed();
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.prepares, hasLength(1), reason: _texts(tester));
    expect(harness.prepares.single.spec!.variant, PublishVideoVariant.main);
    expect(harness.prepares.single.allowPassthrough, isTrue);
    expect(harness.uploads, hasLength(1));
    expect(harness.uploadedFiles, [harness.video.path]);
    expect(harness.probes, [harness.video.path]);
    final post = harness.posts.single;
    expect(post.platforms.toSet(), _all);
    expect(post.toJson().containsKey('platformVideoS3Keys'), isFalse);
    // The original went through untouched and is never deleted; TikTok's
    // file needs no remux.
    expect(harness.remuxes, isEmpty);
    expect(harness.video.existsSync(), isTrue);
  });

  testWidgets(
      'a 4K vertical clip sends a 1080p copy to Instagram and Facebook only',
      (tester) async {
    final harness = await _harness(tester, _media(2160, 3840));
    await harness
        .seed(platforms: const {'TIKTOK', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'});
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.prepares.map((request) => request.spec!.variant),
        [PublishVideoVariant.main, PublishVideoVariant.compact],
        reason: _texts(tester));
    final compact = harness.prepares.last.spec!;
    expect('${compact.outputWidth}x${compact.outputHeight}', '1080x1920');
    expect(harness.uploads.map((upload) => '${upload.width}x${upload.height}'),
        ['2160x3840', '1080x1920']);
    final post = harness.posts.single;
    expect(post.toJson()['platformVideoS3Keys'], {
      'INSTAGRAM_REELS': 'uploads/file-2.mp4',
      'FACEBOOK_REELS': 'uploads/file-2.mp4',
    });
  });

  testWidgets(
      'with a watermark, main and the padded copy both come from the watermarked file',
      (tester) async {
    final harness = await _harness(tester, _media(1920, 1080));
    final watermarked = File('${harness.root.path}/watermarked/clip_wm.mp4')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List<int>.filled(300, 3));
    File? watermarkInput;
    harness.watermark = (request) async {
      watermarkInput = request.inputFile;
      return WatermarkedVideoResult(
        file: watermarked,
        fileName: 'clip_wm.mp4',
        sizeBytes: watermarked.lengthSync(),
        cleanup: () async => watermarked.parent.deleteSync(recursive: true),
      );
    };
    await harness
        .seed(platforms: const {'FACEBOOK_REELS'}, watermarkEnabled: true);
    await harness.mount(tester);
    await _confirm(tester);

    expect(watermarkInput?.path, harness.video.path, reason: _texts(tester));
    expect(harness.prepares.single.inputFile.path, watermarked.path);
    expect(harness.remuxes, isEmpty);
    expect(harness.prepares.single.spec!.variant, PublishVideoVariant.portrait);
    expect(harness.probes.first, watermarked.path);
    expect(harness.uploadedFiles.first, watermarked.path);
    expect(harness.posts.single.toJson()['platformVideoS3Keys'],
        {'FACEBOOK_REELS': 'uploads/file-2.mp4'});
    expect(watermarked.parent.existsSync(), isFalse);
  });

  testWidgets('a TikTok clip no uniform size fits stops before any upload',
      (tester) async {
    final harness = await _harness(tester, _media(4000, 300));
    await harness.seed(platforms: const {'TIKTOK'});
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.prepares, isEmpty);
    expect(harness.uploads, isEmpty);
    expect(harness.posts, isEmpty);
    final back = find.byKey(const ValueKey('publish-flow-back-after-error'));
    if (back.evaluate().isNotEmpty) {
      await tester.tap(back);
      await tester.pumpAndSettle();
    }
    expect(find.text('TikTok รับสัดส่วนวิดีโอนี้ไม่ได้'), findsOneWidget,
        reason: _texts(tester));
  });

  testWidgets(
      'an Instagram copy measuring over 25 Mbps is refused when made and '
      'nothing is uploaded', (tester) async {
    // 1% over the hard limit, as an encoder that overshoots its target.
    final harness = await _harness(tester, _media(2160, 3840))
      ..renderedVideoBitRate = instagramReelsMaxVideoBitsPerSecond * 101 ~/ 100;
    await harness.seed(platforms: const {'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.prepares.single.spec!.variant, PublishVideoVariant.compact,
        reason: _texts(tester));
    expect(harness.uploads, isEmpty);
    expect(harness.posts, isEmpty);
    expect(harness.preparedDirectories.single.existsSync(), isFalse);
    expect(harness.store.drafts[_draftId]!.uploadedMedia, isNull);
  });

  testWidgets(
      'an Instagram copy measuring exactly 25 Mbps is accepted when made and '
      'reused on retry without uploading again', (tester) async {
    final harness = await _harness(tester, _media(2160, 3840))
      ..renderedVideoBitRate = instagramReelsMaxVideoBitsPerSecond
      ..loseFirstResponse = true;
    await harness.seed(platforms: const {'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.prepares.single.spec!.variant, PublishVideoVariant.compact,
        reason: _texts(tester));
    expect(harness.prepares.single.spec!.videoBitsPerSecond,
        lessThanOrEqualTo(instagramReelsMaxVideoBitsPerSecond));
    expect(harness.uploads, hasLength(2));
    final first = harness.posts.single;
    expect(first.toJson()['platformVideoS3Keys'],
        {'INSTAGRAM_REELS': 'uploads/file-2.mp4'});
    final receipt = harness.store.drafts[_draftId]!.uploadedMedia!;
    expect(receipt.platformVideoMetadata['uploads/file-2.mp4']!.videoBitRate,
        instagramReelsMaxVideoBitsPerSecond);

    await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
    await tester.pumpAndSettle();
    expect(harness.posts, hasLength(2), reason: _texts(tester));
    expect(harness.prepares, hasLength(1));
    expect(harness.uploads, hasLength(2));
    final retry = harness.posts.last;
    expect(retry.clientRequestId, first.clientRequestId);
    expect(retry.videoS3Key, first.videoS3Key);
    expect(retry.toJson()['platformVideoS3Keys'],
        first.toJson()['platformVideoS3Keys']);
  });

  group('saved upload', () {
    for (final policy in ['tiktok-cfr30-h264-aac-v2', 'publish-video-v3']) {
      testWidgets('a $policy receipt is reused without preparing or uploading',
          (tester) async {
        final harness = await _harness(tester, _media(1080, 1920));
        await harness.seed(
          platforms: const {'TIKTOK', 'FACEBOOK_REELS'},
          receipt: (fingerprint) => PublishDraftUploadedMedia(
            mediaContentFingerprint: fingerprint,
            videoS3Key: 'uploads/earlier.mp4',
            videoPreparationPolicy: policy,
            videoDurationSeconds: 10,
            videoMetadata: _media(720, 1280),
          ),
        );
        await harness.mount(tester);
        await _confirm(tester);

        expect(harness.prepares, isEmpty, reason: _texts(tester));
        expect(harness.probes, isEmpty);
        expect(harness.uploads, isEmpty);
        expect(harness.posts.single.videoS3Key, 'uploads/earlier.mp4');
        expect(harness.posts.single.platformVideoS3Keys, isEmpty);
      });
    }

    testWidgets('a receipt with a padded copy sends its saved map again',
        (tester) async {
      final harness = await _harness(tester, _media(1920, 1080));
      await harness.seed(
        platforms: const {'FACEBOOK_REELS', 'YOUTUBE_SHORTS'},
        receipt: (fingerprint) => PublishDraftUploadedMedia(
          mediaContentFingerprint: fingerprint,
          videoS3Key: 'uploads/earlier.mp4',
          videoMetadata: _media(1920, 1080),
          platformVideoS3Keys: const {
            'FACEBOOK_REELS': 'uploads/earlier-portrait.mp4',
            'YOUTUBE_SHORTS': 'uploads/earlier-portrait.mp4',
          },
          platformVideoMetadata: {
            'uploads/earlier-portrait.mp4': _media(1080, 1920),
          },
        ),
      );
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.prepares, isEmpty, reason: _texts(tester));
      expect(harness.uploads, isEmpty);
      final post = harness.posts.single;
      expect(post.videoS3Key, 'uploads/earlier.mp4');
      expect(post.toJson()['platformVideoS3Keys'], {
        'FACEBOOK_REELS': 'uploads/earlier-portrait.mp4',
        'YOUTUBE_SHORTS': 'uploads/earlier-portrait.mp4',
      });
    });

    testWidgets(
        'a receipt whose file was never measured is kept and sends nothing',
        (tester) async {
      final harness = await _harness(tester, _media(1080, 1920));
      await harness.seed(
        platforms: const {'FACEBOOK_REELS'},
        receipt: (fingerprint) => PublishDraftUploadedMedia(
          mediaContentFingerprint: fingerprint,
          videoS3Key: 'uploads/earlier.mp4',
        ),
      );
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.prepares, isEmpty, reason: _texts(tester));
      expect(harness.uploads, isEmpty);
      expect(harness.posts, isEmpty);
      expect(harness.store.drafts[_draftId]!.uploadedMedia!.videoS3Key,
          'uploads/earlier.mp4');
    });

    testWidgets(
        'a receipt from a build before copies is reused when each saved file '
        'passes the hard preflight, keeping its empty copy map',
        (tester) async {
      // Measured by an older build: no stream rates. 1440p is above
      // Facebook's 1080p class, which only decides copies, not the preflight.
      const legacy = PublishMediaMetadata(
        durationSeconds: 10,
        width: 1440,
        height: 2560,
        sizeBytes: 512,
        hasAudio: true,
        videoCodec: 'h264',
        audioCodec: 'aac',
        fps: 30,
        sampleRate: 48000,
        channels: 2,
        container: _container,
      );
      final harness = await _harness(tester, _media(1440, 2560));
      await harness.seed(
        platforms: const {'INSTAGRAM_REELS', 'FACEBOOK_REELS'},
        receipt: (fingerprint) => PublishDraftUploadedMedia(
          mediaContentFingerprint: fingerprint,
          videoS3Key: 'uploads/earlier.mp4',
          videoMetadata: legacy,
        ),
      );
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.prepares, isEmpty, reason: _texts(tester));
      expect(harness.remuxes, isEmpty);
      expect(harness.uploads, isEmpty);
      final post = harness.posts.single;
      expect(post.videoS3Key, 'uploads/earlier.mp4');
      expect(post.toJson().containsKey('platformVideoS3Keys'), isFalse);
    });

    testWidgets(
        'a remade file set the server refuses as a changed request keeps the '
        'draft blocked with a clear message', (tester) async {
      final harness = await _harness(tester, _media(1920, 1080))
        ..refuseChangedRequest = true;
      await harness.seed(
        platforms: const {'FACEBOOK_REELS'},
        receipt: (fingerprint) => PublishDraftUploadedMedia(
          mediaContentFingerprint: fingerprint,
          videoS3Key: 'uploads/earlier.mp4',
          videoMetadata: _media(1920, 1080),
        ),
      );
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.posts, hasLength(1), reason: _texts(tester));
      expect(
          find.text('ข้อมูลในร่างเปลี่ยนจากคำขอเดิม ร่างยังอยู่ในเครื่อง '
              'กรุณาตรวจปลายทางก่อนเริ่มรายการโพสต์ใหม่'),
          findsWidgets,
          reason: _texts(tester));
      expect(find.byKey(const ValueKey('uploader-start-new-publish-attempt')),
          findsOneWidget);
      expect(harness.store.drafts[_draftId], isNotNull);
    });

    testWidgets(
        'a receipt whose main does not suit Facebook is prepared and uploaded again',
        (tester) async {
      final harness = await _harness(tester, _media(1920, 1080));
      await harness.seed(
        platforms: const {'FACEBOOK_REELS'},
        receipt: (fingerprint) => PublishDraftUploadedMedia(
          mediaContentFingerprint: fingerprint,
          videoS3Key: 'uploads/earlier.mp4',
          videoMetadata: _media(1920, 1080),
        ),
      );
      final fingerprint =
          harness.store.drafts[_draftId]!.mediaContentFingerprint;
      await harness.mount(tester);
      await _confirm(tester);

      expect(
          harness.prepares.single.spec!.variant, PublishVideoVariant.portrait,
          reason: _texts(tester));
      expect(harness.uploads, hasLength(2));
      final post = harness.posts.single;
      expect(post.videoS3Key, 'uploads/file-1.mp4');
      expect(post.mediaContentFingerprint, fingerprint);
      expect(post.toJson()['platformVideoS3Keys'],
          {'FACEBOOK_REELS': 'uploads/file-2.mp4'});
    });
  });

  testWidgets('separate schedules send each channel only its own copy',
      (tester) async {
    final harness = await _harness(tester, _media(1920, 1080));
    await harness.seed(
      platforms: const {'TIKTOK', 'FACEBOOK_REELS', 'YOUTUBE_SHORTS'},
      plan: PlatformSchedulePlan(times: {
        SocialPlatform.tiktok: null,
        SocialPlatform.youtubeShorts: DateTime(2026, 11, 23, 12).toUtc(),
        SocialPlatform.facebookReels: DateTime(2026, 11, 23, 18).toUtc(),
      }),
    );
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.uploads, hasLength(2), reason: _texts(tester));
    final byPlatform = {
      for (final post in harness.posts) post.platforms.single: post
    };
    expect(byPlatform.keys.toSet(),
        {'TIKTOK', 'FACEBOOK_REELS', 'YOUTUBE_SHORTS'});
    for (final post in harness.posts) {
      expect(post.videoS3Key, 'uploads/file-1.mp4');
    }
    expect(byPlatform['TIKTOK']!.toJson().containsKey('platformVideoS3Keys'),
        isFalse);
    expect(byPlatform['FACEBOOK_REELS']!.toJson()['platformVideoS3Keys'],
        {'FACEBOOK_REELS': 'uploads/file-2.mp4'});
    expect(byPlatform['YOUTUBE_SHORTS']!.toJson()['platformVideoS3Keys'],
        {'YOUTUBE_SHORTS': 'uploads/file-2.mp4'});
  });

  testWidgets('Cancel while a channel copy is prepared sends nothing',
      (tester) async {
    final harness = await _harness(tester, _media(1920, 1080));
    final release = Completer<void>();
    TikTokVideoPreparationRequest? held;
    harness.onExtra = (request) {
      held = request;
      return release.future;
    };
    await harness.seed(platforms: const {'FACEBOOK_REELS', 'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();
    for (var attempt = 0; attempt < 40 && held == null; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(held, isNotNull, reason: _texts(tester));
    expect(held!.spec!.variant, PublishVideoVariant.portrait);
    expect(held!.isCancelled!(), isFalse);

    // Let the publishing screen finish opening.
    await tester.pump(const Duration(milliseconds: 600));
    final sheet = find.byKey(const ValueKey('postdee-system-status-sheet'));
    final cancel = find.byKey(const ValueKey('publish-flow-cancel'));
    await tester.ensureVisible(cancel);
    await tester.pump();
    await tester.tap(cancel);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester
        .tap(find.descendant(of: sheet, matching: find.text('ยกเลิกการส่ง')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(held!.isCancelled!(), isTrue);

    release.complete();
    await tester.pumpAndSettle();

    expect(harness.uploads, isEmpty);
    expect(harness.posts, isEmpty);
    expect(
        harness.preparedDirectories.every((dir) => !dir.existsSync()), isTrue);
    expect(harness.remuxDirectories.single.existsSync(), isFalse);
    expect(find.text('ยกเลิกการส่งแล้ว ร่างยังอยู่ในเครื่อง'), findsOneWidget);
    expect(harness.store.drafts[_draftId]!.uploadedMedia, isNull);
  });

  group('a MOV the stream copy cannot rewrite', () {
    for (final reportsMeasured in [false, true]) {
      testWidgets(
          'is encoded, then checked as that file: over the Instagram limit it '
          'gets a compact copy (engine reading: $reportsMeasured)',
          (tester) async {
        const over = PublishMediaMetadata(
          durationSeconds: 10,
          width: 1080,
          height: 1920,
          sizeBytes: 400,
          hasAudio: true,
          videoCodec: 'h264',
          audioCodec: 'aac',
          fps: 30,
          realFps: 30,
          sampleRate: 48000,
          channels: 2,
          container: _container,
          videoBitRate: instagramReelsMaxVideoBitsPerSecond + 4000000,
        );
        final harness =
            await _harness(tester, _media(1080, 1920), videoName: 'clip.MOV')
              ..remuxEncodes = over
              ..remuxReportsMeasured = reportsMeasured;
        await harness.seed(platforms: const {'INSTAGRAM_REELS'});
        await harness.mount(tester);
        await _confirm(tester);

        // Instagram is not sent the unchecked encode: its own copy is made
        // from the original.
        expect(harness.prepares, hasLength(1), reason: _texts(tester));
        final copy = harness.prepares.single;
        expect(copy.spec!.variant, PublishVideoVariant.compact);
        expect(copy.inputFile.path, harness.video.path);
        expect(copy.spec!.videoBitsPerSecond,
            lessThanOrEqualTo(instagramReelsMaxVideoBitsPerSecond));
        final encodedPath = harness.remuxDirectories.single.path;
        expect(harness.probes.any((path) => path.startsWith(encodedPath)),
            !reportsMeasured);
        expect(harness.uploads, hasLength(2));
        expect(harness.uploadedFiles.first, endsWith('clip_tiktok.mp4'));
        expect(harness.uploads.first.contentType, 'video/mp4');
        final post = harness.posts.single;
        expect(post.toJson()['platformVideoS3Keys'],
            {'INSTAGRAM_REELS': 'uploads/file-2.mp4'});
        final receipt = harness.store.savedRequests.last.uploadedMedia!;
        expect(receipt.videoMetadata!.videoBitRate, over.videoBitRate);
        expect(harness.remuxDirectories.single.existsSync(), isFalse);
      });
    }

    testWidgets('is sent as one checked file when every channel takes it',
        (tester) async {
      final harness =
          await _harness(tester, _media(1080, 1920), videoName: 'clip.MOV')
            ..remuxEncodes = _media(1080, 1920, sizeBytes: 400);
      await harness
          .seed(platforms: const {'INSTAGRAM_REELS', 'FACEBOOK_REELS'});
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.prepares, isEmpty, reason: _texts(tester));
      // Instagram takes main, so a fallback encode keeps its limits.
      final limits = harness.remuxRequests.single.spec!;
      expect(limits.maxVideoBitsPerSecond, instagramReelsMaxVideoBitsPerSecond);
      expect(limits.maxFileBytes, instagramReelsMaxFileBytes);
      expect(limits.audioSampleRate, 48000);
      expect(limits.audioChannels, 2);
      expect(harness.probes.last, endsWith('clip_tiktok.mp4'));
      expect(harness.uploads, hasLength(1));
      expect(harness.uploads.single.contentType, 'video/mp4');
      expect(harness.posts.single.toJson().containsKey('platformVideoS3Keys'),
          isFalse);
    });
  });

  testWidgets(
      'a WebM the phone cannot rewrite stops before upload with a friendly '
      'MP4 or MOV message', (tester) async {
    const webm = PublishMediaMetadata(
      durationSeconds: 10,
      width: 1080,
      height: 1920,
      sizeBytes: 512,
      hasAudio: true,
      videoCodec: 'vp9',
      audioCodec: 'opus',
      fps: 30,
      realFps: 30,
      sampleRate: 48000,
      channels: 2,
      container: 'matroska,webm',
      videoBitRate: 4000000,
    );
    final harness = await _harness(tester, webm, videoName: 'clip.webm')
      ..remuxFails = true;
    await harness.seed(platforms: const {'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.remuxes, [harness.video.path], reason: _texts(tester));
    expect(harness.uploads, isEmpty);
    expect(harness.posts, isEmpty);
    expect(find.textContaining('ไฟล์วิดีโอนี้เป็นรูปแบบที่ยังโพสต์ไม่ได้'),
        findsWidgets,
        reason: _texts(tester));
    expect(find.textContaining('contentType'), findsNothing);
  });

  for (final (label, platforms, message) in const [
    (
      'with Instagram names Instagram',
      {'INSTAGRAM_REELS'},
      'วิดีโอนี้มีขนาดหรือคุณภาพสูงกว่าที่ Instagram รับได้'
    ),
    (
      'without Instagram names no channel',
      {'FACEBOOK_REELS'},
      'วิดีโอนี้มีขนาดหรือคุณภาพสูงกว่าที่ช่องทางที่เลือกรับได้'
    ),
  ]) {
    testWidgets('a render left over a hard limit $label, not TikTok',
        (tester) async {
      final harness = await _harness(tester, _media(2160, 3840));
      harness.onExtra = (request) async {
        throw const TikTokVideoPreparationException(
            'วิดีโอที่แปลงยังไม่ผ่านการตรวจภาพ เสียง หรือเฟรมเรต จึงหยุดก่อนอัปโหลด กรุณาเลือกวิดีโอใหม่หรือลองบนอุปกรณ์ที่รองรับ',
            isOverPlatformLimit: true);
      };
      await harness.seed(platforms: platforms);
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.prepares.single.spec!.variant, PublishVideoVariant.compact,
          reason: _texts(tester));
      expect(harness.uploads, isEmpty);
      expect(harness.posts, isEmpty);
      expect(find.textContaining(message), findsWidgets,
          reason: _texts(tester));
      expect(find.textContaining('TikTok'), findsNothing);
    });
  }

  testWidgets(
      'a render that starts again keeps the furthest percent on the publishing '
      'screen', (tester) async {
    final harness = await _harness(tester, _media(1920, 1080));
    final release = Completer<void>();
    var held = false;
    harness.onExtra = (request) {
      held = true;
      request.onProgress?.call(0.6);
      // A retry at a lower setting starts its own render again.
      request.onProgress?.call(0.1);
      return release.future;
    };
    await harness.seed(platforms: const {'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();
    for (var attempt = 0; attempt < 40 && !held; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 600));

    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('publish-flow-stage-detail')))
            .data,
        'กำลังเตรียมวิดีโอสำหรับ YouTube... 60% · ขั้นที่ 2/2',
        reason: _texts(tester));
    release.complete();
    await tester.pumpAndSettle();
    expect(harness.posts, hasLength(1));
  });

  testWidgets(
      'a render tried again another way restarts its percent and says so',
      (tester) async {
    final harness = await _harness(tester, _media(1920, 1080));
    final release = Completer<void>();
    var held = false;
    harness.onExtra = (request) {
      held = true;
      request.onProgress?.call(0.6);
      // The ladder renders the copy again at a lower setting.
      request.onAttempt?.call(2, 3);
      request.onProgress?.call(0.15);
      return release.future;
    };
    await harness.seed(platforms: const {'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();
    for (var attempt = 0; attempt < 40 && !held; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 600));

    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('publish-flow-stage-detail')))
            .data,
        'กำลังเตรียมวิดีโอสำหรับ YouTube... 15% · ขั้นที่ 2/2 · ลองอีกแบบ 2/3',
        reason: _texts(tester));
    // Two renders share 10-45%: the copy's 60% stood at 38%, and the new
    // try goes on from there instead of back.
    expect(find.text('39% · ความคืบหน้าตามขั้นตอน'), findsOneWidget,
        reason: _texts(tester));
    release.complete();
    await tester.pumpAndSettle();
    expect(harness.posts, hasLength(1));
  });

  testWidgets(
      'the upload moves the bar by bytes across main and copy and shows a '
      'part sent again', (tester) async {
    final harness = await _harness(tester, _media(1920, 1080));
    final release = Completer<void>();
    UploadProgressCallback? progress;
    UploadRetryCallback? retry;
    harness.onUpload = (file, onProgress, onRetry) async {
      if (progress != null) return;
      progress = onProgress;
      retry = onRetry;
      onProgress?.call(0, file.lengthSync());
      await release.future;
      onProgress?.call(file.lengthSync(), file.lengthSync());
    };
    await harness.seed(platforms: const {'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();
    for (var attempt = 0; attempt < 40 && progress == null; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(progress, isNotNull, reason: _texts(tester));
    await tester.pump(const Duration(milliseconds: 100));
    String? detail() => tester
        .widget<Text>(find.byKey(const ValueKey('publish-flow-stage-detail')))
        .data;

    // The remuxed main (512 bytes) and the 9:16 copy (257 bytes) together.
    expect(find.text('กำลังอัปโหลดวิดีโอ'), findsOneWidget);
    expect(detail(), 'อัปโหลดแล้ว 0.0 KB จาก 0.7 KB');
    expect(find.text('45% · ความคืบหน้าตามข้อมูลที่ส่ง'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 300));
    progress!(256, 512);
    await tester.pump();
    expect(detail(), 'อัปโหลดแล้ว 0.2 KB จาก 0.7 KB');
    // 45% plus 43% of 256 of 769 bytes.
    expect(find.text('59% · ความคืบหน้าตามข้อมูลที่ส่ง'), findsOneWidget,
        reason: _texts(tester));

    // The part failed: its bytes are taken back and the retry is shown,
    // while the bar holds.
    progress!(100, 512);
    retry!(1, 2, 3);
    await tester.pump();
    expect(find.text('กำลังเชื่อมต่ออัปโหลดใหม่'), findsOneWidget);
    expect(detail(),
        'อัปโหลดแล้ว 0.0 KB จาก 0.7 KB · สัญญาณไม่เสถียร กำลังส่งใหม่ (ครั้งที่ 2 จาก 3)');
    expect(find.text('59% · ความคืบหน้าตามข้อมูลที่ส่ง'), findsOneWidget);

    release.complete();
    await tester.pumpAndSettle();
    expect(harness.uploadedFiles, hasLength(2));
    expect(harness.posts, hasLength(1));
  });

  testWidgets(
      'the watermark shows its percent and Cancel stops it before any upload',
      (tester) async {
    final harness = await _harness(tester, _media(1080, 1920));
    final release = Completer<void>();
    WatermarkVideoRequest? held;
    harness.watermark = (request) async {
      held = request;
      request.onProgress?.call(0.456);
      await release.future;
      if (request.isCancelled?.call() ?? false) {
        throw const WatermarkVideoException('หยุดใส่ลายน้ำแล้ว');
      }
      throw StateError('the watermark was not cancelled');
    };
    await harness
        .seed(platforms: const {'INSTAGRAM_REELS'}, watermarkEnabled: true);
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();
    for (var attempt = 0; attempt < 40 && held == null; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(held, isNotNull, reason: _texts(tester));
    expect(held!.isCancelled!(), isFalse);
    await tester.pump(const Duration(milliseconds: 600));
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('publish-flow-stage-detail')))
            .data,
        'กำลังใส่ลายน้ำวิดีโอ... 45%',
        reason: _texts(tester));

    final sheet = find.byKey(const ValueKey('postdee-system-status-sheet'));
    final cancel = find.byKey(const ValueKey('publish-flow-cancel'));
    await tester.ensureVisible(cancel);
    await tester.pump();
    await tester.tap(cancel);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester
        .tap(find.descendant(of: sheet, matching: find.text('ยกเลิกการส่ง')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // The render reads the seller's Cancel while it runs.
    expect(held!.isCancelled!(), isTrue);

    release.complete();
    await tester.pumpAndSettle();
    expect(harness.prepares, isEmpty);
    expect(harness.uploads, isEmpty);
    expect(harness.posts, isEmpty);
    expect(find.text('ยกเลิกการส่งแล้ว ร่างยังอยู่ในเครื่อง'), findsOneWidget,
        reason: _texts(tester));
    expect(find.textContaining('ลายน้ำ'), findsNothing);
  });

  group('HDR colour conversion', () {
    PublishMediaMetadata hdr(int width, int height) =>
        _media(width, height, colorTransfer: 'arib-std-b67');
    const doneNote = ValueKey('publish-flow-done-note');
    const noteText = 'ปรับสีวิดีโอ HDR นี้ไม่สำเร็จ โพสต์อาจดูซีดกว่าคลิปต้นฉบับ';

    // Holds the first file of the send and returns its progress line.
    Future<String?> heldMainLine(WidgetTester tester, _Harness harness) async {
      final release = Completer<void>();
      var held = false;
      harness.onMain = (request) {
        held = true;
        request.onProgress?.call(0.456);
        return release.future;
      };
      await harness.mount(tester);
      await goToUploaderStep(tester, 3);
      await tester.pumpAndSettle();
      final confirm = find.byKey(const ValueKey('publish-review-confirm'));
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pump();
      for (var attempt = 0; attempt < 40 && !held; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 600));
      final line = tester
          .widget<Text>(find.byKey(const ValueKey('publish-flow-stage-detail')))
          .data;
      release.complete();
      await tester.pumpAndSettle();
      expect(harness.posts, hasLength(1), reason: _texts(tester));
      return line;
    }

    for (final (label, platforms) in const [
      ('without TikTok', {'INSTAGRAM_REELS'}),
      ('for TikTok', {'TIKTOK'}),
    ]) {
      testWidgets('an HDR clip $label says its colours are being adjusted',
          (tester) async {
        final harness = await _harness(tester, hdr(1080, 1920));
        await harness.seed(platforms: platforms);
        expect(await heldMainLine(tester, harness),
            'กำลังเตรียมวิดีโอและปรับสี... 45%');
        // Nothing was skipped, so the done view adds no note.
        expect(find.byKey(doneNote), findsNothing);
      });

      testWidgets('an SDR clip $label keeps the plain preparation line',
          (tester) async {
        final harness = await _harness(tester, _media(1080, 1920));
        await harness.seed(platforms: platforms);
        expect(await heldMainLine(tester, harness), 'กำลังเตรียมวิดีโอ... 45%');
        expect(find.byKey(doneNote), findsNothing);
      });
    }

    for (final (label, skip, source, platforms) in [
      ('the remuxed main', 'remux', hdr(1080, 1920), const {'INSTAGRAM_REELS'}),
      ("TikTok's main", 'main', hdr(1080, 1920), const {'TIKTOK'}),
      ('a padded copy', 'portrait', hdr(1920, 1080), const {'YOUTUBE_SHORTS'}),
    ]) {
      testWidgets('$label made without the colour conversion shows the note',
          (tester) async {
        final harness = await _harness(tester, source);
        harness.toneMapSkips.add(skip);
        await harness.seed(platforms: platforms);
        await harness.mount(tester);
        await _confirm(tester);

        expect(harness.posts, hasLength(1), reason: _texts(tester));
        expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
        expect(
            find.descendant(
                of: find.byKey(doneNote), matching: findDisplayText(noteText)),
            findsOneWidget,
            reason: _texts(tester));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a watermarked copy made without the conversion shows the note',
        (tester) async {
      final harness = await _harness(tester, hdr(1080, 1920));
      final watermarked = File('${harness.root.path}/watermarked/clip_wm.mp4')
        ..createSync(recursive: true)
        ..writeAsBytesSync(List<int>.filled(300, 3));
      harness.watermark = (request) async => WatermarkedVideoResult(
            file: watermarked,
            fileName: 'clip_wm.mp4',
            sizeBytes: watermarked.lengthSync(),
            hdrToneMapSkipped: true,
            cleanup: () async => watermarked.parent.deleteSync(recursive: true),
          );
      await harness
          .seed(platforms: const {'INSTAGRAM_REELS'}, watermarkEnabled: true);
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.posts, hasLength(1), reason: _texts(tester));
      expect(find.byKey(doneNote), findsOneWidget, reason: _texts(tester));
    });

    testWidgets('a converted HDR send shows no note', (tester) async {
      final harness = await _harness(tester, hdr(1920, 1080));
      await harness.seed(platforms: const {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.posts, hasLength(1), reason: _texts(tester));
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      expect(find.byKey(doneNote), findsNothing);
    });
  });
}
