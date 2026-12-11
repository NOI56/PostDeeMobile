import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Owner decision 2026-12-11: a member may leave PostDee while a post is
// prepared and sent. Android keeps an app running in the background only
// while it shows a foreground service, and since Android 14 that service
// must name its type in the manifest and hold the matching permission;
// Google Play then asks for the same type in its declaration form
// (docs/PLAY_STORE_LISTING.md, "Foreground service"). A missing piece is
// found only on a phone, so these checks read the files.

const _kotlinDir = 'android/app/src/main/kotlin/com/postdee/postdee_mobile';

String _manifest() =>
    File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

String _service() =>
    File('$_kotlinDir/BackgroundSendService.kt').readAsStringSync();

void main() {
  test('the manifest declares a private dataSync service and its permissions',
      () {
    final manifest = _manifest();
    for (final permission in const [
      'android.permission.FOREGROUND_SERVICE',
      'android.permission.FOREGROUND_SERVICE_DATA_SYNC',
      'android.permission.WAKE_LOCK',
    ]) {
      expect(manifest, contains('<uses-permission android:name="$permission"/>'),
          reason: permission);
    }
    final service = RegExp(r'<service\s+android:name="\.BackgroundSendService"'
            r'[^>]*>')
        .firstMatch(manifest)
        ?.group(0);
    expect(service, isNotNull, reason: 'the service must be declared');
    expect(service, contains('android:exported="false"'));
    expect(service, contains('android:foregroundServiceType="dataSync"'));
    // Swiping PostDee away also ends the Flutter engine doing the work.
    expect(service, contains('android:stopWithTask="true"'));
  });

  test('the service starts as dataSync, never restarts itself and stops on '
      'its time limit', () {
    final service = _service();
    expect(service, contains('ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC'));
    expect(service, contains('START_NOT_STICKY'));
    // Android 15+: dataSync runs 6 hours a day at most, then onTimeout.
    expect(service, contains('override fun onTimeout(startId: Int, fgsType: Int)'));
    // The wake lock always has a ceiling, so a lost stop cannot drain the
    // battery.
    expect(service, contains('PowerManager.PARTIAL_WAKE_LOCK'));
    expect(service, contains('acquire(MAX_HOLD_MS)'));
    expect(service, contains('const val CHANNEL = "com.postdee.postdee_mobile/background_send"'));
  });

  test('MainActivity answers the channel and stops the service with the engine',
      () {
    final activity = File('$_kotlinDir/MainActivity.kt').readAsStringSync();
    expect(activity, contains('BackgroundSendService.CHANNEL'));
    expect(activity, contains('BackgroundSendService.handle(this, call, result)'));
    expect(activity, contains('BackgroundSendService.stop(this)'));
    final dart =
        File('lib/core/platform/postdee_background_send.dart').readAsStringSync();
    expect(dart, contains("'com.postdee.postdee_mobile/background_send'"));
  });

  test('the sending channel is named in every interface language', () {
    // English is the default folder; Android uses "tl" for Filipino.
    const folders = [
      'values',
      'values-th',
      'values-vi',
      'values-tl',
      'values-ja',
      'values-es',
      'values-pt',
    ];
    final service = _service();
    expect(service, contains('R.string.send_channel_name'));
    expect(service, contains('R.string.send_channel_description'));
    final seen = <String>{};
    for (final folder in folders) {
      final strings =
          File('android/app/src/main/res/$folder/strings.xml').readAsStringSync();
      for (final name in const ['send_channel_name', 'send_channel_description']) {
        final value = RegExp('<string name="$name">([^<]+)</string>')
            .firstMatch(strings)
            ?.group(1);
        expect(value, isNotNull, reason: '$folder/$name');
        expect(value!.trim(), isNotEmpty, reason: '$folder/$name');
        if (name == 'send_channel_name') seen.add(value);
      }
    }
    expect(seen, hasLength(folders.length),
        reason: 'each language has its own channel name');
  });
}
