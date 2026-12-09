import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// "เก็บโพสต์นี้ไว้ไหม?" (Keep this post?): the composer asks it before it
/// closes, and since 2026-12-10 also before another draft or clip set
/// replaces a post with unsaved changes.
const keepPostDialogKey = ValueKey('uploader-exit-dialog');
const keepPostKeepEditingKey = ValueKey('uploader-exit-keep-editing');
const keepPostDiscardKey = ValueKey('uploader-exit-discard');
const keepPostSaveKey = ValueKey('uploader-exit-save');

Future<void> _pumpAndSettle(WidgetTester tester) => tester.pumpAndSettle();

/// Answers "Leave without saving" when the composer asks; does nothing when
/// it does not (the post on screen had no unsaved changes).
Future<void> leaveUnsavedPostIfAsked(WidgetTester tester,
    {Future<void> Function(WidgetTester tester) settle = _pumpAndSettle}) async {
  final discard = find.byKey(keepPostDiscardKey);
  if (discard.evaluate().isEmpty) return;
  await tester.tap(discard);
  await settle(tester);
}
