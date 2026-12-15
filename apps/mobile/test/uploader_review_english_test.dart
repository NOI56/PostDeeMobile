import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_channels_english_test.dart'
    show
        ChannelsEnglishFixture,
        channelEnglishConnections,
        channelEnglishRow,
        channelEnglishTap,
        channelEnglishIsSelected;
import 'uploader_video_english_test.dart'
    show
        videoEnglishOwner,
        tapVideoEnglishControl,
        revealVideoEnglishControl,
        expectVideoEnglishReadable;

const reviewEnglishSettings = PlatformPublishSettings(
    youtubeTitle: 'ชื่อวิดีโอที่ลูกค้าตั้งเอง',
    youtubeVisibility: YouTubeVisibility.private,
    youtubeMadeForKids: false,
    youtubeContainsSyntheticMedia: false,
    instagramShareToFeed: false,
    instagramIsAiGenerated: false,
    facebookPublishMode: FacebookPublishMode.pageDraft,
    facebookIsAiGenerated: true);

class ReviewEnglishFixture extends ChannelsEnglishFixture {
  ReviewEnglishFixture({super.locale, super.dark, super.scale}) {
    connections = [channelEnglishConnections.first];
  }

  DateTime clock = DateTime(2026, 10, 30, 9);
  DateTime? suggestedScheduleDate;
  int subscriptionReads = 0;
  int availabilityChecks = 0;
  int preparations = 0;
  Object? subscriptionError;
  Object? availabilityError;
  Future<SubscriptionStatusResult>? subscriptionGate;
  Future<void>? availabilityGate;
  bool allowFakePublish = false;
  bool reviewBlocked = false;

  /// Where a blocked review takes the seller: the step owning the problem.
  String reviewBlockedStepKey = 'uploader-step-platforms';
  bool bareMaterialApp = false;
  final uploads = <CreateUploadRequest>[];
  final uploadedPaths = <String>[];
  final posts = <CreatePostRequest>[];

  @override
  Widget app() => bareMaterialApp
      ? MaterialApp(home: Scaffold(body: screen()))
      : super.app();

  @override
  UploaderScreen screen() {
    final base = super.screen();
    return UploaderScreen(
      fullScreen: true,
      draftStore: store,
      enableRevenueCatBilling: false,
      initialDraftId: initialDraftId,
      initialVideoPath: initialDraftId == null ? base.initialVideoPath : null,
      initialVideoName: base.initialVideoName,
      initialVideoSizeBytes: base.initialVideoSizeBytes,
      initialVideoWidth: base.initialVideoWidth,
      initialVideoHeight: base.initialVideoHeight,
      initialVideoDurationSeconds: base.initialVideoDurationSeconds,
      initialScheduleDate: suggestedScheduleDate,
      now: () => clock,
      pickVideo: base.pickVideo,
      readVideoMetadata: base.readVideoMetadata,
      probePublishMedia: base.probePublishMedia,
      loadPostQuota: base.loadPostQuota,
      loadCaptionQuota: base.loadCaptionQuota,
      loadSocialConnections: base.loadSocialConnections,
      loadSocialPublishingReadiness: base.loadSocialPublishingReadiness,
      generateRealClipCaption: base.generateRealClipCaption,
      loadSubscription: () async {
        subscriptionReads++;
        if (subscriptionError != null) throw subscriptionError!;
        return subscriptionGate == null ? quota : await subscriptionGate!;
      },
      checkPublishingReadiness: () async {
        availabilityChecks++;
        if (availabilityError != null) throw availabilityError!;
        if (availabilityGate != null) await availabilityGate!;
      },
      prepareTikTokVideo: (request) async {
        preparations++;
        expect(allowFakePublish, isTrue, reason: 'Unexpected fake preparation');
        return TikTokPreparedVideoResult(
            file: request.inputFile,
            fileName: request.fileName,
            sizeBytes: request.inputFile.lengthSync(),
            width: 1080,
            height: 1920,
            durationSeconds: initialVideo?.durationSeconds ?? 10);
      },
      createUpload: (request) async {
        expect(allowFakePublish, isTrue, reason: 'Unexpected fake upload');
        uploads.add(request);
        return UploadResult(
            id: 'fake-upload-${uploads.length}',
            videoS3Key: 'uploads/$videoEnglishOwner/review.mp4',
            storageProvider: 'mock');
      },
      uploadVideoFile: (_, file) async {
        expect(allowFakePublish, isTrue, reason: 'Unexpected fake file upload');
        uploadedPaths.add(file.path);
      },
      createPost: (request) async {
        expect(allowFakePublish, isTrue, reason: 'Unexpected fake post');
        posts.add(request);
        return QueuedPostResult(
            id: 'fake-review-post',
            status: 'QUEUED',
            videoS3Key: request.videoS3Key,
            platforms: request.platforms);
      },
    );
  }

