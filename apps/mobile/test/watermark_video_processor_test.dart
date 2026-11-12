import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/uploader/publish_submission_localizations.dart';
import 'package:postdee_mobile/features/uploader/watermark_video_processor.dart';

class _FailingAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => Future.error(StateError('asset failed'));
}

class _WatermarkAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData(1);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final language in ['th', 'en']) {
    testWidgets('failed native watermark session has safe $language copy',
        (tester) async {
      const channel = MethodChannel('flutter.arthenica.com/ffmpeg_kit');
      const events = MethodChannel('flutter.arthenica.com/ffmpeg_kit_event');
      var logReads = 0;
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(events, (_) async => null);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
          (call) async {
        switch (call.method) {
          case 'getLogLevel':
            return 32;
          case 'getPlatform':
            return 'android';
          case 'getArch':
            return 'x86_64';
          case 'getPackageName':
            return 'video';
          case 'isLTSBuild':
            return false;
          case 'setLogLevel':
          case 'enableRedirection':
          case 'ffmpegSessionExecute':
            return null;
          case 'ffmpegSession':
            return {
              'sessionId': language == 'th' ? 901 : 902,
              'command': 'private command'
            };
          case 'abstractSessionGetReturnCode':
            return 1;
          case 'abstractSessionGetAllLogsAsString':
            logReads++;
            return 'ffmpeg /private/customer/video.mp4 encoder failed';
          default:
            throw StateError('Unexpected native call: ${call.method}');
        }
      });
      addTearDown(() {
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(events, null);
      });
      final root =
          Directory.systemTemp.createTempSync('postdee-watermark-language-');
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final input = File('${root.path}${Platform.pathSeparator}input.mp4')
        ..writeAsBytesSync([1]);
      final output =
          Directory('${root.path}${Platform.pathSeparator}owned-output');
      final processor = FfmpegWatermarkVideoProcessor(
          assetBundle: _WatermarkAssetBundle(),
          createTemporaryDirectory: (_) => output.create());
      String? message;
      await tester.runAsync(() async {
        try {
          await processor(
              WatermarkVideoRequest(inputFile: input, fileName: 'input.mp4'));
          fail('Native return code 1 must fail');
        } on WatermarkVideoException catch (error) {
          message = error.message;
        }
      });
      expect(message, 'ใส่ลายน้ำวิดีโอไม่สำเร็จ กรุณาลองใหม่');
      expect(logReads, 0);
      expect(output.existsSync(), isFalse);
      expect(input.existsSync(), isTrue);
      await tester.pumpWidget(MaterialApp(
          locale: Locale(language),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
              builder: (context) =>
                  Text(localizePublishSubmissionMessage(context, message!)))));
      await tester.pumpAndSettle();
      expect(
          find.text(language == 'th'
              ? 'ใส่ลายน้ำวิดีโอไม่สำเร็จ กรุณาลองใหม่'
              : 'Could not apply the watermark. Try again.'),
          findsOneWidget);
      expect(find.textContaining('ffmpeg'), findsNothing);
      expect(find.textContaining('/private/'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  test('creates a processor without invoking native FFmpeg', () {
    expect(
      FfmpegWatermarkVideoProcessor(),
      isA<FfmpegWatermarkVideoProcessor>(),
    );
  });

  test('managed result removes its full temporary working directory', () async {
    final directory = await Directory.systemTemp.createTemp(
      'postdee-watermark-result-',
    );
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final output = File(
      '${directory.path}${Platform.pathSeparator}output.mp4',
    );
    await output.writeAsBytes([1, 2, 3], flush: true);
    final result = WatermarkedVideoResult(
      file: output,
      fileName: 'output.mp4',
      sizeBytes: 3,
      workingDirectory: directory,
    );

    await result.cleanupTemporaryFiles();
    await result.cleanupTemporaryFiles();

    expect(await directory.exists(), isFalse);
  });

  test(
    'a watermark result cleans only its owned temporary directory',
    () async {
      final root = Directory.systemTemp.createTempSync(
        'postdee-watermark-result-cleanup-',
      );
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final inputFile = File('${root.path}${Platform.pathSeparator}input.mp4')
        ..writeAsBytesSync([1]);
      final outputDirectory = Directory(
        '${root.path}${Platform.pathSeparator}owned-output',
      )..createSync();
      final outputFile = File(
        '${outputDirectory.path}${Platform.pathSeparator}output.mp4',
      )..writeAsBytesSync([2]);
      final result = WatermarkedVideoResult(
        file: outputFile,
        fileName: 'output.mp4',
        sizeBytes: outputFile.lengthSync(),
        temporaryDirectory: outputDirectory,
      );

      await result.cleanupTemporaryFiles();

      expect(outputDirectory.existsSync(), isFalse);
      expect(inputFile.existsSync(), isTrue);
    },
  );

  test(
    'processor cleans its temporary directory when preparation fails',
    () async {
      final root = Directory.systemTemp.createTempSync(
        'postdee-watermark-processor-error-',
      );
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final inputFile = File('${root.path}${Platform.pathSeparator}input.mp4')
        ..writeAsBytesSync([1]);
      final outputDirectory = Directory(
        '${root.path}${Platform.pathSeparator}owned-output',
      );
      final processor = FfmpegWatermarkVideoProcessor(
        assetBundle: _FailingAssetBundle(),
        createTemporaryDirectory: (_) async {
          await outputDirectory.create();
          return outputDirectory;
        },
      );

      await expectLater(
        processor(
          WatermarkVideoRequest(inputFile: inputFile, fileName: 'input.mp4'),
        ),
        throwsA(isA<StateError>()),
      );

      expect(outputDirectory.existsSync(), isFalse);
      expect(inputFile.existsSync(), isTrue);
    },
  );
}
