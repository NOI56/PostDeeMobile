import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/auth/auth_session.dart';
import 'post_thumbnail_maker.dart';

/// Names of saved stills. Every screen that shows the same post asks for the
/// same name, so a still made once is shown on Home, Post details and the
/// Calendar alike.
abstract final class PostThumbnailKeys {
  /// A post's still: its cover image when it has one, otherwise its clip at
  /// the chosen frame (or the automatic one). Null without a clip.
  static String? forPost({
    required String videoS3Key,
    String? coverImageS3Key,
    int? frameTimeMs,
  }) {
    final cover = coverImageS3Key?.trim() ?? '';
    if (cover.isNotEmpty) return 'cover:$cover';
    final video = videoS3Key.trim();
    if (video.isEmpty) return null;
    return 'video:$video@${frameTimeMs ?? 'auto'}';
  }

  /// A draft's still from its video file on this phone. The file's size and
  /// change time are part of the name, so an edited clip gets a new still.
  static String forLocalVideo({
    required String path,
    required int length,
    required int modifiedMs,
  }) =>
      'local:$length:$modifiedMs:$path';
}

/// Where the stills are kept, one folder per account.
abstract interface class PostThumbnailStorage {
  Future<Uint8List?> read(String owner, String key);
  Future<void> write(String owner, String key, Uint8List bytes);

  /// Removes every still of [owner]. Errors reach the caller.
  Future<void> clearOwner(String owner);
}

/// Stills as JPEG files in the app's private support folder. Names are
/// hashes, so neither the account nor the storage key shows on disk. Each
/// account keeps at most [maxFilesPerOwner] stills; the least recently
/// shown go first.
class FilePostThumbnailStorage implements PostThumbnailStorage {
  FilePostThumbnailStorage({
    Future<Directory> Function()? rootDirectory,
    this.maxFilesPerOwner = 400,
  }) : _rootDirectory = rootDirectory ?? _defaultRoot;

  static const maxBytes = 512 * 1024;

  final Future<Directory> Function() _rootDirectory;
  final int maxFilesPerOwner;
  final _writesByOwner = <String, int>{};

  static Future<Directory> _defaultRoot() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}post_thumbnails');
  }

  static String _hash(String value) =>
      sha256.convert(utf8.encode(value)).toString().substring(0, 32);

  Future<Directory> _ownerDirectory(String owner) async {
    final root = await _rootDirectory();
    return Directory('${root.path}${Platform.pathSeparator}${_hash(owner)}');
  }

  File _file(Directory directory, String key) =>
      File('${directory.path}${Platform.pathSeparator}${_hash(key)}.jpg');

  @override
  Future<Uint8List?> read(String owner, String key) async {
    try {
      final file = _file(await _ownerDirectory(owner), key);
      if (!await file.exists()) return null;
      final length = await file.length();
      if (length < 1 || length > maxBytes) return null;
      final bytes = await file.readAsBytes();
      // Recently shown stills are kept longest.
      unawaited(_touch(file));
      return bytes;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _touch(File file) async {
    try {
      await file.setLastModified(DateTime.now());
    } catch (_) {
      // Ordering is best effort.
    }
  }

  @override
  Future<void> write(String owner, String key, Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxBytes) return;
    try {
      final directory = await _ownerDirectory(owner);
      await directory.create(recursive: true);
      final file = _file(directory, key);
      // Written beside the final name first, so a reader never sees half.
      final partial = File('${file.path}.part');
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(file.path);
      final writes = (_writesByOwner[owner] ?? 0) + 1;
      _writesByOwner[owner] = writes;
      if (writes == 1 || writes % 20 == 0) await _prune(directory);
    } catch (_) {
      // A still that cannot be saved is made again next time.
    }
  }

  Future<void> _prune(Directory directory) async {
    final files = <File>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File && entity.path.endsWith('.jpg')) files.add(entity);
    }
    if (files.length <= maxFilesPerOwner) return;
    final dated = <(File, DateTime)>[];
    for (final file in files) {
      try {
        dated.add((file, await file.lastModified()));
      } catch (_) {
        // A file removed meanwhile needs no pruning.
      }
    }
    dated.sort((a, b) => a.$2.compareTo(b.$2));
    for (final (file, _) in dated.take(dated.length - maxFilesPerOwner)) {
      try {
        await file.delete();
      } catch (_) {
        // Tried again on a later save.
      }
    }
  }

  @override
  Future<void> clearOwner(String owner) async {
    _writesByOwner.remove(owner);
    final directory = await _ownerDirectory(owner);
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}

/// Sends a post's still to PostDee as its own small upload and answers its
/// storage key, or null when it was not sent.
typedef PostThumbnailUploader = Future<String?> Function(Uint8List jpeg);

