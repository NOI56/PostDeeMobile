import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/api_error_message.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/monitoring/postdee_analytics.dart';
import 'package:postdee_mobile/features/uploader/clip_frame_extractor.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/caption_test_navigation.dart';
import 'support/test_publish_draft_store.dart';
import 'support/test_tiktok_video_preparer.dart';
import 'support/uploader_wizard_test_navigation.dart';

Future<void> _openCaptionOptions(WidgetTester tester, String key) async {
  // The AI settings sheet is the only caption option left on this step.
  expect(key, 'uploader-ai-open-panel');
  await goToUploaderStep(tester, 1);
  await openCaptionSettings(tester);
}

PickedVideoFile _createPickedVideoFixture(
  String name, {
  int sizeBytes = 2048,
}) {
  final directory = Directory.systemTemp.createTempSync('postdee-uploader-');
  addTearDown(() {
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  });

  final file = File('${directory.path}${Platform.pathSeparator}$name');
  file.writeAsBytesSync(List<int>.filled(sizeBytes, 1));

  return PickedVideoFile(
    name: name,
    path: file.path,
    sizeBytes: file.lengthSync(),
    width: 1080,
    height: 1920,
  );
}

Future<List<SocialConnectionResult>> _loadConnectedSocialConnections() async =>
    const [
      SocialConnectionResult(
        platform: 'TIKTOK',
        connected: true,
        externalAccountId: 'tiktok-seller',
      ),
      SocialConnectionResult(
        platform: 'YOUTUBE_SHORTS',
        connected: true,
        externalAccountId: 'youtube-seller',
      ),
      SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: false),
      SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
    ];

Future<void> _publishingReady() async {}

SubscriptionStatusResult _scheduleSubscription(String plan) =>
    SubscriptionStatusResult(
        userId: 'uploader-user',
        plan: plan,
        status: plan == 'BASIC' ? 'INACTIVE' : 'ACTIVE',
        canSchedule: plan == 'STARTER' || plan == 'PRO' || plan == 'BUSINESS',
        canUseAiCaptions: false,
        canUseAnalytics: false);

Future<void> _pickVideoFromPreview(WidgetTester tester) async {
  await goToUploaderStep(tester, 0);
  final pickVideoButton =
      find.byKey(const ValueKey('uploader-video-preview-picker'));
  await tester.ensureVisible(pickVideoButton);
  await tester.pumpAndSettle();
  await tester.tap(pickVideoButton);
  await tester.pumpAndSettle();
}

Future<void> _enterUploadCaption(
  WidgetTester tester, {
  String caption = 'Real caption from seller',
  bool openReview = true,
}) async {
  await goToUploaderStep(tester, 2);
  final scrollable = uploaderMainScroll;
  await tester.drag(scrollable, const Offset(0, 3000));
  await tester.pumpAndSettle();

  final selectAllButton =
      find.byKey(const ValueKey('uploader-select-all-platforms'));
  for (var attempt = 0;
      attempt < 10 && selectAllButton.evaluate().isEmpty;
      attempt += 1) {
    await tester.drag(scrollable, const Offset(0, -260));
    await tester.pumpAndSettle();
  }
  expect(selectAllButton, findsOneWidget);
  await tester.ensureVisible(selectAllButton);
  await tester.pumpAndSettle();
  final selectAll = tester.widget<TextButton>(selectAllButton);
  if (selectAll.onPressed != null) {
    await tester.tap(selectAllButton);
    await tester.pumpAndSettle();
  }

  await _completeYouTubeSettingsForTests(tester);

  await goToUploaderStep(tester, 1);
  await tester.drag(scrollable, const Offset(0, 3000));
  await tester.pumpAndSettle();

  final captionField = find.byKey(const ValueKey('uploader-caption-field'));
  await tester.scrollUntilVisible(
    captionField,
    300,
    scrollable: scrollable,
  );
  await tester.pumpAndSettle();
  await tester.enterText(captionField, caption);
  await tester.pumpAndSettle();
  if (openReview) await goToUploaderStep(tester, 3);
}

