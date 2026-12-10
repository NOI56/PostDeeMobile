import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/android_clip_picker.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';

const _channel = MethodChannel(AndroidClipPicker.channelName);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;
  late Completer<Map<String, Object?>?> copyResult;
  Map<String, Object?>? pickResult;

  setUp(() {
    AndroidClipPicker.resetForTest();
    calls = [];
    copyResult = Completer<Map<String, Object?>?>();
    pickResult = {
      'uri': 'content://media/picker/0/com.android.providers.media.photopicker/media/26',
      'name': 'VID_20261125.mp4',
      'size': 200,
      'durationMs': 61500,
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'pickVideo':
          return pickResult;
        case 'copyClip':
          return copyResult.future;
        case 'thumbnail':
          return '/cache/picked_clip_thumbnails/a.jpg';
        case 'cancelCopy':
          if (!copyResult.isCompleted) {
            copyResult.completeError(
                PlatformException(code: 'cancelled', message: 'cancelled'));
          }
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

  Future<void> sendProgress(String id, int copied, int? total) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      AndroidClipPicker.channelName,
      const StandardMethodCodec().encodeMethodCall(MethodCall(
          'copyProgress', {'id': id, 'copied': copied, 'total': total})),
      (_) {},
    );
  }

  String copyId() => (calls.singleWhere((call) => call.method == 'copyClip')
      .arguments as Map)['id'] as String;

  test('answers with the clip before the copy finishes', () async {
    final picker = AndroidClipPicker(
      readVideoDimensions: (_) async =>
          const VideoDimensions(width: 1080, height: 1920, durationSeconds: 61.4),
      metadataRetryDelay: Duration.zero,
    );

    final clip = await picker.pick();

    expect(clip, isNotNull);
    expect(clip!.name, 'VID_20261125.mp4');
    expect(clip.sizeBytes, 200);
    expect(clip.durationSeconds, 61.5);
    expect(clip.progress.value, 0);
    expect(await clip.thumbnailPath, '/cache/picked_clip_thumbnails/a.jpg');
    expect(calls.map((call) => call.method),
        containsAll(['pickVideo', 'copyClip', 'thumbnail']));
    final copyArguments =
        calls.singleWhere((call) => call.method == 'copyClip').arguments as Map;
    expect(copyArguments['uri'], pickResult!['uri']);
    expect(copyArguments['name'], 'VID_20261125.mp4');

    var readyDone = false;
    unawaited(clip.ready.then((_) => readyDone = true));
    await Future<void>.delayed(Duration.zero);
    expect(readyDone, isFalse);

    await sendProgress(copyId(), 50, 200);
    expect(clip.progress.value, 0.25);

    copyResult.complete({'path': '/cache/picked_clips/x/VID_20261125.mp4', 'size': 200});
    final video = await clip.ready;
    expect(video.path, '/cache/picked_clips/x/VID_20261125.mp4');
    expect(video.name, 'VID_20261125.mp4');
    expect(video.sizeBytes, 200);
    expect(video.width, 1080);
    expect(video.height, 1920);
    expect(video.durationSeconds, 61.4);
  });

  test('a clip on the phone says it comes from the phone', () async {
    final clip = await const AndroidClipPicker().pick();

    expect(clip!.source, PickedClipSource.phone);
    clip.cancel();
  });

  test('a clip kept only in Google Photos says so', () async {
    pickResult = {
      'uri': 'content://media/picker/0/com.google.android.apps.photos.cloudpicker/media/a1',
      'name': 'clip.mp4',
      'size': 200,
    };
    final clip = await const AndroidClipPicker().pick();

    expect(clip!.source, PickedClipSource.googlePhotos);
    clip.cancel();
  });

  group('pickedClipSourceFromUri', () {
    for (final (uri, source) in [
      (
        'content://media/picker/0/com.android.providers.media.photopicker/media/26',
        PickedClipSource.phone
      ),
      (
        'content://media/picker_get_content/0/com.android.providers.media.photopicker/media/26',
        PickedClipSource.phone
      ),
      (
        'content://media/picker/0/com.google.android.apps.photos.cloudpicker/media/a1',
        PickedClipSource.googlePhotos
      ),
      (
        'content://media/picker_get_content/10/com.google.android.apps.photos.cloudpicker/media/a1',
        PickedClipSource.googlePhotos
      ),
      (
        'content://media/picker/0/10@com.google.android.apps.photos.cloudpicker/media/a1',
        PickedClipSource.googlePhotos
      ),
      (
        'content://media/picker/0/com.example.cloud.media/media/7',
        PickedClipSource.online
      ),
      // Another picker or a format this code does not know: no claim.
      (
        'content://com.android.providers.media.documents/document/video%3A12',
        PickedClipSource.phone
      ),
      (
        'content://com.google.android.apps.photos.contentprovider/0/1/x',
        PickedClipSource.phone
      ),
      ('content://media/external/video/media/12', PickedClipSource.phone),
      ('content://media/picker/0', PickedClipSource.phone),
      ('content://x/1', PickedClipSource.phone),
      ('', PickedClipSource.phone),
      ('not a :// uri', PickedClipSource.phone),
    ]) {
      test(uri.isEmpty ? '(empty)' : uri, () {
        expect(pickedClipSourceFromUri(uri), source);
      });
    }
  });

  test('progress stays unknown when the phone does not know the size',
      () async {
    pickResult = {'uri': 'content://x/1', 'name': 'clip.mp4'};
    final clip = await const AndroidClipPicker().pick();

    expect(clip!.sizeBytes, isNull);
    expect(clip.progress.value, isNull);
    await sendProgress(copyId(), 50, null);
    expect(clip.progress.value, isNull);
    clip.cancel();
  });

  test('returns nothing when the member closes the picker', () async {
    pickResult = null;

    expect(await const AndroidClipPicker().pick(), isNull);
    expect(calls.map((call) => call.method), ['pickVideo']);
  });

  test('cancelling stops the copy and reports a cancellation', () async {
    final clip = await const AndroidClipPicker().pick();

    clip!.cancel();
    clip.cancel();

    await expectLater(clip.ready, throwsA(isA<ClipPreparationCancelled>()));
    expect(clip.isCancelled, isTrue);
    expect(
        calls.where((call) => call.method == 'cancelCopy').map(
            (call) => (call.arguments as Map)['id']),
        [copyId()]);
  });

  test('a failed copy reaches the composer as a platform error', () async {
    final clip = await const AndroidClipPicker().pick();

    copyResult.completeError(PlatformException(code: 'copy_failed'));

    await expectLater(
        clip!.ready,
        throwsA(isA<PlatformException>()
            .having((error) => error.code, 'code', 'copy_failed')));
  });

  test('keeps the picker length when FFprobe cannot read the copy', () async {
    final clip = await AndroidClipPicker(
      readVideoDimensions: (_) async => throw const VideoMetadataException(),
      metadataRetryDelay: Duration.zero,
    ).pick();

    copyResult.complete({'path': '/cache/picked_clips/y/clip.mp4', 'size': 200});
    final video = await clip!.ready;

    expect(video.width, isNull);
    expect(video.durationSeconds, 61.5);
  });

  test('a clip already in the app is ready at once', () async {
    const video = PickedVideoFile(
        name: 'ios.mov', path: '/tmp/ios.mov', sizeBytes: 9, durationSeconds: 3);
    final clip = PendingPickedClip.ready(video);

    expect(clip.progress.value, 1);
    expect(clip.source, PickedClipSource.phone);
    expect(await clip.ready, same(video));
  });
}
