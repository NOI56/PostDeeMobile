import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/shared/postdee_sounds.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/sound_recorder.dart';

void main() {
  // Runs first, while the device settings still use their platform channel.
  testWidgets('unavailable device settings keep sounds on and playing',
      (tester) async {
    PostDeeSounds.debugReset();
    addTearDown(PostDeeSounds.debugReset);
    final messenger = tester.binding.defaultBinaryMessenger;
    const prefsChannel = MethodChannel('plugins.flutter.io/shared_preferences');
    messenger.setMockMethodCallHandler(prefsChannel, (call) async {
      throw PlatformException(code: 'unavailable');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(prefsChannel, null));
    final sounds = <String>[];
    messenger.setMockMethodCallHandler(PostDeeSounds.channel, (call) async {
      sounds.add((call.arguments as Map<Object?, Object?>)['sound'] as String);
      return true;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(PostDeeSounds.channel, null));

    await PostDeeSounds.load();
    expect(PostDeeSounds.enabled.value, isTrue);
    PostDeeSounds.success();
    await tester.pump();
    expect(sounds, ['success']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plays the success and failure sounds by name', (tester) async {
    final sounds = recordSounds(tester);
    PostDeeSounds.success();
    PostDeeSounds.failure();
    await tester.pump();
    expect(sounds, ['success', 'failure']);
  });

  testWidgets('the same sound waits 1500 ms before it plays again',
      (tester) async {
    final sounds = recordSounds(tester);
    PostDeeSounds.success();
    await tester.pump();
    PostDeeSounds.success();
    await tester.pump(const Duration(milliseconds: 1400));
    PostDeeSounds.success();
    await tester.pump();
    expect(sounds, ['success']);

    // A different sound has its own wait.
    PostDeeSounds.failure();
    await tester.pump();
    expect(sounds, ['success', 'failure']);

    await tester.pump(const Duration(milliseconds: 200));
    PostDeeSounds.success();
    await tester.pump();
    expect(sounds, ['success', 'failure', 'success']);
  });

  testWidgets('a saved "off" silences every sound', (tester) async {
    final sounds = recordSounds(tester,
        savedPreferences: {PostDeeSounds.enabledKey: false});
    expect(PostDeeSounds.enabled.value, isTrue);
    PostDeeSounds.success();
    PostDeeSounds.failure();
    await tester.pump();
    expect(sounds, isEmpty);
    expect(PostDeeSounds.enabled.value, isFalse);
  });

  testWidgets('setEnabled updates the setting at once and saves it',
      (tester) async {
    final sounds = recordSounds(tester);
    var changes = 0;
    void listener() => changes++;
    PostDeeSounds.enabled.addListener(listener);
    addTearDown(() => PostDeeSounds.enabled.removeListener(listener));

    final saving = PostDeeSounds.setEnabled(false);
    expect(PostDeeSounds.enabled.value, isFalse);
    await saving;
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool(PostDeeSounds.enabledKey), isFalse);
    PostDeeSounds.success();
    await tester.pump();
    expect(sounds, isEmpty);

    await PostDeeSounds.setEnabled(true);
    expect(preferences.getBool(PostDeeSounds.enabledKey), isTrue);
    expect(changes, 2);
    PostDeeSounds.failure();
    await tester.pump();
    expect(sounds, ['failure']);
  });

  testWidgets('a choice made while loading is not overwritten by the load',
      (tester) async {
    recordSounds(tester, savedPreferences: {PostDeeSounds.enabledKey: false});
    final loading = PostDeeSounds.load();
    await PostDeeSounds.setEnabled(true);
    await loading;
    await PostDeeSounds.load();
    expect(PostDeeSounds.enabled.value, isTrue);
  });

  testWidgets('load is idempotent', (tester) async {
    recordSounds(tester, savedPreferences: {PostDeeSounds.enabledKey: false});
    await PostDeeSounds.load();
    expect(PostDeeSounds.enabled.value, isFalse);
    // A later change on disk is not re-read; the screen's choice stays.
    SharedPreferences.setMockInitialValues({PostDeeSounds.enabledKey: true});
    await PostDeeSounds.load();
    expect(PostDeeSounds.enabled.value, isFalse);
  });

  for (final error in [
    PlatformException(code: 'unavailable'),
    MissingPluginException('No result sounds here'),
  ]) {
    testWidgets('a platform without sounds never fails: ${error.runtimeType}',
        (tester) async {
      recordSounds(tester);
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(PostDeeSounds.channel, (call) async {
        throw error;
      });
      PostDeeSounds.success();
      PostDeeSounds.failure();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('debugReset forgets the wait and the setting', (tester) async {
    final sounds = recordSounds(tester);
    await PostDeeSounds.setEnabled(false);
    PostDeeSounds.debugReset();
    SharedPreferences.setMockInitialValues({});
    expect(PostDeeSounds.enabled.value, isTrue);
    PostDeeSounds.success();
    await tester.pump();
    PostDeeSounds.debugReset();
    PostDeeSounds.success();
    await tester.pump();
    expect(sounds, ['success', 'success']);
  });

  group('iOS Runner', () {
    String read(String path) => File(path).readAsStringSync();

    test('registers a result-sound player on the same channel', () {
      final source = read('ios/Runner/AppDelegate.swift');
      expect(source, contains('"${PostDeeSounds.channel.name}"'));
      expect(source, contains('registrar(forPlugin: "ResultSounds")'));
      expect(source, contains('ResultSounds.register(with: registrar)'));
      expect(source, contains('call.method == "play"'));
      expect(source, contains('"success": "post_result_success"'));
      expect(source, contains('"failure": "post_result_failure"'));
      // System sounds follow the Ring/Silent switch and mix with other
      // apps' music whatever the app's shared audio session is.
      expect(source, contains('import AudioToolbox'));
      expect(source, contains('AudioServicesCreateSystemSoundID('));
      expect(source, contains('AudioServicesPlaySystemSoundWithCompletion('));
      // video_player owns that session for the video preview.
      for (final sessionCall in ['AVAudioSession', 'setCategory']) {
        expect(source, isNot(contains(sessionCall)), reason: sessionCall);
      }
    });

    test('bundles the Android sound files instead of a second copy', () {
      final project = read('ios/Runner.xcodeproj/project.pbxproj');
      final resources = RegExp(
              r'97C146EC1CF9000F007C117D /\* Resources \*/ = \{([\s\S]*?)\n\s*\};')
          .firstMatch(project)!
          .group(1)!;
      for (final name in ['post_result_success', 'post_result_failure']) {
        expect(resources, contains('$name.wav in Resources'), reason: name);
        final path = '../android/app/src/main/res/raw/$name.wav';
        expect(project, contains('path = $path; sourceTree = SOURCE_ROOT;'),
            reason: name);
        // SOURCE_ROOT is the ios folder that holds Runner.xcodeproj.
        expect(File('ios/$path').existsSync(), isTrue, reason: name);
      }
    });
  });
}
