import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/platform_schedule_plan.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_media_identity.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_publish_media_identity.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _owner = 'trim-seller';
const _draftId = 'trim-draft';
const _caption = 'คลิปยาวตัดให้พอดีทุกช่องทาง';
const _revision =
    'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';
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
const _switchKey = ValueKey('uploader-separate-schedule-switch');

final _now = DateTime(2026, 11, 22, 10);
final _fbRange = ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 89.5);

SubscriptionStatusResult _subscription(String plan) => SubscriptionStatusResult(
      userId: _owner,
      plan: plan,
      status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      monthlyPostLimit: 250,
      usedPostsThisMonth: 0,
      remainingPostsThisMonth: 250,
      availablePostUnits: 250,
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: false,
      canUseAnalytics: false,
      phoneVerified: true,
      requiresPhoneVerification: false,
    );

/// Records full saves next to uploads and post requests, in order.
class _RecordingStore extends TestPublishDraftStore {
  _RecordingStore(this.events) : super(ownerUserId: _owner);
  final List<String> events;

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) async {
    events.add(request.uploadedMedia == null ? 'save' : 'save-receipt');
    return super.saveDraft(request);
  }
}

class _Harness {
  _Harness(this.root);

  final Directory root;
  final events = <String>[];
  late final store = _RecordingStore(events);
  late final File video = File('${root.path}/long-clip.mp4')
    ..writeAsBytesSync(List<int>.filled(512, 3));
  double sourceDuration = 252;
  String plan = 'PRO';
  bool tikTokDirect = false;
  String? draftId = _draftId;

  /// Measured length of every file the fakes produce.
  final durations = <String, double>{};
  final uploads = <CreateUploadRequest>[];
  final uploadedFiles = <String, String>{};
  final segments = <ClipSegmentRequest>[];
  final tikTokInputs = <({String path, double duration, int? max})>[];

  /// Files sent untouched that were asked to be remuxed into a fast-start
  /// MP4. The fake answers like the engine's fallback: the original itself.
  final remuxes = <String>[];
  final posts = <CreatePostRequest>[];
  final recoveries = <CreatePostRequest>[];
  final picks = <PickedVideoFile>[];
  int cutCleanups = 0;

  /// The cuts were made without the HDR-to-SDR colour conversion.
  bool cutsSkipToneMap = false;

  /// Thrown by the cutter instead of cutting.
  Object? segmentError;
  Future<QueuedPostResult> Function(CreatePostRequest request)? onPost;
  Future<QueuedPostResult?> Function(CreatePostRequest request)? onRecover;

  String get baseRequestId => store.drafts[draftId]!.submissionRequestId;
  String get fingerprint => store.drafts[draftId]!.mediaContentFingerprint!;

  double _duration(String path) => durations[path] ?? sourceDuration;

  PublishDraftSaveRequest request({
    required Set<String> platforms,
    String id = _draftId,
    ChannelTrimPlan? trims,
    PlatformSchedulePlan? schedule,
    PublishDraftUploadedMedia? uploadedMedia,
    File? cover,
    int coverFrameTimeMs = 0,
    PlatformPublishSettings settings = _settings,
    File? file,
    String? clipGroupId,
    bool isClipGroupSource = false,
    bool watermarkEnabled = false,
  }) =>
      PublishDraftSaveRequest(
        id: id,
        createdAt: _now.toUtc(),
        updatedAt: _now.toUtc(),
        videoFile: file ?? video,
        videoName: 'long-clip.mp4',
        videoSizeBytes: 512,
        videoWidth: 1080,
        videoHeight: 1920,
        caption: _caption,
        aiGuidance: '',
        watermarkEnabled: watermarkEnabled,
        platformApiValues: platforms,
        platformSettings: settings,
        platformSchedulePlan: schedule,
        channelTrimPlan: trims,
        uploadedMedia: uploadedMedia,
        coverImageFile: cover,
        coverDesign: cover == null
            ? null
            : CoverDesign(coverFrameTimeMs: coverFrameTimeMs),
        coverDurationMs: cover == null ? null : 252000,
        clipGroupId: clipGroupId,
        isClipGroupSource: isClipGroupSource,
      );

  /// Saves the draft the screen opens. Returns its base request id.
  Future<String> seed({
    required Set<String> platforms,
    ChannelTrimPlan? trims,
    PlatformSchedulePlan? schedule,
    List<PublishDraftUploadedVideo>? receipt,
    bool cover = false,
    int coverFrameTimeMs = 0,
    PlatformPublishSettings settings = _settings,
    bool watermarkEnabled = false,
  }) async {
    final coverFile = cover
        ? (File('${root.path}/cover.jpg')..writeAsBytesSync([9, 9, 9]))
        : null;
    var saveRequest = request(
        platforms: platforms,
        trims: trims,
        schedule: schedule,
        cover: coverFile,
        coverFrameTimeMs: coverFrameTimeMs,
        settings: settings,
        watermarkEnabled: watermarkEnabled);
    if (receipt != null) {
      saveRequest = request(
          platforms: platforms,
          trims: trims,
          schedule: schedule,
          cover: coverFile,
          coverFrameTimeMs: coverFrameTimeMs,
          settings: settings,
          watermarkEnabled: watermarkEnabled,
          uploadedMedia: PublishDraftUploadedMedia.fromVideos(
              mediaContentFingerprint: testPublishMediaFingerprint(saveRequest),
              videos: receipt));
    }
    await store.saveDraft(saveRequest);
    store.savedRequests.clear();
    events.clear();
    return baseRequestId;
  }

