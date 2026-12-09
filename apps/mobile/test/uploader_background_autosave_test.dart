import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/uploader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_keep_post_test_actions.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_caption_english_test.dart';

// Launch audit B4 (2026-12-08): leaving the app in the middle of a post
// quietly saves it as a draft, so a phone that closes the app in the
// background does not lose the clip, the caption or a paid AI caption.

void _leaveApp(WidgetTester tester) {
  final binding = tester.binding;
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
}

void _returnToApp(WidgetTester tester) {
  final binding = tester.binding;
  if (binding.lifecycleState == AppLifecycleState.paused) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }
  if (binding.lifecycleState == AppLifecycleState.hidden) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }
  if (binding.lifecycleState != AppLifecycleState.resumed) {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
}

final _draftsCount = RegExp(r'^(Drafts|ฉบับร่าง) \(\d+\)$');

/// Every text on screen except the drafts button's count, which is meant to
/// go up by one.
List<String> _screenTexts(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(find.byType(Text)))
        if ((text.data ?? text.textSpan?.toPlainText() ?? '') case final value
            when !_draftsCount.hasMatch(value))
          value,
    ];

String _caption(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const ValueKey('uploader-caption-field')))
    .controller!
    .text;

Future<void> _mount(WidgetTester tester, CaptionEnglishFixture fixture) async {
  addTearDown(fixture.dispose);
  addTearDown(() => _returnToApp(tester));
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await fixture.mount(tester);
}

