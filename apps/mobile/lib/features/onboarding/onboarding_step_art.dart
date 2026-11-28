import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../core/localization/postdee_ui_languages.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_clip_art.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_spring_motion.dart';
import 'onboarding_localizations.dart';

export '../shared/postdee_clip_art.dart' show opticalLogoScale;

// Artwork for the onboarding steps, drawn from the app's own material.
//
// The four live channel logos appear on every step in the app's order;
// what changes is how they relate to the seller's clip:
//
// 1. gathered in one flat mint home (connect once),
// 2. the same mint home widened to hold one 9:16 clip beside them (one clip,
//    every channel),
// 3. placed on a week of calendar day cells (plan in one place).
//
// The three steps are one picture: [OnboardingStoryArt] follows the page
// position, so the mint home widens, the clip arrives and the same four logos
// travel to their day cells while the seller swipes or taps Next. Each
// settled picture is described once by [OnboardingArtLayout]; the frames in
// between are drawn from the same layouts.
//
// The art carries no invented content: no names, numbers, dates, captions or
// thumbnails. Its only text is the locale's weekday initials. It is hidden
// from screen readers because the step title and description carry the
// meaning, and the logos would otherwise be announced on every step.

/// The single stroke width of every outline in the art, so the pictures look
/// drawn by one hand. It matches the app's hairline.
const _stroke = 1.0;

/// Logo edge as a share of the art height on steps 1 and 2, so the same four
/// logos keep one size and grid when the mint home widens for the clip.
const _logoShare = 0.32;

/// Gap between two logos as a share of the art height (steps 1 and 2).
const _logoGapShare = 0.08;

/// Mint padding around the logo grid as a share of the art height, so the
/// grid fills the mint home's height exactly (0.14 + 0.72 + 0.14).
const _groundPadShare = (1 - 2 * _logoShare - _logoGapShare) / 2;

/// The weekday initials on step 3.
const _labelSize = AppTheme.fontMicro;
const _labelLineHeight = 1.4;

/// Day (0 = Monday) that carries each channel on step 3, in the app's order.
const _postDays = [0, 2, 3, 5];

/// Today's cell on step 3 (Wednesday), tinted mint with the waiting clock.
const _today = 2;

double _radiusFor(double edge) => edge >= 96
    ? AppTheme.radiusLg
    : (edge >= 40 ? AppTheme.radiusMd : AppTheme.radiusSm);

/// Where the parts of step 3's week card sit, in slot coordinates.
@immutable
class OnboardingWeekLayout {
  const OnboardingWeekLayout({
    required this.card,
    required this.labels,
    required this.cells,
    required this.cellRadius,
    required this.markSize,
    this.done,
    this.waiting,
  });

  /// The bordered white card.
  final Rect card;

  /// The seven weekday initials, Monday first.
  final List<Rect> labels;

  /// The seven day cells, Monday first.
  final List<Rect> cells;
  final double cellRadius;

  /// Edge of a status icon.
  final double markSize;

  /// The "delivered" check under Monday's logo; null when the cells are too
  /// short to hold a status icon.
  final Rect? done;

  /// The "waiting" clock under today's (Wednesday's) logo; null when the
  /// cells are too short.
  final Rect? waiting;
}

/// Where every part of one settled onboarding picture sits inside a slot of
/// a given size, in slot coordinates (origin at the slot's top-left).
///
/// These are the single source of truth for the pictures: the settled steps
/// are drawn from them and the frames between steps interpolate them. Every
/// picture sits on the bottom edge of its slot, so the gap from the art to
/// the title is the same on all steps.
@immutable
class OnboardingArtLayout {
  const OnboardingArtLayout({
    required this.content,
    required this.logos,
    required this.logoSize,
    this.ground,
    this.groundRadius = 0,
    this.grid,
    this.clip,
    this.clipHeight = 0,
    this.week,
  });

  /// The outer bounds of the painted picture: the mint ground on steps 1 and
  /// 2, the week card on step 3.
  final Rect content;

  /// The four logo slots in the app's channel order.
  final List<Rect> logos;

  /// Edge of every logo slot (the slots are squares of this size).
  final double logoSize;

  /// The mint ground (steps 1 and 2).
  final Rect? ground;
  final double groundRadius;

  /// The box of the 2x2 logo grid (steps 1 and 2).
  final Rect? grid;

  /// The 9:16 clip (step 2).
  final Rect? clip;

  /// The clip's height as computed, which [clip]'s edges carry only up to
  /// rounding.
  final double clipHeight;

  /// The week card (step 3).
  final OnboardingWeekLayout? week;

