import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// A signed-in Firebase session lives in app storage. Backup or device transfer
// would carry it to a device the backup-account owner controls.
void main() {
  final manifest =
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

  test('Android disables backup and device transfer of app data', () {
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'));

    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml');
    expect(rules.existsSync(), isTrue);
    final xml = rules.readAsStringSync();
    expect(xml, contains('<cloud-backup>'));
    expect(xml, contains('<device-transfer>'));
    for (final domain in ['root', 'file', 'database', 'sharedpref', 'external']) {
      expect(
        RegExp('<exclude domain="$domain" path="\\."\\s*/>').allMatches(xml),
        hasLength(2),
        reason: '$domain must be excluded from cloud backup and device transfer',
      );
    }
  });

  // PostDee shows no ads in the app. The TikTok App Events SDK needs the
  // advertising ID permission to tell which of PostDee's TikTok ads led to an
  // install, so it stays (the Play Console declaration says so). The Privacy
  // Sandbox permissions are not needed by anything, and Firebase Analytics
  // must still never read the ID.
  test('Android keeps only the advertising ID permission ad measurement needs',
      () {
    expect(manifest,
        contains('xmlns:tools="http://schemas.android.com/tools"'));
    expect(
      manifest,
      isNot(contains('<uses-permission android:name='
          '"com.google.android.gms.permission.AD_ID" tools:node="remove"/>')),
      reason: 'TikTok ad measurement reads the advertising ID',
    );
    for (final permission in [
      'android.permission.ACCESS_ADSERVICES_AD_ID',
      'android.permission.ACCESS_ADSERVICES_ATTRIBUTION',
    ]) {
      expect(
        manifest,
        contains(
            '<uses-permission android:name="$permission" tools:node="remove"/>'),
        reason: '$permission must be removed from the merged manifest',
      );
    }
    expect(
      RegExp(r'android:name="google_analytics_adid_collection_enabled"\s+'
              r'android:value="false"')
          .hasMatch(manifest),
      isTrue,
    );
  });

  // JitPack builds artifacts from GitHub repositories, so Gradle may fetch
  // only TikTok's App Events SDK from it, at one pinned version.
  test('Android fetches only the pinned TikTok SDK from JitPack', () {
    final rootBuild = File('android/build.gradle.kts').readAsStringSync();
    expect(rootBuild, contains('url = uri("https://jitpack.io")'));
    expect(
      rootBuild,
      contains('content { includeGroup("com.github.tiktok") }'),
    );
    expect('jitpack'.allMatches(rootBuild), hasLength(1));
    final appBuild = File('android/app/build.gradle.kts').readAsStringSync();
    expect(
      appBuild,
      contains(
          'implementation("com.github.tiktok:tiktok-business-android-sdk:1.7.1")'),
    );
  });

  test('Android no longer claims the unused postdee://billing deep link', () {
    expect(manifest, isNot(contains('android:host="billing"')));
  });

  // firebase_crashlytics ships bool com.crashlytics.RequireBuildId=false
  // because the app does not apply the Crashlytics Gradle plugin. Crashlytics
  // reads that bool by name, so release resource shrinking removes it. Then
  // Crashlytics demands a build ID and the release app crashes at launch
  // (seen on the POCO on 2026-11-24). keep.xml must keep the bool.
  test('Android release keeps the Crashlytics build-ID switch', () {
    final keep = File('android/app/src/main/res/raw/keep.xml');
    expect(keep.existsSync(), isTrue);
    final xml = keep.readAsStringSync();
    expect(xml, contains('xmlns:tools="http://schemas.android.com/tools"'));
    expect(
      // The shrinker matches R-style names: dots become underscores.
      RegExp(r'tools:keep="[^"]*@bool/com_crashlytics_RequireBuildId')
          .hasMatch(xml),
      isTrue,
    );
  });

  // google_sign_in reads string default_web_client_id by name when the
  // GOOGLE_SERVER_CLIENT_ID define is empty; release shrinking would remove
  // it and Google sign-in would then fail on store builds only.
  test('Android release keeps the Google sign-in web client id', () {
    final xml =
        File('android/app/src/main/res/raw/keep.xml').readAsStringSync();
    final keep = RegExp(r'tools:keep="([^"]*)"').firstMatch(xml)?.group(1);
    expect(keep, isNotNull);
    expect(keep!.split(',').map((entry) => entry.trim()),
        containsAll(<String>[
          '@bool/com_crashlytics_RequireBuildId',
          '@string/default_web_client_id',
        ]));
  });

  // RevenueCat's Amazon Appstore module ends its consumer keep rules with a
  // global -dontoptimize, which turned R8 optimization off for the whole app
  // (Play Console: DEX optimization 0% up to build 2019). The release build
  // ignores that module's rules, repeats the others itself, and the store
  // build helper refuses merged rules that contain -dontoptimize.
  test('Android release keeps R8 code optimization on', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle,
        contains('getDefaultProguardFile("proguard-android-optimize.txt")'));
    expect(gradle,
        contains('ignoreFrom("com.revenuecat.purchases:purchases-store-amazon")'));

    final rules = File('android/app/proguard-rules.pro').readAsStringSync();
    expect(rules, contains('-dontwarn com.amazon.**'));
    expect(rules, contains('-keep class com.amazon.** {*;}'));
    expect(RegExp(r'^\s*-dontoptimize', multiLine: true).hasMatch(rules),
        isFalse);

    final script = File('tool/postdee-production.ps1').readAsStringSync();
    expect(script,
        contains(r"'build\app\outputs\mapping\release\configuration.txt'"));
    expect(script, contains(r"-Pattern '^\s*-dontoptimize\b'"));
    expect(script, contains(r'exit $flutterExitCode'));
  });

  // Without this define the release IPA keeps the cleartext localhost default
  // while Firebase sign-in is enabled.
  test('iOS release IPA targets the production HTTPS API', () {
    final workflow =
        File('../../.github/workflows/build_ios.yml').readAsStringSync();

    expect(workflow,
        contains('--dart-define=API_BASE_URL=https://postdee-api.onrender.com'));
  });

  // Store builds must hide Dart class and function names, and the symbol files
  // that turn obfuscated crash traces back into readable names must be kept.
  test('Android production builds obfuscate Dart code and keep the symbol files',
      () {
    final script = File('tool/postdee-production.ps1').readAsStringSync();

    expect(script,
        contains(r"if ($Command -in @('build-apk', 'build-appbundle')) {"));
    expect(script, contains(r"Join-Path $mobileRoot 'build\symbols\android'"));
    expect(
        script,
        contains(
            r'''$obfuscationArgs = @('--obfuscate', "--split-debug-info=$symbolsDirectory")'''));
    expect(
        script,
        contains(
            r'''& $flutter @flutterCommand "--dart-define-from-file=$mergedDefines" @obfuscationArgs @FlutterArgs'''));
    expect(script, contains('--no-obfuscate is not allowed'));
  });

  // Without the uploaded symbol files, crash traces from the obfuscated IPA
  // cannot be read.
  test('iOS release IPA obfuscates Dart code and uploads the symbol files', () {
    final workflow =
        File('../../.github/workflows/build_ios.yml').readAsStringSync();

    expect(workflow, contains('--obfuscate'));
    expect(workflow, contains('--split-debug-info=build/symbols/ios'));
    expect(workflow, contains('path: apps/mobile/build/symbols/ios'));
    expect(workflow, contains('if-no-files-found: error'));
  });
}
