import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Continue button of the guide sheet that opens before a channel's
/// connection page (`lib/features/platforms/connect_guide_sheet.dart`).
final connectGuideContinue =
    find.byKey(const ValueKey('connect-guide-continue'));

/// The account type sheet's choice that goes on to the connection page:
/// Instagram's professional account or a Facebook Page
/// (`lib/features/platforms/connect_account_type_sheet.dart`). Instagram and
/// Facebook open that sheet instead of the guide since 2026-12-16.
final connectAccountTypeContinue = find.byWidgetPredicate((widget) =>
    widget.key == const ValueKey('connect-account-type-professional') ||
    widget.key == const ValueKey('connect-account-type-page'));

/// Call right after the tap on a channel's Connect or Reconnect button. Opens
/// the sheet that comes before the connection page and goes on: the guide's
/// Continue, or the account type sheet's professional account or Page. Pumps
/// one frame, so the test goes on exactly where the connect tap used to leave
/// it: the link request has started.
Future<void> continueConnectGuide(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final guide = connectGuideContinue.evaluate().isNotEmpty;
  final target = guide ? connectGuideContinue : connectAccountTypeContinue;
  expect(target, findsOneWidget,
      reason: 'The connect guide (or, for Instagram and Facebook, the account '
          'type sheet) should open before the connection page.');
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pump();
}
