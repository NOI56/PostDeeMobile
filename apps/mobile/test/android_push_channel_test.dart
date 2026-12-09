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
    expect(channel, contains('R.string.push_channel_name'));
    expect(channel, contains('R.string.push_channel_description'));

    final activity = File('$_kotlinDir/MainActivity.kt').readAsStringSync();
    expect(activity, contains('PushNotificationChannel.ensure(this)'));
  });

  // Owner 2026-12-06: a post result must pop up at the top of the screen,
  // not only sit in the status bar. Android shows that pop-up only for a
  // high-importance channel, and an app can never raise the importance of a
  // channel it already made, so the pop-up needs a new channel id.
  test('pushes pop up at the top through a new high-importance channel', () {
    final channel =
        File('$_kotlinDir/PushNotificationChannel.kt').readAsStringSync();
    const legacyId = 'postdee_updates';
    expect(_manifestChannelId(), isNot(legacyId),
        reason: 'the default-importance channel of 2026-12-03 cannot be '
            'raised; the manifest must name the new one');
    expect(channel, contains('NotificationManager.IMPORTANCE_HIGH'));
    // The old channel goes away once the new one exists, so the phone's
    // settings list PostDee's notifications once.
    expect(channel, contains('const val LEGACY_ID = "$legacyId"'));
    expect(channel, contains('deleteNotificationChannel(LEGACY_ID)'));
    // A member who silenced or blocked the old channel keeps that choice.
    expect(channel,
        contains('legacyImportance < NotificationManager.IMPORTANCE_DEFAULT'));
  });

  test('the push channel is named in every interface language', () {
    // English is the default folder; Android uses "tl" for Filipino.
    // Spanish and Portuguese cover every country variant of each language.
    const folders = [
      'values',
      'values-th',
      'values-vi',
      'values-tl',
      'values-ja',
      'values-es',
      'values-pt',
    ];
    for (final folder in folders) {
      for (final name in const [
        'push_channel_name',
        'push_channel_description',
      ]) {
        final value = _stringResource(folder, name);
        expect(value, isNotNull, reason: '$folder/strings.xml lacks $name');
        expect(value!.trim(), isNotEmpty, reason: '$folder: $name is empty');
      }
    }
    // Translated, not copied from English.
    for (final folder in const ['values-es', 'values-pt']) {
      expect(_stringResource(folder, 'push_channel_description'),
          isNot(_stringResource('values', 'push_channel_description')),
          reason: folder);
    }
    // Customer text never names an outside provider.
    for (final folder in folders) {
      final xml = File('android/app/src/main/res/$folder/strings.xml')
          .readAsStringSync();
      expect(xml.toLowerCase(), isNot(contains('firebase')));
    }
  });
}
