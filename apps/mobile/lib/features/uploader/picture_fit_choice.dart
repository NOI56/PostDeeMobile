import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'publish_video_plan.dart';
import 'uploader_localizations.dart';

/// The clip step's choice for a landscape clip (owner request 2026-12-10):
/// keep the whole picture with black above and below on vertical screens
/// (the default, for a seller who never touches it), or fill the screen
/// with its middle and cut off the left and right edges. Each choice draws
/// the clip's own still on a small vertical screen, as it will look. Text
/// and pictures only, no status icon.
class PictureFitChoice extends StatelessWidget {
  const PictureFitChoice({
    super.key,
    required this.value,
    required this.onChanged,
    this.frame,
  });

  final PublishPictureFit value;

  /// Null while the form is busy: both choices are drawn disabled.
  final ValueChanged<PublishPictureFit>? onChanged;

  /// A still of the whole clip frame; null draws a plain stand-in picture.
  final ImageProvider? frame;

  @override
  Widget build(BuildContext context) {
    return PostDeeCard(
      key: const ValueKey('uploader-picture-fit-choice'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeBalancedWrap(
            child: Text(
              keepWordsTogether(uploaderText(
                  context, 'คลิปนี้เป็นแนวนอน', 'This video is landscape')),
              key: const ValueKey('uploader-picture-fit-heading'),
              style: AppTheme.bodyStrong,
            ),
          ),
          const SizedBox(height: 2),
          PostDeeBalancedWrap(
            child: Text(
              keepWordsTogether(uploaderText(
                  context,
                  'เลือกว่าจะให้แสดงบนจอแนวตั้งแบบไหน',
                  'Choose how it shows on vertical screens')),
              style: AppTheme.labelText,
            ),
          ),
          const SizedBox(height: AppTheme.spaceSm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _PictureFitTile(
                    key: const ValueKey('uploader-picture-fit-whole'),
                    fit: PublishPictureFit.whole,
                    selected: value == PublishPictureFit.whole,
                    title: uploaderText(context, 'เห็นภาพครบ', 'Whole picture'),
                    detail: uploaderText(context, 'มีขอบดำบนล่าง',
                        'Black bars above and below'),
                    frame: frame,
                    onChanged: onChanged,
                  ),
                ),
                const SizedBox(width: AppTheme.spaceSm),
                Expanded(
                  child: _PictureFitTile(
                    key: const ValueKey('uploader-picture-fit-fill'),
                    fit: PublishPictureFit.fill,
                    selected: value == PublishPictureFit.fill,
                    title: uploaderText(context, 'เต็มจอ', 'Fill the screen'),
                    detail: uploaderText(context, 'ตัดขอบซ้ายขวาออก',
                        'Left and right edges cut off'),
                    frame: frame,
                    onChanged: onChanged,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One choice: a small 9:16 screen showing the result, its name and what it
/// does. The chosen one is mint with the selection outline.
class _PictureFitTile extends StatelessWidget {
  const _PictureFitTile({
    super.key,
    required this.fit,
    required this.selected,
    required this.title,
    required this.detail,
    required this.frame,
    required this.onChanged,
  });

  final PublishPictureFit fit;
  final bool selected;
  final String title;
  final String detail;
  final ImageProvider? frame;
  final ValueChanged<PublishPictureFit>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final enabled = onChanged != null;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      side: selected
          ? const BorderSide(color: AppTheme.selectedOutline, width: 2)
          : BorderSide(color: AppTheme.border),
    );
    return PostDeePressFeedback(
      child: Opacity(
        opacity: enabled ? 1 : .55,
        child: Semantics(
          button: true,
          enabled: enabled,
          selected: selected,
          inMutuallyExclusiveGroup: true,
          child: Material(
            color: selected ? AppTheme.mint : Colors.transparent,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? () => onChanged(fit) : null,
              customBorder: shape,
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spaceSm),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: _VerticalScreen(fit: fit, frame: frame),
                    ),
                    const SizedBox(height: AppTheme.spaceSm),
                    PostDeeOneLine(
                      child: Text(
                        title,
                        style: AppTheme.bodyStrong.copyWith(
                            color: selected
                                ? AppTheme.accentCyanInk
                                : AppTheme.textPrimary),
                      ),
                    ),
                    const SizedBox(height: 2),
                    PostDeeBalancedWrap(
                      child: Text(
                        keepWordsTogether(detail),
                        textAlign: TextAlign.center,
                        style: AppTheme.labelText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small vertical (9:16) phone screen: the clip's frame whole on black,
/// or its middle filling the screen. Without a frame, a solid block stands
/// in for the picture.
class _VerticalScreen extends StatelessWidget {
  const _VerticalScreen({required this.fit, required this.frame});

  static const width = 45.0;
  static const height = 80.0;

  final PublishPictureFit fit;
  final ImageProvider? frame;

  @override
  Widget build(BuildContext context) {
    final fills = fit == PublishPictureFit.fill;
    final frame = this.frame;
    final Widget picture = frame != null
        ? Image(
            image: frame,
            fit: fills ? BoxFit.cover : BoxFit.contain,
            width: width,
            height: height,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) =>
                _StandInPicture(fills: fills),
          )
        : _StandInPicture(fills: fills);
    return Container(
      key: ValueKey('uploader-picture-fit-screen-${fit.name}'),
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: picture,
    );
  }
}

class _StandInPicture extends StatelessWidget {
  const _StandInPicture({required this.fills});

  final bool fills;

  @override
  Widget build(BuildContext context) {
    final block = ColoredBox(color: AppTheme.accent.withValues(alpha: .85));
    if (fills) return SizedBox.expand(child: block);
    return Center(child: AspectRatio(aspectRatio: 16 / 9, child: block));
  }
}