Future<void> _completeYouTubeSettingsForTests(WidgetTester tester) async {
  await goToUploaderStep(tester, 2);
  final settingsButton = find.byKey(
    const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'),
  );
  if (settingsButton.evaluate().isEmpty) return;
  await tester.ensureVisible(settingsButton);
  await tester.pumpAndSettle();
  await tester.tap(settingsButton);
  await tester.pumpAndSettle();

  final editTitle = find.byKey(const ValueKey('uploader-youtube-title-edit'));
  if (editTitle.evaluate().isNotEmpty) {
    await tester.tap(editTitle);
    await tester.pumpAndSettle();
  }
  await tester.enterText(
    find.byKey(const ValueKey('uploader-youtube-title')),
    'YouTube test title',
  );
  await tester.pumpAndSettle();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  for (final key in const [
    ValueKey('uploader-youtube-made-for-kids-no'),
    ValueKey('uploader-youtube-synthetic-no'),
  ]) {
    final control = find.byKey(key);
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    expect(control.hitTestable(), findsOneWidget);
    await tester.tap(control);
    await tester.pumpAndSettle();
  }
  final save = find.byKey(const ValueKey('uploader-platform-settings-save'));
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

/// The fourth wizard step is the review. Its single confirmation has already
/// been tapped by the caller, so wait without submitting a second time.
Future<void> _settlePublishSubmission(WidgetTester tester) async {
  await tester.pumpAndSettle();
}


void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('limits Business scheduled posts to 30 days from now', () {
    final now = DateTime.utc(2026, 7, 17, 9);

    expect(
      isPostScheduleWithinLimit(
        scheduledAt: now.add(const Duration(days: 30)),
        now: now,
        plan: 'BUSINESS',
      ),
      isTrue,
    );
    expect(
      isPostScheduleWithinLimit(
        scheduledAt: now.add(const Duration(days: 30, milliseconds: 1)),
        now: now,
        plan: 'BUSINESS',
      ),
      isFalse,
    );
  });

  final uploaderScroll = uploaderMainScroll;

  for (final interruptedBy in ['disposal', 'owner change', 'time passing']) {
    testWidgets('stops a pending scheduling plan check after $interruptedBy',
        (tester) async {
      final session = PostDeeAuthSessionStore.instance;
      final original = session.session;
      session.signIn(AuthSession.authenticated(
          userId: 'schedule-owner-a', idToken: 'test-a'));
      addTearDown(() => session.signIn(original));
      var now = DateTime(2026, 10, 8, 18, 29);
      final pending = Completer<SubscriptionStatusResult>();
      var checks = 0;
      var uploads = 0;
      var posts = 0;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: UploaderScreen(
        probePublishMedia: probeValidPublishMedia,
        loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
        now: () => now,
        draftStore: TestPublishDraftStore(),
        loadSocialConnections: _loadConnectedSocialConnections,
        checkPublishingReadiness: _publishingReady,
        pickVideo: () async => _createPickedVideoFixture('pending-plan.mp4'),
        loadSubscription: () {
          checks++;
          return checks == 1
              ? Future.value(_scheduleSubscription('PRO'))
              : pending.future;
        },
        createUpload: (_) async {
          uploads++;
          throw StateError('must not upload');
        },
        createPost: (_) async {
          posts++;
          throw StateError('must not post');
        },
      ))));
      await _pickVideoFromPreview(tester);
      await _enterUploadCaption(tester);
      await goToUploaderStep(tester, 3);
      final schedule = find.byKey(const ValueKey('uploader-schedule-later'));
      await tester.scrollUntilVisible(schedule, 300,
          scrollable: uploaderScroll);
      await tester.tap(schedule);
      await tester.pumpAndSettle();
      final today = find.byKey(const ValueKey('uploader-schedule-day-today'));
      await tester.ensureVisible(today);
      await tester.tap(today);
      await tester.pumpAndSettle();
      final confirm = find.byKey(const ValueKey('publish-review-confirm'));
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pump(const Duration(milliseconds: 300));
      expect(checks, 2);
      if (interruptedBy == 'disposal') {
        await tester.pumpWidget(const SizedBox());
      } else if (interruptedBy == 'owner change') {
        session.signIn(AuthSession.authenticated(
            userId: 'schedule-owner-b', idToken: 'test-b'));
      } else {
        now = now.add(const Duration(minutes: 2));
      }
      pending.complete(_scheduleSubscription('PRO'));
      await tester.pumpAndSettle();
      expect(uploads, 0);
      expect(posts, 0);
      expect(tester.takeException(), isNull);
      if (interruptedBy == 'time passing') {
        await tester.drag(uploaderScroll, const Offset(0, 3000));
        await tester.pumpAndSettle();
        expect(find.text('เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต'), findsOneWidget);
        expect(
            find.textContaining('ล่วงหน้าได้สูงสุด 15 วัน กรุณาเลือกเวลาใหม่'),
            findsNothing);
      }
    });
  }

  testWidgets('blocks a stale Pro schedule after downgrade before upload',
      (tester) async {
    final now = DateTime(2026, 10, 8, 12);
    var plan = 'PRO';
    var checks = 0;
    var uploads = 0;
    var posts = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: UploaderScreen(
      probePublishMedia: probeValidPublishMedia,
      loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
      now: () => now,
      draftStore: TestPublishDraftStore(),
      loadSocialConnections: _loadConnectedSocialConnections,
      checkPublishingReadiness: _publishingReady,
      pickVideo: () async => _createPickedVideoFixture('stale-schedule.mp4'),
      loadSubscription: () async {
        checks++;
        return _scheduleSubscription(plan);
      },
      createUpload: (_) async {
        uploads++;
        throw StateError('must not upload');
      },
      createPost: (_) async {
        posts++;
        throw StateError('must not post');
      },
    ))));
    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);
    await goToUploaderStep(tester, 3);
    final schedule = find.byKey(const ValueKey('uploader-schedule-later'));
    await tester.scrollUntilVisible(schedule, 300, scrollable: uploaderScroll);
    await tester.tap(schedule);
    await tester.pumpAndSettle();
    final custom = find.byKey(const ValueKey('uploader-schedule-day-custom'));
    await tester.ensureVisible(custom);
    await tester.tap(custom);
    await tester.pumpAndSettle();
    // Day 20 is 12 days ahead: inside Pro's 15, outside Starter's 10.
    await tester.tap(find.text('20'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    plan = 'STARTER';
    final confirm = find.byKey(const ValueKey('publish-review-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(checks, 3);
    expect(uploads, 0);
    expect(posts, 0);
    await tester.drag(uploaderScroll, const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(find.textContaining('ตั้งเวลาโพสต์ล่วงหน้าได้สูงสุด 10 วัน'),
        findsOneWidget);
    expect(find.textContaining('ตรวจปฏิทินก่อนเริ่มโพสต์ใหม่'), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-schedule-summary')),
        findsOneWidget);
  });

  for (final plan in ['STARTER', 'PRO', 'BUSINESS']) {
    testWidgets('$plan limits the uploader date picker', (tester) async {
      final now = DateTime(2026, 10, 8, 12);
      final video = _createPickedVideoFixture('date-picker-$plan.mp4');
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: UploaderScreen(
        probePublishMedia: probeValidPublishMedia,
        loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
        draftStore: TestPublishDraftStore(),
        now: () => now,
        loadSocialConnections: _loadConnectedSocialConnections,
        loadSubscription: () async => _scheduleSubscription(plan),
        pickVideo: () async => video,
      ))));
      await tester.pumpAndSettle();
      await _pickVideoFromPreview(tester);
      await _enterUploadCaption(tester);
      final schedule = find.byKey(const ValueKey('uploader-schedule-later'));
      await tester.scrollUntilVisible(schedule, 300,
          scrollable: uploaderScroll);
      await tester.tap(schedule);
      await tester.pumpAndSettle();
      final custom = find.byKey(const ValueKey('uploader-schedule-day-custom'));
      await tester.ensureVisible(custom);
      await tester.tap(custom);
      await tester.pumpAndSettle();
      final picker =
          tester.widget<CalendarDatePicker>(find.byType(CalendarDatePicker));
      expect(
          picker.lastDate,
          DateTime(2026, 10, 8).add(Duration(
              days: switch (plan) { 'STARTER' => 10, 'PRO' => 15, _ => 30 })));
    });
  }

  testWidgets('keeps scheduling closed until its entitlement is known',
      (tester) async {
    final pending = Completer<SubscriptionStatusResult>();
    final video = _createPickedVideoFixture('pending-entitlement.mp4');
    var checks = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: UploaderScreen(
      probePublishMedia: probeValidPublishMedia,
      loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
      draftStore: TestPublishDraftStore(),
      loadSocialConnections: _loadConnectedSocialConnections,
      pickVideo: () async => video,
      loadSubscription: () {
        checks++;
        return checks == 1
            ? pending.future
            : Future.value(_scheduleSubscription('PRO'));
      },
    ))));
    await tester.pumpAndSettle();
    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);
    final schedule = find.byKey(const ValueKey('uploader-schedule-later'));
    await tester.scrollUntilVisible(schedule, 300, scrollable: uploaderScroll);
    await tester.ensureVisible(schedule);
    await tester.tap(schedule);
    await tester.pump();
    expect(
        find.byKey(const ValueKey('uploader-schedule-summary')), findsNothing);
    pending
        .completeError(const ApiException('Request failed', statusCode: 503));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('uploader-schedule-summary')), findsNothing);
    expect(find.text('ตรวจสอบแพ็กเกจไม่สำเร็จ กรุณาลองใหม่ก่อนตั้งเวลา'),
        findsOneWidget);
    await tester.ensureVisible(schedule);
    await tester.tap(schedule);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-schedule-summary')),
        findsOneWidget);
    expect(checks, 2);
  });

  testWidgets('failed channel status offers retry without claiming no accounts',
      (tester) async {
    var loads = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UploaderScreen(
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          draftStore: TestPublishDraftStore(),
          loadSocialConnections: () async {
            loads += 1;
            // The first failure is retried automatically, so fail twice.
            if (loads <= 2) {
              throw const ApiException('Request failed', statusCode: 503);
            }
            return _loadConnectedSocialConnections();
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 2);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('uploader-step-platforms')), 300,
        scrollable: uploaderScroll);
    await tester.pumpAndSettle();

    expect(find.text('เชื่อมต่อบัญชีโซเชียลก่อนเริ่มโพสต์'), findsNothing);
    expect(find.text('ยังไม่ได้เชื่อมต่อช่องทาง'), findsNothing);
    expect(find.bySemanticsLabel('ยังไม่ได้เชื่อมต่อช่องทาง'), findsNothing);
    final retry = find.byKey(const ValueKey('uploader-retry-connections'));
    expect(retry, findsOneWidget);
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(loads, 3);
    expect(find.text('เชื่อมต่อแล้ว 2 ช่องทาง'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('uploader-platform-TIKTOK')), findsOneWidget);
  });

  testWidgets(
      'unknown draft channels keep selections and block posting until retry',
      (tester) async {
    final video = _createPickedVideoFixture('saved.mp4');
    final store = TestPublishDraftStore();
    store.drafts['draft-unknown'] = PublishDraft(
      version: publishDraftManifestVersion,
      id: 'draft-unknown',
      ownerUserId: store.ownerUserId,
      submissionRequestId: 'submit_${List.filled(64, '0').join()}',
      createdAt: DateTime.utc(2026, 8, 22),
      updatedAt: DateTime.utc(2026, 8, 22),
      videoPath: video.path,
      videoName: video.name,
      videoSizeBytes: video.sizeBytes,
      videoWidth: 1080,
      videoHeight: 1920,
      caption: 'แคปชั่นที่เก็บไว้',
      aiGuidance: '',
      watermarkEnabled: true,
      platformApiValues: const {'TIKTOK'},
    );
    var loads = 0;
    var readinessCalls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UploaderScreen(
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          draftStore: store,
          loadSocialConnections: () async {
            loads += 1;
            // The first failure is retried automatically, so fail twice.
            if (loads <= 2) {
              throw const ApiException('Request failed', statusCode: 503);
            }
            return _loadConnectedSocialConnections();
          },
          checkPublishingReadiness: () async => readinessCalls += 1,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-open-drafts')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-draft-draft-unknown')));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 2);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('uploader-step-platforms')), 300,
        scrollable: uploaderScroll);
    await tester.pumpAndSettle();

    expect(find.textContaining('ฉบับร่างเลือกไว้แต่ยังไม่ได้เชื่อม:'),
        findsNothing);
    expect(find.textContaining('ยังตรวจสอบช่องทางที่ฉบับร่างเลือกไว้ไม่ได้:'),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('uploader-remove-unavailable-channels')),
        findsNothing);
    final review = find.byKey(const ValueKey('uploader-progress-3'));
    await tester.ensureVisible(review);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(readinessCalls, 0);

    await tester.tap(find.byKey(const ValueKey('uploader-save-draft-button')));
    await tester.pumpAndSettle();
    expect(store.savedRequests.single.platformApiValues, {'TIKTOK'});
    await goToUploaderStep(tester, 2);
    final retry = find.byKey(const ValueKey('uploader-retry-connections'));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('เลือกแล้ว 1 ช่องทาง'), findsOneWidget);
    expect(find.textContaining('ยังตรวจสอบช่องทางที่ฉบับร่างเลือกไว้ไม่ได้:'),
        findsNothing);
    expect(readinessCalls, 0);
  });

  testWidgets('shows and selects only platforms connected by the real status',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: () async => const [
              SocialConnectionResult(platform: 'TIKTOK', connected: false),
              SocialConnectionResult(
                platform: 'YOUTUBE_SHORTS',
                connected: true,
                externalAccountId: 'youtube-seller',
              ),
              SocialConnectionResult(
                platform: 'INSTAGRAM_REELS',
                connected: false,
              ),
              SocialConnectionResult(
                platform: 'FACEBOOK_REELS',
                connected: false,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await goToUploaderStep(tester, 2);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('uploader-platform-YOUTUBE_SHORTS')),
      400,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();

    expect(find.text('เลือกแล้ว 0 ช่องทาง'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('uploader-platform-YOUTUBE_SHORTS')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('uploader-platform-TIKTOK')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('uploader-platform-INSTAGRAM_REELS')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('uploader-platform-FACEBOOK_REELS')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('uploader-platform-SHOPEE_VIDEO')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('uploader-platform-LAZADA_VIDEO')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('uploader-platform-YOUTUBE_SHORTS')),
    );
    await tester.pumpAndSettle();
    expect(find.text('เลือกแล้ว 1 ช่องทาง'), findsOneWidget);
  });

  testWidgets(
      'starts with no connected destination selected and offers select or clear all',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: () async => const [
              SocialConnectionResult(
                platform: 'TIKTOK',
                connected: true,
                externalAccountId: 'tiktok-seller',
              ),
              SocialConnectionResult(
                platform: 'YOUTUBE_SHORTS',
                connected: true,
                externalAccountId: 'youtube-seller',
              ),
              SocialConnectionResult(
                platform: 'INSTAGRAM_REELS',
                connected: true,
                externalAccountId: 'instagram-seller',
              ),
              SocialConnectionResult(
                platform: 'FACEBOOK_REELS',
                connected: true,
                externalAccountId: 'facebook-page',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // A new post opens on the channels step.
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    await goToUploaderStep(tester, 2);

    final selectAll =
        find.byKey(const ValueKey('uploader-select-all-platforms'));
    await tester.scrollUntilVisible(
      selectAll,
      400,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();

    expect(find.text('เลือกแล้ว 0 ช่องทาง'), findsOneWidget);
    expect(find.text('เลือกทั้งหมด'), findsOneWidget);
    expect(find.text('ล้างทั้งหมด'), findsOneWidget);

    await tester.tap(selectAll);
    await tester.pumpAndSettle();
    expect(find.text('เลือกแล้ว 4 ช่องทาง'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('uploader-clear-all-platforms')),
    );
    await tester.pumpAndSettle();
    expect(find.text('เลือกแล้ว 0 ช่องทาง'), findsOneWidget);
  });

  testWidgets('reveals compact settings only for a selected platform',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: () async => const [
              SocialConnectionResult(
                platform: 'TIKTOK',
                connected: true,
                displayName: '@seller',
              ),
              SocialConnectionResult(
                platform: 'YOUTUBE_SHORTS',
                connected: true,
                externalAccountId: 'channel-123',
              ),
              SocialConnectionResult(
                platform: 'INSTAGRAM_REELS',
                connected: true,
                externalAccountId: 'instagram-seller',
              ),
              SocialConnectionResult(
                platform: 'FACEBOOK_REELS',
                connected: true,
                externalAccountId: 'facebook-page',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final youtubeRow =
        find.byKey(const ValueKey('uploader-platform-YOUTUBE_SHORTS'));
    await goToUploaderStep(tester, 2);
    await tester.scrollUntilVisible(
      youtubeRow,
      400,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'),
      ),
      findsNothing,
    );

    await tester.tap(youtubeRow);
    await tester.pumpAndSettle();
    final youtubeSettings = find.byKey(
      const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'),
    );
    expect(youtubeSettings, findsOneWidget);
    expect(
      find.byKey(const ValueKey('uploader-platform-settings-TIKTOK')),
      findsNothing,
    );
    await tester.tap(youtubeSettings);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('uploader-platform-settings-sheet')),
      findsOneWidget,
    );
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-platform-settings-sheet')),
            matching: find.text('channel-123')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('uploader-youtube-title-edit')));
    await tester.pumpAndSettle();
    final youtubeTitle = find.byKey(const ValueKey('uploader-youtube-title'));
    await tester.ensureVisible(youtubeTitle);
    await tester.enterText(
      youtubeTitle,
      'รีวิวสินค้าใหม่',
    );
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    for (final key in const [
      ValueKey('uploader-youtube-made-for-kids-no'),
      ValueKey('uploader-youtube-synthetic-no'),
    ]) {
      final control = find.byKey(key);
      await tester.ensureVisible(control);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
    }
    final save = find.byKey(const ValueKey('uploader-platform-settings-save'));
    await tester.ensureVisible(save);
    await tester.tap(
      save,
    );
    await tester.pumpAndSettle();

    // The summary names the privacy only; "· พร้อม" was dropped (owner
    // decision 2026-12-01). Every YouTube post is public (2026-12-15).
    expect(
        find.descendant(
            of: find.byKey(
                const ValueKey('uploader-platform-row-YOUTUBE_SHORTS')),
            matching: find.text('สาธารณะ')),
        findsOneWidget);
    expect(find.text('สาธารณะ · พร้อม'), findsNothing);
  });

  testWidgets(
      'shows safe TikTok, Instagram and Facebook controls only in sheet',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadTikTokPublishingOptions: () async => throw const ApiException(
                'ตัวเลือก TikTok ยังไม่พร้อม',
                statusCode: 503),
            loadSocialConnections: () async => const [
              SocialConnectionResult(
                platform: 'TIKTOK',
                directPostEnabled: true,
                connected: true,
                externalAccountId: 'tiktok-seller',
              ),
              SocialConnectionResult(
                platform: 'INSTAGRAM_REELS',
                connected: true,
                externalAccountId: 'instagram-seller',
              ),
              SocialConnectionResult(
                platform: 'FACEBOOK_REELS',
                connected: true,
                externalAccountId: 'facebook-page',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final apiValue in [
      'TIKTOK',
      'INSTAGRAM_REELS',
      'FACEBOOK_REELS',
    ]) {
      await goToUploaderStep(tester, 2);
      final row = find.byKey(ValueKey('uploader-platform-$apiValue'));
      await tester.ensureVisible(row);
      await tester.pump();
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    final tiktokSettings =
        find.byKey(const ValueKey('uploader-platform-settings-TIKTOK'));
    await tester.ensureVisible(tiktokSettings);
    await tester.pump();
    await tester.tap(tiktokSettings);
    await tester.pumpAndSettle();
    // Direct Post is open, so the sheet opens in it with no way-to-send
    // chooser (2026-12-15), and the failed options keep Save off.
    expect(find.byKey(const ValueKey('uploader-tiktok-mode-inbox')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-tiktok-mode-direct')),
        findsNothing);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('uploader-platform-settings-save')))
            .onPressed,
        isNull);
    expect(find.byKey(const ValueKey('uploader-tiktok-options-retry')),
        findsOneWidget);
    final cancel =
        find.byKey(const ValueKey('uploader-platform-settings-cancel'));
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-platform-settings-sheet')),
        findsNothing);

    var save = find.byKey(const ValueKey('uploader-platform-settings-save'));

    final instagramSettings = find.byKey(
      const ValueKey('uploader-platform-settings-INSTAGRAM_REELS'),
    );
    await tester.ensureVisible(instagramSettings);
    await tester.pump();
    await tester.tap(instagramSettings);
    await tester.pumpAndSettle();
    expect(find.textContaining('ตั้งให้เป็นส่วนตัวเฉพาะคลิปนี้ไม่ได้'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(
              const ValueKey('uploader-instagram-share-to-feed'),
            ),
          )
          .value,
      isTrue,
    );
    save = find.byKey(const ValueKey('uploader-platform-settings-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final facebookSettings = find.byKey(
      const ValueKey('uploader-platform-settings-FACEBOOK_REELS'),
    );
    await tester.ensureVisible(facebookSettings);
    await tester.pump();
    await tester.tap(facebookSettings);
    await tester.pumpAndSettle();
    expect(find.text('Facebook Reels'), findsWidgets);
    expect(find.text('ส่งเป็น Facebook Reels ไปยังเพจที่แสดงด้านบน'),
        findsOneWidget);
    expect(find.text('Facebook Page Video'), findsNothing);
    // No Page draft to choose (2026-12-15): the clip publishes on the Page.
    expect(find.byKey(const ValueKey('uploader-facebook-page-draft')),
        findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('uploader-facebook-publish-now')),
            matching:
                find.text('คลิปจะเผยแพร่บนเพจทันที ทุกคนที่เห็นเพจจะเห็นคลิป')),
        findsOneWidget);
    save = find.byKey(const ValueKey('uploader-platform-settings-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(
                const ValueKey('uploader-platform-row-FACEBOOK_REELS')),
            matching: find.text('เผยแพร่บนเพจ')),
        findsOneWidget);
    expect(find.text('ร่างบนเพจ'), findsNothing);
  });

  RealClipCaptionResult buildRealClipCaptionResult({
    String caption = 'Generated SEO caption',
    List<String> hashtags = const ['viral', 'postdee'],
  }) =>
      RealClipCaptionResult(
        caption: caption,
        captionOptions: const ['Generated SEO caption'],
        hooks: const ['Hook one'],
        hashtags: hashtags,
        seoKeywords: const ['short video', 'affiliate seller'],
        searchTitle: 'Best moments from real-demo.mp4',
        source: const RealClipCaptionSource(
          videoS3Key: 'uploads/real-demo.mp4',
          mode: 'AUDIO_ONLY',
          selectedFrameCount: 0,
        ),
        quota: const RealClipCaptionQuota(
          limit: 50,
          usedThisMonth: 1,
          remainingThisMonth: 49,
        ),
      );

  for (final dimensions in [
    (width: 1080, height: 2400),
    (width: 1080, height: 1080),
    (width: 1920, height: 1080),
    (width: 1080, height: null),
    (width: null, height: 1920),
  ]) {
    testWidgets(
        'AI captions accept ${dimensions.width}x${dimensions.height} metadata without the posting aspect-ratio restriction',
        (tester) async {
      final fixture = _createPickedVideoFixture('any-ratio.mp4');
      CreateUploadRequest? uploadRequest;
      var generated = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () async => PickedVideoFile(
              name: fixture.name,
              path: fixture.path,
              sizeBytes: fixture.sizeBytes,
              width: dimensions.width,
              height: dimensions.height,
            ),
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'starter-user',
              plan: 'STARTER',
              status: 'ACTIVE',
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (request) async {
              uploadRequest = request;
              return const UploadResult(
                id: 'caption-upload',
                videoS3Key: 'uploads/any-ratio.mp4',
                storageProvider: 's3',
              );
            },
            uploadVideoFile: (_, file) async {
              expect(file.path, fixture.path);
            },
            generateRealClipCaption: (request) async {
              generated = true;
              expect(request.deleteAfterUse, isTrue);
              return buildRealClipCaptionResult();
            },
          ),
        ),
      ));
      await _pickVideoFromPreview(tester);
      await _openCaptionOptions(tester, 'uploader-ai-open-panel');
      final generate =
          find.byKey(const ValueKey('uploader-ai-generate-button'));
      await revealCaptionControl(tester, generate);
      await tester.pumpAndSettle();
      await tester.tap(generate);
      await tester.pumpAndSettle();

      expect(generated, isTrue);
      expect(uploadRequest?.purpose, 'ai-caption-video');
      final hasDimensions =
          dimensions.width != null && dimensions.height != null;
      expect(uploadRequest?.width, hasDimensions ? dimensions.width : null);
      expect(uploadRequest?.height, hasDimensions ? dimensions.height : null);
      final caption = tester.widget<TextField>(
        find.byKey(const ValueKey('uploader-caption-field')),
      );
      expect(caption.controller!.text, contains('Generated SEO caption'));
    });
  }

  for (final failure in [
    (
      error: const ApiException('Paid plan required',
          statusCode: 402, code: 'PAID_PLAN_REQUIRED'),
      message:
          'AI แคปชั่นใช้ได้ตั้งแต่แพ็กเกจ Starter ขึ้นไป',
      onUpload: false,
    ),
    (
      error: const ApiException('Monthly AI quota reached',
          statusCode: 429, code: 'AI_CAPTION_QUOTA_REACHED'),
      message: 'เครดิต AI เดือนนี้หมดแล้ว อัปเกรดแพ็กเกจ หรือรอรอบเดือนถัดไป',
      onUpload: false,
    ),
    (
      error: const ApiException('Invalid AI caption video',
          statusCode: 400, code: 'UPLOAD_AI_CAPTION_VIDEO_INVALID'),
      message:
          'อัปโหลดคลิปให้ AI ไม่สำเร็จ ลองเลือกคลิป MP4 ที่ไฟล์เล็กลง',
      onUpload: true,
    ),
    (
      error: const ApiException('<html>Service unavailable</html>',
          statusCode: 503),
      message: 'ระบบ PostDee ไม่พร้อมใช้งานชั่วคราว กรุณาลองใหม่ภายหลัง',
      onUpload: false,
    ),
  ]) {
    testWidgets(
        'AI caption failure ${failure.error.code ?? failure.error.statusCode} explains the cause in Thai and preserves the caption',
        (tester) async {
      final fixture = _createPickedVideoFixture('error-demo.mp4');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () async => fixture,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'starter-user',
              plan: 'STARTER',
              status: 'ACTIVE',
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (_) async {
              if (failure.onUpload) throw failure.error;
              return const UploadResult(
                id: 'caption-upload',
                videoS3Key: 'uploads/error-demo.mp4',
                storageProvider: 's3',
              );
            },
            uploadVideoFile: (_, __) async {},
            generateRealClipCaption: (_) async => throw failure.error,
          ),
        ),
      ));
      await _pickVideoFromPreview(tester);
      await goToUploaderStep(tester, 1);
      final caption = find.byKey(const ValueKey('uploader-caption-field'));
      await tester.ensureVisible(caption);
      await tester.enterText(caption, 'แคปชั่นที่ฉันเขียนไว้');
      await _openCaptionOptions(tester, 'uploader-ai-open-panel');
      final generate =
          find.byKey(const ValueKey('uploader-ai-generate-button'));
      await revealCaptionControl(tester, generate);
      await tester.pumpAndSettle();
      await tester.tap(generate);
      await tester.pumpAndSettle();

      expect(find.text(failure.message), findsOneWidget);
      expect(tester.widget<TextField>(caption).controller!.text,
          'แคปชั่นที่ฉันเขียนไว้');
      expect(find.text(failure.error.message), findsNothing);
    });
  }

  testWidgets('shows the refreshed upload workflow sections', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(loadSocialConnections: () async => const []),
        ),
      ),
    );

    expect(find.text('สร้างโพสต์ใหม่'), findsOneWidget);
    expect(find.text('บันทึกร่าง'), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-open-drafts')), findsOneWidget);
    // A new post opens on the channels step; the clip step comes second.
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    await goToUploaderStep(tester, 0);
    expect(find.text('เลือกวิดีโอ'), findsOneWidget);
    expect(find.textContaining('9:16'), findsNothing);
    expect(find.text('สถานะแพ็กเกจ'), findsNothing);
    expect(find.text('รีเฟรชแพ็กเกจ'), findsNothing);
    expect(find.byKey(const ValueKey('uploader-step-video')), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-quota-strip')), findsNothing);
    expect(find.textContaining('โพสต์: Free 3'), findsNothing);
    expect(find.textContaining('AI: 199 ฟังเสียง'), findsNothing);
    expect(
        find.text('เริ่มจากวิดีโอแนวตั้ง 9:16 ที่ต้องการโพสต์'), findsNothing);
    expect(
        find.byKey(const ValueKey('uploader-step-progress')), findsOneWidget);

    await goToUploaderStep(tester, 2);
    expect(
      find.byKey(const ValueKey('uploader-step-platforms')),
      findsOneWidget,
    );
    expect(find.text('เชื่อมต่อบัญชีโซเชียลก่อนเริ่มโพสต์'), findsOneWidget);
    expect(
      find.text('เลือกว่าจะลง TikTok, Shorts, Reels หรือ Facebook'),
      findsNothing,
    );
    expect(find.text('พร้อมโพสต์'), findsNothing);
    expect(find.text('ปิดไว้'), findsNothing);

    await goToUploaderStep(tester, 1);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('uploader-step-caption')),
      500,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-step-caption')), findsOneWidget);
    expect(
        find.text('เล่าเรื่องคลิปหรือสิ่งที่อยากบอกลูกค้า...'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('uploader-ai-settings-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-ai-open-panel')), findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-caption-panel')),
        findsNothing);
    expect(
        find.byKey(const ValueKey('uploader-ai-guidance-field')), findsNothing);
    expect(
      find.text('ให้ AI คิดจากคลิปจริง หรือแก้แคปชั่นเองก่อนโพสต์'),
      findsNothing,
    );

    // Review requires a real selected clip, caption and channel choices;
    // an empty composer must not jump directly to the confirmation. The
    // channels come first, so that is where it stops.
    final review = find.byKey(const ValueKey('uploader-progress-3'));
    await tester.ensureVisible(review);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);

    final video = _createPickedVideoFixture('workflow-sections.mp4');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UploaderScreen(
          key: const ValueKey('ready-workflow-composer'),
          draftStore: TestPublishDraftStore(),
          loadSocialConnections: _loadConnectedSocialConnections,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          probePublishMedia: probeValidPublishMedia,
          initialVideoPath: video.path,
          initialVideoName: video.name,
          initialVideoSizeBytes: video.sizeBytes,
          initialVideoWidth: video.width,
          initialVideoHeight: video.height,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await _enterUploadCaption(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('uploader-schedule-panel')),
      500,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('ตั้งเวลาโพสต์'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('uploader-schedule-panel')), findsOneWidget);
    expect(
      find.text(
        'Starter ตั้งเวลาล่วงหน้าได้ 10 วัน · Pro 15 วัน · Business 30 วัน',
      ),
      findsOneWidget,
    );
    expect(find.text('ตั้งเวลาใช้ได้ใน Starter/Pro'), findsNothing);
    expect(find.text('โพสต์เลยหรือเลือกวันเวลาที่ต้องการ'), findsNothing);

    await goToUploaderStep(tester, 0);
    expect(
      find.byKey(const ValueKey('uploader-ep-tool-section')),
      findsNothing,
    );
    expect(find.text('ตัดคลิปเป็น EP'), findsNothing);
    expect(find.text('ตัดต่อเอง'), findsNothing);
    expect(
      find.text('วางแผนไทม์ไลน์ ซับ สติกเกอร์ และฟิลเตอร์ไว้ล่วงหน้า'),
      findsNothing,
    );
    expect(find.text('ใส่ลายน้ำอัตโนมัติ'), findsNothing);
    expect(find.text('ใช้โลโก้ PostDee มุมขวาล่าง'), findsNothing);
    expect(find.text('โหมดตั้งค่าขั้นสูง'), findsNothing);
    expect(find.text('เลือกได้หลายอย่าง'), findsNothing);
    expect(find.text('UI ก่อน'), findsNothing);
    expect(
      find.text(
        'เปิดเมื่อต้องการตัดคลิปเป็น EP หรือใส่ลายน้ำ ไม่จำเป็นต้องใช้ทุกครั้ง',
      ),
      findsNothing,
    );

    await goToUploaderStep(tester, 3);
    await tester.scrollUntilVisible(
      find.text('ยืนยันส่ง 2 ช่องทาง'),
      500,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('ยืนยันส่ง 2 ช่องทาง'), findsOneWidget);
  });

  testWidgets('hides the unfinished EP tool and its empty optional section',
      (tester) async {
    await tester
        .pumpWidget(const MaterialApp(home: Scaffold(body: UploaderScreen())));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('uploader-ep-tool-section')), findsNothing);
    expect(
        find.byKey(const ValueKey('uploader-tool-ep-trimmer')), findsNothing);
    expect(find.text('ตัดคลิปเป็น EP'), findsNothing);
    expect(find.text('เครื่องมือเพิ่มเติม'), findsNothing);
  });

  testWidgets('shows platform choices as a stacked toggle list on phones',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await goToUploaderStep(tester, 2);
    await tester.drag(uploaderScroll, const Offset(0, -320));
    await tester.pumpAndSettle();

    // Connected platforms are listed as full-width rows with toggles.
    final platformRows = [
      find.byKey(const ValueKey('uploader-platform-TIKTOK'),
          skipOffstage: false),
      find.byKey(const ValueKey('uploader-platform-YOUTUBE_SHORTS'),
          skipOffstage: false),
    ];

    for (final row in platformRows) {
      expect(row, findsOneWidget);
    }

    for (final apiValue in [
      'INSTAGRAM_REELS',
      'FACEBOOK_REELS',
      'SHOPEE_VIDEO',
      'LAZADA_VIDEO',
    ]) {
      expect(
        find.byKey(
          ValueKey('uploader-platform-$apiValue'),
          skipOffstage: false,
        ),
        findsNothing,
      );
    }

    final firstLeft = tester.getTopLeft(platformRows.first).dx;
    var previousTop = tester.getTopLeft(platformRows.first).dy;
    for (final row in platformRows.skip(1)) {
      expect(tester.getTopLeft(row).dx, firstLeft);
      expect(tester.getTopLeft(row).dy, greaterThan(previousTop));
      previousTop = tester.getTopLeft(row).dy;
    }
  });

  testWidgets('does not create uploads from demo metadata before video pick',
      (tester) async {
    final uploadRequests = <CreateUploadRequest>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-pro',
              plan: 'PRO',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: true,
            ),
            createUpload: (request) async {
              uploadRequests.add(request);
              return const UploadResult(
                id: 'upload-demo',
                videoS3Key: 'uploads/demo.mp4',
                storageProvider: 'mock',
              );
            },
            uploadVideoFile: (_, __) async {},
            createPost: (request) async => QueuedPostResult(
              id: 'post-demo',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED',
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await _enterUploadCaption(tester, openReview: false);
    final review = find.byKey(const ValueKey('uploader-progress-3'));
    await tester.ensureVisible(review);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('uploader-step-video')), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(uploadRequests, isEmpty);
    expect(find.textContaining('เลือกวิดีโอ'), findsWidgets);
  });

  testWidgets('does not offer caption templates in Create post',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UploaderScreen(),
        ),
      ),
    );

    await goToUploaderStep(tester, 1);
    final captionField = find.byKey(const ValueKey('uploader-caption-field'));
    await tester.scrollUntilVisible(captionField, 500,
        scrollable: uploaderScroll);
    await tester.pumpAndSettle();
    expect(captionField, findsOneWidget);

    // Caption templates were retired on 2026-11-15: nothing on the caption
    // step may offer them.
    final position = tester.state<ScrollableState>(uploaderScroll).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('uploader-templates-panel'),
            skipOffstage: false),
        findsNothing);
    expect(find.textContaining('เทมเพลต', skipOffstage: false), findsNothing);
  });

  testWidgets('fills upload fields from a picked real video file',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () async => const PickedVideoFile(
              name: 'real-demo.mp4',
              path: r'C:\videos\real-demo.mp4',
              sizeBytes: 2048,
            ),
          ),
        ),
      ),
    );

    // A new post opens on the channels step; the picker is on the clip step.
    await goToUploaderStep(tester, 0);
    final pickVideoButton =
        find.byKey(const ValueKey('uploader-video-preview-picker'));

    await tester.ensureVisible(pickVideoButton);
    await tester.pumpAndSettle();
    await tester.drag(uploaderScroll, const Offset(0, 160));
    await tester.pumpAndSettle();

    await tester.tap(pickVideoButton);
    await tester.pumpAndSettle();

    expect(find.text('real-demo.mp4'), findsOneWidget);

    await tester.drag(uploaderScroll, const Offset(0, -800));
    await tester.pumpAndSettle();

    expect(find.text('รายละเอียดไฟล์', skipOffstage: false), findsNothing);
    expect(
      find.widgetWithText(
        TextField,
        'ชื่อไฟล์วิดีโอ',
        skipOffstage: false,
      ),
      findsNothing,
    );
    expect(
      find.widgetWithText(
        TextField,
        'พาธไฟล์ในเครื่อง (ถ้ามี)',
        skipOffstage: false,
      ),
      findsNothing,
    );
    expect(
      find.widgetWithText(
        TextField,
        'ขนาดไฟล์ (bytes)',
        skipOffstage: false,
      ),
      findsNothing,
    );
    expect(
      find.widgetWithText(TextField, 'กว้าง', skipOffstage: false),
      findsNothing,
    );
    expect(
      find.widgetWithText(TextField, 'สูง', skipOffstage: false),
      findsNothing,
    );
    expect(find.text('mock_video.mp4'), findsNothing);
  });

  testWidgets('ignores a picked video after the uploader is disposed',
      (tester) async {
    final picker = Completer<PickedVideoFile?>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () => picker.future,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 0);

    await tester.tap(
      find.byKey(const ValueKey('uploader-video-preview-picker')),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    picker.complete(
      const PickedVideoFile(
        name: 'late-video.mp4',
        path: 'late-video.mp4',
        sizeBytes: 1024,
        width: 1080,
        height: 1920,
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('ignores a picker error after the uploader is disposed',
      (tester) async {
    final picker = Completer<PickedVideoFile?>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () => picker.future,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 0);

    await tester.tap(
      find.byKey(const ValueKey('uploader-video-preview-picker')),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    picker.completeError(StateError('picker failed after dispose'));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'generates an AI caption from the selected clip and inserts hashtags',
      (tester) async {
    var readinessChecks = 0;
    GenerateRealClipCaptionRequest? requestedRequest;
    CreateUploadRequest? createdUploadRequest;
    String? uploadedFilePath;
    List<String>? requestedKeywords;
    final pickedVideo = _createPickedVideoFixture('real-demo.mp4');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: () async {
              readinessChecks += 1;
            },
            pickVideo: () async => pickedVideo,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'starter-user',
              plan: 'STARTER',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: false,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (request) async {
              createdUploadRequest = request;

              return const UploadResult(
                id: 'ai-upload-1',
                videoS3Key: 'uploads/real-demo.mp4',
                storageProvider: 's3',
              );
            },
            uploadVideoFile: (_, file) async {
              uploadedFilePath = file.path;
            },
            generateRealClipCaption: (request) async {
              requestedRequest = request;
              requestedKeywords = ['guidance:${request.guidance}'];

              return buildRealClipCaptionResult();
            },
          ),
        ),
      ),
    );

    await goToUploaderStep(tester, 0);
    await tester
        .tap(find.byKey(const ValueKey('uploader-video-preview-picker')));
    await tester.pumpAndSettle();

    await _openCaptionOptions(tester, 'uploader-ai-open-panel');
final aiPanel = find.byKey(const ValueKey('uploader-ai-settings-sheet'));
    await tester.ensureVisible(aiPanel);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('uploader-ai-guidance-field')),
      'ขอแบบขายจริงใจ',
    );
    await generateCaption(tester);
    await tester.pumpAndSettle();

    expect(createdUploadRequest?.fileName, 'real-demo.mp4');
    expect(createdUploadRequest?.purpose, 'ai-caption-video');
    expect(createdUploadRequest?.sizeBytes, pickedVideo.sizeBytes);
    expect(uploadedFilePath, pickedVideo.path);
    expect(requestedRequest, isNotNull);
    expect(requestedRequest!.videoS3Key, 'uploads/real-demo.mp4');
    expect(requestedRequest!.videoS3Key, isNot(startsWith('local-preview/')));
    expect(requestedKeywords, contains('guidance:ขอแบบขายจริงใจ'));
    expect(requestedRequest!.selectedFrameKeys, isEmpty);
    expect(requestedRequest!.deleteAfterUse, isTrue);

    final captionField = tester.widget<TextField>(
      find.byKey(const ValueKey('uploader-caption-field')),
    );

    expect(captionField.controller!.text, contains('Generated SEO caption'));
    expect(captionField.controller!.text, contains('#viral'));
    expect(captionField.controller!.text, contains('#postdee'));
    expect(readinessChecks, 0);
  });

  testWidgets('Pro AI captions extract and upload frames for the model to see',
      (tester) async {
    GenerateRealClipCaptionRequest? requestedRequest;
    final createUploadRequests = <CreateUploadRequest>[];
    final pickedVideo = _createPickedVideoFixture('pro-demo.mp4');

    final frameDir =
        Directory.systemTemp.createTempSync('postdee-test-frames-');
    addTearDown(() => frameDir.deleteSync(recursive: true));
    final frame1 = File('${frameDir.path}${Platform.pathSeparator}f1.jpg')
      ..writeAsBytesSync([1, 2, 3, 4]);
    final frame2 = File('${frameDir.path}${Platform.pathSeparator}f2.jpg')
      ..writeAsBytesSync([5, 6, 7, 8]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () async => pickedVideo,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'pro-user',
              plan: 'PRO',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: true,
            ),
            extractFrames: (file, {int maxFrames = aiCaptionMaxFrames}) async =>
                [frame1, frame2],
            createUpload: (request) async {
              createUploadRequests.add(request);
              final isImage = request.contentType.startsWith('image/');

              return UploadResult(
                id: 'u${createUploadRequests.length}',
                videoS3Key: isImage
                    ? 'uploads/frames/${request.fileName}'
                    : 'uploads/pro-demo.mp4',
                storageProvider: 's3',
              );
            },
            uploadVideoFile: (_, __) async {},
            generateRealClipCaption: (request) async {
              requestedRequest = request;

              return buildRealClipCaptionResult();
            },
          ),
        ),
      ),
    );

    await goToUploaderStep(tester, 0);
    await tester
        .tap(find.byKey(const ValueKey('uploader-video-preview-picker')));
    await tester.pumpAndSettle();

    await _openCaptionOptions(tester, 'uploader-ai-open-panel');
