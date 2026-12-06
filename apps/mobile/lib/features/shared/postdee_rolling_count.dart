import 'dart:ui' show ClipOp;

import 'package:flutter/material.dart';

import '../../core/motion/postdee_motion_tokens.dart';
import 'postdee_line_breaks.dart';
import 'postdee_spring_motion.dart';

/// A balance sentence whose number rolls to its new value when the balance
/// changes while it is on screen.
///
/// Layout and semantics are always the final sentence: an ordinary [Text]
/// built from [text] for [value], with [textKey], so finders and screen
/// readers only ever see the real, current balance. During a roll that text
/// is laid out but not painted, and a foreground painter draws the frame:
/// the sentence stays still and only the digits that differ slide about
/// 0.6 of a line and fade, the old digit leaving and the new one arriving
/// (from above when the balance went down, from below when it went up).
/// Digits are matched by place from the right; when the two numbers have a
/// different count of digits the whole number rolls as one unit. The old
/// value fades out before halfway and shrinks to the new value's
/// width when it is wider, so it never covers the words beside it. Only the
/// old and the new value are ever drawn, never the numbers in between.
///
/// Nothing moves on first build, on a rebuild with the same [value] or when
/// only the words change (a language switch). Reduced motion, a muted
/// ticker or [animate] set to false show the new sentence at once and
/// schedule no frames. When the number cannot be found exactly once in the
/// old or the new sentence, the sentence simply changes.
///
/// The style gets [FontFeature.tabularFigures], but the bundled Anuphan font
/// has no tabular digits today (no `tnum` table), so the stillness of the
/// line comes from the fixed layout box, not from equal digit widths.
class PostDeeRollingCount extends StatefulWidget {
  const PostDeeRollingCount({
    super.key,
    required this.value,
    required this.text,
    this.textKey,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.animate = true,
  });

  /// The balance.
  final int value;

  /// The whole localized sentence for a value.
  final String Function(int value) text;

  /// Key of the [Text] that shows the sentence.
  final Key? textKey;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool animate;

  @override
  State<PostDeeRollingCount> createState() => _PostDeeRollingCountState();
}

/// Which digits of a roll from one balance to another move.
@visibleForTesting
class PostDeeRollDigits {
  const PostDeeRollDigits({
    required this.from,
    required this.to,
    required this.wholeNumber,
    required this.changed,
    required this.wentDown,
  });

  final String from;
  final String to;

  /// The two numbers have a different count of digits, so the whole number
  /// rolls as one unit.
  final bool wholeNumber;

  /// Indexes into [to] of the digits that differ (empty for [wholeNumber]).
  final List<int> changed;

  /// The balance went down, so the new digits come from above.
  final bool wentDown;
}

/// The digits that move when a balance rolls from [from] to [to].
@visibleForTesting
PostDeeRollDigits postDeeRollDigits(int from, int to) {
  final old = '$from';
  final next = '$to';
  final whole = old.length != next.length;
  return PostDeeRollDigits(
    from: old,
    to: next,
    wholeNumber: whole,
    changed: whole
        ? const []
        : [
            for (var i = 0; i < next.length; i++)
              if (old[i] != next[i]) i,
          ],
    wentDown: to < from,
  );
}

bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;

/// Where [value] stands in [sentence] as a whole number (not part of a
/// longer run of digits), or -1 unless it stands there exactly once.
@visibleForTesting
int postDeeFindNumber(String sentence, int value) {
  if (value < 0) return -1;
  final digits = '$value';
  var found = -1;
  var start = sentence.indexOf(digits);
  while (start >= 0) {
    final end = start + digits.length;
    final bounded =
        (start == 0 || !_isDigit(sentence.codeUnitAt(start - 1))) &&
            (end == sentence.length || !_isDigit(sentence.codeUnitAt(end))) &&
            // "1,000" or "1.5" is not the plain number either.
            !(end + 1 < sentence.length &&
                (sentence[end] == ',' || sentence[end] == '.') &&
                _isDigit(sentence.codeUnitAt(end + 1))) &&
            !(start >= 2 &&
                (sentence[start - 1] == ',' || sentence[start - 1] == '.') &&
                _isDigit(sentence.codeUnitAt(start - 2)));
    if (bounded) {
      if (found >= 0) return -1;
      found = start;
    }
    start = sentence.indexOf(digits, start + 1);
  }
  return found;
}

