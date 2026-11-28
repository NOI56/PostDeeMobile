import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/platform/postdee_screen_awake.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:postdee_mobile/features/uploader/watermark_video_processor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

// "Try again" after a failed upload sends the files the failed attempt
// already prepared instead of preparing them from the start.

const _owner = 'retry-seller';
const _draftId = 'retry-draft';
const _settings = PlatformPublishSettings(
  facebookPublishMode: FacebookPublishMode.pageDraft,
  youtubeTitle: 'คลิปลองใหม่',
  youtubeMadeForKids: false,
  youtubeContainsSyntheticMedia: false,
);
final _now = DateTime(2026, 11, 28, 10);
final _fbRange = ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 89.5);

const _subscription = SubscriptionStatusResult(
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

/// Like the file store, every save writes a fresh copy of the clip, so its
/// modified time changes with every send while its content does not.
class _RecopyingStore extends TestPublishDraftStore {
  _RecopyingStore() : super(ownerUserId: _owner);

  int copies = 0;

  @override
  Future<PublishDraft> saveDraft(PublishDraftSaveRequest request) async {
    final video = request.videoFile;
    if (video.existsSync()) {
      video.writeAsBytesSync(video.readAsBytesSync(), flush: true);
      video.setLastModifiedSync(
          DateTime(2026, 11, 28).add(Duration(minutes: ++copies)));
    }
    return super.saveDraft(request);
  }
}

class _Harness {
  _Harness(this.root);

  final Directory root;
  final store = _RecopyingStore();
  late final File video = File('${root.path}/clip.mp4')
    ..writeAsBytesSync(List<int>.filled(512, 3));
  double sourceDuration = 30;

  /// Upload calls that fail (with a retryable server error) before one works.
  int failUploads = 0;

  /// Holds every upload open until completed.
  Completer<void>? uploadGate;

  /// Each TikTok preparation (not a remux), with how many files an earlier
  /// call made were still on the phone when it started.
  final prepares = <({String input, int earlierFilesLeft})>[];
  final watermarks = <String>[];
  final cuts = <ClipSegmentRequest>[];
  int cutCleanups = 0;

  /// Every file the fakes made.
  final made = <File>[];

  /// The file of every upload call, in order.
  final sent = <String>[];
  final posts = <CreatePostRequest>[];
  final durations = <String, double>{};

  double _duration(String path) => durations[path] ?? sourceDuration;
  int get _filesLeft => made.where((file) => file.existsSync()).length;
  List<File> get madeLeft => made.where((file) => file.existsSync()).toList();

  Future<void> seed({
    required Set<String> platforms,
    ChannelTrimPlan? trims,
    bool watermarkEnabled = false,
  }) async {
    await store.saveDraft(PublishDraftSaveRequest(
      id: _draftId,
      createdAt: _now.toUtc(),
      updatedAt: _now.toUtc(),
      videoFile: video,
      videoName: 'clip.mp4',
      videoSizeBytes: 512,
      videoWidth: 1080,
      videoHeight: 1920,
      caption: 'ลองส่งใหม่ไม่ต้องเตรียมวิดีโอซ้ำ',
      aiGuidance: '',
      watermarkEnabled: watermarkEnabled,
      platformApiValues: platforms,
      platformSettings: _settings,
      channelTrimPlan: trims,
    ));
    store.savedRequests.clear();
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

  File _make(String name, File from) {
    final file = File('${root.path}/$name')
      ..writeAsBytesSync(from.readAsBytesSync());
    durations[file.path] = _duration(from.path);
    made.add(file);
    return file;
  }

  Future<TikTokPreparedVideoResult> _prepare(
      TikTokVideoPreparationRequest request) async {
    if (request.remuxOnly) {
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
    prepares.add((input: request.inputFile.path, earlierFilesLeft: _filesLeft));
    final output = _make('tiktok-${prepares.length}.mp4', request.inputFile);
    return TikTokPreparedVideoResult(
      file: output,
      fileName: 'tiktok-${request.fileName}',
      sizeBytes: output.lengthSync(),
      width: 1080,
      height: 1920,
      durationSeconds: _duration(output.path),
      cleanup: () async {
        if (output.existsSync()) output.deleteSync();
      },
    );
  }

  Future<WatermarkedVideoResult> _watermark(
      WatermarkVideoRequest request) async {
    watermarks.add(request.inputFile.path);
    final output =
        _make('watermarked-${watermarks.length}.mp4', request.inputFile);
    return WatermarkedVideoResult(
      file: output,
      fileName: 'watermarked.mp4',
      sizeBytes: output.lengthSync(),
      cleanup: () async {
        if (output.existsSync()) output.deleteSync();
      },
    );
  }

  Future<ClipSegmentBatchResult> _segment(ClipSegmentRequest request) async {
    cuts.add(request);
    final folder = Directory('${root.path}/cuts-${cuts.length}')..createSync();
    final parts = <ClipSegmentResult>[];
    for (final range in request.ranges) {
      final name = 'cut-${range.startSeconds}-${range.endSeconds}.mp4';
      final file = File('${folder.path}/$name')
        ..writeAsBytesSync(List<int>.filled(64 + range.index, 5));
      durations[file.path] = range.durationSeconds;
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

  Widget app() => MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            draftStore: store,
            initialDraftId: _draftId,
            enableRevenueCatBilling: false,
            now: () => _now,
            probePublishMedia: _probe,
            prepareTikTokVideo: _prepare,
            watermarkVideo: _watermark,
            segmentClip: _segment,
            readVideoMetadata: (path) async => VideoDimensions(
                width: 1080, height: 1920, durationSeconds: _duration(path)),
            loadSubscription: () async => _subscription,
            loadPostQuota: () async => _subscription,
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
            createUpload: (request) async => UploadResult(
                id: 'upload-${sent.length + 1}',
                videoS3Key: 'uploads/retry-${sent.length + 1}.mp4',
                storageProvider: 'mock'),
            uploadVideoFile: (upload, file) async {
              expect(file.existsSync(), isTrue);
              sent.add(file.path);
              await uploadGate?.future;
              if (failUploads > 0) {
                failUploads--;
                throw const ApiException('upload failed',
                    statusCode: HttpStatus.internalServerError);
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
  final root = Directory.systemTemp.createTempSync('publish-retry-reuse-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _Harness(root);
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _confirm(WidgetTester tester) async {
  await goToUploaderStep(tester, 3);
  await tester.pumpAndSettle();
  await tester.tap(_key('publish-review-confirm'));
  await tester.pumpAndSettle();
}

Future<void> _retry(WidgetTester tester) async {
  expect(_key('publish-flow-retry'), findsOneWidget);
  await tester.tap(_key('publish-flow-retry'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final previousSetter = PostDeeScreenAwake.setter;
    PostDeeScreenAwake.resetHoldsForTest();
    PostDeeScreenAwake.setter = (_) async {};
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'retry-token'));
    addTearDown(() {
      PostDeeScreenAwake.setter = previousSetter;
      PostDeeScreenAwake.resetHoldsForTest();
      previous.isSignedIn ? sessions.signIn(previous) : sessions.clear();
    });
  });

  testWidgets(
      'a retry after a failed upload sends the same TikTok file without '
      'preparing it again, then deletes it once the post is sent',
      (tester) async {
    final harness = await _harness(tester)..failUploads = 1;
    await harness.seed(platforms: {'TIKTOK', 'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.prepares, hasLength(1));
    expect(harness.posts, isEmpty);
    final firstAttempt = List.of(harness.sent);
    expect(firstAttempt, isNotEmpty);
    // The prepared file waits on the phone for "Try again".
    expect(harness.madeLeft, hasLength(1));
    expect(PostDeeScreenAwake.activeHolds, 0);

    await _retry(tester);

    expect(harness.prepares, hasLength(1),
        reason: 'The retry must not prepare the video again');
    // Both sends saved the draft, each with a fresh copy of the clip.
    expect(harness.store.copies, greaterThanOrEqualTo(3));
    expect(harness.sent.skip(firstAttempt.length).first, firstAttempt.first);
    expect(harness.posts, hasLength(1));
    expect(_key('publish-flow-done'), findsOneWidget);
    expect(harness.madeLeft, isEmpty,
        reason: 'A sent post leaves no prepared file behind');
    expect(PostDeeScreenAwake.activeHolds, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a retry sends the watermarked copy again without a second watermark',
      (tester) async {
    final harness = await _harness(tester)..failUploads = 1;
    await harness.seed(
        platforms: {'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'},
        watermarkEnabled: true);
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.watermarks, [harness.video.path]);
    final watermarked = harness.made.single;
    expect(harness.sent, [watermarked.path]);
    expect(watermarked.existsSync(), isTrue);

    await _retry(tester);

    expect(harness.watermarks, hasLength(1));
    expect(harness.sent, [watermarked.path, watermarked.path]);
    expect(harness.posts, hasLength(1));
    expect(watermarked.existsSync(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a changed channel choice prepares again after deleting the kept file',
      (tester) async {
    final harness = await _harness(tester)..failUploads = 1;
    await harness.seed(platforms: {'TIKTOK', 'YOUTUBE_SHORTS'});
    await harness.mount(tester);
    await _confirm(tester);
    expect(harness.prepares, hasLength(1));
    expect(harness.madeLeft, hasLength(1));

    await tester.tap(_key('publish-flow-back-after-error'));
    await tester.pumpAndSettle();
    // The composer explains the failed upload first.
    await tester.tap(find.text('กลับไปตรวจสอบ'));
    await tester.pumpAndSettle();
    expect(harness.madeLeft, hasLength(1),
        reason: 'Going back to the form keeps the file for a retry');
    await goToUploaderStep(tester, 2);
    final youtube = _key('uploader-platform-YOUTUBE_SHORTS');
    await tester.scrollUntilVisible(youtube, 150,
        scrollable: uploaderMainScroll);
    await tester.ensureVisible(youtube);
    await tester.pumpAndSettle();
    await tester.tap(youtube);
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(harness.prepares, hasLength(2));
    expect(harness.prepares.last.earlierFilesLeft, 0,
        reason: 'The kept file is deleted before anything new is made');
    expect(harness.posts.single.platforms, ['TIKTOK']);
    expect(harness.madeLeft, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a cancel during the upload keeps no file and releases the screen',
      (tester) async {
    final harness = await _harness(tester)..uploadGate = Completer<void>();
    await harness.seed(platforms: {'TIKTOK'});
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    await tester.tap(_key('publish-review-confirm'));
    await tester.pump();
    for (var i = 0; i < 40 && harness.sent.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(harness.sent, hasLength(1));
    expect(PostDeeScreenAwake.activeHolds, 1);

    // Let the publishing screen finish opening, then confirm Cancel.
    await tester.pump(const Duration(milliseconds: 600));
    final sheet = find.byKey(const ValueKey('postdee-system-status-sheet'));
    final cancel = _key('publish-flow-cancel');
    await tester.ensureVisible(cancel);
    await tester.pump();
    await tester.tap(cancel);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester
        .tap(find.descendant(of: sheet, matching: find.text('ยกเลิกการส่ง')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    harness.uploadGate!.complete();
    await tester.pumpAndSettle();

    expect(harness.posts, isEmpty);
    expect(find.text('ยกเลิกการส่งแล้ว ฉบับร่างยังอยู่ในเครื่อง'), findsOneWidget);
    expect(harness.madeLeft, isEmpty);
    expect(PostDeeScreenAwake.activeHolds, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the composer deletes the kept files', (tester) async {
    final harness = await _harness(tester)..failUploads = 1;
    await harness.seed(platforms: {'TIKTOK'});
    await harness.mount(tester);
    await _confirm(tester);
    expect(harness.madeLeft, hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    expect(harness.madeLeft, isEmpty);
    expect(harness.video.existsSync(), isTrue,
        reason: "The seller's own clip is never deleted");
    expect(tester.takeException(), isNull);
  });

  testWidgets('another account signing in deletes the kept files',
      (tester) async {
    final harness = await _harness(tester)..failUploads = 1;
    await harness.seed(platforms: {'TIKTOK'});
    await harness.mount(tester);
    await _confirm(tester);
    expect(harness.madeLeft, hasLength(1));

    PostDeeAuthSessionStore.instance.signIn(
        AuthSession.authenticated(userId: 'other-seller', idToken: 'b'));
    await tester.pumpAndSettle();

    expect(harness.madeLeft, isEmpty);
    expect(harness.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a trimmed channel retry sends its cut again without cutting again',
      (tester) async {
    final harness = await _harness(tester)
      ..sourceDuration = 252
      ..failUploads = 1;
    await harness.seed(
        platforms: {'FACEBOOK_REELS'},
        trims: ChannelTrimPlan(
            sourceDurationSeconds: 252,
            ranges: {SocialPlatform.facebookReels: _fbRange}));
    await harness.mount(tester);
    await _confirm(tester);

    expect(harness.cuts, hasLength(1));
    final cut = harness.sent.single;
    expect(cut, contains('cut-0.0-89.5'));
    expect(File(cut).existsSync(), isTrue);
    expect(harness.cutCleanups, 0);

    await _retry(tester);

    expect(harness.cuts, hasLength(1),
        reason: 'The retry must not cut the clip again');
    expect(harness.sent, [cut, cut]);
    expect(harness.posts.single.platforms, ['FACEBOOK_REELS']);
    expect(harness.cutCleanups, 1);
    expect(File(cut).existsSync(), isFalse);
    expect(tester.takeException(), isNull);
  });
}
