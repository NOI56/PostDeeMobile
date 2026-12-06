import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_media_identity.dart';

void main() {
  test('identity follows bytes and watermark rather than paths or upload keys',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('postdee-identity-');
    addTearDown(() => directory.delete(recursive: true));
    final video = File('${directory.path}/first.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    final same = File('${directory.path}/reupload.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    final changed = File('${directory.path}/changed.mp4')
      ..writeAsBytesSync([3, 2, 1]);
    final cover = File('${directory.path}/cover.jpg')..writeAsBytesSync([4, 5]);
    final first = await publishMediaContentFingerprint(
        videoFile: video, watermarkEnabled: true, coverImageFile: cover);
    expect(
        await publishMediaContentFingerprint(
            videoFile: same, watermarkEnabled: true, coverImageFile: cover),
        first);
    expect(
        await publishMediaContentFingerprint(
            videoFile: changed, watermarkEnabled: true, coverImageFile: cover),
        isNot(first));
    expect(
        await publishMediaContentFingerprint(
            videoFile: same, watermarkEnabled: false, coverImageFile: cover),
        isNot(first));
    cover.writeAsBytesSync([5, 4]);
    expect(
        await publishMediaContentFingerprint(
            videoFile: same, watermarkEnabled: true, coverImageFile: cover),
        isNot(first));
  });

  group('platform file digest', () {
    late Directory directory;
    late File video;
    setUp(() {
      directory = Directory.systemTemp.createTempSync('postdee-digest-');
      video = File('${directory.path}/clip.mp4')
        ..writeAsBytesSync(List.generate(5000, (index) => index % 251));
    });
    tearDown(() {
      publishFileSha256Reader = null;
      directory.deleteSync(recursive: true);
    });

    test('a valid platform digest gives the same fingerprint as Dart',
        () async {
      publishFileSha256Reader = null;
      final dart = await publishFileSha256(video);
      final viaDart = await publishMediaContentFingerprint(
          videoFile: video, watermarkEnabled: false);
      final paths = <String>[];
      publishFileSha256Reader = (path) async {
        paths.add(path);
        return dart;
      };
      expect(
          await publishMediaContentFingerprint(
              videoFile: video, watermarkEnabled: false),
          viaDart);
      expect(paths, [video.absolute.path]);
    });

    test('a missing, failing or malformed platform digest falls back to Dart',
        () async {
      publishFileSha256Reader = null;
      final dart = await publishFileSha256(video);
      for (final reader in <FileSha256Reader>[
        (_) async => null,
        (_) async => throw StateError('native failure'),
        (_) async => 'not-a-digest',
        (_) async => dart.toUpperCase(),
      ]) {
        publishFileSha256Reader = reader;
        expect(await publishFileSha256(video), dart);
      }
    });

    test('a cancellable digest that is never stopped gives the same value',
        () async {
      publishFileSha256Reader = null;
      final large = File('${directory.path}/large.mp4')
        ..writeAsBytesSync(List.generate(3 * 1024 * 1024 + 7, (i) => i % 253));
      expect(await publishFileSha256(large, isCancelled: () => false),
          await publishFileSha256(large));
      expect(
          await publishMediaContentFingerprint(
              videoFile: large,
              watermarkEnabled: false,
              isCancelled: () => false),
          await publishMediaContentFingerprint(
              videoFile: large, watermarkEnabled: false));
    });

    test('a stopped Dart digest stops reading and lets go of the file',
        () async {
      publishFileSha256Reader = null;
      final large = File('${directory.path}/large.mp4')
        ..writeAsBytesSync(List.filled(3 * 1024 * 1024, 9));
      var checks = 0;
      await expectLater(
          publishFileSha256(large, isCancelled: () => ++checks > 1),
          throwsA(isA<PublishDraftSaveCancelledException>()));
      // Windows cannot delete a file that is still open.
      large.deleteSync();
      expect(large.existsSync(), isFalse);
    });

    test('a stopped digest does not wait for a platform digest that hangs',
        () async {
      final started = Completer<void>();
      publishFileSha256Reader = (_) {
        started.complete();
        return Completer<String?>().future;
      };
      var stop = false;
      final digest = publishFileSha256(video, isCancelled: () => stop);
      await started.future;
      stop = true;
      await expectLater(
          digest.timeout(const Duration(seconds: 2)),
          throwsA(isA<PublishDraftSaveCancelledException>()));
    });
  });

  test('Android and iOS both answer the file digest channel', () async {
    final android = await File(
            'android/app/src/main/kotlin/com/postdee/postdee_mobile/FileDigest.kt')
        .readAsString();
    final ios = await File('ios/Runner/AppDelegate.swift').readAsString();
    for (final source in [android, ios]) {
      expect(source, contains('"com.postdee.postdee_mobile/file_digest"'));
      expect(source, contains('"sha256"'));
      // Same error codes, so Flutter's fallback sees the same answers.
      expect(source, contains('"bad_args"'));
      expect(source, contains('"digest_failed"'));
    }
    expect(ios, contains('import CryptoKit'));
    expect(ios, contains('FileDigest.register(with: registrar)'));
    // Lowercase hex, the form publishFileSha256 accepts.
    expect(ios, contains('String(format: "%02x", \$0)'));
  });
}