  /// The settled picture of the zero-based [step].
  static OnboardingArtLayout forStep(int step, Size size) =>
      switch (step.clamp(0, 2)) {
        0 => gathered(size),
        1 => clipWithChannels(size),
        _ => plannedWeek(size),
      };

  /// Step 1: the four logos gathered in reading order inside one mint
  /// square.
  static OnboardingArtLayout gathered(Size size) {
    final side = math.min(size.height, size.width);
    final ground = Rect.fromLTWH(
        (size.width - side) / 2, size.height - side, side, side);
    final logo = side * _logoShare;
    final gap = side * _logoGapShare;
    final extent = 2 * logo + gap;
    final grid = Rect.fromLTWH(ground.left + (side - extent) / 2,
        ground.top + (side - extent) / 2, extent, extent);
    return OnboardingArtLayout(
      content: ground,
      ground: ground,
      groundRadius: _radiusFor(side),
      grid: grid,
      logos: _gridLogos(grid.topLeft, logo, gap),
      logoSize: logo,
    );
  }

  /// Step 2: step 1's mint home widened to hold the clip to the left of the
  /// same logo grid. The ground's height, padding and radius and the logos'
  /// size and gap all match step 1, so the group visibly makes room for the
  /// clip; the clip is as tall as the grid. On a slot narrower than about
  /// 1.49 times its height the whole picture scales down to fit.
  static OnboardingArtLayout clipWithChannels(Size size) {
    final h = size.height;
    final grid0 = h * (2 * _logoShare + _logoGapShare);
    final width0 =
        h * (2 * _groundPadShare + _logoGapShare) + grid0 * 9 / 16 + grid0;
    final scale = math.min(1.0, size.width / width0);
    final height = h * scale;
    final pad = height * _groundPadShare;
    final gap = height * _logoGapShare;
    final logo = height * _logoShare;
    final clipHeight = height - 2 * pad;
    final clipWidth = clipHeight * 9 / 16;
    final extent = 2 * logo + gap;
    final width = 2 * pad + clipWidth + gap + extent;
    final ground =
        Rect.fromLTWH((size.width - width) / 2, h - height, width, height);
    final clip =
        Rect.fromLTWH(ground.left + pad, ground.top + pad, clipWidth, clipHeight);
    final grid = Rect.fromLTWH(clip.right + gap,
        ground.top + pad + (clipHeight - extent) / 2, extent, extent);
    return OnboardingArtLayout(
      content: ground,
      ground: ground,
      groundRadius: _radiusFor(height),
      grid: grid,
      clip: clip,
      clipHeight: clipHeight,
      logos: _gridLogos(grid.topLeft, logo, gap),
      logoSize: logo,
    );
  }

  /// Step 3: a Monday-first week of day cells, drawn like the Calendar tab,
  /// with the four logos as scheduled-post markers. One earlier post reads
  /// as delivered and today's as waiting, with the icons and tones the app's
  /// post status uses (`post_status.dart`).
  static OnboardingArtLayout plannedWeek(Size size) {
    final h = size.height;
    final padding = h >= 96 ? AppTheme.spaceMd : AppTheme.spaceSm;
    final inner = padding + _stroke;
    final w = size.width - 2 * inner;
    final cellGap = w * 0.014;
    final cellWidth = (w - 6 * cellGap) / 7;
    const labelHeight = _labelSize * _labelLineHeight;
    final labelGap = h >= 96 ? AppTheme.spaceSm : AppTheme.spaceXs;
    final cellHeight = math.min(
        h - 2 * inner - labelHeight - labelGap, cellWidth * 2);
    final logo = math.min(cellWidth, cellHeight) * 0.7;
    final inset = math.min(cellWidth - logo, cellHeight - logo) / 2;
    final mark = cellWidth * 0.38;
    final showStatus = cellHeight >= inset + logo + inset * 0.6 + mark + inset;
    final cardHeight = 2 * inner + labelHeight + labelGap + cellHeight;
    final card = Rect.fromLTWH(0, h - cardHeight, size.width, cardHeight);
    final labelTop = card.top + inner;
    final cellTop = labelTop + labelHeight + labelGap;
    double dayLeft(int day) => card.left + inner + day * (cellWidth + cellGap);
    final cells = [
      for (var day = 0; day < 7; day++)
        Rect.fromLTWH(dayLeft(day), cellTop, cellWidth, cellHeight),
    ];
    Rect? statusUnder(int day) => showStatus
        ? Rect.fromLTWH(cells[day].left + (cellWidth - mark) / 2,
            cells[day].top + inset + logo + inset * 0.6, mark, mark)
        : null;
    return OnboardingArtLayout(
      content: card,
      logos: [
        for (final day in _postDays)
          Rect.fromLTWH(cells[day].left + (cellWidth - logo) / 2,
              cells[day].top + inset, logo, logo),
      ],
      logoSize: logo,
      week: OnboardingWeekLayout(
        card: card,
        labels: [
          for (var day = 0; day < 7; day++)
            Rect.fromLTWH(dayLeft(day), labelTop, cellWidth, labelHeight),
        ],
        cells: cells,
        cellRadius: cellWidth >= 40 ? AppTheme.radiusMd : AppTheme.radiusSm,
        markSize: mark,
        done: statusUnder(_postDays.first),
        waiting: statusUnder(_today),
      ),
    );
  }
}

