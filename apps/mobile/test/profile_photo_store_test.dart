import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/features/profile/profile_photo_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Owner, 2026-12-12: members set their own profile picture, kept only on the
// device, per account; the cover preview and avatars follow it at once.

class _MemoryStorage implements ProfilePhotoStorage {
  final pictures = <String, Uint8List>{};
  var reads = 0;
  Object? failWrite;

  @override
  Future<Uint8List?> read(String owner) async {
    reads++;
    return pictures[owner];
  }

  @override
  Future<void> write(String owner, Uint8List bytes) async {
    if (failWrite != null) throw failWrite!;
    pictures[owner] = bytes;
  }

  @override
  Future<void> delete(String owner) async => pictures.remove(owner);
}

AuthSession _account(String id) =>
    AuthSession.authenticated(userId: id, idToken: 'token-$id');

void main() {
  final png = Uint8List.fromList([137, 80, 78, 71, 1, 2, 3]);
  final other = Uint8List.fromList([137, 80, 78, 71, 9, 9]);

  test('each account keeps its own picture', () async {
    final storage = _MemoryStorage();
    final sessions = PostDeeAuthSessionStore(initialSession: _account('a'));
    final store = ProfilePhotoStore(storage: storage, sessions: sessions);
    var heard = 0;
    store.addListener(() => heard++);

    expect(await store.load(), isNull);
    await store.save(png);
    expect(store.photo, png);
    expect(heard, 1);

    sessions.signIn(_account('b'));
    expect(await store.load(), isNull);
    await store.save(other);
    expect(store.photo, other);

    sessions.signIn(_account('a'));
    expect(store.photo, png);
    expect(storage.pictures.keys, containsAll(['a', 'b']));
  });

  test('a saved picture is read once and heard when it arrives', () async {
    final storage = _MemoryStorage()..pictures['a'] = png;
    final sessions = PostDeeAuthSessionStore(initialSession: _account('a'));
    final store = ProfilePhotoStore(storage: storage, sessions: sessions);
    var heard = 0;
    store.addListener(() => heard++);

    expect(store.photo, isNull);
    await pumpEventQueue();
    expect(store.photo, png);
    expect(heard, 1);
    expect(store.photo, png);
    expect(storage.reads, 1);
  });

  test('signed out there is no picture and nothing is saved', () async {
    final storage = _MemoryStorage();
    final store = ProfilePhotoStore(
        storage: storage, sessions: PostDeeAuthSessionStore());
    expect(store.photo, isNull);
    expect(await store.load(), isNull);
    await expectLater(store.save(png), throwsStateError);
    expect(storage.pictures, isEmpty);
  });

  test('a picture too large is refused and the old one stays', () async {
    final storage = _MemoryStorage()..pictures['a'] = png;
    final store = ProfilePhotoStore(
        storage: storage,
        sessions: PostDeeAuthSessionStore(initialSession: _account('a')));
    await store.load();
    await expectLater(
        store.save(Uint8List(profilePhotoMaxBytes + 1)), throwsFormatException);
    await expectLater(store.save(Uint8List(0)), throwsFormatException);
    storage.failWrite = const FileSystemException('full');
    await expectLater(store.save(other), throwsA(isA<FileSystemException>()));
    expect(store.photo, png);
    expect(storage.pictures['a'], png);
  });

  test('remove and account deletion take the picture away', () async {
    final storage = _MemoryStorage()
      ..pictures['a'] = png
      ..pictures['b'] = other;
    final sessions = PostDeeAuthSessionStore(initialSession: _account('a'));
    final store = ProfilePhotoStore(storage: storage, sessions: sessions);
    await store.load();
    var heard = 0;
    store.addListener(() => heard++);

    await store.remove();
    expect(store.photo, isNull);
    expect(storage.pictures.containsKey('a'), isFalse);
    expect(heard, 1);

    await store.clearForDeletedAccount('b');
    expect(storage.pictures.containsKey('b'), isFalse);
    sessions.signIn(_account('b'));
    expect(await store.load(), isNull);
  });

  test('a save that lands after the account changed is not shown', () async {
    final storage = _MemoryStorage();
    final sessions = PostDeeAuthSessionStore(initialSession: _account('a'));
    final store = ProfilePhotoStore(storage: storage, sessions: sessions);
    await store.load();
    final saving = store.save(png);
    sessions.signIn(_account('b'));
    await saving;
    expect(store.photo, isNull);
    sessions.signIn(_account('a'));
    expect(store.photo, png);
  });

  test('a store that is off touches no storage until the app turns it on',
      () async {
    // The app's shared store starts off, so widget tests (and an account
    // deletion in them) never wait on real files.
    expect(ProfilePhotoStore.instance.isEnabled, isFalse);
    final storage = _MemoryStorage()..pictures['a'] = png;
    final store = ProfilePhotoStore(
      storage: storage,
      sessions: PostDeeAuthSessionStore(initialSession: _account('a')),
      enabled: false,
    );
    expect(store.photo, isNull);
    expect(await store.load(), isNull);
    await expectLater(store.save(other), throwsStateError);
    await store.remove();
    await store.clearForDeletedAccount('a');
    expect(storage.reads, 0);
    expect(storage.pictures['a'], png);

    var heard = 0;
    store.addListener(() => heard++);
    store.enable();
    expect(heard, 1);
    expect(await store.load(), png);
  });

  group('FileProfilePhotoStorage', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('profile-photo-'));
    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    test('keeps one file per account, without the id in its name', () async {
      final storage = FileProfilePhotoStorage(rootDirectory: () async => root);
      expect(await storage.read('user-1'), isNull);
      await storage.write('user-1', png);
      await storage.write('user-2', other);
      expect(await storage.read('user-1'), png);
      expect(await storage.read('user-2'), other);
      final names = root.listSync().map((entry) => entry.uri.pathSegments.last);
      expect(names, hasLength(2));
      expect(names.join(), isNot(contains('user')));
      expect(names.every((name) => name.endsWith('.png')), isTrue);

      await storage.write('user-1', other);
      expect(await storage.read('user-1'), other);
      await storage.delete('user-1');
      expect(await storage.read('user-1'), isNull);
      await storage.delete('user-1');
    });

    test('an oversized file is not read as a picture', () async {
      final storage = FileProfilePhotoStorage(rootDirectory: () async => root);
      await storage.write('user-1', Uint8List(profilePhotoMaxBytes + 1));
      expect(await storage.read('user-1'), isNull);
    });
  });

  test('the website keeps the picture in the browser storage', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final storage = PreferencesProfilePhotoStorage(preferences: preferences);
    expect(await storage.read('user-1'), isNull);
    await storage.write('user-1', png);
    expect(await storage.read('user-1'), png);
    expect(preferences.getKeys().join(), isNot(contains('user-1')));
    await storage.delete('user-1');
    expect(await storage.read('user-1'), isNull);
  });
}