  Future<void> seed({
    Set<String> platforms = const {
      'TIKTOK',
      'YOUTUBE_SHORTS',
      'INSTAGRAM_REELS',
      'FACEBOOK_REELS'
    },
    PlatformPublishSettings settings = reviewEnglishSettings,
    DateTime? scheduledAt,
    String caption = 'แคปชั่นลูกค้าต้องคงเดิม #สินค้า',
  }) async {
    final video = initialVideo!;
    await store.saveDraft(PublishDraftSaveRequest(
      id: 'review-restored',
      createdAt: clock.toUtc(),
      updatedAt: clock.toUtc(),
      videoFile: File(video.path),
      videoName: video.name,
      videoSizeBytes: video.sizeBytes,
      videoWidth: video.width,
      videoHeight: video.height,
      caption: caption,
      aiGuidance: 'คำแนะนำลูกค้าต้องคงเดิม',
      watermarkEnabled: false,
      platformApiValues: platforms,
      platformSettings: settings,
      scheduledAt: scheduledAt,
    ));
    store.savedRequests.clear();
    initialDraftId = 'review-restored';
    connections = List.of(channelEnglishConnections);
  }

  @override
  Future<void> mount(WidgetTester tester, {bool settle = true}) async {
    if (initialDraftId == null) {
      await super.mount(tester, settle: settle);
      await channelEnglishTap(tester, channelEnglishRow('TIKTOK'));
    } else {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      // A resumed draft opens on the channels step. The seller passes the
      // caption on the way, as before.
      await tapVideoEnglishControl(tester, 'uploader-progress-1');
      await tapVideoEnglishControl(tester, 'uploader-progress-2');
      expect(find.byKey(const ValueKey('uploader-step-platforms')),
          findsOneWidget);
      if (!reviewBlocked &&
          store.drafts[initialDraftId]!.platformApiValues
              .contains('YOUTUBE_SHORTS')) {
        await tapVideoEnglishControl(
            tester, 'uploader-platform-settings-YOUTUBE_SHORTS');
        // The draft's answers are complete; there is no tick to give again.
        expect(
            find.byKey(const ValueKey('uploader-youtube-guidelines-certified')),
            findsNothing);
        await tapVideoEnglishControl(tester, 'uploader-platform-settings-save');
      }
    }
    if (reviewBlocked) {
      // Review checks everything and stops on the step that owns the first
      // problem.
      await tapVideoEnglishControl(tester, 'uploader-progress-3');
      expect(find.byKey(ValueKey(reviewBlockedStepKey)), findsOneWidget);
      expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
      return;
    }
    await reviewEnglishNextToReview(tester);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
            .take(80)
            .join('\n'));
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('publish-review-confirm')))
            .onPressed,
        isNotNull);
  }
}

/// The body of the step with identity [step] (0 clip, 1 caption,
/// 2 channels, 3 review). The step's title can be scrolled out of the lazy
/// list; its body is always built while the step is shown.
Finder reviewEnglishStepBody(int step) => find.byKey(
    ValueKey('uploader-step-body-$step'),
    skipOffstage: false);

