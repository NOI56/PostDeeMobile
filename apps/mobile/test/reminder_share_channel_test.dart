import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/reminders/reminder_share_channel.dart';

// Reminder posts hand the clip to the Instagram or Facebook app
// (ReminderShare.kt). Real phones are needed to see the apps take it; these
// checks cover the Dart order of fallbacks and that the Android files agree
// with each other.

const _kotlinDir = 'android/app/src/main/kotlin/com/postdee/postdee_mobile';

final _clip = File('/data/user/0/app/files/reminder_clips/reminder_1/clip.mp4');

class _FakePhone {
  _FakePhone({
    this.installed = const ['com.instagram.android'],
    this.shareInto = const {'com.instagram.android'},
    this.chooserOpens = true,
    this.galleryUri = 'content://media/external/video/media/7',
    this.opens = const {'com.instagram.android'},
    this.errorFor = const {},
  });

  final List<String> installed;
  final Set<String> shareInto;
  final bool chooserOpens;
  final String? galleryUri;
  final Set<String> opens;
  final Set<String> errorFor;

  final calls = <String>[];
  final arguments = <String, Object?>{};

  Future<Object?> handle(MethodCall call) async {
    final args = (call.arguments as Map?)?.cast<String, Object?>();
    final package = args?['package'];
    calls.add(package == null ? call.method : '${call.method}:$package');
    arguments[calls.last] = call.arguments;
    if (errorFor.contains(call.method)) {
      throw PlatformException(code: 'file_missing');
    }
    switch (call.method) {
      case 'installedTargets':
        return installed;
      case 'shareVideo':
        return package == null ? chooserOpens : shareInto.contains(package);
      case 'saveToGallery':
        return galleryUri;
      case 'openApp':
        return opens.contains(package);
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late _FakePhone phone;
  late List<String> log;

  ReminderShareChannel android(
      {bool clipboardFails = false, bool isWeb = false, bool isAndroid = true}) {
    return ReminderShareChannel(
      isWeb: isWeb,
      isAndroid: () => isAndroid,
      setClipboard: (data) async {
        log.add('clipboard:${data.text}');
        if (clipboardFails) throw PlatformException(code: 'clipboard');
      },
    );
  }

  void usePhone(_FakePhone fake) {
    phone = fake;
    messenger.setMockMethodCallHandler(ReminderShareChannel.defaultChannel,
        (call) {
      log.add('channel');
      return fake.handle(call);
    });
  }

  setUp(() {
    log = [];
    usePhone(_FakePhone());
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(
        ReminderShareChannel.defaultChannel, null);
  });

  group('methods', () {
    test('installedTargets maps package names and ignores unknown ones',
        () async {
      usePhone(_FakePhone(installed: [
        'com.facebook.lite',
        'com.instagram.android',
        'com.example.other',
      ]));
      expect(await android().installedTargets(),
          {ReminderTargetApp.facebookLite, ReminderTargetApp.instagram});
      expect(phone.calls, ['installedTargets']);
      expect(phone.arguments['installedTargets'], isNull);
    });

    test('shareVideo sends the path and package, or a null package for the '
        'share sheet', () async {
      final channel = android();
      expect(await channel.shareVideo(_clip, ReminderTargetApp.instagram),
          isTrue);
      expect(await channel.shareVideo(_clip, null), isTrue);
      expect(phone.arguments['shareVideo:com.instagram.android'],
          {'path': _clip.path, 'package': 'com.instagram.android'});
      expect(phone.arguments['shareVideo'],
          {'path': _clip.path, 'package': null});
    });

    test('saveToGallery sends the path and display name', () async {
      expect(await android().saveToGallery(_clip, name: 'clip.mp4'),
          'content://media/external/video/media/7');
      expect(phone.arguments['saveToGallery'],
          {'path': _clip.path, 'displayName': 'clip.mp4'});
    });

    test('openApp sends the package', () async {
      expect(await android().openApp(ReminderTargetApp.instagram), isTrue);
      expect(await android().openApp(ReminderTargetApp.facebook), isFalse);
      expect(phone.arguments['openApp:com.facebook.katana'],
          {'package': 'com.facebook.katana'});
    });

    test('platform errors become empty, false or null results', () async {
      usePhone(_FakePhone(errorFor: {
        'installedTargets',
        'shareVideo',
        'saveToGallery',
        'openApp',
      }));
      final channel = android();
      expect(await channel.installedTargets(), isEmpty);
      expect(await channel.shareVideo(_clip, ReminderTargetApp.instagram),
          isFalse);
      expect(await channel.saveToGallery(_clip, name: 'clip.mp4'), isNull);
      expect(await channel.openApp(ReminderTargetApp.instagram), isFalse);
    });

    test('a build without the Android side answers false, not a crash',
        () async {
      messenger.setMockMethodCallHandler(
          ReminderShareChannel.defaultChannel, null);
      final channel = android();
      expect(await channel.installedTargets(), isEmpty);
      expect(await channel.shareVideo(_clip, null), isFalse);
      expect(await channel.saveToGallery(_clip, name: 'clip.mp4'), isNull);
      expect(await channel.openApp(ReminderTargetApp.instagram), isFalse);
    });
  });

  group('handOff', () {
    test('copies the caption first, then shares into Instagram', () async {
      final result = await android().handOff(
          clip: _clip, caption: 'Hello', target: ReminderTarget.instagram);
      expect(result.path, ReminderHandOffPath.sharedToApp);
      expect(result.app, ReminderTargetApp.instagram);
      expect(result.captionCopied, isTrue);
      expect(log.first, 'clipboard:Hello');
      expect(phone.calls,
          ['installedTargets', 'shareVideo:com.instagram.android']);
    });

    test('Facebook goes to Facebook first when both apps are installed',
        () async {
      usePhone(_FakePhone(
        installed: ['com.facebook.lite', 'com.facebook.katana'],
        shareInto: {'com.facebook.katana', 'com.facebook.lite'},
      ));
      final result = await android().handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.facebook);
      expect(result.path, ReminderHandOffPath.sharedToApp);
      expect(result.app, ReminderTargetApp.facebook);
      expect(phone.calls,
          ['installedTargets', 'shareVideo:com.facebook.katana']);
    });

    test('Facebook falls back to Facebook Lite when Facebook refuses or is '
        'missing', () async {
      usePhone(_FakePhone(
        installed: ['com.facebook.katana', 'com.facebook.lite'],
        shareInto: {'com.facebook.lite'},
      ));
      var result = await android().handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.facebook);
      expect(result.app, ReminderTargetApp.facebookLite);
      expect(phone.calls, [
        'installedTargets',
        'shareVideo:com.facebook.katana',
        'shareVideo:com.facebook.lite',
      ]);

      usePhone(_FakePhone(
          installed: ['com.facebook.lite'], shareInto: {'com.facebook.lite'}));
      result = await android().handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.facebook);
      expect(result.path, ReminderHandOffPath.sharedToApp);
      expect(result.app, ReminderTargetApp.facebookLite);
      expect(phone.calls,
          ['installedTargets', 'shareVideo:com.facebook.lite']);
    });

    test('saves to the gallery and opens the app when sharing into it fails',
        () async {
      usePhone(_FakePhone(shareInto: const {}));
      final result = await android().handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.instagram);
      expect(result.path, ReminderHandOffPath.savedAndOpenedApp);
      expect(result.app, ReminderTargetApp.instagram);
      expect(result.galleryUri, 'content://media/external/video/media/7');
      expect(phone.calls, [
        'installedTargets',
        'shareVideo:com.instagram.android',
        'saveToGallery',
        'openApp:com.instagram.android',
      ]);
      expect(phone.arguments['saveToGallery'],
          {'path': _clip.path, 'displayName': 'clip.mp4'});
    });

