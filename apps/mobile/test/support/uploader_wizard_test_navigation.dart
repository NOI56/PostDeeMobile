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

/// The Back/Next bar slides away while the seller scrolls a step down. Like
/// the seller, scroll back up a little to bring it back before using it.
Future<void> showUploaderActionBar(WidgetTester tester) async {
  final bar = find.byKey(const ValueKey('uploader-sticky-action-bar'));
  if (bar.evaluate().isEmpty || bar.hitTestable().evaluate().isNotEmpty) {
    return;
  }
  await tester.drag(uploaderMainScroll, const Offset(0, 160));
  await tester.pumpAndSettle();
}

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
