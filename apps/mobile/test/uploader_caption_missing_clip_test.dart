import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

// Android empties the app's cache folder when the phone runs low on storage.
// Builds before 2026-12-12 kept the picked clip's copy there, so it could
// vanish while the seller was still writing the post (Pixel_8, Staging 12326):
// a caption the server had already charged for never showed, or its "use this
// caption" did nothing, and the draft could not be saved.

const _generate = ValueKey('uploader-ai-generate-button');
const _captionField = ValueKey('uploader-caption-field');
const _choiceSheet = ValueKey('uploader-shared-ai-preview');
const _clipGone =
    'ไฟล์คลิปในเครื่องหายไป เลือกคลิปเดิมอีกครั้ง ข้อความที่เขียนไว้ยังอยู่';

RealClipCaptionResult _answer(String caption,
        {List<String> options = const [], bool isFallback = false}) =>
    RealClipCaptionResult(
      caption: caption,
      isFallback: isFallback,
      captionOptions: options,
      hooks: const [],
      hashtags: const [],
      seoKeywords: const [],
      searchTitle: '',
      source: const RealClipCaptionSource(
        videoS3Key: 'uploads/owner-a/video/clip.mp4',
        mode: 'VIDEO',
        selectedFrameCount: 0,
      ),
      quota: RealClipCaptionQuota(
        limit: 50,
        usedThisMonth: 13,
        remainingThisMonth: 37,
        charged: !isFallback,
      ),
    );

class _Fixture {
  _Fixture() {
    directory = Directory.systemTemp.createTempSync('caption-missing-clip-');
    video = File('${directory.path}/clip.mp4')
      ..writeAsBytesSync(List.filled(512, 1));
  }

  late final Directory directory;
  late final File video;
  final drafts = TestPublishDraftStore(ownerUserId: 'owner-a');
  final requests = <GenerateRealClipCaptionRequest>[];

  /// Answers for the AI requests, in order.
  final answers = <Future<RealClipCaptionResult>>[];

  /// Android's low-storage purge, as seen by the app: the copy is gone.
  void purge() {
    if (video.existsSync()) video.deleteSync();
  }

  void dispose() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  }
}

Future<void> _mount(WidgetTester tester, _Fixture fixture) async {
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
          body: UploaderScreen(
        loadCaptionQuota: () async => const CaptionQuotaResult(
            plan: 'STARTER',
            quota: RealClipCaptionQuota(
                limit: 50,
                usedThisMonth: 12,
                remainingThisMonth: 38,
                addonRemaining: 0,
                availableGenerations: 38)),
        draftStore: fixture.drafts,
        probePublishMedia: probeValidPublishMedia,
        loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
        initialVideoPath: fixture.video.path,
        initialVideoName: 'clip.mp4',
        initialVideoSizeBytes: 512,
        initialVideoWidth: 1080,
        initialVideoHeight: 1920,
        loadSocialConnections: () async => const [],
        enableRevenueCatBilling: false,
        loadSubscription: () async => const SubscriptionStatusResult(
            userId: 'owner-a',
            plan: 'STARTER',
            status: 'ACTIVE',
            canUseAiCaptions: true,
            canSchedule: true,
            canUseAnalytics: false),
        extractFrames: (_, {maxFrames = 10}) async => const <File>[],
        createUpload: (request) async => const UploadResult(
            id: 'upload-1',
            videoS3Key: 'uploads/owner-a/video/clip.mp4',
            storageProvider: 'mock'),
        uploadVideoFile: (_, __) async {},
        generateRealClipCaption: (request) {
          fixture.requests.add(request);
          return fixture.answers.removeAt(0);
        },
      ))));
  await tester.pumpAndSettle();
}

Future<void> _openCaptionStep(WidgetTester tester) async {
  await goToUploaderStep(tester, 1);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.byKey(_generate), 160,
      scrollable: uploaderMainScroll);
  await Scrollable.ensureVisible(tester.element(find.byKey(_generate)),
      alignment: .5);
  await tester.pumpAndSettle();
}

Future<void> _tapGenerate(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(_generate));
  await tester.pump();
  await tester.tap(find.byKey(_generate));
  await tester.pump();
}

