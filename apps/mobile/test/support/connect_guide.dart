import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Continue button of the guide sheet that opens before a channel's
/// connection page (`lib/features/platforms/connect_guide_sheet.dart`).
final connectGuideContinue =
    find.byKey(const ValueKey('connect-guide-continue'));

/// Call right after the tap on a channel's Connect or Reconnect button. Opens
/// the guide, taps Continue and pumps one frame, so the test goes on exactly
/// where the connect tap used to leave it: the link request has started.
Future<void> continueConnectGuide(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(connectGuideContinue, findsOneWidget,
      reason: 'The connect guide should open before the connection page.');
  await tester.ensureVisible(connectGuideContinue);
  await tester.pumpAndSettle();
  await tester.tap(connectGuideContinue);
  await tester.pump();
}
