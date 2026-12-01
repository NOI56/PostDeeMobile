import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_media_identity.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_publish_media_identity.dart';
import 'support/uploader_wizard_test_navigation.dart';

// A trimmed channel's part still gets that channel's quality treatment: the
// cut is the source of its own plan, so a landscape part for YouTube or
// Facebook gets its padded 9:16 copy, Instagram a 1080p-class copy when the
// file exceeds it, and TikTok keeps its own rules. The fakes follow the
// plan's specs; native cutting and rendering have their own tests.

const _owner = 'trim-quality-seller';
const _draftId = 'trim-quality-draft';
const _caption = 'คลิปยาวทุกสัดส่วน';
const _container = 'mov,mp4,m4a,3gp,3g2,mj2';
const _settings = PlatformPublishSettings(
  facebookPublishMode: FacebookPublishMode.pageDraft,
  youtubeTitle: 'คลิปยาว',
  youtubeMadeForKids: false,
  youtubeContainsSyntheticMedia: false,
);
const _tiktok = SocialPlatform.tiktok;
const _shorts = SocialPlatform.youtubeShorts;
const _instagram = SocialPlatform.instagramReels;
const _facebook = SocialPlatform.facebookReels;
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

PublishMediaMetadata _media(int width, int height, double duration,
        {double fps = 30, int sizeBytes = 512, int? videoBitRate}) =>
    PublishMediaMetadata(
      durationSeconds: duration,
      width: width,
      height: height,
      sizeBytes: sizeBytes,
      hasAudio: true,
      videoCodec: 'h264',
      audioCodec: 'aac',
      fps: fps,
      realFps: fps,
      sampleRate: 48000,
      channels: 2,
      container: _container,
      // Well under Instagram's limit, whatever the engine's caps are.
      videoBitRate: videoBitRate ?? instagramReelsMaxVideoBitsPerSecond ~/ 3,
    );

/// Like the engine for a remux-only request: an SDR source above 1080p class
/// is encoded once as the 1080p-class main within the request's caps. Null
/// for any other source, which is stream-copied as before.
PublishMediaMetadata? _shrunkMain(
    PublishMediaMetadata input, TikTokVideoPreparationRequest request) {
  final source = PublishVideoSource.fromMediaMetadata(input);
  if (source == null || source.isHdr || !source.isAbove1080Class) return null;
  final spec = publishMainSpecWithinCaps(source, caps: request.spec)!;
  return _media(spec.outputWidth, spec.outputHeight, input.durationSeconds!,
      fps: spec.frameRate.toDouble(), sizeBytes: 400);
}

class _Harness {
  _Harness(this.root, {required this.source, this.videoName = 'long-clip.mp4'});

  /// The clip's name in the draft, such as `long-clip.MOV`.
  final String videoName;

  final Directory root;

  /// What the probe reads from the clip in the draft.
  final PublishMediaMetadata source;
  late final File video = File('${root.path}/$videoName')
    ..writeAsBytesSync(List<int>.filled(512, 3));
  late final store = TestPublishDraftStore(ownerUserId: _owner);
  final measured = <String, PublishMediaMetadata>{};
  final segments = <ClipSegmentRequest>[];
  final prepares = <TikTokVideoPreparationRequest>[];
  final uploads = <CreateUploadRequest>[];
  final uploadedFiles = <String, String>{};
  final posts = <CreatePostRequest>[];

  /// The video rates cuts and rendered copies measure at; null keeps a
  /// moderate rate for cuts and the planned rate for copies.
  int? cutVideoBitRate;
  int? renderedVideoBitRate;

  /// Cuts keep the source's own size, as a stream-copy cut of a 4K clip.
  bool cutsKeepSourceSize = false;

  /// The first post request's response is lost.
  bool loseFirstResponse = false;

  /// Originals asked to be remuxed, and the folders of their copies.
  final remuxes = <String>[];
  final remuxDirectories = <Directory>[];