  Future<PublishMediaMetadata> _probe(File file) async => PublishMediaMetadata(
        durationSeconds: _duration(file.path),
        width: 1080,
        height: 1920,
        sizeBytes: file.lengthSync(),
        hasVideo: true,
        hasAudio: true,
        videoCodec: 'h264',
        audioCodec: 'aac',
        fps: 30,
        sampleRate: 48000,
        channels: 2,
        container: 'mov,mp4,m4a,3gp,3g2,mj2',
      );

  Future<ClipSegmentBatchResult> _segment(ClipSegmentRequest request) async {
    segments.add(request);
    events.add('cut');
    final error = segmentError;
    if (error != null) throw error;
    final folder = Directory('${root.path}/cuts-${segments.length}')
      ..createSync();
    final parts = <ClipSegmentResult>[];
    for (final range in request.ranges) {
      final name = 'cut-${range.startSeconds}-${range.endSeconds}.mp4';
      final file = File('${folder.path}/$name')
        ..writeAsBytesSync(List<int>.filled(64 + range.index, 5));
      durations[file.path] = range.durationSeconds;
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
      hdrToneMapSkipped: cutsSkipToneMap,
      cleanup: () async {
        cutCleanups++;
        if (folder.existsSync()) folder.deleteSync(recursive: true);
      },
    );
  }

  Future<TikTokPreparedVideoResult> _prepareTikTok(
      TikTokVideoPreparationRequest request) async {
    if (request.remuxOnly) {
      remuxes.add(request.inputFile.path);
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
    final duration = _duration(request.inputFile.path);
    tikTokInputs.add((
      path: request.inputFile.path,
      duration: duration,
      max: request.maxDurationSeconds,
    ));
    final max = request.maxDurationSeconds;
    if (max != null && duration > max) {
      throw const TikTokVideoPreparationException('too long for TikTok');
    }
    final output = File('${request.inputFile.path}.tiktok.mp4')
      ..writeAsBytesSync(request.inputFile.readAsBytesSync());
    durations[output.path] = duration;
    return TikTokPreparedVideoResult(
      file: output,
      fileName: 'tiktok-${request.fileName}',
      sizeBytes: output.lengthSync(),
      width: 1080,
      height: 1920,
      durationSeconds: duration,
      cleanup: () async {
        if (output.existsSync()) output.deleteSync();
      },
    );
  }

  Widget app() => MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            draftStore: store,
            initialDraftId: draftId,
            enableRevenueCatBilling: false,
            now: () => _now,
            probePublishMedia: _probe,
            prepareTikTokVideo: _prepareTikTok,
            segmentClip: _segment,
            pickVideo: () async => picks.isEmpty ? null : picks.removeAt(0),
            readVideoMetadata: (path) async => VideoDimensions(
                width: 1080, height: 1920, durationSeconds: _duration(path)),
            loadSubscription: () async => _subscription(plan),
            loadPostQuota: () async => _subscription(plan),
            loadSocialConnections: () async => [
              SocialConnectionResult(
                platform: 'TIKTOK',
                connected: true,
                displayName: 'TikTok shop',
                externalAccountId: 'tiktok-seller',
                directPostEnabled: tikTokDirect,
                connectionId: tikTokDirect ? 'local-tiktok' : null,
                connectionRevision: tikTokDirect ? _revision : null,
              ),
              const SocialConnectionResult(
                  platform: 'YOUTUBE_SHORTS',
                  connected: true,
                  displayName: 'YT shop',
                  externalAccountId: 'yt-seller'),
              const SocialConnectionResult(
                  platform: 'INSTAGRAM_REELS',
                  connected: true,
                  displayName: 'IG shop',
                  externalAccountId: 'ig-seller'),
              const SocialConnectionResult(
                  platform: 'FACEBOOK_REELS',
                  connected: true,
                  displayName: 'FB page',
                  externalAccountId: 'fb-page'),
            ],
            loadSocialPublishingReadiness: tikTokDirect
                ? () async => const [
                      SocialPublishingConnectionReadiness(
                          platform: 'TIKTOK',
                          state: SocialPublishingState.connected,
                          connectionId: 'local-tiktok',
                          connectionRevision: _revision),
                      SocialPublishingConnectionReadiness(
                          platform: 'YOUTUBE_SHORTS',
                          state: SocialPublishingState.connected),
                      SocialPublishingConnectionReadiness(
                          platform: 'INSTAGRAM_REELS',
                          state: SocialPublishingState.connected),
                      SocialPublishingConnectionReadiness(
                          platform: 'FACEBOOK_REELS',
                          state: SocialPublishingState.connected),
                    ]
                : connectedPublishingReadinessForTests,
            loadTikTokDurationOptions: () async =>
                throw const ApiException('unavailable'),
            loadTikTokPublishingOptions: () async =>
                const TikTokPublishingOptionsResult(
                    connectionId: 'local-tiktok',
                    creatorInfoRevision: _revision,
                    creatorInfo: TikTokCreatorInfo(
                        creatorAvatarUrl: '',
                        creatorUsername: 'seller',
                        creatorNickname: 'คนขายทดสอบ',
                        privacyLevelOptions: [
                          TikTokPrivacyLevel.publicToEveryone,
                          TikTokPrivacyLevel.selfOnly
                        ],
                        commentDisabled: false,
                        duetDisabled: true,
                        stitchDisabled: false,
                        maxVideoPostDurationSec: 3600)),
            checkPublishingReadiness: () async {},
            createUpload: (request) async {
              uploads.add(request);
              events.add('upload');
              return UploadResult(
                  id: 'upload-${uploads.length}',
                  videoS3Key: 'uploads/trim-${uploads.length}.mp4',
                  storageProvider: 'mock');
            },
            uploadVideoFile: (upload, file) async {
              expect(file.existsSync(), isTrue);
              uploadedFiles[upload.videoS3Key] = file.path;
            },
            createPost: (request) async {
              posts.add(request);
              events.add('post:${request.platforms.join(',')}');
              return (onPost ?? _accept)(request);
            },
            recoverPostSubmission: (request) async {
              recoveries.add(request);
              return onRecover?.call(request);
            },
          ),
        ),
      );

  /// A fresh screen state every time, like reopening the draft later.
  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }

  CreatePostRequest postFor(SocialPlatform platform) => posts
      .lastWhere((request) => request.platforms.contains(platform.apiValue));

  /// The file a key was uploaded from.
  String fileOf(String key) => uploadedFiles[key]!;

  List<String> get videoUploadKeys => [
        for (var i = 0; i < uploads.length; i++)
          if (uploads[i].contentType == 'video/mp4') 'uploads/trim-${i + 1}.mp4'
      ];

  PublishDraftSaveRequest get lastReceiptSave =>
      store.savedRequests.lastWhere((request) => request.uploadedMedia != null);
}

