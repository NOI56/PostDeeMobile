import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/shared/postdee_notice.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/publish_media_probe.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/channel_ready_test_actions.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_keep_post_test_actions.dart';
import 'support/uploader_wizard_test_navigation.dart';

void main() {
  late Directory directory;
  late File video;
  late TestPublishDraftStore store;
  late AuthSession previous;
  late List<CreatePostRequest> posts;
  late List<String> effects;
  var checks = 0;
  const subscription = SubscriptionStatusResult(
      userId: 'test-user',
      plan: 'PRO',
      status: 'ACTIVE',
      phoneVerified: true,
      canSchedule: true,
      requiresPhoneVerification: false,
      canUseAiCaptions: true,
      canUseAnalytics: true);
  const validMedia = PublishMediaMetadata(
      durationSeconds: 10,
      width: 720,
      height: 1280,
      sizeBytes: 3,
      hasVideo: true,
      hasAudio: true,
      videoCodec: 'h264',
      audioCodec: 'aac',
      fps: 30,
      sampleRate: 48000,
      channels: 2,
      container: 'mp4');

  List<SocialPublishingConnectionReadiness> readiness(
          {SocialPublishingState state = SocialPublishingState.connected,
          String? revision}) =>
      [
        SocialPublishingConnectionReadiness(
            platform: 'YOUTUBE_SHORTS',
            connectionId: 'youtube-local',
            connectionRevision: revision,
            state: state)
      ];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'test-user'));
    directory = Directory.systemTemp.createTempSync('platform-preflight-');
    video = File('${directory.path}/video.mp4')..writeAsBytesSync([1, 2, 3]);
    store = TestPublishDraftStore();
    posts = [];
    effects = [];
    checks = 0;
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.signIn(previous);
    directory.deleteSync(recursive: true);
  });

  // A TikTok account that posts directly and lets the seller pick who can
  // view: choosing it asks only that (owner decision 2026-12-17), and the
  // question closed unanswered is the one answer a chosen channel can still
  // miss, so review opens its settings.
  final tikTokRevision = 'a' * 64;
  final tikTokOptions = TikTokPublishingOptionsResult(
    connectionId: 'tiktok-local',
    creatorInfoRevision: tikTokRevision,
    creatorInfo: const TikTokCreatorInfo(
      creatorAvatarUrl: '',
      creatorUsername: 'shop',
      creatorNickname: 'ร้าน TikTok',
      privacyLevelOptions: [TikTokPrivacyLevel.selfOnly],
      commentDisabled: false,
      duetDisabled: false,
      stitchDisabled: false,
      maxVideoPostDurationSec: 600,
    ),
  );

  Widget app(
          {PublishMediaMetadata media = validMedia,
          Future<List<SocialPublishingConnectionReadiness>> Function()?
              loadReadiness,
          String? connectionRevision,
          String? initialDraftId,
          PublishMediaProbe? probe,
          UploaderPostRecovery? recoverPostSubmission,
           ValueChanged<String>? onViewPost,
           GlobalKey<NavigatorState>? navigatorKey,
          UploaderPostCreator? createPost,
          bool tikTok = false}) =>
      MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
              body: UploaderScreen(
        draftStore: store,
        initialDraftId: initialDraftId,
        initialVideoPath: initialDraftId == null ? video.path : null,
        initialVideoName: 'video.mp4',
        initialVideoSizeBytes: 3,
        initialVideoWidth: 720,
        initialVideoHeight: 1280,
        loadSubscription: () async => subscription,
        recoverPostSubmission: recoverPostSubmission,
         onViewPost: onViewPost,
        loadSocialConnections: () async => [
          SocialConnectionResult(
              platform: 'YOUTUBE_SHORTS',
              connected: true,
              connectionRevision: connectionRevision,
              connectionId: 'youtube-local',
              displayName: 'ร้านทดสอบ'),
          if (tikTok)
            SocialConnectionResult(
                platform: 'TIKTOK',
                connected: true,
                directPostEnabled: true,
                connectionId: 'tiktok-local',
                connectionRevision: tikTokRevision,
                externalAccountId: 'tiktok-shop',
                displayName: 'ร้าน TikTok'),
        ],
        loadSocialPublishingReadiness: () async {
          checks++;
          return [
            ...await (loadReadiness?.call() ?? Future.value(readiness())),
            if (tikTok)
              SocialPublishingConnectionReadiness(
                  platform: 'TIKTOK',
                  connectionId: 'tiktok-local',
                  connectionRevision: tikTokRevision,
                  state: SocialPublishingState.connected),
          ];
        },
        loadTikTokPublishingOptions: tikTok ? () async => tikTokOptions : null,
        loadTikTokDurationOptions: tikTok ? () async => tikTokOptions : null,
        probePublishMedia: probe ??
            (_) async {
              effects.add('probe');
              return media;
            },
        checkPublishingReadiness: () async {},
        createUpload: (_) async {
          effects.add('upload');
          return const UploadResult(
              id: 'upload',
              videoS3Key: 'uploads/video.mp4',
              storageProvider: 'mock');
        },
        uploadVideoFile: (_, __) async {
          effects.add('file');
        },
        createPost: createPost ??
            (request) async {
              posts.add(request);
              effects.add('post');
              return QueuedPostResult(
                  id: 'post',
                  status: 'QUEUED',
                  videoS3Key: request.videoS3Key,
                  platforms: request.platforms);
            },
      )));

  Future<void> openSettings(WidgetTester tester,
      {String caption = 'คลิปสินค้า'}) async {
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    final captionField = find.byKey(const ValueKey('uploader-caption-field'));
    await tester.scrollUntilVisible(captionField, 120,
        scrollable: uploaderMainScroll);
    await tester.pumpAndSettle();
    await tester.enterText(captionField, caption);
    await goToUploaderStep(tester, 2);
    final channel =
        find.byKey(const ValueKey('uploader-platform-YOUTUBE_SHORTS'));
    await tester.scrollUntilVisible(channel, 120,
        scrollable: uploaderMainScroll);
    await tester.pumpAndSettle();
    await tester.tap(channel);
    await tester.pumpAndSettle();
    final settings =
        find.byKey(const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'));
    await tester.scrollUntilVisible(settings, 120,
        scrollable: uploaderMainScroll);
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
  }

  /// Writes the caption, then chooses TikTok and closes its "who can view"
  /// question unanswered, so TikTok still misses that answer.
  Future<void> chooseTikTokUnanswered(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    final captionField = find.byKey(const ValueKey('uploader-caption-field'));
    await tester.scrollUntilVisible(captionField, 120,
        scrollable: uploaderMainScroll);
    await tester.pumpAndSettle();
    await tester.enterText(captionField, 'คลิปสินค้า');
    await goToUploaderStep(tester, 2);
    final channel = find.byKey(const ValueKey('uploader-platform-TIKTOK'));
    await tester.scrollUntilVisible(channel, 120,
        scrollable: uploaderMainScroll);
    await tester.pumpAndSettle();
    await tester.tap(channel);
    await tester.pumpAndSettle();
    expect(tikTokAudienceQuestion, findsOneWidget);
    await closeTikTokAudienceQuestion(tester);
  }

  Future<void> finishSettings(WidgetTester tester) async {
    for (final key in [
      'uploader-youtube-made-for-kids-no',
      'uploader-youtube-synthetic-no',
    ]) {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await tester
        .tap(find.byKey(const ValueKey('uploader-platform-settings-save')));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    await goToUploaderStep(tester, 3);
    final button = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Future<void> attemptReview(WidgetTester tester) async {
    final progress = find.byKey(const ValueKey('uploader-progress-3'));
    await tester.ensureVisible(progress);
    await tester.pumpAndSettle();
    await tester.tap(progress);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'YouTube suggests title and answers its two questions "no", with no '
      'certification tick', (tester) async {
    await tester.pumpWidget(app());
    await openSettings(tester,
        caption: '  ชื่อ <สินค้า> ใหม่\nรายละเอียดเพิ่มเติม');
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('uploader-youtube-title-preview')))
            .data,
        'ชื่อ สินค้า ใหม่');
    // There is no certification tick to accept for the member.
    expect(find.byKey(const ValueKey('uploader-youtube-guidelines-certified')),
        findsNothing);
    // YouTube was set up when chosen (owner decision 2026-12-17): not made
    // for kids and no realistic AI content, which the member may change.
    bool answered(String key) => find
        .descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byIcon(Icons.radio_button_checked_rounded))
        .evaluate()
        .isNotEmpty;
    expect(answered('uploader-youtube-made-for-kids-no'), isTrue);
    expect(answered('uploader-youtube-made-for-kids-yes'), isFalse);
    expect(answered('uploader-youtube-synthetic-no'), isTrue);
    expect(answered('uploader-youtube-synthetic-yes'), isFalse);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('uploader-platform-settings-save')))
            .onPressed,
        isNotNull);
  });

  testWidgets('a caption exceeding the YouTube byte limit never uploads',
      (tester) async {
    await tester.pumpWidget(app());
    await openSettings(tester, caption: 'ก' * 1700);
    await finishSettings(tester);
    await attemptReview(tester);
    expect(find.byKey(const ValueKey('uploader-step-caption')), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
    expect(
        find.textContaining('แคปชั่นยาวเกินที่ YouTube รับได้'), findsWidgets);
  });

  testWidgets('caption overflow stays visible without counters and never opens progress',
      (tester) async {
    await tester.pumpWidget(app());
    await openSettings(tester, caption: 'ก' * 1700);
    await finishSettings(tester);
    await goToUploaderStep(tester, 1);
    expect(find.byKey(const ValueKey('uploader-caption-limits')), findsNothing);
    expect(find.textContaining('5,100 / 5,000 ไบต์'), findsNothing);
    expect(
        find.textContaining('แคปชั่นยาวเกินที่ YouTube รับได้'), findsWidgets);
    await attemptReview(tester);
    expect(find.byKey(const ValueKey('uploader-step-caption')), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(find.byKey(const ValueKey('publish-flow-posting')), findsNothing);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
  });

  testWidgets('invalid channel settings reveal an accessible inline action',
      (tester) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(tikTok: true));
    // YouTube is set up when chosen (owner decision 2026-12-17); TikTok's
    // "who can view", left unanswered, is what is still missing.
    await chooseTikTokUnanswered(tester);
    // Channel settings are checked on the way into review, here from the
    // caption step's Next at the bottom of the step: the settings open in
    // place, and closed unsaved, the seller is taken back to the channels
    // step with the setting in view.
    await goToUploaderStep(tester, 1);
    final scroll = tester.state<ScrollableState>(uploaderMainScroll);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('uploader-platform-settings-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-step-body-2')), findsOneWidget);
    final validation =
        find.byKey(const ValueKey('uploader-platform-validation-TIKTOK'));
    expect(validation.hitTestable(), findsOneWidget);
    expect(tester.widget<Semantics>(validation).properties.liveRegion, isTrue);
    expect(find.text('เลือกผู้ที่สามารถดูวิดีโอ TikTok'), findsOneWidget);
    final edit = find.byKey(const ValueKey('uploader-platform-settings-TIKTOK'));
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsOneWidget);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
  });

  testWidgets('review explains keeping the app open before confirming',
      (tester) async {
    await tester.pumpWidget(app());
    await openSettings(tester);
    await finishSettings(tester);
    await goToUploaderStep(tester, 3);
    expect(find.byKey(const ValueKey('uploader-send-foreground-notice')),
        findsOneWidget);
    // Informational, not an error: a quiet line instead of a tinted box.
    expect(
        tester
            .widget<PostDeeNotice>(
                find.byKey(const ValueKey('uploader-send-foreground-notice')))
            .subtle,
        isTrue);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
  });

  for (final status in ['FAILED', 'PARTIAL_PUBLISHED']) {
    testWidgets('actual uploader $status views original and Back never resubmits',
        (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      final opened = <String>[];
      await tester.pumpWidget(app(
          navigatorKey: navigator,
          onViewPost: (id) {
            opened.add(id);
            navigator.currentState!.push(MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('รายละเอียดรายการเดิม')),
                    body: Text('original: $id'))));
          },
          createPost: (request) async {
            posts.add(request);
            return QueuedPostResult(id: 'original-$status', status: status,
                videoS3Key: request.videoS3Key, platforms: request.platforms,
                idempotentReplay: true);
          }));
      await openSettings(tester);
      await finishSettings(tester);
      await submit(tester);
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      final requestId = posts.single.clientRequestId;
      if (status == 'FAILED') {
        expect(find.text('ส่งไม่สำเร็จ'), findsOneWidget);
        expect(store.drafts.values.single.submissionRequestId, requestId);
        expect(store.drafts.values.single.uploadedMedia, isNotNull);
      } else {
        expect(find.text('ส่งสำเร็จบางช่องทาง'), findsOneWidget);
        expect(store.drafts, isEmpty);
      }
      final detail = find.byKey(const ValueKey('publish-flow-view-post'));
      await tester.ensureVisible(detail);
      await tester.tap(detail);
      await tester.pumpAndSettle();
      expect(opened, ['original-$status']);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-done')), findsOneWidget);
      expect(posts, hasLength(1));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('publish-flow-done')), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(
          const ValueKey('publish-review-confirm'))).onPressed, isNull);
      await goToUploaderStep(tester, 1);
      final captionField = find.byKey(const ValueKey('uploader-caption-field'));
      await tester.scrollUntilVisible(captionField, 120,
          scrollable: uploaderMainScroll);
      expect(tester.widget<TextField>(captionField).controller!.text,
          status == 'FAILED' ? 'คลิปสินค้า' : '');
      expect(posts, hasLength(1));
      expect(effects.where((effect) => effect == 'upload'), hasLength(1));
    });
  }

  testWidgets('a 181 second YouTube clip stops before remote upload',
      (tester) async {
    await tester.pumpWidget(app(
        media: const PublishMediaMetadata(
            durationSeconds: 181,
            width: 720,
            height: 1280,
            sizeBytes: 3,
            hasVideo: true,
            videoCodec: 'h264',
            fps: 30,
            container: 'mp4')));
    await openSettings(tester);
    await finishSettings(tester);
    await submit(tester);
    expect(posts, isEmpty);
    expect(effects, ['probe']);
    expect(find.textContaining('3 นาที'), findsWidgets);
    expect(store.drafts, isNotEmpty);
  });

  testWidgets(
      'new reconnect requirement stops before media and preserves draft',
      (tester) async {
    await tester.pumpWidget(app(
        loadReadiness: () async => readiness(
            state: checks >= 2
                ? SocialPublishingState.reconnectRequired
                : SocialPublishingState.connected)));
    await openSettings(tester);
    await finishSettings(tester);
    await submit(tester);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
    expect(find.textContaining('เชื่อม'), findsWidgets);
    expect(store.drafts, isNotEmpty);
  });

  testWidgets('relink during upload blocks POST and keeps upload receipt',
      (tester) async {
    await tester.pumpWidget(app(
        loadReadiness: () async =>
            readiness(revision: (checks >= 3 ? 'b' : 'a') * 64)));
    await openSettings(tester);
    await finishSettings(tester);
    await submit(tester);
    expect(posts, isEmpty);
    expect(effects, ['probe', 'upload', 'file']);
    expect(store.drafts.values.single.uploadedMedia, isNotNull);
  });

  testWidgets(
      'initial list and readiness must describe the same account revision',
      (tester) async {
    await tester.pumpWidget(app(
        connectionRevision: 'a' * 64,
        loadReadiness: () async => readiness(revision: 'b' * 64)));
    await openSettings(tester);
    await finishSettings(tester);
    expect(
        find.textContaining('บัญชี YouTube Shorts เปลี่ยนแล้ว'), findsWidgets);
    await attemptReview(tester);
    expect(find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(effects, isEmpty);
  });

  testWidgets('an API rollback downgrades previously verified permissions',
      (tester) async {
    await tester.pumpWidget(app(loadReadiness: () async {
      if (checks > 1) throw const ApiException('missing', statusCode: 404);
      return readiness(state: SocialPublishingState.ready);
    }));
    await openSettings(tester);
    await finishSettings(tester);
    await submit(tester);
    expect(posts, hasLength(1));
    await tester.tap(find.byKey(const ValueKey('publish-flow-finish')));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 2);
    expect(find.textContaining('ยังตรวจไม่ได้ว่าโพสต์ได้'), findsWidgets);
    expect(find.textContaining('พร้อมโพสต์ · ตรวจแล้ว'), findsNothing);
  });

  Future<PublishDraft> legacyUploadedDraft() async {
    final first = await store.saveDraft(PublishDraftSaveRequest(
        id: 'legacy',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        videoFile: video,
        videoName: 'video.mp4',
        videoSizeBytes: 3,
        videoWidth: 720,
        videoHeight: 1280,
        caption: 'ก' * 1700,
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: {'YOUTUBE_SHORTS'},
        // Saved by an older build, when YouTube posts were private by
        // default; the constructor default is public since 2026-12-15.
        platformSettings: const PlatformPublishSettings(
            youtubeVisibility: YouTubeVisibility.private)));
    return store.saveDraft(PublishDraftSaveRequest(
        id: first.id,
        createdAt: first.createdAt,
        updatedAt: first.updatedAt,
        videoFile: video,
        videoName: first.videoName,
        videoSizeBytes: 3,
        videoWidth: 720,
        videoHeight: 1280,
        caption: first.caption,
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: first.platformApiValues,
        platformSettings: first.platformSettings,
        uploadedMedia: PublishDraftUploadedMedia(
            mediaContentFingerprint: first.mediaContentFingerprint!,
            videoS3Key: 'uploads/old.mp4')));
  }

  testWidgets('restoring another draft clears the previous inline validation',
      (tester) async {
    final draft = await legacyUploadedDraft();
    await tester.pumpWidget(app(tikTok: true));
    // TikTok's "who can view", left unanswered when chosen, is the answer
    // still missing (owner decision 2026-12-17).
    await chooseTikTokUnanswered(tester);
    // Entering review checks the channel settings and opens them in place;
    // closed unsaved, the seller stays on channels.
    await attemptReview(tester);
    await tester.tap(find.byKey(
        const ValueKey('uploader-platform-settings-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-step-body-2')), findsOneWidget);
    expect(find.byKey(const ValueKey(
        'uploader-platform-validation-TIKTOK')), findsOneWidget);
    expect(find.text('เลือกผู้ที่สามารถดูวิดีโอ TikTok'), findsOneWidget);
    final draftsButton = find.byKey(const ValueKey('uploader-open-drafts'));
    await tester.ensureVisible(draftsButton);
    await tester.tap(draftsButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('publish-draft-${draft.id}')));
    await tester.pumpAndSettle();
    await leaveUnsavedPostIfAsked(tester);
    await goToUploaderStep(tester, 2);
    expect(find.byKey(const ValueKey(
        'uploader-platform-validation-TIKTOK')), findsNothing);
    expect(find.text('เลือกผู้ที่สามารถดูวิดีโอ TikTok'), findsNothing);
    expect(find.byKey(const ValueKey(
        'uploader-platform-validation-YOUTUBE_SHORTS')), findsNothing);
    expect(store.drafts[draft.id]!.submissionRequestId, draft.submissionRequestId);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
  });

  testWidgets(
      'legacy accepted upload recovers its result without new guards or POST',
      (tester) async {
    final draft = await legacyUploadedDraft();
    CreatePostRequest? recovered;
    await tester.pumpWidget(app(
        initialDraftId: draft.id,
        loadReadiness: () async =>
            readiness(state: SocialPublishingState.reconnectRequired),
        recoverPostSubmission: (request) async {
          recovered = request;
          return QueuedPostResult(
              id: 'already-accepted',
              status: 'PUBLISHED',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              idempotentReplay: true);
        }));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-recover-submission')));
    await tester.pumpAndSettle();
    expect(recovered?.clientRequestId, draft.submissionRequestId);
    expect(recovered?.videoS3Key, 'uploads/old.mp4');
    expect(recovered?.caption, draft.caption);
    expect(recovered?.platformSettings, {
      'YOUTUBE_SHORTS': {'visibility': 'private'}
    });
    // The receipt never shows the raw post ID (launch audit C9).
    expect(find.textContaining('already-accepted'), findsNothing);
    expect(find.textContaining('ส่งสำเร็จ'), findsWidgets);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
    expect(store.drafts[draft.id]!.uploadedMedia!.videoMetadata, isNull);
  });

  testWidgets(
      'unaccepted legacy upload keeps receipt and cannot silently create a post',
      (tester) async {
    final draft = await legacyUploadedDraft();
    await tester.pumpWidget(app(
        initialDraftId: draft.id, recoverPostSubmission: (_) async => null));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-recover-submission')));
    await tester.pumpAndSettle();
    expect(find.textContaining('ยังไม่พบว่าโพสต์เดิมถูกส่ง'), findsWidgets);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
    expect(
        store.drafts[draft.id]!.submissionRequestId, draft.submissionRequestId);
    expect(
        store.drafts[draft.id]!.uploadedMedia!.videoS3Key, 'uploads/old.mp4');
  });

  testWidgets('recovering a failed submission retains the original draft',
      (tester) async {
    final draft = await legacyUploadedDraft();
    await tester.pumpWidget(app(
        initialDraftId: draft.id,
        recoverPostSubmission: (request) async => QueuedPostResult(
            id: 'failed-original',
            status: 'FAILED',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms,
            idempotentReplay: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-recover-submission')));
    await tester.pumpAndSettle();
    expect(find.textContaining('ส่งไม่สำเร็จ'), findsWidgets);
    expect(
        store.drafts[draft.id]!.submissionRequestId, draft.submissionRequestId);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
  });

  testWidgets('recovery opens the original post without creating another request',
      (tester) async {
    final draft = await legacyUploadedDraft();
    final opened = <String>[];
    var recoveries = 0;
    await tester.pumpWidget(app(
        initialDraftId: draft.id,
        onViewPost: opened.add,
        recoverPostSubmission: (request) async {
          recoveries++;
          return QueuedPostResult(
              id: 'failed-original', status: 'FAILED',
              videoS3Key: request.videoS3Key, platforms: request.platforms,
              idempotentReplay: true);
        }));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-recover-submission')));
    await tester.pumpAndSettle();
    final detail = find.byKey(const ValueKey('uploader-view-recovered-post'));
    await tester.ensureVisible(detail);
    await tester.tap(detail);
    await tester.pumpAndSettle();
    expect(opened, ['failed-original']);
    expect(recoveries, 1);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
    expect(store.drafts[draft.id]!.submissionRequestId, draft.submissionRequestId);
  });

  testWidgets('a stale recovery action never opens the previous account post',
      (tester) async {
    final draft = await legacyUploadedDraft();
    final opened = <String>[];
    await tester.pumpWidget(app(
        initialDraftId: draft.id, onViewPost: opened.add,
        recoverPostSubmission: (request) async => QueuedPostResult(
            id: 'old-owner-post', status: 'QUEUED',
            videoS3Key: request.videoS3Key, platforms: request.platforms)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-recover-submission')));
    await tester.pumpAndSettle();
    final action = tester.widget<TextButton>(find.byKey(
        const ValueKey('uploader-view-recovered-post'))).onPressed!;
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: 'replacement-owner'));
    action();
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
  });

  testWidgets('recovery discards a response after the signed-in owner changes',
      (tester) async {
    final draft = await legacyUploadedDraft();
    final response = Completer<QueuedPostResult?>();
    await tester.pumpWidget(app(
        initialDraftId: draft.id,
        recoverPostSubmission: (_) => response.future));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-recover-submission')));
    await tester.pump();
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'another-owner'));
    await tester.pump();
    response.complete(QueuedPostResult(
        id: 'private-old-owner',
        status: 'PUBLISHED',
        videoS3Key: 'uploads/old.mp4',
        platforms: ['YOUTUBE_SHORTS'],
        idempotentReplay: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('private-old-owner'), findsNothing);
    expect(store.drafts[draft.id], isNotNull);
    expect(posts, isEmpty);
    expect(effects, isEmpty);
  });

  testWidgets('retry retains verified media and the original submission ID',
      (tester) async {
    await tester.pumpWidget(app(createPost: (request) async {
      posts.add(request);
      throw const SocketException('lost response');
    }));
    await openSettings(tester);
    await finishSettings(tester);
    await submit(tester);
    await tester.tap(find.byKey(const ValueKey('publish-flow-retry')));
    await tester.pumpAndSettle();
    expect(posts, hasLength(2));
    expect(posts.last.clientRequestId, posts.first.clientRequestId);
    expect(effects.where((effect) => effect == 'probe'), hasLength(1));
    expect(effects.where((effect) => effect == 'upload'), hasLength(1));
    expect(store.drafts.values.single.uploadedMedia!.videoMetadata, isNotNull);
  });

  testWidgets('native metadata completed for an old owner never starts upload',
      (tester) async {
    final metadata = Completer<PublishMediaMetadata>();
    await tester.pumpWidget(app(probe: (_) {
      effects.add('probe');
      return metadata.future;
    }));
    await openSettings(tester);
    await finishSettings(tester);
    await goToUploaderStep(tester, 3);
    final button = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(effects, ['probe']);
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'another-owner'));
    metadata.complete(validMedia);
    await tester.pumpAndSettle();
    expect(posts, isEmpty);
    expect(effects, ['probe']);
    expect(store.drafts, isNotEmpty);
  });
}
