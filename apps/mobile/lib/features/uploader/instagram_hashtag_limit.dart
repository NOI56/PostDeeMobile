import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';

/// Instagram has allowed five hashtags per post and Reel since December 2025.
/// Its publishing API does not document what happens to a caption above that,
/// so PostDee warns the seller and still lets them post.
const instagramHashtagLimit = 5;

// A run of hashtags starts at a `#` that does not follow a letter, digit, `_`
// or `&`, so `page#part` and `&#35;` are not counted, while tags written
// without spaces (`#sale#new`) are. Thai vowels and tone marks are combining
// marks, so they stay inside the tag.
final _hashtagRun = RegExp(
    r'(?<![\p{L}\p{M}\p{N}_&])(?:#[\p{L}\p{M}\p{N}_]+)+',
    unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);

/// Every hashtag the seller can see, repeats included. A tag of digits only
/// (`#1`) is not a hashtag on Instagram.
int countCaptionHashtags(String caption) => _hashtagRun
    .allMatches(caption)
    .expand((run) => run.group(0)!.split('#'))
    .where(_letter.hasMatch)
    .length;

/// The warning for an Instagram caption with more than five hashtags, or null.
String? instagramHashtagWarningText(BuildContext context, String caption) {
  final count = countCaptionHashtags(caption);
  if (count <= instagramHashtagLimit) return null;
  return postDeeText(
      context,
      'Instagram ใส่แฮชแท็กได้ไม่เกิน 5 อันต่อโพสต์ '
          'แคปชั่นนี้มี $count อัน ควรลบให้เหลือ 5 อัน',
      'Instagram allows up to 5 hashtags per post. '
          'This caption has $count. Keep 5 or fewer.');
}

/// A quiet amber line under a caption that goes to Instagram. It never blocks
/// posting; it disappears once the caption has five hashtags or fewer.
class InstagramHashtagWarning extends StatelessWidget {
  const InstagramHashtagWarning({super.key, required this.caption});

  final String caption;

  @override
  Widget build(BuildContext context) {
    final message = instagramHashtagWarningText(context, caption);
    if (message == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: PostDeeNotice(
        subtle: true,
        icon: Icons.warning_amber_rounded,
        color: AppTheme.warning,
        message: keepWordsTogether(message),
      ),
    );
  }
}
