import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/models/link_in_bio_appearance.dart';
import 'package:postdee_mobile/core/models/profile_template_catalog.generated.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_ribbon_band.dart';

int bandAlpha(LinkInBioAppearance appearance, String templateId) =>
    (linkInBioRibbonBand(appearance, getProfileTemplate(templateId)!).a * 255)
        .round();

void main() {
  // Same steps the live page picks (API linkInBioReadability.test.ts).
  test('ribbon band lightens to 8% only where the text would be too faint', () {
    for (final (id, alpha) in [
      ('minimal-side-lines', 0x14),
      ('cute-thin-ribbon', 0x14),
      ('nature-little-wreath', 0x1f),
      ('luxury-champagne-lines', 0x1f),
      ('creative-color-patches', 0x1f),
    ]) {
      expect(bandAlpha(LinkInBioAppearance.forTemplate(id), id), alpha,
          reason: id);
    }
  });

  test('ribbon band keeps 12% when no lighter step can fix seller colours',
      () {
    final appearance = LinkInBioAppearance.forTemplate('minimal-side-lines')
        .copyWith(
            descriptionStyle: const LinkInBioTextStyle(color: '#f0f0f0'));
    expect(bandAlpha(appearance, 'minimal-side-lines'), 0x1f);
  });
}