final aiPanel = find.byKey(const ValueKey('uploader-ai-settings-sheet'));
    await tester.ensureVisible(aiPanel);
    await tester.pumpAndSettle();

    await generateCaption(tester);
    await tester.pumpAndSettle();

    // The clip plus two frames were uploaded; frame keys are sent to the model.
    final imageUploads = createUploadRequests
        .where((request) => request.contentType.startsWith('image/'))
        .toList();
    expect(imageUploads, hasLength(2));
    expect(requestedRequest, isNotNull);
    expect(requestedRequest!.selectedFrameKeys, [
      'uploads/frames/frame_1.jpg',
      'uploads/frames/frame_2.jpg',
    ]);
    expect(requestedRequest!.deleteAfterUse, isTrue);
    expect(frame1.existsSync(), isFalse);
    expect(frame2.existsSync(), isFalse);
    expect(File(pickedVideo.path).existsSync(), isTrue);
  });

  testWidgets('lets AI infer caption language from the selected clip',
      (tester) async {
    GenerateRealClipCaptionRequest? requestedRequest;
    final pickedVideo = _createPickedVideoFixture('global-demo.mp4');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () async => pickedVideo,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'starter-user',
              plan: 'STARTER',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: false,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (_) async => const UploadResult(
              id: 'global-upload-1',
              videoS3Key: 'uploads/global-demo.mp4',
              storageProvider: 's3',
            ),
            uploadVideoFile: (_, __) async {},
            generateRealClipCaption: (request) async {
              requestedRequest = request;

              return buildRealClipCaptionResult();
            },
          ),
        ),
      ),
    );

    await goToUploaderStep(tester, 0);
    await tester
        .tap(find.byKey(const ValueKey('uploader-video-preview-picker')));
    await tester.pumpAndSettle();

    await _openCaptionOptions(tester, 'uploader-ai-open-panel');
