import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records `HapticFeedback` requests sent to the platform during a test.
List<String?> recordHaptics(WidgetTester tester) {
  final calls = <String?>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') {
      calls.add(call.arguments as String?);
    }
    return null;
  });
  addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return calls;
}
