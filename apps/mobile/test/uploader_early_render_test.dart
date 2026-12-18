import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/platform/postdee_screen_awake.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/caption_media/caption_audio_extractor.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/picture_content_box.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart'
    show instagramReelsMaxVideoBitsPerSecond, publishVideoBitrate1080Standard;
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:postdee_mobile/features/uploader/clip_editor_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Replaces the native interface already used by video_player.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

// A post whose clip must be cut or rendered has its files made while the
// seller writes the caption, so Post mostly only uploads (owner request
// 2026-12-12). Nothing is uploaded before Post.

const _owner = 'early-seller';
const _draftId = 'early-draft';
const _settings = PlatformPublishSettings(
  facebookPublishMode: FacebookPublishMode.pageDraft,
  youtubeTitle: 'คลิปเตรียมล่วงหน้า',
  youtubeMadeForKids: false,
  youtubeContainsSyntheticMedia: false,
);
final _now = DateTime(2026, 12, 12, 10);
final _part = ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 89.5);

/// A real image, so a cover drawn in review decodes.
final _png = File('assets/images/brand/postdee_mark.png').readAsBytesSync();

SubscriptionStatusResult _subscription({bool aiCaptions = false}) =>
    SubscriptionStatusResult(
      userId: _owner,
      plan: 'PRO',
      status: 'ACTIVE',
      monthlyPostLimit: 250,
      usedPostsThisMonth: 0,
      remainingPostsThisMonth: 250,
      availablePostUnits: 250,
      canSchedule: true,
      canUseAiCaptions: aiCaptions,
      canUseAnalytics: false,
      phoneVerified: true,
      requiresPhoneVerification: false,
    );

/// Plays nothing: the review's preview only needs a player that opens.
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
        duration: const Duration(seconds: 10),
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

/// [request] with its clip replaced by [video].
PublishDraftSaveRequest _withVideo(PublishDraftSaveRequest request, File video) =>
    PublishDraftSaveRequest(
      id: request.id,
      createdAt: request.createdAt,
      updatedAt: request.updatedAt,
      videoFile: video,
      videoName: request.videoName,
      videoSizeBytes: request.videoSizeBytes,
      caption: request.caption,
      aiGuidance: request.aiGuidance,
      watermarkEnabled: request.watermarkEnabled,
      platformApiValues: request.platformApiValues,
      captionNeedsReview: request.captionNeedsReview,
      captionLanguage: request.captionLanguage,
      platformSettings: request.platformSettings,
      videoWidth: request.videoWidth,
      videoHeight: request.videoHeight,
      scheduledAt: request.scheduledAt,
      coverImageFile: request.coverImageFile,
      coverDesign: request.coverDesign,
      coverDurationMs: request.coverDurationMs,
      coverSourceKind: request.coverSourceKind,
      coverSourceImageFile: request.coverSourceImageFile,
      coverSourceImageName: request.coverSourceImageName,
      uploadedMedia: request.uploadedMedia,
      clipGroupId: request.clipGroupId,
      isClipGroupSource: request.isClipGroupSource,
      platformSchedulePlan: request.platformSchedulePlan,
      channelTrimPlan: request.channelTrimPlan,
      accountSet: request.accountSet,
      aiCaptionResult: request.aiCaptionResult,
      pictureFit: request.pictureFit,
      isCancelled: request.isCancelled,
    );

/// Like the file store: every save writes a fresh copy of the clip into the
/// draft's own folder, so a picked clip moves to a new path on its first
/// save while its content stays the same.
class _DraftFolderStore extends TestPublishDraftStore {
  _DraftFolderStore(this.root) : super(ownerUserId: _owner);

  final Directory root;

  /// The next save keeps the clip where it is, as for a clip the composer
  /// has not saved into its draft folder yet.
  bool keepPathOnce = false;

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) async {
    if (keepPathOnce) {
      keepPathOnce = false;
      return super.saveDraft(request);
    }
    final folder = Directory('${root.path}/drafts/${request.id}')
      ..createSync(recursive: true);
    final target = File('${folder.path}/video.mp4');
    final bytes = request.videoFile.readAsBytesSync();
    target.writeAsBytesSync(bytes, flush: true);
    return super.saveDraft(_withVideo(request, target));
  }
}

class _Harness {
  _Harness(this.root);

  final Directory root;
  late final store = _DraftFolderStore(root);
  late final File video = File('${root.path}/picked/clip.mp4')
    ..createSync(recursive: true)
    ..writeAsBytesSync(List<int>.filled(512, 3));
  double sourceDuration = 30;
  int sourceWidth = 1080;
  int sourceHeight = 1920;

  /// The engine's MP4 rewrite of the original makes a copy (as on a phone)
  /// unless this is false; then it falls back to the original itself.
  bool remuxMakesCopy = true;

  /// Set by the test just before it taps Post.
  bool posted = false;

  /// Holds every cut open until completed.
  Completer<void>? cutGate;

  /// Holds every encode (not a stream copy) open until completed.
  Completer<void>? renderGate;

  /// The video rate the probe reads in the clip, its draft copies and every
  /// stream copy of it (a remux or a fast cut); null reads none.
  int? sourceBitRate;
  final bitRates = <String, int>{};

  /// TikTok's preparation returns a clip that already meets TikTok's rules
  /// as it is, as the engine does.
  bool tikTokPassesThrough = false;

  /// What the clip's picture between black bars reads as; null has none.
  PictureContentBox? pictureContent;
  final pictureContentReads = <String>[];

  /// Makes covers when set: every request, and the file of each.
  CoverImageProcessor? coverProcessor;
  final coverRequests = <CoverImageRequest>[];

  /// Every cover image uploaded.
  final coversSent = <String>[];

  /// Every preparation request, in order.
  final requests = <TikTokVideoPreparationRequest>[];