final aiPanel = find.byKey(const ValueKey('uploader-ai-settings-sheet'));
    await tester.ensureVisible(aiPanel);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('uploader-ai-caption-language-field')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-target-market-field')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-lock-preferences')),
        findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('uploader-ai-guidance-field')),
      'ทำแคปชั่นเป็นภาษาญี่ปุ่นสำหรับตลาดญี่ปุ่น',
    );
    await tester.pumpAndSettle();

    await generateCaption(tester);
    await tester.pumpAndSettle();

    expect(requestedRequest, isNotNull);
    expect(requestedRequest!.toJson().containsKey('captionLanguage'), isFalse);
    expect(requestedRequest!.toJson().containsKey('targetMarket'), isFalse);
    expect(requestedRequest!.toJson().containsKey('captionTone'), isFalse);
    expect(
      requestedRequest!.guidance,
      'ทำแคปชั่นเป็นภาษาญี่ปุ่นสำหรับตลาดญี่ปุ่น',
    );
  });

  testWidgets('frames upload AI captions as a real clip workflow',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UploaderScreen(),
        ),
      ),
    );

    await _openCaptionOptions(tester, 'uploader-ai-open-panel');
final aiPanel = find.byKey(const ValueKey('uploader-ai-settings-sheet'));
    await tester.ensureVisible(aiPanel);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('uploader-ai-settings-sheet')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-ai-guidance-field')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-ai-caption-language-field')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-target-market-field')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-lock-preferences')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-tone-viral')), findsNothing);
    expect(find.byKey(const ValueKey('uploader-ai-tone-sales')), findsNothing);
    expect(
        find.byKey(const ValueKey('uploader-ai-prompt-field')), findsNothing);
  });

  testWidgets('requires a selected clip before generating upload AI captions',
      (tester) async {
    var didGenerateCaption = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'starter-user',
              plan: 'STARTER',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            generateCaption: (_) async {
              didGenerateCaption = true;

              return const CaptionResult(
                caption: 'Should not generate',
                hashtags: [],
              );
            },
          ),
        ),
      ),
    );

    await _openCaptionOptions(tester, 'uploader-ai-open-panel');
