import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/captions/caption_tier_store.dart';
import 'package:postdee_mobile/features/uploader/clip_frame_extractor.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/caption_test_navigation.dart';
import 'support/drafts_grid_test_actions.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_keep_post_test_actions.dart';
import 'support/uploader_wizard_test_navigation.dart';

// Every seller action that would throw away a running AI caption asks the
// same price question as the Cancel button and, when confirmed, runs the
// same charged cancel before the action goes on. Causes the seller did not
// choose still only close the request.

const _open = 'เปิดหน้าสร้างโพสต์';
const _close = ValueKey('uploader-close');
const _cancel = ValueKey('uploader-ai-cancel-button');
const _captionField = ValueKey('uploader-caption-field');
const _sheet = ValueKey('uploader-ai-cancel-sheet');
const _keepWaiting = ValueKey('uploader-ai-cancel-keep-waiting');
const _confirm = ValueKey('uploader-ai-cancel-confirm');
const _exitDialog = ValueKey('uploader-exit-dialog');
const _changeClip = ValueKey('uploader-video-preview-picker');
const _openDrafts = ValueKey('uploader-open-drafts');
const _title = 'ยกเลิกตอนนี้จะเสีย 1 เครดิต';
const _body =
    'AI ยังเขียนแคปชั่นไม่เสร็จ ถ้ายกเลิก คุณจะไม่ได้แคปชั่นนี้ และไม่ได้เครดิตคืน';
const _chargedNote = 'ยกเลิกแล้ว ข้อความเดิมยังอยู่ ใช้ไป 1 เครดิต';
const _draftId = 'draft-saved';
const _draftCaption = 'ข้อความจากฉบับร่าง';

typedef _CancelCall = ({String id, bool requestSent, String tier, int credits});

RealClipCaptionResult _result(String caption) => RealClipCaptionResult.fromJson({
      'caption': caption,
      'captionOptions': <String>[],
      'hooks': <String>[],
      'hashtags': <String>[],
      'seoKeywords': <String>[],
      'searchTitle': caption,
      'source': {
        'videoS3Key': 'uploads/owner-a/clip.mp4',
        'mode': 'AUDIO_WITH_FRAMES',
        'selectedFrameCount': 1
      },
      'quota': {
        'limit': 50,
        'usedThisMonth': 13,
        'remainingThisMonth': 37,
        'addonRemaining': 0,
        'availableGenerations': 37,
        'requestedCredits': 1,
        'chargedCredits': 1
      },
    });

File _tempFile(String name, int size) {
  final directory = Directory.systemTemp.createTempSync('caption-leave-');
  addTearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });
  return File('${directory.path}/$name')
    ..writeAsBytesSync(List.filled(size, 3));
}

