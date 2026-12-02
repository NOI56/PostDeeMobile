import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/calendar/calendar_legacy_cover_frame.dart';
import 'package:postdee_mobile/features/shared/post_thumbnail_maker.dart';
import 'package:postdee_mobile/features/shared/post_thumbnail_store.dart';

import 'support/post_thumbnail_fakes.dart';

Uint8List _bytes(int seed) => Uint8List.fromList([seed, seed + 1, seed + 2]);

void main() {
  group('PostThumbnailKeys', () {
    test('a cover image wins over the clip frame', () {
      expect(
        PostThumbnailKeys.forPost(
            videoS3Key: 'v/1.mp4',
            coverImageS3Key: 'c/1.jpg',
            frameTimeMs: 900),
        'cover:c/1.jpg',
      );
    });

    test('a clip without a chosen frame uses the automatic still', () {
      expect(PostThumbnailKeys.forPost(videoS3Key: 'v/1.mp4'),
          'video:v/1.mp4@auto');
      expect(
          PostThumbnailKeys.forPost(
              videoS3Key: 'v/1.mp4', coverImageS3Key: ' ', frameTimeMs: 2500),
          'video:v/1.mp4@2500');
    });

    test('a post without a clip has no still', () {
      expect(PostThumbnailKeys.forPost(videoS3Key: '  '), isNull);
    });
  });

  group('PostThumbnailStore', () {
    test('stays off until enabled and never makes a still', () async {
      final maker = FakePostThumbnailMaker();
      final store = PostThumbnailStore(
        storage: MemoryPostThumbnailStorage(),
        maker: maker,
        currentOwner: () => 'owner-a',
      );
      var made = 0;
      expect(store.isEnabled, isFalse);
      expect(store.peek('k'), isNull);
      expect(await store.read('k'), isNull);
      expect(await store.obtain('k', () async => _bytes(made++)), isNull);
      store.rememberSentPost(
          video: File('clip.mp4'), videoS3Key: 'v/1.mp4', frameTimeMs: 10);
      await Future<void>.delayed(Duration.zero);
      expect(made, 0);
      expect(maker.local, isEmpty);
    });

    test('makes a still once, then serves it from memory', () async {
      final storage = MemoryPostThumbnailStorage();
      final store = enabledThumbnailStore(storage: storage);
      var made = 0;
      final first = await store.obtain('k', () async {
        made++;
        return _bytes(1);
      });
      expect(first, _bytes(1));
      expect(storage.writes, 1);
      expect(identical(store.peek('k'), first), isTrue);
      final again = await store.obtain('k', () async {
        made++;
        return _bytes(9);
      });
      expect(identical(again, first), isTrue);
      expect(made, 1);
    });

    test('callers asking at once share one make', () async {
      final store = enabledThumbnailStore();
      final gate = Completer<void>();
      var made = 0;
      Future<Uint8List?> make() async {
        made++;
        await gate.future;
        return _bytes(3);
      }

      final a = store.obtain('k', make);
      final b = store.obtain('k', make);
      gate.complete();
      expect(await a, _bytes(3));
      expect(await b, _bytes(3));
      expect(made, 1);
    });

    test('a failed make is not retried, a cancelled one is', () async {
      final store = enabledThumbnailStore();
      var made = 0;
      expect(
          await store.obtain('cut', () async {
            made++;
            return null;
          }, isCurrent: () => false),
          isNull);
      expect(
          await store.obtain('cut', () async {
            made++;
            return _bytes(4);
          }),
          _bytes(4));
      expect(made, 2);

      expect(
          await store.obtain('bad', () async {
            made++;
            return null;
          }),
          isNull);
      expect(
          await store.obtain('bad', () async {
            made++;
            return _bytes(5);
          }),
          isNull);
      expect(made, 3);
    });

    test('each account sees only its own stills', () async {
      final storage = MemoryPostThumbnailStorage();
      var owner = 'owner-a';
      final store = PostThumbnailStore(
        storage: storage,
        maker: FakePostThumbnailMaker(),
        currentOwner: () => owner,
        enabled: true,
      );
      await store.obtain('k', () async => _bytes(6));
      owner = 'owner-b';
      expect(store.peek('k'), isNull);
      expect(await store.read('k'), isNull);
      owner = 'owner-a';
      expect(await store.read('k'), _bytes(6));
    });

    test('signed out: nothing is read, made or kept', () async {
      final store = PostThumbnailStore(
        storage: MemoryPostThumbnailStorage(),
        maker: FakePostThumbnailMaker(),
        currentOwner: () => null,
        enabled: true,
      );
      var made = 0;
      expect(await store.obtain('k', () async => _bytes(made++)), isNull);
      expect(made, 0);
    });

    test('a still made after the account changed is dropped', () async {
      final storage = MemoryPostThumbnailStorage();
      var owner = 'owner-a';
      final store = PostThumbnailStore(
        storage: storage,
        maker: FakePostThumbnailMaker(),
        currentOwner: () => owner,
        enabled: true,
      );
      final pending = store.obtain('k', () async {
        owner = 'owner-b';
        return _bytes(7);
      });
      expect(await pending, isNull);
      expect(storage.files, isEmpty);
    });

    test('a sent post keeps its still from the clip on the phone', () async {
      final maker = FakePostThumbnailMaker();
      final storage = MemoryPostThumbnailStorage();
      final store = enabledThumbnailStore(storage: storage, maker: maker);
      store.rememberSentPost(
        video: File('clip.mp4'),
        videoS3Key: 'v/1.mp4',
        coverImageS3Key: 'c/1.jpg',
        frameTimeMs: 1500,
      );
      store.rememberSentPost(video: File('other.mp4'), videoS3Key: 'v/2.mp4');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(maker.local, [('clip.mp4', 1500), ('other.mp4', null)]);
      expect(store.peek('cover:c/1.jpg'), tinyStill);
      expect(store.peek('video:v/2.mp4@auto'), tinyStill);
      expect(storage.writes, 2);
    });

    test('a trimmed part takes its still from the whole clip at its offset',
        () async {
      final maker = FakePostThumbnailMaker();
      final store = enabledThumbnailStore(maker: maker);
      store.rememberSentPost(
        video: File('clip.mp4'),
        videoS3Key: 'v/part.mp4',
        frameTimeMs: 10000,
        videoFrameTimeMs: 40000,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(maker.local, [('clip.mp4', 40000)]);
      // The post's own key keeps the part's frame time.
      expect(store.peek('video:v/part.mp4@10000'), tinyStill);
    });

    test('a sent post whose phone copy is gone can still get its still later',
        () async {
      final maker = FakePostThumbnailMaker()..result = null;
      final store = enabledThumbnailStore(maker: maker);
      store.rememberSentPost(video: File('gone.mp4'), videoS3Key: 'v/3.mp4');
      // Let the capture from the phone finish before asking again.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(maker.local, hasLength(1));
      expect(
          await store.obtain('video:v/3.mp4@auto', () async => _bytes(8)),
          _bytes(8));
    });

    test('account deletion removes that account only', () async {
      final storage = MemoryPostThumbnailStorage();
      var owner = 'owner-a';
      final store = PostThumbnailStore(
        storage: storage,
        maker: FakePostThumbnailMaker(),
        currentOwner: () => owner,
        enabled: true,
      );
      await store.obtain('k', () async => _bytes(1));
      owner = 'owner-b';
      await store.obtain('k', () async => _bytes(2));
      await store.clearForDeletedAccount('owner-a');
      expect(storage.files.keys, ['owner-b|k']);
      owner = 'owner-a';
      expect(store.peek('k'), isNull);
    });

    test('limits how many stills are made at the same time', () async {
      final store = enabledThumbnailStore();
      final gates = [for (var i = 0; i < 3; i++) Completer<void>()];
      var running = 0;
      var most = 0;
      final results = [
        for (var i = 0; i < 3; i++)
          store.obtain('k$i', () async {
            running++;
            if (running > most) most = running;
            await gates[i].future;
            running--;
            return _bytes(i);
          }),
      ];
      await Future<void>.delayed(Duration.zero);
      expect(most, 2);
      for (final gate in gates) {
        gate.complete();
        await Future<void>.delayed(Duration.zero);
      }
      await Future.wait(results);
      expect(most, 2);
    });
  });

  group('FilePostThumbnailStorage', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('post-thumbnails-test-');
    });

    tearDown(() async {
      // On Windows a scanner can still hold a just-written still open, so
      // the folder briefly refuses deletion during a busy full suite.
      for (var attempt = 1;; attempt++) {
        try {
          if (await root.exists()) await root.delete(recursive: true);
          return;
        } on FileSystemException {
          if (attempt == 20) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
    });

    test('a saved still survives a restart, under hashed names', () async {
      final first = FilePostThumbnailStorage(rootDirectory: () async => root);
      await first.write('uid-123', 'video:users/uid-123/a.mp4@auto', _bytes(1));
      final again = FilePostThumbnailStorage(rootDirectory: () async => root);
      expect(await again.read('uid-123', 'video:users/uid-123/a.mp4@auto'),
          _bytes(1));
      expect(await again.read('uid-456', 'video:users/uid-123/a.mp4@auto'),
          isNull);
      final names = await root
          .list(recursive: true)
          .map((entity) => entity.path.substring(root.path.length))
          .toList();
      expect(names.where((name) => name.contains('uid-123')), isEmpty);
      expect(names.where((name) => name.contains('.part')), isEmpty);
    });

    test('prunes to the limit every 20 saves, keeping the most recently shown',
        () async {
      final storage = FilePostThumbnailStorage(
          rootDirectory: () async => root, maxFilesPerOwner: 2);
      // Save 1 checks the limit too; saves 2-19 only add files.
      await storage.write('o', 'shown', _bytes(1));
      for (var i = 2; i < 20; i++) {
        await storage.write('o', 'other$i', _bytes(i));
      }
      final ownerDir = (await root.list().toList()).single as Directory;
      expect(await ownerDir.list().length, 19);
      for (final file in await ownerDir.list().cast<File>().toList()) {
        await file.setLastModified(DateTime(2026, 1, 1));
      }
      // Showing a still marks it as recently used.
      await storage.read('o', 'shown');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await storage.write('o', 'last', _bytes(20));
      expect(await ownerDir.list().length, 2);
      expect(await storage.read('o', 'shown'), _bytes(1));
      expect(await storage.read('o', 'last'), _bytes(20));
      expect(await storage.read('o', 'other2'), isNull);
    });

    test('rejects empty and oversized stills', () async {
      final storage = FilePostThumbnailStorage(rootDirectory: () async => root);
      await storage.write('o', 'empty', Uint8List(0));
      await storage.write(
          'o', 'big', Uint8List(FilePostThumbnailStorage.maxBytes + 1));
      expect(await storage.read('o', 'empty'), isNull);
      expect(await storage.read('o', 'big'), isNull);
    });

    test('clearing an account removes its folder only', () async {
      final storage = FilePostThumbnailStorage(rootDirectory: () async => root);
      await storage.write('a', 'k', _bytes(1));
      await storage.write('b', 'k', _bytes(2));
      await storage.clearOwner('a');
      expect(await storage.read('a', 'k'), isNull);
      expect(await storage.read('b', 'k'), _bytes(2));
      await storage.clearOwner('missing');
    });
  });

  group('FfmpegPostThumbnailMaker', () {
    test('an automatic still tries 1 s, then the first frame', () async {
      final asked = <int>[];
      final maker = FfmpegPostThumbnailMaker(
        frames: _FakeFrames((time) async {
          asked.add(time);
          return time == 0 ? _bytes(0) : null;
        }),
      );
      expect(await maker.fromLocalVideo(File('short.mp4')), _bytes(0));
      expect(asked, [1000, 0]);
      asked.clear();
      expect(
          await maker.fromRemote(Uri.parse('https://cdn.test/c.jpg'),
              frameTimeMs: 0),
          _bytes(0));
      expect(asked, [0]);
    });
  });
}

class _FakeFrames extends Fake implements FfmpegCalendarLegacyCoverFrame {
  _FakeFrames(this.read);

  final Future<Uint8List?> Function(int time) read;

  @override
  Future<Uint8List?> call(Uri videoUrl,
          {int frameTimeMs = 0, bool Function()? isCurrent}) =>
      read(frameTimeMs);

  @override
  Future<Uint8List?> fromFile(File video,
          {int frameTimeMs = 0, bool Function()? isCurrent}) =>
      read(frameTimeMs);
}
