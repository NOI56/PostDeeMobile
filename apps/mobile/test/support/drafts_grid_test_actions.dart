import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shared steps for the composer's full-screen drafts grid
/// (`PublishDraftsScreen`): open it, pick drafts in select mode, and delete
/// them with the grid's single confirmation.
///
/// Every step takes an optional [settle] so tests with a running AI caption
/// (whose progress never settles) can pump a fixed time instead.
typedef DraftsGridSettle = Future<void> Function(WidgetTester tester);

Future<void> _pumpAndSettle(WidgetTester tester) async {
  await tester.pumpAndSettle();
}

const draftsGridScreenKey = ValueKey('publish-drafts-screen');
const draftsGridScrollKey = ValueKey('publish-drafts-scroll');
const draftsGridCloseKey = ValueKey('publish-drafts-close');
const draftsGridSelectKey = ValueKey('publish-drafts-select');
const draftsGridDeleteSelectedKey = ValueKey('publish-drafts-delete-selected');
const draftsGridDeleteDialogKey = ValueKey('publish-drafts-delete-dialog');
const draftsGridDeleteConfirmKey = ValueKey('publish-drafts-delete-confirm');
const draftsGridDeleteCancelKey = ValueKey('publish-drafts-delete-cancel');
const draftsGridDeleteResultKey = ValueKey('publish-drafts-delete-result');

/// The tappable tile of the draft entry whose primary draft is [id].
Finder draftGridTile(String id) => find.byKey(ValueKey('publish-draft-$id'));

/// Every thumbnail tile currently built in the grid.
Finder get draftGridTiles => find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> &&
          key.value.startsWith('publish-draft-tile-');
    });

/// The tile's accessibility label: `'<title>, <kind>, <saved time>'`.
String draftGridTileLabel(WidgetTester tester, String id) =>
    tester.widget<Semantics>(draftGridTile(id)).properties.label ?? '';

Future<void> _tapKey(WidgetTester tester, Key key, DraftsGridSettle settle) =>
    _tapFinder(tester, find.byKey(key), settle);

/// Scrolls the grid back to its header so the first tiles are built.
Future<void> scrollDraftsGridToTop(WidgetTester tester,
    {DraftsGridSettle settle = _pumpAndSettle}) async {
  tester
      .state<ScrollableState>(find.descendant(
          of: find.byKey(draftsGridScrollKey),
          matching: find.byType(Scrollable)).first)
      .position
      .jumpTo(0);
  await settle(tester);
}

Future<void> _tapFinder(
    WidgetTester tester, Finder finder, DraftsGridSettle settle) async {
  if (finder.evaluate().isEmpty &&
      find.byKey(draftsGridScrollKey).evaluate().isNotEmpty) {
    await scrollDraftsGridToTop(tester, settle: settle);
  }
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await settle(tester);
  await tester.tap(finder);
  await settle(tester);
}

/// Taps the composer's Drafts button, which pushes the grid.
Future<void> openDraftsGrid(WidgetTester tester,
    {DraftsGridSettle settle = _pumpAndSettle}) async {
  final button = find.byKey(const ValueKey('uploader-open-drafts'));
  await tester.ensureVisible(button);
  await settle(tester);
  await tester.tap(button);
  await settle(tester);
  expect(find.byKey(draftsGridScreenKey), findsOneWidget);
}

/// Turns on select mode with the Select action and toggles each of [ids].
Future<void> selectDraftsInGrid(WidgetTester tester, Iterable<String> ids,
    {DraftsGridSettle settle = _pumpAndSettle}) async {
  if (find.byKey(draftsGridDeleteSelectedKey).evaluate().isEmpty) {
    await _tapKey(tester, draftsGridSelectKey, settle);
  }
  for (final id in ids) {
    await _tapFinder(tester, draftGridTile(id), settle);
  }
}

/// Taps "Delete (N)" and answers the grid's one confirmation.
Future<void> deleteSelectedDraftsInGrid(WidgetTester tester,
    {bool confirm = true, DraftsGridSettle settle = _pumpAndSettle}) async {
  await _tapKey(tester, draftsGridDeleteSelectedKey, settle);
  expect(find.byKey(draftsGridDeleteDialogKey), findsOneWidget);
  await _tapKey(
      tester,
      confirm ? draftsGridDeleteConfirmKey : draftsGridDeleteCancelKey,
      settle);
}

/// Selects [ids] and deletes them with one confirmation.
Future<void> deleteDraftsFromGrid(WidgetTester tester, Iterable<String> ids,
    {DraftsGridSettle settle = _pumpAndSettle}) async {
  await selectDraftsInGrid(tester, ids, settle: settle);
  await deleteSelectedDraftsInGrid(tester, settle: settle);
}

/// Leaves the grid with its close button. In select mode the first tap only
/// ends the selection, so it is tapped again.
Future<void> closeDraftsGrid(WidgetTester tester,
    {DraftsGridSettle settle = _pumpAndSettle}) async {
  if (find.byKey(draftsGridDeleteSelectedKey).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(draftsGridCloseKey));
    await settle(tester);
  }
  await tester.tap(find.byKey(draftsGridCloseKey));
  await settle(tester);
  // A fixed-time settle can end before the page transition finishes.
  for (var frame = 0;
      frame < 20 && find.byKey(draftsGridScreenKey).evaluate().isNotEmpty;
      frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(find.byKey(draftsGridScreenKey), findsNothing);
}
