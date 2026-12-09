import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/plan_prompt_copy.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_screen.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_tiktok_video_preparer.dart';
import 'support/uploader_wizard_test_navigation.dart';

// Launch audit B9 (out of post credits) and B10 (scheduling on the free
// plan): a card with the plans and a close button, no send screen that
// opens and closes, and no jump to the top of the page.

const _owner = 'plan-prompt-seller';
const _draftId = 'plan-prompt-draft';
const _two = {'INSTAGRAM_REELS', 'FACEBOOK_REELS'};
final _now = DateTime(2026, 12, 8, 10);

SubscriptionStatusResult _subscription(String plan,
        {int units = 120, FreeWelcome? welcome}) =>
    SubscriptionStatusResult(
      userId: _owner,
      plan: plan,
      status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
      monthlyPostLimit: 120,
      usedPostsThisMonth: 120 - units,
      remainingPostsThisMonth: units,
      availablePostUnits: units,
      canSchedule: plan != 'BASIC',
      canUseAiCaptions: false,
      canUseAnalytics: false,
      phoneVerified: true,
      requiresPhoneVerification: false,
      freeWelcome: welcome,
    );

class _Harness {
  _Harness(this.root);

  final Directory root;
  final store = TestPublishDraftStore(ownerUserId: _owner);
  late final File video = File('${root.path}/clip.mp4')
    ..writeAsBytesSync(List<int>.filled(512, 1));
  String plan = 'STARTER';

  /// What the composer's saved credit count says; null fails that read.
  int? savedUnits = 120;

  /// What the send's fresh plan read says.
  int freshUnits = 120;
  FreeWelcome? welcome;
  Object? postError;
  int planReads = 0;
  int sendScreens = 0;
  int paywalls = 0;
  final uploads = <CreateUploadRequest>[];
  final posts = <CreatePostRequest>[];

  Future<void> seed({Set<String> platforms = _two}) async {
    await store.saveDraft(PublishDraftSaveRequest(
      id: _draftId,
      createdAt: _now.toUtc(),
      updatedAt: _now.toUtc(),
      videoFile: video,
      videoName: 'clip.mp4',
      videoSizeBytes: 512,
      videoWidth: 1080,
      videoHeight: 1920,
      caption: 'แคปชั่นทดสอบแพ็กเกจ',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: platforms,
      platformSettings: const PlatformPublishSettings(
          facebookPublishMode: FacebookPublishMode.publish,
          instagramShareToFeed: false),
    ));
    store.savedRequests.clear();
  }

  Widget app() => MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            draftStore: store,
            initialDraftId: _draftId,
            enableRevenueCatBilling: false,
            now: () => _now,
            probePublishMedia: probeValidPublishMedia,
            prepareTikTokVideo: testPrepareTikTokVideo,
            readVideoMetadata: (_) async => const VideoDimensions(
                width: 1080, height: 1920, durationSeconds: 10),
            loadSubscription: () async {
              planReads++;
              return _subscription(plan, units: freshUnits, welcome: welcome);
            },
            loadPostQuota: () async {
              final units = savedUnits;
              if (units == null) throw const ApiException('unavailable');
              return _subscription(plan, units: units, welcome: welcome);
            },
            openPaywall: (_) async => paywalls++,
            loadSocialConnections: () async => const [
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
            // The send screen's first step: counts how often it opened.
            checkPublishingReadiness: () async => sendScreens++,
            createUpload: (request) async {
              uploads.add(request);
              return UploadResult(
                  id: 'upload-${uploads.length}',
                  videoS3Key: 'uploads/plan-${uploads.length}.mp4',
                  storageProvider: 'mock');
            },
            uploadVideoFile: (_, __) async {},
            createPost: (request) async {
              posts.add(request);
              final error = postError;
              if (error != null) throw error;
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
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }
}

Future<_Harness> _harness(WidgetTester tester) async {
  final root = Directory.systemTemp.createTempSync('plan-prompts-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return _Harness(root);
}

Finder get _sheet => find.byKey(const ValueKey('postdee-system-status-sheet'));

String _sheetText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: _sheet, matching: find.byType(Text)))
    .map((text) => text.data)
    .whereType<String>()
    .join(' | ');

