import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

// The cover picker's frame strip (owner request 2026-12-11, modelled on
// TikTok's cover picker): stills of the clip across the width and a green
// window over the chosen frame. [ReviewVideoTimeline] lays an invisible
// slider over it, so a tap or drag anywhere on the strip moves the window
// and the slider still serves screen readers and keyboards.

/// Height of the strip and of the window over it.
const coverFrameStripHeight = 56.0;

/// The window is one 9:16 frame as tall as the strip.
const coverFrameStripWindowWidth = coverFrameStripHeight * 9 / 16;

const _windowBorder = 2.5;
const _tileInset = 4.0;

/// The loaded still nearest to [fraction] of the clip (0 at the start, 1 at
/// the end), or null before any has loaded.
Uint8List? nearestCoverFrameStill(List<Uint8List?> stills, double fraction) {
  if (stills.isEmpty) return null;
  final count = stills.length;
  final wanted = (fraction.clamp(0.0, 1.0) * count).floor().clamp(0, count - 1);
  for (var step = 0; step < count; step++) {
    for (final index in [wanted - step, wanted + step]) {
      if (index >= 0 && index < count && stills[index] != null) {
        return stills[index];
      }
    }
  }
  return null;
}

/// The stills and the window. [fraction] places the window (0 at the start,
/// 1 at the end) and [stillFraction] picks the still shown inside it.
class CoverFrameStripTrack extends StatelessWidget {
  const CoverFrameStripTrack({
    super.key,
    required this.stills,
    required this.fraction,
    required this.stillFraction,
  });

  final List<Uint8List?> stills;
  final double fraction;
  final double stillFraction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final left = fraction.clamp(0.0, 1.0) *
              math.max(0.0, width - coverFrameStripWindowWidth);
          final windowStill = nearestCoverFrameStill(stills, stillFraction);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                top: _tileInset,
                bottom: _tileInset,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  child: ColoredBox(
                    color: AppTheme.borderSoft,
                    child: Row(
                      key: const ValueKey('cover-frame-strip-stills'),
                      children: [
                        // A tile still loading shows the nearest loaded
                        // still, so the strip fills at once and sharpens.
                        for (final still in [
                          for (var index = 0; index < stills.length; index++)
                            nearestCoverFrameStill(
                                stills, (index + 0.5) / stills.length),
                        ])
                          Expanded(
                            child: still == null
                                ? const SizedBox.expand()
                                : Image.memory(
                                    still,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                    excludeFromSemantics: true,
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                key: const ValueKey('cover-frame-strip-window'),
                left: left,
                top: 0,
                bottom: 0,
                width: coverFrameStripWindowWidth,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    border: Border.all(
                      color: AppTheme.accent,
                      width: _windowBorder,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    child: ColoredBox(
                      color: AppTheme.borderSoft,
                      child: windowStill == null
                          ? const SizedBox.expand()
                          : Image.memory(
                              windowStill,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                              excludeFromSemantics: true,
                            ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
}

/// A slider theme that draws nothing, so the strip shows through, and maps
/// the finger to the middle of the window: the slider's track runs from the
/// window's centre at the start to its centre at the end.
SliderThemeData coverFrameStripSliderTheme(BuildContext context) =>
    SliderTheme.of(context).copyWith(
      trackHeight: coverFrameStripHeight,
      trackShape: const _CoverFrameStripTrackShape(),
      activeTrackColor: Colors.transparent,
      inactiveTrackColor: Colors.transparent,
      disabledActiveTrackColor: Colors.transparent,
      disabledInactiveTrackColor: Colors.transparent,
      thumbShape: SliderComponentShape.noThumb,
      overlayShape: SliderComponentShape.noOverlay,
      tickMarkShape: SliderTickMarkShape.noTickMark,
      showValueIndicator: ShowValueIndicator.never,
      padding: EdgeInsets.zero,
    );

class _CoverFrameStripTrackShape extends SliderTrackShape {
  const _CoverFrameStripTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final size = parentBox.size;
    final usable = math.max(1.0, size.width - coverFrameStripWindowWidth);
    return Rect.fromLTWH(
      offset.dx + (size.width - usable) / 2,
      offset.dy,
      usable,
      size.height,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {}
}
