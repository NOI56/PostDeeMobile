import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/platform/host_platform.dart';

void main() {
  test('the website is never an Apple device and never asks dart:io', () {
    // In a browser Platform.isIOS throws. Asking it while building the
    // sign-in screen greyed out the whole page on the first Firebase web run
    // (2026-11-28).
    var askedDartIo = false;
    final result = runsOnAppleDevice(
      isWeb: true,
      isAppleDevice: () {
        askedDartIo = true;
        return true;
      },
    );

    expect(result, isFalse);
    expect(askedDartIo, isFalse);
  });

  test('an app build answers from the device', () {
    expect(runsOnAppleDevice(isWeb: false, isAppleDevice: () => true), isTrue);
    expect(
      runsOnAppleDevice(isWeb: false, isAppleDevice: () => false),
      isFalse,
    );
  });

  test('the default answer matches dart:io on the test machine', () {
    expect(runsOnAppleDevice(), Platform.isIOS || Platform.isMacOS);
  });

  test('Apple sign-in and deletion use the browser-safe check', () {
    for (final path in [
      'lib/features/auth/firebase_apple_auth_gateway.dart',
      'lib/features/auth/firebase_account_access_revoker.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source, contains('runsOnAppleDevice()'), reason: path);
      expect(source, isNot(contains('Platform.isIOS')), reason: path);
    }
  });
}
