import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'postdee_line_breaks.dart';
import 'postdee_notice_card.dart';
import 'postdee_spring_motion.dart';

/// What a bottom toast tells the member. The mark on the toast's picture
/// shows it, so a failure, a confirmation and a plain hint look different at
/// a glance.
enum PostDeeToastTone {
  /// Something could not be done (a failed save, a refused request).
  error,

  /// Something finished as asked (saved, deleted, copied, sent).
  success,

  /// A neutral hint or status, including "not allowed yet" with a way out.
  info,
}

/// Margin for a toast on a screen whose Back/Next or Save buttons are part
/// of the page rather than the Scaffold's bottom bar, such as create post:
/// the toast clears those buttons, as the undo toast always has.
const postDeeToastAboveButtonsMargin = EdgeInsets.fromLTRB(16, 0, 16, 90);

/// How long a toast with a button stays by default: long enough to read it
/// and reach the button (Material 3's long snackbar time), then it leaves by
/// itself. A plain toast stays 4 seconds.
const postDeeActionToastDuration = Duration(seconds: 10);

/// The widest a toast's card gets, so on a wide website window it stays a
/// card in the middle instead of a bar across the page.
const postDeeToastMaxWidth = 560.0;

/// From this window width the toast itself is only as wide as its card. On a
/// narrower one it spans the page between its margins, as the card does.
const _wideWindow = 900.0;

/// The window's width in dp; a toast is made before it has a context.
double _windowWidth() {
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  return view == null ? 0 : view.physicalSize.width / view.devicePixelRatio;
}

