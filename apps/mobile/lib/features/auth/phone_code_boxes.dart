import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_spring_motion.dart';

/// How many digits an SMS code has.
const phoneCodeLength = 6;

/// The SMS code shown as six boxes over one real, invisible [TextField].
///
/// The field keeps doing the work: the keyboard, pasting a whole code, the
/// screen reader (it keeps its [label] and [hintText]) and tests that call
/// `enterText` on [fieldKey]. It covers the boxes, so a tap anywhere on them
/// focuses it, and its own text, caret and decoration are never painted.
///
/// A digit the seller just typed pops in once. Digits that arrive together
/// (a paste or an autofilled SMS) pop together as one beat; digits already
/// there when the boxes are built never pop. Each increase of [refusals]
/// while mounted shakes the row once over [PostDeeMotion.inputShake] and
/// gives the boxes the danger border until the code is edited.
class PhoneCodeBoxes extends StatefulWidget {
  const PhoneCodeBoxes({
    super.key,
    required this.controller,
    required this.fieldKey,
    required this.label,
    required this.hintText,
    this.enabled = true,
    this.refusals = 0,
  });

  final TextEditingController controller;
  final Key fieldKey;
  final Widget label;
  final String hintText;
  final bool enabled;

  /// How many confirm attempts have been refused so far.
  final int refusals;

  @override
  State<PhoneCodeBoxes> createState() => _PhoneCodeBoxesState();
}