String _submissionRequestId(String seed) {
  final encoded = seed.codeUnits
      .map((value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
  return 'submit_${(encoded + List.filled(64, '0').join()).substring(0, 64)}';
}

class _MemoryTierStore implements CaptionTierStore {
  @override
  Future<String> load(String ownerUserId) async => captionTierStandard;
  @override
  Future<void> save(String ownerUserId, String tier) async {}
}

class _Fixture {
  _Fixture({bool withDraft = false}) {
    if (withDraft) {
      final video = _tempFile('draft.mp4', 512);
      store.drafts[_draftId] = PublishDraft(
        version: publishDraftManifestVersion,
        id: _draftId,
        ownerUserId: 'owner-a',
        submissionRequestId: _submissionRequestId(_draftId),
        createdAt: DateTime.utc(2026, 8, 11, 1),
        updatedAt: DateTime.utc(2026, 8, 11, 2),
        videoPath: video.path,
        videoName: 'draft.mp4',
        videoSizeBytes: video.lengthSync(),
        videoWidth: 1080,
        videoHeight: 1920,
        caption: _draftCaption,
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: const {},
      );
    }
  }

  final store = TestPublishDraftStore(ownerUserId: 'owner-a');

  /// Each generate call takes the next answer; an empty queue never answers.
  final answers = Queue<Future<RealClipCaptionResult>>();
  Completer<void>? uploadGate;
  final requests = <GenerateRealClipCaptionRequest>[];
  final cancelCalls = <_CancelCall>[];
  int pickerOpens = 0;

  /// What the server-side Cancel answers; a test may hold it open or throw.
  Future<CaptionGenerationCancelResult> Function() onCancel = () async =>
      const CaptionGenerationCancelResult(cancelled: true, chargedCredits: 1);

  Widget app() {
    final video = _tempFile('clip.mp4', 512);
    final other = _tempFile('other.mp4', 512);
    return MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('th'),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    body: SafeArea(child: _uploader(video, other)),
                  ),
                ),
              ),
              child: const Text(_open),
            ),
          ),
        ),
      ),
    );
  }

  Widget _uploader(File video, File other) => UploaderScreen(
        fullScreen: true,
        loadCaptionQuota: () async => const CaptionQuotaResult(
          plan: 'STARTER',
          quota: RealClipCaptionQuota(
              limit: 50,
              usedThisMonth: 12,
              remainingThisMonth: 38,
              addonRemaining: 0,
              availableGenerations: 38),
        ),
        captionTierStore: _MemoryTierStore(),
        draftStore: store,
        probePublishMedia: probeValidPublishMedia,
        loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
        initialVideoPath: video.path,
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
        extractFrames: (_, {int maxFrames = aiCaptionMaxFrames}) async =>
            [_tempFile('frame_1.jpg', 64)],
        createUpload: (request) async => UploadResult(
          id: 'upload-${request.fileName}',
          videoS3Key: 'uploads/owner-a/${request.fileName}',
          storageProvider: 'mock',
        ),
        uploadVideoFile: (_, __) async {
          final gate = uploadGate;
          if (gate != null) await gate.future;
        },
        pickVideo: () async {
          pickerOpens++;
          return PickedVideoFile(
              name: 'other.mp4',
              path: other.path,
              sizeBytes: 512,
              width: 1080,
              height: 1920);
        },
        generateRealClipCaption: (request) {
          requests.add(request);
          return answers.isEmpty
              ? Completer<RealClipCaptionResult>().future
              : answers.removeFirst();
        },
        cancelRealClipCaption: (id,
            {required requestSent,
            required captionTier,
            required expectedCredits}) {
          cancelCalls.add((
            id: id,
            requestSent: requestSent,
            tier: captionTier,
            credits: expectedCredits
          ));
          return onCancel();
        },
      );
}

/// The wait keeps animating, so sheets are given time instead of settling.
Future<void> _pumpSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _openUploader(WidgetTester tester, _Fixture fixture) async {
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(fixture.app());
  await tester.tap(find.text(_open));
  await tester.pumpAndSettle();
  expect(find.byKey(_close), findsOneWidget);
}

/// Opens the create-post screen and starts a caption; with [uploading] the
/// clip upload is held so the paid request has not been sent yet. The form
/// is saved as a draft first, so leaving asks nothing else unless [typed]
/// text changed it afterwards.
Future<void> _startCaption(WidgetTester tester, _Fixture fixture,
    {bool uploading = false, String? typed}) async {
  if (uploading) fixture.uploadGate = Completer<void>();
  await _openUploader(tester, fixture);
  await goToUploaderStep(tester, 1);
  await tester.tap(find.byKey(const ValueKey('uploader-save-draft-button')));
  await tester.pumpAndSettle();
  if (typed != null) {
    await tester.enterText(find.byKey(_captionField), typed);
    await tester.pumpAndSettle();
  }
  await generateCaption(tester, settle: false);
  await tester.pump(const Duration(milliseconds: 100));
  expect(find.byKey(_cancel), findsOneWidget);
  if (uploading) {
    expect(fixture.requests, isEmpty);
  } else {
    expect(fixture.requests, hasLength(1));
  }
}

