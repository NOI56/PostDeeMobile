import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/long_clip_guide_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SharedPreferencesLongClipGuideStore', () {
    test('remembers each account separately', () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesLongClipGuideStore();
      expect(await store.hasSeen('owner-a'), isFalse);
      await store.markSeen('owner-a');
      expect(await store.hasSeen('owner-a'), isTrue);
      expect(await store.hasSeen('owner-b'), isFalse);
      expect((await SharedPreferences.getInstance()).getKeys(),
          {'postdee.long_clip_guide.v1.owner-a'});
    });

    test('a deleted account forgets only its own flag', () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesLongClipGuideStore();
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
      const store = SharedPreferencesLongClipGuideStore();
      await store.markSeen('a/b c');
      expect((await SharedPreferences.getInstance()).getKeys(),
          {'postdee.long_clip_guide.v1.a%2Fb%20c'});
      expect(await store.hasSeen('a/b c'), isTrue);
    });

    test('an unknown account is never guided', () async {
      SharedPreferences.setMockInitialValues({});
      const store = SharedPreferencesLongClipGuideStore();
      expect(await store.hasSeen(''), isTrue);
      await store.markSeen('');
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });
  });

  group('resolveLongClipGuideStore', () {
    tearDown(() => debugLongClipGuideStoreOverride = null);

    test('prefers the given store, then the test override', () {
      final given = _MemoryStore();
      final override = _MemoryStore();
      debugLongClipGuideStoreOverride = override;
      expect(resolveLongClipGuideStore(given), same(given));
      expect(resolveLongClipGuideStore(null), same(override));
      debugLongClipGuideStoreOverride = null;
      expect(resolveLongClipGuideStore(null),
          isA<SharedPreferencesLongClipGuideStore>());
    });
  });
}

class _MemoryStore implements LongClipGuideStore {
  final _seen = <String>{};

  @override
  Future<bool> hasSeen(String ownerUserId) async => _seen.contains(ownerUserId);

  @override
  Future<void> markSeen(String ownerUserId) async => _seen.add(ownerUserId);
}