    test('uses the share sheet when the target app is not installed',
        () async {
      usePhone(_FakePhone(installed: const []));
      final result = await android().handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.instagram);
      expect(result.path, ReminderHandOffPath.systemChooser);
      expect(result.app, isNull);
      // The screen then says Instagram is missing instead of "choose it".
      expect(result.targetInstalled, isFalse);
      expect(phone.calls, ['installedTargets', 'shareVideo']);
    });

    test('uses the share sheet when the gallery save is not possible '
        '(Android 9 and older)', () async {
      usePhone(_FakePhone(shareInto: const {}, galleryUri: null));
      final result = await android().handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.instagram);
      expect(result.path, ReminderHandOffPath.systemChooser);
      // Installed but refused: the member picks it from the sheet.
      expect(result.targetInstalled, isTrue);
      expect(phone.calls, [
        'installedTargets',
        'shareVideo:com.instagram.android',
        'saveToGallery',
        'shareVideo',
      ]);
    });

    test('uses the share sheet when the saved clip cannot open the app',
        () async {
      usePhone(_FakePhone(shareInto: const {}, opens: const {}));
      final result = await android().handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.instagram);
      expect(result.path, ReminderHandOffPath.systemChooser);
      expect(result.galleryUri, 'content://media/external/video/media/7');
      expect(phone.calls.last, 'shareVideo');
    });

    test('reports failed when even the share sheet cannot open', () async {
      usePhone(_FakePhone(installed: const [], chooserOpens: false));
      final result = await android().handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.facebook);
      expect(result.path, ReminderHandOffPath.failed);
      expect(result.captionCopied, isTrue);
      expect(result.targetInstalled, isFalse);
    });

    test('platform errors on every step end in failed, not a throw',
        () async {
      usePhone(_FakePhone(errorFor: {
        'installedTargets',
        'shareVideo',
        'saveToGallery',
        'openApp',
      }));
      final result = await android().handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.instagram);
      expect(result.path, ReminderHandOffPath.failed);
    });

    test('an empty caption is not copied and a clipboard error does not stop '
        'the clip', () async {
      var result = await android().handOff(
          clip: _clip, caption: '  ', target: ReminderTarget.instagram);
      expect(result.captionCopied, isFalse);
      expect(log.where((entry) => entry.startsWith('clipboard')), isEmpty);

      result = await android(clipboardFails: true).handOff(
          clip: _clip, caption: 'Hi', target: ReminderTarget.instagram);
      expect(result.path, ReminderHandOffPath.sharedToApp);
      expect(result.captionCopied, isFalse);
    });

    test('the website and iOS answer unsupported without the platform or the '
        'clipboard', () async {
      for (final channel in [
        android(isWeb: true),
        android(isAndroid: false),
      ]) {
        expect(channel.isSupported, isFalse);
        final result = await channel.handOff(
            clip: _clip, caption: 'Hi', target: ReminderTarget.instagram);
        expect(result.path, ReminderHandOffPath.unsupported);
        expect(result.captionCopied, isFalse);
        expect(await channel.installedTargets(), isEmpty);
        expect(await channel.shareVideo(_clip, null), isFalse);
        expect(await channel.saveToGallery(_clip, name: 'clip.mp4'), isNull);
        expect(await channel.openApp(ReminderTargetApp.instagram), isFalse);
      }
      expect(log, isEmpty);
    });
  });

  group('download folder', () {
    test('reminder clips go into <app support>/reminder_clips', () async {
      final support = await Directory.systemTemp.createTemp('reminder_share');
      addTearDown(() => support.delete(recursive: true));
      final root =
          await reminderClipsRoot(supportDirectory: () async => support);
      expect(root.path,
          '${support.path}${Platform.pathSeparator}$reminderClipsFolder');
      final folder = await createReminderClipDirectory(
          supportDirectory: () async => support);
      expect(folder.parent.path, root.path);
      expect(folder.existsSync(), isTrue);
    });
  });

  group('Android files', () {
    String manifest() =>
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    test('the share provider exposes only the reminder clips folder', () {
      final paths = File('android/app/src/main/res/xml/reminder_share_paths.xml')
          .readAsStringSync()
          .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
      // Flutter's app support folder on Android is Context.getFilesDir().
      expect(RegExp(r'<files-path\b').allMatches(paths), hasLength(1));
      expect(paths, contains('path="$reminderClipsFolder/"'));
      for (final other in const [
        '<cache-path',
        '<external-path',
        '<external-files-path',
        '<external-cache-path',
        '<root-path',
      ]) {
        expect(paths, isNot(contains(other)), reason: other);
      }
    });

    test('the manifest declares a private provider and the target apps', () {
      final text = manifest();
      final provider = RegExp(
              r'<provider\s+android:name="\.ReminderShareFileProvider"[^>]*>')
          .firstMatch(text)
          ?.group(0);
      expect(provider, isNotNull);
      expect(provider,
          contains(r'android:authorities="${applicationId}.reminder_share"'));
      expect(provider, contains('android:exported="false"'));
      expect(provider, contains('android:grantUriPermissions="true"'));
      expect(text, contains('android:resource="@xml/reminder_share_paths"'));
      for (final app in ReminderTargetApp.values) {
        expect(text, contains('<package android:name="${app.packageName}"/>'),
            reason: app.name);
      }
      // No storage permission: Android 9 and older use the share sheet.
      expect(text, isNot(contains('WRITE_EXTERNAL_STORAGE')));
    });

    test('Kotlin uses the same channel, folder and packages, and MainActivity '
        'registers it', () {
      final share = File('$_kotlinDir/ReminderShare.kt').readAsStringSync();
      expect(share,
          contains('const val CHANNEL = "${ReminderShareChannel.defaultChannel.name}"'));
      expect(share, contains('const val SHARE_FOLDER = "$reminderClipsFolder"'));
      expect(share, contains(r'"${activity.packageName}.reminder_share"'));
      for (final app in ReminderTargetApp.values) {
        expect(share, contains('"${app.packageName}"'), reason: app.name);
      }
      final activity = File('$_kotlinDir/MainActivity.kt').readAsStringSync();
      expect(activity, contains('ReminderShare.CHANNEL'));
      expect(activity, contains('reminderShare?.dispose()'));
    });
  });
}