Future<void> _type(WidgetTester tester, String text) async {
  final field = find.byKey(const ValueKey('uploader-caption-field'));
  await revealCaptionEnglishControl(tester, field);
  await tester.enterText(field, text);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _tapHeaderButton(WidgetTester tester, String key) async {
  final button = find.byKey(ValueKey(key));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// Closes the composer and answers "keep this post?" with [choice].
Future<void> _closeComposer(WidgetTester tester, String choice) async {
  await _tapHeaderButton(tester, 'uploader-close');
  expect(find.byKey(const ValueKey('uploader-exit-dialog')), findsOneWidget);
  await tester.tap(find.text(choice));
  await tester.pumpAndSettle();
  expect(find.text('Uploader test home'), findsOneWidget);
}

const _leaveWithoutSaving = 'Leave without saving';
const _saveAndExit = 'Save and exit';

PublishDraft _olderDraft(CaptionEnglishFixture fixture) {
  final video = fixture.makeVideo('older.mp4');
  return PublishDraft(
    version: publishDraftManifestVersion,
    id: 'draft-older',
    ownerUserId: captionEnglishOwner,
    submissionRequestId: 'submit_${List.filled(64, 'c').join()}',
    createdAt: DateTime.utc(2026, 12, 1),
    updatedAt: DateTime.utc(2026, 12, 1),
    videoPath: video.path,
    videoName: video.name,
    videoSizeBytes: video.sizeBytes,
    videoWidth: video.width,
    videoHeight: video.height,
    caption: 'Saved last week',
    aiGuidance: '',
    watermarkEnabled: false,
    platformApiValues: const {},
  );
}

// The send test drives a real send up to its first check.

PublishDraft _readyDraft(File video) => PublishDraft(
      version: publishDraftManifestVersion,
      id: 'draft-ready',
      ownerUserId: 'test-user',
      submissionRequestId: 'submit_${List.filled(64, 'a').join()}',
      createdAt: DateTime.utc(2026, 8, 11, 1),
      updatedAt: DateTime.utc(2026, 8, 11, 2),
      videoPath: video.path,
      videoName: 'clip.mp4',
      videoSizeBytes: video.lengthSync(),
      videoWidth: 1080,
      videoHeight: 1920,
      caption: 'โพสต์จากฉบับร่าง',
      aiGuidance: '',
      watermarkEnabled: false,
      platformApiValues: const {'YOUTUBE_SHORTS'},
    );

Future<void> _completeYouTubeSettings(WidgetTester tester) async {
  await goToUploaderStep(tester, 2);
  final settings =
      find.byKey(const ValueKey('uploader-platform-settings-YOUTUBE_SHORTS'));
  await tester.scrollUntilVisible(settings, 200,
      scrollable: uploaderMainScroll);
  await tester.ensureVisible(settings);
  await tester.pumpAndSettle();
  await tester.tap(settings);
  await tester.pumpAndSettle();
  final editTitle = find.byKey(const ValueKey('uploader-youtube-title-edit'));
  if (editTitle.evaluate().isNotEmpty) {
    await tester.tap(editTitle);
    await tester.pumpAndSettle();
  }
  await tester.enterText(
      find.byKey(const ValueKey('uploader-youtube-title')), 'Autosave test');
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
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final sessions = PostDeeAuthSessionStore.instance;
    final previous = sessions.session;
    sessions.signIn(AuthSession.authenticated(
        userId: captionEnglishOwner, idToken: 'background-autosave'));
    addTearDown(() =>
        previous.isSignedIn ? sessions.signIn(previous) : sessions.clear());
  });

  testWidgets('leaving the app saves the post once and shows nothing',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'Caption written before LINE');
    final before = _screenTexts(tester);
    expect(fixture.store.savedRequests, isEmpty);

    _leaveApp(tester);
    await tester.pump();

    final saved = fixture.store.savedRequests.single;
    expect(saved.caption, 'Caption written before LINE');
    expect(saved.videoFile.path, fixture.initialVideo!.path);
    expect(fixture.store.drafts.keys, [saved.id]);

    _returnToApp(tester);
    await tester.pumpAndSettle();
    // Same step, same text, nothing new on screen: no message, no "saved"
    // check, no toast. Only the drafts count went up.
    expect(_screenTexts(tester), before);
    expect(_caption(tester), 'Caption written before LINE');
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byKey(const ValueKey('uploader-draft-saved-indicator')),
        findsNothing);
    expect(find.text('Drafts (1)', skipOffstage: false), findsOneWidget);
    // Nothing else to save, and nothing was sent anywhere.
    await tester.pump(const Duration(seconds: 5));
    expect(fixture.store.savedRequests, hasLength(1));
    expect(fixture.uploadRequests, isEmpty);
    expect(fixture.requests, isEmpty);
  });

  testWidgets('the quiet save is in the drafts list like any other draft',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'Find me in Drafts');
    _leaveApp(tester);
    await tester.pump();
    _returnToApp(tester);
    await tester.pumpAndSettle();

    final id = fixture.store.savedRequests.single.id;
    await _tapHeaderButton(tester, 'uploader-open-drafts');
    expect(find.byKey(ValueKey('publish-draft-$id')), findsOneWidget);
  });

  testWidgets('leaving again updates the same draft, only after a change',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'First version');
    _leaveApp(tester);
    await tester.pump();
    _returnToApp(tester);
    await tester.pumpAndSettle();

    // Nothing changed: nothing is written again.
    _leaveApp(tester);
    await tester.pump(const Duration(seconds: 3));
    _returnToApp(tester);
    await tester.pumpAndSettle();
    expect(fixture.store.savedRequests, hasLength(1));

    await _type(tester, 'Second version');
    _leaveApp(tester);
    await tester.pump();
    final requests = fixture.store.savedRequests;
    expect(requests, hasLength(2));
    expect(requests.last.id, requests.first.id);
    expect(fixture.store.drafts, hasLength(1));
    expect(fixture.store.drafts.values.single.caption, 'Second version');
    _returnToApp(tester);
    await tester.pumpAndSettle();
  });

  testWidgets('Save after a quiet save writes the same draft', (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'Saved quietly first');
    _leaveApp(tester);
    await tester.pump();
    _returnToApp(tester);
    await tester.pumpAndSettle();

    await _type(tester, 'Then saved by hand');
    await _tapHeaderButton(tester, 'uploader-save-draft-button');

    final requests = fixture.store.savedRequests;
    expect(requests, hasLength(2));
    expect(requests.last.id, requests.first.id);
    expect(fixture.store.drafts, hasLength(1));
    expect(fixture.store.drafts.values.single.caption, 'Then saved by hand');
    expect(find.text('Drafts (1)', skipOffstage: false), findsOneWidget);
  });

  testWidgets('a composer without a clip saves nothing', (tester) async {
    final fixture = CaptionEnglishFixture(withVideo: false);
    await _mount(tester, fixture);
    _leaveApp(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(fixture.store.saveAttempts, 0);
    _returnToApp(tester);
    await tester.pumpAndSettle();
  });

  testWidgets('a system dialog over the app does not save', (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'Still here');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 3));
    expect(fixture.store.saveAttempts, 0);
    _returnToApp(tester);
    await tester.pumpAndSettle();
  });

  testWidgets('a quiet save that fails shows nothing and stops trying',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'Phone is full');
    final before = _screenTexts(tester);
    fixture.store.saveError =
        const FileSystemException('fixture: no space left on device');

    _leaveApp(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(fixture.store.saveAttempts, 2);
    expect(fixture.store.drafts, isEmpty);

    _returnToApp(tester);
    await tester.pumpAndSettle();
    expect(_screenTexts(tester), before);
    expect(_caption(tester), 'Phone is full');
    expect(find.text('Drafts (0)', skipOffstage: false), findsOneWidget);
  });

  testWidgets(
      'a paid AI caption that lands while away is saved and can be reopened',
      (tester) async {
    final gate = Completer<RealClipCaptionResult>();
    final fixture = CaptionEnglishFixture()..aiGate = gate.future;
    await _mount(tester, fixture);
    await tapCaptionEnglishControl(tester, 'uploader-ai-generate-button');
    expect(fixture.requests, hasLength(1));

    _leaveApp(tester);
    await tester.pump();
    // The clip is kept at once, while AI is still writing.
    expect(fixture.store.savedRequests, hasLength(1));
    expect(fixture.store.savedRequests.single.caption, isEmpty);

    gate.complete(captionEnglishResult());
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    final requests = fixture.store.savedRequests;
    expect(requests, hasLength(2));
    expect(requests.last.id, requests.first.id);
    expect(requests.last.caption, contains('แคปชั่นจากบริการจำลอง'));

    _returnToApp(tester);
    await tester.pumpAndSettle();
    expect(_caption(tester), contains('แคปชั่นจากบริการจำลอง'));
    // The paid result still opens again without another credit.
    await tapCaptionEnglishControl(tester, 'uploader-ai-reopen-result');
    expect(find.byKey(const ValueKey('uploader-shared-ai-preview')),
        findsOneWidget);
    expect(fixture.requests, hasLength(1));
  });

  testWidgets(
      'an AI preview left open while away still applies after a quiet save',
      (tester) async {
    final gate = Completer<RealClipCaptionResult>();
    final fixture = CaptionEnglishFixture()..aiGate = gate.future;
    await _mount(tester, fixture);
    // With text already there, the AI answer opens as a preview to choose.
    await _type(tester, 'My own words');
    await tapCaptionEnglishControl(tester, 'uploader-ai-generate-button');

    _leaveApp(tester);
    await tester.pump();
    expect(fixture.store.savedRequests.single.caption, 'My own words');
    expect(fixture.store.savedRequests.single.aiCaptionResult, isNull);
    gate.complete(captionEnglishResult());
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    // The preview waits for the seller and the caption is unchanged, but the
    // paid answer is a change: it is kept with the same draft (2026-12-10).
    final requests = fixture.store.savedRequests;
    expect(requests, hasLength(2));
    expect(requests.last.id, requests.first.id);
    expect(requests.last.caption, 'My own words');
    expect(requests.last.aiCaptionResult!.choices.single,
        contains('แคปชั่นจากบริการจำลอง'));

    _returnToApp(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('uploader-shared-ai-preview')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-apply')));
    await tester.pumpAndSettle();
    expect(_caption(tester), contains('แคปชั่นจากบริการจำลอง'));
    expect(fixture.requests, hasLength(1));
  });

  group('a paid AI answer not picked yet (2026-12-10)', () {
    RealClipCaptionResult threeChoices() {
      final base = captionEnglishResult();
      return RealClipCaptionResult(
          caption: base.caption,
          isFallback: false,
          platformCaptions: const {},
          captionOptions: const ['ตัวเลือกที่สอง', 'ตัวเลือกที่สาม'],
          hooks: const [],
          hashtags: base.hashtags,
          seoKeywords: base.seoKeywords,
          searchTitle: base.searchTitle,
          source: base.source,
          quota: base.quota);
    }

    Future<void> expectChoicesOffered(WidgetTester tester) async {
      await tapCaptionEnglishControl(tester, 'uploader-ai-reopen-result');
      expect(find.byKey(const ValueKey('uploader-shared-ai-preview')),
          findsOneWidget);
      for (var index = 0; index < 3; index++) {
        expect(
            find.byKey(ValueKey('uploader-shared-ai-option-$index'),
                skipOffstage: false),
            findsOneWidget);
      }
    }

    testWidgets(
        'is kept with the draft and offered again after the app restarts',
        (tester) async {
      final gate = Completer<RealClipCaptionResult>();
      final fixture = CaptionEnglishFixture()..aiGate = gate.future;
      await _mount(tester, fixture);
      await tapCaptionEnglishControl(tester, 'uploader-ai-generate-button');
      _leaveApp(tester);
      await tester.pump();
      expect(fixture.store.savedRequests.single.aiCaptionResult, isNull);

      // The answer lands while the app is away; three choices wait for the
      // seller, so nothing is applied, yet the answer is saved.
      gate.complete(threeChoices());
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      final requests = fixture.store.savedRequests;
      expect(requests, hasLength(2));
      expect(requests.last.id, requests.first.id);
      expect(requests.last.caption, isEmpty);
      final kept = requests.last.aiCaptionResult!;
      expect(kept.choices, hasLength(3));
      expect(kept.choices.first, contains('แคปชั่นจากบริการจำลอง'));
      expect(kept.creditsUsed, 1);

      // The phone closes the app; the seller opens the draft again.
      final draftId = requests.last.id;
      await tester.pumpWidget(const SizedBox.shrink());
      _returnToApp(tester);
      await tester.pump();
      fixture
        ..initialVideo = null
        ..initialDraftId = draftId;
      await fixture.mount(tester);
      expect(_caption(tester), isEmpty);
      await expectChoicesOffered(tester);
      await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-option-1'),
          skipOffstage: false));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-apply')));
      await tester.pumpAndSettle();
      expect(_caption(tester), contains('ตัวเลือกที่สอง'));
      // Offered again without another AI request or charge.
      expect(fixture.requests, hasLength(1));
    });

    testWidgets('stays with the draft after the seller saves it by hand',
        (tester) async {
      final fixture = CaptionEnglishFixture()..result = threeChoices();
      await _mount(tester, fixture);
      await tapCaptionEnglishControl(tester, 'uploader-ai-generate-button');
      expect(find.byKey(const ValueKey('uploader-shared-ai-preview')),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('uploader-shared-ai-close')));
      await tester.pumpAndSettle();

      await _tapHeaderButton(tester, 'uploader-save-draft-button');
      expect(fixture.store.savedRequests.single.aiCaptionResult!.choices,
          hasLength(3));
      // The saved draft holds its own clip copy now; the answer goes with it.
      await _type(tester, 'Written after saving');
      await _tapHeaderButton(tester, 'uploader-save-draft-button');
      final requests = fixture.store.savedRequests;
      expect(requests, hasLength(2));
      expect(requests.last.caption, 'Written after saving');
      expect(requests.last.aiCaptionResult!.choices, hasLength(3));
      await expectChoicesOffered(tester);
      expect(fixture.requests, hasLength(1));
    });
  });

  testWidgets('Leave without saving deletes a draft only the quiet save made',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'Not keeping this one');
    _leaveApp(tester);
    await tester.pump();
    _returnToApp(tester);
    await tester.pumpAndSettle();
    expect(fixture.store.drafts, hasLength(1));

    // The quiet save is not the seller's save, so closing still asks.
    await _closeComposer(tester, _leaveWithoutSaving);
    expect(fixture.store.drafts, isEmpty);
    expect(fixture.store.deletes, 1);
  });

  testWidgets(
      'Leave without saving waits for a quiet save still writing, then '
      'deletes it', (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'Closed while saving');
    final gate = Completer<void>();
    fixture.store.saveGate = gate;
    _leaveApp(tester);
    await tester.pump();
    expect(fixture.store.saveAttempts, 1);
    _returnToApp(tester);
    await tester.pumpAndSettle();

    await _closeComposer(tester, _leaveWithoutSaving);
    gate.complete();
    await tester.pumpAndSettle();
    expect(fixture.store.drafts, isEmpty);
    expect(fixture.store.deletes, 1);
  });

  testWidgets('a draft the seller saved stays after Leave without saving',
      (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'Quiet first');
    _leaveApp(tester);
    await tester.pump();
    _returnToApp(tester);
    await tester.pumpAndSettle();
    await _tapHeaderButton(tester, 'uploader-save-draft-button');
    // A later quiet save of the same draft does not make it disposable.
    await _type(tester, 'Changed after Save');
    _leaveApp(tester);
    await tester.pump();
    _returnToApp(tester);
    await tester.pumpAndSettle();
    await _type(tester, 'Changed once more');

    await _closeComposer(tester, _leaveWithoutSaving);
    final ids = {for (final request in fixture.store.savedRequests) request.id};
    expect(fixture.store.savedRequests, hasLength(3));
    expect(ids, hasLength(1));
    expect(fixture.store.drafts.keys, ids);
    expect(fixture.store.drafts.values.single.caption, 'Changed after Save');
    expect(fixture.store.deletes, 0);
  });

  for (final opened in ['drafts list', 'Home']) {
    testWidgets(
        'a draft opened from the $opened stays after a quiet save and '
        'Leave without saving', (tester) async {
      final fixture = CaptionEnglishFixture(withVideo: false);
      fixture.store.drafts['draft-older'] = _olderDraft(fixture);
      if (opened == 'Home') fixture.initialDraftId = 'draft-older';
      await _mount(tester, fixture);
      if (opened == 'drafts list') {
        await _tapHeaderButton(tester, 'uploader-open-drafts');
        await tester.tap(find.byKey(const ValueKey('publish-draft-draft-older')));
        await tester.pumpAndSettle();
      }
      await goToUploaderStep(tester, 1);
      await _type(tester, 'Edited before LINE');
      _leaveApp(tester);
      await tester.pump();
      expect(fixture.store.savedRequests.single.id, 'draft-older');
      _returnToApp(tester);
      await tester.pumpAndSettle();

      await _closeComposer(tester, _leaveWithoutSaving);
      expect(fixture.store.drafts.keys, ['draft-older']);
      expect(fixture.store.deletes, 0);
    });
  }

  testWidgets('Save and exit keeps the quietly saved draft', (tester) async {
    final fixture = CaptionEnglishFixture();
    await _mount(tester, fixture);
    await _type(tester, 'Keeping this one');
    _leaveApp(tester);
    await tester.pump();
    _returnToApp(tester);
    await tester.pumpAndSettle();

    await _closeComposer(tester, _saveAndExit);
    final requests = fixture.store.savedRequests;
    expect(requests, hasLength(2));
    expect(requests.last.id, requests.first.id);
    expect(fixture.store.drafts, hasLength(1));
    expect(fixture.store.drafts.values.single.caption, 'Keeping this one');
    expect(fixture.store.deletes, 0);
  });

  testWidgets('a send in progress is not saved over', (tester) async {
    final directory = Directory.systemTemp.createTempSync('postdee-autosave-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final video = File('${directory.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync(List<int>.filled(512, 1));
    final store = TestPublishDraftStore()
      ..drafts['draft-ready'] = _readyDraft(video);
    final readiness = Completer<void>();
    addTearDown(() => _returnToApp(tester));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UploaderScreen(
          probePublishMedia: probeValidPublishMedia,
          loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
          draftStore: store,
          loadSocialConnections: () async => const [
            SocialConnectionResult(
              platform: 'YOUTUBE_SHORTS',
              connected: true,
              externalAccountId: 'youtube-seller',
            ),
          ],
          checkPublishingReadiness: () => readiness.future,
          createUpload: (_) async => throw StateError('no upload expected'),
          createPost: (_) async => throw StateError('no post expected'),
          initialVideoPath: video.path,
          initialVideoName: 'clip.mp4',
          initialVideoSizeBytes: video.lengthSync(),
          initialVideoWidth: 1080,
          initialVideoHeight: 1920,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await _tapHeaderButton(tester, 'uploader-open-drafts');
    await tester.tap(find.byKey(const ValueKey('publish-draft-draft-ready')));
    await tester.pumpAndSettle();
    // The composer opened with a clip, so it asks to keep that post first.
    await leaveUnsavedPostIfAsked(tester);
    await _completeYouTubeSettings(tester);
    await goToUploaderStep(tester, 3);
    final post = find.byKey(const ValueKey('uploader-sticky-post-button'));
    await tester.ensureVisible(post);
    await tester.tap(post);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // The send saved its own draft before its first check.
    final sendSaves = store.savedRequests.length;
    expect(sendSaves, greaterThan(0));

    _leaveApp(tester);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(store.savedRequests, hasLength(sendSaves));

    readiness.completeError(const ApiException('fixture offline'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    // The failed send kept its draft; there is nothing new to save.
    expect(store.savedRequests, hasLength(sendSaves));
    expect(store.drafts.keys, ['draft-ready']);
    _returnToApp(tester);
    await tester.pumpAndSettle();
  });
}