class _PostDeeRollingCountState extends State<PostDeeRollingCount>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  PostDeeRollDigits? _roll;

  bool get _motionAllowed =>
      postDeeMotionAllowed(context, animate: widget.animate);

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(vsync: this, duration: PostDeeMotion.countRoll)
          ..addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted && _roll != null) {
      setState(() => _roll = null);
    }
  }

  /// Back to the plain final text with nothing running. Callers outside a
  /// rebuild wrap this in setState.
  void _stop() {
    _controller.stop();
    _roll = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also registers the dependencies, so a later change lands here.
    if (!_motionAllowed) _stop();
  }

  @override
  void didUpdateWidget(covariant PostDeeRollingCount oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_motionAllowed) {
      _stop();
      return;
    }
    if (widget.value == oldWidget.value) return;
    final from = oldWidget.value;
    final to = widget.value;
    if (postDeeFindNumber(widget.text(to), to) < 0 ||
        postDeeFindNumber(oldWidget.text(from), from) < 0) {
      _stop();
      return;
    }
    _roll = postDeeRollDigits(from, to);
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  TextStyle get _style {
    final style = widget.style ?? const TextStyle();
    return style.copyWith(fontFeatures: [
      ...?style.fontFeatures,
      const FontFeature.tabularFigures(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final style = _style;
    final sentence = widget.text(widget.value);
    // Found again on every build, so new words for the same number (a
    // language switch mid-roll) keep the digits in place.
    final newStart =
        _roll == null ? -1 : postDeeFindNumber(sentence, widget.value);
    final roll = newStart < 0 ? null : _roll;
    CustomPainter? painter;
    if (roll != null) {
      final defaults = DefaultTextStyle.of(context);
      var effective = defaults.style.merge(style);
      if (MediaQuery.boldTextOf(context)) {
        effective =
            effective.merge(const TextStyle(fontWeight: FontWeight.bold));
      }
      final overflow = widget.overflow ?? effective.overflow ?? defaults.overflow;
      painter = _RollPainter(
        progress: _controller,
        digits: roll,
        newStart: newStart,
        sentence: sentence,
        style: effective,
        textAlign: widget.textAlign ?? defaults.textAlign ?? TextAlign.start,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: widget.maxLines ?? defaults.maxLines,
        ellipsis: overflow == TextOverflow.ellipsis ? '…' : null,
        softWrap: defaults.softWrap,
        textWidthBasis: defaults.textWidthBasis,
        textHeightBehavior: defaults.textHeightBehavior ??
            DefaultTextHeightBehavior.maybeOf(context),
      );
    }
    return CustomPaint(
      foregroundPainter: painter,
      child: Opacity(
        opacity: roll == null ? 1 : 0,
        alwaysIncludeSemantics: true,
        child: PostDeeBalancedWrap(child: Text(
          sentence,
          key: widget.textKey,
          style: style,
          textAlign: widget.textAlign,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
        )),
      ),
    );
  }
}

/// Paints one frame of a roll over the hidden final text.
class _RollPainter extends CustomPainter {
  _RollPainter({
    required this.progress,
    required this.digits,
    required this.newStart,
    required this.sentence,
    required this.style,
    required this.textAlign,
    required this.textDirection,
    required this.textScaler,
    required this.locale,
    required this.maxLines,
    required this.ellipsis,
    required this.softWrap,
    required this.textWidthBasis,
    required this.textHeightBehavior,
  }) : super(repaint: progress);

  /// How far a moving digit slides, as a share of the line height.
  static const _travel = .6;

  /// Share of the roll after which the old value has faded out.
  static const _oldFade = .45;

  final Animation<double> progress;
  final PostDeeRollDigits digits;

  /// Where the new number stands in [sentence].
  final int newStart;
  final String sentence;
  final TextStyle style;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final Locale? locale;
  final int? maxLines;
  final String? ellipsis;
  final bool softWrap;
  final TextWidthBasis textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;

  TextPainter _painter(String text, TextStyle style, {int? maxLines}) =>
      TextPainter(
        text: TextSpan(text: text, style: style),
        textAlign: textAlign,
        textDirection: textDirection,
        textScaler: textScaler,
        locale: locale,
        maxLines: maxLines,
        ellipsis: ellipsis,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
      );

  /// Draws [glyphs] centred on [centerX] with its baseline at [baseline],
  /// shrunk to [slotWidth] when it is wider (an old value with more or
  /// wider digits than the new one), so it never covers its neighbours.
  void _paintGlyphs(Canvas canvas, String glyphs, double centerX,
      double baseline, double opacity, double slotWidth) {
    if (opacity <= 0) return;
    final color = style.color ?? const Color(0xFF000000);
    final glyphPainter = TextPainter(
      text: TextSpan(
        text: glyphs,
        style: style.copyWith(color: color.withValues(alpha: color.a * opacity)),
      ),
      textDirection: textDirection,
      textScaler: textScaler,
      locale: locale,
      maxLines: 1,
      textHeightBehavior: textHeightBehavior,
    )..layout();
    final glyphBaseline =
        glyphPainter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final width = glyphPainter.width;
    final fit = width > slotWidth && width > 0 ? slotWidth / width : 1.0;
    canvas.save();
    canvas.translate(centerX, baseline);
    if (fit < 1) canvas.scale(fit);
    glyphPainter.paint(canvas, Offset(-width / 2, -glyphBaseline));
    canvas.restore();
    glyphPainter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final text = _painter(sentence, style, maxLines: maxLines);
    final widthMatters = softWrap || ellipsis != null;
    text.layout(
      minWidth: size.width,
      maxWidth: widthMatters ? size.width : double.infinity,
    );
    try {
      _paintFrame(canvas, size, text);
    } finally {
      text.dispose();
    }
  }

  void _paintFrame(Canvas canvas, Size size, TextPainter text) {
    final start = newStart;
    final boxes = <Rect>[];
    for (var i = 0; i < digits.to.length; i++) {
      final found = text.getBoxesForSelection(
          TextSelection(baseOffset: start + i, extentOffset: start + i + 1));
      if (found.length != 1) break;
      boxes.add(found.single.toRect());
    }
    final lines = text.computeLineMetrics();
    LineMetrics? line;
    if (boxes.length == digits.to.length && boxes.isNotEmpty) {
      final middle = boxes.first.center.dy;
      for (final metrics in lines) {
        final top = metrics.baseline - metrics.ascent;
        final bottom = metrics.baseline + metrics.descent;
        if (middle >= top && middle <= bottom) {
          line = metrics;
          break;
        }
      }
    }
    final sameLine = line != null &&
        boxes.every((box) => (box.center.dy - boxes.first.center.dy).abs() < 1);
    // Anything unexpected (a wrapped or cut-off number, a line break that
    // differs from the real text) paints the final sentence as it is.
    if (!sameLine || (text.height - size.height).abs() > .5) {
      text.paint(canvas, Offset.zero);
      return;
    }

    final band = Rect.fromLTRB(0, line.baseline - line.ascent, size.width,
        line.baseline + line.descent);
    final moving = digits.wholeNumber
        ? [boxes.reduce((a, b) => a.expandToInclude(b))]
        : [for (final index in digits.changed) boxes[index]];

    // The still part of the sentence, with the moving digits cut out.
    canvas.save();
    for (final box in moving) {
      canvas.clipRect(Rect.fromLTRB(box.left, band.top, box.right, band.bottom),
          clipOp: ClipOp.difference);
    }
    text.paint(canvas, Offset.zero);
    canvas.restore();

    final progressValue = progress.value.clamp(0.0, 1.0);
    final t = PostDeeMotion.enter.transform(progressValue);
    // The old value is gone before halfway, so its ghost does not
    // linger under the line while the new one lands.
    final oldOpacity = (1 - progressValue / _oldFade).clamp(0.0, 1.0);
    final shift = _travel * band.height;
    // The new digit arrives from above when the balance went down.
    final side = digits.wentDown ? -1.0 : 1.0;
    final oldOffset = -side * shift * t;
    final newOffset = side * shift * (1 - t);
    final baseline = line.baseline;

    canvas.save();
    canvas.clipRect(band);
    if (digits.wholeNumber) {
      final slot = moving.single;
      _paintGlyphs(canvas, digits.from, slot.center.dx, baseline + oldOffset,
          oldOpacity, slot.width);
      _paintGlyphs(canvas, digits.to, slot.center.dx, baseline + newOffset, t,
          double.infinity);
    } else {
      for (final index in digits.changed) {
        final slot = boxes[index];
        _paintGlyphs(canvas, digits.from[index], slot.center.dx,
            baseline + oldOffset, oldOpacity, slot.width);
        _paintGlyphs(canvas, digits.to[index], slot.center.dx,
            baseline + newOffset, t, double.infinity);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RollPainter oldDelegate) =>
      oldDelegate.digits != digits ||
      oldDelegate.newStart != newStart ||
      oldDelegate.sentence != sentence ||
      oldDelegate.style != style ||
      oldDelegate.textAlign != textAlign ||
      oldDelegate.textDirection != textDirection ||
      oldDelegate.textScaler != textScaler ||
      oldDelegate.locale != locale ||
      oldDelegate.maxLines != maxLines ||
      oldDelegate.ellipsis != ellipsis ||
      oldDelegate.softWrap != softWrap ||
      oldDelegate.textWidthBasis != textWidthBasis ||
      oldDelegate.textHeightBehavior != textHeightBehavior;
}