/// From the channels step, Next walks the clip and the caption to review.
/// It does not check where the last Next lands: review, or the step that
/// owns the first problem review found.
Future<void> reviewEnglishNextToReview(WidgetTester tester) async {
  expect(reviewEnglishStepBody(2), findsOneWidget);
  await tapVideoEnglishControl(tester, 'uploader-wizard-next');
  expect(reviewEnglishStepBody(0), findsOneWidget);
  await tapVideoEnglishControl(tester, 'uploader-wizard-next');
  expect(reviewEnglishStepBody(1), findsOneWidget);
  await tapVideoEnglishControl(tester, 'uploader-wizard-next');
}

Future<void> reviewEnglishReadable(WidgetTester tester, String value) async {
  final text = find.text(value);
  await revealVideoEnglishControl(tester, text);
  expectVideoEnglishReadable(tester, text);
}

Future<void> revealReviewEnglishSummary(WidgetTester tester) =>
    revealVideoEnglishControl(tester, find.byType(PublishReviewSummary));

void reviewEnglishNoSend(ReviewEnglishFixture fixture) {
  expect(fixture.posts, isEmpty);
  expect(fixture.uploads, isEmpty);
  expect(fixture.uploadedPaths, isEmpty);
  expect(fixture.preparations, 0);
  expect(fixture.apiWrites, 0);
}

