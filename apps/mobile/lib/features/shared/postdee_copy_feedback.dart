import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import 'postdee_spring_motion.dart';
import 'postdee_toast.dart';

/// A copy button's answer when the phone or browser refused the copy; the
/// check mark of [PostDeeCopyIcon] is the answer when it worked.
void showPostDeeCopyFailed(BuildContext context) =>
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(postDeeToast(
          Text(postDeeText(context, 'คัดลอกไม่สำเร็จ ลองอีกครั้ง',
              'Could not copy. Please try again.')),
          icon: Icons.copy_rounded,
          tone: PostDeeToastTone.error));

/// The icon of a copy button that turns into a check for a moment after a
/// successful copy: the copy icon shrinks and turns away while the check
/// pops in, as in the copy-button reference.
class PostDeeCopyIcon extends StatelessWidget {
  const PostDeeCopyIcon({
    super.key,
    required this.copied,
    this.size = 16,
  });

  final bool copied;
  final double size;

  @override
  Widget build(BuildContext context) => PostDeeSpringValue(
        target: copied ? 1 : 0,
        spring: PostDeeSprings.pop,
        builder: (context, value, child) {
          final swap = value.clamp(-.2, 1.2);
          final away = swap.clamp(0.0, 1.0);
          return SizedBox.square(
            dimension: size,
            child: Stack(alignment: Alignment.center, children: [
              Opacity(
                key: const ValueKey('postdee-copy-icon'),
                opacity: (1 - swap * 1.6).clamp(0.0, 1.0),
                child: Transform.rotate(
                  angle: -0.7 * away,
                  child: Transform.scale(
                    scale: 1 - .5 * away,
                    child: Icon(Icons.copy, size: size),
                  ),
                ),
              ),
              Opacity(
                key: const ValueKey('postdee-copied-icon'),
                opacity: (swap * 1.6 - .4).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: (.4 + .6 * swap).clamp(0.0, 1.2),
                  child: Icon(Icons.check_rounded,
                      size: size, color: AppTheme.successInk),
                ),
              ),
            ]),
          );
        },
      );
}

/// The label of a copy button that rolls up from [label] to [copiedLabel]
/// and back. Both labels keep their space, so the button never resizes and
/// nothing beside it moves. Only the label on show is read aloud.
class PostDeeCopyLabel extends StatelessWidget {
  const PostDeeCopyLabel({
    super.key,
    required this.copied,
    required this.label,
    required this.copiedLabel,
  });

  final bool copied;
  final Widget label;
  final Widget copiedLabel;

  @override
  Widget build(BuildContext context) => PostDeeSpringValue(
        target: copied ? 1 : 0,
        spring: PostDeeSprings.settle,
        builder: (context, value, child) {
          final rolled = value.clamp(0.0, 1.0);
          return ClipRect(
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                ExcludeSemantics(
                  excluding: copied,
                  child: FractionalTranslation(
                    translation: Offset(0, -value),
                    child: Opacity(
                      key: const ValueKey('postdee-copy-label'),
                      opacity: 1 - rolled,
                      child: label,
                    ),
                  ),
                ),
                ExcludeSemantics(
                  excluding: !copied,
                  child: FractionalTranslation(
                    translation: Offset(0, 1 - value),
                    child: Opacity(
                      key: const ValueKey('postdee-copied-label'),
                      opacity: rolled,
                      child: copiedLabel,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
}
