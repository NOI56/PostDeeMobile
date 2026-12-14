import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';

/// Which Instagram screen [InstagramProAccountArt] draws, and what on it the
/// seller taps.
enum InstagramProAccountScreen {
  /// The profile with the professional dashboard under the name: what a
  /// professional account shows.
  dashboard,

  /// Step 1: the profile picture tab at the bottom right.
  profileTab,

  /// Step 2: the three-line menu at the top right of the profile.
  menuButton,

  /// Step 3: "Account type and tools" in the settings list.
  accountType,

  /// Step 4: "Switch to professional account".
  switchAccount,

  /// Step 5: Business or Creator.
  accountKind,
}

// The drawing's own size; the art scales it to the width it is given.
const double _phoneWidth = 168;
const double _phoneHeight = 300;
const double _bezel = 6;
const double _screenRadius = 22;
const double _blockRadius = 5;
const double _rowRadius = 8;
const double _labelSize = 10.5;
const double _dotSize = 17;
const double _ringWidth = 2.5;

/// A plain drawing of an Instagram screen for the professional-account guide
/// (owner pick 2026-12-14): solid grey shapes, the one thing to tap ringed in
/// the brand green with a tap dot, and no arrows or lines. It is drawn, not a
/// screenshot, so it does not age with Instagram's look; only the button the
/// seller looks for is written out, in Instagram's words for the app's
/// language. The caption beside it says the step, so screen readers skip it.
class InstagramProAccountArt extends StatelessWidget {
  const InstagramProAccountArt({
    super.key,
    required this.screen,
    this.width = 150,
  });

  final InstagramProAccountScreen screen;

  /// The drawn phone's width; its height follows the phone's shape.
  final double width;