/// The four logos of a 2x2 grid whose top-left corner is [origin], in
/// reading order.
List<Rect> _gridLogos(Offset origin, double logo, double gap) => [
      for (var row = 0; row < 2; row++)
        for (var column = 0; column < 2; column++)
          Rect.fromLTWH(origin.dx + column * (logo + gap),
              origin.dy + row * (logo + gap), logo, logo),
    ];

/// Artwork for one onboarding step: the story art frozen at that step, with
/// no motion.
///
/// The flow mounts [OnboardingStoryArt] instead; this wrapper draws one
/// settled step on its own. It passes the zero-based [step] and the [height]
/// of the art slot. The art fills the slot's width (the flow caps it at 300)
/// and composes itself for heights from 64 upwards.
class OnboardingStepArt extends StatelessWidget {
  const OnboardingStepArt(
      {super.key, required this.step, required this.height});

  final int step;
  final double height;

  @override
  Widget build(BuildContext context) => OnboardingStoryArt(
        page: step.clamp(0, 2).toDouble(),
        height: height,
        animate: false,
      );
}

/// The onboarding art as one picture across the three steps, driven by the
/// continuous page position.
///
/// At [page] 0, 1 and 2 it draws exactly the settled picture of that step
/// ([OnboardingArtLayout]); in between it interpolates, so a page animation
/// and a finger drag both move it:
///
/// - 0 to 1: the mint ground widens around its centre and the logos move
///   with it; the clip fades in and slides in from the left over the second
///   half.
/// - 1 to 2: the clip fades and shrinks a little, the ground fades out, the
///   week card fades in while rising, and each logo travels in a straight
///   line to its day cell, shrinking to the cell size, staggered in reading
///   order.
///
/// When the page comes to rest ([settled]) it plays small one-shot beats:
/// the first appearance of step 1 when [intro] is set at mount, the clip
/// "playing to every channel" after arriving on step 2 from step 1, and the
/// status marks landing after arriving on step 3. Leaving a step mid-beat
/// stops the beat and returns its parts to rest. Going back plays nothing.
///
/// Reduced motion, a muted ticker or [animate] set to false show the settled
/// picture of the nearest step with everything visible and schedule
/// nothing.
///
/// Motion is paint only inside the fixed slot: the art's own size never
/// changes. The art is hidden from screen readers and handles no pointers.
class OnboardingStoryArt extends StatefulWidget {
  const OnboardingStoryArt({
    super.key,
    required this.page,
    required this.height,
    this.settled = true,
    this.intro = false,
    this.animate = true,
  });

  /// The continuous page position, from 0 (step 1) to 2 (step 3).
  final double page;

  /// Height of the art slot. The width comes from the parent.
  final double height;

  /// Whether the pages are at rest (no drag or page animation running).
  final bool settled;

  /// Whether to play the first-appearance beat when the art mounts at rest
  /// on step 1. Read only at mount.
  final bool intro;

  final bool animate;

  /// Outer bounds of the painted picture: the mint ground on steps 1 and 2,
  /// the week card on step 3, blended between them in between.
  static const contentKey = ValueKey('onboarding-art-content');

  /// The mint ground of steps 1 and 2.
  static const groundKey = ValueKey('onboarding-art-ground');

  /// The week card of step 3.
  static const cardKey = ValueKey('onboarding-art-card');

  /// Bounds of the 2x2 logo grid, present while the logos form it
  /// (pages 0 to 1).
  static const gridKey = ValueKey('onboarding-art-channel-grid');

  static const clipKey = ValueKey('onboarding-art-clip');
  static const playKey = ValueKey('onboarding-art-clip-play');
  static const scrubberKey = ValueKey('onboarding-art-clip-scrubber');

  /// Monday's "delivered" check on step 3.
  static const doneKey = ValueKey('onboarding-art-status-done');

  /// Wednesday's "waiting" clock on step 3.
  static const waitingKey = ValueKey('onboarding-art-status-waiting');

