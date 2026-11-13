import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../platforms/connections_screen.dart' show connectablePlatforms;
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import 'onboarding_localizations.dart';

/// Artwork for one onboarding step, drawn from the app's own material.
///
/// The four live channel logos appear on every step in the app's order;
/// what changes is how they relate to the seller's clip:
///
/// 1. gathered in one flat mint home (connect once),
/// 2. fanned out from one 9:16 clip frame (one clip, every channel),
/// 3. placed on a week of calendar day cells (plan in one place).
///
/// The art carries no invented content: no names, numbers, dates, captions or
/// thumbnails. Its only text is the locale's weekday initials. It is hidden
/// from screen readers because the step title and description carry the
/// meaning, and the logos would otherwise be announced on every step.
///
/// The flow only knows this constructor: it passes the zero-based [step] and
/// the [height] of the art slot. The art fills the slot's width (the flow caps
/// it at 300) and composes itself for heights from 64 upwards.
class OnboardingStepArt extends StatelessWidget {
  const OnboardingStepArt(
      {super.key, required this.step, required this.height});

  final int step;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: LayoutBuilder(builder: (context, constraints) {
          final size = Size(constraints.maxWidth, height);
          return switch (step.clamp(0, 2)) {
            0 => _GatheredChannels(size: size),
            1 => _OneClipEveryChannel(size: size),
            _ => _PlannedWeek(size: size),
          };
        }),
      ),
    );
  }
}

/// Key of the painted composition inside the slot. Every composition sits on
/// the bottom edge of the slot, so the gap from the art to the title is the
/// same on all steps even when a picture is shorter than the slot.
const _contentKey = ValueKey('onboarding-art-content');

/// The single stroke width every outline and connector in the art uses, so
/// the three pictures look drawn by one hand. It matches the app's hairline.
const _stroke = 1.0;

/// Logo edge as a share of the art height on steps 1 and 2, so the same four
/// logos keep one size while they move from the mint home to the clip.
const _logoShare = 0.32;

/// Gap between two logos as a share of the art height (steps 1 and 2).
const _logoGapShare = 0.08;

/// The live channels in the app's order (TikTok, YouTube Shorts, Instagram
/// Reels, Facebook Reels). Future targets such as Shopee and Lazada are not
/// drawn because the app cannot post to them yet.
List<SocialPlatform> get _channels => connectablePlatforms;

double _radiusFor(double edge) => edge >= 96
    ? AppTheme.radiusLg
    : (edge >= 40 ? AppTheme.radiusMd : AppTheme.radiusSm);

/// Optical size correction for the bundled logo PNGs, used in this art only.
///
/// The files fill their canvas differently, so at one widget size TikTok
/// (a full-bleed square) looks largest and the others look small. Measured
/// opaque bounds (alpha > 16) of each file, centred on the canvas in every
/// case:
///
/// | Logo            | Canvas  | Opaque box | Opaque share | Scale     |
/// | --------------- | ------- | ---------- | ------------ | --------- |
/// | TikTok          | 240x240 | 240x240    | 1.000        | 1.000     |
/// | YouTube Shorts  | 512x512 | 388x482    | 0.941 (tall) | 512 / 482 |
/// | Instagram Reels | 512x512 | 440x440    | 0.859        | 512 / 440 |
/// | Facebook Reels  | 512x512 | 440x440    | 0.859        | 512 / 440 |
///
/// Each logo is drawn at slot size x scale and centred in its slot, so every
/// visible shape is as tall as the slot and all four share one centre. The
/// Shorts glyph is matched by its height, its larger dimension.
const opticalLogoScale = <SocialPlatform, double>{
  SocialPlatform.tiktok: 1,
  SocialPlatform.youtubeShorts: 512 / 482,
  SocialPlatform.instagramReels: 512 / 440,
  SocialPlatform.facebookReels: 512 / 440,
};

/// One logo in a [size] slot. The slot carries the key; the drawn logo may be
/// larger than the slot, but only by its own transparent margin.
Widget _logo(SocialPlatform platform, double size) {
  final drawn = size * (opticalLogoScale[platform] ?? 1);
  return SizedBox(
    key: ValueKey('onboarding-art-logo-${platform.apiValue}'),
    width: size,
    height: size,
    child: OverflowBox(
      minWidth: drawn,
      maxWidth: drawn,
      minHeight: drawn,
      maxHeight: drawn,
      child: SocialPlatformLogo(platform: platform, size: drawn, flat: true),
    ),
  );
}

