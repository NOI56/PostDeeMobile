// Generated from shared/support-stickers.json and shared/support-stickers/*.svg
// by scripts/generate-support-stickers.mjs. Do not edit.

/// The support chat stickers in picker order.
const supportStickerIds = <String>['hello', 'thanks', 'ok', 'waiting', 'problem', 'question', 'please', 'yay'];

/// SHA-256 of each sticker's SVG, matched against
/// assets/images/support_stickers/rendered-from.json by the tests.
const supportStickerSourceHashes = <String, String>{
  'hello': 'f8e6e13aa65737e4f7143ce1058598f9062dfbd2acc8ab1c8be52c3db11bbb3b',
  'thanks': '4a3572f9f5519598e42afd199a91e439bd31e1bf80559e340a9e0f560c1fab6b',
  'ok': 'aaadeeb928a5f28bf9be434003b3023f70cc7353d4270fc7e6a5a50500c34a4f',
  'waiting': 'c444c6a380c32c45c55f3fb939713d71081da0f7759b7c0fa7add9c819856f73',
  'problem': 'a2b0a2ad682036903d6385e91a057c3476fc172cd9d975d3aec8d4ce0f43c505',
  'question': '57099f54e40372bf24f58ef7dd9b36cb8c672f15ffb8d17d51bf3065636421b9',
  'please': '0be71b366bda9e1f87dd9013023d24fe615039f9087f3878d0283f0f50752a15',
  'yay': '28aacdbd4d1299b0c40a60c0971f30058b5087c6c945ed2c486d170b1c5fd963',
};

String supportStickerAsset(String id) => 'assets/images/support_stickers/$id.png';