  /// The remux answers with the original itself, as the engine does when
  /// its stream copy fails.
  bool remuxFails = false;

  /// Lets a test hold the cutting open, after it reported progress.
  Future<void> Function(ClipSegmentRequest request)? onSegment;

  String get fingerprint => store.drafts[_draftId]!.mediaContentFingerprint!;

  Future<void> seed({
    required Set<String> platforms,
    required Map<SocialPlatform, ChannelTrimRange> ranges,
    List<PublishDraftUploadedVideo>? receipt,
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
          watermarkEnabled: false,
          platformApiValues: platforms,
          platformSettings: _settings,
          channelTrimPlan: ChannelTrimPlan(
              sourceDurationSeconds: source.durationSeconds!, ranges: ranges),
          uploadedMedia: uploaded,
        );
    final first = request(null);
    await store.saveDraft(receipt == null
        ? first
        : request(PublishDraftUploadedMedia.fromVideos(
            mediaContentFingerprint: testPublishMediaFingerprint(first),
            videos: receipt)));
    store.savedRequests.clear();
  }

  Future<PublishMediaMetadata> _probe(File file) async =>
      measured[file.path] ?? source;

  /// Like the clip segmenter: the same shape at most 1080p class, CFR.
  Future<ClipSegmentBatchResult> _segment(ClipSegmentRequest request) async {
    segments.add(request);
    await onSegment?.call(request);
    final folder = Directory('${root.path}/cuts-${segments.length}')
      ..createSync();
    final size = cutsKeepSourceSize
        ? (width: source.width!, height: source.height!)
        : publishShortSideClassSize(source.width!, source.height!);
    final parts = <ClipSegmentResult>[];
    for (final range in request.ranges) {
      final file = File(
          '${folder.path}/cut-${range.startSeconds}-${range.endSeconds}.mp4')
        ..writeAsBytesSync(List<int>.filled(64 + range.index, 5));
      final metadata = _media(size.width, size.height, range.durationSeconds,
          sizeBytes: file.lengthSync(), videoBitRate: cutVideoBitRate);
      measured[file.path] = metadata;
      parts.add(ClipSegmentResult(
        file: file,
        fileName: file.uri.pathSegments.last,
        index: range.index,
        startSeconds: range.startSeconds,
        endSeconds: range.endSeconds,
        metadata: metadata,
      ));
    }
    return ClipSegmentBatchResult(
      parts: parts,
      cleanup: () async {
        if (folder.existsSync()) folder.deleteSync(recursive: true);
      },
    );
  }