Future<void> _openReviewAndConfirm(WidgetTester tester) async {
  await goToUploaderStep(tester, 3);
  await tester.pumpAndSettle();
  final confirm = find.byKey(const ValueKey('publish-review-confirm'));
  await tester.scrollUntilVisible(confirm, 200, scrollable: uploaderMainScroll);
  await tester.pumpAndSettle();
  await tester.tap(confirm);
  await tester.pumpAndSettle();
}

Future<void> _tapSheetButton(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: _owner, idToken: 'plan-token'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets(
      'out of post credits shows the plans card without opening the send screen',
      (tester) async {
    final harness = await _harness(tester)
      ..savedUnits = 0
      ..freshUnits = 0;
    await harness.seed();
    await harness.mount(tester);
    await _openReviewAndConfirm(tester);

    expect(find.byType(PublishFlowScreen), findsNothing);
    expect(harness.sendScreens, 0);
    expect(_sheet, findsOneWidget);
    final text = _sheetText(tester);
    expect(text, contains(postCreditsOutTitle));
    expect(text, contains(postCreditsOutPaidBody));
    expect(text, contains('ดูแพ็กเกจ'));
    expect(text, contains('ปิด'));
    // Only the plans: never a top-up.
    expect(text, isNot(contains('แพ็กเติม')));

    await _tapSheetButton(tester, 'uploader-plans-sheet-open');
    expect(harness.paywalls, 1);
    expect(harness.uploads, isEmpty);
    expect(harness.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('too few credits for the channels says so and closes',
      (tester) async {
    final harness = await _harness(tester)
      ..savedUnits = 1
      ..freshUnits = 1;
    await harness.seed();
    await harness.mount(tester);
    await _openReviewAndConfirm(tester);

    expect(harness.sendScreens, 0);
    final text = _sheetText(tester);
    expect(text, contains(postCreditsShortTitle));
    expect(text, contains(postCreditShortageMessage));
    expect(postCreditShortageMessage, isNot(contains('หน้าบัญชี')));

    await _tapSheetButton(tester, 'uploader-plans-sheet-close');
    expect(_sheet, findsNothing);
    expect(harness.paywalls, 0);
    expect(harness.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a used-up free welcome names the free credits', (tester) async {
    final harness = await _harness(tester)
      ..plan = 'BASIC'
      ..savedUnits = 0
      ..freshUnits = 0
      ..welcome = const FreeWelcome(
          status: FreeWelcomeStatus.active, remainingPostUnits: 0);
    await harness.seed();
    await harness.mount(tester);
    await _openReviewAndConfirm(tester);

    expect(harness.sendScreens, 0);
    final text = _sheetText(tester);
    expect(text, contains(postCreditsOutTitle));
    expect(text, contains(freeWelcomeUsedUpMessage));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an old saved count is checked again before refusing',
      (tester) async {
    final harness = await _harness(tester)
      ..savedUnits = 0
      ..freshUnits = 120;
    await harness.seed();
    await harness.mount(tester);
    await _openReviewAndConfirm(tester);

    // A plan bought elsewhere: the send goes ahead.
    expect(harness.sendScreens, 1);
    expect(harness.posts, hasLength(1));
    expect(find.text(postCreditsOutTitle), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'the send check shows the same card when the saved count was missing',
      (tester) async {
    final harness = await _harness(tester)
      ..savedUnits = null
      ..freshUnits = 1;
    await harness.seed();
    await harness.mount(tester);
    await _openReviewAndConfirm(tester);

    expect(find.byType(PublishFlowScreen), findsNothing);
    expect(harness.uploads, isEmpty);
    final text = _sheetText(tester);
    expect(text, contains(postCreditsShortTitle));
    expect(text, contains('ดูแพ็กเกจ'));
    await _tapSheetButton(tester, 'uploader-plans-sheet-open');
    expect(harness.paywalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the server refusing for credits offers the plans',
      (tester) async {
    final harness = await _harness(tester)
      ..postError = const ApiException(
        'Starter included monthly post units are exhausted',
        statusCode: 402,
        code: 'POST_LIMIT_REACHED',
      );
    await harness.seed();
    await harness.mount(tester);
    await _openReviewAndConfirm(tester);

    expect(harness.posts, hasLength(1));
    final text = _sheetText(tester);
    expect(text, contains(postCreditsShortTitle));
    expect(text, contains(postCreditShortageMessage));
    await _tapSheetButton(tester, 'uploader-plans-sheet-open');
    expect(harness.paywalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'scheduling on the free plan shows the plans card where the member is',
      (tester) async {
    final harness = await _harness(tester)..plan = 'BASIC';
    await harness.seed();
    await harness.mount(tester);
    await goToUploaderStep(tester, 3);
    await tester.pumpAndSettle();
    final later = find.byKey(const ValueKey('uploader-schedule-later'));
    await tester.scrollUntilVisible(later, 200, scrollable: uploaderMainScroll);
    await tester.pumpAndSettle();
    final scrollable =
        tester.state<ScrollableState>(uploaderMainScroll).position;
    final offset = scrollable.pixels;
    expect(offset, greaterThan(0));

    await tester.tap(later);
    await tester.pumpAndSettle();

    // No jump to the top and no error box there: a card instead.
    expect(scrollable.pixels, offset);
    final text = _sheetText(tester);
    expect(text, contains(scheduleNeedsPlanTitle));
    expect(text, contains(schedulePaidPlanMessage));
    expect(find.text(schedulePaidPlanMessage), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-schedule-summary')),
        findsNothing);

    await _tapSheetButton(tester, 'uploader-plans-sheet-open');
    expect(harness.paywalls, 1);
    expect(harness.store.savedRequests, isEmpty);
    expect(harness.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  // Release review 2026-12-10: Business is the top plan and credit packs are
  // not sold, so a Business member is told when credits come back, with a
  // plain OK instead of the plans.
  group('Business out of post credits', () {
    void expectNoUpgrade(String text) {
      expect(text, isNot(contains('ดูแพ็กเกจ')));
      expect(text, isNot(contains('อัปเกรด')));
      expect(text, contains('รับทราบ'));
    }

    testWidgets('used up says next month and offers no plans', (tester) async {
      final harness = await _harness(tester)
        ..plan = 'BUSINESS'
        ..savedUnits = 0
        ..freshUnits = 0;
      await harness.seed();
      await harness.mount(tester);
      await _openReviewAndConfirm(tester);

      expect(harness.sendScreens, 0);
      final text = _sheetText(tester);
      expect(text, contains(postCreditsOutTitle));
      expect(text, contains(postCreditsOutBusinessBody));
      expect(text, isNot(contains(postCreditsOutPaidBody)));
      expectNoUpgrade(text);

      await _tapSheetButton(tester, 'uploader-business-credits-sheet-ok');
      expect(_sheet, findsNothing);
      expect(harness.paywalls, 0);
      expect(harness.posts, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('too few for the channels says fewer channels or next month',
        (tester) async {
      final harness = await _harness(tester)
        ..plan = 'BUSINESS'
        ..savedUnits = 1
        ..freshUnits = 1;
      await harness.seed();
      await harness.mount(tester);
      await _openReviewAndConfirm(tester);

      final text = _sheetText(tester);
      expect(text, contains(postCreditsShortTitle));
      expect(text, contains(postCreditShortageBusinessMessage));
      expectNoUpgrade(text);
      await _tapSheetButton(tester, 'uploader-business-credits-sheet-ok');
      expect(harness.paywalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a server refusal says next month and offers no plans',
        (tester) async {
      final harness = await _harness(tester)
        ..plan = 'BUSINESS'
        ..postError = const ApiException(
          'Business included monthly post units are exhausted',
          statusCode: 402,
          code: 'POST_LIMIT_REACHED',
        );
      await harness.seed();
      await harness.mount(tester);
      await _openReviewAndConfirm(tester);

      expect(harness.posts, hasLength(1));
      final text = _sheetText(tester);
      expect(text, contains(postCreditsShortTitle));
      expect(text, contains(postCreditShortageBusinessMessage));
      expectNoUpgrade(text);
      await _tapSheetButton(tester, 'uploader-business-credits-sheet-ok');
      expect(harness.paywalls, 0);
      expect(tester.takeException(), isNull);
    });
  });
}
