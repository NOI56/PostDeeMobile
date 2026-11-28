import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/shared/postdee_sounds.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records the result sounds the app asks the platform to play during a test.
///
/// Starts from a fresh [PostDeeSounds] state and gives the device settings an
/// in-memory store holding [savedPreferences] (an unmocked store never
/// answers in a widget test, so the first play would wait forever).
List<String> recordSounds(WidgetTester tester,
    {Map<String, Object> savedPreferences = const {}}) {
  PostDeeSounds.debugReset();
  SharedPreferences.setMockInitialValues(savedPreferences);
  final sounds = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(PostDeeSounds.channel, (call) async {
    if (call.method == 'play') {
      sounds.add((call.arguments as Map<Object?, Object?>)['sound'] as String);
    }
    return true;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(PostDeeSounds.channel, null);
    PostDeeSounds.debugReset();
  });
  return sounds;
}
