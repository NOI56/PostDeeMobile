import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/android_clip_picker.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/drafts_grid_test_actions.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart';

// Pre-release review 2026-12-10: a clip still copying in must not land in a
// draft opened meanwhile, and opening another draft or clip set over a post
// with unsaved changes asks first, as closing the composer does.

PublishDraft _draft(VideoEnglishFixture fixture, String id, String caption) {
  final video = fixture.makeVideo('$id.mp4');
  return PublishDraft(
    version: publishDraftManifestVersion,
    id: id,
    ownerUserId: videoEnglishOwner,
    submissionRequestId: 'submit_${List.filled(64, 'd').join()}',
    createdAt: DateTime.utc(2026, 12, 1),
    updatedAt: DateTime.utc(2026, 12, 1),
    videoPath: video.path,
    videoName: video.name,
    videoSizeBytes: video.sizeBytes,
    videoWidth: video.width,
    videoHeight: video.height,
    caption: caption,
    aiGuidance: '',
    watermarkEnabled: false,
    platformApiValues: const {},
  );
}

Future<void> _mount(WidgetTester tester, VideoEnglishFixture fixture) async {
  addTearDown(fixture.dispose);
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(() async {
    _returnToApp(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await fixture.mount(tester);
}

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

/// Opens the drafts grid and taps the draft [id].
Future<void> _openDraft(WidgetTester tester, String id) async {
  await openDraftsGrid(tester);
  final tile = draftGridTile(id);
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

Future<void> _answer(WidgetTester tester, String choice) async {
  expect(find.byKey(const ValueKey('uploader-exit-dialog')), findsOneWidget);
  expect(find.text('Keep this post?'), findsOneWidget);
  await tester.tap(find.text(choice));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('uploader-exit-dialog')), findsNothing);
}

Future<void> _typeCaption(WidgetTester tester, String text) async {
  await goToUploaderStep(tester, 1);
  await tester.enterText(
      find.byKey(const ValueKey('uploader-caption-field')), text);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

String _caption(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const ValueKey('uploader-caption-field')))
    .controller!
    .text;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance.signIn(
        const AuthSession(userId: videoEnglishOwner, idToken: 'fake-token'));
  });
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.light);
  });

  group('a clip that is still preparing', () {
    testWidgets('keeps the drafts closed and never lands in a draft',
        (tester) async {
      final preparing = PreparingClipFake('new.mp4');
      final fixture = VideoEnglishFixture()
        ..pickClip = () async => preparing.clip;
      final saved = _draft(fixture, 'saved', 'Saved caption');
      fixture.store.drafts[saved.id] = saved;
      await _mount(tester, fixture);
      await openVideoEnglishClipStep(tester);
      await tapVideoEnglishControl(tester, 'uploader-video-preview-picker');
      expect(find.byKey(const ValueKey('uploader-clip-preparing')),
          findsOneWidget);

      final drafts = find.byKey(const ValueKey('uploader-open-drafts'));
      expect(tester.widget<TextButton>(drafts).onPressed, isNull);
      await tester.tap(drafts, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(draftsGridScreenKey), findsNothing);

      preparing.ready.complete(fixture.makeVideo('new.mp4'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(drafts).onPressed, isNotNull);
      expect(fixture.store.drafts[saved.id]!.videoPath, saved.videoPath);
      expect(fixture.store.savedRequests, isEmpty);

      // The clip is the new post's: the draft opens with its own clip.
      await _openDraft(tester, saved.id);
      await _answer(tester, 'Leave without saving');
      expect(find.text('Draft opened'), findsOneWidget);
      await tapVideoEnglishControl(tester, 'uploader-save-draft-button');
      final request = fixture.store.savedRequests.single;
      expect(request.id, saved.id);
      expect(request.videoFile.path, saved.videoPath);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'that starts while the drafts are open stops when a draft opens',
        (tester) async {
      final preparing = PreparingClipFake('late.mp4');
      final answer = Completer<PendingPickedClip?>();
      final fixture = VideoEnglishFixture()..pickClip = () => answer.future;
      final saved = _draft(fixture, 'saved', 'Saved caption');
      fixture.store.drafts[saved.id] = saved;
      await _mount(tester, fixture);
      await openVideoEnglishClipStep(tester);
      final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
      await revealVideoEnglishControl(tester, picker);
      await tester.tap(picker);
      await tester.pumpAndSettle();

      // Nothing is preparing yet, so the drafts open; then the copy starts.
      await openDraftsGrid(tester);
      answer.complete(preparing.clip);
      await tester.pumpAndSettle();
      await tester.tap(draftGridTile(saved.id));
      await tester.pumpAndSettle();

      expect(find.text('Draft opened'), findsOneWidget);
      expect(preparing.cancels, 1);
      expect(find.byKey(const ValueKey('uploader-clip-preparing')),
          findsNothing);
      await tapVideoEnglishControl(tester, 'uploader-save-draft-button');
      final request = fixture.store.savedRequests.single;
      expect(request.id, saved.id);
      expect(request.videoFile.path, saved.videoPath);
      expect(tester.takeException(), isNull);
    });
  });

  group('opening another draft over unsaved changes', () {
    // A post with a clip already chosen has unsaved changes.
    Future<VideoEnglishFixture> mountWithClip(WidgetTester tester) async {
      final fixture = VideoEnglishFixture();
      fixture.initialVideo = fixture.makeVideo('current.mp4');
      final other = _draft(fixture, 'other', 'Other caption');
      fixture.store.drafts[other.id] = other;
      await _mount(tester, fixture);
      return fixture;
    }

    testWidgets('Keep editing stays on the post', (tester) async {
      final fixture = await mountWithClip(tester);
      await _typeCaption(tester, 'Unsaved words');
      await _openDraft(tester, 'other');
      await _answer(tester, 'Keep editing');

      expect(find.text('Draft opened'), findsNothing);
      expect(_caption(tester), 'Unsaved words');
      expect(fixture.store.savedRequests, isEmpty);
      expect(fixture.store.drafts.keys, ['other']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Save keeps the post as a draft, then opens the other one',
        (tester) async {
      final fixture = await mountWithClip(tester);
      await _typeCaption(tester, 'Saved before switching');
      await _openDraft(tester, 'other');
      await _answer(tester, 'Save and exit');

      final request = fixture.store.savedRequests.single;
      expect(request.caption, 'Saved before switching');
      expect(request.videoName, 'current.mp4');
      expect(fixture.store.drafts, hasLength(2));
      expect(find.text('Draft opened'), findsOneWidget);
      expect(_caption(tester), 'Other caption');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Leave without saving opens the other draft and saves nothing',
        (tester) async {
      final fixture = await mountWithClip(tester);
      await _typeCaption(tester, 'Not kept');
      await _openDraft(tester, 'other');
      await _answer(tester, 'Leave without saving');

      expect(find.text('Draft opened'), findsOneWidget);
      expect(_caption(tester), 'Other caption');
      expect(fixture.store.savedRequests, isEmpty);
      expect(fixture.store.drafts.keys, ['other']);
      expect(fixture.store.deletes, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Leave without saving drops a draft only the background save made',
        (tester) async {
      final fixture = await mountWithClip(tester);
      await _typeCaption(tester, 'Saved quietly');
      _leaveApp(tester);
      await tester.pump();
      _returnToApp(tester);
      await tester.pumpAndSettle();
      final quiet = fixture.store.savedRequests.single.id;
      expect(fixture.store.drafts.keys, containsAll([quiet, 'other']));

      await _openDraft(tester, 'other');
      await _answer(tester, 'Leave without saving');

      expect(find.text('Draft opened'), findsOneWidget);
      expect(fixture.store.drafts.keys, ['other']);
      expect(fixture.store.deletes, 1);
      expect(find.text('Drafts (1)', skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'the same draft opened again asks too, and Save opens it as saved',
        (tester) async {
      final fixture = VideoEnglishFixture();
      final other = _draft(fixture, 'other', 'Other caption');
      fixture.store.drafts[other.id] = other;
      await _mount(tester, fixture);
      await _openDraft(tester, 'other');
      expect(find.text('Draft opened'), findsOneWidget);
      await _typeCaption(tester, 'Edited after opening');

      await _openDraft(tester, 'other');
      await _answer(tester, 'Save and exit');

      final request = fixture.store.savedRequests.single;
      expect(request.id, 'other');
      expect(request.caption, 'Edited after opening');
      expect(_caption(tester), 'Edited after opening');
      expect(fixture.store.drafts.keys, ['other']);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'the background-saved draft opened again stays after Leave without '
        'saving', (tester) async {
      final fixture = await mountWithClip(tester);
      await _typeCaption(tester, 'Saved quietly');
      _leaveApp(tester);
      await tester.pump();
      _returnToApp(tester);
      await tester.pumpAndSettle();
      final quiet = fixture.store.savedRequests.single.id;

      await _openDraft(tester, quiet);
      await _answer(tester, 'Leave without saving');

      expect(find.text('Draft opened'), findsOneWidget);
      expect(_caption(tester), 'Saved quietly');
      expect(fixture.store.drafts.keys, containsAll([quiet, 'other']));
      expect(fixture.store.deletes, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a fresh empty form opens a draft without asking',
        (tester) async {
      final fixture = VideoEnglishFixture();
      final other = _draft(fixture, 'other', 'Other caption');
      fixture.store.drafts[other.id] = other;
      await _mount(tester, fixture);
      await _openDraft(tester, 'other');

      expect(find.byKey(const ValueKey('uploader-exit-dialog')), findsNothing);
      expect(find.text('Draft opened'), findsOneWidget);
      expect(fixture.store.savedRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
