import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_session.dart';

/// Where one account's profile picture is kept. The picture never leaves the
/// device (owner decision 2026-12-12): a file in the app's own storage on a
/// phone, the browser's storage on the website.
abstract interface class ProfilePhotoStorage {
  Future<Uint8List?> read(String owner);

  Future<void> write(String owner, Uint8List bytes);

  Future<void> delete(String owner);
}

/// The largest picture kept: the crop makes a 512 x 512 PNG of at most
/// 512 KB, so anything larger is not one of ours.
const profilePhotoMaxBytes = 512 * 1024;

String _ownerHash(String owner) =>
    sha256.convert(utf8.encode(owner)).toString().substring(0, 32);

/// One PNG per account under the app's support folder, named by a hash of
/// the account id so the id itself is not in a file name.
class FileProfilePhotoStorage implements ProfilePhotoStorage {
  FileProfilePhotoStorage({Future<Directory> Function()? rootDirectory})
      : _rootDirectory = rootDirectory ?? _defaultRoot;

  final Future<Directory> Function() _rootDirectory;

  static Future<Directory> _defaultRoot() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}profile_photo');
  }

  Future<File> _file(String owner) async {
    final root = await _rootDirectory();
    return File(
        '${root.path}${Platform.pathSeparator}${_ownerHash(owner)}.png');
  }

  @override
  Future<Uint8List?> read(String owner) async {
    try {
      final file = await _file(owner);
      if (!await file.exists()) return null;
      final length = await file.length();
      if (length < 1 || length > profilePhotoMaxBytes) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String owner, Uint8List bytes) async {
    final file = await _file(owner);
    await file.parent.create(recursive: true);
    // Write beside it first so a failed write never leaves half a picture.
    final partial = File('${file.path}.partial');
    await partial.writeAsBytes(bytes, flush: true);
    await partial.rename(file.path);
  }

  @override
  Future<void> delete(String owner) async {
    final file = await _file(owner);
    if (await file.exists()) await file.delete();
  }
}

/// The website has no app folder: the picture is kept, base64-encoded, in
/// the browser's storage for this site.
class PreferencesProfilePhotoStorage implements ProfilePhotoStorage {
  const PreferencesProfilePhotoStorage({SharedPreferences? preferences})
      : _preferences = preferences;

  final SharedPreferences? _preferences;

  static String _key(String owner) =>
      'postdee.profile.photo.${_ownerHash(owner)}';

  Future<SharedPreferences> get _active async =>
      _preferences ?? SharedPreferences.getInstance();

  @override
  Future<Uint8List?> read(String owner) async {
    try {
      final raw = (await _active).getString(_key(owner));
      if (raw == null || raw.isEmpty) return null;
      final bytes = base64Decode(raw);
      if (bytes.isEmpty || bytes.length > profilePhotoMaxBytes) return null;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String owner, Uint8List bytes) async {
    final saved =
        await (await _active).setString(_key(owner), base64Encode(bytes));
    if (!saved) throw StateError('The browser did not keep the picture.');
  }

  @override
  Future<void> delete(String owner) async {
    await (await _active).remove(_key(owner));
  }
}

/// The signed-in account's profile picture (owner request 2026-12-12): set
/// on "แก้ไขโปรไฟล์", shown by the Account and Home avatars and by the cover
/// picker's profile preview, which change at once when it changes. Kept
/// only on this device, per account.
///
/// The app's [instance] reads and writes nothing until the app turns it on
/// at startup ([enable]), like the post thumbnail store: widget tests leave
/// it off, so a screen or an account deletion never waits on real files.
class ProfilePhotoStore extends ChangeNotifier {
  ProfilePhotoStore({
    ProfilePhotoStorage? storage,
    PostDeeAuthSessionStore? sessions,
    bool enabled = true,
  })  : _storage = storage ??
            (kIsWeb
                ? const PreferencesProfilePhotoStorage()
                : FileProfilePhotoStorage()),
        _sessions = sessions ?? PostDeeAuthSessionStore.instance,
        _enabled = enabled {
    // Another account signing in shows that account's picture.
    _sessions.addListener(notifyListeners);
  }

  static final ProfilePhotoStore instance = ProfilePhotoStore(enabled: false);

  final ProfilePhotoStorage _storage;
  final PostDeeAuthSessionStore _sessions;
  bool _enabled;

  bool get isEnabled => _enabled;

  /// Turns the store on; the app does this once at startup.
  void enable() {
    if (_enabled) return;
    _enabled = true;
    notifyListeners();
  }
  final _photos = <String, Uint8List?>{};
  final _loading = <String, Future<void>>{};

  String? get _owner {
    if (!_enabled) return null;
    final session = _sessions.session;
    return session.isSignedIn ? session.stableUserId : null;
  }

  /// The signed-in account's picture, or null while none is set or it is
  /// still being read. Reading starts on first ask; listeners hear when it
  /// arrives.
  Uint8List? get photo {
    final owner = _owner;
    if (owner == null) return null;
    if (!_photos.containsKey(owner)) unawaited(_load(owner));
    return _photos[owner];
  }

  /// Reads the signed-in account's picture now.
  Future<Uint8List?> load() async {
    final owner = _owner;
    if (owner == null) return null;
    await _load(owner);
    return _photos[owner];
  }

  Future<void> _load(String owner) => _loading[owner] ??= () async {
        final bytes = await _storage.read(owner);
        if (_photos.containsKey(owner)) return;
        _photos[owner] = bytes;
        if (bytes != null) notifyListeners();
      }();

  /// Keeps [bytes] (a PNG from the crop) as the signed-in account's
  /// picture. Throws when it cannot be kept; the old picture stays then.
  Future<void> save(Uint8List bytes) async {
    final owner = _owner;
    if (owner == null) {
      throw StateError('No account is signed in, or the store is off.');
    }
    if (bytes.isEmpty || bytes.length > profilePhotoMaxBytes) {
      throw const FormatException('The picture is too large.');
    }
    await _storage.write(owner, bytes);
    // Kept for the account it was chosen for, even if another account
    // signed in meanwhile; [photo] shows only the signed-in one's.
    _photos[owner] = bytes;
    notifyListeners();
  }

  /// Removes the signed-in account's picture.
  Future<void> remove() async {
    final owner = _owner;
    if (owner == null) return;
    await _storage.delete(owner);
    _photos[owner] = null;
    notifyListeners();
  }

  /// Removes [owner]'s picture after the account was deleted. A store that
  /// was never turned on kept nothing, so it has nothing to do.
  Future<void> clearForDeletedAccount(String owner) async {
    final id = owner.trim();
    if (!_enabled || id.isEmpty) return;
    await _storage.delete(id);
    _photos.remove(id);
    _loading.remove(id)?.ignore();
    notifyListeners();
  }
}
