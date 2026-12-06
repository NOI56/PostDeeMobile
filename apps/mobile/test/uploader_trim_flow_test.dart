import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/clip_editor_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/clip_split_screen.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_submission_localizations.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Reuses video_player's existing platform fake; no native player is started.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'post_video_preview_english_test.dart' show PreviewEnglishPlatform;
import 'support/line_break_expectations.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_publish_media_identity.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'video_trim_screen_test.dart' show videoTrimTestPng;

const _owner = 'trim-flow-seller';
const _draftId = 'trim-flow-draft';
const _caption = 'คลิปยาวเลือกช่วงให้พอดี';
const _settings = PlatformPublishSettings(
  facebookPublishMode: FacebookPublishMode.pageDraft,
  youtubeTitle: 'คลิปยาว',
  youtubeMadeForKids: false,
  youtubeContainsSyntheticMedia: false,
);
const _facebook = SocialPlatform.facebookReels;
const _shorts = SocialPlatform.youtubeShorts;
const _fbAndShorts = {'FACEBOOK_REELS', 'YOUTUBE_SHORTS'};

final _now = DateTime(2026, 11, 22, 10);
final _fbRange = ChannelTrimRange.snapped(startSeconds: 0, endSeconds: 89.5);

SubscriptionStatusResult _subscription() => const SubscriptionStatusResult(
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

class _Harness {
  _Harness(this.root);

  final Directory root;
  final store = TestPublishDraftStore(ownerUserId: _owner);
  late final File video = File('${root.path}/long-clip.mp4')
    ..writeAsBytesSync(List<int>.filled(512, 3));
  double sourceDuration = 252;
  String? draftId = _draftId;
  String locale = 'th';
  double textScale = 1;

  final durations = <String, double>{};
  final uploads = <CreateUploadRequest>[];
  final segments = <ClipSegmentRequest>[];
  final posts = <CreatePostRequest>[];
  final picks = <PickedVideoFile>[];
  final frameRequests = <int>[];
  final player = PreviewEnglishPlatform()
    ..duration = const Duration(seconds: 252);

  /// The clip editor in place of the trimmer, as on phones.
  bool clipEditor = false;
  final editorRequests = <ClipEditorRequest>[];
  ClipEditorResult? Function(ClipEditorRequest request)? editorAnswer;

  double _duration(String path) => durations[path] ?? sourceDuration;

  PublishDraftSaveRequest request({
    required Set<String> platforms,
    String id = _draftId,
    ChannelTrimPlan? trims,
    PublishDraftUploadedMedia? uploadedMedia,
    File? cover,
    int coverFrameTimeMs = 0,
    File? file,
    String? clipGroupId,
    bool isClipGroupSource = false,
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
        watermarkEnabled: false,
        platformApiValues: platforms,
        platformSettings: _settings,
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

  Future<void> seed({
    Set<String> platforms = _fbAndShorts,
    ChannelTrimPlan? trims,
    List<PublishDraftUploadedVideo>? receipt,
    bool cover = false,
    int coverFrameTimeMs = 0,
  }) async {
    final coverFile = cover
        ? (File('${root.path}/cover.jpg')..writeAsBytesSync([9, 9, 9]))
        : null;
    var saveRequest = request(
        platforms: platforms,
        trims: trims,
        cover: coverFile,
        coverFrameTimeMs: coverFrameTimeMs);
    if (receipt != null) {
      saveRequest = request(
          platforms: platforms,
          trims: trims,
          cover: coverFile,
          coverFrameTimeMs: coverFrameTimeMs,
          uploadedMedia: PublishDraftUploadedMedia.fromVideos(
              mediaContentFingerprint: testPublishMediaFingerprint(saveRequest),
              videos: receipt));
    }
    await store.saveDraft(saveRequest);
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

  Future<ClipSegmentBatchResult> _segment(ClipSegmentRequest request) async {
    segments.add(request);
    final folder = Directory('${root.path}/cuts-${segments.length}')
      ..createSync();
    final parts = <ClipSegmentResult>[];
    for (final range in request.ranges) {
      final name = 'cut-${range.startSeconds}-${range.endSeconds}.mp4';
      final file = File('${folder.path}/$name')
        ..writeAsBytesSync(List<int>.filled(64 + range.index, 5));
      durations[file.path] = range.endSeconds - range.startSeconds;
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
        if (folder.existsSync()) folder.deleteSync(recursive: true);
      },
    );
  }

  Widget app() => MaterialApp(
        locale: Locale(locale),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!),
        home: Scaffold(
          body: UploaderScreen(
            draftStore: store,
            initialDraftId: draftId,
            enableRevenueCatBilling: false,
            now: () => _now,
            probePublishMedia: _probe,
            segmentClip: _segment,
            enableClipEditor: clipEditor,
            openClipEditor: (context, request) async {
              editorRequests.add(request);
              return editorAnswer?.call(request);
            },
            trimFrameSource: (file, timeMs) async {
              frameRequests.add(timeMs);
              return videoTrimTestPng;
            },
            prepareTikTokVideo: (request) async => TikTokPreparedVideoResult(
              file: request.inputFile,
              fileName: request.fileName,
              sizeBytes: request.inputFile.lengthSync(),
              width: 1080,
              height: 1920,
              durationSeconds: _duration(request.inputFile.path),
              cleanup: () async {},
            ),
            pickVideo: () async => picks.isEmpty ? null : picks.removeAt(0),
            readVideoMetadata: (path) async => VideoDimensions(
                width: 1080, height: 1920, durationSeconds: _duration(path)),
            loadSubscription: () async => _subscription(),
            loadPostQuota: () async => _subscription(),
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
              uploads.add(request);
              return UploadResult(
                  id: 'upload-${uploads.length}',
                  videoS3Key: 'uploads/flow-${uploads.length}.mp4',
                  storageProvider: 'mock');
            },
            uploadVideoFile: (upload, file) async {},
            createPost: (request) async {
              posts.add(request);
              return QueuedPostResult(
                id: 'post-${request.platforms.join('-')}',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: request.scheduledAt == null ? 'PUBLISHING' : 'QUEUED',
              );
            },
            recoverPostSubmission: (request) async => null,
          ),
        ),
      );

  Future<void> mount(WidgetTester tester) async {
    final previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = player;
    addTearDown(() => VideoPlayerPlatform.instance = previous);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }
}

Future<_Harness> _harness(WidgetTester tester,
    {Size size = const Size(430, 1000)}) async {
  final root = Directory.systemTemp.createTempSync('trim-flow-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _Harness(root);
}

Finder _key(String key) => find.byKey(ValueKey(key));

String _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((widget) => widget.data)
    .whereType<String>()
    .join(' | ');

Future<Finder> _reveal(WidgetTester tester, String key) async {
  final finder = _key(key);
  await tester.scrollUntilVisible(finder, 150, scrollable: uploaderMainScroll);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  return finder;
}

/// Taps a control inside a sheet or the trimmer, scrolling it into view.
Future<void> _tapIn(WidgetTester tester, String key) async {
  final finder = _key(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _next(WidgetTester tester) async {
  await tester.tap(await _reveal(tester, 'uploader-wizard-next'));
  await tester.pumpAndSettle();
}

bool _selected(String platform) => find
    .descendant(
      of: _key('uploader-platform-$platform'),
      matching: find.byIcon(Icons.check_circle_rounded),
    )
    .evaluate()
    .isNotEmpty;

bool _onStep(int step) =>
    _key('uploader-step-body-$step').evaluate().isNotEmpty;

String _plain(WidgetTester tester, String key) => tester
    .widget<Text>(_key(key))
    .data!
    .replaceAll('⁠', '')
    .replaceAll(' ', ' ');

/// A newly picked clip starts with fresh channel settings: fill in the
/// required Facebook and YouTube answers on the channels step.
/// Facebook's settings sheet, open: keep it a Page draft.
Future<void> _answerFacebookSheet(WidgetTester tester) async {
  await _tapIn(tester, 'uploader-facebook-page-draft');
  await _tapIn(tester, 'uploader-platform-settings-save');
}

/// YouTube's settings sheet, open: a title and the content answers.
Future<void> _answerShortsSheet(WidgetTester tester) async {
  final editTitle = _key('uploader-youtube-title-edit');
  if (editTitle.evaluate().isNotEmpty) {
    await _tapIn(tester, 'uploader-youtube-title-edit');
  }
  await tester.enterText(_key('uploader-youtube-title'), 'คลิปยาว');
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await _tapIn(tester, 'uploader-youtube-made-for-kids-no');
  await _tapIn(tester, 'uploader-youtube-synthetic-no');
  await _tapIn(tester, 'uploader-platform-settings-save');
}

ChannelTrimPlan _plan(Map<SocialPlatform, ChannelTrimRange> ranges) =>
    ChannelTrimPlan(sourceDurationSeconds: 252, ranges: ranges);

/// Starts on the clip step of the seeded draft.
Future<void> _openClipStep(WidgetTester tester, _Harness harness) async {
  await harness.mount(tester);
  await goToUploaderStep(tester, 0);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'trim-flow-token'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  group('clip step length card', () {
    testWidgets('Next opens no trim sheet and stops while a chosen channel '
        'is too long', (tester) async {
      final harness = await _harness(tester);
      await harness.seed();
      await _openClipStep(tester, harness);
      await _reveal(tester, 'video-duration-trim-to-fit');
      await _next(tester);

      expect(_key('video-trim-choice-sheet'), findsNothing);
      // Facebook and Shorts were chosen on the channels step before this
      // one, so the clip step keeps the seller until they fit.
      expect(_onStep(0), isTrue, reason: _texts(tester));
      // The message names the long-clip box's tiles as the way out.
      expect(find.textContaining('เลือก “ตัดคลิปให้พอดี”'), findsOneWidget);
      expect(find.textContaining('ด้านล่าง หรือเลือกคลิปใหม่'), findsOneWidget);
      // The channels stay chosen and too long: the clip step's card says
      // so, while their rows on the channels step say nothing about length
      // (owner decision 2026-12-07).
      expect(
          find.descendant(
              of: await _reveal(tester, 'video-duration-FACEBOOK_REELS'),
              matching: find.text('ยาวเกินไป 162 วินาที')),
          findsOneWidget);
      await goToUploaderStep(tester, 2);
      await _reveal(tester, 'uploader-platform-FACEBOOK_REELS');
      expect(_selected('FACEBOOK_REELS'), isTrue);
      expect(_key('uploader-platform-duration-FACEBOOK_REELS'), findsNothing);
      expect(_key('uploader-platform-trim-FACEBOOK_REELS'), findsNothing);
      expect(_key('uploader-platform-trim-hint-FACEBOOK_REELS'), findsNothing);
      expect(harness.segments, isEmpty);
    });

    testWidgets('the box asks about every over-length channel on the card',
        (tester) async {
      final harness = await _harness(tester);
      // The card lists the chosen channels: all four connected ones here.
      await harness.seed(platforms: const {
        'TIKTOK',
        'YOUTUBE_SHORTS',
        'INSTAGRAM_REELS',
        'FACEBOOK_REELS',
      });
      await _openClipStep(tester, harness);
      final button = await _reveal(tester, 'video-duration-trim-to-fit');
      // The long-clip box above the card holds it now.
      expect(
          find.ancestor(
              of: button,
              matching: find.byKey(const ValueKey('uploader-long-clip-actions'))),
          findsOneWidget);
      expect(find.descendant(of: button, matching: find.text('ตัดคลิปให้พอดี')),
          findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(_key('video-trim-choice-sheet'), findsOneWidget);
      expect(_key('video-trim-choice-row-FACEBOOK_REELS'), findsOneWidget);
      expect(_key('video-trim-choice-row-YOUTUBE_SHORTS'), findsOneWidget);
      expect(_key('video-trim-choice-row-TIKTOK'), findsNothing);
      expect(_key('video-trim-choice-row-INSTAGRAM_REELS'), findsNothing);
      // TikTok and Instagram keep the whole clip. Threads is not connected,
      // so the card does not list it and the sheet does not name it.
      expect(findDisplayText('TikTok · Instagram Reels ใช้คลิปเต็มได้'),
          findsOneWidget);
      expect(_key('video-trim-choice-automatic'), findsOneWidget);
      expect(_key('video-trim-choice-choose'), findsOneWidget);
      // Splitting is the box's own tile, not a link in the sheet (owner
      // decision 2026-12-07).
      expect(_key('video-trim-choice-split'), findsNothing);
      expect(_key('video-trim-choice-later'), findsNothing);
      expect(_onStep(0), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with no channel chosen it covers the same red rows',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(platforms: const {});
      await _openClipStep(tester, harness);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();

      expect(_key('video-trim-choice-row-FACEBOOK_REELS'), findsOneWidget);
      expect(_key('video-trim-choice-row-YOUTUBE_SHORTS'), findsOneWidget);
      expect(_key('video-trim-choice-row-TIKTOK'), findsNothing);
    });

    testWidgets('automatic keeps the start for each channel and stays here',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed();
      await _openClipStep(tester, harness);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      await _tapIn(tester, 'video-trim-choice-automatic');

      expect(_key('video-trim-choice-sheet'), findsNothing);
      expect(_onStep(0), isTrue, reason: _texts(tester));
      await _reveal(tester, 'video-duration-FACEBOOK_REELS');
      expect(
          find.descendant(
              of: _key('video-duration-FACEBOOK_REELS'),
              matching: find.text('ตัดเหลือ 1:29.5')),
          findsOneWidget);
      expect(_plain(tester, 'video-duration-part-YOUTUBE_SHORTS'),
          'ส่งช่วง 0:00.0–2:59.5');
      expect(_plain(tester, 'video-duration-part-FACEBOOK_REELS'),
          'ส่งช่วง 0:00.0–1:29.5');
      // Nothing is too long now, so the button is gone.
      expect(_key('video-duration-trim-to-fit'), findsNothing);
      expect(harness.segments, isEmpty);
      expect(harness.uploads, isEmpty);

      await _next(tester);
      expect(_key('video-trim-choice-sheet'), findsNothing);
      expect(_onStep(1), isTrue, reason: _texts(tester));
      // The channels step shows neither part nor length (owner decision
      // 2026-12-07); both channels stay chosen.
      await goToUploaderStep(tester, 2);
      for (final platform in ['FACEBOOK_REELS', 'YOUTUBE_SHORTS']) {
        await _reveal(tester, 'uploader-platform-$platform');
        expect(_selected(platform), isTrue, reason: platform);
        expect(_key('uploader-platform-trim-$platform'), findsNothing);
        expect(_key('uploader-platform-trim-edit-$platform'), findsNothing);
        expect(_key('uploader-platform-duration-$platform'), findsNothing);
      }
      // Review shows the part each channel is sent.
      await goToUploaderStep(tester, 3);
      expect(_onStep(3), isTrue, reason: _texts(tester));
      await _reveal(tester, 'publish-review-trim-FACEBOOK_REELS');
      expect(_plain(tester, 'publish-review-trim-FACEBOOK_REELS'),
          'ส่งช่วง 0:00.0–1:29.5 (1:29.5)');
      await _reveal(tester, 'publish-review-trim-YOUTUBE_SHORTS');
      expect(_plain(tester, 'publish-review-trim-YOUTUBE_SHORTS'),
          'ส่งช่วง 0:00.0–2:59.5 (2:59.5)');
    });

    testWidgets('choose opens the trimmer and its part is kept',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed();
      await _openClipStep(tester, harness);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      await _tapIn(tester, 'video-trim-choice-choose');

      expect(_key('video-trim-screen'), findsOneWidget);
      expect(_key('video-trim-channel-YOUTUBE_SHORTS'), findsOneWidget);
      expect(_key('video-trim-channel-FACEBOOK_REELS'), findsOneWidget);
      expect(harness.frameRequests, isNotEmpty);
      // One frame earlier on the channel shown first (Shorts).
      await _tapIn(tester, 'video-trim-end-earlier');
      await _tapIn(tester, 'video-trim-confirm');

      expect(_key('video-trim-screen'), findsNothing);
      expect(_onStep(0), isTrue, reason: _texts(tester));
      await _reveal(tester, 'video-duration-part-YOUTUBE_SHORTS');
      expect(_plain(tester, 'video-duration-part-YOUTUBE_SHORTS'),
          'ส่งช่วง 0:00.0–2:59.4');
      expect(_plain(tester, 'video-duration-part-FACEBOOK_REELS'),
          'ส่งช่วง 0:00.0–1:29.5');
    });

    testWidgets('closing the trimmer leaves no part and keeps the button',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed();
      await _openClipStep(tester, harness);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      await _tapIn(tester, 'video-trim-choice-choose');
      await _tapIn(tester, 'video-trim-close');

      expect(_key('video-trim-screen'), findsNothing);
      expect(_onStep(0), isTrue);
      await _reveal(tester, 'video-duration-FACEBOOK_REELS');
      expect(
          find.descendant(
              of: _key('video-duration-FACEBOOK_REELS'),
              matching: find.text('ยาวเกินไป 162 วินาที')),
          findsOneWidget);
      expect(_key('video-duration-part-FACEBOOK_REELS'), findsNothing);
      expect(_key('video-duration-trim-to-fit'), findsOneWidget);
    });

    testWidgets('closing the sheet changes nothing', (tester) async {
      final harness = await _harness(tester);
      await harness.seed();
      await _openClipStep(tester, harness);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      await _tapIn(tester, 'video-trim-choice-close');

      expect(_key('video-trim-choice-sheet'), findsNothing);
      expect(_onStep(0), isTrue);
      expect(_key('video-duration-trim-to-fit'), findsOneWidget);
      expect(_key('video-duration-part-FACEBOOK_REELS'), findsNothing);
    });

    testWidgets(
        'the sheet has no split link; the box beside it still opens the plan',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed();
      await _openClipStep(tester, harness);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      expect(_key('video-trim-choice-split'), findsNothing);
      await _tapIn(tester, 'video-trim-choice-close');
      final split = await _reveal(tester, 'uploader-clip-split-open');
      expect(
          find.ancestor(
              of: split,
              matching: find.byKey(const ValueKey('uploader-long-clip-actions'))),
          findsOneWidget);
      await tester.tap(split);
      await tester.pumpAndSettle();

      expect(find.byType(ClipSplitScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ClipSplitScreen), findsNothing);
      expect(_onStep(0), isTrue);
      expect(harness.segments, isEmpty);
      expect(_key('video-duration-trim-to-fit'), findsOneWidget);
    });

    testWidgets('Edit part on the card changes that channel only',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(trims: _plan({_facebook: _fbRange}));
      await _openClipStep(tester, harness);
      final edit =
          await _reveal(tester, 'video-duration-edit-trim-FACEBOOK_REELS');
      expect(tester.getSize(edit).height, greaterThanOrEqualTo(48));
      // Shorts still needs a part, so the button stays for it.
      expect(_key('video-duration-trim-to-fit'), findsOneWidget);
      await tester.tap(edit);
      await tester.pumpAndSettle();

      expect(_key('video-trim-screen'), findsOneWidget);
      // One channel: no channel chips.
      expect(_key('video-trim-channel-FACEBOOK_REELS'), findsNothing);
      await _tapIn(tester, 'video-trim-end-earlier');
      await _tapIn(tester, 'video-trim-confirm');

      expect(_onStep(0), isTrue);
      await _reveal(tester, 'video-duration-part-FACEBOOK_REELS');
      expect(_plain(tester, 'video-duration-part-FACEBOOK_REELS'),
          'ส่งช่วง 0:00.0–1:29.4');
      expect(_key('video-duration-part-YOUTUBE_SHORTS'), findsNothing);
    });

    testWidgets('no button when every channel fits the clip', (tester) async {
      final harness = await _harness(tester)
        ..sourceDuration = 60;
      await harness.seed();
      await _openClipStep(tester, harness);
      await _reveal(tester, 'video-duration-guide');
      expect(_key('video-duration-trim-to-fit'), findsNothing);
      await _next(tester);
      expect(_key('video-trim-choice-sheet'), findsNothing);
      expect(_onStep(1), isTrue);
    });

    testWidgets(
        'no button once an upload is recorded; rows still tick and the clip '
        'step still holds', (tester) async {
      final harness = await _harness(tester);
      await harness.seed(receipt: const [
        PublishDraftUploadedVideo(
            videoS3Key: 'uploads/earlier-whole.mp4',
            videoPreparationPolicy: tikTokVideoPreparationPolicy,
            videoDurationSeconds: 252),
      ]);
      await _openClipStep(tester, harness);
      await _reveal(tester, 'video-duration-guide');
      expect(_key('video-duration-trim-to-fit'), findsNothing);
      await _next(tester);
      expect(_key('video-trim-choice-sheet'), findsNothing);
      // Facebook and Shorts are chosen and still too long.
      expect(_onStep(0), isTrue);

      await goToUploaderStep(tester, 2);
      final row = await _reveal(tester, 'uploader-platform-INSTAGRAM_REELS');
      expect(tester.widget<InkWell>(row).onTap, isNotNull);
      // Shorts is too long and selected (the draft chose it): a tap removes
      // it and another chooses it again, with no trim offer (owner decision
      // 2026-12-07); the clip step keeps holding it.
      final shorts = await _reveal(tester, 'uploader-platform-YOUTUBE_SHORTS');
      await tester.tap(shorts);
      await tester.pumpAndSettle();
      expect(_selected('YOUTUBE_SHORTS'), isFalse);
      expect(tester.widget<InkWell>(shorts).onTap, isNotNull);
      expect(_key('uploader-platform-trim-hint-YOUTUBE_SHORTS'), findsNothing);
      await tester.tap(shorts);
      await tester.pumpAndSettle();
      expect(_key('video-trim-choice-sheet'), findsNothing);
      expect(_selected('YOUTUBE_SHORTS'), isTrue);
      await _next(tester);
      expect(_onStep(0), isTrue, reason: _texts(tester));
      await _next(tester);
      expect(_onStep(0), isTrue, reason: _texts(tester));
      expect(_key('video-trim-choice-sheet'), findsNothing);
      expect(harness.posts, isEmpty);
      expect(harness.uploads, isEmpty);
    });

    testWidgets('a clip set never shows the trim button or sheet',
        (tester) async {
      final harness = await _harness(tester);
      const platforms = {'FACEBOOK_REELS'};
      const parts = ['clip-part-0', 'clip-part-1'];
      for (final id in ['clip-source', ...parts]) {
        final file = File('${harness.root.path}/$id.mp4')
          ..writeAsBytesSync(List<int>.filled(512, id.length));
        if (id != 'clip-source') harness.durations[file.path] = 10;
        await harness.store.saveDraft(harness.request(
            id: id,
            platforms: platforms,
            file: file,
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
      expect(_key('video-duration-trim-to-fit'), findsNothing);
      for (var step = 0; step < 3; step++) {
        final next = _key('uploader-wizard-next');
        if (next.evaluate().isEmpty) break;
        await tester.tap(next);
        await tester.pumpAndSettle();
        expect(_key('video-trim-choice-sheet'), findsNothing);
        expect(_key('video-duration-trim-to-fit'), findsNothing);
      }
      expect(_key('clip-group-embedded-review'), findsOneWidget,
          reason: _texts(tester));
    });
  });

  group('clip step status', () {
    testWidgets('the guide and the trim note show a trimmed channel as fitting',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(trims: _plan({_facebook: _fbRange}));
      await _openClipStep(tester, harness);

      await _reveal(tester, 'uploader-duration-trimmed-FACEBOOK_REELS');
      expect(
          findDisplayText('Facebook Reels · ตัดเหลือ 1:29.5 (0:00.0–1:29.5)'),
          findsOneWidget);
      // No red length box: the length card below says Shorts is too long.
      expect(_key('uploader-duration-warning-FACEBOOK_REELS'), findsNothing);
      expect(_key('uploader-duration-warning-YOUTUBE_SHORTS'), findsNothing);
      await _reveal(tester, 'video-duration-FACEBOOK_REELS');
      expect(
          find.descendant(
              of: _key('video-duration-FACEBOOK_REELS'),
              matching: find.text('ตัดเหลือ 1:29.5')),
          findsOneWidget);
      expect(
          find.descendant(
              of: _key('video-duration-YOUTUBE_SHORTS'),
              matching: find.text('ยาวเกินไป 72 วินาที')),
          findsOneWidget);

      // Only Shorts still needs a part.
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      expect(_key('video-trim-choice-row-YOUTUBE_SHORTS'), findsOneWidget);
      expect(_key('video-trim-choice-row-FACEBOOK_REELS'), findsNothing);
    });
  });

  group('channel step rows', () {
    testWidgets(
        "a trimmed channel's row shows no part; the clip step's card edits it",
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(trims: _plan({_facebook: _fbRange}));
      await harness.mount(tester);
      await goToUploaderStep(tester, 2);

      await _reveal(tester, 'uploader-platform-FACEBOOK_REELS');
      expect(_selected('FACEBOOK_REELS'), isTrue);
      expect(_key('uploader-platform-trim-FACEBOOK_REELS'), findsNothing);
      expect(_key('uploader-platform-trim-edit-FACEBOOK_REELS'), findsNothing);
      expect(_key('uploader-platform-duration-FACEBOOK_REELS'), findsNothing);

      // The part and its "Edit part" live on the clip step's length card.
      await goToUploaderStep(tester, 0);
      await _reveal(tester, 'video-duration-part-FACEBOOK_REELS');
      expect(_plain(tester, 'video-duration-part-FACEBOOK_REELS'),
          'ส่งช่วง 0:00.0–1:29.5');
      final edit =
          await _reveal(tester, 'video-duration-edit-trim-FACEBOOK_REELS');
      expect(tester.getSize(edit).height, greaterThanOrEqualTo(48));
      await tester.tap(edit);
      await tester.pumpAndSettle();

      expect(_key('video-trim-screen'), findsOneWidget);
      // One channel: no channel chips.
      expect(_key('video-trim-channel-FACEBOOK_REELS'), findsNothing);
      await _tapIn(tester, 'video-trim-end-earlier');
      await _tapIn(tester, 'video-trim-confirm');

      await _reveal(tester, 'video-duration-part-FACEBOOK_REELS');
      expect(_plain(tester, 'video-duration-part-FACEBOOK_REELS'),
          'ส่งช่วง 0:00.0–1:29.4');
      await goToUploaderStep(tester, 2);
      await _reveal(tester, 'uploader-platform-FACEBOOK_REELS');
      expect(_selected('FACEBOOK_REELS'), isTrue);
      expect(_key('uploader-platform-trim-FACEBOOK_REELS'), findsNothing);
    });

    testWidgets(
        'an untrimmed too-long row ticks with no trim offer; the clip step '
        'trims it', (tester) async {
      final harness = await _harness(tester);
      await harness.seed(platforms: const {'TIKTOK'});
      await harness.mount(tester);
      await goToUploaderStep(tester, 2);

      for (final platform in ['FACEBOOK_REELS', 'YOUTUBE_SHORTS']) {
        final row = await _reveal(tester, 'uploader-platform-$platform');
        expect(_key('uploader-platform-duration-$platform'), findsNothing);
        expect(_key('uploader-platform-trim-hint-$platform'), findsNothing);
        expect(_selected(platform), isFalse);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(_key('video-trim-choice-sheet'), findsNothing);
        expect(_selected(platform), isTrue, reason: platform);
        expect(_key('uploader-platform-trim-$platform'), findsNothing);
      }

      // Next goes to the clip step, which holds them until they fit.
      await _next(tester);
      expect(_onStep(0), isTrue, reason: _texts(tester));
      await _next(tester);
      expect(_onStep(0), isTrue, reason: _texts(tester));
      expect(find.textContaining('ด้านล่าง หรือเลือกคลิปใหม่'), findsOneWidget);
      // Its long-clip box trims both, one with the trimmer.
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      expect(_key('video-trim-choice-row-FACEBOOK_REELS'), findsOneWidget);
      expect(_key('video-trim-choice-row-YOUTUBE_SHORTS'), findsOneWidget);
      await _tapIn(tester, 'video-trim-choice-choose');
      expect(_key('video-trim-screen'), findsOneWidget);
      await _tapIn(tester, 'video-trim-confirm');
      expect(_onStep(0), isTrue);
      await _reveal(tester, 'video-duration-part-FACEBOOK_REELS');
      expect(_plain(tester, 'video-duration-part-FACEBOOK_REELS'),
          'ส่งช่วง 0:00.0–1:29.5');
      expect(_plain(tester, 'video-duration-part-YOUTUBE_SHORTS'),
          'ส่งช่วง 0:00.0–2:59.5');
      await _next(tester);
      expect(_onStep(1), isTrue, reason: _texts(tester));
      expect(harness.posts, isEmpty);
    });

    testWidgets('a second tap on a too-long row unselects it with no sheet',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(platforms: const {'TIKTOK'});
      await harness.mount(tester);
      await goToUploaderStep(tester, 2);
      final row = await _reveal(tester, 'uploader-platform-FACEBOOK_REELS');
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(_selected('FACEBOOK_REELS'), isTrue);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(_key('video-trim-choice-sheet'), findsNothing);
      expect(_selected('FACEBOOK_REELS'), isFalse);
      expect(_key('uploader-platform-trim-FACEBOOK_REELS'), findsNothing);
    });
  });

  group('the clip editor chooses the part on phones', () {
    ClipEditorResult part(
            ClipEditorRequest request, double start, double end) =>
        ClipEditorResult(
          video: request.video,
          edited: false,
          section:
              ChannelTrimRange.snapped(startSeconds: start, endSeconds: end),
        );

    /// An edited 80 s clip from the editor, short enough for every channel.
    ClipEditorResult edited(_Harness harness, List<String> cleanups) {
      final file = File('${harness.root.path}/clip-edit.mp4')
        ..writeAsBytesSync(List<int>.filled(256, 4));
      harness.durations[file.path] = 80;
      return ClipEditorResult(
        video: PickedVideoFile(
          name: 'clip-edit.mp4',
          path: file.path,
          sizeBytes: 256,
          width: 1080,
          height: 1920,
          durationSeconds: 80,
        ),
        edited: true,
        cleanup: () async => cleanups.add('clip-edit.mp4'),
      );
    }

    testWidgets('Choose opens the editor with one part for both channels',
        (tester) async {
      final harness = await _harness(tester)
        ..clipEditor = true;
      harness.editorAnswer = (request) => part(request, 10, 80);
      await harness.seed();
      await _openClipStep(tester, harness);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      await _tapIn(tester, 'video-trim-choice-choose');

      expect(_key('video-trim-screen'), findsNothing);
      final request = harness.editorRequests.single;
      expect(request.durationSeconds, 252);
      final section = request.section!;
      expect(section.channels, ['YouTube Shorts', 'Facebook Reels']);
      // The strictest limit: Facebook Reels, less the safety margin.
      expect(section.maximumSeconds, 89.5);
      expect(section.initialRange, _fbRange);

      expect(_onStep(0), isTrue, reason: _texts(tester));
      await _reveal(tester, 'video-duration-part-YOUTUBE_SHORTS');
      expect(_plain(tester, 'video-duration-part-YOUTUBE_SHORTS'),
          'ส่งช่วง 0:10.0–1:20.0');
      expect(_plain(tester, 'video-duration-part-FACEBOOK_REELS'),
          'ส่งช่วง 0:10.0–1:20.0');
    });

    testWidgets("Edit part opens the editor on that channel's part",
        (tester) async {
      final harness = await _harness(tester)
        ..clipEditor = true;
      harness.editorAnswer = (request) => part(request, 5, 60);
      await harness.seed(trims: _plan({_facebook: _fbRange}));
      await _openClipStep(tester, harness);
      await tester.tap(
          await _reveal(tester, 'video-duration-edit-trim-FACEBOOK_REELS'));
      await tester.pumpAndSettle();

      final section = harness.editorRequests.single.section!;
      expect(section.channels, ['Facebook Reels']);
      expect(section.initialRange, _fbRange);
      await _reveal(tester, 'video-duration-part-FACEBOOK_REELS');
      expect(_plain(tester, 'video-duration-part-FACEBOOK_REELS'),
          'ส่งช่วง 0:05.0–1:00.0');
      expect(_key('video-duration-part-YOUTUBE_SHORTS'), findsNothing);
    });

    testWidgets('closing the editor leaves no part', (tester) async {
      final harness = await _harness(tester)
        ..clipEditor = true;
      await harness.seed();
      await _openClipStep(tester, harness);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      await _tapIn(tester, 'video-trim-choice-choose');

      expect(harness.editorRequests, hasLength(1));
      expect(_onStep(0), isTrue);
      expect(_key('video-duration-part-FACEBOOK_REELS'), findsNothing);
      expect(_key('video-duration-trim-to-fit'), findsOneWidget);
    });

    testWidgets('an edit beyond a part replaces the clip on every channel',
        (tester) async {
      final harness = await _harness(tester)
        ..clipEditor = true;
      final cleanups = <String>[];
      harness.editorAnswer = (_) => edited(harness, cleanups);
      await harness.seed();
      await _openClipStep(tester, harness);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      await _tapIn(tester, 'video-trim-choice-choose');

      expect(_onStep(0), isTrue, reason: _texts(tester));
      expect(find.textContaining('คลิปนี้ยาว 80 วินาที'), findsOneWidget,
          reason: _texts(tester));
      // The 80 s clip fits every channel: no parts and nothing to trim.
      expect(_key('video-duration-trim-to-fit'), findsNothing);
      expect(_key('video-duration-part-FACEBOOK_REELS'), findsNothing);
      expect(_key('video-duration-part-YOUTUBE_SHORTS'), findsNothing);
      expect(cleanups, isEmpty);
    });

    testWidgets(
        'a ticked channel whose clip the editor replaces stays ticked and fits',
        (tester) async {
      final harness = await _harness(tester)
        ..clipEditor = true;
      final cleanups = <String>[];
      harness.editorAnswer = (_) => edited(harness, cleanups);
      await harness.seed(platforms: const {'TIKTOK'});
      await harness.mount(tester);
      await goToUploaderStep(tester, 2);
      await tester
          .tap(await _reveal(tester, 'uploader-platform-FACEBOOK_REELS'));
      await tester.pumpAndSettle();
      expect(_key('video-trim-choice-sheet'), findsNothing);
      expect(_selected('FACEBOOK_REELS'), isTrue);
      expect(harness.editorRequests, isEmpty);

      // The clip step's box opens the editor for the one channel too long.
      await _next(tester);
      expect(_onStep(0), isTrue, reason: _texts(tester));
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      await _tapIn(tester, 'video-trim-choice-choose');

      expect(
          harness.editorRequests.single.section!.channels, ['Facebook Reels']);
      expect(_onStep(0), isTrue, reason: _texts(tester));
      expect(
          find.descendant(
              of: await _reveal(tester, 'video-duration-FACEBOOK_REELS'),
              matching: find.textContaining('ยาวเกินไป')),
          findsNothing);
      await goToUploaderStep(tester, 2);
      await _reveal(tester, 'uploader-platform-FACEBOOK_REELS');
      expect(_selected('FACEBOOK_REELS'), isTrue);
      expect(_key('uploader-platform-duration-FACEBOOK_REELS'), findsNothing);
      expect(_key('uploader-platform-trim-FACEBOOK_REELS'), findsNothing);
    });
  });

  group('review step', () {
    testWidgets('shows the part each trimmed channel is sent and a cover note',
        (tester) async {
      final harness = await _harness(tester);
      await harness.seed(
          trims: _plan({
            _facebook: _fbRange,
            _shorts:
                ChannelTrimRange.snapped(startSeconds: 60, endSeconds: 200),
          }),
          cover: true,
          coverFrameTimeMs: 120000);
      await harness.mount(tester);
      await goToUploaderStep(tester, 3);
      expect(_onStep(3), isTrue, reason: _texts(tester));

      await _reveal(tester, 'publish-review-trim-FACEBOOK_REELS');
      expect(_plain(tester, 'publish-review-trim-FACEBOOK_REELS'),
          'ส่งช่วง 0:00.0–1:29.5 (1:29.5)');
      expect(_plain(tester, 'publish-review-trim-cover-FACEBOOK_REELS'),
          'หน้าปกอยู่นอกช่วงที่ตัด จะใช้เฟรมที่ใกล้ที่สุดในช่วงแทน');
      await _reveal(tester, 'publish-review-trim-YOUTUBE_SHORTS');
      expect(_plain(tester, 'publish-review-trim-YOUTUBE_SHORTS'),
          'ส่งช่วง 1:00.0–3:20.0 (2:20.0)');
      // 2:00 lies inside the Shorts part.
      expect(_key('publish-review-trim-cover-YOUTUBE_SHORTS'), findsNothing);
      expect(_key('publish-review-trim-TIKTOK'), findsNothing);
    });

    testWidgets('without parts the review has no trim lines', (tester) async {
      final harness = await _harness(tester)
        ..sourceDuration = 60;
      await harness.seed();
      await harness.mount(tester);
      await goToUploaderStep(tester, 3);
      expect(_onStep(3), isTrue, reason: _texts(tester));
      expect(_key('publish-review-trim-FACEBOOK_REELS'), findsNothing);
      expect(_key('publish-review-trim-YOUTUBE_SHORTS'), findsNothing);
    });
  });

  for (final (locale, title, label, edit, sends) in const [
    (
      'en',
      'Trim video to fit',
      'Trimmed to 1:29.5 (0:00.0–1:29.5)',
      'Edit trim',
      'Sends 0:00.0–1:29.5 (1:29.5)',
    ),
    (
      'vi',
      'Cắt video cho vừa',
      'Đã cắt còn 1:29.5 (0:00.0–1:29.5)',
      'Sửa đoạn cắt',
      'Gửi đoạn 0:00.0–1:29.5 (1:29.5)',
    ),
    (
      'tl',
      'I-trim ang video para magkasya',
      'Na-trim sa 1:29.5 (0:00.0–1:29.5)',
      'I-edit ang trim',
      'Ipapadala ang 0:00.0–1:29.5 (1:29.5)',
    ),
  ]) {
    testWidgets('$locale shows the trim copy in its own language',
        (tester) async {
      final harness = await _harness(tester)
        ..locale = locale;
      await harness.seed(
          platforms: const {'FACEBOOK_REELS', 'TIKTOK'},
          trims: _plan({_facebook: _fbRange}));
      await _openClipStep(tester, harness);
      await _reveal(tester, 'uploader-duration-trimmed-FACEBOOK_REELS');
      expect(findDisplayText('Facebook Reels · $label'), findsOneWidget);
      // "Edit part" on the clip step's length card.
      final editButton =
          await _reveal(tester, 'video-duration-edit-trim-FACEBOOK_REELS');
      expect(find.descendant(of: editButton, matching: findDisplayText(edit)),
          findsOneWidget);

      // The channels step has no trim line, edit button or hint.
      await goToUploaderStep(tester, 2);
      await _reveal(tester, 'uploader-platform-YOUTUBE_SHORTS');
      for (final key in [
        'uploader-platform-trim-FACEBOOK_REELS',
        'uploader-platform-trim-edit-FACEBOOK_REELS',
        'uploader-platform-trim-hint-YOUTUBE_SHORTS',
      ]) {
        expect(_key(key), findsNothing, reason: key);
      }

      await goToUploaderStep(tester, 3);
      await _reveal(tester, 'publish-review-trim-FACEBOOK_REELS');
      expect(_plain(tester, 'publish-review-trim-FACEBOOK_REELS'), sends);

      // The trim sheet for Shorts, which has no part yet: ticked on the
      // channels step, trimmed from the clip step's long-clip box.
      await goToUploaderStep(tester, 2);
      await tester
          .tap(await _reveal(tester, 'uploader-platform-YOUTUBE_SHORTS'));
      await tester.pumpAndSettle();
      expect(_key('video-trim-choice-sheet'), findsNothing);
      await goToUploaderStep(tester, 0);
      await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
      await tester.pumpAndSettle();
      expect(_key('video-trim-choice-row-YOUTUBE_SHORTS'), findsOneWidget);
      expect(
          find.descendant(
              of: _key('video-trim-choice-sheet'),
              matching: findDisplayText(title)),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('send errors of a trimmed part are localized', (tester) async {
    const errors = {
      'ตัดคลิปไม่สำเร็จ ยังไม่ได้อัปโหลด กรุณาลองใหม่': (
        'Could not trim the video. Nothing was uploaded. Try again.',
        'Không cắt được video. Chưa có gì được tải lên. Hãy thử lại.',
        'Hindi na-trim ang video. Walang na-upload. Subukan muli.',
      ),
      'คลิปต้นฉบับเปลี่ยนแล้ว กรุณาเลือกคลิปใหม่': (
        'The original video has changed. Choose the video again.',
        'Video gốc đã thay đổi. Hãy chọn lại video.',
        'Nagbago ang orihinal na video. Piliin muli ang video.',
      ),
      'แบ่งคลิปไม่สำเร็จ กรุณาลองอีกครั้ง': (
        'Could not prepare the video. Please try again.',
        'Không chuẩn bị được video. Vui lòng thử lại.',
        'Hindi maihanda ang video. Subukan muli.',
      ),
      'ช่วงเวลาที่แบ่งคลิปไม่ถูกต้อง กรุณาเลือกใหม่': (
        'The chosen times are invalid. Choose them again.',
        'Thời điểm đã chọn không hợp lệ. Hãy chọn lại.',
        'Hindi wasto ang mga napiling oras. Piliin muli.',
      ),
      'ตรวจสอบคลิปต้นฉบับไม่สำเร็จ กรุณาเลือกคลิปใหม่': (
        'Could not check the original video. Choose the video again.',
        'Không kiểm tra được video gốc. Hãy chọn lại video.',
        'Hindi masuri ang orihinal na video. Piliin muli ang video.',
      ),
      'ไฟล์ที่แบ่งออกมาไม่สมบูรณ์ กรุณาลองอีกครั้ง': (
        'The cut video came out faulty. Please try again.',
        'Video sau khi cắt bị lỗi. Vui lòng thử lại.',
        'May sira ang nahating video. Subukan muli.',
      ),
    };
    for (final locale in ['th', 'en', 'vi', 'tl']) {
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        locale: Locale(locale),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(builder: (value) {
          context = value;
          return const SizedBox.shrink();
        }),
      ));
      await tester.pumpAndSettle();
      for (final entry in errors.entries) {
        final expected = switch (locale) {
          'th' => entry.key,
          'en' => entry.value.$1,
          'vi' => entry.value.$2,
          _ => entry.value.$3,
        };
        expect(localizePublishSubmissionMessage(context, entry.key), expected,
            reason: '$locale ${entry.key}');
      }
    }
  });

  for (final step in [0, 2, 3]) {
    testWidgets('step $step trim rows fit 360 dp at 2.0x text', (tester) async {
      final harness = await _harness(tester, size: const Size(360, 800))
        ..textScale = 2;
      // No cover: the cover capability notice overflows at this size on
      // its own (cover_editor_screen.dart), unrelated to trimming.
      // On the clip step Shorts is chosen without a part, so the length
      // card offers to trim it.
      await harness.seed(
          platforms:
              step == 0 ? _fbAndShorts : const {'FACEBOOK_REELS', 'TIKTOK'},
          trims: _plan({_facebook: _fbRange}));
      await harness.mount(tester);
      await goToUploaderStep(tester, step);
      expect(tester.takeException(), isNull);
      final keys = switch (step) {
        // In screen order: the long-clip box sits above the length card.
        0 => [
            'uploader-duration-trimmed-FACEBOOK_REELS',
            'video-duration-trim-to-fit',
            'video-duration-FACEBOOK_REELS',
            'video-duration-YOUTUBE_SHORTS',
            'video-duration-edit-trim-FACEBOOK_REELS',
          ],
        // The channels step has no trim rows (owner decision 2026-12-07):
        // the trimmed and the too-long channel rows themselves.
        2 => [
            'uploader-platform-FACEBOOK_REELS',
            'uploader-platform-YOUTUBE_SHORTS',
          ],
        _ => ['publish-review-trim-FACEBOOK_REELS'],
      };
      for (final key in keys) {
        await _reveal(tester, key);
        expect(tester.takeException(), isNull, reason: key);
      }
      if (step == 2) {
        for (final key in [
          'uploader-platform-trim-FACEBOOK_REELS',
          'uploader-platform-trim-edit-FACEBOOK_REELS',
          'uploader-platform-trim-hint-YOUTUBE_SHORTS',
        ]) {
          expect(_key(key), findsNothing, reason: key);
        }
      }
      if (step == 0) {
        // The trim sheet at the same size. The box is above the rows just
        // revealed, so scroll back up to it.
        await tester.scrollUntilVisible(_key('video-duration-trim-to-fit'), -150,
            scrollable: uploaderMainScroll);
        await _tapIn(tester, 'video-duration-trim-to-fit');
        expect(_key('video-trim-choice-sheet'), findsOneWidget,
            reason: _texts(tester));
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets(
      'end to end: pick, trim automatically, confirm, two cut posts are sent',
      (tester) async {
    final harness = await _harness(tester);
    await harness.seed();
    final replacement = File('${harness.root.path}/replacement.mp4')
      ..writeAsBytesSync(List<int>.filled(256, 4));
    harness.picks.add(PickedVideoFile(
        name: 'replacement.mp4',
        path: replacement.path,
        sizeBytes: 256,
        width: 1080,
        height: 1920,
        durationSeconds: 252));
    await harness.mount(tester);
    // Channels come first; the draft chose Facebook and Shorts.
    expect(_onStep(2), isTrue, reason: _texts(tester));
    await _next(tester);
    expect(_onStep(0), isTrue, reason: _texts(tester));
    await tester.tap(await _reveal(tester, 'uploader-video-preview-picker'));
    await tester.pumpAndSettle();

    await tester.tap(await _reveal(tester, 'video-duration-trim-to-fit'));
    await tester.pumpAndSettle();
    expect(_key('video-trim-choice-sheet'), findsOneWidget);
    await _tapIn(tester, 'video-trim-choice-automatic');
    expect(_onStep(0), isTrue, reason: _texts(tester));
    await _next(tester);
    expect(_onStep(1), isTrue, reason: _texts(tester));
    // The new clip started fresh channel settings, so entering review asks
    // for them where the seller is, one channel after the other, then goes
    // on to review.
    await _next(tester);
    expect(_onStep(1), isTrue, reason: _texts(tester));
    expect(_key('uploader-facebook-page-draft'), findsOneWidget);
    await _answerFacebookSheet(tester);
    expect(_onStep(1), isTrue, reason: _texts(tester));
    expect(_key('uploader-youtube-made-for-kids-no'), findsOneWidget);
    await _answerShortsSheet(tester);
    expect(_onStep(3), isTrue, reason: _texts(tester));
    expect(_plain(tester, 'publish-review-trim-FACEBOOK_REELS'),
        'ส่งช่วง 0:00.0–1:29.5 (1:29.5)');
    await tester.tap(await _reveal(tester, 'publish-review-confirm'));
    await tester.pumpAndSettle();

    expect(harness.segments, hasLength(1), reason: _texts(tester));
    final cut = harness.segments.single;
    expect(cut.inputFile.path, replacement.path);
    expect({
      for (final range in cut.ranges) (range.startSeconds, range.endSeconds)
    }, {
      (0.0, 89.5),
      (0.0, 179.5),
    });
    expect(harness.posts, hasLength(2), reason: _texts(tester));
    expect(harness.posts.map((post) => post.platforms.single).toSet(),
        _fbAndShorts);
    expect(harness.posts.map((post) => post.videoS3Key).toSet(), hasLength(2));
    expect(tester.takeException(), isNull);
  });
}