/// Step 1: the four logos gathered in reading order inside one mint shape.
class _GatheredChannels extends StatelessWidget {
  const _GatheredChannels({required this.size});

  final Size size;

  @override
  Widget build(BuildContext context) {
    final side = math.min(size.height, size.width);
    final logo = side * _logoShare;
    final gap = side * _logoGapShare;
    Widget row(int first) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _logo(_channels[first], logo),
            SizedBox(width: gap),
            _logo(_channels[first + 1], logo),
          ],
        );
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        key: _contentKey,
        width: side,
        height: side,
        decoration: BoxDecoration(
          color: AppTheme.mint,
          borderRadius: BorderRadius.circular(_radiusFor(side)),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [row(0), SizedBox(height: gap), row(2)],
        ),
      ),
    );
  }
}

/// The 9:16 clip frame: a flat surface with a hairline border and a play
/// mark. No thumbnail, so it stands for any clip the seller picks.
class _ClipFrame extends StatelessWidget {
  const _ClipFrame({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final width = height * 9 / 16;
    final mark = width * 0.38;
    return Container(
      key: const ValueKey('onboarding-art-clip'),
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(_radiusFor(width)),
        border: Border.all(color: AppTheme.border, width: _stroke),
      ),
      alignment: Alignment.center,
      child: Container(
        width: mark,
        height: mark,
        decoration: BoxDecoration(color: AppTheme.mint, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(Icons.play_arrow_rounded,
            size: mark * 0.62, color: AppTheme.accentCyanInk),
      ),
    );
  }
}

/// Step 2: one clip in the middle feeding the four logos, which keep the
/// reading-order positions they had in the mint home on step 1.
class _OneClipEveryChannel extends StatelessWidget {
  const _OneClipEveryChannel({required this.size});

  final Size size;

  // Horizontal run of each connector as a share of the art height.
  static const _connectorShare = 0.2;

  @override
  Widget build(BuildContext context) {
    final h = size.height;
    final designWidth = h * (2 * _logoShare + 9 / 16 + 2 * _connectorShare);
    final scale = math.min(1.0, size.width / designWidth);
    final clipHeight = h * scale;
    final clipWidth = clipHeight * 9 / 16;
    final logo = h * _logoShare * scale;
    final gap = h * _logoGapShare * scale;
    final run = h * _connectorShare * scale;
    final boxWidth = 2 * logo + 2 * run + clipWidth;
    final center = Offset(boxWidth / 2, clipHeight / 2);
    final rows = [center.dy - (gap + logo) / 2, center.dy + (gap + logo) / 2];
    final leftX = center.dx - clipWidth / 2 - run - logo / 2;
    final rightX = center.dx + clipWidth / 2 + run + logo / 2;
    // Reading order, as on step 1: top-left, top-right, bottom-left,
    // bottom-right.
    final centers = [
      Offset(leftX, rows[0]),
      Offset(rightX, rows[0]),
      Offset(leftX, rows[1]),
      Offset(rightX, rows[1]),
    ];
    final lines = <(Offset, Offset)>[
      for (final logoCenter in centers)
        (
          Offset(
              center.dx +
                  (logoCenter.dx < center.dx ? -clipWidth / 2 : clipWidth / 2),
              center.dy),
          Offset(
              logoCenter.dx +
                  (logoCenter.dx < center.dx ? logo / 2 : -logo / 2),
              logoCenter.dy),
        ),
    ];
    return Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        key: _contentKey,
        width: boxWidth,
        height: clipHeight,
        child: Stack(
          // Optically scaled logos overhang their slots by transparent
          // margin only; do not clip them.
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter:
                    _ConnectorPainter(lines: lines, color: AppTheme.accent),
              ),
            ),
            Positioned(
              left: center.dx - clipWidth / 2,
              top: 0,
              child: _ClipFrame(height: clipHeight),
            ),
            for (var i = 0; i < centers.length; i++)
              Positioned(
                left: centers[i].dx - logo / 2,
                top: centers[i].dy - logo / 2,
                child: _logo(_channels[i], logo),
              ),
          ],
        ),
      ),
    );
  }
}

class _ConnectorPainter extends CustomPainter {
  const _ConnectorPainter({required this.lines, required this.color});