  static Key logoKey(SocialPlatform platform) =>
      ValueKey('onboarding-art-logo-${platform.apiValue}');

  static Key dayKey(int day) => ValueKey('onboarding-art-day-$day');

  static Key weekdayKey(int day) => ValueKey('onboarding-art-weekday-$day');

  @override
  State<OnboardingStoryArt> createState() => _OnboardingStoryArtState();
}

enum _Beat { intro, clip, marks }

class _OnboardingStoryArtState extends State<OnboardingStoryArt>
    with SingleTickerProviderStateMixin {
  /// How close to a whole page counts as being on that step.
  static const _onStep = 0.001;

  late final AnimationController _clock = AnimationController(vsync: this)
    ..addStatusListener(_onClock);

  /// The beat that is playing, if any. Every beat runs on [_clock].
  _Beat? _beat;

  /// The step the pages last came to rest on.
  int? _restStep;

  /// Whether step 3's tint and status marks are fully shown at rest.
  bool _marksUp = false;

  bool _synced = false;

  bool get _motionAllowed =>
      postDeeMotionAllowed(context, animate: widget.animate);

  double get _page => widget.page.clamp(0.0, 2.0).toDouble();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(mounting: !_synced);
    _synced = true;
  }

  @override
  void didUpdateWidget(covariant OnboardingStoryArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// Starts, keeps or stops a beat for the current page position.
  void _sync({bool mounting = false}) {
    final page = _page;
    final nearest = page.round();
    final onStep = (page - nearest).abs() <= _onStep;
    final resting = widget.settled && onStep;
    if (!_motionAllowed) {
      _stop();
      _marksUp = true;
      if (resting) _restStep = nearest;
      return;
    }
    if (mounting) {
      if (!resting) return;
      _restStep = nearest;
      _marksUp = nearest == 2;
      if (nearest == 0 && widget.intro) _start(_Beat.intro);
      return;
    }
    if (_beat case final beat? when !(onStep && nearest == _stepOf(beat))) {
      _stop();
    }
    if (!(onStep && nearest == 2)) _marksUp = false;
    if (!resting) return;
    final from = _restStep;
    _restStep = nearest;
    if (_beat != null) return;
    if (nearest == 1 && from == 0) {
      _start(_Beat.clip);
    } else if (nearest == 2 && !_marksUp) {
      _start(_Beat.marks);
    }
  }

  static int _stepOf(_Beat beat) => switch (beat) {
        _Beat.intro => 0,
        _Beat.clip => 1,
        _Beat.marks => 2,
      };

  static double _lengthMs(_Beat beat) => switch (beat) {
        _Beat.intro => _IntroBeat.totalMs,
        _Beat.clip => _ClipBeat.totalMs,
        _Beat.marks => _MarksBeat.totalMs,
      };

  void _start(_Beat beat) {
    _beat = beat;
    _clock.duration =
        Duration(microseconds: (_lengthMs(beat) * 1000).round());
    _clock.forward(from: 0);
  }

  void _stop() {
    if (_beat == null) return;
    _beat = null;
    _clock.stop();
  }

  void _onClock(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    setState(() {
      if (_beat == _Beat.marks) _marksUp = true;
      _beat = null;
    });
  }

  /// The beat-driven values for this frame; everything rests at 1 (and the
  /// scrubber at its resting share) when nothing plays.
  _Parts _parts(bool motionAllowed, double page) {
    final parts = _Parts();
    if (!motionAllowed) return parts;
    // On the way from step 1 to step 2 the clip waits for its beat: the play
    // mark is hidden and the scrubber empty until the page settles.
    if (_restStep == 0 && page > _onStep) {
      parts.playOpacity = 0;
      parts.playScale = _ClipBeat.playFrom;
      parts.played = 0;
    }
    // Step 3's tint and marks show only once the page rests there.
    if (!_marksUp) {
      parts.tint = 0;
      parts.doneOpacity = 0;
      parts.waitingOpacity = 0;
    }
    final beat = _beat;
    if (beat != null) {
      final ms = _clock.value * _lengthMs(beat);
      switch (beat) {
        case _Beat.intro:
          _IntroBeat.apply(parts, ms);
        case _Beat.clip:
          _ClipBeat.apply(parts, ms);
        case _Beat.marks:
          _MarksBeat.apply(parts, ms);
      }
    }
    return parts;
  }

  @override
  Widget build(BuildContext context) {
    final motionAllowed = _motionAllowed;
    final page = _page;
    final shown = motionAllowed ? page : page.roundToDouble();
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: LayoutBuilder(builder: (context, constraints) {
            final frame = _StoryFrame.at(
                shown, Size(constraints.maxWidth, widget.height));
            return AnimatedBuilder(
              animation: _clock,
              builder: (context, _) =>
                  _picture(frame, _parts(motionAllowed, page)),
            );
          }),
        ),
      ),
    );
  }

  Widget _picture(_StoryFrame frame, _Parts parts) {
    final channels = postDeeArtChannels;
    final ground = frame.ground;
    final grid = frame.grid;
    final week = frame.week;
    final clip = frame.clip;
    // Every layer carries its own key, so a part that comes or goes between
    // steps never makes the layers after it rebuild.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          key: const ValueKey(_Layer.content),
          rect: frame.content,
          child: const SizedBox(key: OnboardingStoryArt.contentKey),
        ),
        if (ground != null)
          Positioned.fromRect(
            key: const ValueKey(_Layer.ground),
            rect: ground,
            child: PostDeeFade(
              opacity: _unit(frame.groundOpacity * parts.groundOpacity),
              child: Transform.scale(
                scale: parts.groundScale,
                child: Container(
                  key: OnboardingStoryArt.groundKey,
                  decoration: BoxDecoration(
                    color: AppTheme.mint,
                    borderRadius: BorderRadius.circular(frame.groundRadius),
                  ),
                ),
              ),
            ),
          ),
        if (grid != null)
          Positioned.fromRect(
            key: const ValueKey(_Layer.grid),
            rect: grid,
            child: const SizedBox(key: OnboardingStoryArt.gridKey),
          ),
        if (week != null)
          Positioned.fill(
            key: const ValueKey(_Layer.week),
            child: Transform.translate(
              offset: Offset(0, frame.cardRise),
              child: PostDeeFade(
                opacity: _unit(frame.cardOpacity),
                child: _WeekCard(layout: week, parts: parts),
              ),
            ),
          ),
        // The clip and the logos size themselves from their computed edges
        // and are placed by their top-left corner only, so their sizes are
        // exactly the layout's, free of rounding from the rect's edges.
        if (clip != null)
          Positioned(
            key: const ValueKey(_Layer.clip),
            left: clip.left,
            top: clip.top,
            child: Transform.translate(
              offset: Offset(frame.clipShift, 0),
              child: Transform.scale(
                scale: frame.clipScale,
                child: PostDeeFade(
                  opacity: _unit(frame.clipOpacity),
                  child: PostDeeArtClip(
                    key: OnboardingStoryArt.clipKey,
                    height: frame.clipHeight,
                    played: parts.played,
                    playScale: parts.playScale,
                    playOpacity: parts.playOpacity,
                    playKey: OnboardingStoryArt.playKey,
                    scrubberKey: OnboardingStoryArt.scrubberKey,
                  ),
                ),
              ),
            ),
          ),
        for (var i = 0; i < frame.logos.length; i++)
          Positioned(
            key: ValueKey(i),
            left: frame.logos[i].left,
            top: frame.logos[i].top,
            child: Transform.scale(
              scale: parts.logoScale[i],
              child: PostDeeFade(
                opacity: _unit(parts.logoOpacity[i]),
                child: PostDeeArtLogo(
                  key: OnboardingStoryArt.logoKey(channels[i]),
                  platform: channels[i],
                  size: frame.logoSizes[i],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

double _unit(double value) => value.clamp(0.0, 1.0).toDouble();

/// Keys of the art's layers (the logos are keyed by their index).
enum _Layer { content, ground, grid, week, clip, done, waiting }

/// Step 3's card: weekday initials, day cells and the two status marks.
class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.layout, required this.parts});

  final OnboardingWeekLayout layout;
  final _Parts parts;

  /// Weekday initials from Flutter's own date symbols for the language the
  /// onboarding copy uses, rotated to start on Monday like the Calendar tab.
  static List<String> _weekdayInitials(BuildContext context) {
    final thai = onboardingUsesThai(context);
    final localeCode = Localizations.localeOf(context).languageCode;
    // Thai symbols only when the onboarding copy is Thai; English and any
    // unregistered locale use the default English initials.
    final language = postDeeUiLanguageFor(localeCode);
    final useLocaleSymbols = language != null &&
        language.code != 'en' &&
        (language.code != 'th' || thai);
    final sundayFirst = useLocaleSymbols
        ? MaterialLocalizations.of(context).narrowWeekdays
        : const DefaultMaterialLocalizations().narrowWeekdays;
    return [...sundayFirst.skip(1), sundayFirst.first];
  }

  Color get _todayFill => parts.tint >= 1
      ? AppTheme.mint
      : parts.tint <= 0
          ? AppTheme.glassDeep
          : Color.lerp(AppTheme.glassDeep, AppTheme.mint, parts.tint)!;

  @override
  Widget build(BuildContext context) {
    final initials = _weekdayInitials(context);
    final labelStyle = AppTheme.uiFont(
      fontSize: _labelSize,
      color: AppTheme.textMuted,
    ).copyWith(height: _labelLineHeight);
    final radius = BorderRadius.circular(layout.cellRadius);
    final done = layout.done;
    final waiting = layout.waiting;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: layout.card,
          child: Container(
            key: OnboardingStoryArt.cardKey,
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: AppTheme.border, width: _stroke),
            ),
          ),
        ),
        for (var day = 0; day < 7; day++)
          Positioned.fromRect(
            rect: layout.labels[day],
            child: Text(initials[day],
                key: OnboardingStoryArt.weekdayKey(day),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                textAlign: TextAlign.center,
                style: labelStyle),
          ),
        for (var day = 0; day < 7; day++)
          Positioned.fromRect(
            rect: layout.cells[day],
            child: Container(
              key: OnboardingStoryArt.dayKey(day),
              decoration: BoxDecoration(
                color: day == _today ? _todayFill : AppTheme.glassDeep,
                borderRadius: radius,
              ),
            ),
          ),
        if (done != null && parts.doneOpacity > 0)
          Positioned.fromRect(
            key: const ValueKey(_Layer.done),
            rect: done,
            child: Transform.scale(
              scale: parts.doneScale,
              child: PostDeeFade(
                opacity: _unit(parts.doneOpacity),
                child: Icon(
                  Icons.check_circle_outline,
                  key: OnboardingStoryArt.doneKey,
                  size: layout.markSize,
                  color: AppTheme.statusDoneInk,
                ),
              ),
            ),
          ),
        if (waiting != null && parts.waitingOpacity > 0)
          Positioned.fromRect(
            key: const ValueKey(_Layer.waiting),
            rect: waiting,
            child: PostDeeFade(
              opacity: _unit(parts.waitingOpacity),
              child: Icon(
                Icons.schedule,
                key: OnboardingStoryArt.waitingKey,
                size: layout.markSize,
                color: AppTheme.statusWaitingInk,
              ),
            ),
          ),
      ],
    );
  }
}

