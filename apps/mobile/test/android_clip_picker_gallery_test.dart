import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/android_clip_picker.dart';
import 'package:postdee_mobile/features/uploader/clip_gallery/clip_gallery_source.dart';

const _channel = MethodChannel(AndroidClipPicker.channelName);

class _Gallery extends ClipGallerySource {
  _Gallery({required this.available});

  final bool available;

  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<ClipGalleryAccess> access() async => ClipGalleryAccess.full;
  @override
  Future<ClipGalleryAccess> requestAccess() async => ClipGalleryAccess.full;
  @override
  Future<void> openSettings() async {}
  @override
  Future<List<ClipGalleryAlbum>> albums() async => const [];
  @override
  Future<List<ClipGalleryItem>> videos(
          {String? albumId, required int offset, required int limit}) async =>
      offset > 0
          ? const []
          : const [
              ClipGalleryItem(
                uri: 'content://media/external/video/media/41',
                name: 'VID_20261213.mp4',
                sizeBytes: 300,
                durationMs: 22000,
              ),
            ];
  @override
  Future<String?> thumbnail(ClipGalleryItem item) async => null;
}

void main() {
  late List<MethodCall> calls;

  setUp(() {
    AndroidClipPicker.resetForTest();
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'pickVideo':
          return {
            'uri': 'content://media/picker/0/'
                'com.google.android.apps.photos.cloudpicker/media/9',
            'name': 'online.mp4',
            'size': 100,
          };
        case 'copyClip':
          return null;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    AndroidClipPicker.resetForTest();
  });

  Future<PendingPickedClip?> pickWith(
      WidgetTester tester, ClipGallerySource gallery,
      {required Future<void> Function() whileOpen}) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }),
    ));
    final picked =
        const AndroidClipPicker().pickWithGallery(context, gallery: gallery);
    await tester.pumpAndSettle();
    await whileOpen();
    return picked;
  }

  testWidgets('a build without the gallery keeps the phone picker',
      (tester) async {
    final clip = await pickWith(tester, _Gallery(available: false),
        whileOpen: () async {});

    expect(calls.map((call) => call.method), contains('pickVideo'));
    expect(clip?.source, PickedClipSource.googlePhotos);
    clip?.cancel();
  });

  testWidgets('a clip chosen in the gallery is copied from the phone',
      (tester) async {
    final clip =
        await pickWith(tester, _Gallery(available: true), whileOpen: () async {
      await tester.tap(find.byKey(const ValueKey('clip-gallery-item-0')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('clip-gallery-next')));
      await tester.pumpAndSettle();
    });

    expect(calls.map((call) => call.method), isNot(contains('pickVideo')));
    expect(clip, isNotNull);
    expect(clip!.name, 'VID_20261213.mp4');
    expect(clip.sizeBytes, 300);
    expect(clip.durationSeconds, 22);
    expect(clip.source, PickedClipSource.phone);
    final copy = calls.singleWhere((call) => call.method == 'copyClip');
    expect((copy.arguments as Map)['uri'],
        'content://media/external/video/media/41');
    clip.cancel();
  });

  testWidgets('"pick from elsewhere" opens the phone picker', (tester) async {
    final clip =
        await pickWith(tester, _Gallery(available: true), whileOpen: () async {
      await tester
          .tap(find.byKey(const ValueKey('clip-gallery-system-picker')));
      await tester.pumpAndSettle();
    });

    expect(calls.map((call) => call.method), contains('pickVideo'));
    expect(clip?.name, 'online.mp4');
    clip?.cancel();
  });

  testWidgets('closing the gallery picks nothing', (tester) async {
    final clip =
        await pickWith(tester, _Gallery(available: true), whileOpen: () async {
      await tester.tap(find.byKey(const ValueKey('clip-gallery-close')));
      await tester.pumpAndSettle();
    });

    expect(clip, isNull);
    expect(calls.map((call) => call.method), isNot(contains('pickVideo')));
  });

  // Google Play allows the video permission only after it approves the
  // declaration, so a store build carries it only when built on purpose.
  test('store builds ask for the video permission only when switched on', () {
    String read(String path) => File(path).readAsStringSync();
    const permission = 'android.permission.READ_MEDIA_VIDEO';
    expect(read('android/app/src/main/AndroidManifest.xml'),
        isNot(contains(permission)));

    final block = RegExp(r'<uses-permission[\s\S]*?/>');
    List<String> permissions(String path) => [
          for (final match in block.allMatches(read(path)))
            if (match.group(0)!.contains('MEDIA') ||
                match.group(0)!.contains('EXTERNAL_STORAGE'))
              match.group(0)!.replaceAll(RegExp(r'\s+'), ' '),
        ];
    final gallery =
        permissions('android/app/src/clipGallery/AndroidManifest.xml');
    expect(gallery, hasLength(3));
    expect(gallery.join(), contains(permission));
    expect(gallery.join(), contains('android:maxSdkVersion="32"'));
    expect(permissions('android/app/src/debug/AndroidManifest.xml'), gallery);
    expect(permissions('android/app/src/profile/AndroidManifest.xml'), gallery);

    final gradle = read('android/app/build.gradle.kts');
    expect(gradle, contains('gradleProperty("postdeeClipGallery")'));
    expect(
        gradle,
        contains('sourceSets.getByName("release").manifest.srcFile('
            '"src/clipGallery/AndroidManifest.xml")'));
  });
}