class _PhoneCodeBoxesState extends State<PhoneCodeBoxes>
    with SingleTickerProviderStateMixin {
  static const _boxHeight = 52.0;
  static const _maxBoxWidth = 56.0;

  // Sideways offsets at each fifth of the shake, from the approved sample.
  static const _shakeStops = <double>[0, -7, 6, -4, 3, 0];

  late final AnimationController _shake;
  final _focus = FocusNode();
  final _pops = List<int>.filled(phoneCodeLength, 0);
  late String _text;
  bool _refused = false;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: PostDeeMotion.inputShake,
    );
    _text = widget.controller.text;
    widget.controller.addListener(_handleCode);
    _focus.addListener(_handleFocus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!postDeeMotionAllowed(context)) _settleShake();
  }

  @override
  void didUpdateWidget(covariant PhoneCodeBoxes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_handleCode);
      widget.controller.addListener(_handleCode);
      _text = widget.controller.text;
    }
    if (widget.refusals > oldWidget.refusals) {
      _refused = true;
      if (postDeeMotionAllowed(context)) {
        _shake.forward(from: 0);
      } else {
        _settleShake();
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleCode);
    _focus.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _settleShake() {
    _shake.stop();
    _shake.value = 0;
  }

  void _handleFocus() => setState(() {});

  void _handleCode() {
    final text = widget.controller.text;
    if (text == _text) return; // Only the selection moved.
    final before = _text;
    _text = text;
    setState(() {
      _refused = false;
      for (var i = 0; i < text.length && i < phoneCodeLength; i++) {
        if (i >= before.length || before[i] != text[i]) _pops[i] += 1;
      }
    });
  }

  /// The next digit always goes into the next empty box, wherever the tap
  /// landed in the invisible text.
  void _moveCaretToEnd() {
    final end = widget.controller.text.length;
    widget.controller.selection = TextSelection.collapsed(offset: end);
  }

  double _shakeOffset(double t) {
    if (t <= 0 || t >= 1) return 0;
    final scaled = t * (_shakeStops.length - 1);
    final i = scaled.floor();
    final local = Curves.easeInOut.transform(scaled - i);
    return lerpDouble(_shakeStops[i], _shakeStops[i + 1], local)!;
  }

  Widget _box(int index, String text, int next) {
    final digit = index < text.length ? text[index] : null;
    final Color edge;
    final double edgeWidth;
    if (_refused) {
      edge = AppTheme.danger;
      edgeWidth = 2;
    } else if (index == next) {
      edge = AppTheme.accentCyanInk;
      edgeWidth = 2;
    } else {
      edge = AppTheme.border;
      edgeWidth = 1;
    }
    Widget? content;
    if (digit != null) {
      content = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          digit,
          maxLines: 1,
          style: TextStyle(
            fontSize: AppTheme.fontTitle,
            fontWeight: FontWeight.w600,
            height: 1.2,
            color: AppTheme.textPrimary,
          ),
        ),
      );
      if (_pops[index] > 0) {
        content = PostDeeSpringPop(
          key: ValueKey('phone-code-pop-$index-${_pops[index]}'),
          child: content,
        );
      }
    }
    return Expanded(
      child: SizedBox(
        key: ValueKey('phone-code-box-$index'),
        height: _boxHeight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppTheme.glassDeep,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(color: edge, width: edgeWidth),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spaceXs),
            child: Center(child: content),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    final next =
        _focus.hasFocus && text.length < phoneCodeLength ? text.length : -1;
    return Stack(
      children: [
        ExcludeSemantics(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: phoneCodeLength * _maxBoxWidth +
                    (phoneCodeLength - 1) * AppTheme.spaceSm,
              ),
              child: AnimatedBuilder(
                animation: _shake,
                builder: (context, child) => Transform.translate(
                  key: const ValueKey('phone-code-shake'),
                  offset: Offset(_shakeOffset(_shake.value), 0),
                  transformHitTests: false,
                  child: child,
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < phoneCodeLength; i++) ...[
                      if (i > 0) const SizedBox(width: AppTheme.spaceSm),
                      _box(i, text, next),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        // Invisible but still focusable, tappable and read aloud. It keeps
        // its own height (at least the row's), so its label still lays out
        // whole at large text sizes; the stack only takes taps on the row.
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          child: Opacity(
            opacity: 0,
            alwaysIncludeSemantics: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _boxHeight),
              child: TextField(
                key: widget.fieldKey,
                enabled: widget.enabled,
                controller: widget.controller,
                focusNode: _focus,
                keyboardType: TextInputType.number,
                maxLength: phoneCodeLength,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                // The boxes show where the next digit goes; a hidden caret
                // would only keep a blink timer running.
                showCursor: false,
                onTap: _moveCaretToEnd,
                decoration: InputDecoration(
                  label: widget.label,
                  hintText: widget.hintText,
                  counterText: '',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The line under the code boxes. It always keeps one line of room, so a
/// one-line error never moves the confirm button, and a new message fades in
/// over [PostDeeMotion.stateChange]. A longer message may still grow it.
class PhoneCodeErrorLine extends StatefulWidget {
  const PhoneCodeErrorLine({
    super.key,
    required this.message,
    required this.style,
    this.child,
  });

  /// The message being shown; a change to a new message fades it in.
  final String? message;

  /// Style of [child], used to reserve exactly one of its lines.
  final TextStyle style;

  /// The message as shown, or null when there is none.
  final Widget? child;

  @override
  State<PhoneCodeErrorLine> createState() => _PhoneCodeErrorLineState();
}

class _PhoneCodeErrorLineState extends State<PhoneCodeErrorLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
      vsync: this,
      duration: PostDeeMotion.stateChange,
      value: 1,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!postDeeMotionAllowed(context)) _settle();
  }

  @override
  void didUpdateWidget(covariant PhoneCodeErrorLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.message == null || widget.message == oldWidget.message) return;
    if (postDeeMotionAllowed(context)) {
      _fade.forward(from: 0);
    } else {
      _settle();
    }
  }

  void _settle() {
    _fade.stop();
    _fade.value = 1;
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    return Stack(
      children: [
        ExcludeSemantics(child: Text(' ', maxLines: 1, style: widget.style)),
        if (child != null)
          AnimatedBuilder(
            animation: _fade,
            child: child,
            builder: (context, child) => PostDeeFade(
              key: const ValueKey('phone-code-error-fade'),
              opacity: PostDeeMotion.enter.transform(_fade.value),
              child: child,
            ),
          ),
      ],
    );
  }
}
