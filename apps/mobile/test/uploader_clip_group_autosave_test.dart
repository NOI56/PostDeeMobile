import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/uploader/clip_group_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/line_break_expectations.dart';
import 'support/uploader_wizard_test_navigation.dart';
import 'uploader_video_english_test.dart';

// Pre-release review 2026-12-10: a split clip set's caption was saved only on
// a step move, Save or Save and exit, so a phone that closed the app in the
// background lost it. Leaving the app now saves it through the set's own
// save, quietly, as a single post's caption is saved (launch audit B4).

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

const _groupId = 'autosave-group';
const _sourceId = 'autosave-source';
const _partIds = ['autosave-part-1', 'autosave-part-2'];

/// A saved two-part set opened from Home: the composer lands on its caption.
Future<VideoEnglishFixture> _openSet(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  PostDeeAuthSessionStore.instance.signIn(const AuthSession(
      userId: videoEnglishOwner, idToken: 'group-autosave-token'));
  addTearDown(PostDeeAuthSessionStore.instance.clear);
  final fixture = VideoEnglishFixture()..initialDraftId = _sourceId;
  addTearDown(fixture.dispose);
  addTearDown(() async {
    _returnToApp(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final now = DateTime.now().toUtc();
  for (final id in [_sourceId, ..._partIds]) {
    final video = fixture.makeVideo('$id.mp4', duration: 10);
    await fixture.store.saveDraft(PublishDraftSaveRequest(
        id: id,
        createdAt: now,
        updatedAt: now,
        videoFile: File(video.path),
        videoName: video.name,
        videoSizeBytes: video.sizeBytes,
        videoWidth: 1080,
        videoHeight: 1920,
        caption: 'Shared caption',
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: const {'INSTAGRAM_REELS'},
        clipGroupId: _groupId,
        isClipGroupSource: id == _sourceId));
  }
  await fixture.store.saveClipGroup(
      ClipGroupDraft(
          id: _groupId,
          ownerUserId: videoEnglishOwner,
          sourceDraftId: _sourceId,
          title: 'Saved group',
          sharedCaption: 'Shared caption',
          deliveryMode: ClipGroupDeliveryMode.immediate,
          createdAt: now,
          updatedAt: now,
          items: [
            for (var index = 0; index < _partIds.length; index++)
              ClipGroupItem(
                  draftId: _partIds[index],
                  index: index,
                  sourceStartSeconds: index * 10,
                  sourceEndSeconds: (index + 1) * 10,
                  platformApiValues: const {'INSTAGRAM_REELS'})
          ]),
      expectedRevision: null);
  fixture.store.savedRequests.clear();
  await fixture.mount(tester);
  expect(find.byKey(const ValueKey('uploader-step-caption')), findsOneWidget);
  return fixture;
}

Future<void> _typeSharedCaption(WidgetTester tester, String text) async {
  final field = find.byKey(const ValueKey('uploader-caption-field'));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

List<String> _screenTexts(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(find.byType(Text)))
        text.data ?? text.textSpan?.toPlainText() ?? '',
    ];

void main() {
  testWidgets(
      'leaving the app saves the set caption through the set and shows '
      'nothing', (tester) async {
    final fixture = await _openSet(tester);
    final revision = fixture.store.groups[_groupId]!.revision;
    await _typeSharedCaption(tester, 'Caption written before LINE');
    final before = _screenTexts(tester);

    _leaveApp(tester);
    await tester.pump();
    await tester.pump();

    final group = fixture.store.groups[_groupId]!;
    expect(group.sharedCaption, 'Caption written before LINE');
    expect(group.revision, revision + 1);
    for (final id in _partIds) {
      expect(fixture.store.drafts[id]!.caption, 'Caption written before LINE');
      expect(fixture.store.drafts[id]!.clipGroupId, _groupId);
    }
    // The source keeps its own record; the set is not split again.
    expect(fixture.store.drafts[_sourceId]!.isClipGroupSource, isTrue);

    _returnToApp(tester);
    await tester.pumpAndSettle();
    // Same step, same text, no message. The step title may be scrolled
    // above the part opening fields, so it is looked for off screen too.
    expect(find.byKey(const ValueKey('uploader-step-caption'), skipOffstage: false),
        findsOneWidget);
    expect(_screenTexts(tester), before);
    expect(find.byType(SnackBar), findsNothing);

    // Nothing changed since: leaving again writes nothing.
    final saves = fixture.store.savedRequests.length;
    _leaveApp(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(fixture.store.savedRequests, hasLength(saves));
    expect(fixture.store.groups[_groupId]!.revision, revision + 1);
    expect(fixture.apiWrites, 0);
  });

  testWidgets('an unchanged set writes nothing when the app leaves',
      (tester) async {
    final fixture = await _openSet(tester);
    final revision = fixture.store.groups[_groupId]!.revision;
    _leaveApp(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(fixture.store.savedRequests, isEmpty);
    expect(fixture.store.groups[_groupId]!.revision, revision);
  });

  testWidgets('a set save that fails shows nothing and stops trying',
      (tester) async {
    final fixture = await _openSet(tester);
    await _typeSharedCaption(tester, 'Phone is full');
    final before = _screenTexts(tester);
    fixture.store.saveError =
        const FileSystemException('fixture: no space left on device');
    final attempts = fixture.store.saveAttempts;

    _leaveApp(tester);
    await tester.pump(const Duration(seconds: 10));
    // Two tries in one departure, as for a single post.
    expect(fixture.store.saveAttempts, attempts + 2);

    _returnToApp(tester);
    await tester.pumpAndSettle();
    expect(_screenTexts(tester), before);
    expect(
        tester
            .widget<TextField>(
                find.byKey(const ValueKey('uploader-caption-field')))
            .controller!
            .text,
        'Phone is full');
  });

  testWidgets('Next without a caption brings its message into view',
      (tester) async {
    // Notification audit 2026-12-22: the message is at the top of the form,
    // and the seller presses Next from further down.
    await _openSet(tester);
    await tester.binding.setSurfaceSize(const Size(360, 560));
    await tester.pumpAndSettle();
    await _typeSharedCaption(tester, '');
    final scroll = tester.state<ScrollableState>(uploaderMainScroll);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final before = scroll.position.pixels;
    expect(before, greaterThan(200));

    await tester.tap(find.byKey(const ValueKey('uploader-wizard-next')));
    await tester.pumpAndSettle();

    expect(scroll.position.pixels, lessThan(before));
    expect(findDisplayText('Add a caption before posting.').hitTestable(),
        findsOneWidget);
  });
}