/// Small stills of posts and drafts kept on this phone, so a tile shows its
/// picture at once instead of loading the clip again every time.
///
/// A still is made once per post (when it is sent from this phone, from the
/// clip still on the phone; otherwise the first time it is shown) and then
/// read from the phone, even after the app restarts. Stills belong to the
/// signed-in account and are removed when the account is deleted.
///
/// With an uploader (see [enable]), a sent post's still is also uploaded to
/// PostDee and its key goes with the post (see [serverThumbnailKeyFor]), so
/// the post keeps a small picture on every phone after the server deletes
/// its clip and cover.
///
/// The store stays off until [enable] is called at app start, so widget
/// tests that do not opt in keep the screens' earlier behaviour.
class PostThumbnailStore {
  PostThumbnailStore({
    PostThumbnailStorage? storage,
    PostThumbnailMaker? maker,
    String? Function()? currentOwner,
    bool enabled = false,
    PostThumbnailUploader? uploader,
    this.memoryEntries = 120,
    this.maxConcurrentMakes = 2,
  })  : storage = storage ?? FilePostThumbnailStorage(),
        maker = maker ?? const FfmpegPostThumbnailMaker(),
        _currentOwner = currentOwner ?? _sessionOwner,
        _enabled = enabled,
        _uploader = uploader;

  /// The largest still the server accepts as a post thumbnail.
  static const maxServerBytes = 256 * 1024;

  /// The app's store. Tests may swap it and must restore it afterwards.
  static PostThumbnailStore instance = PostThumbnailStore();

  static String? _sessionOwner() =>
      PostDeeAuthSessionStore.instance.session.stableUserId;

  final PostThumbnailStorage storage;
  final PostThumbnailMaker maker;
  final String? Function() _currentOwner;

  /// Stills kept in memory, so a tile that comes back draws in its first
  /// frame from the same bytes (and the same decoded image).
  final int memoryEntries;
  final int maxConcurrentMakes;

  bool _enabled;
  PostThumbnailUploader? _uploader;
  // ignore: prefer_collection_literals
  final _memory = LinkedHashMap<String, Uint8List>();
  final _inFlight = <String, Future<Uint8List?>>{};
  final _failed = <String>{};
  final _waiting = Queue<Completer<void>>();
  // Server keys of sent stills, by owner and still: one upload serves every
  // post of the same clip (one post per channel) and later retries.
  final _serverKeys = <String, Future<String?>>{};
  int _running = 0;

  bool get isEnabled => _enabled;

  /// Turns the store on. With [uploadToServer], sent posts also get their
  /// still uploaded as the post's server thumbnail.
  void enable({PostThumbnailUploader? uploadToServer}) {
    _enabled = true;
    if (uploadToServer != null) _uploader = uploadToServer;
  }

  String? get _owner {
    if (!_enabled) return null;
    try {
      final owner = _currentOwner()?.trim();
      return owner == null || owner.isEmpty ? null : owner;
    } catch (_) {
      return null;
    }
  }

  static String _id(String owner, String key) => '$owner\n$key';

  Uint8List? _remember(String owner, String key, Uint8List bytes) {
    final id = _id(owner, key);
    final existing = _memory.remove(id);
    final kept = existing ?? bytes;
    _memory[id] = kept;
    while (_memory.length > memoryEntries) {
      _memory.remove(_memory.keys.first);
    }
    return kept;
  }

  /// The still for [key] if it is in memory now, without waiting.
  Uint8List? peek(String key) {
    final owner = _owner;
    if (owner == null) return null;
    final id = _id(owner, key);
    final bytes = _memory.remove(id);
    if (bytes != null) _memory[id] = bytes;
    return bytes;
  }

  /// The saved still for [key], from memory or the phone. Never makes one.
  Future<Uint8List?> read(String key) async {
    final owner = _owner;
    if (owner == null) return null;
    return _read(owner, key);
  }

  Future<Uint8List?> _read(String owner, String key) async {
    final remembered = peek(key);
    if (remembered != null && _owner == owner) return remembered;
    final bytes = await storage.read(owner, key);
    if (bytes == null || bytes.isEmpty || _owner != owner) return null;
    return _remember(owner, key, bytes);
  }

  /// The saved still for [key], or a new one from [make], which is then
  /// kept. Callers asking for the same still at once share one [make]. A
  /// [make] that fails while [isCurrent] still holds is not tried again
  /// until the app restarts; one cut short by its caller is, and so is any
  /// failure when [rememberFailure] is false.
  Future<Uint8List?> obtain(
    String key,
    Future<Uint8List?> Function() make, {
    bool Function()? isCurrent,
    bool rememberFailure = true,
  }) {
    final owner = _owner;
    if (owner == null) return Future.value();
    final id = _id(owner, key);
    final running = _inFlight[id];
    if (running != null) return running;
    final future =
        _obtain(owner, key, id, make, isCurrent, rememberFailure);
    _inFlight[id] = future;
    unawaited(future.whenComplete(() {
      if (identical(_inFlight[id], future)) _inFlight.remove(id);
    }));
    return future;
  }