Future<QueuedPostResult> _accept(CreatePostRequest request) async =>
    QueuedPostResult(
      id: 'post-${request.platforms.join('-')}',
      videoS3Key: request.videoS3Key,
      platforms: request.platforms,
      status: request.scheduledAt == null ? 'PUBLISHING' : 'QUEUED',
    );

Future<_Harness> _harness(WidgetTester tester) async {
  final root = Directory.systemTemp.createTempSync('trim-send-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _Harness(root);
}

String _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((widget) => widget.data)
    .whereType<String>()
    .join(' | ');

Finder _key(String key) => find.byKey(ValueKey(key));

Future<Finder> _reveal(WidgetTester tester, String key) async {
  final finder = _key(key);
  await tester.scrollUntilVisible(finder, 150, scrollable: uploaderMainScroll);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  return finder;
}

bool _selected(String platform) => find
    .descendant(
      of: _key('uploader-platform-$platform'),
      matching: find.byIcon(Icons.check_circle_rounded),
    )
    .evaluate()
    .isNotEmpty;

FilledButton _confirmButton(WidgetTester tester) =>
    tester.widget<FilledButton>(_key('publish-review-confirm'));

Future<void> _confirm(WidgetTester tester) async {
  await goToUploaderStep(tester, 3);
  await tester.pumpAndSettle();
  expect(_confirmButton(tester).onPressed, isNotNull, reason: _texts(tester));
  await tester.tap(_key('publish-review-confirm'));
  await tester.pumpAndSettle();
}

/// Chooses TikTok Direct Post with fresh consent on the channels step.
Future<void> _consentTikTokDirect(WidgetTester tester) async {
  await goToUploaderStep(tester, 2);
  final settings = _key('uploader-platform-settings-TIKTOK');
  await tester.ensureVisible(settings);
  await tester.tap(settings);
  await tester.pumpAndSettle();
  final direct = _key('uploader-tiktok-mode-direct');
  await tester.ensureVisible(direct);
  await tester.tap(direct);
  await tester.pumpAndSettle();
  final privacy = _key('uploader-tiktok-privacy');
  await tester.ensureVisible(privacy);
  await tester.tap(privacy);
  await tester.pumpAndSettle();
  await tester.tap(find.text('เฉพาะฉัน').last);
  await tester.pumpAndSettle();
  for (final key in [
    'uploader-tiktok-music-consent',
    'uploader-platform-settings-save'
  ]) {
    final control = _key(key);
    await tester.ensureVisible(control);
    await tester.tap(control);
    await tester.pumpAndSettle();
  }
}

ChannelTrimPlan _plan(
        double source, Map<SocialPlatform, ChannelTrimRange> ranges) =>
    ChannelTrimPlan(sourceDurationSeconds: source, ranges: ranges);

String _trimmed(String fingerprint, ChannelTrimRange range) =>
    trimmedMediaContentFingerprint(
        sourceFingerprint: fingerprint, range: range);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'trim-token'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets('without a trimmed channel the send is exactly as before',
      (tester) async {
    final harness = await _harness(tester)
      ..sourceDuration = 60;
    final base = await harness.seed(platforms: {'TIKTOK', 'FACEBOOK_REELS'});
    final fingerprint = harness.fingerprint;
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.segments, isEmpty);
    expect(harness.uploads, hasLength(1));
    expect(harness.tikTokInputs.single.path, harness.video.path);
    expect(harness.posts, hasLength(1));
    final post = harness.posts.single;
    expect(post.clientRequestId, base);
    expect(post.sendGroupId, isNull);
    expect(post.platforms, ['TIKTOK', 'FACEBOOK_REELS']);
    expect(post.videoS3Key, 'uploads/trim-1.mp4');
    expect(post.mediaContentFingerprint, fingerprint);
    final receipt = harness.lastReceiptSave;
    expect(receipt.uploadedMedia!.hasTrimmedVideos, isFalse);
    expect(receipt.uploadedMedia!.additionalVideos, isEmpty);
    expect(receipt.platformSchedulePlan, isNull);
    expect(receipt.channelTrimPlan, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a part kept for an unselected channel changes nothing',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness
        .seed(platforms: {'TIKTOK'}, trims: _plan(252, {_facebook: _fbRange}));
    final fingerprint = harness.fingerprint;
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.segments, isEmpty);
    expect(harness.uploads, hasLength(1));
    expect(harness.posts.single.clientRequestId, base);
    expect(harness.posts.single.mediaContentFingerprint, fingerprint);
    expect(harness.lastReceiptSave.uploadedMedia!.hasTrimmedVideos, isFalse);
    // The part stays with the draft for when Facebook is chosen again.
    expect(
        harness.lastReceiptSave.channelTrimPlan!.rangeFor(_facebook), _fbRange);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a trimmed Facebook gets its own cut while TikTok keeps the whole clip, '
      'one post each even without scheduling', (tester) async {
    final harness = await _harness(tester)
      ..plan = 'BASIC';
    final base = await harness.seed(
        platforms: {'TIKTOK', 'FACEBOOK_REELS'},
        trims: _plan(252, {_facebook: _fbRange}));
    final fingerprint = harness.fingerprint;
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await _reveal(tester, 'uploader-separate-schedule-switch');
    expect(
        tester.widget<SwitchListTile>(find.byKey(_switchKey)).value, isFalse);
    expect(_key('uploader-separate-schedule-rows'), findsNothing);
    await _confirm(tester);

    final cut = harness.segments.single;
    expect(cut.inputFile.path, harness.video.path);
    expect(cut.displayWidth, 1080);
    expect(cut.displayHeight, 1920);
    expect(cut.ranges.single.startSeconds, 0);
    expect(cut.ranges.single.endSeconds, 89.5);
    expect(cut.ranges.single.minimumDurationSeconds, 3);
    expect(cut.ranges.single.maximumDurationSeconds, 90);
    // The fast engine may make it: the range stays exact, a copy keeps the
    // clip's rate with its index at the front, and each fast part is
    // checked against Facebook's file rules before it is used.
    expect(cut.ranges.single.keyframeSnapSeconds, 0);
    expect(cut.ranges.single.copyAllowed, isTrue);
    expect(cut.ranges.single.hardwareAllowed, isTrue);
    expect(cut.copyAtSourceRate, isTrue);
    expect(cut.indexAtFront, isTrue);
    expect(cut.acceptsFastPart, isNotNull);
    // Only TikTok's whole clip goes through TikTok's preparation.
    expect(harness.tikTokInputs.single.path, harness.video.path);
    expect(harness.videoUploadKeys, hasLength(2));

    final tiktok = harness.postFor(_tiktok);
    final facebook = harness.postFor(_facebook);
    expect(harness.posts.map((request) => request.clientRequestId),
        ['$base:TIKTOK', '$base:FACEBOOK_REELS']);
    // Post lists show the trimmed send as one row.
    expect(harness.posts.map((request) => request.sendGroupId),
        everyElement(base));
    expect(tiktok.platforms, ['TIKTOK']);
    expect(tiktok.mediaContentFingerprint, fingerprint);
    expect(harness.fileOf(tiktok.videoS3Key), endsWith('.tiktok.mp4'));
    expect(facebook.platforms, ['FACEBOOK_REELS']);
    expect(facebook.mediaContentFingerprint, _trimmed(fingerprint, _fbRange));
    expect(facebook.videoS3Key, isNot(tiktok.videoS3Key));
    expect(harness.fileOf(facebook.videoS3Key), contains('cut-0.0-89.5'));
    expect(facebook.scheduledAt, isNull);
    expect(tiktok.scheduledAt, isNull);

    // Every upload is recorded before the first post request.
    expect(harness.events.indexOf('save-receipt'),
        lessThan(harness.events.indexOf('post:TIKTOK')));
    final saved = harness.lastReceiptSave;
    expect(saved.uploadedMedia!.mediaContentFingerprint, fingerprint);
    expect(saved.uploadedMedia!.videos.map((video) => video.range),
        [null, _fbRange]);
    expect(saved.uploadedMedia!.videos.first.videoPreparationPolicy,
        tikTokVideoPreparationPolicy);
    expect(saved.platformSchedulePlan!.splitForTrim, isTrue);
    expect(saved.channelTrimPlan!.rangeFor(_facebook), _fbRange);
    expect(harness.cutCleanups, greaterThan(0));
    expect(harness.store.drafts, isEmpty);
    expect(_key('publish-flow-separate-rows'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only Facebook trimmed sends one post with just its cut',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _plan(252, {_facebook: _fbRange}));
    final fingerprint = harness.fingerprint;
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.tikTokInputs, isEmpty);
    expect(harness.uploads, hasLength(1));
    expect(harness.uploadedFiles.values, isNot(contains(harness.video.path)));
    final post = harness.posts.single;
    expect(post.clientRequestId, base);
    expect(post.platforms, ['FACEBOOK_REELS']);
    expect(harness.fileOf(post.videoS3Key), contains('cut-0.0-89.5'));
    expect(post.mediaContentFingerprint, _trimmed(fingerprint, _fbRange));
    final saved = harness.lastReceiptSave;
    expect(saved.uploadedMedia!.videoRange, _fbRange);
    expect(saved.uploadedMedia!.additionalVideos, isEmpty);
    expect(saved.platformSchedulePlan, isNull);
    expect(tester.takeException(), isNull);
  });

  for (final skipped in [false, true]) {
    testWidgets(
        'a cut ${skipped ? 'made without' : 'made with'} the colour conversion '
        '${skipped ? 'shows' : 'adds no'} done note', (tester) async {
      final harness = await _harness(tester)..cutsSkipToneMap = skipped;
      await harness.seed(
          platforms: {'FACEBOOK_REELS'},
          trims: _plan(252, {_facebook: _fbRange}));
      await harness.mount(tester);
      await _confirm(tester);

      expect(harness.posts, hasLength(1), reason: _texts(tester));
      expect(_key('publish-flow-done'), findsOneWidget);
      expect(
          find.descendant(
              of: _key('publish-flow-done-note'),
              matching: findDisplayText(
                  'ปรับสีวิดีโอ HDR นี้ไม่สำเร็จ โพสต์อาจดูซีดกว่าคลิปต้นฉบับ')),
          skipped ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'an old draft with the retired watermark on cuts from the original '
      'clip', (tester) async {
    final harness = await _harness(tester);
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _plan(252, {_facebook: _fbRange}),
        watermarkEnabled: true);
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.segments.single.inputFile.path, harness.video.path);
    expect(harness.uploads, hasLength(1));
    expect(harness.fileOf(harness.posts.single.videoS3Key),
        contains('cut-0.0-89.5'));
    expect(Directory('${harness.root.path}/cuts-1').existsSync(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a cut that fails in any way stops the send before uploading',
      (tester) async {
    final harness = await _harness(tester)
      ..segmentError = const FileSystemException('No space left on device');
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: _plan(252, {_facebook: _fbRange}));
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.segments, hasLength(1));
    expect(harness.uploads, isEmpty);
    expect(harness.posts, isEmpty);
    expect(_texts(tester),
        contains('ตัดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่'));
    expect(harness.store.drafts[_draftId], isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'uploads made for one combined post never turn into per-channel posts',
      (tester) async {
    final harness = await _harness(tester);
    // An earlier attempt sent only Facebook's cut under the draft's own id;
    // TikTok was chosen afterwards.
    await harness.seed(
      platforms: {'TIKTOK', 'FACEBOOK_REELS'},
      trims: _plan(252, {_facebook: _fbRange}),
      receipt: [
        PublishDraftUploadedVideo(
            videoS3Key: 'uploads/earlier-fb.mp4',
            range: _fbRange,
            videoDurationSeconds: 89.5,
            videoMetadata: const PublishMediaMetadata(
                durationSeconds: 89.5,
                width: 1080,
                height: 1920,
                sizeBytes: 64,
                hasAudio: true,
                videoCodec: 'h264',
                audioCodec: 'aac',
                fps: 30,
                sampleRate: 48000,
                channels: 2,
                container: 'mov,mp4,m4a,3gp,3g2,mj2')),
      ],
    );
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    expect(_key('uploader-separate-schedule-rows'), findsNothing);
    await tester.tap(await _reveal(tester, 'publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(harness.posts, isEmpty);
    expect(harness.uploads, isEmpty);
    expect(harness.segments, isEmpty);
    // The draft keeps its receipt and now needs an explicit new attempt.
    expect(
        find.text('ร่างนี้เปลี่ยนไปจากที่เคยส่ง ร่างยังอยู่ในเครื่อง '
            'ตรวจช่องทางก่อนส่งอีกครั้ง'),
        findsWidgets,
        reason: _texts(tester));
    expect(_key('uploader-start-new-publish-attempt'), findsOneWidget);
    expect(harness.store.drafts[_draftId]!.uploadedMedia!.videoS3Key,
        'uploads/earlier-fb.mp4');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Facebook and Shorts with the same part share one cut',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(
        platforms: {'YOUTUBE_SHORTS', 'FACEBOOK_REELS'},
        trims: _plan(252, {_facebook: _fbRange, _shorts: _fbRange}));
    final fingerprint = harness.fingerprint;
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.segments.single.ranges, hasLength(1));
    expect(harness.segments.single.ranges.single.maximumDurationSeconds, 90);
    expect(harness.uploads, hasLength(1));
    expect(harness.posts.map((request) => request.clientRequestId),
        ['$base:YOUTUBE_SHORTS', '$base:FACEBOOK_REELS']);
    final shorts = harness.postFor(_shorts);
    final facebook = harness.postFor(_facebook);
    expect(shorts.videoS3Key, facebook.videoS3Key);
    expect(shorts.mediaContentFingerprint, _trimmed(fingerprint, _fbRange));
    expect(facebook.mediaContentFingerprint, shorts.mediaContentFingerprint);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a trimmed TikTok is prepared from its cut and never sees the long clip',
      (tester) async {
    final harness = await _harness(tester)
      ..sourceDuration = 700;
    final tikTokRange =
        ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 599.5);
    await harness.seed(
        platforms: {'TIKTOK', 'INSTAGRAM_REELS'},
        trims: _plan(700, {_tiktok: tikTokRange}));
    await harness.mount(tester);
    await _confirm(tester);

    final prepared = harness.tikTokInputs.single;
    expect(prepared.path, contains('cut-0.0-599.5'));
    expect(prepared.duration, 599.5);
    expect(prepared.max, 600);
    expect(harness.segments.single.ranges.single.minimumDurationSeconds, 0);
    expect(harness.segments.single.ranges.single.maximumDurationSeconds, 600);
    // The clip's stream rate is unknown, so TikTok's part stays FFmpeg's
    // constant-rate cut, which TikTok takes as it is.
    expect(harness.segments.single.ranges.single.copyAllowed, isFalse);
    expect(harness.segments.single.ranges.single.hardwareAllowed, isFalse);
    final tiktok = harness.postFor(_tiktok);
    final instagram = harness.postFor(_instagram);
    expect(harness.fileOf(tiktok.videoS3Key), endsWith('.tiktok.mp4'));
    expect(harness.fileOf(tiktok.videoS3Key), contains('cut-0.0-599.5'));
    // Instagram fits the clip and gets the original, unprepared: only
    // asked to be remuxed, and here that falls back to the original itself.
    expect(harness.remuxes, [harness.video.path]);
    expect(harness.fileOf(instagram.videoS3Key), harness.video.path);
    final saved = harness.lastReceiptSave.uploadedMedia!;
    expect(saved.videos.first.range, isNull);
    expect(saved.videos.first.videoPreparationPolicy, isNull);
    expect(saved.videos.last.range, tikTokRange);
    expect(
        saved.videos.last.videoPreparationPolicy, tikTokVideoPreparationPolicy);
    expect(saved.videos.last.videoDurationSeconds, 599.5);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a trimmed part moves its cover time and Direct Post states the '
      'length of the TikTok file', (tester) async {
    final harness = await _harness(tester)
      ..sourceDuration = 700
      ..tikTokDirect = true;
    final tikTokRange =
        ChannelTrimRange.snapped(startSeconds: 30, endSeconds: 629.5);
    await harness.seed(
        platforms: {'TIKTOK', 'INSTAGRAM_REELS'},
        trims: _plan(700, {_tiktok: tikTokRange}),
        cover: true,
        coverFrameTimeMs: 40000);
    await harness.mount(tester);
    await _consentTikTokDirect(tester);
    await _confirm(tester);

    final tiktok = harness.postFor(_tiktok);
    final instagram = harness.postFor(_instagram);
    expect(tiktok.coverFrameTimeMs, 10000);
    expect(instagram.coverFrameTimeMs, 40000);
    expect(tiktok.coverImageS3Key, isNotNull);
    expect(tiktok.coverImageS3Key, instagram.coverImageS3Key);
    expect((tiktok.platformSettings['TIKTOK'] as Map)['videoDurationSeconds'],
        599.5);
    expect(harness.tikTokInputs.single.duration, 599.5);
    expect(harness.uploads.where((r) => r.contentType == 'image/jpeg'),
        hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'recovery finds the TikTok Direct part while the account limit is '
      'unknown', (tester) async {
    // The part was chosen and sent while the account allowed 180 s. After
    // reopening, the limit check has not answered, so only PostDee's 600 s
    // ceiling is known and the 300 s clip would look short enough for TikTok.
    final harness = await _harness(tester)
      ..sourceDuration = 300
      ..tikTokDirect = true;
    final tikTokRange =
        ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 179.5);
    final base = await harness.seed(
      platforms: {'TIKTOK', 'INSTAGRAM_REELS'},
      settings: _settings.copyWith(
          tiktokPublishMode: TikTokPublishMode.directPost),
      trims: _plan(300, {_tiktok: tikTokRange}),
      schedule: const PlatformSchedulePlan(
        times: {_tiktok: null, _instagram: null},
        submissionStarted: true,
        splitForTrim: true,
      ),
      receipt: [
        const PublishDraftUploadedVideo(
            videoS3Key: 'uploads/earlier-whole.mp4',
            videoDurationSeconds: 300),
        PublishDraftUploadedVideo(
            videoS3Key: 'uploads/earlier-tiktok.mp4',
            range: tikTokRange,
            videoPreparationPolicy: tikTokVideoPreparationPolicy,
            videoDurationSeconds: 179.5),
      ],
    );
    final fingerprint = harness.fingerprint;
    await harness.mount(tester);
    final recover = _key('uploader-recover-submission');
    await tester.ensureVisible(recover);
    await tester.tap(recover);
    await tester.pumpAndSettle();

    final tikTok = harness.recoveries
        .singleWhere((request) => request.clientRequestId == '$base:TIKTOK');
    expect(tikTok.videoS3Key, 'uploads/earlier-tiktok.mp4');
    expect(tikTok.mediaContentFingerprint, _trimmed(fingerprint, tikTokRange));
    expect(harness.posts, isEmpty);
    expect(harness.uploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a lost response retries only the pending part with its own file, '
      'without cutting or uploading again', (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(
        platforms: {'TIKTOK', 'FACEBOOK_REELS'},
        trims: _plan(252, {_facebook: _fbRange}));
    final fingerprint = harness.fingerprint;
    var loseFacebook = true;
    harness.onPost = (request) async {
      if (loseFacebook && request.platforms.single == 'FACEBOOK_REELS') {
        loseFacebook = false;
        throw const ApiException('Response lost', statusCode: 503);
      }
      return _accept(request);
    };
    await harness.mount(tester);
    await _confirm(tester);
    expect(_key('publish-flow-error'), findsOneWidget);
    final stored = harness.store.drafts[_draftId]!;
    expect(stored.platformSchedulePlan!.splitForTrim, isTrue);
    expect(stored.platformSchedulePlan!.submissionStarted, isTrue);
    expect(
        stored.platformSchedulePlan!.acceptedPostIds, {_tiktok: 'post-TIKTOK'});
    expect(stored.uploadedMedia!.videos, hasLength(2));
    expect(stored.channelTrimPlan!.rangeFor(_facebook), _fbRange);
    final lost = harness.posts.last;

    // Reopen the draft later: the switch stays off and nothing is cut,
    // uploaded or sent twice.
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await _reveal(tester, 'uploader-separate-schedule-switch');
    expect(
        tester.widget<SwitchListTile>(find.byKey(_switchKey)).value, isFalse);
    await _confirm(tester);
    expect(harness.segments, hasLength(1));
    expect(harness.uploads, hasLength(2));
    expect(harness.posts.map((request) => request.clientRequestId), [
      '$base:TIKTOK',
      '$base:FACEBOOK_REELS',
      '$base:FACEBOOK_REELS',
    ]);
    final retry = harness.posts.last;
    expect(retry.videoS3Key, lost.videoS3Key);
    expect(retry.mediaContentFingerprint, _trimmed(fingerprint, _fbRange));
    expect(harness.store.drafts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recovery looks each part up with its own file and never sends',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(
      platforms: {'TIKTOK', 'FACEBOOK_REELS'},
      trims: _plan(252, {_facebook: _fbRange}),
      schedule: const PlatformSchedulePlan(
        times: {_tiktok: null, _facebook: null},
        submissionStarted: true,
        splitForTrim: true,
      ),
      receipt: [
        const PublishDraftUploadedVideo(
            videoS3Key: 'uploads/earlier-whole.mp4',
            videoPreparationPolicy: tikTokVideoPreparationPolicy,
            videoDurationSeconds: 252),
        PublishDraftUploadedVideo(
            videoS3Key: 'uploads/earlier-fb.mp4',
            range: _fbRange,
            videoDurationSeconds: 89.5,
            videoMetadata: const PublishMediaMetadata(
                durationSeconds: 89.5,
                width: 1080,
                height: 1920,
                sizeBytes: 64,
                hasAudio: true,
                videoCodec: 'h264',
                audioCodec: 'aac',
                fps: 30,
                sampleRate: 48000,
                channels: 2,
                container: 'mov,mp4,m4a,3gp,3g2,mj2')),
      ],
    );
    final fingerprint = harness.fingerprint;
    harness.onRecover = (request) async =>
        request.clientRequestId == '$base:FACEBOOK_REELS'
            ? QueuedPostResult(
                id: 'found-facebook',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: 'QUEUED',
                idempotentReplay: true)
            : null;
    await harness.mount(tester);
    final recover = _key('uploader-recover-submission');
    await tester.ensureVisible(recover);
    await tester.tap(recover);
    await tester.pumpAndSettle();

    expect(harness.recoveries.map((request) => request.clientRequestId),
        ['$base:TIKTOK', '$base:FACEBOOK_REELS']);
    expect(harness.recoveries.first.videoS3Key, 'uploads/earlier-whole.mp4');
    expect(harness.recoveries.first.mediaContentFingerprint, fingerprint);
    expect(harness.recoveries.last.videoS3Key, 'uploads/earlier-fb.mp4');
    expect(harness.recoveries.last.mediaContentFingerprint,
        _trimmed(fingerprint, _fbRange));
    expect(harness.posts, isEmpty);
    expect(harness.uploads, isEmpty);
    final plan = harness.store.drafts[_draftId]!.platformSchedulePlan!;
    expect(plan.acceptedPostIds, {_facebook: 'found-facebook'});
    expect(plan.splitForTrim, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recovery of one trimmed post uses its cut under the draft id',
      (tester) async {
    final harness = await _harness(tester);
    final base = await harness.seed(
      platforms: {'FACEBOOK_REELS'},
      trims: _plan(252, {_facebook: _fbRange}),
      receipt: [
        PublishDraftUploadedVideo(
            videoS3Key: 'uploads/earlier-fb.mp4',
            range: _fbRange,
            videoDurationSeconds: 89.5),
      ],
    );
    final fingerprint = harness.fingerprint;
    await harness.mount(tester);
    final recover = _key('uploader-recover-submission');
    await tester.ensureVisible(recover);
    await tester.tap(recover);
    await tester.pumpAndSettle();

    final lookup = harness.recoveries.single;
    expect(lookup.clientRequestId, base);
    expect(lookup.platforms, ['FACEBOOK_REELS']);
    expect(lookup.videoS3Key, 'uploads/earlier-fb.mp4');
    expect(lookup.mediaContentFingerprint, _trimmed(fingerprint, _fbRange));
    expect(harness.posts, isEmpty);
    expect(harness.uploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a channel with a chosen part can be selected and confirmed; without '
      'one it stays blocked, and a new clip drops the parts', (tester) async {
    final harness = await _harness(tester);
    await harness
        .seed(platforms: {'TIKTOK'}, trims: _plan(252, {_facebook: _fbRange}));
    final replacement = File('${harness.root.path}/replacement.mp4')
      ..writeAsBytesSync(List<int>.filled(256, 4));
    harness.picks.add(PickedVideoFile(
        name: 'replacement.mp4',
        path: replacement.path,
        sizeBytes: 256,
        width: 1080,
        height: 1920,
        durationSeconds: 252));
    // A resumed draft opens on the channels step.
    await harness.mount(tester);
    expect(_key('uploader-step-platforms'), findsOneWidget);

    // Without a part a channel still ticks and unticks like any other, with
    // no trim offer on its row (owner decision 2026-12-07).
    final shorts = await _reveal(tester, 'uploader-platform-YOUTUBE_SHORTS');
    expect(_key('uploader-platform-duration-YOUTUBE_SHORTS'), findsNothing);
    await tester.tap(shorts);
    await tester.pumpAndSettle();
    expect(_key('video-trim-choice-sheet'), findsNothing);
    expect(_selected('YOUTUBE_SHORTS'), isTrue);
    await tester.tap(shorts);
    await tester.pumpAndSettle();
    expect(_key('video-trim-choice-sheet'), findsNothing);
    expect(_selected('YOUTUBE_SHORTS'), isFalse);
    final facebook = await _reveal(tester, 'uploader-platform-FACEBOOK_REELS');
    expect(tester.widget<InkWell>(facebook).onTap, isNotNull);
    expect(_key('uploader-platform-duration-FACEBOOK_REELS'), findsNothing);
    await tester.tap(facebook);
    await tester.pumpAndSettle();
    expect(_selected('FACEBOOK_REELS'), isTrue);
    // The clip step's length card lists the selected channels: Facebook's
    // part fits, and Shorts, left out, is not listed.
    await tester.tap(await _reveal(tester, 'uploader-wizard-next'));
    await tester.pumpAndSettle();
    expect(_key('uploader-step-body-0'), findsOneWidget,
        reason: _texts(tester));
    expect(
        find.descendant(
            of: await _reveal(tester, 'video-duration-FACEBOOK_REELS'),
            matching: find.textContaining('ยาวเกินไป')),
        findsNothing);
    expect(_key('video-duration-YOUTUBE_SHORTS'), findsNothing);
    // Clip, then caption, then review.
    for (var step = 0; step < 2; step++) {
      await tester.tap(await _reveal(tester, 'uploader-wizard-next'));
      await tester.pumpAndSettle();
    }
    expect(_key('uploader-step-body-3'), findsOneWidget,
        reason: _texts(tester));
    expect(_confirmButton(tester).onPressed, isNotNull);

    // A new clip: Facebook is too long again until a part is chosen for it.
    await goToUploaderStep(tester, 0);
    await tester.tap(await _reveal(tester, 'uploader-video-preview-picker'));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 2);
    await _reveal(tester, 'uploader-platform-FACEBOOK_REELS');
    expect(_selected('FACEBOOK_REELS'), isTrue);
    expect(_key('uploader-platform-duration-FACEBOOK_REELS'), findsNothing);
    // The channels' Next asks Facebook's own settings and leaves the clip's
    // length to the clip step, whose Next stays put while Facebook is too
    // long.
    await tester.tap(await _reveal(tester, 'uploader-wizard-next'));
    await tester.pumpAndSettle();
    await answerChannelSettingsSheets(tester);
    expect(_key('uploader-step-body-0'), findsOneWidget);
    expect(
        find.descendant(
            of: await _reveal(tester, 'video-duration-FACEBOOK_REELS'),
            matching: find.textContaining('ยาวเกินไป')),
        findsOneWidget);
    await tester.tap(await _reveal(tester, 'uploader-wizard-next'));
    await tester.pumpAndSettle();
    expect(_key('uploader-step-body-0'), findsOneWidget);
    expect(_key('uploader-step-body-3'), findsNothing);
    expect(harness.posts, isEmpty);
    expect(harness.uploads, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a clip set ignores parts saved with its drafts', (tester) async {
    final harness = await _harness(tester)
      ..sourceDuration = 10;
    const platforms = {'FACEBOOK_REELS'};
    const parts = ['clip-part-0', 'clip-part-1'];
    for (final id in ['clip-source', ...parts]) {
      final file = File('${harness.root.path}/$id.mp4')
        ..writeAsBytesSync(List<int>.filled(512, id.length));
      await harness.store.saveDraft(harness.request(
          id: id,
          platforms: platforms,
          file: file,
          trims: _plan(10, {
            _facebook: ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 5)
          }),
          clipGroupId: 'clip-group',
          isClipGroupSource: id == 'clip-source'));
    }
    await harness.store.saveClipGroup(
        ClipGroupDraft(
          id: 'clip-group',
          ownerUserId: _owner,
          sourceDraftId: 'clip-source',
          title: 'Clip set',
          sharedCaption: _caption,
          deliveryMode: ClipGroupDeliveryMode.immediate,
          items: [
            for (var i = 0; i < parts.length; i++)
              ClipGroupItem(
                draftId: parts[i],
                index: i,
                sourceStartSeconds: i * 10.0,
                sourceEndSeconds: (i + 1) * 10.0,
                platformApiValues: platforms,
              ),
          ],
          createdAt: _now.toUtc(),
          updatedAt: _now.toUtc(),
        ),
        expectedRevision: null);
    harness.draftId = 'clip-source';
    await harness.mount(tester);
    for (var step = 0; step < 3; step++) {
      final next = _key('uploader-wizard-next');
      if (next.evaluate().isEmpty) break;
      await tester.tap(next);
      await tester.pumpAndSettle();
    }
    expect(_key('clip-group-embedded-review'), findsOneWidget,
        reason: _texts(tester));
    await tester.tap(await _reveal(tester, 'publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(harness.segments, isEmpty);
    expect(harness.posts, hasLength(2), reason: _texts(tester));
    for (final post in harness.posts) {
      expect(post.clientRequestId, isNot(contains(':')));
      expect(post.platforms, ['FACEBOOK_REELS']);
    }
    expect(harness.uploads, hasLength(2));
    expect(tester.takeException(), isNull);
  });
}
