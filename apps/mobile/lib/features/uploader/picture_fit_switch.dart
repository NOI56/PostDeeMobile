import 'package:flutter/material.dart';

import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'picture_content_box.dart';
import 'picture_content_cover.dart';
import 'publish_video_plan.dart';
import 'uploader_localizations.dart';

/// The landscape clip's picture choice on the clip step (owner pick "C",
/// 2026-12-11): a small vertical switch beside the clip card, replacing the
/// card with two large tiles. The top end keeps the whole picture with black
/// above and below (the default, for a seller who never touches it); the
/// bottom end fills the screen with the middle and cuts off the left and
/// right edges. Each end draws the clip's own first frame that way, the knob
/// sits on the chosen end and the choice is named under the switch. A tap on
/// an end picks it; a drag up or down slides the knob there. Text and
/// pictures only, no status icon.
class PictureFitSwitch extends StatelessWidget {
  const PictureFitSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.frame,
    this.content,
  });

  /// Room the switch and its name take beside the clip card: wide enough
  /// for "เห็นภาพครบ" on one line.
  static const width = 76.0;

  static const _trackWidth = 48.0;
  static const _trackHeight = 100.0;
  static const _knobInset = 3.0;

  final PublishPictureFit value;

  /// Null while the form is busy: the switch is drawn disabled.
  final ValueChanged<PublishPictureFit>? onChanged;

  /// A still of the whole first frame; null draws a plain stand-in picture.
  final ImageProvider? frame;

  /// The picture between black bars baked into a portrait frame
  /// ([widePictureInBars]) and the frame's width / height: the fill end
  /// then shows that picture's middle. Null for a landscape frame.
  final PictureFitContent? content;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final enabled = onChanged != null;
    final fills = value == PublishPictureFit.fill;
    final title = fills
        ? uploaderText(context, 'เต็มจอ', 'Fill the screen')
        : uploaderText(context, 'เห็นภาพครบ', 'Whole picture');
    final animate = !MediaQuery.disableAnimationsOf(context);
    return Semantics(
      key: const ValueKey('uploader-picture-fit-choice'),
      container: true,
      explicitChildNodes: true,
      label: [
        uploaderText(context, 'คลิปนี้เป็นแนวนอน', 'This video is landscape'),
        uploaderText(context, 'เลือกว่าจะให้แสดงบนจอแนวตั้งแบบไหน',
            'Choose how it shows on vertical screens'),
      ].join('\n'),
      child: Opacity(
        opacity: enabled ? 1 : .55,
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PostDeePressFeedback(
                enabled: enabled,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // One tap target for the whole switch: the end tapped is
                  // the one chosen.
                  onTapUp: enabled
                      ? (details) {
                          final next =
                              details.localPosition.dy < _trackHeight / 2
                                  ? PublishPictureFit.whole
                                  : PublishPictureFit.fill;
                          if (next != value) onChanged(next);
                        }
                      : null,
                  onVerticalDragUpdate: enabled
                      ? (details) {
                          final dy = details.primaryDelta ?? 0;
                          if (dy.abs() < 1) return;
                          final next = dy < 0
                              ? PublishPictureFit.whole
                              : PublishPictureFit.fill;
                          if (next != value) onChanged(next);
                        }
                      : null,
                  child: SizedBox(
                    width: _trackWidth,
                    height: _trackHeight,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppTheme.border,
                              borderRadius:
                                  BorderRadius.circular(AppTheme.pillRadius),
                            ),
                          ),
                        ),
                        AnimatedAlign(
                          key: const ValueKey('uploader-picture-fit-knob'),
                          alignment: fills
                              ? Alignment.bottomCenter
                              : Alignment.topCenter,
                          duration: animate
                              ? PostDeeMotion.stateChange
                              : Duration.zero,
                          curve: PostDeeMotion.enter,
                          child: Padding(
                            padding: const EdgeInsets.all(_knobInset),
                            child: Container(
                              width: _trackWidth - _knobInset * 2,
                              height: _trackHeight / 2 - _knobInset * 2,
                              decoration: BoxDecoration(
                                color: AppTheme.glass,
                                borderRadius:
                                    BorderRadius.circular(AppTheme.pillRadius),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x2E000000),
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: Column(
                            children: [
                              Expanded(
                                child: _PictureFitEnd(
                                  key: const ValueKey(
                                      'uploader-picture-fit-whole'),
                                  fit: PublishPictureFit.whole,
                                  selected: !fills,
                                  title: uploaderText(
                                      context, 'เห็นภาพครบ', 'Whole picture'),
                                  detail: uploaderText(context, 'มีขอบดำบนล่าง',
                                      'Black bars above and below'),
                                  frame: frame,
                                  content: content,
                                  onChanged: onChanged,
                                ),
                              ),
                              Expanded(
                                child: _PictureFitEnd(
                                  key: const ValueKey(
                                      'uploader-picture-fit-fill'),
                                  fit: PublishPictureFit.fill,
                                  selected: fills,
                                  title: uploaderText(
                                      context, 'เต็มจอ', 'Fill the screen'),
                                  detail: uploaderText(
                                      context,
                                      'ตัดขอบซ้ายขวาออก',
                                      'Left and right edges cut off'),
                                  frame: frame,
                                  content: content,
                                  onChanged: onChanged,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: PostDeeBalancedWrap(
                  child: Text(
                    keepWordsTogether(title),
                    key: const ValueKey('uploader-picture-fit-label'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: AppTheme.fontMicro + 1,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accentCyanInk,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One end of the switch: a tiny vertical screen showing the clip that way.
/// The chosen end is fully drawn with the selection outline; the other one
/// is faded.
class _PictureFitEnd extends StatelessWidget {
  const _PictureFitEnd({
    super.key,
    required this.fit,
    required this.selected,
    required this.title,
    required this.detail,
    required this.frame,
    this.content,
    required this.onChanged,
  });

  final PublishPictureFit fit;
  final bool selected;
  final String title;
  final String detail;
  final ImageProvider? frame;
  final PictureFitContent? content;
  final ValueChanged<PublishPictureFit>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final enabled = onChanged != null;
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: title,
      hint: detail,
      // The switch takes the taps; this only gives screen readers the action.
      onTap: enabled ? () => onChanged(fit) : null,
      child: Center(
        child: AnimatedOpacity(
          opacity: selected ? 1 : .45,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : PostDeeMotion.stateChange,
          child: _TinyScreen(
              fit: fit, frame: frame, content: content, selected: selected),
        ),
      ),
    );
  }
}

/// A 14 x 24 phone screen: the frame whole on black, or its middle filling
/// the screen. Without a frame, a solid block stands in for the picture.
class _TinyScreen extends StatelessWidget {
  const _TinyScreen({
    required this.fit,
    required this.frame,
    this.content,
    required this.selected,
  });

  static const width = 14.0;
  static const height = 24.0;

  final PublishPictureFit fit;
  final ImageProvider? frame;
  final PictureFitContent? content;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final fills = fit == PublishPictureFit.fill;
    final frame = this.frame;
    final content = fills ? this.content : null;
    final Widget picture = frame != null
        ? content != null
            ? SizedBox(
                width: width,
                height: height,
                child: PictureContentCover(
                  content: content.box,
                  frameAspectRatio: content.frameAspectRatio,
                  child: Image(
                    image: frame,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    errorBuilder: (context, error, stackTrace) =>
                        _StandInPicture(fills: fills),
                  ),
                ),
              )
            : Image(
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
      width: width + 4,
      height: height + 4,
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusSm / 2),
        border: Border.all(
          color: selected ? AppTheme.selectedOutline : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusSm / 4),
        child: ColoredBox(color: Colors.black, child: picture),
      ),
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

/// The picture between black bars in a clip's frame ([box]) and that
/// frame's width / height in square pixels, for drawing the picture's
/// middle filling a 9:16 screen ([PictureContentCover]).
typedef PictureFitContent = ({PictureContentBox box, double frameAspectRatio});