/// Waits, frame by frame, until the app has sent its AI request.
Future<void> _untilRequested(
    WidgetTester tester, _Fixture fixture, int count) async {
  for (var frame = 0; frame < 200 && fixture.requests.length < count; frame++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(fixture.requests, hasLength(count));
}

String _caption(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(_captionField)).controller!.text;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppTheme.applyThemeMode(ThemeMode.light);
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(
        AuthSession.authenticated(userId: 'owner-a', idToken: 'token-a'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets(
      'a charged answer that lands after the clip copy vanished still offers '
      'its choices and applies one', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _mount(tester, fixture);
    await _openCaptionStep(tester);

    await _tapGenerate(tester);
    await _untilRequested(tester, fixture, 1);
    fixture.purge();
    answer.complete(_answer('แคปชั่นหนึ่ง', options: ['แคปชั่นสอง']));
    await tester.pumpAndSettle();

    expect(find.byKey(_choiceSheet), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-option-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-apply')));
    await tester.pumpAndSettle();

    expect(find.byKey(_choiceSheet), findsNothing);
    expect(_caption(tester), 'แคปชั่นสอง');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a single charged answer for an empty box fills it even when the clip '
      'copy vanished', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _mount(tester, fixture);
    await _openCaptionStep(tester);

    await _tapGenerate(tester);
    await _untilRequested(tester, fixture, 1);
    fixture.purge();
    answer.complete(_answer('แคปชั่นเดียว'));
    await tester.pumpAndSettle();

    expect(_caption(tester), 'แคปชั่นเดียว');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      '"use this caption" still fills the box when the clip copy vanished '
      'while the choices were open', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.answers
        .add(Future.value(_answer('แคปชั่นหนึ่ง', options: ['แคปชั่นสอง'])));
    await _mount(tester, fixture);
    await _openCaptionStep(tester);

    await _tapGenerate(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(_choiceSheet), findsOneWidget);

    fixture.purge();
    await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-apply')));
    await tester.pumpAndSettle();

    expect(_caption(tester), 'แคปชั่นหนึ่ง');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a new answer clears the earlier "AI could not analyse the clip" note',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    fixture.answers
      ..add(Future.value(_answer('ข้อความสำรอง', isFallback: true)))
      ..add(Future.value(_answer('แคปชั่นหนึ่ง', options: ['แคปชั่นสอง'])));
    await _mount(tester, fixture);
    await _openCaptionStep(tester);

    await _tapGenerate(tester);
    await tester.pumpAndSettle();
    final note = find.textContaining('AI วิเคราะห์คลิปไม่สำเร็จ');
    expect(note, findsOneWidget);

    await _tapGenerate(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(_choiceSheet), findsOneWidget);
    expect(note, findsNothing);

    // Closing the choices without picking one keeps the note away too.
    await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-close')));
    await tester.pumpAndSettle();
    expect(note, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('asking AI after the clip copy vanished says how to go on',
      (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    fixture.purge();
    await _openCaptionStep(tester);

    await _tapGenerate(tester);
    await tester.pumpAndSettle();

    expect(fixture.requests, isEmpty);
    expect(find.text(_clipGone), findsOneWidget);
    expect(find.text('ไม่พบไฟล์วิดีโอในเครื่อง'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'saving a draft after the clip copy vanished says the clip is gone, '
      'not that none was chosen', (tester) async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);
    await _mount(tester, fixture);
    await goToUploaderStep(tester, 1);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(_captionField), 'ข้อความที่เขียนเอง');
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    fixture.purge();

    final save = find.byKey(const ValueKey('uploader-save-draft-button'));
    await tester.ensureVisible(save);
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    tester.state<ScrollableState>(uploaderMainScroll).position.jumpTo(0);
    await tester.pumpAndSettle();

    expect(find.text(_clipGone), findsOneWidget);
    expect(find.text('เลือกวิดีโอจากเครื่องก่อนบันทึกร่าง'), findsNothing);
    expect(_caption(tester), 'ข้อความที่เขียนเอง');
    expect(tester.takeException(), isNull);
  });
}