// ---- The picture between steps ----

// Page 0 -> 1 (step 1 to step 2).
/// The clip appears over this last share of the segment.
const _clipArriveFrom = 0.5;

/// How far left of its place the clip starts, in logical pixels. It never
/// starts outside the slot.
const _clipSlide = 20.0;

// Page 1 -> 2 (step 2 to step 3).
/// The clip has faded out by this share of the segment.
const _clipLeaveBy = 1 / 3;
const _clipLeaveScale = 0.9;

/// The mint ground has faded out by this share of the segment.
const _groundLeaveBy = 0.5;

/// The week card fades in and rises over this part of the segment.
const _cardArriveFrom = 0.2;
const _cardArriveSpan = 0.5;
const _cardRise = AppTheme.spaceSm;

/// Each logo travels over this share of the segment, the next one starting
/// this much later.
const _logoTravelSpan = 0.7;
const _logoTravelStagger = 0.1;

/// Progress through the part of a segment that starts at [from] and lasts
/// [span], clamped to 0..1.
double _share(double t, double from, double span) =>
    ((t - from) / span).clamp(0.0, 1.0).toDouble();

/// What the art shows at one page position, before any beat.
class _StoryFrame {
  const _StoryFrame({
    required this.content,
    required this.logos,
    required this.logoSizes,
    this.ground,
    this.groundRadius = 0,
    this.groundOpacity = 0,
    this.grid,
    this.clip,
    this.clipHeight = 0,
    this.clipOpacity = 0,
    this.clipScale = 1,
    this.clipShift = 0,
    this.week,
    this.cardOpacity = 0,
    this.cardRise = 0,
  });

