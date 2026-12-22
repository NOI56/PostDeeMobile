import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_export.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_media3.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_project.dart';
import 'package:postdee_mobile/features/uploader/device_storage_full.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';
import 'package:postdee_mobile/features/uploader/media3_render_check.dart';
import 'package:postdee_mobile/features/uploader/native_media_render.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/publish_picture_shape.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/tiktok_video_preparer.dart';

TikTokVideoMetadata _video({
  int width = 1080,
  int height = 1920,
  double duration = 10,
  double fps = 30,
  bool hasAudio = true,
  String? colorTransfer,
}) =>
    TikTokVideoMetadata(
      videoCodec: 'h264',
      averageFrameRate: fps,
      realFrameRate: fps,
      width: width,
      height: height,
      durationSeconds: duration,
      hasAudio: hasAudio,
      audioCodec: hasAudio ? 'aac' : null,
      colorTransfer: colorTransfer,
    );

String _graph(List<String> arguments) =>
    arguments[arguments.indexOf('-filter_complex') + 1];

String _after(List<String> arguments, String flag) =>
    arguments[arguments.indexOf(flag) + 1];

const _crop916 = ClipEditCrop(left: .21875, top: 0, width: .5625, height: 1);

void main() {
  group('clipEditExportArguments', () {
    const sdr = ClipEditExportInput(
      path: 'a.mp4',
      startSeconds: 1.5,
      durationSeconds: 2.25,
      hasAudio: true,
      crop: _crop916,
    );
    const silent = ClipEditExportInput(
      path: 'b.mov',
      startSeconds: 0,
      durationSeconds: 3,
      hasAudio: false,
    );

    List<String> build(
      List<ClipEditExportInput> inputs, {
      ClipEditVideoEncoder encoder = ClipEditVideoEncoder.mediaCodec,
      bool toneMapHdr = true,
    }) =>
        clipEditExportArguments(
          inputs: inputs,
          outputPath: 'out.mp4',
          width: 1080,
          height: 1920,
          frameRate: 30,
          videoBitsPerSecond: 8000000,
          encoder: encoder,
          toneMapHdr: toneMapHdr,
          progressPath: 'out.mp4.progress',
        );

    test('reads each piece with its own seek and joins them in order', () {
      final arguments = build([sdr, silent]);
      expect(arguments.sublist(0, 18), [
        '-y',
        '-stats_period',
        '0.5',
        '-progress',
        'out.mp4.progress',
        '-ss',
        '1.500000',
        '-t',
        '2.250000',
        '-i',
        'a.mp4',
        '-ss',
        '0.000000',
        '-t',
        '3.000000',
        '-i',
        'b.mov',
        '-filter_complex',
      ]);
      const fit = 'scale=1080:1920:force_original_aspect_ratio=decrease'
          ':force_divisible_by=2,'
          'pad=1080:1920:(ow-iw)/2:(oh-ih)/2:black,setsar=1,format=yuv420p';
      expect(
          _graph(arguments),
          '[0:v:0]setpts=PTS-STARTPTS,fps=30,$publishSquarePixelsFilter,'
          'crop=trunc(iw*0.562500/2)*2:trunc(ih*1.000000/2)*2'
          ':trunc(iw*0.218750):trunc(ih*0.000000),'
          '$fit[v0];'
          '[0:a:0]asetpts=PTS-STARTPTS,aresample=48000,'
          'aformat=sample_fmts=fltp:channel_layouts=stereo,'
          'apad,atrim=0:2.250000[a0];'
          '[1:v:0]setpts=PTS-STARTPTS,fps=30,$publishSquarePixelsFilter,$fit[v1];'
          'anullsrc=r=48000:cl=stereo,atrim=0:3.000000[a1];'
          '[v0][a0][v1][a1]concat=n=2:v=1:a=1[v][a]');
      expect(arguments.sublist(arguments.indexOf('-filter_complex') + 2), [
        '-map',
        '[v]',
        '-map',
        '[a]',
        '-c:v',
        'h264_mediacodec',
        '-flags:v',
        '-global_header',
        '-bsf:v',
        'extract_extradata',
        '-b:v',
        '8000000',
        '-pix_fmt',
        'yuv420p',
        '-r',
        '30',
        '-fps_mode',
        'cfr',
        '-c:a',
        'aac',
        '-b:a',
        '192k',
        '-movflags',
        '+faststart',
        'out.mp4',
      ]);
    });

    test('a single piece still goes through one concat', () {
      expect(_graph(build([silent])),
          endsWith('[v0][a0]concat=n=1:v=1:a=1[v][a]'));
    });

    test('iOS uses VideoToolbox without the MediaCodec flags', () {
      final arguments =
          build([sdr, silent], encoder: ClipEditVideoEncoder.videoToolbox);
      expect(_after(arguments, '-c:v'), 'h264_videotoolbox');
      expect(arguments, isNot(contains('-flags:v')));
      expect(arguments, isNot(contains('extract_extradata')));
      expect(_after(arguments, '-b:v'), '8000000');
    });

    test('the MPEG-4 last resort uses a fixed quality', () {
      final arguments =
          build([sdr, silent], encoder: ClipEditVideoEncoder.mpeg4);
      expect(arguments, containsAllInOrder(['-c:v', 'mpeg4', '-q:v', '2']));
      expect(arguments, isNot(contains('-b:v')));
      expect(arguments, isNot(contains('-flags:v')));
    });

    test('HDR pieces are tone-mapped and every piece is tagged SDR', () {
      const hdr = ClipEditExportInput(
        path: 'hdr.mp4',
        startSeconds: 0,
        durationSeconds: 4,
        hasAudio: true,
        isHdr: true,
      );
      final segments = _graph(build([hdr, silent])).split(';');
      expect(segments[0], contains(publishHdrToneMapFilter));
      expect(segments[0], endsWith('$publishSdrColorFilter[v0]'));
      expect(segments[2], isNot(contains('tonemap')));
      expect(segments[2], endsWith('$publishSdrColorFilter[v1]'));
      final arguments = build([hdr, silent]);
      expect(arguments, containsAllInOrder(publishSdrColorArguments));

      final plain = build([hdr, silent], toneMapHdr: false);
      expect(_graph(plain), isNot(contains('tonemap')));
      expect(_graph(plain), contains(publishSdrColorFilter));
      expect(plain, containsAllInOrder(publishSdrColorArguments));
    });

    test('SDR pieces are not tagged', () {
      final arguments = build([sdr, silent]);
      expect(_graph(arguments), isNot(contains('setparams')));
      expect(arguments, isNot(contains('-color_primaries')));
    });
  });

  group('clipEditOutputSize', () {
    test('scales a 4K 9:16 canvas to 1080x1920', () {
      expect(clipEditOutputSize(2160, 3840), (width: 1080, height: 1920));
      expect(clipEditOutputSize(3840, 2160), (width: 1920, height: 1080));
    });

    test('keeps 1080-class canvases and never enlarges', () {
      expect(clipEditOutputSize(1920, 1080), (width: 1920, height: 1080));
      expect(clipEditOutputSize(1080, 1080), (width: 1080, height: 1080));
      expect(clipEditOutputSize(640, 360), (width: 640, height: 360));
    });

    test('rounds odd and fractional sides down to even', () {
      expect(clipEditOutputSize(719, 1279), (width: 718, height: 1278));
      expect(clipEditOutputSize(607.5, 1920), (width: 606, height: 1920));
      expect(clipEditOutputSize(1080 * .9999999, 1920),
          (width: 1080, height: 1920));
      expect(clipEditOutputSize(1, 1), (width: 2, height: 2));
    });

    test('keeps the long side within 2560', () {
      expect(clipEditOutputSize(1080, 2400), (width: 1080, height: 2400));
      expect(clipEditOutputSize(1080, 3000), (width: 920, height: 2560));
    });

    test('an unknown canvas has no size', () {
      expect(clipEditOutputSize(0, 1920), isNull);
      expect(clipEditOutputSize(double.nan, 1920), isNull);
    });

    test('a square crop of a 1080x1920 clip gives 1080x1080', () {
      const source = ClipEditSource(
        id: 's0',
        path: 'a.mp4',
        name: 'a.mp4',
        sizeBytes: 1,
        durationSeconds: 10,
        width: 1080,
        height: 1920,
      );
      final project = ClipEditProject.single(source).withCrop(
          0,
          const ClipEditCrop(
              left: 0,
              top: .21875,
              width: 1,
              height: .5625,
              ratio: ClipCropRatio.square));
      final canvas = project.canvasSize!;
      expect(clipEditOutputSize(canvas.width, canvas.height),
          (width: 1080, height: 1080));
    });
  });

  test('file names keep safe characters only', () {
    expect(clipEditExportFileName('My Clip (1).MOV'), 'My_Clip_1-edit.mp4');
    expect(
        clipEditExportFileName('holiday.video.mp4'), 'holiday.video-edit.mp4');
    expect(clipEditExportFileName('คลิปสวย.mp4'), 'clip-edit.mp4');
    expect(clipEditExportFileName(''), 'clip-edit.mp4');
    expect(
        clipEditExportFileName('/tmp/dir/IMG_0001.mp4'), 'IMG_0001-edit.mp4');
  });

  group('FfmpegClipEditExporter', () {
    final separator = Platform.pathSeparator;
    late Directory root;
    late Directory temporary;
    late Directory support;
    late List<List<String>> commands;
    late List<String> probed;
    late List<String> outputProbes;
    late File clipA;
    late File clipB;
    late int nativeLookups;
    late List<MediaRenderRequest> nativeRequests;
    late List<Media3RenderExpectation> nativeExpectations;
    late List<Duration?> nativeTimeouts;

    setUp(() {
      root = Directory.systemTemp.createTempSync('postdee-clip-edit-test-');
      temporary = Directory('${root.path}${separator}temp')..createSync();
      support = Directory('${root.path}${separator}support')..createSync();
      clipA = File('${root.path}${separator}clip-a.mp4')
        ..writeAsBytesSync([1, 2, 3]);
      clipB = File('${root.path}${separator}clip-b.mp4')
        ..writeAsBytesSync([4, 5, 6]);
      commands = [];
      probed = [];
      outputProbes = [];
      nativeLookups = 0;
      nativeRequests = [];
      nativeExpectations = [];
      nativeTimeouts = [];
    });
    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    ClipEditSource source(File file,
            {double duration = 10, int? width = 1080, int? height = 1920}) =>
        ClipEditSource(
          id: 's0',
          path: file.path,
          name: file.uri.pathSegments.last,
          sizeBytes: 3,
          durationSeconds: duration,
          width: width,
          height: height,
        );

    /// clip-a cut in two at 4 s: 10 s in all.
    ClipEditProject twoPieces() =>
        ClipEditProject.single(source(clipA)).splitAt(4)!;

    /// clip-a from 2 s to 7 s.
    ClipEditProject trimmed() =>
        ClipEditProject.single(source(clipA)).trimStart(0, 2).trimEnd(0, 7);

    List<Directory> workingFolders() => temporary
        .listSync()
        .whereType<Directory>()
        .where((folder) => folder.uri.pathSegments
            .lastWhere((segment) => segment.isNotEmpty)
            .startsWith(clipEditExportDirectoryPrefix))
        .toList();

    TikTokVideoRunner succeedingRun() => (arguments) async {
          commands.add(arguments);
          File(arguments.last).writeAsBytesSync([9, 9, 9]);
          return TikTokVideoTask(
              result: Future.value(true), cancel: () async {});
        };

    FfmpegClipEditExporter exporter({
      Map<String, TikTokVideoMetadata>? sources,
      TikTokVideoMetadata? Function(int call)? rendered,
      TikTokVideoRunner? run,
      UploaderClipSegmenter? segmentClip,
      bool isAndroid = true,
      bool isIOS = false,
      DateTime Function()? now,
      Duration stallTimeout = const Duration(seconds: 5),
      Future<Media3CheckedRender?> Function()? findNativeRender,
      Future<Directory> Function(String prefix)? createTemporaryDirectory,
      bool inAppSupport = false,
    }) =>
        FfmpegClipEditExporter(
          isAndroid: isAndroid,
          isIOS: isIOS,
          exportRoot: inAppSupport ? null : temporary,
          supportDirectory: () async => support,
          createTemporaryDirectory: createTemporaryDirectory,
          now: now,
          renderTimeout: const Duration(seconds: 10),
          probeTimeout: const Duration(seconds: 5),
          cancelTimeout: const Duration(milliseconds: 50),
          cancellationPollInterval: const Duration(milliseconds: 2),
          progressPollInterval: const Duration(milliseconds: 2),
          stallTimeout: stallTimeout,
          findNativeRender: findNativeRender,
          segmentClip: segmentClip ??
              (request) async => throw StateError('No fast cut in this test'),
          run: run ?? succeedingRun(),
          probe: (path) async {
            probed.add(path);
            return TikTokVideoTask(
                result: Future.value((sources ?? {clipA.path: _video()})[path]),
                cancel: () async {});
          },
          probeOutput: (path) async {
            outputProbes.add(path);
            return TikTokVideoTask(
                result: Future.value(rendered == null
                    ? _video()
                    : rendered(outputProbes.length)),
                cancel: () async {});
          },
        );

    test('an untouched clip is returned as it is', () async {
      var cuts = 0;
      final result = await exporter(segmentClip: (request) async {
        cuts += 1;
        throw StateError('must not cut');
      }).call(ClipEditExportRequest(
          project: ClipEditProject.single(source(clipA))));
      expect(result.file.path, clipA.path);
      expect(result.sizeBytes, 3);
      expect(result.cleanup, isNull);
      expect(cuts, 0);
      expect(commands, isEmpty);
      await result.cleanupTemporaryFiles();
      expect(clipA.existsSync(), isTrue);
    });

    test('an already cancelled request starts nothing', () async {
      await expectLater(
          exporter().call(ClipEditExportRequest(
              project: twoPieces(), isCancelled: () => true)),
          throwsA(isA<ClipEditExportException>()
              .having((error) => error.isCancelled, 'cancelled', isTrue)));
      expect(commands, isEmpty);
      expect(probed, isEmpty);
      expect(workingFolders(), isEmpty);
    });

    group('a single trimmed piece', () {
      late Directory parts;
      late List<ClipSegmentRequest> cuts;
      late int cleanups;

      setUp(() {
        parts = Directory('${root.path}${separator}parts')..createSync();
        cuts = [];
        cleanups = 0;
      });

      UploaderClipSegmenter fastCut() => (request) async {
            cuts.add(request);
            request.onPartProgress?.call(const ClipSegmentProgress(
                completedParts: 0,
                totalParts: 1,
                partFraction: .4,
                overallFraction: .4));
            request.onPartProgress?.call(const ClipSegmentProgress(
                completedParts: 0,
                totalParts: 1,
                partFraction: .2,
                overallFraction: .2));
            request.onPartProgress?.call(const ClipSegmentProgress(
                completedParts: 0,
                totalParts: 1,
                partFraction: .8,
                overallFraction: .8));
            request.onProgress?.call(1, 1);
            final file = File('${parts.path}${separator}clip-a-part-1.mp4')
              ..writeAsBytesSync([7, 7, 7, 7]);
            return ClipSegmentBatchResult(
              parts: [
                ClipSegmentResult(
                  file: file,
                  fileName: 'clip-a-part-1.mp4',
                  index: 0,
                  startSeconds: 2,
                  endSeconds: 7,
                  metadata: const PublishMediaMetadata(
                      durationSeconds: 5,
                      width: 1080,
                      height: 1920,
                      sizeBytes: 4),
                ),
              ],
              cleanup: () async {
                cleanups += 1;
                if (parts.existsSync()) parts.deleteSync(recursive: true);
              },
            );
          };

      test('is cut by the fast segmenter', () async {
        final reported = <double>[];
        bool isCancelled() => false;
        final result = await exporter(segmentClip: fastCut()).call(
            ClipEditExportRequest(
                project: trimmed(),
                isCancelled: isCancelled,
                onProgress: reported.add));
        expect(cuts, hasLength(1));
        final request = cuts.single;
        expect(request.inputFile.path, clipA.path);
        expect(request.displayWidth, 1080);
        expect(request.displayHeight, 1920);
        expect(request.isCancelled, same(isCancelled));
        final range = request.ranges.single;
        expect(range.index, 0);
        expect(range.startSeconds, 2);
        expect(range.endSeconds, 7);
        expect(range.minimumDurationSeconds, 0);
        expect(range.maximumDurationSeconds, 6);
        expect(commands, isEmpty, reason: 'no FFmpeg render');
        expect(workingFolders(), isEmpty);

        expect(result.fileName, 'clip-a-part-1.mp4');
        expect(result.sizeBytes, 4);
        expect((result.width, result.height, result.durationSeconds),
            (1080, 1920, 5.0));
        expect(reported, [0, .4, .8, .99, 1]);

        await result.cleanupTemporaryFiles();
        await result.cleanupTemporaryFiles();
        expect(cleanups, 1, reason: 'the batch cleans up once');
        expect(parts.existsSync(), isFalse);
        expect(clipA.existsSync(), isTrue);
      });

      test('never asks for the native render', () async {
        final result = await exporter(
          segmentClip: fastCut(),
          findNativeRender: () async {
            nativeLookups += 1;
            return null;
          },
        ).call(ClipEditExportRequest(project: trimmed()));
        expect(nativeLookups, 0);
        expect(commands, isEmpty);
        expect(cuts, hasLength(1));
        await result.cleanupTemporaryFiles();
      });

      test('falls back to the full render when the fast cut fails', () async {
        final result = await exporter(
          segmentClip: (request) async {
            cuts.add(request);
            throw const ClipSegmentException('cut failed');
          },
          rendered: (_) => _video(duration: 5),
        ).call(ClipEditExportRequest(project: trimmed()));
        expect(cuts, hasLength(1));
        expect(commands, hasLength(1));
        expect(commands.single,
            containsAllInOrder(['-ss', '2.000000', '-t', '5.000000']));
        expect(result.fileName, 'clip-a-edit.mp4');
        final folders = workingFolders();
        expect(folders, hasLength(1));
        expect(result.file.parent.path, folders.single.path);
        expect(
            folders.single
                .listSync()
                .map((entry) => entry.uri.pathSegments.last)
                .toList(),
            ['clip-a-edit.mp4'],
            reason: 'attempt and progress files are removed');
        await result.cleanupTemporaryFiles();
        await result.cleanupTemporaryFiles();
        expect(workingFolders(), isEmpty);
        expect(clipA.existsSync(), isTrue);
      });

      test('a cancelled fast cut stops without rendering', () async {
        await expectLater(
            exporter(
              segmentClip: (request) async => throw const ClipSegmentException(
                  'stopped',
                  isCancelled: true),
            ).call(ClipEditExportRequest(project: trimmed())),
            throwsA(isA<ClipEditExportException>()
                .having((error) => error.isCancelled, 'cancelled', isTrue)));
        expect(commands, isEmpty);
        expect(workingFolders(), isEmpty);
      });
    });

    test('renders hardware, then lighter hardware, then MPEG-4', () async {
      final result = await exporter(
        sources: {
          clipA.path: _video(
              width: 2160,
              height: 3840,
              fps: 60,
              colorTransfer: 'arib-std-b67'),
        },
        rendered: (call) => switch (call) {
          1 => _video(width: 720, height: 1280),
          2 => _video(duration: 11.5),
          _ => _video(),
        },
      ).call(ClipEditExportRequest(
          project:
              ClipEditProject.single(source(clipA, width: 2160, height: 3840))
                  .splitAt(4)!));
      expect(commands, hasLength(3));
      expect(commands.map((command) => _after(command, '-c:v')),
          ['h264_mediacodec', 'h264_mediacodec', 'mpeg4']);
      expect(
          commands.map((command) => _after(command, '-r')), ['60', '30', '30']);
      expect(_after(commands[0], '-b:v'), '12000000');
      expect(_after(commands[1], '-b:v'), '8000000');
      expect(_graph(commands[0]), contains(publishHdrToneMapFilter));
      expect(_graph(commands[1]), isNot(contains('tonemap')));
      expect(_graph(commands[2]), isNot(contains('tonemap')));
      for (final command in commands) {
        expect(_graph(command), contains('scale=1080:1920:'));
        expect(command, containsAllInOrder(publishSdrColorArguments));
      }
      expect(commands.map((command) => command.last).toSet(), hasLength(3),
          reason: 'each render writes its own file');
      expect(outputProbes, hasLength(3));
      expect(probed, [clipA.path], reason: 'one probe per clip');
      expect(result.fileName, 'clip-a-edit.mp4');
      expect((result.width, result.height), (1080, 1920));
      expect(
          result.file.parent
              .listSync()
              .map((entry) => entry.uri.pathSegments.last)
              .toList(),
          ['clip-a-edit.mp4']);
      await result.cleanupTemporaryFiles();
      expect(workingFolders(), isEmpty);
    });

    test('an SDR 30 FPS edit goes from hardware straight to MPEG-4', () async {
      final result = await exporter(
        rendered: (call) => call == 1 ? _video(width: 1078) : _video(),
      ).call(ClipEditExportRequest(project: twoPieces()));
      expect(commands.map((command) => _after(command, '-c:v')),
          ['h264_mediacodec', 'mpeg4']);
      await result.cleanupTemporaryFiles();
    });

    test('iOS renders with VideoToolbox', () async {
      final result = await exporter(isAndroid: false, isIOS: true)
          .call(ClipEditExportRequest(project: twoPieces()));
      expect(commands.map((command) => _after(command, '-c:v')),
          ['h264_videotoolbox']);
      expect(commands.single, isNot(contains('-flags:v')));
      await result.cleanupTemporaryFiles();
    });

    test('a desktop goes straight to MPEG-4', () async {
      final result = await exporter(isAndroid: false, isIOS: false)
          .call(ClipEditExportRequest(project: twoPieces()));
      expect(commands.map((command) => _after(command, '-c:v')), ['mpeg4']);
      await result.cleanupTemporaryFiles();
    });

    test('two clips, a crop and a silent clip make one graph', () async {
      final project = ClipEditProject.single(source(clipA))
          .withCrop(0,
              const ClipEditCrop(left: 0, top: .21875, width: 1, height: .5625))
          .addSource(source(clipB, duration: 6, width: 1920, height: 1080));
      final result = await exporter(
        sources: {
          clipA.path: _video(),
          clipB.path:
              _video(width: 1920, height: 1080, duration: 6, hasAudio: false),
        },
        rendered: (_) => _video(width: 1080, height: 1080, duration: 16),
      ).call(ClipEditExportRequest(project: project));
      final command = commands.single;
      expect(
          command,
          containsAllInOrder([
            '-ss', '0.000000', '-t', '10.000000', '-i', clipA.path, //
            '-ss', '0.000000', '-t', '6.000000', '-i', clipB.path,
          ]));
      final graph = _graph(command);
      expect(graph, contains('crop=trunc(iw*1.000000/2)*2'));
      expect(graph, contains('pad=1080:1080:'));
      expect(graph, contains('[0:a:0]asetpts'));
      expect(
          graph, contains('anullsrc=r=48000:cl=stereo,atrim=0:6.000000[a1]'));
      expect(graph, endsWith('[v0][a0][v1][a1]concat=n=2:v=1:a=1[v][a]'));
      expect(probed, [clipA.path, clipB.path]);
      expect((result.width, result.height), (1080, 1080));
      await result.cleanupTemporaryFiles();
    });

    test('a landscape first piece makes a landscape edit', () async {
      final landscapeFirst =
          ClipEditProject.single(source(clipB, width: 1920, height: 1080))
              .addSource(source(clipA));
      final result = await exporter(
        sources: {
          clipA.path: _video(),
          clipB.path: _video(width: 1920, height: 1080),
        },
        rendered: (_) => _video(width: 1920, height: 1080, duration: 20),
      ).call(ClipEditExportRequest(project: landscapeFirst));
      expect(_graph(commands.single), contains('pad=1920:1080:'));
      expect(result.fileName, 'clip-b-edit.mp4');
      await result.cleanupTemporaryFiles();
    });

    test('every render failing fails and removes the working folder', () async {
      await expectLater(
          exporter(run: (arguments) async {
            commands.add(arguments);
            return TikTokVideoTask(
                result: Future.value(false), cancel: () async {});
          }).call(ClipEditExportRequest(project: twoPieces())),
          throwsA(isA<ClipEditExportException>()
              .having((error) => error.isCancelled, 'cancelled', isFalse)));
      expect(commands, hasLength(2));
      expect(workingFolders(), isEmpty);
      expect(clipA.existsSync(), isTrue);
    });

    test('a full phone fails as storage full, not as a plain failure',
        () async {
      // Launch audit B11: the editor then asks to free space, not to retry.
      await expectLater(
          exporter(
              createTemporaryDirectory: (_) async =>
                  throw const FileSystemException('Creation failed', 'temp',
                      OSError('No space left on device', 28))).call(
              ClipEditExportRequest(project: twoPieces())),
          throwsA(isA<ClipEditExportException>()
              .having((error) => error.isStorageFull, 'storage full', isTrue)
              .having((error) => error.isCancelled, 'cancelled', isFalse)));
      expect(commands, isEmpty);

      await expectLater(
          exporter(
              createTemporaryDirectory: (_) async =>
                  throw const FileSystemException('Creation failed', 'temp',
                      OSError('Permission denied', 13))).call(
              ClipEditExportRequest(project: twoPieces())),
          throwsA(isA<ClipEditExportException>()
              .having((error) => error.isStorageFull, 'storage full', isFalse)));
    });

    test('a render that fails on a full phone says so and is not retried',
        () async {
      debugStorageFullProbe = (_) async => true;
      addTearDown(() => debugStorageFullProbe = null);
      await expectLater(
          exporter(run: (arguments) async {
            commands.add(arguments);
            return TikTokVideoTask(
                result: Future.value(false), cancel: () async {});
          }).call(ClipEditExportRequest(project: twoPieces())),
          throwsA(isA<ClipEditExportException>()
              .having((error) => error.isStorageFull, 'storage full', isTrue)));
      expect(commands, hasLength(1));
      expect(workingFolders(), isEmpty);
    });

    test('a clip that cannot be measured fails before rendering', () async {
      await expectLater(
          exporter(sources: {})
              .call(ClipEditExportRequest(project: twoPieces())),
          throwsA(isA<ClipEditExportException>()
              .having((error) => error.isCancelled, 'cancelled', isFalse)));
      expect(commands, isEmpty);
      expect(workingFolders(), isEmpty);
    });

    test('a cancel stops the render and removes the working folder', () async {
      var cancelled = false;
      var cancellations = 0;
      await expectLater(
          exporter(run: (arguments) async {
            commands.add(arguments);
            final done = Completer<bool>();
            Timer(const Duration(milliseconds: 20), () => cancelled = true);
            return TikTokVideoTask(
                result: done.future,
                cancel: () async {
                  cancellations += 1;
                  if (!done.isCompleted) done.complete(false);
                });
          }).call(ClipEditExportRequest(
              project: twoPieces(), isCancelled: () => cancelled)),
          throwsA(isA<ClipEditExportException>()
              .having((error) => error.isCancelled, 'cancelled', isTrue)));
      expect(commands, hasLength(1), reason: 'no other render starts');
      expect(cancellations, 1, reason: 'only its own session');
      expect(workingFolders(), isEmpty);
      expect(clipA.existsSync(), isTrue);
    });

    test('a stalled render is stopped and the next one runs', () async {
      final cancellations = <int>[];
      final result = await exporter(
        stallTimeout: const Duration(milliseconds: 100),
        run: (arguments) async {
          commands.add(arguments);
          final run = commands.length;
          if (run == 1) {
            final done = Completer<bool>();
            return TikTokVideoTask(
                result: done.future,
                cancel: () async {
                  cancellations.add(run);
                  if (!done.isCompleted) done.complete(false);
                });
          }
          File(arguments.last).writeAsBytesSync([9]);
          return TikTokVideoTask(
              result: Future.value(true), cancel: () async {});
        },
      ).call(ClipEditExportRequest(project: twoPieces()));
      expect(cancellations, [1]);
      expect(commands.map((command) => _after(command, '-c:v')),
          ['h264_mediacodec', 'mpeg4']);
      await result.cleanupTemporaryFiles();
    });

    test('progress rises from 0 to 1 and never goes back across renders',
        () async {
      final reported = <double>[];
      var count = 0;
      final result = await exporter(
        rendered: (call) => call == 1 ? _video(height: 1900) : _video(),
        run: (arguments) async {
          commands.add(arguments);
          final plan = count++ == 0 ? [2.0, 6.0] : [3.0, 8.0];
          final progress = File(_after(arguments, '-progress'));
          final done = Completer<bool>();
          // A fake encoder writing progress in the background.
          unawaited(() async {
            for (final seconds in plan) {
              progress.writeAsStringSync(
                  'out_time_us=${(seconds * 1000000).round()}\n'
                  'progress=continue\n',
                  mode: FileMode.append);
              await Future<void>.delayed(const Duration(milliseconds: 30));
            }
            File(arguments.last).writeAsBytesSync([9]);
            done.complete(true);
          }());
          return TikTokVideoTask(result: done.future, cancel: () async {});
        },
      ).call(ClipEditExportRequest(
          project: twoPieces(), onProgress: reported.add));
      expect(commands, hasLength(2));
      expect(reported.first, 0);
      expect(reported.last, 1);
      for (var i = 1; i < reported.length; i++) {
        expect(reported[i], greaterThan(reported[i - 1]), reason: '$reported');
      }
      expect(reported, containsAllInOrder([.6, .8, 1]));
      expect(reported, isNot(contains(.3)), reason: 'held at 0.6');
      await result.cleanupTemporaryFiles();
    });

    test('a progress callback that throws does not stop the export', () async {
      final result = await exporter().call(ClipEditExportRequest(
          project: twoPieces(),
          onProgress: (_) => throw StateError('display failed')));
      expect(result.file.existsSync(), isTrue);
      await result.cleanupTemporaryFiles();
    });

    test('old export folders are removed, except recent ones and the clip',
        () async {
      final now = DateTime.now().add(const Duration(days: 2));
      Directory folder(String name) =>
          Directory('${temporary.path}$separator$name')..createSync();
      final stale = folder('${clipEditExportDirectoryPrefix}stale');
      File('${stale.path}${separator}old-edit.mp4').writeAsBytesSync([1]);
      final empty = folder('${clipEditExportDirectoryPrefix}empty');
      final recent = folder('${clipEditExportDirectoryPrefix}recent');
      File('${recent.path}${separator}new-edit.mp4')
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(now.subtract(const Duration(hours: 1)));
      final editing = folder('${clipEditExportDirectoryPrefix}editing');
      final earlier = File('${editing.path}${separator}earlier-edit.mp4')
        ..writeAsBytesSync([1, 2, 3]);
      final other = folder('other-folder');
      File('${other.path}${separator}keep.mp4').writeAsBytesSync([1]);

      final result = await exporter(
              now: () => now, sources: {earlier.path: _video()})
          .call(ClipEditExportRequest(
              project: ClipEditProject.single(source(earlier)).splitAt(4)!));
      expect(stale.existsSync(), isFalse);
      expect(empty.existsSync(), isFalse);
      expect(recent.existsSync(), isTrue);
      expect(editing.existsSync(), isTrue);
      expect(earlier.existsSync(), isTrue);
      expect(other.existsSync(), isTrue);
      expect(result.file.existsSync(), isTrue,
          reason: 'the new working folder is kept');
      expect(result.fileName, 'earlier-edit-edit.mp4');
      await result.cleanupTemporaryFiles();
    });

    test('a missing folder to clean up never stops an export', () async {
      final result = await FfmpegClipEditExporter(
        isAndroid: true,
        isIOS: false,
        exportRoot: Directory('${root.path}${separator}missing'),
        createTemporaryDirectory: (prefix) => temporary.createTemp(prefix),
        renderTimeout: const Duration(seconds: 10),
        progressPollInterval: const Duration(milliseconds: 2),
        cancellationPollInterval: const Duration(milliseconds: 2),
        run: succeedingRun(),
        probe: (path) async => TikTokVideoTask(
            result: Future.value(_video()), cancel: () async {}),
        probeOutput: (path) async => TikTokVideoTask(
            result: Future.value(_video()), cancel: () async {}),
      ).call(ClipEditExportRequest(project: twoPieces()));
      expect(result.file.existsSync(), isTrue);
      await result.cleanupTemporaryFiles();
    });

    group('in the app support folder', () {
      // Android empties the OS cache folder (`Directory.systemTemp`, which is
      // `code_cache`) whenever the phone runs low on storage; Create post
      // keeps the edited clip as its clip, so it must live elsewhere.
      String exportsRoot() => '${support.path}$separator$clipEditExportFolder';

      test('an export is written there, not in the OS cache folder', () async {
        final result = await exporter(inAppSupport: true)
            .call(ClipEditExportRequest(project: twoPieces()));
        expect(result.file.existsSync(), isTrue);
        expect(result.file.parent.parent.path, exportsRoot());
        expect(result.file.parent.path.split(separator).last,
            startsWith(clipEditExportDirectoryPrefix));
        expect(result.file.path, isNot(startsWith(temporary.path)));
        await result.cleanupTemporaryFiles();
        expect(result.file.parent.existsSync(), isFalse);
      });

      test('a stale export from an earlier run is removed; a recent one and '
          'other folders stay', () async {
        final now = DateTime.now().add(const Duration(days: 2));
        Directory folder(String name, Duration age) {
          final directory = Directory('${exportsRoot()}$separator$name')
            ..createSync(recursive: true);
          File('${directory.path}${separator}edit.mp4')
            ..writeAsBytesSync([1])
            ..setLastModifiedSync(now.subtract(age));
          return directory;
        }

        final stale = folder('${clipEditExportDirectoryPrefix}earlier-run',
            const Duration(hours: 25));
        final recent = folder(
            '${clipEditExportDirectoryPrefix}recent', const Duration(hours: 1));
        final other = folder('other-folder', const Duration(days: 3));

        final result = await exporter(inAppSupport: true, now: () => now)
            .call(ClipEditExportRequest(project: twoPieces()));
        expect(stale.existsSync(), isFalse);
        expect(recent.existsSync(), isTrue);
        expect(other.existsSync(), isTrue);
        expect(result.file.existsSync(), isTrue);
        await result.cleanupTemporaryFiles();
      });

      test('an export this run made stays, however old: Create post may still '
          'hold it as its clip', () async {
        final first = await exporter(inAppSupport: true)
            .call(ClipEditExportRequest(project: twoPieces()));
        File('${first.file.parent.path}${separator}old.txt')
          ..writeAsBytesSync([1])
          ..setLastModifiedSync(DateTime(2020));
        first.file.setLastModifiedSync(DateTime(2020));

        // Create post left open for days, then another clip edited.
        final later = DateTime.now().add(const Duration(days: 3));
        final second = await exporter(
          inAppSupport: true,
          now: () => later,
          sources: {clipB.path: _video()},
        ).call(ClipEditExportRequest(
            project: ClipEditProject.single(source(clipB)).splitAt(4)!));
        expect(first.file.existsSync(), isTrue);
        expect(second.file.existsSync(), isTrue);
        await first.cleanupTemporaryFiles();
        await second.cleanupTemporaryFiles();
      });

      test('opening Create post removes an earlier run\'s stale export even '
          'when nothing is edited, once per run', () async {
        final now = DateTime.now();
        Directory folder(String name, Duration age) {
          final directory = Directory('${exportsRoot()}$separator$name')
            ..createSync(recursive: true);
          File('${directory.path}${separator}edit.mp4')
            ..writeAsBytesSync([1])
            ..setLastModifiedSync(now.subtract(age));
          return directory;
        }

        final stale = folder('${clipEditExportDirectoryPrefix}left-over',
            const Duration(hours: 25));
        final recent = folder(
            '${clipEditExportDirectoryPrefix}recent', const Duration(hours: 1));
        await removeStaleClipEditExportsOncePerRun(
            supportDirectory: () async => support, now: () => now);
        expect(stale.existsSync(), isFalse);
        expect(recent.existsSync(), isTrue);

        final later = folder('${clipEditExportDirectoryPrefix}second',
            const Duration(hours: 25));
        await removeStaleClipEditExportsOncePerRun(
            supportDirectory: () async => support, now: () => now);
        expect(later.existsSync(), isTrue,
            reason: 'the sweep runs once per app run');
      });

      test('an old export holding a clip being edited again stays', () async {
        final now = DateTime.now().add(const Duration(days: 2));
        final editing = Directory(
            '${exportsRoot()}$separator${clipEditExportDirectoryPrefix}editing')
          ..createSync(recursive: true);
        final earlier = File('${editing.path}${separator}earlier-edit.mp4')
          ..writeAsBytesSync([1, 2, 3])
          ..setLastModifiedSync(now.subtract(const Duration(days: 2)));

        final result = await exporter(
          inAppSupport: true,
          now: () => now,
          sources: {earlier.path: _video()},
        ).call(ClipEditExportRequest(
            project: ClipEditProject.single(source(earlier)).splitAt(4)!));
        expect(earlier.existsSync(), isTrue);
        expect(result.file.existsSync(), isTrue);
        await result.cleanupTemporaryFiles();
      });
    });

    group('the native render first', () {
      /// clip-a cropped square (10 s), then silent landscape clip-b from
      /// 1.5 s to 6 s: 14.5 s in all.
      ClipEditProject mixed() => ClipEditProject.single(source(clipA))
          .withCrop(0,
              const ClipEditCrop(left: 0, top: .21875, width: 1, height: .5625))
          .addSource(source(clipB, duration: 6, width: 1920, height: 1080))
          .trimStart(1, 1.5);

      Map<String, TikTokVideoMetadata> mixedSources({String? transfer}) => {
            clipA.path: _video(colorTransfer: transfer),
            clipB.path:
                _video(width: 1920, height: 1080, duration: 6, hasAudio: false),
          };

      TikTokVideoMetadata finished() =>
          _video(width: 1080, height: 1080, duration: 14.5);

      const squareFit = 'scale=1080:1080:force_original_aspect_ratio=decrease'
          ':force_divisible_by=2,'
          'pad=1080:1080:(ow-iw)/2:(oh-ih)/2:black,setsar=1,format=yuv420p';
      const squareCrop = 'crop=trunc(iw*1.000000/2)*2:trunc(ih*0.562500/2)*2'
          ':trunc(iw*0.000000):trunc(ih*0.218750)';

      const goldenGraph =
          '[0:v:0]setpts=PTS-STARTPTS,fps=30,$publishSquarePixelsFilter,'
          '$squareCrop,$squareFit[v0];'
          '[0:a:0]asetpts=PTS-STARTPTS,aresample=48000,'
          'aformat=sample_fmts=fltp:channel_layouts=stereo,'
          'apad,atrim=0:10.000000[a0];'
          '[1:v:0]setpts=PTS-STARTPTS,fps=30,$publishSquarePixelsFilter,'
          '$squareFit[v1];'
          'anullsrc=r=48000:cl=stereo,atrim=0:4.500000[a1];'
          '[v0][a0][v1][a1]concat=n=2:v=1:a=1[v][a]';

      /// Today's FFmpeg command for [mixed], with the working folder written
      /// as `<dir>` and the clips by name.
      const golden = [
        '-y',
        '-stats_period',
        '0.5',
        '-progress',
        '<dir>/attempt-1-clip-a-edit.mp4.progress',
        '-ss',
        '0.000000',
        '-t',
        '10.000000',
        '-i',
        '<clip-a>',
        '-ss',
        '1.500000',
        '-t',
        '4.500000',
        '-i',
        '<clip-b>',
        '-filter_complex',
        goldenGraph,
        '-map',
        '[v]',
        '-map',
        '[a]',
        '-c:v',
        'h264_mediacodec',
        '-flags:v',
        '-global_header',
        '-bsf:v',
        'extract_extradata',
        '-b:v',
        '8000000',
        '-pix_fmt',
        'yuv420p',
        '-r',
        '30',
        '-fps_mode',
        'cfr',
        '-c:a',
        'aac',
        '-b:a',
        '192k',
        '-movflags',
        '+faststart',
        '<dir>/attempt-1-clip-a-edit.mp4',
      ];

      List<String> normalized(List<String> command) {
        final folder = File(command.last).parent.path;
        return [
          for (final argument in command)
            argument
                .replaceAll('$folder$separator', '<dir>/')
                .replaceAll(clipA.path, '<clip-a>')
                .replaceAll(clipB.path, '<clip-b>'),
        ];
      }

      /// A native render that records its request and then does [body].
      Future<Media3CheckedRender?> Function() native(
              Future<Media3RenderOutcome> Function(
                      MediaRenderRequest request,
                      bool Function()? isCancelled,
                      void Function(double)? onProgress)
                  body) =>
          () async {
            nativeLookups += 1;
            return (request, expect, {isCancelled, onProgress, timeout}) async {
              nativeRequests.add(request);
              nativeExpectations.add(expect);
              nativeTimeouts.add(timeout);
              return body(request, isCancelled, onProgress);
            };
          };

      /// Writes the output, as a render that passed its checks.
      Future<Media3RenderOutcome> writes(
          MediaRenderRequest request,
          bool Function()? isCancelled,
          void Function(double)? onProgress) async {
        expect(File(request.outputPath).existsSync(), isFalse);
        onProgress?.call(.5);
        onProgress?.call(1);
        final file = File(request.outputPath)..writeAsBytesSync([5, 5, 5, 5]);
        return Media3RenderOutcome(file: file);
      }

      List<String> folderFiles(ClipEditExportResult result) =>
          result.file.parent
              .listSync()
              .map((entry) => entry.uri.pathSegments.last)
              .toList();

      test('asks for one sequence matching the FFmpeg graph', () async {
        final result = await exporter(
          sources: mixedSources(),
          rendered: (_) => finished(),
          findNativeRender: native(writes),
        ).call(ClipEditExportRequest(project: mixed()));
        expect(commands, isEmpty, reason: 'no FFmpeg render');
        expect(nativeLookups, 1);
        final request = nativeRequests.single;
        expect(request.id, startsWith('clip-edit-'));
        expect(request.id.length, lessThanOrEqualTo(64));
        expect(File(request.outputPath).isAbsolute, isTrue);
        expect(
            request.outputPath, endsWith('${separator}native-clip-a-edit.mp4'));
        expect(File(request.outputPath).parent.path, result.file.parent.path);
        expect(request.toArguments(), {
          'id': request.id,
          'outputPath': request.outputPath,
          'items': [
            {
              'inputPath': clipA.path,
              'startUs': 0,
              'endUs': 10000000,
              'crop': {
                'left': 0.0,
                'top': .21875,
                'width': 1.0,
                'height': .5625
              },
            },
            {'inputPath': clipB.path, 'startUs': 1500000, 'endUs': 6000000},
          ],
          'fit': 'fit',
          'width': 1080,
          'height': 1080,
          'frameRate': 30,
          'videoBitrate': 8000000,
          'audio': {
            'mode': 'aac',
            'bitrate': 192000,
            'sampleRate': 48000,
            'channels': 2,
            'silenceForSilentItems': true,
          },
        });
        expect(nativeTimeouts.single, const Duration(seconds: 10));

        final expectation = nativeExpectations.single;
        expect((expectation.width, expectation.height), (1080, 1080));
        expect(expectation.frameRate, 30);
        expect(expectation.durationSeconds, 14.5);
        expect(
            expectation.durationToleranceSeconds, closeTo(.25 + 1 / 30, 1e-9));
        expect(expectation.hasAudio, isTrue);
        expect(expectation.audioSampleRate, 48000);
        expect(expectation.audioChannels, 2);
        expect(expectation.maxSizeBytes, publishUploadMaxBytes);
        final references = expectation.references;
        expect(references, hasLength(2), reason: 'first and last piece');
        expect(references[0].sourcePath, clipA.path);
        expect(references[0].sourceSeconds, 5);
        expect(references[0].outputSeconds, 5);
        expect(references[0].ffmpegVideoFilter,
            '$publishSquarePixelsFilter,$squareCrop,$squareFit');
        expect(references[1].sourcePath, clipB.path);
        expect(references[1].sourceSeconds, 3.75);
        expect(references[1].outputSeconds, 12.25);
        expect(references[1].ffmpegVideoFilter,
            '$publishSquarePixelsFilter,$squareFit');
        await result.cleanupTemporaryFiles();
      });

      test('the reference filters are the FFmpeg graph pieces', () {
        const pieces = [
          ClipEditExportInput(
              path: 'a.mp4',
              startSeconds: 0,
              durationSeconds: 3,
              hasAudio: true,
              crop: _crop916),
          ClipEditExportInput(
              path: 'b.mp4',
              startSeconds: 2,
              durationSeconds: 1,
              hasAudio: false),
        ];
        final graph = _graph(clipEditExportArguments(
          inputs: pieces,
          outputPath: 'out.mp4',
          width: 1080,
          height: 1920,
          frameRate: 30,
          videoBitsPerSecond: 8000000,
          encoder: ClipEditVideoEncoder.mediaCodec,
        )).split(';');
        final plan = clipEditNativePlan(
          id: 'x',
          outputPath: 'n.mp4',
          inputs: pieces,
          width: 1080,
          height: 1920,
          frameRate: 30,
          videoBitsPerSecond: 8000000,
        );
        expect(plan.expect.references.map((frame) => frame.ffmpegVideoFilter), [
          graph[0].substring('[0:v:0]setpts=PTS-STARTPTS,fps=30,'.length,
              graph[0].length - '[v0]'.length),
          graph[2].substring('[1:v:0]setpts=PTS-STARTPTS,fps=30,'.length,
              graph[2].length - '[v1]'.length),
        ]);
        expect(plan.request.items.first.crop?.toArguments(),
            {'left': .21875, 'top': 0.0, 'width': .5625, 'height': 1.0});
        expect(plan.expect.durationSeconds, 4);
      });

      test('one piece has one reference and crops stay inside the frame', () {
        final plan = clipEditNativePlan(
          id: 'x',
          outputPath: 'n.mp4',
          inputs: const [
            ClipEditExportInput(
              path: 'a.mp4',
              startSeconds: 1,
              durationSeconds: 2,
              hasAudio: true,
              crop: ClipEditCrop(left: .6, top: 0, width: .5, height: 1.0005),
            ),
          ],
          width: 1080,
          height: 1920,
          frameRate: 60,
          videoBitsPerSecond: 8000000,
        );
        expect(plan.expect.references, hasLength(1));
        expect(plan.expect.references.single.sourceSeconds, 2);
        expect(plan.expect.references.single.outputSeconds, 1);
        expect(plan.expect.durationToleranceSeconds, .25);
        expect(plan.request.items.single.crop, isNull,
            reason: 'an invalid crop keeps the whole frame, like FFmpeg');
        final clamped = clipEditNativeCrop(const ClipEditExportInput(
          path: 'a.mp4',
          startSeconds: 0,
          durationSeconds: 1,
          hasAudio: true,
          crop: ClipEditCrop(left: .5005, top: 0, width: .5, height: .5),
        ))!;
        expect(clamped.left, .5);
      });

      test('a checked native render is the export', () async {
        final reported = <double>[];
        final result = await exporter(
          sources: mixedSources(),
          rendered: (_) => finished(),
          findNativeRender: native(writes),
        ).call(
            ClipEditExportRequest(project: mixed(), onProgress: reported.add));
        expect(commands, isEmpty);
        expect(outputProbes, hasLength(1), reason: "today's own check");
        expect(outputProbes.single, nativeRequests.single.outputPath);
        expect(result.fileName, 'clip-a-edit.mp4');
        expect(result.file.readAsBytesSync(), [5, 5, 5, 5]);
        expect((result.width, result.height, result.durationSeconds),
            (1080, 1080, 14.5));
        expect(folderFiles(result), ['clip-a-edit.mp4']);
        expect(reported, [0, .5, .99, 1]);
        await result.cleanupTemporaryFiles();
        await result.cleanupTemporaryFiles();
        expect(workingFolders(), isEmpty);
        expect(clipA.existsSync() && clipB.existsSync(), isTrue);
      });

      test('without a native render FFmpeg runs exactly as before', () async {
        final result = await exporter(
          sources: mixedSources(),
          rendered: (_) => finished(),
          findNativeRender: () async {
            nativeLookups += 1;
            return null;
          },
        ).call(ClipEditExportRequest(project: mixed()));
        expect(nativeLookups, 1);
        expect(normalized(commands.single), golden);
        await result.cleanupTemporaryFiles();
      });

      final failures = <String,
          Future<Media3RenderOutcome> Function(MediaRenderRequest request)>{
        'a rejected output it left behind': (request) async =>
            Media3RenderOutcome(
                file: File(request.outputPath)..writeAsBytesSync([1]),
                failure: 'check_similarity'),
        'a native error': (request) async {
          File(request.outputPath).writeAsBytesSync([1]);
          return const Media3RenderOutcome(failure: 'native_error');
        },
        'no file and no reason': (request) async => const Media3RenderOutcome(),
        'an empty file': (request) async =>
            Media3RenderOutcome(file: File(request.outputPath)..createSync()),
        'a throw': (request) async => throw StateError('engine broke'),
        'the unbuilt step': (request) async =>
            throw UnimplementedError('not yet'),
      };
      for (final MapEntry(key: name, value: outcome) in failures.entries) {
        test('$name falls back to the same FFmpeg render', () async {
          final result = await exporter(
            sources: mixedSources(),
            rendered: (_) => finished(),
            findNativeRender: native((request, _, __) => outcome(request)),
          ).call(ClipEditExportRequest(project: mixed()));
          expect(nativeRequests, hasLength(1));
          expect(normalized(commands.single), golden);
          expect(folderFiles(result), ['clip-a-edit.mp4'],
              reason: 'the native file is removed');
          expect(result.file.readAsBytesSync(), [9, 9, 9]);
          await result.cleanupTemporaryFiles();
          expect(workingFolders(), isEmpty);
        });
      }

      test('an output that fails the export check falls back', () async {
        final result = await exporter(
          sources: mixedSources(),
          rendered: (call) => call == 1
              ? _video(width: 1080, height: 1080, duration: 12)
              : finished(),
          findNativeRender: native(writes),
        ).call(ClipEditExportRequest(project: mixed()));
        expect(outputProbes, hasLength(2));
        expect(normalized(commands.single), golden);
        expect(folderFiles(result), ['clip-a-edit.mp4']);
        expect(result.file.readAsBytesSync(), [9, 9, 9]);
        await result.cleanupTemporaryFiles();
      });

      test('a failing lookup falls back', () async {
        final result = await exporter(
          sources: mixedSources(),
          rendered: (_) => finished(),
          findNativeRender: () async => throw StateError('no channel'),
        ).call(ClipEditExportRequest(project: mixed()));
        expect(normalized(commands.single), golden);
        await result.cleanupTemporaryFiles();
      });

      test('progress holds through a failed native render', () async {
        final reported = <double>[];
        final result = await exporter(
          sources: mixedSources(),
          rendered: (_) => finished(),
          findNativeRender: native((request, _, onProgress) async {
            onProgress?.call(.3);
            onProgress?.call(.6);
            onProgress?.call(.2);
            return const Media3RenderOutcome(failure: 'timeout');
          }),
        ).call(
            ClipEditExportRequest(project: mixed(), onProgress: reported.add));
        expect(commands, hasLength(1));
        expect(reported, [0, .3, .6, 1]);
        await result.cleanupTemporaryFiles();
      });

      test('any HDR piece goes to FFmpeg only', () async {
        final result = await exporter(
          sources: mixedSources(transfer: 'smpte2084'),
          rendered: (_) => finished(),
          findNativeRender: native(writes),
        ).call(ClipEditExportRequest(project: mixed()));
        expect(nativeLookups, 0);
        expect(nativeRequests, isEmpty);
        expect(_graph(commands.first), contains(publishHdrToneMapFilter));
        await result.cleanupTemporaryFiles();
      });

      test('iOS and desktops never ask for it', () async {
        for (final ios in [true, false]) {
          final result = await exporter(
            isAndroid: false,
            isIOS: ios,
            sources: mixedSources(),
            rendered: (_) => finished(),
            findNativeRender: native(writes),
          ).call(ClipEditExportRequest(project: mixed()));
          await result.cleanupTemporaryFiles();
        }
        expect(nativeLookups, 0);
        expect(commands, hasLength(2));
      });

      test('a native cancel stops without falling back', () async {
        await expectLater(
            exporter(
              sources: mixedSources(),
              findNativeRender: native((request, _, __) async {
                File(request.outputPath).writeAsBytesSync([1]);
                return const Media3RenderOutcome(cancelled: true);
              }),
            ).call(ClipEditExportRequest(project: mixed())),
            throwsA(isA<ClipEditExportException>()
                .having((error) => error.isCancelled, 'cancelled', isTrue)));
        expect(commands, isEmpty);
        expect(workingFolders(), isEmpty);
        expect(clipA.existsSync() && clipB.existsSync(), isTrue);
      });

      test('a cancel the native render missed still stops', () async {
        var cancelled = false;
        bool isCancelled() => cancelled;
        await expectLater(
            exporter(
              sources: mixedSources(),
              findNativeRender: native((request, check, _) async {
                expect(check, same(isCancelled));
                cancelled = true;
                return const Media3RenderOutcome(failure: 'native_error');
              }),
            ).call(ClipEditExportRequest(
                project: mixed(), isCancelled: isCancelled)),
            throwsA(isA<ClipEditExportException>()
                .having((error) => error.isCancelled, 'cancelled', isTrue)));
        expect(nativeRequests, hasLength(1));
        expect(commands, isEmpty);
        expect(workingFolders(), isEmpty);
      });

      test('a cancel during the export check removes the native file',
          () async {
        var cancelled = false;
        await expectLater(
            exporter(
              sources: mixedSources(),
              rendered: (_) {
                cancelled = true;
                return finished();
              },
              findNativeRender: native(writes),
            ).call(ClipEditExportRequest(
                project: mixed(), isCancelled: () => cancelled)),
            throwsA(isA<ClipEditExportException>()
                .having((error) => error.isCancelled, 'cancelled', isTrue)));
        expect(commands, isEmpty);
        expect(workingFolders(), isEmpty);
      });
    });
  });
}
