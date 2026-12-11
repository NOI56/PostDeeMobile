import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/captions/caption_episode_memory_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const store = SharedPreferencesCaptionEpisodeMemoryStore();

  test('EP is on until the seller deletes it, per account', () async {
    expect(await store.load('seller-a'), isTrue);
    await store.remember('seller-a', false);
    expect(await store.load('seller-a'), isFalse);
    expect(await store.load('seller-b'), isTrue);
    await store.remember('seller-a', true);
    expect(await store.load('seller-a'), isTrue);
  });

  test('no account or a broken value means EP stays on', () async {
    await store.remember('', false);
    expect(await store.load(''), isTrue);
    SharedPreferences.setMockInitialValues(
        {'postdee.caption_episodes.v1.seller-a': 'not a bool'});
    expect(await store.load('seller-a'), isTrue);
  });

  test('deleting the account removes the memory', () async {
    await store.remember('seller-a', false);
    await store.clearForDeletedAccount('seller-a');
    expect(await store.load('seller-a'), isTrue);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  test('a seller who deleted EP from every part turns it off; typing it back '
      'into every part turns it on; anything else changes nothing', () {
    expect(learnedClipPartEpisodes(['Line one\nText', 'Line two\nText']),
        isFalse);
    expect(learnedClipPartEpisodes(['EP 1 Line\nText', 'ep.2 Line\nText']),
        isTrue);
    expect(learnedClipPartEpisodes(['EP 1 Line\nText', 'Line two\nText']),
        isNull);
    expect(learnedClipPartEpisodes(['Only one part']), isNull);
    expect(learnedClipPartEpisodes(const []), isNull);
    // "EPIC" is a word, not an episode label.
    expect(learnedClipPartEpisodes(['EPIC 1 day', 'EPIC 2 day']), isFalse);
  });
}
