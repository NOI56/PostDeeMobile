import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'uploader_localizations.dart';
import 'video_trim_localizations.dart';

/// The clip step's way out of a clip that is too long: one box above the
/// length card with "trim to fit" and "split into parts" side by side
/// (owner decision 2026-12-06). Each action keeps a one-line description.
class LongClipActions extends StatelessWidget {
  const LongClipActions({
    super.key,
    required this.overLengthCount,
    this.onTrimToFit,
    this.showSplit = false,
    this.onSplit,
    this.splitNeedsSubmissionRecovery = false,
    this.guideCopy = false,
  });

  /// Listed channels the clip is too long for that have no part yet (>= 1).
  final int overLengthCount;

  /// Opens trim to fit; null hides the trim tile.
  final VoidCallback? onTrimToFit;

  /// Whether the split tile is drawn at all.
  final bool showSplit;

  /// Opens the split plan; null while [showSplit] draws the tile disabled.
  final VoidCallback? onSplit;

  /// An earlier send must be checked before splitting: a quiet line under
  /// the tiles says so.
  final bool splitNeedsSubmissionRecovery;

  /// The copy the first-time guide draws over the real box. It has its own
  /// keys, so the two never clash, and a stronger outline.
  final bool guideCopy;

  ValueKey<String> _key(String real, String copy) =>
      ValueKey<String>(guideCopy ? copy : real);

  String _heading(BuildContext context) => overLengthCount == 1
      ? trimText(context, 'คลิปนี้ยาวเกินที่ 1 ช่องทางรับได้',
          'This video is too long for 1 channel')
      : trimText(context, 'คลิปนี้ยาวเกินที่ $overLengthCount ช่องทางรับได้',
          'This video is too long for $overLengthCount channels');

  @override
  Widget build(BuildContext context) {
    final trim = onTrimToFit;
    final tiles = <Widget>[
      if (trim != null)
        _LongClipActionTile(
          inkKey: _key('video-duration-trim-to-fit', 'long-clip-guide-trim'),
          title: trimText(context, 'ตัดคลิปให้พอดี', 'Trim video to fit'),
          detail: trimText(context, 'โพสต์ช่วงเดียว', 'Post one section'),
          onTap: trim,
        ),
      if (showSplit)
        _LongClipActionTile(
          outerKey:
              _key('uploader-clip-split-prompt', 'long-clip-guide-split-tile'),
          inkKey: _key('uploader-clip-split-open', 'long-clip-guide-split'),
          title: uploaderText(context, 'แบ่งเป็นหลายตอน', 'Split into parts'),
          detail: trimText(context, 'โพสต์ครบทั้งคลิป', 'Post the whole video'),
          onTap: onSplit,
        ),
    ];
    final card = PostDeeCard(
      key: _key('uploader-long-clip-actions', 'long-clip-guide-actions'),
      child: Column(
        // Natural height also where the parent is bounded, such as the
        // guide's copy, so the copy matches the real box.
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeBalancedWrap(child: Text(
            keepWordsTogether(_heading(context)),
            key: _key('uploader-long-clip-heading', 'long-clip-guide-heading'),
            style: AppTheme.bodyStrong.copyWith(color: AppTheme.danger),
          )),
          if (tiles.isNotEmpty) ...[
            const SizedBox(height: AppTheme.spaceSm),
            _tileLayout(context, tiles),
          ],
          if (showSplit && splitNeedsSubmissionRecovery) ...[
            const SizedBox(height: AppTheme.spaceSm),
            PostDeeBalancedWrap(child: Text(
              keepWordsTogether(uploaderText(
                  context,
                  'เคยเริ่มส่งคลิปนี้แล้ว ดูรายการโพสต์ก่อนแบ่ง จะได้ไม่โพสต์ซ้ำ',
                  'This video was already being sent. Check your post list before splitting, so nothing is posted twice.')),
              key: _key('uploader-long-clip-split-recovery',
                  'long-clip-guide-split-recovery'),
              style: AppTheme.labelText,
            )),
          ],
        ],
      ),
    );
    if (!guideCopy) return card;
    // Drawn over the card's own hairline, inside its bounds, so the copy is
    // exactly the size of the real box it covers.
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.selectedOutline, width: 2),
      ),
      child: card,
    );
  }

  /// Side by side at equal width and height when every title fits its half
  /// unshrunk; otherwise stacked, so large text never squeezes a title.
  Widget _tileLayout(BuildContext context, List<Widget> tiles) {
    if (tiles.length == 1) return tiles.single;
    final titles = [
      for (final tile in tiles) (tile as _LongClipActionTile).title,
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final tileWidth = (constraints.maxWidth - AppTheme.spaceSm) / 2;
      final titleRoom = tileWidth - _LongClipActionTile.horizontalPadding * 2;
      final sideBySide =
          titles.every((title) => _fitsOneLine(context, title, titleRoom));
      if (!sideBySide) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(height: AppTheme.spaceSm),
              tiles[i],
            ],
          ],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: AppTheme.spaceSm),
              Expanded(child: tiles[i]),
            ],
          ],
        ),
      );
    });
  }

  static bool _fitsOneLine(BuildContext context, String text, double room) {
    if (room <= 0) return false;
    final painter = TextPainter(
      text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context)
              .style
              .merge(_LongClipActionTile.titleStyle)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final fits = !painter.didExceedMaxLines && painter.width <= room;
    painter.dispose();
    return fits;
  }
}

/// One action: a mint tile with its name and what it does. Text only, no
/// icon chip or chevron (owner decision 2026-12-01).
class _LongClipActionTile extends StatelessWidget {
  const _LongClipActionTile({
    this.outerKey,
    required this.inkKey,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  static const horizontalPadding = AppTheme.spaceMd;
  static TextStyle get titleStyle =>
      AppTheme.bodyStrong.copyWith(color: AppTheme.accentCyanInk);

  /// Key on the tile's outermost widget, for callers and tests.
  final Key? outerKey;
  final Key inkKey;
  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      side: BorderSide(
          color: AppTheme.selectedOutline.withValues(alpha: .35)),
    );
    return PostDeePressFeedback(
      key: outerKey,
      child: Opacity(
        opacity: enabled ? 1 : .55,
        child: Semantics(
          button: true,
          enabled: enabled,
          child: Material(
            color: AppTheme.mint,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: inkKey,
              onTap: onTap,
              customBorder: shape,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                    minHeight: AppTheme.buttonMinHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: AppTheme.spaceSm),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PostDeeOneLine(
                        alignment: Alignment.centerLeft,
                        child: Text(title, style: titleStyle),
                      ),
                      const SizedBox(height: 2),
                      PostDeeBalancedWrap(child: Text(keepWordsTogether(detail),
                          style: AppTheme.labelText)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
