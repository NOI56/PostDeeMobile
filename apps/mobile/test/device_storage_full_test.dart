import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/device_storage_full.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'uploader_video_english_test.dart'
    show
        PreparingClipFake,
        VideoEnglishFixture,
        openVideoEnglishClipStep,
        scrollToVideoEnglishClipCard,
        tapVideoEnglishControl,
        videoEnglishOwner;

// Launch audit B11: a phone that is full says so instead of "try again".

void main() {
  group('isDeviceStorageFull', () {
    test('the clip picker code for a full phone', () {
      expect(
          isDeviceStorageFull(PlatformException(code: clipPickerNoSpaceCode)),
          isTrue);
      expect(isDeviceStorageFull(PlatformException(code: 'copy_failed')),
          isFalse);
      expect(isDeviceStorageFull(PlatformException(code: 'cancelled')),
          isFalse);
    });

    test('a file error with ENOSPC or its words', () {
      expect(
          isDeviceStorageFull(const FileSystemException(
              'Write failed', 'clip.mp4', OSError('', 28))),
          isTrue);
      expect(
          isDeviceStorageFull(const FileSystemException(
              'Write failed', 'clip.mp4', OSError('No space left on device'))),
          isTrue);
      expect(
          isDeviceStorageFull(const FileSystemException(
              'Write failed', 'clip.mp4', OSError('Permission denied', 13))),
          isFalse);
      expect(isDeviceStorageFull(StateError('No space left on device')),
          isFalse);
    });
  });

  group('isStorageFullAt', () {
    late Directory folder;
    setUp(() =>
        folder = Directory.systemTemp.createTempSync('postdee-space-check-'));
    tearDown(() {
      debugStorageFullProbe = null;
      if (folder.existsSync()) folder.deleteSync(recursive: true);
    });

    test('a phone with room says no and keeps no file', () async {
      expect(await isStorageFullAt(folder), isFalse);
      expect(folder.listSync(), isEmpty);
    });

    test('a folder that is gone is another problem, not a full phone',
        () async {
      folder.deleteSync();
      expect(await isStorageFullAt(folder), isFalse);
    });
  });

  group('picking a clip on a full phone', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      PostDeeAuthSessionStore.instance.signIn(
          const AuthSession(userId: videoEnglishOwner, idToken: 'fake-token'));
    });
    tearDown(() {
      PostDeeAuthSessionStore.instance.clear();
      AppTheme.applyThemeMode(ThemeMode.light);
    });

    for (final (locale, message) in [
      ('th', deviceStorageFullMessage),
      ('en', deviceStorageFullEnglishMessage),
    ]) {
      testWidgets('says the phone is full ($locale)', (tester) async {
        final full = PreparingClipFake('คลิปใหญ่.mp4');
        final fixture = VideoEnglishFixture(locale: Locale(locale))
          ..pickClip = () async => full.clip;
        addTearDown(fixture.dispose);
        await fixture.mount(tester);
        await openVideoEnglishClipStep(tester);
        await tapVideoEnglishControl(tester, 'uploader-video-preview-picker');

        full.ready
            .completeError(PlatformException(code: clipPickerNoSpaceCode));
        await tester.pumpAndSettle();
        await scrollToVideoEnglishClipCard(tester);

        expect(find.text(message), findsOneWidget);
        expect(find.text('เลือกวิดีโอไม่ได้ กรุณาลองใหม่อีกครั้ง'), findsNothing);
        expect(find.text('Could not select the video. Please try again.'),
            findsNothing);
        expect(find.byKey(const ValueKey('uploader-clip-preparing')),
            findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