  Future<Uint8List?> _obtain(
    String owner,
    String key,
    String id,
    Future<Uint8List?> Function() make,
    bool Function()? isCurrent,
    bool rememberFailure,
  ) async {
    try {
      final saved = await _read(owner, key);
      if (saved != null) return saved;
      if (_failed.contains(id) || _owner != owner) return null;
      final bytes = await _limited(make);
      if (bytes == null ||
          bytes.isEmpty ||
          bytes.length > FilePostThumbnailStorage.maxBytes) {
        if (rememberFailure && _stillWanted(isCurrent)) _failed.add(id);
        return null;
      }
      // A still made for an account that has since signed out is dropped.
      if (_owner != owner) return null;
      final kept = _remember(owner, key, bytes);
      await storage.write(owner, key, bytes);
      return kept;
    } catch (_) {
      return null;
    }
  }

  static bool _stillWanted(bool Function()? isCurrent) {
    try {
      return isCurrent?.call() ?? true;
    } catch (_) {
      return false;
    }
  }

  Future<T> _limited<T>(Future<T> Function() task) async {
    while (_running >= maxConcurrentMakes) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    _running++;
    try {
      return await task();
    } finally {
      _running--;
      if (_waiting.isNotEmpty) _waiting.removeFirst().complete();
    }
  }

  /// Makes and keeps a sent post's still from its clip on this phone, so
  /// its tile never downloads the clip for a picture. Runs in the
  /// background; a failure only means the still is made later from the
  /// uploaded clip. With an uploader, the still is then uploaded as the
  /// post's server thumbnail while the post is being prepared.
  ///
  /// [videoFrameTimeMs] is the frame of [video] to use when it differs from
  /// the post's own [frameTimeMs]: a trimmed part's still comes from the
  /// whole clip at the part's start plus the part's cover time.
  void rememberSentPost({
    required File? video,
    required String videoS3Key,
    String? coverImageS3Key,
    int? frameTimeMs,
    int? videoFrameTimeMs,
  }) {
    final key = PostThumbnailKeys.forPost(
      videoS3Key: videoS3Key,
      coverImageS3Key: coverImageS3Key,
      frameTimeMs: frameTimeMs,
    );
    final owner = _owner;
    if (key == null || video == null || owner == null) return;
    final still = obtain(
      key,
      () => maker.fromLocalVideo(video,
          frameTimeMs: videoFrameTimeMs ?? frameTimeMs),
      // The phone's copy may already be gone; the uploaded clip can still
      // give the still later.
      rememberFailure: false,
    );
    unawaited(still);
    _startServerUpload(owner, key, still);
  }

  // Uploads [still] once per owner and still. A failed upload is forgotten,
  // so the next send of the same clip tries again.
  void _startServerUpload(
      String owner, String key, Future<Uint8List?> still) {
    final upload = _uploader;
    final id = _id(owner, key);
    if (upload == null || _serverKeys.containsKey(id)) return;
    final future = () async {
      try {
        final bytes = await still;
        if (bytes == null ||
            bytes.isEmpty ||
            bytes.length > maxServerBytes ||
            _owner != owner) {
          return null;
        }
        final storageKey = (await upload(bytes))?.trim();
        // A key uploaded for an account that has since signed out is dropped.
        if (_owner != owner || storageKey == null || storageKey.isEmpty) {
          return null;
        }
        return storageKey;
      } catch (_) {
        return null;
      }
    }();
    _serverKeys[id] = future;
    unawaited(future.then((storageKey) {
      if (storageKey == null && identical(_serverKeys[id], future)) {
        _serverKeys.remove(id);
      }
    }));
  }

  /// The server key of a sent post's still, waiting for its upload. A post
  /// sent again later (for example after a restart) uploads the still saved
  /// on the phone, if there is one. Null without an uploader, a still or a
  /// finished upload; callers bound the wait and send the post without it.
  Future<String?> serverThumbnailKeyFor({
    required String videoS3Key,
    String? coverImageS3Key,
    int? frameTimeMs,
  }) async {
    final key = PostThumbnailKeys.forPost(
      videoS3Key: videoS3Key,
      coverImageS3Key: coverImageS3Key,
      frameTimeMs: frameTimeMs,
    );
    final owner = _owner;
    if (key == null || owner == null || _uploader == null) return null;
    final id = _id(owner, key);
    if (!_serverKeys.containsKey(id)) {
      _startServerUpload(owner, key, _read(owner, key));
    }
    final pending = _serverKeys[id];
    if (pending == null) return null;
    final storageKey = await pending;
    return _owner == owner ? storageKey : null;
  }

  /// Removes every still of a deleted account, from memory and the phone.
  /// A store that was never enabled saved nothing, so it has nothing to do.
  Future<void> clearForDeletedAccount(String ownerUserId) async {
    final owner = ownerUserId.trim();
    if (!_enabled || owner.isEmpty) return;
    final prefix = '$owner\n';
    _memory.removeWhere((id, _) => id.startsWith(prefix));
    _failed.removeWhere((id) => id.startsWith(prefix));
    _serverKeys.removeWhere((id, _) => id.startsWith(prefix));
    await storage.clearOwner(owner);
  }
}
