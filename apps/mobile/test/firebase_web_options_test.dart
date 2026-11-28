import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/firebase_web_options.dart';

// Staging has its own Firebase project, separate from Production, so test
// accounts never mix with real users. The first Staging website build
// (2026-11-29) used the Production project because the web settings had one
// value for every build.
void main() {
  test('a Staging website signs in to the Staging Firebase project', () {
    final options = PostDeeFirebaseWebOptions.forBuild(isStaging: true);

    expect(options.projectId, 'project-798caf7e-85b8-45e3-af7');
    expect(options.authDomain, 'project-798caf7e-85b8-45e3-af7.firebaseapp.com');
    expect(options.appId, startsWith('1:948899042298:web:'));
  });

  test('a Production website keeps the Production Firebase project', () {
    final options = PostDeeFirebaseWebOptions.forBuild(isStaging: false);

    expect(options.projectId, 'postdee-3c163');
    expect(options.authDomain, 'postdee-3c163.firebaseapp.com');
    expect(options.appId, startsWith('1:121898224944:web:'));
  });

  test('the two projects never share an app or sender id', () {
    final staging = PostDeeFirebaseWebOptions.forBuild(isStaging: true);
    final production = PostDeeFirebaseWebOptions.forBuild(isStaging: false);

    expect(staging.appId, isNot(production.appId));
    expect(staging.messagingSenderId, isNot(production.messagingSenderId));
    expect(staging.apiKey, isNot(production.apiKey));
  });

  test('the default follows the build flag (Production in tests)', () {
    expect(PostDeeFirebaseWebOptions.currentPlatform.projectId, 'postdee-3c163');
  });
}