/// The one bottom toast of the app (owner's pick 2026-12-22, "แบบ 3
/// การ์ดคลิป"): a floating card above the tab bar and the system buttons that
/// starts with a small picture of what the message is about. Inline boxes
/// inside a page are `PostDeeNotice`.
///
/// Show it the usual way, so each caller keeps its own messenger handling:
/// `ScaffoldMessenger.of(context).showSnackBar(postDeeToast(Text(message)))`.
/// [content] is normally a `Text`; it takes the toast text style.
///
/// Say what the message is about with one of:
/// - [picture], the thing itself where the app has it: the post's clip
///   (`PostDeeNoticeClip`), a channel's logo, the member's picture. It is
///   drawn in a [PostDeeNoticeTile.size] square.
/// - [icon], a glyph of the thing (a link, a calendar) on a mint tile.
///
/// [tone] adds a green check or a red cross on its corner; a plain hint has
/// no mark. Without a picture or icon the tile shows the tone itself.
///
/// Give an [actionLabel] together with [onAction] for a button such as
/// "เลิกทำ". Every toast leaves by itself after [duration]
/// ([postDeeActionToastDuration] by default when it has a button), unlike a
/// bare SnackBar with an action, which would stay on screen until it is used.
/// Pass [persist] true only for a toast that must wait for the member.
SnackBar postDeeToast(
  Widget content, {
  Key? key,
  PostDeeToastTone tone = PostDeeToastTone.info,
  IconData? icon,
  Widget? picture,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
  EdgeInsetsGeometry margin = AppTheme.toastMargin,
  bool persist = false,
  DismissDirection? dismissDirection,
}) {
  assert(
    (actionLabel == null) == (onAction == null),
    'Give actionLabel and onAction together.',
  );
  assert(icon == null || picture == null, 'Give an icon or a picture.');
  // The SnackBar around the card is see-through but still takes clicks, so
  // on a wide website window it must not reach over the page beside the card.
  final wide = _windowWidth() >= _wideWindow;
  return SnackBar(
    key: key,
    behavior: SnackBarBehavior.floating,
    width: wide ? postDeeToastMaxWidth : null,
    margin: wide ? null : margin,
    padding: EdgeInsets.zero,
    duration: duration ??
        (actionLabel == null
            ? const Duration(milliseconds: 4000)
            : postDeeActionToastDuration),
    persist: persist,
    dismissDirection: dismissDirection,
    // The card draws its own surface and shadow, so it can rise as one piece.
    backgroundColor: Colors.transparent,
    elevation: 0,
    clipBehavior: Clip.none,
    content: _ToastCard(
      // With a width the SnackBar keeps only the theme's own bottom margin.
      extraBottom: wide
          ? math.max(
              0,
              margin.resolve(TextDirection.ltr).bottom -
                  AppTheme.toastMargin.bottom)
          : 0,
      message: content,
      tone: tone,
      icon: icon,
      picture: picture,
      action: actionLabel == null || onAction == null
          ? null
          : SnackBarAction(
              label: actionLabel,
              textColor: AppTheme.accentCyanInk,
              onPressed: onAction,
            ),
    ),
  );
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({
    required this.message,
    required this.tone,
    required this.icon,
    required this.picture,
    required this.action,
    required this.extraBottom,
  });

  /// Space kept free under the card, beyond the SnackBar's own margin.
  final double extraBottom;
  final Widget message;
  final PostDeeToastTone tone;
  final IconData? icon;
  final Widget? picture;
  final SnackBarAction? action;

  /// How far below its place the card starts.
  static const _rise = 28.0;

  /// The SnackBar fades its content in after a short hold, so the rise waits
  /// for it; the mark pops once the card has all but arrived.
  static const _riseDelay = Duration(milliseconds: 90);
  static const _markDelay = Duration(milliseconds: 330);

  /// A button wider than this share of the card goes under the message.
  static const _widestInlineAction = .34;

  Widget _subject() {
    final markKey = ValueKey('postdee-toast-icon-${tone.name}');
    final picture = this.picture;
    final icon = this.icon;
    if (picture == null && icon == null) {
      return switch (tone) {
        PostDeeToastTone.info =>
          PostDeeNoticeTile(icon: Icons.info_rounded, iconKey: markKey),
        PostDeeToastTone.success => _ToneTile(
            key: markKey,
            mark: PostDeeNoticeMark.success,
            background: AppTheme.mint,
            ink: AppTheme.accentCyanInk),
        PostDeeToastTone.error => _ToneTile(
            key: markKey,
            mark: PostDeeNoticeMark.failure,
            background: AppTheme.statusProblemBackground,
            ink: AppTheme.danger),
      };
    }
    return PostDeeNoticeMarked(
      mark: switch (tone) {
        PostDeeToastTone.success => PostDeeNoticeMark.success,
        PostDeeToastTone.error => PostDeeNoticeMark.failure,
        PostDeeToastTone.info => null,
      },
      badgeKey: markKey,
      delay: _markDelay,
      child: picture == null
          ? PostDeeNoticeTile(icon: icon!)
          : SizedBox.square(
              dimension: PostDeeNoticeTile.size,
              child: Center(child: picture)),
    );
  }

  bool _actionGoesBelow(BuildContext context, double width) {
    final label = action?.label;
    if (label == null) return false;
    final theme = Theme.of(context);
    final painter = TextPainter(
      // The button's own style, so the measure uses its real font.
      text: TextSpan(
          text: label,
          style: theme.textButtonTheme.style?.textStyle?.resolve(const {}) ??
              theme.textTheme.labelLarge),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final share = (painter.width + 2 * AppTheme.spaceMd) / width;
    painter.dispose();
    return share > _widestInlineAction;
  }

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    final card = PostDeeSpringValue(
      initial: _rise,
      target: 0,
      delay: _riseDelay,
      spring: PostDeeSprings.soft,
      builder: (context, dy, child) =>
          Transform.translate(offset: Offset(0, dy), child: child),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: postDeeToastMaxWidth),
          child: PostDeeNoticeCard(
            key: const ValueKey('postdee-toast-card'),
            child: LayoutBuilder(builder: (context, constraints) {
              final below = _actionGoesBelow(context, constraints.maxWidth);
              // The button under the message brings its own space above it.
              final inset = EdgeInsets.only(
                  top: AppTheme.spaceMd, bottom: below ? 0 : AppTheme.spaceMd);
              final row = Row(
                children: [
                  Padding(padding: inset, child: _subject()),
                  const SizedBox(width: AppTheme.spaceLg),
                  Expanded(
                    child: Padding(
                      padding: inset,
                      child: DefaultTextStyle.merge(
                        style: AppTheme.toastText(AppTheme.textPrimary),
                        // A plain Text message keeps a word or two off a
                        // lone last line.
                        child: PostDeeBalancedWrap(child: message),
                      ),
                    ),
                  ),
                  if (action != null && !below) action,
                  if (below) const SizedBox(width: AppTheme.spaceMd),
                ],
              );
              return Padding(
                padding: EdgeInsetsDirectional.only(
                    start: AppTheme.spaceMd,
                    end: action == null ? AppTheme.spaceLg : AppTheme.spaceXs),
                child: action == null || !below
                    ? row
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [row, action],
                      ),
              );
            }),
          ),
        ),
      ),
    );
    return extraBottom == 0
        ? card
        : Padding(padding: EdgeInsets.only(bottom: extraBottom), child: card);
  }
}

/// The picture of a toast that names nothing: the tone's own mark.
class _ToneTile extends StatelessWidget {
  const _ToneTile({
    super.key,
    required this.mark,
    required this.background,
    required this.ink,
  });

  final PostDeeNoticeMark mark;
  final Color background;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
        width: PostDeeNoticeTile.size,
        height: PostDeeNoticeTile.size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: Icon(mark.icon, size: 22, color: ink),
      );
}