  final Rect content;

  /// Where each logo slot sits; [logoSizes] carries its exact edge.
  final List<Rect> logos;
  final List<double> logoSizes;
  final Rect? ground;
  final double groundRadius;
  final double groundOpacity;
  final Rect? grid;
  final Rect? clip;
  final double clipHeight;
  final double clipOpacity;
  final double clipScale;
  final double clipShift;
  final OnboardingWeekLayout? week;
  final double cardOpacity;
  final double cardRise;

  static _StoryFrame at(double page, Size size) {
    final gathered = OnboardingArtLayout.gathered(size);
    final widened = OnboardingArtLayout.clipWithChannels(size);
    final clip = widened.clip!;
    if (page <= 1) {
      // The ground and the logos interpolate together, so the logos stay
      // locked to the ground while it widens.
      final t = page;
      final ground = Rect.lerp(gathered.ground, widened.ground, t)!;
      final arrive = PostDeeMotion.enter
          .transform(_share(t, _clipArriveFrom, 1 - _clipArriveFrom));
      final logoSize = lerpDouble(gathered.logoSize, widened.logoSize, t)!;
      return _StoryFrame(
        content: ground,
        ground: ground,
        groundRadius:
            lerpDouble(gathered.groundRadius, widened.groundRadius, t)!,
        groundOpacity: 1,
        grid: Rect.lerp(gathered.grid, widened.grid, t),
        clip: arrive > 0 ? clip : null,
        clipHeight: widened.clipHeight,
        clipOpacity: arrive,
        clipShift: -math.min(_clipSlide, clip.left) * (1 - arrive),
        logos: [
          for (var i = 0; i < gathered.logos.length; i++)
            Rect.lerp(gathered.logos[i], widened.logos[i], t)!,
        ],
        logoSizes: List.filled(gathered.logos.length, logoSize),
      );
    }
    final t = page - 1;
    final planned = OnboardingArtLayout.plannedWeek(size);
    final groundOpacity =
        1 - PostDeeMotion.exit.transform(_share(t, 0, _groundLeaveBy));
    final leave = _share(t, 0, _clipLeaveBy);
    final clipOpacity = 1 - PostDeeMotion.exit.transform(leave);
    final card = PostDeeMotion.enter
        .transform(_share(t, _cardArriveFrom, _cardArriveSpan));
    // Each logo travels on an ease-out over its own part of the segment,
    // one after the other in reading order.
    final travel = [
      for (var i = 0; i < widened.logos.length; i++)
        PostDeeMotion.enter
            .transform(_share(t, i * _logoTravelStagger, _logoTravelSpan)),
    ];
    return _StoryFrame(
      content: Rect.lerp(widened.content, planned.content, t)!,
      ground: groundOpacity > 0 ? widened.ground : null,
      groundRadius: widened.groundRadius,
      groundOpacity: groundOpacity,
      clip: clipOpacity > 0 ? clip : null,
      clipHeight: widened.clipHeight,
      clipOpacity: clipOpacity,
      clipScale:
          lerpDouble(1, _clipLeaveScale, PostDeeMotion.enter.transform(leave))!,
      week: card > 0 ? planned.week : null,
      cardOpacity: card,
      cardRise: _cardRise * (1 - card),
      logos: [
        for (var i = 0; i < travel.length; i++)
          Rect.lerp(widened.logos[i], planned.logos[i], travel[i])!,
      ],
      logoSizes: [
        for (final share in travel)
          lerpDouble(widened.logoSize, planned.logoSize, share)!,
      ],
    );
  }
}

