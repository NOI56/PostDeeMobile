import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';
import 'package:postdee_mobile/features/uploader/publish_media_identity.dart';

/// A clip split's Stop must end a draft save at once: a friend's phone kept
/// "กำลังหยุด..." for close to a minute while an 11-15 minute original was
/// copied and hashed (2026-12-07).
void main() {
  late Directory root;
  late String ownerRoot;
  final digestCalls = <String>[];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('postdee-draft-cancel-');
    ownerRoot = '${root.path}${Platform.pathSeparator}store'
        '${Platform.pathSeparator}owner';
    digestCalls.clear();
    // Recorded, then Dart's digest, as on a phone whose native one declines.
    publishFileSha256Reader = (path) async {
      digestCalls.add(path);
      return null;
    };
  });

  tearDown(() async {
    publishFileSha256Reader = null;
    if (await root.exists()) await root.delete(recursive: true);
  });

  FilePublishDraftStore store() => FilePublishDraftStore(
        rootDirectory: Directory(ownerRoot),
        ownerRootBoundary: Directory('${root.path}/store'),
        ownerUserId: 'owner',
      );

  File fixture(String name, int sizeBytes, {int seed = 1}) =>
      File('${root.path}${Platform.pathSeparator}$name')
        ..writeAsBytesSync(
            List.generate(sizeBytes, (index) => (index * 7 + seed) % 251),
            flush: true);

  PublishDraftSaveRequest request(File video,
          {String id = 'draft-1',
          String caption = 'caption',
          bool moveVideoFile = false,
          bool Function()? isCancelled}) =>
      PublishDraftSaveRequest(
        id: id,
        createdAt: DateTime.utc(2026, 12, 7, 1),
        updatedAt: DateTime.utc(2026, 12, 7, 2),
        videoFile: video,
        videoName: 'clip.mp4',
        videoSizeBytes: video.lengthSync(),
        caption: caption,
        aiGuidance: '',
        watermarkEnabled: false,
        platformApiValues: const {'TIKTOK'},
        moveVideoFile: moveVideoFile,
        isCancelled: isCancelled,
      );

  Directory draftFolder(String id, [String suffix = '']) =>
      Directory('$ownerRoot${Platform.pathSeparator}$id$suffix');

  File copiedVideo(String id) => File('${draftFolder(id, '.next').path}'
      '${Platform.pathSeparator}media${Platform.pathSeparator}video.mp4');

  /// A save whose digest never answers until the save is stopped.
  Completer<void> hangDigest() {
    final started = Completer<void>();
    publishFileSha256Reader = (path) {
      digestCalls.add(path);
      if (!started.isCompleted) started.complete();
      return Completer<String?>().future;
    };
    return started;
  }

  test('a stop during the video copy keeps the stored draft as it was',
      () async {
    final drafts = store();
    final original = fixture('original.mp4', 4096);
    final saved = await drafts.saveDraft(request(original, caption: 'kept'));
    final longer = fixture('longer.mp4', 9 * 1024 * 1024, seed: 3);
    final longerBytes = longer.readAsBytesSync();
    digestCalls.clear();

    // Stops once the first chunk of the copy is written.
    bool copyStarted() {
      final copy = copiedVideo('draft-1');
      return copy.existsSync() && copy.lengthSync() > 0;
    }

    await expectLater(
        drafts.saveDraft(request(longer,
            caption: 'changed', isCancelled: copyStarted)),
        throwsA(isA<PublishDraftSaveCancelledException>()));

    expect(digestCalls, isEmpty, reason: 'stopped before hashing');
    expect(draftFolder('draft-1', '.next').existsSync(), isFalse);
    expect(draftFolder('draft-1', '.backup').existsSync(), isFalse);
    expect(longer.readAsBytesSync(), longerBytes);
    final loaded = (await drafts.loadDraft('draft-1'))!;
    expect(loaded.caption, 'kept');
    expect(loaded.mediaContentFingerprint, saved.mediaContentFingerprint);
    expect(loaded.videoSizeBytes, 4096);
    expect(File(loaded.videoPath).readAsBytesSync(),
        original.readAsBytesSync());
  });

  test('a stopped first save leaves nothing, and the ID saves later',
      () async {
    final drafts = store();
    final video = fixture('clip.mp4', 9 * 1024 * 1024);
    bool copyStarted() {
      final copy = copiedVideo('fresh');
      return copy.existsSync() && copy.lengthSync() > 0;
    }

    await expectLater(
        drafts.saveDraft(
            request(video, id: 'fresh', isCancelled: copyStarted)),
        throwsA(isA<PublishDraftSaveCancelledException>()));
    expect(draftFolder('fresh').existsSync(), isFalse);
    expect(draftFolder('fresh', '.next').existsSync(), isFalse);
    expect(await drafts.loadDraft('fresh'), isNull);
    expect(await drafts.listDrafts(), isEmpty);

    final saved = await drafts.saveDraft(request(video, id: 'fresh'));
    expect(saved.videoSizeBytes, 9 * 1024 * 1024);
    expect((await drafts.listDrafts()).single.id, 'fresh');
  });

  test('a stop while the platform digest hangs ends the save promptly',
      () async {
    final drafts = store();
    final video = fixture('clip.mp4', 4096);
    final started = hangDigest();
    var stop = false;
    final saving = drafts.saveDraft(
        request(video, id: 'hashing', isCancelled: () => stop));
    await started.future;
    expect(draftFolder('hashing', '.next').existsSync(), isTrue);
    stop = true;
    await expectLater(saving.timeout(const Duration(seconds: 2)),
        throwsA(isA<PublishDraftSaveCancelledException>()));
    expect(draftFolder('hashing', '.next').existsSync(), isFalse);
    expect(draftFolder('hashing').existsSync(), isFalse);
    expect(video.existsSync(), isTrue);

    // The store's queue is free again.
    publishFileSha256Reader = null;
    expect((await drafts.saveDraft(request(video, id: 'hashing'))).id,
        'hashing');
  });

  test('a stopped save of a moved part puts the part back', () async {
    final drafts = store();
    final part = fixture('part.mp4', 4096);
    final bytes = part.readAsBytesSync();
    final started = hangDigest();
    var stop = false;
    final saving = drafts.saveDraft(request(part,
        id: 'part', moveVideoFile: true, isCancelled: () => stop));
    await started.future;
    stop = true;
    await expectLater(saving.timeout(const Duration(seconds: 2)),
        throwsA(isA<PublishDraftSaveCancelledException>()));
    expect(draftFolder('part', '.next').existsSync(), isFalse);
    expect(draftFolder('part').existsSync(), isFalse);
    expect(part.readAsBytesSync(), bytes);
  });

  test('a save that can be stopped but is not matches a plain save',
      () async {
    final drafts = store();
    final video = fixture('clip.mp4', 9 * 1024 * 1024 + 13);
    final plain = await drafts.saveDraft(request(video, id: 'plain'));
    final stoppable = await drafts.saveDraft(
        request(video, id: 'stoppable', isCancelled: () => false));
    expect(stoppable.mediaContentFingerprint, plain.mediaContentFingerprint);
    expect(stoppable.videoSizeBytes, plain.videoSizeBytes);
    expect(File(stoppable.videoPath).readAsBytesSync(),
        File(plain.videoPath).readAsBytesSync());

    // The same with the platform digest answering, as on a phone.
    final dartDigest = await publishFileSha256(video);
    publishFileSha256Reader = (_) async => dartDigest;
    final native = await drafts.saveDraft(
        request(video, id: 'native', isCancelled: () => false));
    expect(native.mediaContentFingerprint, plain.mediaContentFingerprint);
  });
}
