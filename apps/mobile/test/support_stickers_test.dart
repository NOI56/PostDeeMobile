import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/support/support_stickers.generated.dart';

/// The sticker pictures are drawn from shared/support-stickers/*.svg by
/// `node scripts/generate-support-stickers.mjs --render`. This catches a
/// sticker SVG that changed without its picture being drawn again.
void main() {
  test('every sticker has a picture drawn from its current SVG', () {
    final renderedFrom = jsonDecode(
            File('assets/images/support_stickers/rendered-from.json').readAsStringSync())
        as Map<String, Object?>;
    expect(renderedFrom, supportStickerSourceHashes,
        reason: 'Run node scripts/generate-support-stickers.mjs --render');
    for (final id in supportStickerIds) {
      final picture = File(supportStickerAsset(id));
      expect(picture.existsSync(), isTrue, reason: id);
      final bytes = picture.readAsBytesSync();
      expect(bytes.sublist(1, 4), 'PNG'.codeUnits, reason: id);
    }
  });

  test('the sticker pictures are bundled with the app', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/images/support_stickers/'));
  });

  test('the shared sticker list and the generated list agree', () {
    final manifest = jsonDecode(File('../../shared/support-stickers.json').readAsStringSync())
        as Map<String, Object?>;
    expect(manifest['stickers'], supportStickerIds);
  });
}