// ---- Beats ----

/// The resting share of the clip's scrubber (a 2:3 split).
const _restPlayed = 0.4;

/// Beat-driven paint values; the defaults are the resting picture.
class _Parts {
  double groundOpacity = 1;
  double groundScale = 1;
  final logoOpacity = List<double>.filled(4, 1);
  final logoScale = List<double>.filled(4, 1);
  double playOpacity = 1;
  double playScale = 1;
  double played = _restPlayed;
  double tint = 1;
  double doneOpacity = 1;
  double doneScale = 1;
  double waitingOpacity = 1;
}

double _ms(Duration duration) =>
    duration.inMicroseconds / Duration.microsecondsPerMillisecond;

double _ease(double ms, double length) =>
    PostDeeMotion.enter.transform((ms / length).clamp(0.0, 1.0).toDouble());

/// The value of [spring] from [from] to [to] (starting at [velocity]) after
/// [ms], or exactly [to] once it has settled.
double _springAt(
    SpringDescription spring, double from, double to, double velocity, double ms) {
  final simulation = SpringSimulation(spring, from, to, velocity);
  final seconds = ms / 1000;
  return simulation.isDone(seconds) ? to : simulation.x(seconds);
}

/// How long [spring] takes to settle, in milliseconds.
double _springMs(SpringDescription spring, double from, double to,
    [double velocity = 0]) {
  final simulation = SpringSimulation(spring, from, to, velocity);
  var ms = 0;
  while (ms < 5000 && !simulation.isDone(ms / 1000)) {
    ms++;
  }
  return ms.toDouble();
}

/// First appearance of step 1: the mint square fades in while it settles
/// from 0.94, then the four logos pop in, in reading order.
abstract final class _IntroBeat {
  static const groundFrom = 0.94;
  static const logoFrom = 0.6;
  static const logoStaggerMs = 80.0;
  static final groundFadeMs = _ms(PostDeeMotion.stateChange);
  static final logoStartMs = _ms(PostDeeMotion.stateChange);
  static final logoFadeMs = _ms(PostDeeMotion.stateExit);

