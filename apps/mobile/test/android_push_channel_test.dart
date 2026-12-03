import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Firebase Messaging shows a push on the channel the manifest names. Without
// one, Android files PostDee's pushes under a generic "Miscellaneous"
// category. The app makes its own named channel when it opens; until then
// (a push that arrives before the first launch after an update) Firebase
// keeps using its fallback channel, so nothing is lost.

const _kotlinDir = 'android/app/src/main/kotlin/com/postdee/postdee_mobile';

String _manifestChannelId() {
  final manifest =
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  final match = RegExp(
    r'android:name="com\.google\.firebase\.messaging\.default_notification_channel_id"\s+'
    r'android:value="([^"]+)"',
  ).firstMatch(manifest);
  expect(match, isNotNull,
      reason: 'the manifest must name a default push channel');
  return match!.group(1)!;
}

String? _stringResource(String folder, String name) {
  final file = File('android/app/src/main/res/$folder/strings.xml');
  if (!file.existsSync()) return null;
  return RegExp('<string name="$name">([^<]+)</string>')
      .firstMatch(file.readAsStringSync())
      ?.group(1);
}

void main() {
  test('the manifest default push channel is the one the app creates', () {
    final id = _manifestChannelId();
    final channel =
        File('$_kotlinDir/PushNotificationChannel.kt').readAsStringSync();
    expect(channel, contains('const val ID = "$id"'));
    // Same importance as Firebase's fallback channel: sound, no pop-up.
    expect(channel, contains('NotificationManager.IMPORTANCE_DEFAULT'));
    expect(channel, contains('R.string.push_channel_name'));
    expect(channel, contains('R.string.push_channel_description'));

    final activity = File('$_kotlinDir/MainActivity.kt').readAsStringSync();
    expect(activity, contains('PushNotificationChannel.ensure(this)'));
  });

  test('the push channel is named in every interface language', () {
    // English is the default folder; Android uses "tl" for Filipino.
    for (final folder in const [
      'values',
      'values-th',
      'values-vi',
      'values-tl',
      'values-ja',
    ]) {
      for (final name in const [
        'push_channel_name',
        'push_channel_description',
      ]) {
        final value = _stringResource(folder, name);
        expect(value, isNotNull, reason: '$folder/strings.xml lacks $name');
        expect(value!.trim(), isNotEmpty, reason: '$folder: $name is empty');
      }
    }
    // Customer text never names an outside provider.
    for (final folder in const ['values', 'values-th']) {
      final xml = File('android/app/src/main/res/$folder/strings.xml')
          .readAsStringSync();
      expect(xml.toLowerCase(), isNot(contains('firebase')));
    }
  });
}
