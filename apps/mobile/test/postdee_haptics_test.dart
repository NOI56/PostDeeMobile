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
          ]);
        })),
      ),
    );

void main() {
  testWidgets('reduced motion suppresses touch feedback', (tester) async {
    final haptics = recordHaptics(tester);
    await tester.pumpWidget(_app(reducedMotion: true));
    for (final label in ['Select', 'Create', 'Accepted']) {
      await tester.tap(find.text(label));
      await tester.pump();
    }
    expect(haptics, isEmpty);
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
      for (final label in ['Select', 'Create', 'Accepted']) {
        await tester.tap(find.text(label));
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    });
  }
}
