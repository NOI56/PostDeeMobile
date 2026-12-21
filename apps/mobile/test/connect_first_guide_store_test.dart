import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/connect_first_guide_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SharedPreferencesConnectFirstGuideStore', () {
    test('remembers each account separately', () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesConnectFirstGuideStore();
      expect(await store.hasSeen('owner-a'), isFalse);
      await store.markSeen('owner-a');
      expect(await store.hasSeen('owner-a'), isTrue);
      expect(await store.hasSeen('owner-b'), isFalse);
      expect((await SharedPreferences.getInstance()).getKeys(),
          {'postdee.connect_first_guide.v1.owner-a'});
    });

    test('a deleted account forgets only its own flag', () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesConnectFirstGuideStore();
      await store.markSeen('owner-a');
      await store.markSeen('owner-b');
      await store.clearForDeletedAccount('owner-a');
      expect(await store.hasSeen('owner-a'), isFalse);
      expect(await store.hasSeen('owner-b'), isTrue);
      await store.clearForDeletedAccount('  ');
      expect(await store.hasSeen('owner-b'), isTrue);
    });

    test('owner ids are encoded into the key', () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesConnectFirstGuideStore();
      await store.markSeen('a/b c');
      expect((await SharedPreferences.getInstance()).getKeys(),
          {'postdee.connect_first_guide.v1.a%2Fb%20c'});
      expect(await store.hasSeen('a/b c'), isTrue);
    });

    test('an unknown account is never guided', () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesConnectFirstGuideStore();
      expect(await store.hasSeen(''), isTrue);
      await store.markSeen('');
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });
  });

  group('resolveConnectFirstGuideStore', () {
    late ConnectFirstGuideStore? previous;
    setUp(() => previous = debugConnectFirstGuideStoreOverride);
    tearDown(() => debugConnectFirstGuideStoreOverride = previous);

    test('uses the test override, else the device store', () {
      final override = _MemoryStore();
      debugConnectFirstGuideStoreOverride = override;
      expect(resolveConnectFirstGuideStore(), same(override));
      debugConnectFirstGuideStoreOverride = null;
      expect(resolveConnectFirstGuideStore(),
          isA<SharedPreferencesConnectFirstGuideStore>());
    });
  });
}

class _MemoryStore implements ConnectFirstGuideStore {
  final _seen = <String>{};

  @override
  Future<bool> hasSeen(String ownerUserId) async => _seen.contains(ownerUserId);

  @override
  Future<void> markSeen(String ownerUserId) async => _seen.add(ownerUserId);
}