  Future<TikTokPreparedVideoResult> _prepare(
      TikTokVideoPreparationRequest request) async {
    if (request.remuxOnly) {
      // Like the engine: a stream copy with the index at the front, or the
      // original itself when that copy fails.
      remuxes.add(request.inputFile.path);
      if (remuxFails) {
        return TikTokPreparedVideoResult(
          file: request.inputFile,
          // The original in its own container, as the engine reports it.
          contentType: publishVideoContentType(
              container: _container,
              majorBrand: null,
              fileName: request.fileName),
          fileName: request.fileName,
          sizeBytes: request.inputFile.lengthSync(),
          width: 0,
          height: 0,
          isPassthrough: true,
          cleanup: () async {},
        );
      }
      final folder = Directory('${root.path}/remux-${remuxes.length}')
        ..createSync();
      remuxDirectories.add(folder);
      final shrunk =
          _shrunkMain(measured[request.inputFile.path] ?? source, request);
      if (shrunk != null) {
        final file = File('${folder.path}/shrunk.mp4')
          ..writeAsBytesSync(List<int>.filled(400, 4));
        measured[file.path] = shrunk;
        return TikTokPreparedVideoResult(
          file: file,
          fileName: 'shrunk.mp4',
          sizeBytes: file.lengthSync(),
          width: shrunk.width!,
          height: shrunk.height!,
          durationSeconds: shrunk.durationSeconds,
          cleanup: () async {
            if (folder.existsSync()) folder.deleteSync(recursive: true);
          },
        );
      }
      final copy = File('${folder.path}/remuxed.mp4')
        ..writeAsBytesSync(request.inputFile.readAsBytesSync());
      final original = measured[request.inputFile.path] ?? source;
      measured[copy.path] = original;
      return TikTokPreparedVideoResult(
        file: copy,
        fileName: 'remuxed.mp4',
        sizeBytes: copy.lengthSync(),
        width: original.width!,
        height: original.height!,
        durationSeconds: original.durationSeconds,
        isPassthrough: true,
        cleanup: () async {
          if (folder.existsSync()) folder.deleteSync(recursive: true);
        },
      );
    }
    prepares.add(request);
    final input = measured[request.inputFile.path] ?? source;
    final spec = request.spec;
    if (spec == null ||
        (spec.variant == PublishVideoVariant.main &&
            request.allowPassthrough)) {
      return TikTokPreparedVideoResult(
        file: request.inputFile,
        fileName: request.fileName,
        sizeBytes: request.inputFile.lengthSync(),
        width: input.width!,
        height: input.height!,
        durationSeconds: input.durationSeconds,
        frameRate: input.fps,
        isPassthrough: true,
        cleanup: () async {},
      );
    }
    final folder = Directory('${root.path}/prepared-${prepares.length}')
      ..createSync();
    final file = File('${folder.path}/${spec.variant.name}.mp4')
      ..writeAsBytesSync(List<int>.filled(128 + prepares.length, 7));
    measured[file.path] = PublishMediaMetadata(
      durationSeconds: input.durationSeconds,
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
      fileName: '${spec.variant.name}.mp4',
      sizeBytes: file.lengthSync(),
      width: spec.outputWidth,
      height: spec.outputHeight,
      durationSeconds: input.durationSeconds,
      frameRate: spec.frameRate.toDouble(),
      variant: spec.variant,
      // The fake clock cannot await file streams; remove it synchronously.
      cleanup: () async {
        if (folder.existsSync()) folder.deleteSync(recursive: true);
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
            probePublishMedia: _probe,
            prepareTikTokVideo: _prepare,
            segmentClip: _segment,
            readVideoMetadata: (_) async => VideoDimensions(
                width: source.width!,
                height: source.height!,
                durationSeconds: source.durationSeconds),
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
                  displayName: 'YT shop',
                  externalAccountId: 'yt-seller'),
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
              return UploadResult(
                  id: 'upload-${uploads.length}',
                  videoS3Key: 'uploads/file-${uploads.length}.mp4',
                  storageProvider: 'mock');
            },
            uploadVideoFile: (upload, file) async {
              expect(file.existsSync(), isTrue);
              uploadedFiles[upload.videoS3Key] = file.path;
            },
            createPost: (request) async {
              posts.add(request);
              if (loseFirstResponse && posts.length == 1) {
                throw const SocketException('lost response');
              }
              return QueuedPostResult(
                id: 'post-${posts.length}',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: 'PUBLISHING',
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

  CreatePostRequest postFor(SocialPlatform platform) =>
      posts.singleWhere((post) => post.platforms.contains(platform.apiValue));

  String sizeOf(String key) {
    final upload = uploads[int.parse(key.split('-').last.split('.').first) - 1];
    return '${upload.width}x${upload.height}';
  }

  PublishDraftUploadedMedia get savedReceipt => store.savedRequests
      .lastWhere((request) => request.uploadedMedia != null)
      .uploadedMedia!;
}

Future<_Harness> _harness(WidgetTester tester, PublishMediaMetadata source,
    {String videoName = 'long-clip.mp4'}) async {
  SharedPreferences.setMockInitialValues({});
  final sessions = PostDeeAuthSessionStore.instance;
  final previous = sessions.session;
  sessions.signIn(const AuthSession(userId: _owner));
  final root = Directory.systemTemp.createTempSync('trim-quality-');
  addTearDown(() {
    sessions.signIn(previous);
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

String _trimmed(String fingerprint, ChannelTrimRange range) =>
    trimmedMediaContentFingerprint(
        sourceFingerprint: fingerprint, range: range);

void main() {
  final shortsRange =
      ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 179.5);

  testWidgets(
      'a trimmed landscape YouTube part gets its padded copy; TikTok keeps '
      'the whole clip untouched', (tester) async {
    final harness = await _harness(tester, _media(1920, 1080, 252));
    await harness.seed(
        platforms: {'TIKTOK', 'YOUTUBE_SHORTS'},
        ranges: {_shorts: shortsRange});
    final fingerprint = harness.fingerprint;
    await harness.mount(tester);
    await _confirm(tester);

    // TikTok's whole clip already meets its rules, so it goes as it is.
    expect(harness.segments.single.ranges.single.endSeconds, 179.5,
        reason: _texts(tester));
    final tikTokMain = harness.prepares.firstWhere(
        (request) => request.spec?.variant == PublishVideoVariant.main);
    expect(tikTokMain.inputFile.path, harness.video.path);
    expect(tikTokMain.allowPassthrough, isTrue);
    // The padded copy is made from YouTube's cut, not the whole clip.
    final portrait = harness.prepares.singleWhere(
        (request) => request.spec?.variant == PublishVideoVariant.portrait);
    expect(portrait.inputFile.path, contains('cut-0.0-179.5'));
    expect('${portrait.spec!.outputWidth}x${portrait.spec!.outputHeight}',
        '1080x1920');

    final tiktok = harness.postFor(_tiktok);
    final shorts = harness.postFor(_shorts);
    expect(harness.uploadedFiles[tiktok.videoS3Key], harness.video.path);
    expect(tiktok.toJson().containsKey('platformVideoS3Keys'), isFalse);
    expect(tiktok.mediaContentFingerprint, fingerprint);
    expect(harness.uploadedFiles[shorts.videoS3Key], contains('cut-0.0-179.5'));
    final copy = shorts.platformVideoS3Keys['YOUTUBE_SHORTS']!;
    expect(shorts.toJson()['platformVideoS3Keys'], {'YOUTUBE_SHORTS': copy});
    expect(copy, isNot(shorts.videoS3Key));
    expect(harness.sizeOf(copy), '1080x1920');
    expect(harness.sizeOf(shorts.videoS3Key), '1920x1080');
    expect(shorts.mediaContentFingerprint, _trimmed(fingerprint, shortsRange));

    final receipt = harness.savedReceipt;
    final cut = receipt.videos.singleWhere((video) => video.range != null);
    expect(cut.range, shortsRange);
    expect(cut.platformVideoS3Keys, {'YOUTUBE_SHORTS': copy});
    expect(cut.platformVideoMetadata[copy]!.height, 1920);
    expect(receipt.videos.first.platformVideoS3Keys, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      "from a 4K clip the whole file is sent to Instagram at 1080p while "
      "Facebook's 1080p cut already suits it", (tester) async {
    final fbRange = ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 89.5);
    final harness = await _harness(tester, _media(2160, 3840, 120));
    await harness.seed(
        platforms: {'INSTAGRAM_REELS', 'FACEBOOK_REELS'},
        ranges: {_facebook: fbRange});
    await harness.mount(tester);
    await _confirm(tester);

    final instagram = harness.postFor(_instagram);
    final facebook = harness.postFor(_facebook);
    // Instagram's channel is not trimmed: the 4K original is encoded once
    // as the 1080p-class main, which Instagram takes without its own copy.
    expect(harness.remuxes, [harness.video.path], reason: _texts(tester));
    // The encoded file is removed after the send; the original stays.
    expect(harness.remuxDirectories.single.existsSync(), isFalse);
    expect(harness.video.existsSync(), isTrue);
    expect(harness.uploadedFiles[instagram.videoS3Key], endsWith('shrunk.mp4'));
    expect(harness.sizeOf(instagram.videoS3Key), '1080x1920');
    expect(instagram.toJson().containsKey('platformVideoS3Keys'), isFalse);
    expect(
        harness.prepares.where((request) =>
            request.spec?.variant == PublishVideoVariant.compact),
        isEmpty);
    // The segmenter's 1080p cut meets Facebook's rules: no extra file.
    expect(
        harness.uploadedFiles[facebook.videoS3Key], contains('cut-0.0-89.5'));
    expect(harness.sizeOf(facebook.videoS3Key), '1080x1920');
    expect(facebook.toJson().containsKey('platformVideoS3Keys'), isFalse);
    expect(harness.uploads, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a 4K cut that keeps its size is encoded at 1080p before upload',
      (tester) async {
    final fbRange = ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 89.5);
    final harness = await _harness(tester, _media(2160, 3840, 120))
      ..cutsKeepSourceSize = true;
    await harness
        .seed(platforms: {'FACEBOOK_REELS'}, ranges: {_facebook: fbRange});
    await harness.mount(tester);
    await _confirm(tester);

    final facebook = harness.postFor(_facebook);
    // The cut is not the seller's original, yet it is above 1080p class, so
    // it goes through the same 1080p encode as a 4K original.
    expect(harness.remuxes.single, contains('cut-0.0-89.5'),
        reason: _texts(tester));
    expect(harness.uploadedFiles[facebook.videoS3Key], endsWith('shrunk.mp4'));
    expect(harness.sizeOf(facebook.videoS3Key), '1080x1920');
    expect(facebook.toJson().containsKey('platformVideoS3Keys'), isFalse);
    expect(harness.uploads, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a trimmed TikTok part keeps TikTok main rules and no copy',
      (tester) async {
    final tikTokRange =
        ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 599.5);
    final harness = await _harness(tester, _media(1080, 1920, 700));
    await harness.seed(
        platforms: {'TIKTOK', 'INSTAGRAM_REELS'},
        ranges: {_tiktok: tikTokRange});
    await harness.mount(tester);
    await _confirm(tester);

    final tikTokMain = harness.prepares.single;
    expect(tikTokMain.inputFile.path, contains('cut-0.0-599.5'),
        reason: _texts(tester));
    expect(tikTokMain.spec!.variant, PublishVideoVariant.main);
    expect(tikTokMain.spec!.frameRate, 30);
    expect(tikTokMain.maxDurationSeconds, 600);
    // The CFR cut already complies, so TikTok gets it as it is.
    expect(tikTokMain.allowPassthrough, isTrue);
    // A constant-rate clip: TikTok's part may be copied as it is, but never
    // made on the hardware, whose part keeps the clip's own timing.
    final range = harness.segments.single.ranges.single;
    expect(range.copyAllowed, isTrue);
    expect(range.hardwareAllowed, isFalse);
    final tiktok = harness.postFor(_tiktok);
    expect(harness.uploadedFiles[tiktok.videoS3Key], contains('cut-0.0-599.5'));
    expect(tiktok.toJson().containsKey('platformVideoS3Keys'), isFalse);
    final instagram = harness.postFor(_instagram);
    expect(harness.remuxes, [harness.video.path]);
    expect(
        harness.uploadedFiles[instagram.videoS3Key], endsWith('remuxed.mp4'));
    expect(instagram.toJson().containsKey('platformVideoS3Keys'), isFalse);
    expect(harness.uploads, hasLength(2));
    final cut = harness.savedReceipt.videos
        .singleWhere((video) => video.range == tikTokRange);
    expect(cut.videoPreparationPolicy, tikTokVideoPreparationPolicy);
    expect(cut.platformVideoS3Keys, isEmpty);
    // The cut itself is the TikTok file; only the cut folder removes it.
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      "a trimmed TikTok part from a clip off its exact rate stays FFmpeg's cut",
      (tester) async {
    final tikTokRange =
        ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 599.5);
    // 29.97 FPS is not the 30 FPS a part is made at, so a copy would be
    // encoded again for TikTok; FFmpeg's constant-rate cut is not.
    final harness = await _harness(tester, _media(1080, 1920, 700, fps: 29.97));
    await harness.seed(platforms: {'TIKTOK'}, ranges: {_tiktok: tikTokRange});
    await harness.mount(tester);
    await _confirm(tester);

    final range = harness.segments.single.ranges.single;
    expect(range.copyAllowed, isFalse, reason: _texts(tester));
    expect(range.hardwareAllowed, isFalse);
    expect(harness.postFor(_tiktok).platforms, ['TIKTOK']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a combined trimmed post retried after a lost response keeps the same '
      'files, its copy measuring right at 25 Mbps', (tester) async {
    final igRange =
        ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 899.5);
    final harness = await _harness(tester, _media(1080, 1920, 1000))
      ..cutVideoBitRate = instagramReelsMaxVideoBitsPerSecond * 101 ~/ 100
      ..renderedVideoBitRate = instagramReelsMaxVideoBitsPerSecond
      ..loseFirstResponse = true;
    await harness
        .seed(platforms: {'INSTAGRAM_REELS'}, ranges: {_instagram: igRange});
    await harness.mount(tester);
    await _confirm(tester);

    // The cut measures over Instagram's 25 Mbps, so the plan makes a copy;
    // the copy measures right at the limit and is accepted.
    expect(harness.segments, hasLength(1), reason: _texts(tester));
    expect(harness.prepares.single.spec!.variant, PublishVideoVariant.compact);
    expect(harness.uploads, hasLength(2));
    final first = harness.posts.single;
    expect(first.platforms, ['INSTAGRAM_REELS']);
    final keys = first.toJson()['platformVideoS3Keys'];
    expect(keys, {'INSTAGRAM_REELS': 'uploads/file-2.mp4'});

    await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
    await tester.pumpAndSettle();
    expect(harness.posts, hasLength(2), reason: _texts(tester));
    final retry = harness.posts.last;
    expect(harness.segments, hasLength(1));
    expect(harness.prepares, hasLength(1));
    expect(harness.uploads, hasLength(2));
    expect(retry.clientRequestId, first.clientRequestId);
    expect(retry.videoS3Key, first.videoS3Key);
    expect(retry.mediaContentFingerprint, first.mediaContentFingerprint);
    expect(retry.toJson()['platformVideoS3Keys'], keys);
    expect(harness.savedReceipt.videos, hasLength(1));
  });

  testWidgets(
      'a MOV whole clip sent in its own container when its remux fails, '
      'while the trimmed part is an MP4', (tester) async {
    final tikTokRange =
        ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 599.5);
    final harness = await _harness(tester, _media(1080, 1920, 700),
        videoName: 'long-clip.MOV')
      ..remuxFails = true;
    await harness.seed(
        platforms: {'TIKTOK', 'INSTAGRAM_REELS'},
        ranges: {_tiktok: tikTokRange});
    await harness.mount(tester);
    await _confirm(tester);

    final instagram = harness.postFor(_instagram);
    final tiktok = harness.postFor(_tiktok);
    final wholeUpload = harness.uploads[
        int.parse(instagram.videoS3Key.split('-').last.split('.').first) - 1];
    final cutUpload = harness.uploads[
        int.parse(tiktok.videoS3Key.split('-').last.split('.').first) - 1];
    expect(harness.uploadedFiles[instagram.videoS3Key], harness.video.path,
        reason: _texts(tester));
    expect(wholeUpload.contentType, 'video/quicktime');
    expect(wholeUpload.fileName, 'long-clip.MOV');
    expect(cutUpload.contentType, 'video/mp4');
  });

  group('a saved trimmed part', () {
    final cutMetadata = _media(1920, 1080, 179.5);
    final portraitMetadata = _media(1080, 1920, 179.5);

    testWidgets('with its padded copy is sent again without any upload',
        (tester) async {
      final harness = await _harness(tester, _media(1920, 1080, 252));
      await harness.seed(
        platforms: {'YOUTUBE_SHORTS'},
        ranges: {_shorts: shortsRange},
        receipt: [
          PublishDraftUploadedVideo(
            videoS3Key: 'uploads/earlier-cut.mp4',
            range: shortsRange,
            videoDurationSeconds: 179.5,
            videoMetadata: cutMetadata,
            platformVideoS3Keys: const {
              'YOUTUBE_SHORTS': 'uploads/earlier-portrait.mp4'
            },
            platformVideoMetadata: {
              'uploads/earlier-portrait.mp4': portraitMetadata
            },
          ),
        ],
      );
      final fingerprint = harness.fingerprint;
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.segments, isEmpty, reason: _texts(tester));
      expect(harness.prepares, isEmpty);
      expect(harness.uploads, isEmpty);
      final post = harness.posts.single;
      expect(post.videoS3Key, 'uploads/earlier-cut.mp4');
      expect(post.toJson()['platformVideoS3Keys'],
          {'YOUTUBE_SHORTS': 'uploads/earlier-portrait.mp4'});
      expect(post.mediaContentFingerprint, _trimmed(fingerprint, shortsRange));
      expect(tester.takeException(), isNull);
    });

    testWidgets('without the copy a landscape part is cut and padded again',
        (tester) async {
      final harness = await _harness(tester, _media(1920, 1080, 252));
      await harness.seed(
        platforms: {'YOUTUBE_SHORTS'},
        ranges: {_shorts: shortsRange},
        receipt: [
          PublishDraftUploadedVideo(
            videoS3Key: 'uploads/earlier-cut.mp4',
            range: shortsRange,
            videoDurationSeconds: 179.5,
            videoMetadata: cutMetadata,
          ),
        ],
      );
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.segments, hasLength(1), reason: _texts(tester));
      expect(harness.uploads, hasLength(2));
      final post = harness.posts.single;
      expect(post.videoS3Key, 'uploads/file-1.mp4');
      expect(post.toJson()['platformVideoS3Keys'],
          {'YOUTUBE_SHORTS': 'uploads/file-2.mp4'});
      // The new part joins the receipt after the earlier one.
      final videos = harness.savedReceipt.videos;
      expect(videos.map((video) => video.videoS3Key),
          ['uploads/earlier-cut.mp4', 'uploads/file-1.mp4']);
      expect(videos.last.platformVideoS3Keys,
          {'YOUTUBE_SHORTS': 'uploads/file-2.mp4'});
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('cutting a trimmed part shows its percent, never going back',
      (tester) async {
    final harness = await _harness(tester, _media(1080, 1920, 252));
    final release = Completer<void>();
    var held = false;
    harness.onSegment = (request) {
      held = true;
      for (final fraction in [0.2, 0.456, 0.3]) {
        request.onPartProgress?.call(ClipSegmentProgress(
            completedParts: 0,
            totalParts: 1,
            partFraction: fraction,
            overallFraction: fraction));
      }
      return release.future;
    };
    await harness
        .seed(platforms: {'YOUTUBE_SHORTS'}, ranges: {_shorts: shortsRange});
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
        'กำลังตัดคลิป... 45% · คลิปยาวอาจใช้เวลาหลายนาที',
        reason: _texts(tester));
    release.complete();
    await tester.pumpAndSettle();
    expect(harness.posts, hasLength(1), reason: _texts(tester));
  });
}
