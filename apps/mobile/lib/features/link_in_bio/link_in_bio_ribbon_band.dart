import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/link_in_bio_appearance.dart';
import '../../core/models/profile_template_catalog.generated.dart';
import 'link_in_bio_preview_styles.dart';

/// Alpha steps of the ribbon layout's header band: 12%, 8%, 4%, then none.
const linkInBioRibbonBandAlphas = [0x1f, 0x14, 0x0a, 0x00];

/// The ribbon layout tints its header band (name and description) with the
/// category colour at 12%. Published template colours are frozen for saved
/// pages, so when that text would fall below 4.5:1 on the band a lighter step
/// is used. When no step helps (the seller's own colours clash), the usual
/// band stays. Mirrors `ribbonBandBackground` in the API's
/// linkInBioCompositionStyles.ts so the preview matches the live page.
Color linkInBioRibbonBand(
    LinkInBioAppearance appearance, ProfileTemplate template) {
  final line = bioColor(appearance.categoryStyle.color);
  final base = bioColor(appearance.background.color);
  final open = appearance.surfaceColor == template.palette.surface &&
      appearance.background.mode != 'image';
  // The diagonal page gradient is judged at its midpoint: on a phone the
  // header sits a quarter to half of the way along it.
  final under = !open
      ? bioColor(appearance.surfaceColor)
      : appearance.background.mode == 'gradient'
          ? Color.lerp(
              base, bioColor(appearance.background.gradientColor), .5)!
          : base;
  final inks = [
    bioColor(appearance.nameStyle.color),
    bioColor(appearance.descriptionStyle.color)
  ];
  double contrast(Color a, Color b) {
    final x = a.computeLuminance();
    final y = b.computeLuminance();
    return (math.max(x, y) + .05) / (math.min(x, y) + .05);
  }

  for (final alpha in linkInBioRibbonBandAlphas) {
    final band = Color.alphaBlend(line.withAlpha(alpha), under);
    if (inks.every((ink) => contrast(ink, band) >= 4.5)) {
      return line.withAlpha(alpha);
    }
  }
  return line.withAlpha(linkInBioRibbonBandAlphas.first);
}