final aiPanel = find.byKey(const ValueKey('uploader-ai-settings-sheet'));
    await tester.ensureVisible(aiPanel);
    await tester.pumpAndSettle();

    await generateCaption(tester);
    await tester.pumpAndSettle();

    expect(didGenerateCaption, isFalse);
    expect(find.text('เลือกคลิปก่อน แล้ว AI จะเขียนแคปชั่นจากภาพและเสียงในคลิป'),
        findsOneWidget);
  });

  testWidgets('blocks upload AI captions for users without a paid package',
      (tester) async {
    var didGenerateCaption = false;
    var paywallOpens = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () async => const PickedVideoFile(
              name: 'real-demo.mp4',
              path: r'C:\videos\real-demo.mp4',
              sizeBytes: 2048,
            ),
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'basic-user',
              plan: 'BASIC',
              status: 'INACTIVE',
              monthlyPostLimit: 3,
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: true,
              canSchedule: false,
              canUseAiCaptions: false,
              canUseAnalytics: false,
            ),
            openPaywall: (_) async => paywallOpens++,
            generateCaption: (_) async {
              didGenerateCaption = true;

              return const CaptionResult(
                caption: 'Should not generate',
                hashtags: [],
              );
            },
          ),
        ),
      ),
    );

    await goToUploaderStep(tester, 0);
    await tester
        .tap(find.byKey(const ValueKey('uploader-video-preview-picker')));
    await tester.pumpAndSettle();

    await _openCaptionOptions(tester, 'uploader-ai-open-panel');
