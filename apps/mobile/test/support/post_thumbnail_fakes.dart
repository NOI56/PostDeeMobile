import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:postdee_mobile/features/shared/post_thumbnail_maker.dart';
import 'package:postdee_mobile/features/shared/post_thumbnail_store.dart';

/// A 1x1 PNG, so widget tests decode a real image.
final Uint8List tinyStill = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Stills kept in a map instead of files, for widget tests.
class MemoryPostThumbnailStorage implements PostThumbnailStorage {
  final files = <String, Uint8List>{};
  var reads = 0;
  var writes = 0;

  @override
  Future<Uint8List?> read(String owner, String key) async {
    reads++;
    return files['$owner|$key'];
  }

  @override
  Future<void> write(String owner, String key, Uint8List bytes) async {
    writes++;
    files['$owner|$key'] = bytes;
  }

  @override
  Future<void> clearOwner(String owner) async =>
      files.removeWhere((id, _) => id.startsWith('$owner|'));
}

/// Records what it was asked to make. A [gate] holds the answer back.
class FakePostThumbnailMaker implements PostThumbnailMaker {
  FakePostThumbnailMaker({Uint8List? result, this.gate})
      : result = result ?? tinyStill;

  Uint8List? result;
  Completer<void>? gate;
  final remote = <(Uri, int?)>[];
  final local = <(String, int?)>[];

  @override
  Future<Uint8List?> fromRemote(
    Uri source, {
    int? frameTimeMs,
    bool Function()? isCurrent,
  }) async {
    remote.add((source, frameTimeMs));
    await gate?.future;
    return result;
  }

  @override
  Future<Uint8List?> fromLocalVideo(File video, {int? frameTimeMs}) async {
    local.add((video.path, frameTimeMs));
    await gate?.future;
    return result;
  }
}

PostThumbnailStore enabledThumbnailStore({
  PostThumbnailStorage? storage,
  PostThumbnailMaker? maker,
  String owner = 'owner-a',
}) =>
    PostThumbnailStore(
      storage: storage ?? MemoryPostThumbnailStorage(),
      maker: maker ?? FakePostThumbnailMaker(),
      currentOwner: () => owner,
      enabled: true,
    );
