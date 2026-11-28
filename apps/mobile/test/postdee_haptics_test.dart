import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/shared/postdee_haptics.dart';

import 'support/haptic_recorder.dart';

Widget _app({bool reducedMotion = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reducedMotion),
        child: Scaffold(body: Builder(builder: (context) {
          return Column(children: [
            TextButton(
                onPressed: () => PostDeeHaptics.selection(context),
                child: const Text('Select')),
            TextButton(
                onPressed: () => PostDeeHaptics.primary(context),
                child: const Text('Create')),
            TextButton(
                onPressed: () => PostDeeHaptics.success(context),
                child: const Text('Accepted')),
            TextButton(
                onPressed: () => PostDeeHaptics.failure(context),
                child: const Text('Needs attention')),
          ]);
        })),
      ),
    );

void main() {
  testWidgets('reduced motion suppresses touch feedback', (tester) async {
    final haptics = recordHaptics(tester);
    await tester.pumpWidget(_app(reducedMotion: true));
    for (final label in ['Select', 'Create', 'Accepted', 'Needs attention']) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    expect(haptics, isEmpty);
  });

  testWidgets('each moment sends its own touch feedback once', (tester) async {
    final haptics = recordHaptics(tester);
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Accepted'));
    await tester.pump();
    expect(haptics, ['HapticFeedbackType.mediumImpact']);
    await tester.tap(find.text('Needs attention'));
    await tester.pump();
    // HapticFeedback.vibrate() reaches the platform without an argument.
    expect(haptics, ['HapticFeedbackType.mediumImpact', null]);
  });

  for (final error in [
    PlatformException(code: 'unavailable'),
    MissingPluginException('Haptics unavailable'),
  ]) {
    testWidgets(
        'unavailable haptics do not fail an action: ${error.runtimeType}',
        (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') throw error;
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await tester.pumpWidget(_app());
      for (final label in ['Select', 'Create', 'Accepted', 'Needs attention']) {
        await tester.tap(find.text(label));
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    });
  }
}