final aiPanel = find.byKey(const ValueKey('uploader-ai-settings-sheet'));
    await tester.ensureVisible(aiPanel);
    await tester.pumpAndSettle();

    await generateCaption(tester);
    await tester.pumpAndSettle();

    expect(didGenerateCaption, isFalse);
    // A confirmed Basic plan is sent to the packages, not to a dead end.
    expect(paywallOpens, 1);
  });

  testWidgets('blocks scheduled posts for Basic users before uploading',
      (tester) async {
    var subscriptionChecks = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            pickVideo: () async =>
                _createPickedVideoFixture('basic-scheduled.mp4'),
            loadSubscription: () async {
              subscriptionChecks += 1;

              return const SubscriptionStatusResult(
                userId: 'basic-user',
                plan: 'BASIC',
                status: 'INACTIVE',
                monthlyPostLimit: 3,
                phoneVerified: true,
                requiresPhoneVerification: false,
                canUseFreePostQuota: true,
                canSchedule: false,
                canUseAiCaptions: false,
                canUseAnalytics: false,
              );
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);

    await _enterUploadCaption(tester);
    final scheduleButton =
        find.byKey(const ValueKey('uploader-schedule-later'));
    await tester.scrollUntilVisible(
      scheduleButton,
      300,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(scheduleButton);
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('uploader-schedule-summary')), findsNothing);
    expect(subscriptionChecks, 1);
    expect(
      find.text('การตั้งเวลาโพสต์ต้องใช้แพ็กเกจแบบชำระเงิน (Starter ขึ้นไป)'),
      findsOneWidget,
    );
    expect(find.text('กำลังโพสต์...'), findsNothing);
  });

  testWidgets(
      'uses quick day chips and custom time control for scheduled posts',
      (tester) async {
    CreatePostRequest? createdPostRequest;
    var createUploadCalls = 0;
    var uploadCalls = 0;
    var createPostCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            pickVideo: () async =>
                _createPickedVideoFixture('quick-scheduled.mp4'),
            prepareTikTokVideo: testPrepareTikTokVideo,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-starter',
              plan: 'STARTER',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (_) async {
              createUploadCalls += 1;
              return UploadResult(
                id: 'upload-$createUploadCalls',
                videoS3Key: 'uploads/quick-scheduled-$createUploadCalls.mp4',
                storageProvider: 'mock',
              );
            },
            uploadVideoFile: (_, __) async {
              uploadCalls += 1;
              if (uploadCalls == 1) {
                throw const ApiException(
                  'Upload URL expired',
                  statusCode: HttpStatus.forbidden,
                  code: 'UPLOAD_URL_EXPIRED',
                );
              }
            },
            createPost: (request) async {
              createPostCalls += 1;
              createdPostRequest = request;

              return QueuedPostResult(
                id: 'post-quick-scheduled',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: 'QUEUED',
              );
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);

    await _enterUploadCaption(tester);
    final scheduleButton =
        find.byKey(const ValueKey('uploader-schedule-later'));
    await tester.scrollUntilVisible(
      scheduleButton,
      300,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(scheduleButton);
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('uploader-schedule-at-field')), findsNothing);
    expect(find.byKey(const ValueKey('uploader-schedule-day-tomorrow')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-schedule-time-1830')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-schedule-time-2000')),
        findsNothing);
    expect(find.byKey(const ValueKey('uploader-schedule-time-custom')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-schedule-summary')),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(createdPostRequest?.scheduledAt, isNotNull);
    expect(createdPostRequest?.scheduledAt?.toLocal().hour, 18);
    expect(createdPostRequest?.scheduledAt?.toLocal().minute, 30);
    expect(createdPostRequest?.videoS3Key, 'uploads/quick-scheduled-2.mp4');
    expect(createUploadCalls, 2);
    expect(uploadCalls, 2);
    expect(createPostCalls, 1);
  });

  testWidgets('notifies when a Starter scheduled post is created successfully',
      (tester) async {
    QueuedPostResult? notifiedPost;
    CreatePostRequest? createdPostRequest;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            pickVideo: () async =>
                _createPickedVideoFixture('starter-scheduled.mp4'),
            prepareTikTokVideo: testPrepareTikTokVideo,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-starter',
              plan: 'STARTER',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (_) async => const UploadResult(
              id: 'upload-1',
              videoS3Key: 'uploads/scheduled.mp4',
              storageProvider: 'mock',
            ),
            uploadVideoFile: (_, __) async {},
            createPost: (request) async {
              createdPostRequest = request;

              return QueuedPostResult(
                id: 'post-scheduled',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: 'QUEUED',
              );
            },
            onScheduledPostCreated: (post) {
              notifiedPost = post;
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);

    await _enterUploadCaption(tester);
    final scheduleButton =
        find.byKey(const ValueKey('uploader-schedule-later'));
    await tester.scrollUntilVisible(
      scheduleButton,
      300,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(scheduleButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(createdPostRequest?.scheduledAt, isNotNull);
    expect(notifiedPost?.id, 'post-scheduled');
  });

  testWidgets('rejects a scheduled post whose time is already in the past',
      (tester) async {
    var createPostCalls = 0;
    var currentTime = DateTime(2026, 8, 11, 10);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            now: () => currentTime,
            pickVideo: () async =>
                _createPickedVideoFixture('past-scheduled.mp4'),
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-starter',
              plan: 'STARTER',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (_) async => const UploadResult(
              id: 'upload-1',
              videoS3Key: 'uploads/past-scheduled.mp4',
              storageProvider: 'mock',
            ),
            uploadVideoFile: (_, __) async {},
            createPost: (request) async {
              createPostCalls += 1;

              return QueuedPostResult(
                id: 'post-past',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: 'QUEUED',
              );
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);

    await _enterUploadCaption(tester);
    final scheduleButton =
        find.byKey(const ValueKey('uploader-schedule-later'));
    await tester.scrollUntilVisible(
      scheduleButton,
      300,
      scrollable: uploaderScroll,
    );
    await tester.pumpAndSettle();
    await tester.tap(scheduleButton);
    await tester.pumpAndSettle();
    currentTime = DateTime(2026, 8, 13, 10);

    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await tester.pumpAndSettle();
    expect(createPostCalls, 0);
    final expiredNotice = find.text(
        'เวลาเดิมผ่านไปแล้ว เลือกเวลาใหม่หรือเลือกโพสต์เลย');
    expect(expiredNotice, findsOneWidget);
    expect(tester.getRect(expiredNotice).top, greaterThanOrEqualTo(0));
    expect(tester.getRect(expiredNotice).bottom,
        lessThan(tester.getRect(find.byKey(
            const ValueKey('publish-review-confirm'))).top));
    expect(
      find.byKey(const ValueKey('publish-review-confirm')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('uploader-step-review')), findsOneWidget);
  });

  testWidgets('logs safe analytics events when publishing a post',
      (tester) async {
    final events = <RecordedAnalyticsEvent>[];
    final analytics = PostDeeAnalytics(
      isEnabled: true,
      logEvent: (event) async => events.add(event),
    );
    final pickedVideo = _createPickedVideoFixture('analytics-post.mp4');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            analytics: analytics,
            pickVideo: () async => pickedVideo,
            prepareTikTokVideo: testPrepareTikTokVideo,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-basic',
              plan: 'BASIC',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: true,
              canSchedule: false,
              canUseAiCaptions: false,
              canUseAnalytics: false,
            ),
            createUpload: (_) async => const UploadResult(
              id: 'upload-analytics',
              videoS3Key: 'uploads/analytics-post.mp4',
              storageProvider: 'mock',
            ),
            uploadVideoFile: (_, __) async {},
            createPost: (request) async => QueuedPostResult(
              id: 'post-analytics',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED',
            ),
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(
      events.map((event) => event.name),
      containsAllInOrder([
        'video_selected',
        'post_publish_started',
        'post_publish_succeeded',
      ]),
    );
    expect(events.first.parameters, {'has_dimensions': true});

    final started = events.firstWhere(
      (event) => event.name == 'post_publish_started',
    );
    expect(started.parameters, {
      'platform_count': 2,
      'is_scheduled': false,
    });

    final succeeded = events.firstWhere(
      (event) => event.name == 'post_publish_succeeded',
    );
    expect(succeeded.parameters, {
      'platform_count': 2,
      'is_scheduled': false,
    });
  });
  testWidgets('keeps plan status hidden before posting', (tester) async {
    var subscriptionChecks = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            loadSubscription: () async {
              subscriptionChecks += 1;

              return SubscriptionStatusResult(
                userId: 'seller-user',
                plan: subscriptionChecks == 1 ? 'BASIC' : 'PRO',
                status: subscriptionChecks == 1 ? 'INACTIVE' : 'ACTIVE',
                monthlyPostLimit: subscriptionChecks == 1 ? 3 : null,
                usedPostsThisMonth: subscriptionChecks == 1 ? 2 : null,
                remainingPostsThisMonth: subscriptionChecks == 1 ? 1 : null,
                phoneVerified: subscriptionChecks == 1,
                requiresPhoneVerification: false,
                canUseFreePostQuota: subscriptionChecks == 1,
                canSchedule: subscriptionChecks > 1,
                canUseAiCaptions: subscriptionChecks > 1,
                canUseAnalytics: subscriptionChecks > 1,
              );
            },
          ),
        ),
      ),
    );

    expect(subscriptionChecks, 0);
    expect(find.text('สถานะแพ็กเกจ'), findsNothing);
    expect(find.text('รีเฟรชแพ็กเกจ'), findsNothing);
    expect(find.text('แพ็กเกจ: Basic'), findsNothing);
    expect(find.text('แพ็กเกจ: Pro'), findsNothing);
  });

  testWidgets('keeps phone verification requirement hidden before posting',
      (tester) async {
    var subscriptionChecks = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            loadSocialConnections: _loadConnectedSocialConnections,
            loadSubscription: () async {
              subscriptionChecks += 1;

              return const SubscriptionStatusResult(
                userId: 'seller-basic',
                plan: 'BASIC',
                status: 'INACTIVE',
                monthlyPostLimit: 3,
                usedPostsThisMonth: 0,
                remainingPostsThisMonth: 0,
                phoneVerified: false,
                requiresPhoneVerification: true,
                canUseFreePostQuota: false,
                canSchedule: false,
                canUseAiCaptions: false,
                canUseAnalytics: false,
              );
            },
          ),
        ),
      ),
    );

    expect(subscriptionChecks, 0);
    expect(
      find.text('ยืนยันเบอร์โทรก่อนใช้โควต้าโพสต์ฟรี 3 ครั้งต่อเดือน'),
      findsNothing,
    );
  });

  testWidgets('asks for phone verification when posting from Basic free plan',
      (tester) async {
    var subscriptionChecks = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            pickVideo: () async => _createPickedVideoFixture('phone-basic.mp4'),
            loadSubscription: () async {
              subscriptionChecks += 1;

              return const SubscriptionStatusResult(
                userId: 'seller-basic',
                plan: 'BASIC',
                status: 'INACTIVE',
                monthlyPostLimit: 3,
                usedPostsThisMonth: 0,
                remainingPostsThisMonth: 0,
                phoneVerified: false,
                requiresPhoneVerification: true,
                canUseFreePostQuota: false,
                canSchedule: false,
                canUseAiCaptions: false,
                canUseAnalytics: false,
              );
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);

    final postButtonFinder =
        find.byKey(const ValueKey('publish-review-confirm'));

    await tester.scrollUntilVisible(
      postButtonFinder,
      500,
      scrollable: uploaderScroll,
    );
    await tester.ensureVisible(postButtonFinder);
    await tester.pumpAndSettle();
    // The seller reads the channel cards at the bottom before tapping Send.
    await tester.drag(uploaderScroll, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(uploaderScroll).position.pixels,
        greaterThan(0));
    await tester.tap(postButtonFinder);
    await _settlePublishSubmission(tester);

    expect(subscriptionChecks, 1);
    expect(
      find.text('ยืนยันเบอร์โทรก่อน จึงจะใช้เครดิตฟรีได้'),
      findsOneWidget,
    );
    expect(find.text('กำลังโพสต์...'), findsNothing);
    // The message sits at the top of the review; the seller tapped Send far
    // below it, so the form scrolls back up to show why nothing was sent.
    expect(tester.state<ScrollableState>(uploaderScroll).position.pixels, 0);
  });

  testWidgets('shows a friendly plan connection error', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            pickVideo: () async => _createPickedVideoFixture('plan-error.mp4'),
            loadSubscription: () async {
              throw const SocketException('Connection refused');
            },
            uploadVideoFile: (_, __) async {},
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);

    final postButtonFinder =
        find.byKey(const ValueKey('publish-review-confirm'));

    await tester.scrollUntilVisible(
      postButtonFinder,
      500,
      scrollable: uploaderScroll,
    );
    await tester.ensureVisible(postButtonFinder);
    await tester.pumpAndSettle();
    await tester.tap(postButtonFinder);
    await _settlePublishSubmission(tester);

    expect(find.text('เชื่อมต่อ PostDee ไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่'), findsOneWidget);
    expect(find.textContaining('SocketException'), findsNothing);
  });

  testWidgets(
      'blocks unavailable publishing before upload and queue creation',
      (tester) async {
    var readinessChecks = 0;
    var subscriptionChecks = 0;
    var createUploadCalls = 0;
    var uploadCalls = 0;
    var createPostCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () async =>
                _createPickedVideoFixture('publisher-disabled.mp4'),
            checkPublishingReadiness: () async {
              readinessChecks += 1;
              throw const ApiException(
                'Social publishing is temporarily unavailable. Please try again later.',
                statusCode: HttpStatus.serviceUnavailable,
                code: socialPublishingUnavailableCode,
              );
            },
            loadSubscription: () async {
              subscriptionChecks += 1;
              return const SubscriptionStatusResult(
                userId: 'seller-pro',
                plan: 'PRO',
                status: 'ACTIVE',
                phoneVerified: true,
                requiresPhoneVerification: false,
                canUseFreePostQuota: false,
                canSchedule: true,
                canUseAiCaptions: true,
                canUseAnalytics: true,
              );
            },
            createUpload: (_) async {
              createUploadCalls += 1;
              throw StateError('Upload must not be created');
            },
            uploadVideoFile: (_, __) async {
              uploadCalls += 1;
            },
            createPost: (_) async {
              createPostCalls += 1;
              throw StateError('Post must not be created');
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(readinessChecks, 1);
    expect(subscriptionChecks, 0);
    expect(createUploadCalls, 0);
    expect(uploadCalls, 0);
    expect(createPostCalls, 0);
    expect(
      find.text('ระบบรับงานโพสต์ยังไม่เปิดใช้งานในขณะนี้'),
      findsOneWidget,
    );
    expect(
      find.text('วิดีโอยังไม่ได้อัปโหลด กรุณาลองใหม่ภายหลัง'),
      findsOneWidget,
    );
    expect(find.text('ส่งเข้าคิวแล้ว'), findsNothing);
  });

  testWidgets('blocks a selected destination whose account identity is missing',
      (tester) async {
    var readinessChecks = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: () async => const [
              SocialConnectionResult(platform: 'TIKTOK', connected: true),
            ],
            pickVideo: () async =>
                _createPickedVideoFixture('missing-target.mp4'),
            checkPublishingReadiness: () async => readinessChecks += 1,
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester, openReview: false);
    final review = find.byKey(const ValueKey('uploader-progress-3'));
    await tester.ensureVisible(review);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    expect(find.byKey(const ValueKey('publish-review-confirm')), findsNothing);
    expect(readinessChecks, 0);
    expect(find.textContaining('หรือเชื่อมต่ออีกครั้ง'),
        findsOneWidget);
  });

  testWidgets('blocks an old API before upload and queue creation',
      (tester) async {
    var subscriptionChecks = 0;
    var createUploadCalls = 0;
    var uploadCalls = 0;
    var createPostCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () async => _createPickedVideoFixture('old-api.mp4'),
            checkPublishingReadiness: () async {
              throw const ApiException(
                'ระบบโพสต์ยังไม่รองรับการตั้งค่าช่องทางรุ่นนี้ กรุณาอัปเดต PostDee API ก่อนลองใหม่',
                code: platformSettingsUnsupportedCode,
              );
            },
            loadSubscription: () async {
              subscriptionChecks += 1;
              return const SubscriptionStatusResult(
                userId: 'seller-pro',
                plan: 'PRO',
                status: 'ACTIVE',
                phoneVerified: true,
                requiresPhoneVerification: false,
                canUseFreePostQuota: false,
                canSchedule: true,
                canUseAiCaptions: true,
                canUseAnalytics: true,
              );
            },
            createUpload: (_) async {
              createUploadCalls += 1;
              throw StateError('Upload must not be created');
            },
            uploadVideoFile: (_, __) async {
              uploadCalls += 1;
            },
            createPost: (_) async {
              createPostCalls += 1;
              throw StateError('Post must not be created');
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(subscriptionChecks, 0);
    expect(createUploadCalls, 0);
    expect(uploadCalls, 0);
    expect(createPostCalls, 0);
    expect(find.textContaining('อัปเดต PostDee API'), findsWidgets);
    expect(find.text('รับรายการแล้ว'), findsNothing);
  });

  testWidgets(
      'maps the post fail-fast race without showing a stale queued success',
      (tester) async {
    var readinessChecks = 0;
    var createUploadCalls = 0;
    var uploadCalls = 0;
    var createPostCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            pickVideo: () async =>
                _createPickedVideoFixture('publisher-stopped-later.mp4'),
            prepareTikTokVideo: testPrepareTikTokVideo,
            checkPublishingReadiness: () async {
              readinessChecks += 1;
            },
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-pro',
              plan: 'PRO',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: true,
            ),
            createUpload: (_) async {
              createUploadCalls += 1;
              return const UploadResult(
                id: 'upload-before-stop',
                videoS3Key: 'uploads/seller/upload-before-stop/clip.mp4',
                storageProvider: 'mock',
              );
            },
            uploadVideoFile: (_, __) async {
              uploadCalls += 1;
            },
            createPost: (_) async {
              createPostCalls += 1;
              throw const ApiException(
                'Social publishing is temporarily unavailable. Please try again later.',
                statusCode: HttpStatus.serviceUnavailable,
                code: socialPublishingUnavailableCode,
              );
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(readinessChecks, 1);
    expect(createUploadCalls, 1);
    expect(uploadCalls, 1);
    expect(createPostCalls, 1);
    expect(
      find.text('ระบบรับงานโพสต์ยังไม่เปิดใช้งานในขณะนี้'),
      findsOneWidget,
    );
    expect(
      find.text(
        'ยังไม่ได้สร้างโพสต์ และไฟล์วิดีโออาจถูกอัปโหลดไว้ชั่วคราว กรุณาลองใหม่ภายหลัง',
      ),
      findsOneWidget,
    );
    expect(find.text('ส่งเข้าคิวแล้ว'), findsNothing);
    expect(find.textContaining('จัดคิวโพสต์'), findsNothing);
  });

  testWidgets(
      'stops before uploading when post credits cannot cover every channel',
      (tester) async {
    var subscriptionChecks = 0;
    var createUploadCalls = 0;
    var createPostCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            pickVideo: () async =>
                _createPickedVideoFixture('one-credit-left.mp4'),
            prepareTikTokVideo: testPrepareTikTokVideo,
            loadSubscription: () async {
              subscriptionChecks += 1;
              return const SubscriptionStatusResult(
                userId: 'seller-starter',
                plan: 'STARTER',
                status: 'ACTIVE',
                monthlyPostLimit: 120,
                usedPostsThisMonth: 119,
                remainingPostsThisMonth: 1,
                availablePostUnits: 1,
                phoneVerified: true,
                canSchedule: true,
                canUseAiCaptions: true,
                canUseAnalytics: false,
              );
            },
            createUpload: (_) async {
              createUploadCalls += 1;
              return const UploadResult(
                id: 'upload-without-credit',
                videoS3Key: 'uploads/seller/one-credit-left.mp4',
                storageProvider: 'mock',
              );
            },
            uploadVideoFile: (_, __) async {},
            createPost: (_) async {
              createPostCalls += 1;
              throw StateError('A post must not be created without credits');
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(subscriptionChecks, greaterThanOrEqualTo(1));
    expect(createUploadCalls, 0);
    expect(createPostCalls, 0);
    expect(find.text(postCreditShortageMessage), findsOneWidget);
    expect(
        find.text(
            'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่'),
        findsNothing);
  });

  testWidgets(
      'server post limit explains credits instead of the internet connection',
      (tester) async {
    var createPostCalls = 0;
    final accepted = <QueuedPostResult>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            pickVideo: () async =>
                _createPickedVideoFixture('server-post-limit.mp4'),
            prepareTikTokVideo: testPrepareTikTokVideo,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-pro',
              plan: 'PRO',
              status: 'ACTIVE',
              phoneVerified: true,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (_) async => const UploadResult(
              id: 'upload-server-limit',
              videoS3Key: 'uploads/seller/server-post-limit.mp4',
              storageProvider: 'mock',
            ),
            uploadVideoFile: (_, __) async {},
            onPostAccepted: accepted.add,
            createPost: (_) async {
              createPostCalls += 1;
              throw const ApiException(
                'Pro included monthly post units and available purchased credits are exhausted',
                statusCode: 402,
                code: 'POST_LIMIT_REACHED',
              );
            },
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(createPostCalls, 1);
    expect(accepted, isEmpty);
    expect(find.text(postCreditShortageMessage), findsWidgets);
    expect(
        find.text(
            'เกิดข้อผิดพลาดระหว่างส่งโพสต์ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่'),
        findsNothing);
  });

  testWidgets('reports an accepted immediate post to the app shell',
      (tester) async {
    final accepted = <QueuedPostResult>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            pickVideo: () async => _createPickedVideoFixture('accepted.mp4'),
            prepareTikTokVideo: testPrepareTikTokVideo,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-pro',
              plan: 'PRO',
              status: 'ACTIVE',
              phoneVerified: true,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: false,
            ),
            createUpload: (_) async => const UploadResult(
              id: 'upload-accepted',
              videoS3Key: 'uploads/seller/accepted.mp4',
              storageProvider: 'mock',
            ),
            uploadVideoFile: (_, __) async {},
            onPostAccepted: accepted.add,
            createPost: (request) async => QueuedPostResult(
              id: 'post-accepted',
              videoS3Key: request.videoS3Key,
              platforms: request.platforms,
              status: 'QUEUED',
            ),
          ),
        ),
      ),
    );

    await _pickVideoFromPreview(tester);
    await _enterUploadCaption(tester);
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(accepted.map((post) => post.id), ['post-accepted']);
  });

  testWidgets('posts a landscape clip instead of blocking it as not 9:16',
      (tester) async {
    final videoFile = File('test/uploader_screen_test.dart').absolute;
    var uploadRequests = 0;
    final posts = <CreatePostRequest>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            checkPublishingReadiness: _publishingReady,
            loadSocialConnections: _loadConnectedSocialConnections,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-pro',
              plan: 'PRO',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: true,
            ),
            pickVideo: () async => PickedVideoFile(
              name: 'landscape-demo.mp4',
              path: videoFile.path,
              sizeBytes: videoFile.lengthSync(),
              width: 1920,
              height: 1080,
            ),
            prepareTikTokVideo: testPrepareTikTokVideo,
            createUpload: (_) async {
              uploadRequests += 1;
              return UploadResult(
                id: 'upload-landscape-$uploadRequests',
                videoS3Key: 'uploads/landscape-demo-$uploadRequests.mp4',
                storageProvider: 'mock',
              );
            },
            uploadVideoFile: (_, __) async {},
            createPost: (request) async {
              posts.add(request);
              return QueuedPostResult(
                id: 'post-landscape',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: 'QUEUED',
              );
            },
          ),
        ),
      ),
    );

    await goToUploaderStep(tester, 0);
    final pickVideoButton =
        find.byKey(const ValueKey('uploader-video-preview-picker'));

    await tester.ensureVisible(pickVideoButton);
    await tester.pump();
    await tester.tap(pickVideoButton);
    await tester.pump();

    expect(find.text('landscape-demo.mp4'), findsOneWidget);
    await _enterUploadCaption(tester);
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(find.text('ใช้วิดีโอแนวตั้ง 9:16 เช่น 1080x1920'), findsNothing);
    expect(find.text('สัดส่วนวิดีโอไม่ใช่ 9:16'), findsNothing);
    expect(uploadRequests, greaterThanOrEqualTo(1));
    expect(posts, hasLength(1));
  });

  testWidgets('posts a clip handed in via initialVideoPath without re-picking',
      (tester) async {
    final directory = Directory.systemTemp.createTempSync('postdee-initial-');
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });
    final videoFile =
        File('${directory.path}${Platform.pathSeparator}edited.mp4');
    videoFile.writeAsBytesSync(List<int>.filled(2048, 1));

    CreatePostRequest? postRequest;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UploaderScreen(
            probePublishMedia: probeValidPublishMedia,
            loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
            draftStore: TestPublishDraftStore(),
            loadSocialConnections: _loadConnectedSocialConnections,
            checkPublishingReadiness: _publishingReady,
            initialVideoPath: videoFile.path,
            initialVideoName: 'edited.mp4',
            initialVideoSizeBytes: 2048,
            prepareTikTokVideo: testPrepareTikTokVideo,
            loadSubscription: () async => const SubscriptionStatusResult(
              userId: 'seller-pro',
              plan: 'PRO',
              status: 'ACTIVE',
              phoneVerified: true,
              requiresPhoneVerification: false,
              canUseFreePostQuota: false,
              canSchedule: true,
              canUseAiCaptions: true,
              canUseAnalytics: true,
            ),
            createUpload: (_) async => const UploadResult(
              id: 'upload-edited',
              videoS3Key: 'uploads/edited.mp4',
              storageProvider: 'mock',
            ),
            uploadVideoFile: (_, __) async {},
            createPost: (request) async {
              postRequest = request;
              return QueuedPostResult(
                id: 'post-edited',
                videoS3Key: request.videoS3Key,
                platforms: request.platforms,
                status: 'QUEUED',
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The handed-over clip is already loaded — no gallery re-pick needed.
    // The post opens on the channels step; the clip step shows the clip.
    await goToUploaderStep(tester, 0);
    expect(find.text('edited.mp4'), findsWidgets);

    await _enterUploadCaption(tester, caption: 'แคปชั่นคลิปที่ตัดแล้ว');
    await tester.tap(find.byKey(const ValueKey('uploader-sticky-post-button')));
    await _settlePublishSubmission(tester);

    expect(postRequest, isNotNull);
    expect(postRequest!.videoS3Key, 'uploads/edited.mp4');
  });

  for (final width in const [360.0, 393.0]) {
    for (final textScale in const [1.45, 2.0]) {
      testWidgets(
          'keeps uploader content above the footer at ${width}dp and ${textScale}x text',
          (tester) async {
        tester.view.physicalSize = Size(width, 852);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final video =
            _createPickedVideoFixture('sticky-footer-$width-$textScale.mp4');
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: UploaderScreen(
                probePublishMedia: probeValidPublishMedia,
                loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
                draftStore: TestPublishDraftStore(),
                loadSocialConnections: () async => const [],
                initialVideoPath: video.path,
                initialVideoName: video.name,
                initialVideoSizeBytes: video.sizeBytes,
                initialVideoWidth: video.width,
                initialVideoHeight: video.height,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('uploader-save-draft-button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            'บันทึกร่างในเครื่องแล้ว ยังไม่โพสต์และไม่ใช้เครดิตโพสต์',
          ),
          findsOneWidget,
        );

        await goToUploaderStep(tester, 0);
        final scroll = find.byKey(const ValueKey('uploader-scroll'));
        final scrollable = find.descendant(
          of: scroll,
          matching: find.byType(Scrollable),
        );
        final scrollPosition =
            tester.state<ScrollableState>(scrollable).position;
        // Large-text children can finish their lazy layout after the first
        // jump and extend the scroll range, so settle at the final extent.
        for (var attempt = 0; attempt < 3; attempt += 1) {
          scrollPosition.jumpTo(scrollPosition.maxScrollExtent);
          await tester.pumpAndSettle();
        }

        // The duration guide is the final item below the clip's readiness
        // notices, including when the text size increases.
        final finalItem = tester.getRect(
          find.byKey(const ValueKey('video-duration-guide')),
        );
        final footer = tester.getRect(
          find.byKey(const ValueKey('uploader-sticky-action-bar')),
        );
        expect(finalItem.bottom, lessThanOrEqualTo(footer.top));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