void main() {
  late AuthSession previous;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = PostDeeAuthSessionStore.instance.session;
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: videoEnglishOwner));
  });
  tearDown(() => PostDeeAuthSessionStore.instance.signIn(previous));

  testWidgets(
      'English Review explains the final step and preserves seller data',
      (tester) async {
    final fixture = ReviewEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-step-review')),
            matching: find.text('Review')),
        findsOneWidget);
    await revealReviewEnglishSummary(tester);
    expect(find.text('แคปชั่นลูกค้าต้องคงเดิม #สินค้า'), findsOneWidget);
    expect(find.text(channelEnglishConnections.first.displayName!),
        findsOneWidget);
    expect(find.text('คลิปเลือกช่องทาง.mp4'), findsOneWidget);
    expect(fixture.store.savedRequests, isEmpty);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('foreground review notice follows locale without another read',
      (tester) async {
    final fixture = ReviewEnglishFixture(locale: const Locale('th'));
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(
        find.text(
            'เปิดหน้านี้ไว้ระหว่างเตรียมและส่ง ยกเลิกได้จนกว่าจะเริ่มสร้างโพสต์'),
        findsOneWidget);
    final connections = fixture.connectionReads;
    final readiness = fixture.readinessReads;
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Keep this screen open while your post is prepared and sent. You can cancel until PostDee starts creating the post.'),
        findsOneWidget);
    await revealReviewEnglishSummary(tester);
    expect(find.text('แคปชั่นลูกค้าต้องคงเดิม #สินค้า'), findsOneWidget);
    expect(fixture.connectionReads, connections);
    expect(fixture.readinessReads, readiness);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'English review summary identifies the destination before any send',
      (tester) async {
    final fixture = ReviewEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await revealReviewEnglishSummary(tester);
    expect(
        find.descendant(
            of: find.byType(PublishReviewSummary),
            matching: find.text('Caption')),
        findsOneWidget);
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('Post to 1 channel'), findsOneWidget);
    expect(find.text('Confirm send to 1 channel'), findsOneWidget);
    expect(fixture.connectionReads, 1);
    expect(fixture.readinessReads, 1);
    expect(fixture.store.savedRequests, isEmpty);
    expect(fixture.apiWrites, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Edit destinations returns to chosen channels without sending',
      (tester) async {
    final fixture = ReviewEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await tapVideoEnglishControl(tester, 'publish-review-edit-platforms');
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    expect(channelEnglishIsSelected(tester, 'TIKTOK'), isTrue);
    // Channels come first, so Next walks the clip and caption back to review.
    await reviewEnglishNextToReview(tester);
    expect(find.byKey(const ValueKey('uploader-step-review')), findsOneWidget);
    await revealReviewEnglishSummary(tester);
    expect(find.text('แคปชั่นลูกค้าต้องคงเดิม #สินค้า'), findsOneWidget);
    reviewEnglishNoSend(fixture);
    expect(fixture.store.savedRequests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'restored four-channel review retains raw title and identities across locale',
      (tester) async {
    final fixture = ReviewEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.seed();
    await fixture.mount(tester);
    await revealReviewEnglishSummary(tester);
    expect(find.text('Post to 4 channels'), findsOneWidget);
    expect(find.textContaining('ชื่อวิดีโอที่ลูกค้าตั้งเอง'), findsWidgets);
    for (final connection in channelEnglishConnections) {
      expect(find.text(connection.displayName!), findsOneWidget);
    }
    final before =
        tester.widget<PublishReviewSummary>(find.byType(PublishReviewSummary));
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    expect(find.text('โพสต์ไปยัง 4 ช่องทาง'), findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    final after =
        tester.widget<PublishReviewSummary>(find.byType(PublishReviewSummary));
    expect(after.caption, before.caption);
    expect(after.platformSettings.youtubeTitle, 'ชื่อวิดีโอที่ลูกค้าตั้งเอง');
    expect(after.connectionDisplayNames, before.connectionDisplayNames);
    // The restored draft's Page draft goes out published (owner decision
    // 2026-12-15).
    expect(after.platformSettings.facebookPublishMode,
        FacebookPublishMode.publish);
    expect(after.platformSettings.instagramShareToFeed, isFalse);
    expect(fixture.connectionReads, 1);
    expect(fixture.store.savedRequests, isEmpty);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'restored separate captions remain customer data even when matching UI keys',
      (tester) async {
    const captions = {
      SocialPlatform.tiktok: 'พรีวิว',
      SocialPlatform.youtubeShorts: 'คำอธิบายสินค้า YouTube ของลูกค้า',
      SocialPlatform.instagramReels: 'แคปชั่น Instagram ของร้าน',
      SocialPlatform.facebookReels: 'รายละเอียดเพจ Facebook ของลูกค้า',
    };
    final fixture = ReviewEnglishFixture();
    addTearDown(fixture.dispose);
    await fixture.seed(
        settings: reviewEnglishSettings.copyWith(
            usePlatformCaptions: true, platformCaptions: captions));
    await fixture.mount(tester);
    await revealReviewEnglishSummary(tester);
    for (final caption in captions.entries) {
      expect(
          find.descendant(
              of: find.byKey(
                  ValueKey('publish-review-caption-${caption.key.apiValue}')),
              matching: find.text(caption.value)),
          findsOneWidget);
    }
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    for (final caption in captions.entries) {
      expect(
          find.descendant(
              of: find.byKey(
                  ValueKey('publish-review-caption-${caption.key.apiValue}')),
              matching: find.text(caption.value)),
          findsOneWidget);
    }
    final summary =
        tester.widget<PublishReviewSummary>(find.byType(PublishReviewSummary));
    expect(summary.platformSettings.platformCaptions, captions);
    expect(fixture.store.savedRequests, isEmpty);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'past restored schedule and stored error follow locale without changing the draft',
      (tester) async {
    final fixture = ReviewEnglishFixture(locale: const Locale('th'));
    addTearDown(fixture.dispose);
    final past = fixture.clock.subtract(const Duration(days: 1)).toUtc();
    await fixture.seed(platforms: {'TIKTOK'}, scheduledAt: past);
    await fixture.mount(tester);
    expect(
        find.text(
            'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลยก่อนยืนยัน'),
        findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.text(
            'The previous time has passed. Choose a new time or Post now before confirming.'),
        findsOneWidget);
    await tapVideoEnglishControl(tester, 'publish-review-confirm');
    expect(
        find.text(
            'The previous time has passed. Choose a new time or Post now.'),
        findsOneWidget);
    expect(find.byType(PublishFlowScreen), findsNothing);
    await revealReviewEnglishSummary(tester);
    final summary =
        tester.widget<PublishReviewSummary>(find.byType(PublishReviewSummary));
    expect(summary.scheduledAt, past);
    expect(summary.caption, 'แคปชั่นลูกค้าต้องคงเดิม #สินค้า');
    expect(fixture.subscriptionReads, 0);
    expect(fixture.store.savedRequests, isEmpty);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'stored plan read error translates without another entitlement request',
      (tester) async {
    final fixture = ReviewEnglishFixture(locale: const Locale('th'))
      ..subscriptionError = StateError('fake offline');
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    await tapVideoEnglishControl(tester, 'uploader-schedule-later');
    expect(find.text('ตรวจสอบแพ็กเกจไม่สำเร็จ กรุณาลองใหม่ก่อนตั้งเวลา'),
        findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.text('Could not verify your plan. Try again before scheduling.'),
        findsOneWidget);
    await revealReviewEnglishSummary(tester);
    expect(find.text('แคปชั่นลูกค้าต้องคงเดิม #สินค้า'), findsOneWidget);
    expect(fixture.subscriptionReads, 1);
    expect(fixture.store.savedRequests, isEmpty);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'phone verification blocks fresh free-plan confirmation before any upload',
      (tester) async {
    final fixture = ReviewEnglishFixture(locale: const Locale('th'));
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    fixture.quota = const SubscriptionStatusResult(
        userId: videoEnglishOwner,
        plan: 'BASIC',
        status: 'INACTIVE',
        monthlyPostLimit: 3,
        usedPostsThisMonth: 0,
        remainingPostsThisMonth: 3,
        canSchedule: false,
        canUseAiCaptions: false,
        canUseAnalytics: false,
        requiresPhoneVerification: true);
    await tapVideoEnglishControl(tester, 'publish-review-confirm');
    expect(find.byType(PublishFlowScreen), findsNothing);
    expect(find.text('ยืนยันเบอร์โทรก่อน จึงจะใช้เครดิตฟรีได้'), findsOneWidget);
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(
        find.text('Verify your phone number to use your free credits.'),
        findsOneWidget);
    expect(fixture.subscriptionReads, 1);
    expect(fixture.availabilityChecks, 1);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'restored overlong selection returns to its channel with an English correction',
      (tester) async {
    // A clip too long for a chosen channel belongs to the clip step, where
    // the long-clip box offers the way out; review takes the seller there.
    final fixture = ReviewEnglishFixture()
      ..reviewBlocked = true
      ..reviewBlockedStepKey = 'uploader-step-video';
    fixture.initialVideo = fixture.makeVideo('คลิปยาวเกิน.mp4', duration: 700);
    addTearDown(fixture.dispose);
    await fixture.seed(platforms: {'TIKTOK'});
    await fixture.mount(tester);
    // The message names the long-clip box's tiles below it.
    expect(
        find.textContaining(RegExp(
            r'^TikTok requires a video no longer than 10 minutes\. Choose “.+” '
            r'below, or choose another video\.$')),
        findsOneWidget);
    // The clip step's length card names the limit in English.
    await revealVideoEnglishControl(
        tester, find.byKey(const ValueKey('video-duration-TIKTOK')));
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('video-duration-TIKTOK')),
            matching: find.text('100 seconds too long')),
        findsOneWidget);
    // The channel stays chosen; its row says nothing about length (owner
    // decision 2026-12-07).
    await tapVideoEnglishControl(tester, 'uploader-progress-2');
    await revealVideoEnglishControl(tester, channelEnglishRow('TIKTOK'));
    expect(find.byKey(const ValueKey('uploader-platform-duration-TIKTOK')),
        findsNothing);
    expect(find.textContaining('This video cannot be posted to this channel'),
        findsNothing);
    expect(channelEnglishIsSelected(tester, 'TIKTOK'), isTrue);
    expect(find.byType(PublishReviewSummary), findsNothing);
    expect(fixture.store.savedRequests, isEmpty);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a restored draft whose account must be connected again returns to '
      'channels and names it', (tester) async {
    // The account is treated like a channel that is not connected (owner
    // request 2026-12-13): the review check stops on the draft's notice.
    final fixture = ReviewEnglishFixture()
      ..reviewBlocked = true
      ..reviewBlockedStepKey = 'uploader-draft-unavailable-notice';
    addTearDown(fixture.dispose);
    await fixture.seed(platforms: {'TIKTOK'});
    fixture.readiness = const [
      SocialPublishingConnectionReadiness(
          platform: 'TIKTOK', state: SocialPublishingState.reconnectRequired)
    ];
    await fixture.mount(tester);
    expect(
        find.text('This draft includes channels that are not connected: '
            'TikTok. Connect them or remove them from this post.'),
        findsOneWidget);
    await revealVideoEnglishControl(
        tester, find.text('Tap to connect TikTok again before posting.'));
    expect(find.text('Tap to connect TikTok again before posting.'),
        findsOneWidget);
    expect(channelEnglishRow('TIKTOK'), findsNothing);
    expect(find.byType(PublishReviewSummary), findsNothing);
    expect(fixture.store.savedRequests, isEmpty);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'missing identity returns to channels without inventing a destination',
      (tester) async {
    final fixture = ReviewEnglishFixture()..reviewBlocked = true;
    addTearDown(fixture.dispose);
    await fixture.seed(platforms: {'TIKTOK'});
    fixture.connections = const [
      SocialConnectionResult(platform: 'TIKTOK', connected: true)
    ];
    await fixture.mount(tester);
    expect(
        find.text("Couldn't check which account or Page this goes to. "
            'Tap “Check again” or connect it again.'),
        findsOneWidget);
    await revealVideoEnglishControl(
        tester, find.byKey(const ValueKey('uploader-platform-account-TIKTOK')));
    expect(find.text("Couldn't read the account name yet"), findsOneWidget);
    expect(channelEnglishIsSelected(tester, 'TIKTOK'), isTrue);
    expect(find.byType(PublishReviewSummary), findsNothing);
    expect(fixture.store.savedRequests, isEmpty);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets('canceling the exit dialog keeps Review data and causes no send',
      (tester) async {
    final fixture = ReviewEnglishFixture();
    addTearDown(fixture.dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await fixture.mount(tester);
    await tapVideoEnglishControl(tester, 'uploader-close');
    expect(find.text('Keep this post?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-step-review')), findsOneWidget);
    await revealReviewEnglishSummary(tester);
    expect(find.text('แคปชั่นลูกค้าต้องคงเดิม #สินค้า'), findsOneWidget);
    expect(fixture.store.savedRequests, isEmpty);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'confirmation sends one fake request with original channel payload values',
      (tester) async {
    final fixture = ReviewEnglishFixture()..allowFakePublish = true;
    addTearDown(fixture.dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await fixture.seed();
    await fixture.mount(tester);
    reviewEnglishNoSend(fixture);
    fixture.language.value = const Locale('th');
    await tester.pumpAndSettle();
    fixture.language.value = const Locale('en');
    await tester.pumpAndSettle();
    await tapVideoEnglishControl(tester, 'publish-review-confirm');
    expect(fixture.posts, hasLength(1));
    expect(fixture.uploads, hasLength(1));
    expect(fixture.uploadedPaths, hasLength(1));
    final request = fixture.posts.single;
    expect(request.caption, 'แคปชั่นลูกค้าต้องคงเดิม #สินค้า');
    expect(request.scheduledAt, isNull);
    expect(request.platforms,
        ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS']);
    expect(request.platformSettings, {
      'TIKTOK': {'publishMode': 'INBOX_DRAFT'},
      'YOUTUBE_SHORTS': {
        'title': 'ชื่อวิดีโอที่ลูกค้าตั้งเอง',
        // Restored as private, sent public (owner decision 2026-12-15).
        'visibility': 'public',
        'madeForKids': false,
        'containsSyntheticMedia': false
      },
      'INSTAGRAM_REELS': {'shareToFeed': false, 'isAiGenerated': false},
      'FACEBOOK_REELS': {'publishMode': 'PUBLISH', 'isAiGenerated': true},
    });
    expect(request.clientRequestId, isNotEmpty);
    expect(request.mediaContentFingerprint, isNotEmpty);
    expect(fixture.preparations, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'owner change during availability check prevents late upload and post',
      (tester) async {
    final pending = Completer<void>();
    final fixture = ReviewEnglishFixture()..availabilityGate = pending.future;
    addTearDown(fixture.dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await fixture.mount(tester);
    final confirm = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.tap(confirm);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(fixture.availabilityChecks, 1);
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: 'other-review-owner'));
    pending.complete();
    await tester.pumpAndSettle();
    reviewEnglishNoSend(fixture);
    expect(fixture.subscriptionReads, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plain MaterialApp keeps the original Thai Review presentation',
      (tester) async {
    final fixture = ReviewEnglishFixture()..bareMaterialApp = true;
    addTearDown(fixture.dispose);
    await fixture.mount(tester);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-step-review')),
            matching: find.text('ตรวจทาน')),
        findsOneWidget);
    await revealReviewEnglishSummary(tester);
    expect(find.text('พรีวิว'), findsOneWidget);
    expect(find.text('โพสต์ไปยัง 1 ช่องทาง'), findsOneWidget);
    expect(find.text('ยืนยันส่ง 1 ช่องทาง'), findsOneWidget);
    expect(find.text('แคปชั่นลูกค้าต้องคงเดิม #สินค้า'), findsOneWidget);
    reviewEnglishNoSend(fixture);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets(
        'narrow 2x integrated Review has readable data and usable actions ${dark ? 'dark' : 'light'}',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = ReviewEnglishFixture(dark: dark, scale: 2);
      addTearDown(fixture.dispose);
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      await fixture.seed();
      await fixture.mount(tester);
      await reviewEnglishReadable(tester,
          'Keep this screen open while your post is prepared and sent. You can cancel until PostDee starts creating the post.');
      await reviewEnglishReadable(tester, 'แคปชั่นลูกค้าต้องคงเดิม #สินค้า');
      await reviewEnglishReadable(tester, 'Preview');
      await reviewEnglishReadable(tester, 'Post to 4 channels');
      for (final connection in channelEnglishConnections) {
        await reviewEnglishReadable(tester, connection.displayName!);
      }
      final preview = find.byKey(const ValueKey('publish-review-preview'));
      await revealVideoEnglishControl(tester, preview);
      expect(preview.hitTestable(), findsOneWidget);
      await reviewEnglishReadable(tester, 'Confirm send to 4 channels');
      final confirm = find.byKey(const ValueKey('publish-review-confirm'));
      expect(confirm.hitTestable(), findsOneWidget);
      await tapVideoEnglishControl(tester, 'publish-review-edit-platforms');
      expect(find.byKey(const ValueKey('uploader-step-platforms')),
          findsOneWidget);
      await reviewEnglishNextToReview(tester);
      expect(
          find.byKey(const ValueKey('uploader-step-review')), findsOneWidget);
      expect(fixture.store.savedRequests, isEmpty);
      reviewEnglishNoSend(fixture);
      expect(tester.takeException(), isNull);
    });
  }
}