  final List<(Offset, Offset)> lines;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final (start, end) in lines) {
      canvas.drawLine(start, end, paint);
    }
  }

  @override
  bool shouldRepaint(_ConnectorPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.lines != lines;
}

/// Step 3: a Monday-first week of day cells, drawn like the Calendar tab,
/// with the four logos as scheduled-post markers. One earlier post reads as
/// delivered and today's as waiting, with the icons and tones the app's post
/// status uses (`post_status.dart`).
class _PlannedWeek extends StatelessWidget {
  const _PlannedWeek({required this.size});

  final Size size;

  // Day (0 = Monday) that carries each channel, in the app's order.
  static const _postDays = [0, 2, 3, 5];
  static const _today = 2;

  /// Weekday initials from Flutter's own date symbols for the language the
  /// onboarding copy uses, rotated to start on Monday like the Calendar tab.
  static List<String> _weekdayInitials(BuildContext context) {
    final thai = onboardingUsesThai(context);
    final localeIsThai = Localizations.localeOf(context).languageCode == 'th';
    final sundayFirst = thai && localeIsThai
        ? MaterialLocalizations.of(context).narrowWeekdays
        : const DefaultMaterialLocalizations().narrowWeekdays;
    return [...sundayFirst.skip(1), sundayFirst.first];
  }

  @override
  Widget build(BuildContext context) {
    final initials = _weekdayInitials(context);
    final h = size.height;
    final padding = h >= 96 ? AppTheme.spaceMd : AppTheme.spaceSm;
    final w = size.width - 2 * padding - 2 * _stroke;
    final cellGap = w * 0.014;
    final cellWidth = (w - 6 * cellGap) / 7;
    const labelSize = AppTheme.fontMicro;
    const labelHeight = labelSize * 1.4;
    final labelGap = h >= 96 ? AppTheme.spaceSm : AppTheme.spaceXs;
    final cellHeight = math.min(
        h - 2 * padding - 2 * _stroke - labelHeight - labelGap, cellWidth * 2);
    final logo = math.min(cellWidth, cellHeight) * 0.7;
    final inset = math.min(cellWidth - logo, cellHeight - logo) / 2;
    final mark = cellWidth * 0.38;
    final showStatus = cellHeight >= inset + logo + inset * 0.6 + mark + inset;
    final radius = BorderRadius.circular(
        cellWidth >= 40 ? AppTheme.radiusMd : AppTheme.radiusSm);
    final labelStyle = AppTheme.uiFont(
      fontSize: labelSize,
      color: AppTheme.textMuted,
    ).copyWith(height: 1.4);

    Widget? marker(int day) {
      final channel = _postDays.indexOf(day);
      if (channel < 0) return null;
      final (IconData, Color)? status = !showStatus
          ? null
          : channel == 0
              ? (Icons.check_circle_outline, AppTheme.statusDoneInk)
              : day == _today
                  ? (Icons.schedule, AppTheme.statusWaitingInk)
                  : null;
      return Padding(
        padding: EdgeInsets.only(top: inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _logo(_channels[channel], logo),
            if (status != null) ...[
              SizedBox(height: inset * 0.6),
              Icon(status.$1, size: mark, color: status.$2),
            ],
          ],
        ),
      );
    }

    return MediaQuery.withNoTextScaling(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          key: _contentKey,
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: AppTheme.glass,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: AppTheme.border, width: _stroke),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  for (var day = 0; day < 7; day++) ...[
                    if (day > 0) SizedBox(width: cellGap),
                    SizedBox(
                      width: cellWidth,
                      height: labelHeight,
                      child: Text(initials[day],
                          key: ValueKey('onboarding-art-weekday-$day'),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          textAlign: TextAlign.center,
                          style: labelStyle),
                    ),
                  ],
                ],
              ),
              SizedBox(height: labelGap),
              Row(
                children: [
                  for (var day = 0; day < 7; day++) ...[
                    if (day > 0) SizedBox(width: cellGap),
                    Container(
                      key: ValueKey('onboarding-art-day-$day'),
                      width: cellWidth,
                      height: cellHeight,
                      alignment: Alignment.topCenter,
                      decoration: BoxDecoration(
                        color:
                            day == _today ? AppTheme.mint : AppTheme.glassDeep,
                        borderRadius: radius,
                      ),
                      child: marker(day),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