  /// Each preparation, remux included, and whether it ran before Post.
  final prepares = <({String input, bool remux, bool beforePost})>[];
  final cuts = <({ClipSegmentRequest request, bool beforePost})>[];
  int cutCleanups = 0;

  /// Every file the fakes made.
  final made = <File>[];
  final videoUploads = <CreateUploadRequest>[];
  final sent = <String>[];
  final posts = <CreatePostRequest>[];
  final durations = <String, double>{};
  final shapes = <String, (int, int)>{};

  List<({String input, bool remux, bool beforePost})> get renders =>
      prepares.where((prepare) => !prepare.remux).toList();
  List<File> get madeLeft => made.where((file) => file.existsSync()).toList();
  int get workBeforePost =>
      prepares.where((prepare) => prepare.beforePost).length +
      cuts.where((cut) => cut.beforePost).length;

  double _duration(String path) => durations[path] ?? sourceDuration;
  int? _bitRate(String path) =>
      bitRates[path] ??
      (path.contains('/drafts/') || path == video.path ? sourceBitRate : null);
  (int, int) _shape(String path) =>
      shapes[path] ??
      (path.contains('/drafts/') || path == video.path
          ? (sourceWidth, sourceHeight)
          : (1080, 1920));

  Future<void> seed({
    required Set<String> platforms,
    ChannelTrimPlan? trims,
    PublishPictureFit fit = PublishPictureFit.whole,
    bool clipNotInDraftFolder = false,
    File? cover,
  }) async {
    store.keepPathOnce = clipNotInDraftFolder;
    await store.saveDraft(PublishDraftSaveRequest(
      id: _draftId,
      createdAt: _now.toUtc(),
      updatedAt: _now.toUtc(),
      videoFile: video,
      videoName: 'clip.mp4',
      videoSizeBytes: 512,
      videoWidth: sourceWidth,
      videoHeight: sourceHeight,
      caption: 'เตรียมไฟล์ระหว่างเขียนแคปชั่น',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: platforms,
      platformSettings: _settings,
      channelTrimPlan: trims,
      pictureFit: fit,
      coverImageFile: cover,
      coverDesign:
          cover == null ? null : const CoverDesign(coverFrameTimeMs: 2000),
    ));
    store.savedRequests.clear();
  }

  Future<PublishMediaMetadata> _probe(File file) async {
    final (width, height) = _shape(file.path);
    return PublishMediaMetadata(
      durationSeconds: _duration(file.path),
      width: width,
      height: height,
      sizeBytes: file.lengthSync(),
      hasVideo: true,
      hasAudio: true,
      videoCodec: 'h264',
      audioCodec: 'aac',
      fps: 30,
      realFps: 30,
      videoBitRate: _bitRate(file.path),
      sampleRate: 48000,
      channels: 2,
      container: 'mov,mp4,m4a,3gp,3g2,mj2',
    );
  }

  /// A stream copy keeps [from]'s bytes; an encode ([bitRate] set) is half
  /// as big.
  File _make(String name, File from,
      {(int, int)? shape, int? bitRate, List<int>? read}) {
    final bytes = read ?? from.readAsBytesSync();
    final file = File('${root.path}/made/$name')
      ..createSync(recursive: true)
      ..writeAsBytesSync(
          bitRate == null ? bytes : bytes.sublist(0, bytes.length ~/ 2));
    durations[file.path] = _duration(from.path);
    if (shape != null) shapes[file.path] = shape;
    final rate = bitRate ?? _bitRate(from.path);
    if (rate != null) bitRates[file.path] = rate;
    made.add(file);
    return file;
  }

  Future<TikTokPreparedVideoResult> _prepare(
      TikTokVideoPreparationRequest request) async {
    requests.add(request);
    prepares.add((
      input: request.inputFile.path,
      remux: request.remuxOnly,
      beforePost: !posted,
    ));
    if (request.remuxOnly && !remuxMakesCopy) {
      // The engine's fallback: the original itself, deleting nothing.
      return TikTokPreparedVideoResult(
        file: request.inputFile,
        fileName: request.fileName,
        sizeBytes: request.inputFile.lengthSync(),
        width: 0,
        height: 0,
        isPassthrough: true,
        cleanup: () async {},
      );
    }
    if (!request.remuxOnly && request.allowPassthrough && tikTokPassesThrough) {
      // TikTok's rules already hold: the input itself, deleting nothing.
      final (width, height) = _shape(request.inputFile.path);
      return TikTokPreparedVideoResult(
        file: request.inputFile,
        fileName: request.fileName,
        sizeBytes: request.inputFile.lengthSync(),
        width: width,
        height: height,
        durationSeconds: _duration(request.inputFile.path),
        isPassthrough: true,
        cleanup: () async {},
      );
    }
    final index = prepares.length;
    // An encode reads its input from the start.
    final read = request.inputFile.readAsBytesSync();
    if (!request.remuxOnly) await renderGate?.future;
    final output = request.remuxOnly
        ? _make('prepared-$index.mp4', request.inputFile,
            shape: _shape(request.inputFile.path), read: read)
        : _make('prepared-$index.mp4', request.inputFile,
            bitRate: request.spec?.videoBitsPerSecond ?? 8000000, read: read);
    final (width, height) = _shape(output.path);
    return TikTokPreparedVideoResult(
      file: output,
      fileName: 'prepared-${request.fileName}',
      sizeBytes: output.lengthSync(),
      width: width,
      height: height,
      durationSeconds: _duration(output.path),
      // A stream copy holds the input's own streams.
      isPassthrough: request.remuxOnly,
      cleanup: () async {
        if (output.existsSync()) output.deleteSync();
      },
    );
  }

