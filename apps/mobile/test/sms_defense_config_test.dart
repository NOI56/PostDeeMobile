import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// reCAPTCHA SMS defense scores each phone verification SMS request before the
// sign-in system sends it. On Android it needs the reCAPTCHA SDK 18.5.1 or
// later in the app (FIREBASE_SETUP.md, "SMS fraud check"); without it the
// project's ENFORCE mode would refuse this app's SMS requests.
void main() {
  test('Android ships the reCAPTCHA SDK at 18.5.1 or later', () {
    final gradle =
        File('android/app/build.gradle.kts').readAsStringSync();
    final match = RegExp(
      r'implementation\("com\.google\.android\.recaptcha:recaptcha:(\d+)\.(\d+)\.(\d+)"\)',
    ).firstMatch(gradle);
    expect(match, isNotNull,
        reason: 'the reCAPTCHA SDK dependency is missing from the app');
    final version = [for (var i = 1; i <= 3; i++) int.parse(match!.group(i)!)];
    final atLeast = version[0] > 18 ||
        (version[0] == 18 &&
            (version[1] > 5 || (version[1] == 5 && version[2] >= 1)));
    expect(atLeast, isTrue, reason: 'found ${version.join('.')}');
  });
}