  @override
  Widget build(BuildContext context) {
    final palette = _ArtPalette.of(Theme.of(context).brightness);
    return ExcludeSemantics(
      // The labels belong to the drawing, so larger system text must not
      // grow them out of it; the captions beside it carry the large text.
      child: MediaQuery.withNoTextScaling(
        child: SizedBox(
          width: width,
          height: width * _phoneHeight / _phoneWidth,
          child: FittedBox(
            child: SizedBox(
              width: _phoneWidth,
              height: _phoneHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.screen,
                  borderRadius: BorderRadius.circular(_screenRadius),
                  border: Border.all(color: palette.bezel, width: _bezel),
                ),
                child: ClipRRect(
                  borderRadius:
                      BorderRadius.circular(_screenRadius - _bezel),
                  child: _InstagramScreen(screen: screen, palette: palette),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArtPalette {
  const _ArtPalette({
    required this.screen,
    required this.bezel,
    required this.block,
    required this.softBlock,
    required this.ink,
    required this.link,
  });

  factory _ArtPalette.of(Brightness brightness) =>
      brightness == Brightness.dark
          ? const _ArtPalette(
              screen: Color(0xFF0B0C0C),
              bezel: Color(0xFF3A443E),
              block: Color(0xFF2A2E2C),
              softBlock: Color(0xFF1E2120),
              ink: Color(0xFFF1F3F2),
              link: Color(0xFF8EA2FF),
            )
          : const _ArtPalette(
              screen: Color(0xFFFFFFFF),
              bezel: Color(0xFF1F2622),
              block: Color(0xFFE4E7E5),
              softBlock: Color(0xFFEEF0EF),
              ink: Color(0xFF1C1F1D),
              link: Color(0xFF3F5FE0),
            );

  final Color screen;
  final Color bezel;
  final Color block;
  final Color softBlock;
  final Color ink;
  final Color link;
}

class _InstagramScreen extends StatelessWidget {
  const _InstagramScreen({required this.screen, required this.palette});

  final InstagramProAccountScreen screen;
  final _ArtPalette palette;

  @override
  Widget build(BuildContext context) {
    final body = switch (screen) {
      InstagramProAccountScreen.dashboard ||
      InstagramProAccountScreen.profileTab ||
      InstagramProAccountScreen.menuButton =>
        _profile(context),
      InstagramProAccountScreen.accountType => _settings(context),
      InstagramProAccountScreen.switchAccount => _accountTools(context),
      InstagramProAccountScreen.accountKind => _accountKind(),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [_bar(20, height: 5), _bar(20, height: 5)],
          ),
          const SizedBox(height: 6),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _bar(double width, {double height = 8, Color? color}) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: color ?? palette.block,
          borderRadius: BorderRadius.circular(_blockRadius),
        ),
      );

  Widget _label(BuildContext context, String thai, String english,
          {Color? color}) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          postDeeText(context, thai, english),
          maxLines: 1,
          softWrap: false,
          style: AppTheme.uiFont(
            fontSize: _labelSize,
            fontWeight: FontWeight.w600,
            color: color ?? palette.ink,
          ),
        ),
      );

  Widget _profile(BuildContext context) {
    final showsDashboard = screen == InstagramProAccountScreen.dashboard;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 24,
          child: Row(
            children: [
              _bar(64, height: 10, color: palette.ink),
              const Spacer(),
              _ArtTarget(
                on: screen == InstagramProAccountScreen.menuButton,
                centered: true,
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(height: 3),
                        _bar(15, height: 2.5, color: palette.ink),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              padding: const EdgeInsets.all(2.5),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [Color(0xFFF7B23B), Color(0xFFE1306C), Color(0xFF833AB4)],
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.block,
                  border: Border.all(color: palette.screen, width: 2),
                ),
              ),
            ),
            const SizedBox(width: 10),
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Column(
                  children: [
                    _bar(16, height: 9, color: palette.ink),
                    const SizedBox(height: 4),
                    _bar(26, height: 6),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Align(alignment: AlignmentDirectional.centerStart, child: _bar(50)),
        const SizedBox(height: 4),
        Align(alignment: AlignmentDirectional.centerStart, child: _bar(95)),
        if (showsDashboard) ...[
          const SizedBox(height: 8),
          _ArtTarget(
            on: true,
            child: Container(
              key: const ValueKey('instagram-pro-art-dashboard'),
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
              decoration: BoxDecoration(
                color: palette.softBlock,
                borderRadius: BorderRadius.circular(_rowRadius),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(context, 'แดชบอร์ดมืออาชีพ', 'Professional dashboard'),
                  const SizedBox(height: 4),
                  _bar(70, height: 5),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _bar(0, height: 20, color: palette.softBlock)),
            const SizedBox(width: 4),
            Expanded(child: _bar(0, height: 20, color: palette.softBlock)),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            maxWidth: _phoneWidth - 2 * _bezel,
            child: ClipRect(
              child: GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 1.5,
                crossAxisSpacing: 1.5,
                childAspectRatio: 3 / 4,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < 9; i++)
                    ColoredBox(
                        color: i.isOdd ? palette.softBlock : palette.block),
                ],
              ),
            ),
          ),
        ),
        Container(
          height: 30,
          decoration: BoxDecoration(
            color: palette.screen,
            border: Border(top: BorderSide(color: palette.block)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (var i = 0; i < 4; i++)
                _bar(14, height: 14, color: palette.ink.withValues(alpha: .75)),
              _ArtTarget(
                on: screen == InstagramProAccountScreen.profileTab,
                centered: true,
                circle: true,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.block,
                    border: Border.all(color: palette.ink, width: 2),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _header() => SizedBox(
        height: 26,
        child: Row(
          children: [
            Transform.rotate(
              angle: 0.785398,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: palette.ink, width: 2),
                    bottom: BorderSide(color: palette.ink, width: 2),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _bar(80, height: 9, color: palette.ink),
          ],
        ),
      );

  Widget _row(double width, {bool icon = true}) => SizedBox(
        height: 24,
        child: Row(
          children: [
            if (icon) ...[
              _bar(16, height: 16),
              const SizedBox(width: 8),
            ],
            _bar(width),
          ],
        ),
      );

  Widget _targetRow(BuildContext context, String thai, String english,
          {Color? color}) =>
      _ArtTarget(
        on: true,
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: AlignmentDirectional.centerStart,
          child: _label(context, thai, english, color: color),
        ),
      );

  Widget _section() => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: _bar(46, height: 6),
        ),
      );

  Widget _settings(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          const SizedBox(height: 4),
          _bar(0, height: 20, color: palette.softBlock),
          _section(),
          _row(80),
          _row(64),
          _section(),
          _targetRow(context, 'ประเภทบัญชีและเครื่องมือ', 'Account type and tools'),
          _row(74),
          _section(),
          _row(56),
          _row(84),
        ],
      );

  Widget _accountTools(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          _section(),
          _targetRow(context, 'เปลี่ยนเป็นบัญชีมืออาชีพ',
              'Switch to professional account',
              color: palette.link),
          _section(),
          _row(90, icon: false),
          _row(70, icon: false),
          _row(100, icon: false),
          _row(60, icon: false),
        ],
      );

  Widget _option({required bool picked}) => Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: palette.softBlock,
          borderRadius: BorderRadius.circular(_rowRadius),
        ),
        child: Row(
          children: [
            _bar(picked ? 44 : 58, color: palette.ink.withValues(alpha: .8)),
            const Spacer(),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: picked ? palette.ink : palette.block,
                  width: picked ? 4.5 : 2,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _accountKind() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _bar(96, height: 13, color: palette.ink),
          ),
          const SizedBox(height: 6),
          Align(alignment: AlignmentDirectional.centerStart, child: _bar(120, height: 6)),
          const SizedBox(height: 10),
          Row(
            children: [
              _bar(34, height: 16, color: palette.softBlock),
              const SizedBox(width: 5),
              _bar(38, height: 16, color: palette.ink),
              const SizedBox(width: 5),
              _bar(30, height: 16, color: palette.softBlock),
            ],
          ),
          const SizedBox(height: 12),
          _option(picked: false),
          const SizedBox(height: 6),
          _ArtTarget(on: true, centered: true, child: _option(picked: true)),
          const Spacer(),
          Container(
            height: 26,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: palette.link,
              borderRadius: BorderRadius.circular(_rowRadius),
            ),
          ),
        ],
      );
}

/// Rings [child] in the brand green and sets a tap dot on it when [on]: the
/// one thing to tap on the drawn screen.
class _ArtTarget extends StatelessWidget {
  const _ArtTarget({
    required this.on,
    required this.child,
    this.centered = false,
    this.circle = false,
  });

  final bool on;
  final Widget child;

  /// The dot sits on the middle instead of the right edge.
  final bool centered;

  /// The ring is round.
  final bool circle;

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    final dot = Container(
      width: _dotSize,
      height: _dotSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.accent,
        border: Border.all(color: Colors.white, width: _ringWidth),
        boxShadow: const [
          BoxShadow(color: Color(0x40000000), blurRadius: 5, offset: Offset(0, 2)),
        ],
      ),
    );
    return Stack(
      key: const ValueKey('instagram-pro-art-target'),
      // The ring takes the target's full width, so the dot sits on its edge.
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        Container(
          foregroundDecoration: BoxDecoration(
            shape: circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius:
                circle ? null : BorderRadius.circular(_rowRadius),
            border: Border.all(color: AppTheme.accent, width: _ringWidth),
          ),
          child: child,
        ),
        if (centered)
          Positioned.fill(child: Center(child: dot))
        else
          PositionedDirectional(
            end: -_dotSize / 2,
            top: 0,
            bottom: 0,
            child: Center(child: dot),
          ),
      ],
    );
  }
}
