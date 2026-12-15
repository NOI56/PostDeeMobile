import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

const _owner = 'post-again-owner';

const _plan = SubscriptionStatusResult(
  userId: _owner,
  plan: 'STARTER',
  status: 'ACTIVE',
  monthlyPostLimit: 120,
  usedPostsThisMonth: 0,
  remainingPostsThisMonth: 120,
  canSchedule: true,
  canUseAiCaptions: true,
  canUseAnalytics: false,
  phoneVerified: true,
  requiresPhoneVerification: false,
);

const _tikTokOnly = [
  SocialConnectionResult(
      platform: 'TIKTOK', connected: true, externalAccountId: 'tiktok-seller'),
];

void main() {
  late Directory directory;
  late int uploads;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions
        .signIn(AuthSession.authenticated(userId: _owner, idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
    directory = Directory.systemTemp.createTempSync('post-again-prefill-');
    addTearDown(() => directory.deleteSync(recursive: true));
    uploads = 0;
  });

  Future<TestPublishDraftStore> pump(
    WidgetTester tester, {
    String? initialCaption,
    Set<String> initialPlatformApiValues = const {},
    PlatformPublishSettings? initialPlatformSettings,
    bool withClip = true,
    bool pushedFullScreen = false,
  }) async {
    final clip = File('${directory.path}/clip.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
    final store = TestPublishDraftStore(ownerUserId: _owner);
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final composer = Scaffold(
        body: SafeArea(
            child: UploaderScreen(
      fullScreen: pushedFullScreen,
      draftStore: store,
      enableRevenueCatBilling: false,
      initialCaption: initialCaption,
      initialPlatformApiValues: initialPlatformApiValues,
      initialPlatformSettings: initialPlatformSettings,
      pickVideo: () async => PickedVideoFile(
          path: clip.path,
          name: 'clip.mp4',
          sizeBytes: 512,
          width: 1080,
          height: 1920,
          durationSeconds: 10),
      initialVideoPath: withClip ? clip.path : null,
      initialVideoName: withClip ? 'clip.mp4' : null,
      initialVideoSizeBytes: withClip ? 512 : null,
      initialVideoWidth: withClip ? 1080 : null,
      initialVideoHeight: withClip ? 1920 : null,
      probePublishMedia: probeValidPublishMedia,
      loadSubscription: () async => _plan,
      loadPostQuota: () async => _plan,
      loadSocialConnections: () async => _tikTokOnly,
      loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
      createUpload: (_) async {
        uploads++;
        throw StateError('Prefilling must not upload');
      },
      uploadVideoFile: (_, __) async {},
    )));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: pushedFullScreen
            ? Builder(
                builder: (context) => Scaffold(
                    body: Center(
                        child: TextButton(
                            key: const ValueKey('open-composer'),
                            onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(builder: (_) => composer)),
                            child: const Text('open')))))
            : composer));
    await tester.pumpAndSettle();
    if (pushedFullScreen) {
      await tester.tap(find.byKey(const ValueKey('open-composer')));
      await tester.pumpAndSettle();
    }
    return store;
  }

  testWidgets('choosing a new clip retains failed-post settings in a new draft',
      (tester) async {
    final store = await pump(
      tester,
      initialCaption: 'Main from failed post',
      initialPlatformApiValues: const {'TIKTOK'},
      initialPlatformSettings: const PlatformPublishSettings(
        usePlatformCaptions: true,
        platformCaptions: {SocialPlatform.tiktok: 'TikTok from failed post'},
        youtubeTitle: 'Carried title',
        youtubeVisibility: YouTubeVisibility.unlisted,
        facebookPublishMode: FacebookPublishMode.pageDraft,
      ),
      withClip: false,
    );
    // Posting again opens on the channels step; the clip is chosen next.
    await goToUploaderStep(tester, 0);
    final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey('uploader-save-draft-button'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    final draft = store.drafts.values.single;
    expect(draft.caption, 'Main from failed post');
    expect(draft.platformSettings.platformCaptions[SocialPlatform.tiktok],
        'TikTok from failed post');
    expect(draft.platformSettings.youtubeTitle, 'Carried title');
    // Posted again, the unlisted video and the Page draft go out public
    // (owner decision 2026-12-15).
    expect(draft.platformSettings.youtubeVisibility, YouTubeVisibility.public);
    expect(draft.platformSettings.facebookPublishMode,
        FacebookPublishMode.publish);
    expect(draft.submissionRequestId, isNot('previous-post'));
    expect(draft.scheduledAt, isNull);
    expect(uploads, 0);
  });

  testWidgets('a failed post reopens with its caption and failed channel',
      (tester) async {
    await pump(tester,
        initialCaption: 'แคปชั่นของโพสต์ที่ส่งไม่สำเร็จ',
        initialPlatformApiValues: const {'TIKTOK'});

    await goToUploaderStep(tester, 1);
    final caption = find.byKey(const ValueKey('uploader-caption-field'));
    await tester.scrollUntilVisible(caption, 200,
        scrollable: uploaderMainScroll);
    expect(tester.widget<TextField>(caption).controller!.text,
        'แคปชั่นของโพสต์ที่ส่งไม่สำเร็จ');

    await goToUploaderStep(tester, 2);
    expect(find.text('เลือกแล้ว 1 ช่องทาง'), findsOneWidget);
    expect(uploads, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed channel that is no longer connected is not selected',
      (tester) async {
    await pump(tester,
        initialCaption: 'ลองส่งอีกครั้ง',
        initialPlatformApiValues: const {'TIKTOK', 'YOUTUBE_SHORTS'});

    await goToUploaderStep(tester, 2);
    // Only TikTok is connected, so YouTube Shorts cannot be picked for them.
    expect(find.text('เลือกแล้ว 1 ช่องทาง'), findsOneWidget);
    expect(uploads, 0);
  });

  testWidgets('closing an untouched reopened post does not ask to save',
      (tester) async {
    await pump(tester,
        initialCaption: 'ยังไม่ได้แก้อะไร',
        initialPlatformApiValues: const {'TIKTOK'},
        withClip: false,
        pushedFullScreen: true);
    expect(find.byType(UploaderScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();

    // The owner changed nothing, so there is no work to keep.
    expect(find.byKey(const ValueKey('uploader-exit-dialog')), findsNothing);
    expect(find.byType(UploaderScreen), findsNothing);
  });

  testWidgets('an ordinary new post still starts empty', (tester) async {
    await pump(tester);

    await goToUploaderStep(tester, 1);
    final caption = find.byKey(const ValueKey('uploader-caption-field'));
    await tester.scrollUntilVisible(caption, 200,
        scrollable: uploaderMainScroll);
    expect(tester.widget<TextField>(caption).controller!.text, isEmpty);
  });
}