  Future<ClipSegmentBatchResult> _segment(ClipSegmentRequest request) async {
    cuts.add((request: request, beforePost: !posted));
    await cutGate?.future;
    final folder = Directory('${root.path}/cuts-${cuts.length}')..createSync();
    final parts = <ClipSegmentResult>[];
    for (final range in request.ranges) {
      final name = 'cut-${range.startSeconds}-${range.endSeconds}.mp4';
      final file = File('${folder.path}/$name')
        ..writeAsBytesSync(List<int>.filled(64 + range.index, 5));
      durations[file.path] = range.durationSeconds;
      // A fast cut copies the clip's streams at their own rate.
      if (sourceBitRate != null) bitRates[file.path] = sourceBitRate!;
      made.add(file);
      parts.add(ClipSegmentResult(
        file: file,
        fileName: name,
        index: range.index,
        startSeconds: range.startSeconds,
        endSeconds: range.endSeconds,
        metadata: await _probe(file),
      ));
    }
    return ClipSegmentBatchResult(
      parts: parts,
      cleanup: () async {
        cutCleanups++;
        if (folder.existsSync()) folder.deleteSync(recursive: true);
      },
    );
  }

  Widget app({
    bool aiCaptions = false,
    UploaderClipEditorLauncher? openClipEditor,
    Future<List<File>> Function()? extractFrames,
    Future<RealClipCaptionResult> Function()? answerCaption,
  }) =>
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            draftStore: store,
            initialDraftId: _draftId,
            enableClipEditor: openClipEditor != null,
            openClipEditor: openClipEditor,
            enableRevenueCatBilling: false,
            now: () => _now,
            probePublishMedia: _probe,
            coverImageProcessor: coverProcessor,
            readPictureContent: (path, {durationSeconds}) async {
              pictureContentReads.add(path);
              return pictureContent;
            },
            prepareTikTokVideo: _prepare,
            segmentClip: _segment,
            readVideoMetadata: (path) async {
              final (width, height) = _shape(path);
              return VideoDimensions(
                  width: width,
                  height: height,
                  durationSeconds: _duration(path));
            },
            loadSubscription: () async =>
                _subscription(aiCaptions: aiCaptions),
            loadPostQuota: () async => _subscription(aiCaptions: aiCaptions),
            loadCaptionQuota: aiCaptions
                ? () async => CaptionQuotaResult(
                    plan: 'PRO',
                    quota: const RealClipCaptionQuota(
                        limit: 50,
                        usedThisMonth: 1,
                        remainingThisMonth: 49,
                        addonRemaining: 0,
                        availableGenerations: 49))
                : null,
            extractFrames: extractFrames == null
                ? null
                : (_, {int maxFrames = 10}) => extractFrames(),
            // No FFmpeg in widget tests: a clip over 3 minutes is not sent
            // whole, so its caption sound is a stand-in file.
            extractCaptionAudio: (_) async {
              final folder =
                  Directory.systemTemp.createTempSync('postdee-test-sound-');
              return CaptionAudioArtifact(
                  file: File('${folder.path}/sound.m4a')..writeAsBytesSync([1]),
                  workingDirectory: folder);
            },
            generateRealClipCaption: answerCaption == null
                ? null
                : (_) async => answerCaption(),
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
            loadTikTokDurationOptions: () async =>
                throw const ApiException('unavailable'),
            checkPublishingReadiness: () async {},
            createUpload: (request) async {
              if (request.contentType == 'image/jpeg') {
                return const UploadResult(
                    id: 'upload-cover',
                    videoS3Key: 'uploads/cover.jpg',
                    storageProvider: 'mock');
              }
              if (request.contentType.startsWith('video/')) {
                videoUploads.add(request);
              }
              return UploadResult(
                  id: 'upload-${videoUploads.length}',
                  videoS3Key: 'uploads/early-${videoUploads.length}.mp4',
                  storageProvider: 'mock');
            },
            uploadVideoFile: (upload, file) async {
              expect(file.existsSync(), isTrue);
              if (upload.videoS3Key == 'uploads/cover.jpg') {
                coversSent.add(file.path);
              }
              if (upload.videoS3Key.startsWith('uploads/early-')) {
                sent.add(file.path);
              }
            },
            createPost: (request) async {
              posts.add(request);
              return QueuedPostResult(
                  id: 'post-${posts.length}',
                  videoS3Key: request.videoS3Key,
                  platforms: request.platforms,
                  status: 'PUBLISHING');
            },
          ),
        ),
      );

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }
}

