import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/cover_image_processor.dart';
import 'package:postdee_mobile/features/uploader/picture_content_box.dart';
import 'package:postdee_mobile/features/uploader/publish_picture_shape.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';

void main() {
  test('renders the selected frame as a plain cover file', () async {
    final root = Directory.systemTemp.createTempSync('postdee-cover-test-');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final video = File('${root.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync(List<int>.filled(16, 1));
    final resultDirectory =
        Directory('${root.path}${Platform.pathSeparator}result');
    List<String>? executedArguments;

    final processor = FfmpegCoverImageProcessor(
      createWorkingDirectory: () async =>
          resultDirectory..createSync(recursive: true),
      runCommand: (arguments) async {
        executedArguments = arguments;
        File(arguments.last).writeAsBytesSync(const [137, 80, 78, 71]);
        return true;
      },
    );

    final result = await processor(
      CoverImageRequest(
        videoFile: video,
        fileName: 'clip.mp4',
        design: const CoverDesign(coverFrameTimeMs: 1250),
      ),
    );

    expect(File(result.localImagePath).existsSync(), isTrue);
    expect(result.sizeBytes, greaterThan(0));
    expect(result.imageBytes, const [137, 80, 78, 71]);
    expect(result.coverFrameTimeMs, 1250);
    expect(executedArguments, isNotNull);
    expect(executedArguments,
        containsAllInOrder(['-ss', '1.250', '-i', video.path]));
    final filter = executedArguments![executedArguments!.indexOf('-vf') + 1];
    expect(
        filter,
        '$publishSquarePixelsFilter,'
        'scale=1080:1920:force_original_aspect_ratio=increase,'
        'crop=1080:1920');
    expect(
      resultDirectory
          .listSync()
          .map((entry) => entry.path.split(Platform.pathSeparator).last),
      ['postdee_cover.jpg'],
    );

    await result.cleanupTemporaryFiles();
    await result.cleanupTemporaryFiles();
    expect(resultDirectory.existsSync(), isFalse);
    expect(video.existsSync(), isTrue);
  });

  test('a design decorated by an earlier build renders only its frame',
      () async {
    final root = Directory.systemTemp.createTempSync('postdee-cover-legacy-');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final video = File('${root.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync(List<int>.filled(16, 1));
    final resultDirectory =
        Directory('${root.path}${Platform.pathSeparator}legacy-result');
    List<String>? executedArguments;
    final processor = FfmpegCoverImageProcessor(
      createWorkingDirectory: () async =>
          resultDirectory..createSync(recursive: true),
      runCommand: (arguments) async {
        executedArguments = arguments;
        File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
        return true;
      },
    );

    final result = await processor(
      CoverImageRequest(
        videoFile: video,
        fileName: 'clip.mp4',
        durationMs: 5000,
        design: const CoverDesign(
          coverFrameTimeMs: 1250,
          text: "โปรแรง, วันนี้: 50% ของร้าน's",
          fontFamily: CoverFontFamily.anuphan,
          fontWeight: 700,
          fontSize: 64,
          textColor: Colors.white,
          backgroundColor: Color(0xB3000000),
          dx: 0.4,
          dy: 0.6,
        ),
      ),
    );

    final filter = executedArguments![executedArguments!.indexOf('-vf') + 1];
    expect(filter, isNot(contains('drawtext')));
    expect(executedArguments!.join(' '), isNot(contains('โปรแรง')));
    expect(
      resultDirectory
          .listSync()
          .map((entry) => entry.path.split(Platform.pathSeparator).last),
      ['postdee_cover.jpg'],
    );
    expect(result.coverFrameTimeMs, 1250);
    expect(result.design.text, isEmpty);
    expect(result.design.fontFamily, const CoverDesign().fontFamily);
    expect(result.design.dx, const CoverDesign().dx);
    expect(result.design.dy, const CoverDesign().dy);
    await result.cleanupTemporaryFiles();
  });

  test('buildCoverImageArguments leaves the frame clean', () {
    final arguments = buildCoverImageArguments(
      inputPath: 'clip.mp4',
      outputPath: 'cover.jpg',
      design: const CoverDesign(coverFrameTimeMs: 2500),
    );
    final filter = arguments[arguments.indexOf('-vf') + 1];

    expect(arguments, containsAllInOrder(['-ss', '2.500', '-i', 'clip.mp4']));
    expect(filter, contains('crop=1080:1920'));
    expect(filter, isNot(contains('drawtext=')));
    expect(arguments, containsAllInOrder(['-q:v', '3']));
    expect(arguments.last, 'cover.jpg');
  });

  test('seeks on the input so a late frame does not decode the whole prefix',
      () {
    // As an output option, -ss decodes and drops every frame before the
    // chosen time: on a phone, a frame near the end of a long 1080p60 clip
    // took tens of seconds. As an input option FFmpeg jumps to the nearest
    // earlier keyframe and its default accurate seek drops only the frames
    // up to the chosen time, so the picture is the same.
    final arguments = buildCoverImageArguments(
      inputPath: 'clip.mp4',
      outputPath: 'cover.jpg',
      design: const CoverDesign(coverFrameTimeMs: 137900),
      durationMs: 138082,
    );

    expect(arguments.where((argument) => argument == '-ss'), hasLength(1));
    expect(arguments.where((argument) => argument == '-i'), hasLength(1));
    expect(arguments.indexOf('-ss'), lessThan(arguments.indexOf('-i')));
    expect(arguments[arguments.indexOf('-ss') + 1], '137.900');
    expect(arguments, isNot(contains('-noaccurate_seek')));
  });

  test('a full-frame still keeps the whole frame instead of the 9:16 crop', () {
    final arguments = buildCoverImageArguments(
      inputPath: 'clip.mp4',
      outputPath: 'poster.jpg',
      design: const CoverDesign(),
      fullFrame: true,
    );
    final filter = arguments[arguments.indexOf('-vf') + 1];

    expect(filter,
        '$publishSquarePixelsFilter,scale=1080:1920:force_original_aspect_ratio=decrease:force_divisible_by=2');
    expect(filter, isNot(contains('crop=')));
  });

  group('a post that fills the screen from a picture between black bars', () {
    // Owner request 2026-12-15: its cover is cut from that picture, as the
    // video is, so Instagram's and Facebook's cover has no bars either.
    const bars = PictureContentBox(left: 0, top: .4, width: 1, height: .2);

    test('cuts the frame to the picture before the 9:16 cover crop', () {
      final arguments = buildCoverImageArguments(
        inputPath: 'clip.mp4',
        outputPath: 'cover.jpg',
        design: const CoverDesign(coverFrameTimeMs: 2500),
        pictureContent: bars,
      );

      expect(
          arguments[arguments.indexOf('-vf') + 1],
          '$publishSquarePixelsFilter,'
          '${pictureContentCropFilter(bars)},'
          'scale=1080:1920:force_original_aspect_ratio=increase,'
          'crop=1080:1920');
    });

    test('never cuts the full-frame still or an imported image', () {
      for (final arguments in [
        buildCoverImageArguments(
          inputPath: 'clip.mp4',
          outputPath: 'poster.jpg',
          design: const CoverDesign(),
          fullFrame: true,
          pictureContent: bars,
        ),
        buildCoverImageArguments(
          inputPath: 'imported-cover.png',
          outputPath: 'cover.jpg',
          design: const CoverDesign(),
          sourceKind: CoverSourceKind.galleryImage,
          pictureContent: bars,
        ),
      ]) {
        expect(arguments[arguments.indexOf('-vf') + 1],
            isNot(contains(pictureContentCropFilter(bars))));
      }
    });

    test('the processor renders the cut it is asked for', () async {
      final root = Directory.systemTemp.createTempSync('postdee-cover-cut-');
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final video = File('${root.path}${Platform.pathSeparator}clip.mp4')
        ..writeAsBytesSync(List<int>.filled(16, 1));
      List<String>? executed;
      final processor = FfmpegCoverImageProcessor(
        probeHdr: (_) async => false,
        createWorkingDirectory: () async =>
            Directory('${root.path}${Platform.pathSeparator}work')
              ..createSync(recursive: true),
        runCommand: (arguments) async {
          executed = arguments;
          File(arguments.last).writeAsBytesSync(const [1, 2, 3]);
          return true;
        },
      );

      final result = await processor(CoverImageRequest(
        videoFile: video,
        fileName: 'clip.mp4',
        design: const CoverDesign(coverFrameTimeMs: 1500),
        pictureContent: bars,
      ));
      addTearDown(result.cleanupTemporaryFiles);

      expect(executed![executed!.indexOf('-vf') + 1],
          contains(pictureContentCropFilter(bars)));
      expect(executed, containsAllInOrder(['-ss', '1.500', '-i', video.path]));
    });
  });

  test('gallery cover arguments use the imported image without seeking', () {
    final arguments = buildCoverImageArguments(
      inputPath: 'imported-cover.png',
      outputPath: 'cover.jpg',
      design: const CoverDesign(coverFrameTimeMs: 2500),
      sourceKind: CoverSourceKind.galleryImage,
    );

    expect(arguments, containsAllInOrder(['-i', 'imported-cover.png']));
    expect(arguments, isNot(contains('-ss')));
    expect(arguments, containsAllInOrder(['-frames:v', '1']));
    expect(arguments.last, 'cover.jpg');
  });

  test('rejects a missing gallery source instead of using a video frame',
      () async {
    final root = Directory.systemTemp.createTempSync(
      'postdee-cover-missing-gallery-',
    );
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final video = File('${root.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync(const [1, 2, 3]);
    final missingImage = File(
      '${root.path}${Platform.pathSeparator}missing-cover.png',
    );
    final processor = FfmpegCoverImageProcessor();

    await expectLater(
      processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(),
          sourceKind: CoverSourceKind.galleryImage,
          sourceImageFile: missingImage,
        ),
      ),
      throwsA(
        isA<CoverImageException>().having(
          (error) => error.message,
          'message',
          contains('ไม่พบหน้าปก'),
        ),
      ),
    );
    expect(video.existsSync(), isTrue);
  });
  test('clamps export seek one safe frame margin before the clip ends', () {
    final arguments = buildCoverImageArguments(
      inputPath: 'clip.mp4',
      outputPath: 'cover.jpg',
      design: const CoverDesign(coverFrameTimeMs: 12000),
      durationMs: 12000,
    );

    expect(arguments, containsAllInOrder(['-ss', '11.900']));
    expect(clampCoverFrameTimeMs(20000, durationMs: 20000), 19900);
    expect(clampCoverFrameTimeMs(1, durationMs: 1), 0);
  });

  group('a frame chosen past the last video frame', () {
    // A phone clip's player duration can end after its last video frame:
    // a slower final frame in variable-frame-rate video, or audio that runs
    // longer than the picture. The end of the slider then has no frame at or
    // after it, so FFmpeg writes nothing with either seek mode.
    late Directory root;
    late File video;
    late Directory resultDirectory;

    setUp(() {
      root = Directory.systemTemp.createTempSync('postdee-cover-last-frame-');
      video = File('${root.path}${Platform.pathSeparator}clip.mp4')
        ..writeAsBytesSync(List<int>.filled(16, 1));
      resultDirectory =
          Directory('${root.path}${Platform.pathSeparator}last-frame-result');
    });

    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    String seekOf(List<String> arguments) =>
        arguments[arguments.indexOf('-ss') + 1];

    test('renders the last frame instead when nothing was written', () async {
      final seeks = <String>[];
      final probes = <int>[];
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        runCommand: (arguments) async {
          seeks.add(seekOf(arguments));
          // Only a seek at or before the last frame (137.9828 s) has a frame.
          if (seekOf(arguments) == '137.982') {
            File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
          }
          return true;
        },
        probeLastFrame: (file, beforeMs) async {
          expect(file.path, video.path);
          probes.add(beforeMs);
          return 137982;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(coverFrameTimeMs: 137987),
          durationMs: 138087,
        ),
      );

      expect(seeks, ['137.987', '137.982']);
      expect(probes, [137987]);
      expect(result.coverFrameTimeMs, 137982);
      expect(result.imageBytes, const [255, 216, 255]);
      await result.cleanupTemporaryFiles();
    });

    test('does not probe when the chosen frame renders', () async {
      var probed = false;
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        runCommand: (arguments) async {
          File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
          return true;
        },
        probeLastFrame: (_, __) async {
          probed = true;
          return 0;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(coverFrameTimeMs: 61000),
          durationMs: 138087,
        ),
      );

      expect(probed, isFalse);
      expect(result.coverFrameTimeMs, 61000);
      await result.cleanupTemporaryFiles();
    });

    test('still fails, and cleans up, when no earlier frame is found',
        () async {
      var runs = 0;
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        runCommand: (_) async {
          runs += 1;
          return true;
        },
        probeLastFrame: (_, __) async => null,
      );

      await expectLater(
        processor(
          CoverImageRequest(
            videoFile: video,
            fileName: 'clip.mp4',
            design: const CoverDesign(coverFrameTimeMs: 137987),
            durationMs: 138087,
          ),
        ),
        throwsA(isA<CoverImageException>()),
      );
      expect(runs, 1);
      expect(resultDirectory.existsSync(), isFalse);
    });

    test('never retries the first frame or a time at or after the request',
        () async {
      final probes = <int>[];
      var runs = 0;
      FfmpegCoverImageProcessor processorReturning(int? lastFrameMs) =>
          FfmpegCoverImageProcessor(
            createWorkingDirectory: () async =>
                resultDirectory..createSync(recursive: true),
            runCommand: (_) async {
              runs += 1;
              return false;
            },
            probeLastFrame: (_, beforeMs) async {
              probes.add(beforeMs);
              return lastFrameMs;
            },
          );

      Future<void> expectFailure(
        FfmpegCoverImageProcessor processor,
        int frameMs,
      ) =>
          expectLater(
            processor(
              CoverImageRequest(
                videoFile: video,
                fileName: 'clip.mp4',
                design: CoverDesign(coverFrameTimeMs: frameMs),
                durationMs: 138087,
              ),
            ),
            throwsA(isA<CoverImageException>()),
          );

      await expectFailure(processorReturning(10), 0);
      expect(probes, isEmpty);
      expect(runs, 1);

      await expectFailure(processorReturning(5000), 5000);
      expect(probes, [5000]);
      expect(runs, 2);
    });
  });

  group('lastCoverFrameMsFromProbe', () {
    Map<String, Object?> probe(List<String> ptsTimes, {String? startTime}) => {
          'packets': [
            for (final pts in ptsTimes) {'pts_time': pts},
          ],
          'format': {if (startTime != null) 'start_time': startTime},
        };

    test('takes the latest packet at or before the requested time', () {
      expect(
        lastCoverFrameMsFromProbe(
          probe(['137.816122', '137.982756', '137.882778', '137.832789'],
              startTime: '0.000000'),
          beforeMs: 137987,
        ),
        137982,
      );
    });

    test('ignores packets after the requested time', () {
      expect(
        lastCoverFrameMsFromProbe(
          probe(['10.000000', '10.400000', '10.900000']),
          beforeMs: 10500,
        ),
        10400,
      );
    });

    test('measures from the file start time FFmpeg seeks from', () {
      expect(
        lastCoverFrameMsFromProbe(
          probe(['11.500000', '11.900000'], startTime: '1.400000'),
          beforeMs: 10600,
        ),
        10500,
      );
    });

    test('returns null when nothing usable was read', () {
      expect(lastCoverFrameMsFromProbe(null, beforeMs: 1000), isNull);
      expect(lastCoverFrameMsFromProbe(probe([]), beforeMs: 1000), isNull);
      expect(
        lastCoverFrameMsFromProbe(probe(['N/A', '2.000000']), beforeMs: 1000),
        isNull,
      );
    });
  });

  test('deletes owned temp files on render failure', () async {
    final root = Directory.systemTemp.createTempSync('postdee-cover-fail-');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final video = File('${root.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync(const [1, 2, 3]);
    final resultDirectory =
        Directory('${root.path}${Platform.pathSeparator}failed-result');
    final processor = FfmpegCoverImageProcessor(
      createWorkingDirectory: () async => resultDirectory,
      runCommand: (_) async => false,
    );

    await expectLater(
      processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(text: 'ทดสอบ'),
        ),
      ),
      throwsA(isA<CoverImageException>()),
    );
    expect(resultDirectory.existsSync(), isFalse);
    expect(video.existsSync(), isTrue);
  });

  test('a full-frame still says the size FFmpeg wrote; a cover crop does not',
      () async {
    final root = Directory.systemTemp.createTempSync('postdee-cover-still-');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final video = File('${root.path}${Platform.pathSeparator}game.mp4')
      ..writeAsBytesSync(const [1, 2, 3]);
    // A landscape game recording's still: 1080 x 486 (a JPEG frame header).
    const still = [
      0xFF, 0xD8, 0xFF, 0xC0, 0x00, 0x11, 0x08, 0x01, 0xE6, 0x04, 0x38, //
      0x03, 0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01, 0xFF, 0xD9,
    ];
    var directories = 0;
    final processor = FfmpegCoverImageProcessor(
      createWorkingDirectory: () async => Directory(
          '${root.path}${Platform.pathSeparator}result-${directories++}'),
      probeHdr: (_) async => false,
      runCommand: (arguments) async {
        File(arguments.last).writeAsBytesSync(still);
        return true;
      },
    );

    final poster = await processor(CoverImageRequest(
      videoFile: video,
      fileName: 'game.mp4',
      design: const CoverDesign(),
      fullFrame: true,
    ));
    expect((poster.pictureWidth, poster.pictureHeight), (1080, 486));

    final cover = await processor(CoverImageRequest(
      videoFile: video,
      fileName: 'game.mp4',
      design: const CoverDesign(),
    ));
    expect(cover.pictureWidth, isNull);
    expect(cover.pictureHeight, isNull);
    await poster.cleanupTemporaryFiles();
    await cover.cleanupTemporaryFiles();
  });

  test(
      'copies a gallery source into owned temp files and keeps regeneration metadata',
      () async {
    final root = Directory.systemTemp.createTempSync('postdee-cover-gallery-');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final video = File('${root.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync(const [1, 2, 3]);
    final imported =
        File('${root.path}${Platform.pathSeparator}custom-cover.png')
          ..writeAsBytesSync(const [4, 5, 6, 7]);
    final resultDirectory =
        Directory('${root.path}${Platform.pathSeparator}gallery-result');
    List<String>? executedArguments;
    final processor = FfmpegCoverImageProcessor(
      createWorkingDirectory: () async => resultDirectory,
      runCommand: (arguments) async {
        executedArguments = arguments;
        File(arguments.last).writeAsBytesSync(const [8, 9, 10]);
        return true;
      },
    );

    final result = await processor(
      CoverImageRequest(
        videoFile: video,
        fileName: 'clip.mp4',
        design: const CoverDesign(coverFrameTimeMs: 3200),
        durationMs: 5000,
        sourceKind: CoverSourceKind.galleryImage,
        sourceImageFile: imported,
        sourceImageName: 'หน้าปกพร้อมใช้.png',
      ),
    );

    expect(result.sourceKind, CoverSourceKind.galleryImage);
    expect(result.sourceImageName, 'หน้าปกพร้อมใช้.png');
    expect(result.sourceImagePath, isNot(imported.path));
    expect(result.sourceImageFile, isNotNull);
    expect(result.sourceImageFile!.existsSync(), isTrue);
    expect(result.sourceImageFile!.readAsBytesSync(), const [4, 5, 6, 7]);
    expect(result.coverFrameTimeMs, 3200);
    expect(executedArguments, isNotNull);
    expect(
      executedArguments,
      containsAllInOrder(['-i', result.sourceImagePath]),
    );
    expect(executedArguments, isNot(contains('-ss')));

    await result.cleanupTemporaryFiles();
    expect(resultDirectory.existsSync(), isFalse);
    expect(imported.existsSync(), isTrue);
    expect(video.existsSync(), isTrue);
  });

  test('never deletes unmanaged files and defers owned cleanup for a lease',
      () async {
    final root = Directory.systemTemp.createTempSync('postdee-cover-lease-');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final video = File('${root.path}${Platform.pathSeparator}clip.mp4')
      ..writeAsBytesSync(const [1, 2, 3]);
    final external = File('${root.path}${Platform.pathSeparator}external.jpg')
      ..writeAsBytesSync(const [4, 5, 6]);
    final unmanaged = CoverEditorResult(
      localImagePath: external.path,
      sizeBytes: external.lengthSync(),
      design: const CoverDesign(),
    );
    await unmanaged.cleanupTemporaryFiles();
    expect(external.existsSync(), isTrue);

    final resultDirectory =
        Directory('${root.path}${Platform.pathSeparator}leased-result');
    final processor = FfmpegCoverImageProcessor(
      createWorkingDirectory: () async => resultDirectory,
      runCommand: (arguments) async {
        File(arguments.last).writeAsBytesSync(const [7, 8, 9]);
        return true;
      },
    );
    final managed = await processor(
      CoverImageRequest(
        videoFile: video,
        fileName: 'clip.mp4',
        design: const CoverDesign(),
      ),
    );
    final lease = managed.retainTemporaryFiles();

    await managed.cleanupTemporaryFiles();
    expect(resultDirectory.existsSync(), isTrue);
    await lease!.release();
    expect(resultDirectory.existsSync(), isFalse);
    expect(video.existsSync(), isTrue);
  });

  group('an HDR clip', () {
    // The posted video of an HDR (PQ or HLG) clip is tone-mapped to SDR, and
    // the cover is sent as the Reel cover, so the chosen frame must match it.
    late Directory root;
    late File video;
    late Directory resultDirectory;

    setUp(() {
      root = Directory.systemTemp.createTempSync('postdee-cover-hdr-');
      video = File('${root.path}${Platform.pathSeparator}clip.mp4')
        ..writeAsBytesSync(List<int>.filled(16, 1));
      resultDirectory =
          Directory('${root.path}${Platform.pathSeparator}hdr-result');
    });

    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    String filterOf(List<String> arguments) =>
        arguments[arguments.indexOf('-vf') + 1];
    bool toneMaps(List<String> arguments) =>
        filterOf(arguments).contains(publishHdrToneMapFilter);
    String seekOf(List<String> arguments) =>
        arguments[arguments.indexOf('-ss') + 1];

    // Writes an over-limit file at the first quality and a small one after.
    void writeBySize(List<String> arguments) {
      final quality = arguments[arguments.indexOf('-q:v') + 1];
      File(arguments.last).writeAsBytesSync(
        List<int>.filled(
          quality == '3' ? FfmpegCoverImageProcessor.maxCoverImageBytes + 1 : 3,
          1,
        ),
      );
    }

    test('tone-maps a cover frame before the 9:16 crop', () {
      final arguments = buildCoverImageArguments(
        inputPath: 'clip.mp4',
        outputPath: 'cover.jpg',
        design: const CoverDesign(coverFrameTimeMs: 2500),
        toneMapHdr: true,
      );

      expect(
        filterOf(arguments),
        '$publishHdrToneMapFilter,$publishSquarePixelsFilter,'
        'scale=1080:1920:force_original_aspect_ratio=increase,'
        'crop=1080:1920',
      );
      expect(arguments, containsAllInOrder(['-ss', '2.500', '-i', 'clip.mp4']));
    });

    test('tone-maps a full-frame still before scaling it', () {
      final arguments = buildCoverImageArguments(
        inputPath: 'clip.mp4',
        outputPath: 'poster.jpg',
        design: const CoverDesign(),
        fullFrame: true,
        toneMapHdr: true,
      );

      expect(
        filterOf(arguments),
        '$publishHdrToneMapFilter,$publishSquarePixelsFilter,'
        'scale=1080:1920:force_original_aspect_ratio=decrease'
        ':force_divisible_by=2',
      );
    });

    test('leaves the filters unchanged without toneMapHdr', () {
      for (final fullFrame in [false, true]) {
        final arguments = buildCoverImageArguments(
          inputPath: 'clip.mp4',
          outputPath: 'cover.jpg',
          design: const CoverDesign(),
          fullFrame: fullFrame,
        );
        expect(filterOf(arguments), isNot(contains('zscale')));
      }
    });

    test('never tone-maps an imported image', () {
      final arguments = buildCoverImageArguments(
        inputPath: 'imported-cover.png',
        outputPath: 'cover.jpg',
        design: const CoverDesign(),
        sourceKind: CoverSourceKind.galleryImage,
        toneMapHdr: true,
      );

      expect(filterOf(arguments), isNot(contains('zscale')));
    });

    test('probes the clip once and tone-maps the chosen frame', () async {
      final probed = <String>[];
      final commands = <List<String>>[];
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        probeHdr: (file) async {
          probed.add(file.path);
          return true;
        },
        runCommand: (arguments) async {
          commands.add(arguments);
          File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
          return true;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(coverFrameTimeMs: 1250),
        ),
      );

      expect(probed, [video.path]);
      expect(commands, hasLength(1));
      expect(toneMaps(commands.single), isTrue);
      expect(result.imageBytes, const [255, 216, 255]);
      await result.cleanupTemporaryFiles();
    });

    test('an SDR clip keeps the plain render', () async {
      final commands = <List<String>>[];
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        probeHdr: (_) async => false,
        runCommand: (arguments) async {
          commands.add(arguments);
          File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
          return true;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(coverFrameTimeMs: 1250),
        ),
      );

      expect(commands, hasLength(1));
      expect(filterOf(commands.single), isNot(contains('zscale')));
      await result.cleanupTemporaryFiles();
    });

    test('a failing probe counts as SDR instead of losing the cover', () async {
      final commands = <List<String>>[];
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        probeHdr: (_) async => throw StateError('probe failed'),
        runCommand: (arguments) async {
          commands.add(arguments);
          File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
          return true;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(coverFrameTimeMs: 1250),
        ),
      );

      expect(commands, hasLength(1));
      expect(toneMaps(commands.single), isFalse);
      await result.cleanupTemporaryFiles();
    });

    test('never probes an imported gallery image', () async {
      final image = File('${root.path}${Platform.pathSeparator}cover.png')
        ..writeAsBytesSync(const [137, 80, 78, 71]);
      var probed = false;
      final commands = <List<String>>[];
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        probeHdr: (_) async {
          probed = true;
          return true;
        },
        runCommand: (arguments) async {
          commands.add(arguments);
          File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
          return true;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(),
          sourceKind: CoverSourceKind.galleryImage,
          sourceImageFile: image,
        ),
      );

      expect(probed, isFalse);
      expect(commands, hasLength(1));
      expect(filterOf(commands.single), isNot(contains('zscale')));
      await result.cleanupTemporaryFiles();
    });

    test('falls back to the plain render when the tone-map writes nothing',
        () async {
      final commands = <List<String>>[];
      var probedLastFrame = false;
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        probeHdr: (_) async => true,
        probeLastFrame: (_, __) async {
          probedLastFrame = true;
          return 0;
        },
        runCommand: (arguments) async {
          commands.add(arguments);
          if (toneMaps(arguments)) return false;
          File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
          return true;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(coverFrameTimeMs: 1250),
        ),
      );

      expect(commands.map(toneMaps), [true, false]);
      expect(commands.map(seekOf), ['1.250', '1.250']);
      expect(probedLastFrame, isFalse);
      expect(result.coverFrameTimeMs, 1250);
      expect(result.imageBytes, const [255, 216, 255]);
      await result.cleanupTemporaryFiles();
    });

    test('the quality retry keeps the plain render after a fallback', () async {
      final commands = <List<String>>[];
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        probeHdr: (_) async => true,
        runCommand: (arguments) async {
          commands.add(arguments);
          if (toneMaps(arguments)) return false;
          writeBySize(arguments);
          return true;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(coverFrameTimeMs: 1250),
        ),
      );

      expect(commands.map(toneMaps), [true, false, false]);
      expect(commands.last, containsAllInOrder(['-q:v', '6']));
      expect(result.sizeBytes, 3);
      await result.cleanupTemporaryFiles();
    });

    test('the quality retry stays tone-mapped when the tone-map worked',
        () async {
      final commands = <List<String>>[];
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        probeHdr: (_) async => true,
        runCommand: (arguments) async {
          commands.add(arguments);
          writeBySize(arguments);
          return true;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(coverFrameTimeMs: 1250),
        ),
      );

      expect(commands.map(toneMaps), [true, true]);
      expect(commands.last, containsAllInOrder(['-q:v', '6']));
      expect(result.sizeBytes, 3);
      await result.cleanupTemporaryFiles();
    });

    test('a frame past the end still renders the last frame tone-mapped',
        () async {
      final commands = <List<String>>[];
      final processor = FfmpegCoverImageProcessor(
        createWorkingDirectory: () async =>
            resultDirectory..createSync(recursive: true),
        probeHdr: (_) async => true,
        probeLastFrame: (_, __) async => 137982,
        runCommand: (arguments) async {
          commands.add(arguments);
          // Only a seek at or before the last frame has a frame to write.
          if (seekOf(arguments) == '137.982') {
            File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
          }
          return true;
        },
      );

      final result = await processor(
        CoverImageRequest(
          videoFile: video,
          fileName: 'clip.mp4',
          design: const CoverDesign(coverFrameTimeMs: 137987),
          durationMs: 138087,
        ),
      );

      expect(commands.map(seekOf), ['137.987', '137.987', '137.982']);
      expect(commands.map(toneMaps), [true, false, true]);
      expect(result.coverFrameTimeMs, 137982);
      await result.cleanupTemporaryFiles();
    });
  });

  group('the chosen cover lives in the app support folder', () {
    // Android empties the OS cache folder (`Directory.systemTemp`, which is
    // `code_cache`) whenever the phone runs low on storage. Create post keeps
    // the chosen cover until a save or a send copies it into the draft; a
    // missing cover file then fails both.
    late Directory support;
    final separator = Platform.pathSeparator;

    setUp(() => support =
        Directory.systemTemp.createTempSync('postdee-cover-support-'));
    tearDown(() {
      if (support.existsSync()) support.deleteSync(recursive: true);
    });

    String coversRoot() => '${support.path}$separator$coverWorkFolder';

    test('a cover is written there and removed with its result', () async {
      final video = File('${support.path}${separator}clip.mp4')
        ..writeAsBytesSync(List<int>.filled(16, 1));
      final processor = FfmpegCoverImageProcessor(
        supportDirectory: () async => support,
        probeHdr: (_) async => false,
        runCommand: (arguments) async {
          File(arguments.last).writeAsBytesSync(const [255, 216, 255]);
          return true;
        },
      );

      final result = await processor(CoverImageRequest(
        videoFile: video,
        fileName: 'clip.mp4',
        design: const CoverDesign(coverFrameTimeMs: 500),
      ));

      final folder = result.imageFile.parent;
      expect(folder.parent.path, coversRoot());
      expect(folder.path.split(separator).last,
          startsWith(coverWorkDirectoryPrefix));
      expect(result.imageFile.existsSync(), isTrue);
      await result.cleanupTemporaryFiles();
      expect(folder.existsSync(), isFalse);
      expect(video.existsSync(), isTrue);
    });

    test('opening Create post removes an earlier run\'s stale cover once',
        () async {
      final stale = Directory(
          '${coversRoot()}$separator${coverWorkDirectoryPrefix}left-over')
        ..createSync(recursive: true);
      File('${stale.path}${separator}postdee_cover.jpg')
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(DateTime.now().subtract(const Duration(days: 2)));

      await removeStaleCoverWorkOncePerRun(
          supportDirectory: () async => support);

      expect(stale.existsSync(), isFalse);
    });

    test('a cover an earlier run left is removed once stale; recent ones, '
        'this run\'s and other folders stay', () async {
      final now = DateTime.now();
      Directory folder(String name, Duration age) {
        final directory = Directory('${coversRoot()}$separator$name')
          ..createSync(recursive: true);
        File('${directory.path}${separator}postdee_cover.jpg')
          ..writeAsBytesSync([1])
          ..setLastModifiedSync(now.subtract(age));
        return directory;
      }

      final stale = folder(
          '${coverWorkDirectoryPrefix}earlier-run', const Duration(hours: 25));
      final recent =
          folder('${coverWorkDirectoryPrefix}recent', const Duration(hours: 1));
      final other = folder('other-folder', const Duration(days: 3));
      final mine = await createCoverWorkDirectory(
          supportDirectory: () async => support, now: () => now);
      File('${mine.path}${separator}postdee_cover.jpg')
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(now.subtract(const Duration(days: 3)));

      final next = await createCoverWorkDirectory(
          supportDirectory: () async => support, now: () => now);

      expect(stale.existsSync(), isFalse);
      expect(recent.existsSync(), isTrue);
      expect(other.existsSync(), isTrue);
      expect(mine.existsSync(), isTrue,
          reason: 'Create post may still hold this run\'s cover');
      expect(next.parent.path, coversRoot());
      expect(next.existsSync(), isTrue);
    });
  });
}
