import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_line_breaks.dart';

/// One post of a website send: its request id and channels.
typedef WebComposerPostGroup = ({
  String requestId,
  List<SocialPlatform> platforms,
});

/// The posts one website send makes (reminder channels, 2026-12-16). The
/// server takes reminder channels and automatic ones only as separate
/// posts, so a mixed choice becomes two posts in one send group: the
/// automatic channels, then the reminder channels. Each keeps a request id
/// of its own derived from [requestId], so a retry after one of them was
/// accepted is answered with that same post instead of a second one. Any
/// other choice stays the one post it always was, under [requestId].
///
/// [acceptedParts]: how many automatic posts of this send were accepted while
/// its reminder post was not; their channels are no longer in [platforms].
/// The rest keeps its split ids, and automatic channels ticked since then are
/// a post of their own, under an id no accepted post has used.
List<WebComposerPostGroup> webComposerPostGroups({
  required String requestId,
  required List<SocialPlatform> platforms,
  required bool Function(SocialPlatform platform) isReminder,
  int acceptedParts = 0,
}) {
  final reminders = [
    for (final platform in platforms)
      if (isReminder(platform)) platform,
  ];
  if (acceptedParts == 0 &&
      (reminders.isEmpty || reminders.length == platforms.length)) {
    return [(requestId: requestId, platforms: platforms)];
  }
  return [
    if (reminders.length < platforms.length)
      (
        requestId: '$requestId:automatic${acceptedParts == 0 ? '' : '-more-$acceptedParts'}',
        platforms: [
          for (final platform in platforms)
            if (!isReminder(platform)) platform,
        ],
      ),
    if (reminders.isNotEmpty)
      (requestId: '$requestId:reminder', platforms: reminders),
  ];
}

/// The settings line of a reminder channel on the website: nothing to set,
/// and the post is finished on an Android phone.
class WebComposerReminderLine extends StatelessWidget {
  const WebComposerReminderLine({super.key, required this.platform});

  final SocialPlatform platform;

  @override
  Widget build(BuildContext context) => Padding(
        // Lined up under the channel name, past the logo.
        padding: const EdgeInsetsDirectional.fromSTEB(
            AppTheme.spaceLg + 32 + AppTheme.spaceLg,
            0,
            AppTheme.spaceSm,
            AppTheme.spaceSm),
        child: PostDeeBalancedWrap(
            child: Text(
                keepWordsTogether(postDeeText(
                    context,
                    'แจ้งเตือนให้โพสต์เอง ถึงเวลาแล้วเปิดแอป PostDee บนมือถือ Android เพื่อโพสต์',
                    'Reminds you to post. When it is time, open the PostDee app on an Android phone to post.')),
                key: ValueKey('web-composer-reminder-${platform.apiValue}'),
                style: AppTheme.captionText)),
      );
}