  static final totalMs = math.max(
    _springMs(PostDeeSprings.settle, groundFrom, 1),
    logoStartMs +
        3 * logoStaggerMs +
        math.max(logoFadeMs, _springMs(PostDeeSprings.pop, logoFrom, 1)),
  );

  static void apply(_Parts parts, double ms) {
    parts.groundOpacity = _ease(ms, groundFadeMs);
    parts.groundScale = _springAt(PostDeeSprings.settle, groundFrom, 1, 0, ms);
    for (var i = 0; i < 4; i++) {
      final local = ms - logoStartMs - i * logoStaggerMs;
      parts.logoOpacity[i] = local <= 0 ? 0 : _ease(local, logoFadeMs);
      parts.logoScale[i] = local <= 0
          ? logoFrom
          : _springAt(PostDeeSprings.pop, logoFrom, 1, 0, local);
    }
  }
}

/// Arriving on step 2: the play mark pops, the scrubber plays through and
/// each logo acknowledges as the fill passes it, then the scrubber eases
/// back to rest. Nothing travels between the clip and the logos.
abstract final class _ClipBeat {
  static const playFrom = 0.6;
  static const fillMs = 1000.0;
  static const holdMs = 200.0;
  static const returnMs = 400.0;
  static const pulsePeak = 1.1;

  /// Gentle ease-in-out for the playback bar (not a spring).
  static const fillCurve = Cubic(0.45, 0, 0.55, 1);
  static final playFadeMs = _ms(PostDeeMotion.stateExit);

  /// When the fill passes 25, 50, 75 and 100%.
  static final List<double> ackMs = [
    for (var mark = 1; mark <= 4; mark++) fillMs * _inverseFill(mark / 4),
  ];

  /// Starting velocity that makes a logo's pulse peak at [pulsePeak].
  static final double pulseVelocity = () {
    final unit = SpringSimulation(PostDeeSprings.pop, 0, 0, 1);
    var peak = 0.0;
    for (var ms = 0; ms <= 500; ms++) {
      peak = math.max(peak, unit.x(ms / 1000));
    }
    return (pulsePeak - 1) / peak;
  }();

  static final totalMs = [
    fillMs + holdMs + returnMs,
    ackMs.last + _springMs(PostDeeSprings.pop, 1, 1, pulseVelocity),
    _springMs(PostDeeSprings.pop, playFrom, 1),
    playFadeMs,
  ].reduce(math.max);

  static double _inverseFill(double share) {
    if (share >= 1) return 1;
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 40; i++) {
      final mid = (low + high) / 2;
      if (fillCurve.transform(mid) < share) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return high;
  }

  static void apply(_Parts parts, double ms) {
    parts.playOpacity = _ease(ms, playFadeMs);
    parts.playScale = _springAt(PostDeeSprings.pop, playFrom, 1, 0, ms);
    if (ms < fillMs) {
      parts.played = fillCurve.transform(ms / fillMs);
    } else if (ms < fillMs + holdMs) {
      parts.played = 1;
    } else {
      parts.played =
          lerpDouble(1, _restPlayed, _ease(ms - fillMs - holdMs, returnMs))!;
    }
    for (var i = 0; i < 4; i++) {
      parts.logoScale[i] = ms < ackMs[i]
          ? 1
          : _springAt(PostDeeSprings.pop, 1, 1, pulseVelocity, ms - ackMs[i]);
    }
  }
}

/// Arriving on step 3: today's cell takes its mint tint, Monday's check pops
/// in and Wednesday's clock fades in just after.
abstract final class _MarksBeat {
  static const checkFrom = 0.6;
  static const waitingDelayMs = 120.0;
  static final tintMs = _ms(PostDeeMotion.stateChange);
  static final checkFadeMs = _ms(PostDeeMotion.stateExit);
  static final waitingFadeMs = _ms(PostDeeMotion.stateChange);

  static final totalMs = [
    tintMs,
    checkFadeMs,
    _springMs(PostDeeSprings.pop, checkFrom, 1),
    waitingDelayMs + waitingFadeMs,
  ].reduce(math.max);

  static void apply(_Parts parts, double ms) {
    parts.tint = _ease(ms, tintMs);
    parts.doneOpacity = _ease(ms, checkFadeMs);
    parts.doneScale = _springAt(PostDeeSprings.pop, checkFrom, 1, 0, ms);
    final waiting = ms - waitingDelayMs;
    parts.waitingOpacity = waiting <= 0 ? 0 : _ease(waiting, waitingFadeMs);
  }
}
