import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/upload_source.dart';

Future<List<int>> _collect(Stream<List<int>> stream) async {
  final bytes = <int>[];
  await for (final chunk in stream) {
    bytes.addAll(chunk);
  }
  return bytes;
}

void main() {
  group('FileUploadSource', () {
    late Directory directory;
    late File file;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('postdee-source-');
      file = File('${directory.path}/clip.mp4');
      await file.writeAsBytes(List<int>.generate(10, (index) => index));
    });

    tearDown(() async {
      await directory.delete(recursive: true);
    });

    test('reports the file name, size and byte ranges', () async {
      final source = FileUploadSource(file);

      expect(source.file, same(file));
      expect(source.name, 'clip.mp4');
      expect(await source.length(), 10);
      expect(await _collect(source.openRange(0, 4)), [0, 1, 2, 3]);
      expect(await _collect(source.openRange(4, 10)), [4, 5, 6, 7, 8, 9]);
      expect(await _collect(source.openRange(9, 10)), [9]);
    });
  });

  group('XFileUploadSource', () {
    test('reports the picked name, size and byte ranges', () async {
      final xFile = XFile.fromData(
        Uint8List.fromList(List<int>.generate(10, (index) => index * 2)),
        name: 'picked.mov',
        // Off the web XFile ignores [name] and takes it from [path].
        path: 'picked.mov',
        mimeType: 'video/quicktime',
      );
      final source = XFileUploadSource(xFile);

      expect(source.file, same(xFile));
      expect(source.name, 'picked.mov');
      expect(await source.length(), 10);
      expect(await _collect(source.openRange(0, 3)), [0, 2, 4]);
      expect(
          await _collect(source.openRange(3, 10)), [6, 8, 10, 12, 14, 16, 18]);
    });

    test('reads ranges of a file-backed XFile', () async {
      final directory =
          await Directory.systemTemp.createTemp('postdee-xfile-source-');
      try {
        final file = File('${directory.path}${Platform.pathSeparator}disk.mp4');
        await file.writeAsBytes(const [7, 8, 9, 10, 11]);
        final source = XFileUploadSource(XFile(file.path));

        expect(source.name, 'disk.mp4');
        expect(await source.length(), 5);
        expect(await _collect(source.openRange(1, 4)), [8, 9, 10]);
      } finally {
        await directory.delete(recursive: true);
      }
    });
  });
}
