import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _uploaderStepKeys = [
  'uploader-step-video',
  'uploader-step-caption',
  'uploader-step-platforms',
  'uploader-step-review',
];

/// The composer list, independent of its scrollable header or open sheets.
Finder get uploaderMainScroll => find
    .descendant(
      of: find.byKey(const ValueKey('uploader-scroll')),
      matching: find.byType(Scrollable),
    )
    .first;

Finder get uploaderHeaderScroll => find
    .descendant(
      of: find.byKey(const ValueKey('uploader-header-scroll')),
      matching: find.byType(Scrollable),
    )
    .first;

/// Navigate through the same progress controls available to the seller.
/// This prepares a section only; it never confirms or submits a post.
Future<void> goToUploaderStep(WidgetTester tester, int index) async {
  // Settings and AI target selection are modal; dismiss them before using
  // the wizard progress controls, just as the seller does with Back.
  for (var count = 0; count < 2; count++) {
    final overlay = find.byWidgetPredicate((widget) =>
        widget.key == const ValueKey('uploader-ai-settings-sheet') ||
        widget.key == const ValueKey('uploader-ai-target-sheet'));
    if (overlay.evaluate().isEmpty) break;
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
  }
  final progress = find.byKey(ValueKey('uploader-progress-$index'));
  expect(progress, findsOneWidget);
  // enterText schedules caret visibility for the next frame. Flush it and
  // dismiss focus before scrolling the progress control, so that deferred
  // keyboard/caret scrolling cannot move a different step under the tap.
  await tester.pump();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await tester.ensureVisible(progress);
  await tester.pump();
  await tester.tap(progress);
  // Allow the finite step entrance to finish without waiting on unrelated AI
  // spinners whose asynchronous result may be deliberately gated by the test.
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump();
  // The step title is a single short line, so a list kept scrolled to the
  // caption field may hold it just above the viewport; it is still the
  // mounted step. Every other step must be absent from the tree entirely.
  expect(find.byKey(ValueKey(_uploaderStepKeys[index]), skipOffstage: false),
      findsOneWidget);
  for (var other = 0; other < _uploaderStepKeys.length; other += 1) {
    if (other == index) continue;
    expect(find.byKey(ValueKey(_uploaderStepKeys[other]), skipOffstage: false),
        findsNothing);
  }
}

/// Answers every channel settings sheet that leaving the channels step opens
/// (owner decision 2026-12-13: each chosen channel's own answers come before
/// the clip), one after another, as a seller would: Facebook publishes with
/// no AI label, YouTube is not for kids and has no realistic AI content, and
/// TikTok Direct Post is seen by "only me" when offered, with its music
/// agreement given when the sheet asks it.
Future<void> answerChannelSettingsSheets(WidgetTester tester) async {
  final sheet = find.byKey(const ValueKey('uploader-platform-settings-sheet'));
  Future<void> tapIfShown(String key) async {
    final control = find.byKey(ValueKey(key));
    if (control.evaluate().isEmpty) return;
    await tester.ensureVisible(control.first);
    await tester.pumpAndSettle();
    await tester.tap(control.first);
    await tester.pumpAndSettle();
  }

  for (var count = 0; count < 6 && sheet.evaluate().isNotEmpty; count++) {
    await tapIfShown('uploader-facebook-ai-no');
    await tapIfShown('uploader-facebook-publish');
    await tapIfShown('uploader-youtube-made-for-kids-no');
    await tapIfShown('uploader-youtube-synthetic-no');
    final privacy = find.byKey(const ValueKey('uploader-tiktok-privacy'));
    if (privacy.evaluate().isNotEmpty) {
      await tester.ensureVisible(privacy);
      await tester.pumpAndSettle();
      await tester.tap(privacy);
      await tester.pumpAndSettle();
      // The open menu's entry is the last of each label's copies.
      final label = [
        'เฉพาะฉัน', 'Only me', 'ผู้ติดตาม', 'Followers', 'ทุกคน', 'Everyone',
      ].map(find.text).firstWhere((label) => label.evaluate().isNotEmpty);
      await tester.tap(label.last);
      await tester.pumpAndSettle();
    }
    // With a clip already chosen, TikTok's agreement is asked here too.
    final music = find.byKey(const ValueKey('uploader-tiktok-music-consent'));
    if (music.evaluate().isNotEmpty &&
        tester.widget<CheckboxListTile>(music).value != true) {
      await tapIfShown('uploader-tiktok-music-consent');
    }
    await tapIfShown('uploader-platform-settings-save');
  }
}
