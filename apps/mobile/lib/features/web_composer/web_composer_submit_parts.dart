import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'web_composer_text.dart';

/// The post button's words: what pressing it does, with how many channels
/// (competitor study 2026-12-22). With no channel chosen it keeps the plain
/// "โพสต์" / "ตั้งเวลาโพสต์".
String webComposerSubmitLabel(BuildContext context,
    {required int count, required bool scheduled}) {
  if (count <= 0) {
    return scheduled
        ? webComposerText(context, 'ตั้งเวลาโพสต์', 'Schedule post')
        : webComposerText(context, 'โพสต์', 'Post');
  }
  if (scheduled) {
    return count == 1
        ? webComposerText(context, 'ตั้งเวลาโพสต์ 1 ช่องทาง', 'Schedule 1 post')
        : webComposerText(
            context, 'ตั้งเวลาโพสต์ $count ช่องทาง', 'Schedule $count posts');
  }
  return count == 1
      ? webComposerText(context, 'โพสต์ไป 1 ช่องทาง', 'Post to 1 channel')
      : webComposerText(
          context, 'โพสต์ไป $count ช่องทาง', 'Post to $count channels');
}

/// Everything that still stops the post, under the post button, each in its
/// own words on its own line, so the member sees all of it at once instead
/// of one blocker after another. Nothing is shown when nothing is missing.
class WebComposerMissingSteps extends StatelessWidget {
  const WebComposerMissingSteps({super.key, required this.problems});

  /// App copy, first blocker first.
  final List<String> problems;

  @override
  Widget build(BuildContext context) {
    if (problems.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < problems.length; i++) ...[
          if (i > 0) const SizedBox(height: AppTheme.spaceXs),
          PostDeeBalancedWrap(
            child: Text(keepWordsTogether(problems[i]),
                key: ValueKey('web-composer-missing-$i'),
                textAlign: TextAlign.center,
                style: AppTheme.captionText),
          ),
        ],
      ],
    );
  }
}
