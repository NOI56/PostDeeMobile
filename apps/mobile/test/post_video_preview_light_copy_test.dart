import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/post_video_preview_light_copy.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

void main() {
  late Directory root;
  late File clip;
  final never = Completer<void>().future;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('preview-copy-test-');
    clip = File('${root.path}/clip.mp4');
    await clip.writeAsBytes([1, 2, 3]);
  });
  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  TikTokVideoMetadata metadata({String? transfer}) =>
      readTikTokVideoMetadata({
        'format': {'format_name': 'mov,mp4', 'duration': '10.0'},
        'streams': [
          {
            'codec_type': 'video',
            'codec_name': 'hevc',
            'width': 2160,
            'height': 3840,
            'duration': '10.0',
            'avg_frame_rate': '30/1',
            'r_frame_rate': '30/1',
            if (transfer != null) 'color_transfer': transfer,
          },
        ],
      })!;

  PreviewLightCopies copies({
    required Future<bool> Function(List<String> arguments) render,
    String? transfer,
    Future<void> Function()? onCancel,
    List<Directory>? folders,
    Duration stallTimeout = const Duration(seconds: 30),
  }) =>
      PreviewLightCopies(
        probe: (_) async => TikTokVideoTask(
            result: Future.value(metadata(transfer: transfer)),
            cancel: () async {}),
        run: (arguments) async => TikTokVideoTask(
            result: render(arguments), cancel: onCancel ?? () async {}),
        createDirectory: () async {
          final folder = await root.createTemp('copy-');
          folders?.add(folder);
          return folder;
        },
        pollInterval: const Duration(milliseconds: 5),
        stallTimeout: stallTimeout,
      );

  Future<bool> writeCopy(List<String> arguments) async {
    await File(arguments.last).writeAsBytes([9]);
    return true;
  }

  test('asks for a small H.264 picture and leaves decoding to FFmpeg', () {
    final arguments = previewLightCopyArguments(
        inputPath: 'in.mp4',
        outputPath: 'out.mp4',
        progressPath: 'progress.txt',
        toneMapHdr: false);

    expect(arguments.last, 'out.mp4');
    expect(arguments, containsAllInOrder(['-i', 'in.mp4']));
    expect(arguments, containsAllInOrder(['-c:v', 'h264_mediacodec']));
    expect(arguments, containsAllInOrder(['-map', '0:a:0?']),
        reason: 'A clip without sound still gets a copy');
    // No decoder is named before the input: the phone's chip already refused.
    expect(arguments.sublist(0, arguments.indexOf('-i')),
        isNot(contains('-c:v')));
    final filter = arguments[arguments.indexOf('-vf') + 1];
    expect(
        filter,
        r"scale=w='trunc(iw*max(sar\,0.01)*"
        r"min(1\,720/min(iw*max(sar\,0.01)\,ih))/2)*2':"
        r"h='trunc(ih*min(1\,720/min(iw*max(sar\,0.01)\,ih))/2)*2':"
        'flags=fast_bilinear,setsar=1,format=yuv420p');
  });

  test('the same clip opened again reuses its copy, a changed one does not',
      () async {
    var renders = 0;
    final folders = <Directory>[];
    final maker = copies(
        folders: folders,
        render: (arguments) {
          renders++;
          return writeCopy(arguments);
        });

    final first =
        await maker.make(clip, onProgress: (_) {}, cancelled: never);
    final second =
        await maker.make(clip, onProgress: (_) {}, cancelled: never);
    expect(first, isNotNull);
    expect(second!.path, first!.path);
    expect(renders, 1);

    await clip.writeAsBytes([1, 2, 3, 4]);
    final third =
        await maker.make(clip, onProgress: (_) {}, cancelled: never);
    expect(renders, 2);
    expect(third!.path, isNot(first.path));
    expect(await folders.first.exists(), isFalse,
        reason: 'Only the latest copy takes storage');
  });

  test('a copy Android removed is made again', () async {
    var renders = 0;
    final maker = copies(render: (arguments) {
      renders++;
      return writeCopy(arguments);
    });
    final first =
        await maker.make(clip, onProgress: (_) {}, cancelled: never);
    await first!.delete();

    final again =
        await maker.make(clip, onProgress: (_) {}, cancelled: never);

    expect(renders, 2);
    expect(await again!.exists(), isTrue);
  });

  test('an HDR clip is tone-mapped, and shown without it when that fails',
      () async {
    final filters = <String>[];
    final maker = copies(
        transfer: 'arib-std-b67',
        render: (arguments) async {
          filters.add(arguments[arguments.indexOf('-vf') + 1]);
          return filters.length == 1 ? false : writeCopy(arguments);
        });

    final copy = await maker.make(clip, onProgress: (_) {}, cancelled: never);

    expect(copy, isNotNull);
    expect(filters, hasLength(2));
    expect(filters.first, endsWith(publishHdrToneMapFilter));
    expect(filters.last, isNot(contains('tonemap')));
  });

  test('progress is the share of the clip already written', () async {
    final shares = <double>[];
    final maker = copies(render: (arguments) async {
      final progress =
          File(arguments[arguments.indexOf('-progress') + 1]);
      await progress.writeAsString('out_time_us=5000000\nprogress=continue\n');
      while (shares.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      return writeCopy(arguments);
    });

    await maker.make(clip, onProgress: shares.add, cancelled: never);

    expect(shares.first, closeTo(.5, .001));
  });

  test('leaving stops the work and removes the files', () async {
    final folders = <Directory>[];
    final cancelled = Completer<void>();
    final started = Completer<void>();
    final stopped = Completer<bool>();
    final maker = copies(
        folders: folders,
        onCancel: () async {
          if (!stopped.isCompleted) stopped.complete(false);
        },
        render: (_) {
          started.complete();
          return stopped.future;
        });

    final making = maker.make(clip,
        onProgress: (_) {}, cancelled: cancelled.future);
    await started.future;
    cancelled.complete();

    expect(await making, isNull);
    expect(stopped.isCompleted, isTrue);
    expect(await folders.single.exists(), isFalse);
  });

  test('a render that fails or stops moving gives no copy', () async {
    final failed = copies(render: (_) async => false);
    expect(await failed.make(clip, onProgress: (_) {}, cancelled: never),
        isNull);

    final folders = <Directory>[];
    final stopped = Completer<bool>();
    final stuck = copies(
        folders: folders,
        stallTimeout: const Duration(milliseconds: 20),
        onCancel: () async => stopped.complete(false),
        render: (_) => stopped.future);
    expect(
        await stuck.make(clip, onProgress: (_) {}, cancelled: never), isNull);
    expect(stopped.isCompleted, isTrue);
    expect(await folders.single.exists(), isFalse);
  });

  test('a missing clip gives no copy instead of an error', () async {
    final maker = copies(render: (_) async {
      await Future<void>.delayed(Duration.zero);
      throw StateError('no FFmpeg');
    });
    expect(
        await maker.make(File('${root.path}/gone.mp4'),
            onProgress: (_) {}, cancelled: never),
        isNull);
  });
}
