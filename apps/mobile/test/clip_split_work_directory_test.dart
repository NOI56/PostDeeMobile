import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_segmenter.dart';

void main() {
  late Directory support;

  setUp(() => support = Directory.systemTemp.createTempSync('postdee-support-'));
  tearDown(() {
    if (support.existsSync()) support.deleteSync(recursive: true);
  });

  test('split parts are written under app support, not the OS cache',
      () async {
    final now = DateTime.utc(2026, 11, 10, 12);
    final created = await createClipSplitWorkDirectory('postdee-clip-parts-',
        supportDirectory: () async => support, now: () => now);
    final root = '${support.path}${Platform.pathSeparator}clip-split-work';
    expect(created.parent.path, root);
    expect(created.path.split(Platform.pathSeparator).last,
        startsWith('postdee-clip-parts-'));
    expect(created.existsSync(), isTrue);
    expect(created.listSync(), isEmpty);
  });

  test('stale leftovers from an interrupted split are removed; recent and '
      'unrelated folders stay', () async {
    final now = DateTime.now();
    final root = Directory('${support.path}${Platform.pathSeparator}clip-split-work')
      ..createSync(recursive: true);
    Directory child(String name, Duration age) {
      final directory = Directory('${root.path}${Platform.pathSeparator}$name')
        ..createSync();
      final file = File('${directory.path}${Platform.pathSeparator}part_0000.mp4')
        ..writeAsBytesSync([1, 2, 3]);
      final stamp = now.subtract(age);
      file.setLastModifiedSync(stamp);
      return directory;
    }

    final stale = child('postdee-clip-parts-old', const Duration(hours: 7));
    final recent = child('postdee-clip-parts-new', const Duration(minutes: 5));
    final unrelated = child('keep-me', const Duration(days: 3));

    final created = await createClipSplitWorkDirectory('postdee-clip-parts-',
        supportDirectory: () async => support, now: () => now);

    expect(stale.existsSync(), isFalse);
    expect(recent.existsSync(), isTrue);
    expect(unrelated.existsSync(), isTrue);
    expect(created.existsSync(), isTrue);
  });

  test('a folder this app run made is never removed, however old: create '
      'post may still use its part as the clip', () async {
    final made = DateTime.now();
    final inUse = await createClipSplitWorkDirectory('postdee-clip-parts-',
        supportDirectory: () async => support, now: () => made);
    final part = File('${inUse.path}${Platform.pathSeparator}part_0000.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    part.setLastModifiedSync(made.subtract(const Duration(hours: 7)));

    // Create post left open for hours, then a second split.
    final later = made.add(const Duration(hours: 8));
    final next = await createClipSplitWorkDirectory('postdee-clip-parts-',
        supportDirectory: () async => support, now: () => later);

    expect(part.existsSync(), isTrue);
    expect(inUse.existsSync(), isTrue);
    expect(next.existsSync(), isTrue);
  });
}