bool Function() _watchClose(_Fixture fixture) {
  var closed = false;
  unawaited(fixture.requests.single.cancelSignal!.then((_) => closed = true));
  return () => closed;
}

Future<void> _tapClose(WidgetTester tester) async {
  await tester.tap(find.byKey(_close));
  await _pumpSheet(tester);
}

Future<void> _choose(WidgetTester tester, Key choice) async {
  await tester.ensureVisible(find.byKey(choice));
  await tester.tap(find.byKey(choice));
  await _pumpSheet(tester);
}

Future<void> _finishExit(WidgetTester tester) async {
  await tester.pump();
  await tester.pumpAndSettle();
}

String _caption(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(_captionField)).controller!.text;

bool _uploaderShown() => find.byType(UploaderScreen).evaluate().isNotEmpty;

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

  testWidgets('Close while the AI writes asks the price first', (tester) async {
    final fixture = _Fixture();
    await _startCaption(tester, fixture);
    final closed = _watchClose(fixture);

    await _tapClose(tester);
    expect(find.byKey(_sheet), findsOneWidget);
    expect(find.text(_title), findsOneWidget);
    expect(find.text(_body), findsOneWidget);
    expect(fixture.cancelCalls, isEmpty);
    expect(_uploaderShown(), isTrue);
    expect(closed(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keep waiting after Close stays and the answer still lands',
      (tester) async {
    final fixture = _Fixture();
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _startCaption(tester, fixture);
    final closed = _watchClose(fixture);

    await _tapClose(tester);
    await _choose(tester, _keepWaiting);
    expect(find.byKey(_sheet), findsNothing);
    expect(find.byKey(_exitDialog), findsNothing);
    expect(_uploaderShown(), isTrue);
    expect(find.byKey(_cancel), findsOneWidget);
    expect(closed(), isFalse);

    answer.complete(_result('แคปชั่นจาก AI'));
    await tester.pumpAndSettle();
    expect(_caption(tester), 'แคปชั่นจาก AI');
    expect(_uploaderShown(), isTrue);
    expect(fixture.cancelCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'confirming after Close waits for the server, then leaves straight out '
      'when nothing was typed', (tester) async {
    final fixture = _Fixture();
    final held = Completer<CaptionGenerationCancelResult>();
    fixture.onCancel = () => held.future;
    await _startCaption(tester, fixture);
    final request = fixture.requests.single;
    final closed = _watchClose(fixture);

    await _tapClose(tester);
    await _choose(tester, _confirm);
    expect(fixture.cancelCalls, [
      (
        id: request.clientRequestId!,
        requestSent: true,
        tier: captionTierStandard,
        credits: 1
      )
    ]);
    // Still here with the request open: a close reaching the server first
    // would be refunded instead.
    expect(_uploaderShown(), isTrue);
    expect(closed(), isFalse);

    held.complete(
        const CaptionGenerationCancelResult(cancelled: true, chargedCredits: 1));
    await _finishExit(tester);
    expect(closed(), isTrue);
    // This fixture's form is unchanged, so no save question comes first.
    expect(find.byKey(_exitDialog), findsNothing);
    expect(_uploaderShown(), isFalse);
    expect(find.text(_open), findsOneWidget);
    expect(fixture.cancelCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'confirming after Close with typed text asks to save after the cancel',
      (tester) async {
    final fixture = _Fixture();
    await _startCaption(tester, fixture, typed: 'ข้อความของร้าน');
    final closed = _watchClose(fixture);

    await _tapClose(tester);
    await _choose(tester, _confirm);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(closed(), isTrue);
    expect(fixture.cancelCalls, hasLength(1));
    expect(find.byKey(_exitDialog), findsOneWidget);
    await tester.tap(find.text('ออกโดยไม่บันทึก'));
    await _finishExit(tester);
    expect(_uploaderShown(), isFalse);
    expect(fixture.cancelCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'confirming after Close while the clip uploads never sends the paid '
      'request and then leaves', (tester) async {
    final fixture = _Fixture();
    await _startCaption(tester, fixture, uploading: true);

    await _tapClose(tester);
    expect(find.text(_title), findsOneWidget);
    await _choose(tester, _confirm);
    fixture.uploadGate!.complete();
    await _finishExit(tester);
    expect(fixture.cancelCalls, hasLength(1));
    expect(fixture.cancelCalls.single.requestSent, isFalse);
    expect(fixture.cancelCalls.single.credits, 1);
    expect(fixture.requests, isEmpty,
        reason: 'A cancelled caption must never start the paid request');
    expect(_uploaderShown(), isFalse);
    expect(tester.takeException(), isNull);
  });

  // Channels are the first step: system back there asks to leave, as Close
  // does. From the clip step it only walks back to the channels.
  testWidgets('system back at the first step (channels) behaves like Close',
      (tester) async {
    final fixture = _Fixture();
    await _startCaption(tester, fixture);
    final closed = _watchClose(fixture);
    await goToUploaderStep(tester, 0);
    await tester.binding.handlePopRoute();
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    expect(find.byKey(const ValueKey('uploader-step-platforms')),
        findsOneWidget);
    expect(closed(), isFalse);

    await tester.binding.handlePopRoute();
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsOneWidget);
    expect(fixture.cancelCalls, isEmpty);
    expect(closed(), isFalse);

    await _choose(tester, _confirm);
    await _finishExit(tester);
    expect(fixture.cancelCalls.single.requestSent, isTrue);
    expect(closed(), isTrue);
    expect(_uploaderShown(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'system back at the caption step only goes back and the caption keeps '
      'running', (tester) async {
    final fixture = _Fixture();
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _startCaption(tester, fixture);
    final closed = _watchClose(fixture);

    await tester.binding.handlePopRoute();
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    expect(find.byKey(const ValueKey('uploader-step-video')), findsOneWidget);
    expect(closed(), isFalse);

    answer.complete(_result('แคปชั่นจาก AI'));
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    expect(_caption(tester), 'แคปชั่นจาก AI');
    expect(fixture.cancelCalls, isEmpty);
    expect(_uploaderShown(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'picking another clip asks first; keep waiting never opens the picker, '
      'confirming opens it after the cancel', (tester) async {
    final fixture = _Fixture();
    final held = Completer<CaptionGenerationCancelResult>();
    fixture.onCancel = () => held.future;
    await _startCaption(tester, fixture);
    final closed = _watchClose(fixture);
    await goToUploaderStep(tester, 0);

    await tester.ensureVisible(find.byKey(_changeClip));
    await tester.tap(find.byKey(_changeClip));
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsOneWidget);
    await _choose(tester, _keepWaiting);
    expect(fixture.pickerOpens, 0);
    expect(closed(), isFalse);

    await tester.ensureVisible(find.byKey(_changeClip));
    await tester.tap(find.byKey(_changeClip));
    await _pumpSheet(tester);
    await _choose(tester, _confirm);
    expect(fixture.cancelCalls, hasLength(1));
    expect(fixture.pickerOpens, 0,
        reason: 'The picker waits for the server to settle the cancel');
    expect(closed(), isFalse);

    held.complete(
        const CaptionGenerationCancelResult(cancelled: true, chargedCredits: 1));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(closed(), isTrue);
    expect(fixture.pickerOpens, 1);
    // The clip step was scrolled to reach Change clip; bring the new clip's
    // name back into view (the length card is one channel taller since
    // Threads, 2026-12-01).
    await tester.ensureVisible(
        find.textContaining('other.mp4', skipOffstage: false).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('other.mp4'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'opening a draft asks first; keep waiting keeps the caption, confirming '
      'opens the draft after the cancel', (tester) async {
    final fixture = _Fixture(withDraft: true);
    await _startCaption(tester, fixture, typed: 'ข้อความของร้าน');
    final closed = _watchClose(fixture);

    Future<void> tapDraft() async {
      await tester.tap(find.byKey(_openDrafts));
      await _pumpSheet(tester);
      await tester.tap(find.byKey(const ValueKey('publish-draft-$_draftId')));
      await _pumpSheet(tester);
    }

    await tapDraft();
    expect(find.byKey(_sheet), findsOneWidget);
    await _choose(tester, _keepWaiting);
    expect(_caption(tester), 'ข้อความของร้าน');
    expect(find.byKey(_cancel), findsOneWidget);
    expect(closed(), isFalse);

    await tapDraft();
    await _choose(tester, _confirm);
    await tester.pumpAndSettle();
    // The typed caption is unsaved, so keeping this post is asked next.
    expect(find.byKey(keepPostDialogKey), findsOneWidget);
    await leaveUnsavedPostIfAsked(tester);
    expect(fixture.cancelCalls, hasLength(1));
    expect(closed(), isTrue);
    expect(_caption(tester), _draftCaption);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'deleting the open draft asks first and deletes only after the cancel',
      (tester) async {
    final fixture = _Fixture(withDraft: true);
    await _openUploader(tester, fixture);
    await tester.tap(find.byKey(_openDrafts));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('publish-draft-$_draftId')));
    await tester.pumpAndSettle();
    await leaveUnsavedPostIfAsked(tester);
    expect(find.byKey(_sheet), findsNothing,
        reason: 'Nothing is running, so nothing is asked');
    await goToUploaderStep(tester, 1);
    expect(_caption(tester), _draftCaption);
    await generateCaption(tester, settle: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(fixture.requests, hasLength(1));

    // The grid asks once for the selection; the open draft's running
    // caption then asks its own price question before anything is deleted.
    Future<void> deleteDraft() async {
      await openDraftsGrid(tester, settle: _pumpSheet);
      await deleteDraftsFromGrid(tester, [_draftId], settle: _pumpSheet);
    }

    await deleteDraft();
    expect(find.byKey(_sheet), findsOneWidget);
    await _choose(tester, _keepWaiting);
    expect(fixture.store.drafts.keys, [_draftId]);
    expect(fixture.cancelCalls, isEmpty);
    expect(draftGridTile(_draftId), findsOneWidget,
        reason: 'Keeping the caption calls off the whole delete');
    await closeDraftsGrid(tester, settle: _pumpSheet);

    await deleteDraft();
    await _choose(tester, _confirm);
    await tester.pumpAndSettle();
    expect(fixture.cancelCalls, hasLength(1));
    expect(fixture.store.drafts, isEmpty);
    expect(draftGridTile(_draftId), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'nothing to cancel during an exit keeps the seller here, still waiting',
      (tester) async {
    final fixture = _Fixture()
      ..onCancel =
          () async => const CaptionGenerationCancelResult(cancelled: false);
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _startCaption(tester, fixture);
    final closed = _watchClose(fixture);

    await _tapClose(tester);
    await _choose(tester, _confirm);
    await tester.pump(const Duration(milliseconds: 300));
    expect(fixture.cancelCalls, hasLength(1));
    expect(_uploaderShown(), isTrue);
    expect(find.byKey(_exitDialog), findsNothing);
    expect(closed(), isFalse);
    expect(find.byKey(_cancel), findsOneWidget);

    answer.complete(_result('แคปชั่นจาก AI'));
    await tester.pumpAndSettle();
    expect(_caption(tester), 'แคปชั่นจาก AI');
    expect(_uploaderShown(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed cancel call during an exit closes the request and leaves',
      (tester) async {
    final fixture = _Fixture()
      ..onCancel = () => Future.error(const SocketException('offline'));
    await _startCaption(tester, fixture);
    final closed = _watchClose(fixture);

    await _tapClose(tester);
    await _choose(tester, _confirm);
    await _finishExit(tester);
    expect(fixture.cancelCalls, hasLength(1));
    expect(closed(), isTrue);
    expect(_uploaderShown(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'an answer that arrives while the exit warning is open closes it and the '
      'seller stays', (tester) async {
    final fixture = _Fixture();
    final answer = Completer<RealClipCaptionResult>();
    fixture.answers.add(answer.future);
    await _startCaption(tester, fixture);

    await _tapClose(tester);
    expect(find.byKey(_sheet), findsOneWidget);
    answer.complete(_result('แคปชั่นจาก AI'));
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing);
    await tester.pumpAndSettle();
    expect(_uploaderShown(), isTrue);
    expect(find.byKey(_exitDialog), findsNothing);
    expect(_caption(tester), 'แคปชั่นจาก AI');
    expect(fixture.cancelCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a second Close while the warning is open asks nothing more',
      (tester) async {
    final fixture = _Fixture();
    final held = Completer<CaptionGenerationCancelResult>();
    fixture.onCancel = () => held.future;
    await _startCaption(tester, fixture);
    void pressClose() =>
        tester.widget<IconButton>(find.byKey(_close)).onPressed!();

    await tester.tap(find.byKey(_close));
    pressClose();
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsOneWidget);
    pressClose();
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsOneWidget);

    await _choose(tester, _confirm);
    pressClose();
    await _pumpSheet(tester);
    expect(find.byKey(_sheet), findsNothing,
        reason: 'A confirmed cancel is already settling');
    expect(fixture.cancelCalls, hasLength(1));

    held.complete(
        const CaptionGenerationCancelResult(cancelled: true, chargedCredits: 1));
    await _finishExit(tester);
    expect(_uploaderShown(), isFalse);
    expect(fixture.cancelCalls, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the charged note stays when the seller stays after a cancel',
      (tester) async {
    final fixture = _Fixture();
    await _startCaption(tester, fixture, typed: 'ข้อความของร้าน');
    await _tapClose(tester);
    await _choose(tester, _confirm);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(_exitDialog), findsOneWidget);
    await tester.tap(find.text('แก้ไขต่อ'));
    await tester.pumpAndSettle();
    expect(_uploaderShown(), isTrue);
    expect(find.text(_chargedNote), findsOneWidget);
    expect(_caption(tester), 'ข้อความของร้าน');
    expect(tester.takeException(), isNull);
  });

  for (final sheetOpen in [false, true]) {
    final during = sheetOpen ? ' with the exit warning open' : '';
    testWidgets('removing the screen$during closes the request with no cancel',
        (tester) async {
      final fixture = _Fixture();
      await _startCaption(tester, fixture);
      final closed = _watchClose(fixture);
      if (sheetOpen) await _tapClose(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump();
      expect(closed(), isTrue);
      expect(fixture.cancelCalls, isEmpty);
      expect(tester.takeException(), isNull);
    });

    for (final (cause, change) in [
      (
        'another account signing in',
        () => PostDeeAuthSessionStore.instance.signIn(
            AuthSession.authenticated(userId: 'owner-b', idToken: 'token-b'))
      ),
      ('the session being cleared', PostDeeAuthSessionStore.instance.clear),
    ]) {
      testWidgets('$cause$during closes the request with no cancel',
          (tester) async {
        final fixture = _Fixture();
        await _startCaption(tester, fixture);
        final closed = _watchClose(fixture);
        if (sheetOpen) await _tapClose(tester);

        change();
        await _pumpSheet(tester);
        expect(closed(), isTrue);
        expect(find.byKey(_sheet), findsNothing);
        await tester.pumpAndSettle();
        expect(fixture.cancelCalls, isEmpty);
        expect(_uploaderShown(), isTrue,
            reason: 'Only the seller leaves; an account change does not');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