Future<_Harness> _harness(WidgetTester tester) async {
  final root = Directory.systemTemp.createTempSync('publish-early-render-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _Harness(root);
}

Finder _key(String key) => find.byKey(ValueKey(key));

ChannelTrimPlan _trims(Set<SocialPlatform> platforms) => ChannelTrimPlan(
    sourceDurationSeconds: 252,
    ranges: {for (final platform in platforms) platform: _part});

/// Lets the background work run its awaits without pumpAndSettle, which an
/// AI spinner waiting on a gate would hold open.
Future<void> _settleWork(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _post(WidgetTester tester, _Harness harness) async {
  await goToUploaderStep(tester, 3);
  await tester.pumpAndSettle();
  harness.posted = true;
  await tester.tap(_key('publish-review-confirm'));
  await tester.pumpAndSettle();
}

/// The seller leaves PostDee for another app ([away]) or comes back.
Future<void> _leaveApp(WidgetTester tester, {required bool away}) async {
  final steps = away
      ? const [AppLifecycleState.inactive, AppLifecycleState.hidden]
      : const [AppLifecycleState.inactive, AppLifecycleState.resumed];
  for (final state in steps) {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Taps the review's "พรีวิว" and lets its page slide in, without waiting
/// for the clip to open.
Future<void> _openReviewPreview(WidgetTester tester) async {
  final preview = _key('publish-review-preview');
  await tester.scrollUntilVisible(preview, 200, scrollable: uploaderMainScroll);
  await tester.ensureVisible(preview);
  await tester.pumpAndSettle();
  await tester.tap(preview);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Plays nothing on the review's preview; restored after the test.
_PreviewVideoPlatform _fakeVideoPlayer() {
  final previous = VideoPlayerPlatform.instance;
  final fake = _PreviewVideoPlatform();
  VideoPlayerPlatform.instance = fake;
  addTearDown(() => VideoPlayerPlatform.instance = previous);
  return fake;
}

Future<void> _toggleChannel(WidgetTester tester, String apiValue) async {
  await goToUploaderStep(tester, 2);
  final channel = _key('uploader-platform-$apiValue');
  await tester.scrollUntilVisible(channel, 150, scrollable: uploaderMainScroll);
  await tester.ensureVisible(channel);
  await tester.pumpAndSettle();
  await tester.tap(channel);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugEarlyPublishRenderOnAnyPlatform = true;
    final previousSetter = PostDeeScreenAwake.setter;
    PostDeeScreenAwake.resetHoldsForTest();
    PostDeeScreenAwake.setter = (_) async {};
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'early-token'));
    addTearDown(() {
      debugEarlyPublishRenderOnAnyPlatform = false;
      PostDeeScreenAwake.setter = previousSetter;
      PostDeeScreenAwake.resetHoldsForTest();
      previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
    });
  });

  testWidgets(
      'a trimmed part is cut once the seller leaves the clip step, uploads '
      'nothing before Post, and Post sends that cut without cutting again',
      (tester) async {
    final harness = await _harness(tester)..sourceDuration = 252;
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    await harness.mount(tester);
    await goToUploaderStep(tester, 0);
    await tester.pumpAndSettle();
    expect(harness.cuts, isEmpty,
        reason: 'Nothing is made while the seller is on the clip step');

    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    expect(harness.cuts, hasLength(1));
    expect(harness.cuts.single.beforePost, isTrue);
    expect(harness.videoUploads, isEmpty,
        reason: 'Nothing reaches cloud storage before Post');
    final cut = harness.madeLeft.single;

    await _post(tester, harness);

    expect(harness.cuts, hasLength(1),
        reason: 'Post sends the cut made ahead instead of cutting again');
    expect(harness.sent, [cut.path]);
    expect(harness.posts.single.platforms, ['FACEBOOK_REELS']);
    expect(_key('publish-flow-done'), findsOneWidget);
    expect(harness.cutCleanups, 1);
    expect(harness.madeLeft, isEmpty);
    expect(harness.video.existsSync(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Post during an unfinished early cut waits for it instead of cutting '
      'the clip a second time', (tester) async {
    final harness = await _harness(tester)
      ..sourceDuration = 252
      ..cutGate = Completer<void>();
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(1));

    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    harness.posted = true;
    await tester.tap(_key('publish-review-confirm'));
    await _settleWork(tester);
    expect(harness.cuts, hasLength(1));
    expect(harness.videoUploads, isEmpty);

    harness.cutGate!.complete();
    await tester.pumpAndSettle();

    expect(harness.cuts, hasLength(1));
    expect(harness.sent, hasLength(1));
    expect(harness.sent.single, contains('cut-0.0-89.5'));
    expect(harness.posts, hasLength(1));
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a landscape clip gets its 9:16 copy early and Post uses it after its '
      'save moves the clip into the draft folder', (tester) async {
    final harness = await _harness(tester)
      ..sourceWidth = 1920
      ..sourceHeight = 1080;
    await harness.seed(
        platforms: {'YOUTUBE_SHORTS'}, clipNotInDraftFolder: true);
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    // The MP4 rewrite and YouTube's 9:16 copy, both from the picked clip.
    expect(harness.prepares, hasLength(2));
    expect(harness.prepares.every((prepare) => prepare.beforePost), isTrue);
    expect(harness.prepares.map((prepare) => prepare.input).toSet(),
        {harness.video.path});
    expect(harness.videoUploads, isEmpty);

    await _post(tester, harness);

    expect(harness.prepares, hasLength(2),
        reason: 'Post reuses the files made ahead');
    // A sent draft is deleted; its last save shows where the clip went.
    expect(harness.store.savedRequests.last.videoFile.path,
        isNot(harness.video.path));
    expect(harness.sent, hasLength(2));
    expect(harness.posts.single.platforms, ['YOUTUBE_SHORTS']);
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'files made ahead that are the picked clip itself are not sent once '
      'the clip has moved into the draft folder', (tester) async {
    final harness = await _harness(tester)
      ..sourceWidth = 1920
      ..sourceHeight = 1080
      ..remuxMakesCopy = false;
    await harness.seed(
        platforms: {'YOUTUBE_SHORTS'}, clipNotInDraftFolder: true);
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.renders, hasLength(1));

    await _post(tester, harness);

    expect(harness.renders, hasLength(2),
        reason: 'The send prepares again from the draft copy');
    final draftClip = harness.store.savedRequests.last.videoFile.path;
    expect(harness.renders.last.input, draftClip);
    expect(harness.sent, isNot(contains(harness.video.path)));
    expect(harness.posts, hasLength(1));
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a changed channel choice deletes the early cut and cuts again for '
      'the new choice', (tester) async {
    final harness = await _harness(tester)..sourceDuration = 252;
    await harness.seed(
        platforms: {'FACEBOOK_REELS', 'INSTAGRAM_REELS'},
        trims: _trims(
            {SocialPlatform.facebookReels, SocialPlatform.instagramReels}));
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(1));
    final first = harness.madeLeft;
    expect(first, isNotEmpty);

    await _toggleChannel(tester, 'INSTAGRAM_REELS');
    expect(first.any((file) => file.existsSync()), isFalse,
        reason: 'Files for the old choice are deleted at once');
    expect(harness.cuts, hasLength(1),
        reason: 'Nothing new is made while the seller is on another step');

    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(2));
    final second = harness.madeLeft.single;

    await _post(tester, harness);

    expect(harness.cuts, hasLength(2));
    expect(harness.sent, [second.path]);
    expect(harness.posts.single.platforms, ['FACEBOOK_REELS']);
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'switching a landscape clip to fill the screen deletes the early copy '
      'and makes the filled file instead', (tester) async {
    final harness = await _harness(tester)
      ..sourceWidth = 1920
      ..sourceHeight = 1080;
    await harness.seed(platforms: {'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.renders, hasLength(1));
    final wholeFiles = harness.madeLeft;
    expect(wholeFiles, isNotEmpty);

    await goToUploaderStep(tester, 0);
    final fill = _key('uploader-picture-fit-fill');
    await tester.scrollUntilVisible(fill, 120, scrollable: uploaderMainScroll);
    await tester.ensureVisible(fill);
    await tester.pumpAndSettle();
    await tester.tap(fill);
    await tester.pumpAndSettle();
    expect(wholeFiles.any((file) => file.existsSync()), isFalse);

    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.renders, hasLength(2));

    await _post(tester, harness);

    expect(harness.renders, hasLength(2));
    expect(harness.sent, hasLength(1));
    expect(harness.posts.single.platforms, ['YOUTUBE_SHORTS']);
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a portrait clip with a landscape picture between black bars, saved '
      'to fill the screen, is made from the middle of that picture',
      (tester) async {
    // Owner request 2026-12-15: a landscape clip saved from another app as
    // a portrait video with black bars above and below.
    const bars = PictureContentBox(left: 0, top: .4, width: 1, height: .2);
    final harness = await _harness(tester)
      ..sourceWidth = 720
      ..sourceHeight = 1600
      ..pictureContent = bars;
    await harness.seed(
        platforms: {'YOUTUBE_SHORTS'}, fit: PublishPictureFit.fill);
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    expect(harness.renders, hasLength(1));
    final spec = harness.requests.last.spec!;
    expect(spec.cropToFill, isTrue);
    expect(spec.fillContent, bars);
    expect((spec.outputWidth, spec.outputHeight), (1080, 1920));

    await _post(tester, harness);

    expect(harness.renders, hasLength(1));
    expect(harness.sent, hasLength(1));
    expect(harness.posts.single.platforms, ['YOUTUBE_SHORTS']);
    expect(tester.takeException(), isNull);
  });

  group('the chosen cover of a clip with a picture between black bars', () {
    // Owner request 2026-12-15: when the post fills the screen from the
    // picture, the cover Instagram and Facebook get is cut from it too.
    const bars = PictureContentBox(left: 0, top: .4, width: 1, height: .2);

    Future<_Harness> cutHarness(WidgetTester tester) async {
      final harness = await _harness(tester)
        ..sourceWidth = 720
        ..sourceHeight = 1600
        ..pictureContent = bars;
      return harness
        ..coverProcessor = (request) async {
          harness.coverRequests.add(request);
          // The clip card's still is not needed here.
          if (request.fullFrame) throw const CoverImageException('no still');
          final file = File('${harness.root.path}/covers/cut.jpg')
            ..createSync(recursive: true)
            ..writeAsBytesSync(_png);
          return CoverEditorResult(
              localImagePath: file.path,
              sizeBytes: 3,
              design: request.design,
              durationMs: request.durationMs);
        };
    }

    File chosenCover(_Harness harness) =>
        File('${harness.root.path}/chosen-cover.jpg')
          ..writeAsBytesSync(_png);

    for (final trimmed in [false, true]) {
      testWidgets(
          '${trimmed ? 'a trimmed' : 'a whole'} clip saved to fill uploads '
          'the chosen frame cut from the picture', (tester) async {
        final harness = await cutHarness(tester);
        if (trimmed) harness.sourceDuration = 252;
        // Facebook's 90-second limit trims the 252-second clip.
        await harness.seed(
            platforms: {trimmed ? 'FACEBOOK_REELS' : 'INSTAGRAM_REELS'},
            fit: PublishPictureFit.fill,
            trims: trimmed ? _trims({SocialPlatform.facebookReels}) : null,
            cover: chosenCover(harness));
        await harness.mount(tester);

        await _post(tester, harness);

        expect(harness.cuts, trimmed ? isNotEmpty : isEmpty);
        final cuts = harness.coverRequests
            .where((request) => !request.fullFrame)
            .toList();
        expect(cuts, hasLength(1));
        expect(cuts.single.pictureContent, bars);
        expect(cuts.single.design.coverFrameTimeMs, 2000);
        expect(harness.coversSent, ['${harness.root.path}/covers/cut.jpg']);
        expect(harness.posts.single.coverImageS3Key, 'uploads/cover.jpg');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the whole picture keeps the chosen cover as it is',
        (tester) async {
      final harness = await cutHarness(tester);
      await harness.seed(
          platforms: {'INSTAGRAM_REELS'},
          fit: PublishPictureFit.whole,
          cover: chosenCover(harness));
      await harness.mount(tester);

      await _post(tester, harness);

      expect(harness.coverRequests.where((request) => !request.fullFrame),
          isEmpty);
      expect(harness.coversSent, hasLength(1));
      expect(harness.coversSent.single, isNot(contains('/covers/cut')));
      expect(harness.posts.single.coverImageS3Key, 'uploads/cover.jpg');
    });

    testWidgets('a cut that cannot be made still sends the chosen cover',
        (tester) async {
      final harness = await cutHarness(tester);
      harness.coverProcessor = (request) async {
        harness.coverRequests.add(request);
        throw const CoverImageException('no frame');
      };
      await harness.seed(
          platforms: {'INSTAGRAM_REELS'},
          fit: PublishPictureFit.fill,
          cover: chosenCover(harness));
      await harness.mount(tester);

      await _post(tester, harness);

      expect(harness.coverRequests.where((request) => !request.fullFrame),
          hasLength(1));
      expect(harness.coversSent, hasLength(1));
      expect(harness.coversSent.single, isNot(contains('/covers/cut')));
      expect(harness.posts.single.coverImageS3Key, 'uploads/cover.jpg');
    });
  });

  testWidgets(
      'a portrait clip without bars saved to fill is sent as it is, '
      'its frame never cut', (tester) async {
    final harness = await _harness(tester)
      ..sourceWidth = 720
      ..sourceHeight = 1600
      ..pictureContent =
          const PictureContentBox(left: 0, top: 0, width: 1, height: 1);
    await harness.seed(
        platforms: {'YOUTUBE_SHORTS'}, fit: PublishPictureFit.fill);
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    expect(harness.renders, isEmpty);
    expect(harness.pictureContentReads, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a clip that needs no render is left alone until Post',
      (tester) async {
    final harness = await _harness(tester);
    await harness.seed(platforms: {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();

    expect(harness.workBeforePost, 0);
    expect(harness.made, isEmpty);

    harness.posted = true;
    await tester.tap(_key('publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(harness.posts, hasLength(1));
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the early cut waits while the AI caption media is being prepared',
      (tester) async {
    final harness = await _harness(tester)..sourceDuration = 252;
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    final framesGate = Completer<List<File>>();
    var frameExtractions = 0;
    await tester.pumpWidget(harness.app(
      aiCaptions: true,
      extractFrames: () {
        frameExtractions++;
        return framesGate.future;
      },
    ));
    await tester.pumpAndSettle();

    await goToUploaderStep(tester, 1);
    await _settleWork(tester);
    expect(frameExtractions, 1,
        reason: 'Opening the caption step prepares the AI caption media');
    expect(harness.cuts, isEmpty, reason: 'The AI caption goes first');

    framesGate.complete(const <File>[]);
    await _settleWork(tester);
    await tester.pumpAndSettle();

    expect(harness.cuts, hasLength(1));
    expect(harness.videoUploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the early cut waits while the AI writes the caption',
      (tester) async {
    final harness = await _harness(tester)..sourceDuration = 252;
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    final framesGate = Completer<List<File>>();
    final answer = Completer<RealClipCaptionResult>();
    await tester.pumpWidget(harness.app(
      aiCaptions: true,
      extractFrames: () => framesGate.future,
      answerCaption: () => answer.future,
    ));
    await tester.pumpAndSettle();

    await goToUploaderStep(tester, 1);
    await _settleWork(tester);
    final generate = _key('uploader-ai-generate-button');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.scrollUntilVisible(generate, 160,
        scrollable: uploaderMainScroll);
    await tester.ensureVisible(generate);
    await tester.pump();
    await tester.tap(generate);
    await _settleWork(tester);

    // The media is ready, but the AI is still writing.
    framesGate.complete(const <File>[]);
    await _settleWork(tester);
    expect(harness.cuts, isEmpty,
        reason: 'Nothing heavy starts while the AI writes');

    answer.complete(RealClipCaptionResult.fromJson({
      'caption': 'แคปชั่นจาก AI',
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': '',
      'source': {
        'videoS3Key': 'uploads/early-seller/audio/clip.m4a',
        'mode': 'AUDIO',
        'selectedFrameCount': 0
      },
      'quota': {
        'limit': 50,
        'usedThisMonth': 2,
        'remainingThisMonth': 48,
        'addonRemaining': 0,
        'availableGenerations': 48,
        'usageRefreshPending': false,
      },
    }));
    await _settleWork(tester);
    await tester.pumpAndSettle();

    expect(harness.cuts, hasLength(1));
    // The AI may upload the clip for its caption; the cut is not sent.
    expect(harness.sent.where((path) => path.contains('cut-')), isEmpty);
    expect(harness.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'work for an old choice stops before the cut for the new choice starts',
      (tester) async {
    final harness = await _harness(tester)
      ..sourceDuration = 252
      ..cutGate = Completer<void>();
    await harness.seed(
        platforms: {'FACEBOOK_REELS', 'INSTAGRAM_REELS'},
        trims: _trims(
            {SocialPlatform.facebookReels, SocialPlatform.instagramReels}));
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(1));

    await _toggleChannel(tester, 'INSTAGRAM_REELS');
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(1),
        reason: 'Two renders never share the video engine');

    harness.cutGate!.complete();
    await tester.pumpAndSettle();

    expect(harness.cuts, hasLength(2));
    expect(harness.madeLeft, hasLength(1),
        reason: "The stopped work's cut is deleted");
    expect(harness.madeLeft.single.path, contains('cuts-2'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'opening the clip editor from the preview stops the early work and '
      'deletes its files', (tester) async {
    final previousPlatform = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = _PreviewVideoPlatform();
    addTearDown(() => VideoPlayerPlatform.instance = previousPlatform);
    final harness = await _harness(tester)..sourceDuration = 252;
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    int? filesWhileEditing;
    int? cutsWhileEditing;
    await tester.pumpWidget(harness.app(
      openClipEditor: (context, request) async {
        await Future<void>.delayed(Duration.zero);
        filesWhileEditing = harness.madeLeft.length;
        cutsWhileEditing = harness.cuts.length;
        return null;
      },
    ));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(1));
    expect(harness.madeLeft, hasLength(1));

    final preview = _key('publish-review-preview');
    await tester.scrollUntilVisible(preview, 200,
        scrollable: uploaderMainScroll);
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await tester.tap(preview);
    await tester.pumpAndSettle();
    await tester.tap(_key('post-video-preview-edit-clip'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(filesWhileEditing, 0,
        reason: 'The editor renders alone on the video engine');
    expect(cutsWhileEditing, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the composer deletes the files made ahead',
      (tester) async {
    final harness = await _harness(tester)..sourceDuration = 252;
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.madeLeft, hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    expect(harness.madeLeft, isEmpty);
    expect(harness.video.existsSync(), isTrue,
        reason: "The seller's own clip is never deleted");
    expect(harness.videoUploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'closing the composer while the early cut still runs deletes it once '
      'it stops', (tester) async {
    final harness = await _harness(tester)
      ..sourceDuration = 252
      ..cutGate = Completer<void>();
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    harness.cutGate!.complete();
    await tester.pumpAndSettle();

    expect(harness.made, isNotEmpty);
    expect(harness.madeLeft, isEmpty);
    expect(harness.cutCleanups, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a large clip is made smaller before Post, and Post uploads the '
      'smaller file', (tester) async {
    final harness = await _harness(tester)..sourceBitRate = 20000000;
    await harness.seed(platforms: {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    // The MP4 rewrite the send makes anyway, then a smaller encode of it.
    expect(harness.prepares.map((prepare) => prepare.remux), [true, false]);
    expect(harness.workBeforePost, 2);
    final remuxed = harness.made.first;
    final shrink = harness.requests.last;
    expect(shrink.inputFile.path, remuxed.path);
    expect(shrink.allowPassthrough, isFalse);
    expect(shrink.spec!.videoBitsPerSecond, publishVideoBitrate1080Standard);
    expect(shrink.spec!.maxVideoBitsPerSecond,
        instagramReelsMaxVideoBitsPerSecond,
        reason: 'Instagram takes this file');
    expect(shrink.maxDurationSeconds, isNull,
        reason: 'TikTok is not in this post');
    expect(remuxed.existsSync(), isFalse,
        reason: 'The larger copy is deleted once the smaller one replaces it');
    expect(harness.videoUploads, isEmpty);
    final smaller = harness.madeLeft.single;
    final smallerBytes = smaller.lengthSync();

    await _post(tester, harness);

    expect(harness.prepares, hasLength(2), reason: 'Post makes nothing again');
    expect(harness.sent, [smaller.path]);
    expect(harness.videoUploads.single.sizeBytes, smallerBytes);
    expect(harness.posts.single.platforms.toSet(),
        {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
    expect(harness.madeLeft, isEmpty);
    expect(harness.video.existsSync(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Post before the smaller file is ready uploads the usual file at once '
      'and deletes the unfinished one', (tester) async {
    final harness = await _harness(tester)
      ..sourceBitRate = 20000000
      ..renderGate = Completer<void>();
    await harness.seed(platforms: {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.prepares.map((prepare) => prepare.remux), [true, false]);
    final remuxed = harness.made.single;

    await _post(tester, harness);

    expect(harness.prepares, hasLength(2),
        reason: 'Post never starts a smaller encode of its own');
    expect(harness.sent, [remuxed.path]);
    expect(harness.posts, hasLength(1));
    expect(_key('publish-flow-done'), findsOneWidget);

    harness.renderGate!.complete();
    await tester.pumpAndSettle();
    expect(harness.made, hasLength(2));
    expect(harness.madeLeft, isEmpty,
        reason: 'The smaller file finished after Post is deleted');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a trimmed part copied at the camera rate is made smaller before Post',
      (tester) async {
    final harness = await _harness(tester)
      ..sourceDuration = 252
      ..sourceBitRate = 20000000;
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    expect(harness.cuts, hasLength(1));
    expect(harness.renders, hasLength(1));
    expect(harness.renders.single.input, contains('cut-0.0-89.5'));
    final shrink = harness.requests.single;
    expect(shrink.spec!.videoBitsPerSecond, publishVideoBitrate1080Standard);
    expect(shrink.spec!.maxVideoBitsPerSecond, isNull);
    final smaller =
        harness.madeLeft.singleWhere((file) => file.path.contains('/made/'));

    await _post(tester, harness);

    expect(harness.cuts, hasLength(1));
    expect(harness.renders, hasLength(1));
    expect(harness.sent, [smaller.path]);
    expect(harness.posts.single.platforms, ['FACEBOOK_REELS']);
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets("TikTok's untouched file is made smaller under TikTok's rules",
      (tester) async {
    final harness = await _harness(tester)
      ..sourceBitRate = 20000000
      ..tikTokPassesThrough = true;
    await harness.seed(platforms: {'TIKTOK'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();

    expect(harness.renders, hasLength(2));
    final tikTok = harness.requests.first;
    final shrink = harness.requests.last;
    expect(tikTok.allowPassthrough, isTrue);
    expect(shrink.inputFile.path, tikTok.inputFile.path,
        reason: "TikTok's file is the clip itself");
    expect(shrink.allowPassthrough, isFalse);
    expect(shrink.maxDurationSeconds, isNotNull);
    expect(shrink.maxDurationSeconds, tikTok.maxDurationSeconds);
    expect(shrink.spec!.videoBitsPerSecond, publishVideoBitrate1080Standard);
    final smaller = harness.madeLeft.single;

    await _post(tester, harness);

    expect(harness.renders, hasLength(2));
    expect(harness.sent, [smaller.path]);
    expect(harness.posts.single.platforms, ['TIKTOK']);
    expect(harness.madeLeft, isEmpty);
    expect(harness.video.existsSync(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a clip near the rate an encode would use is not made smaller',
      (tester) async {
    final harness = await _harness(tester)..sourceBitRate = 10000000;
    await harness.seed(platforms: {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    expect(harness.workBeforePost, 0);

    harness.posted = true;
    await tester.tap(_key('publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(harness.renders, isEmpty);
    expect(harness.posts, hasLength(1));
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'closing the composer while the smaller file is made deletes it once '
      'it stops', (tester) async {
    final harness = await _harness(tester)
      ..sourceBitRate = 20000000
      ..renderGate = Completer<void>();
    await harness.seed(platforms: {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.prepares.map((prepare) => prepare.remux), [true, false]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    harness.renderGate!.complete();
    await tester.pumpAndSettle();

    expect(harness.made, hasLength(2));
    expect(harness.madeLeft, isEmpty);
    expect(harness.video.existsSync(), isTrue);
    expect(harness.videoUploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'when Post cannot use the files made ahead, it waits for the smaller '
      'encode to stop before rendering again', (tester) async {
    final harness = await _harness(tester)
      ..sourceBitRate = 20000000
      ..tikTokPassesThrough = true
      ..renderGate = Completer<void>();
    await harness.seed(platforms: {'TIKTOK'}, clipNotInDraftFolder: true);
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    // TikTok's file is the picked clip itself; its smaller encode is held.
    expect(harness.requests, hasLength(2));

    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    harness.posted = true;
    await tester.tap(_key('publish-review-confirm'));
    await _settleWork(tester);
    expect(harness.requests, hasLength(2),
        reason: 'The send prepares nothing while the encode still runs');

    harness.renderGate!.complete();
    await tester.pumpAndSettle();

    expect(harness.requests, hasLength(3));
    final draftClip = harness.store.savedRequests.last.videoFile.path;
    expect(harness.requests.last.inputFile.path, draftClip);
    expect(harness.posts.single.platforms, ['TIKTOK']);
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'leaving the app stops an early cut and deletes it; coming back cuts '
      'again', (tester) async {
    addTearDown(() => tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    final harness = await _harness(tester)
      ..sourceDuration = 252
      ..cutGate = Completer<void>();
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(1));

    // Android may end an app in the background, which the Media3 crash
    // guard counts against the phone, so nothing renders while away.
    await _leaveApp(tester, away: true);
    harness.cutGate!.complete();
    await tester.pumpAndSettle();
    expect(harness.madeLeft, isEmpty);
    expect(harness.cuts, hasLength(1),
        reason: 'Nothing starts while the seller is in another app');

    await _leaveApp(tester, away: false);
    expect(harness.cuts, hasLength(2));
    final cut = harness.madeLeft.single;

    await _post(tester, harness);

    expect(harness.cuts, hasLength(2));
    expect(harness.sent, [cut.path]);
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'leaving the app stops the smaller encode but keeps the usual files; '
      'coming back makes it again', (tester) async {
    addTearDown(() => tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    final harness = await _harness(tester)
      ..sourceBitRate = 20000000
      ..renderGate = Completer<void>();
    await harness.seed(platforms: {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    expect(harness.prepares.map((prepare) => prepare.remux), [true, false]);
    final remuxed = harness.made.single;

    await _leaveApp(tester, away: true);
    harness.renderGate!.complete();
    await tester.pumpAndSettle();
    expect(harness.madeLeft, [remuxed],
        reason: "The stopped encode's file is deleted; the usual one stays");
    expect(harness.prepares, hasLength(2));

    await _leaveApp(tester, away: false);
    expect(harness.prepares.map((prepare) => prepare.remux),
        [true, false, false]);
    expect(harness.prepares.last.input, remuxed.path);
    final smaller = harness.madeLeft.single;

    await _post(tester, harness);

    expect(harness.prepares, hasLength(3));
    expect(harness.sent, [smaller.path]);
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  // An older Samsung could not open the review's preview while a render held
  // the phone's video engine (owner report 2026-12-18), so a preview stops
  // the work made ahead, as leaving the app does, and opens the clip once it
  // has stopped.
  testWidgets(
      'opening the preview stops an early cut before the clip opens; '
      'closing it cuts again', (tester) async {
    final player = _fakeVideoPlayer();
    final harness = await _harness(tester)
      ..sourceDuration = 252
      ..cutGate = Completer<void>();
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _trims({SocialPlatform.facebookReels}));
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(1));

    await _openReviewPreview(tester);
    expect(player.events, isEmpty,
        reason: 'The clip waits while the cut still holds the video engine');

    harness.cutGate!.complete();
    await _settleWork(tester);
    expect(harness.madeLeft, isEmpty, reason: 'The stopped cut is deleted');
    expect(player.events, hasLength(1), reason: 'The clip opens next');
    expect(harness.cuts, hasLength(1),
        reason: 'Nothing starts while the preview is open');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(harness.cuts, hasLength(2));
    final cut = harness.madeLeft.single;

    await _post(tester, harness);

    expect(harness.cuts, hasLength(2));
    expect(harness.sent, [cut.path]);
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'opening the preview stops the smaller encode but keeps the usual '
      'files; closing it makes it again', (tester) async {
    final player = _fakeVideoPlayer();
    final harness = await _harness(tester)
      ..sourceBitRate = 20000000
      ..renderGate = Completer<void>();
    await harness.seed(platforms: {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    expect(harness.prepares.map((prepare) => prepare.remux), [true, false]);
    final remuxed = harness.made.single;

    await _openReviewPreview(tester);
    expect(player.events, isEmpty);

    harness.renderGate!.complete();
    await _settleWork(tester);
    expect(harness.madeLeft, [remuxed],
        reason: "The stopped encode's file is deleted; the usual one stays");
    expect(player.events, hasLength(1));
    expect(harness.prepares, hasLength(2));

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(harness.prepares.map((prepare) => prepare.remux),
        [true, false, false]);
    expect(harness.prepares.last.input, remuxed.path);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a preview with nothing made ahead opens the clip at once',
      (tester) async {
    final player = _fakeVideoPlayer();
    final harness = await _harness(tester);
    await harness.seed(platforms: {'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    expect(harness.workBeforePost, 0);

    await _openReviewPreview(tester);
    await tester.pump();
    expect(player.events, hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(harness.workBeforePost, 0);
    expect(tester.takeException(), isNull);
  });
}
