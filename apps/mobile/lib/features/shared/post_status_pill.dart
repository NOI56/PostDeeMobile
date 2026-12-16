import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'post_status.dart';
import 'postdee_publishing_motion.dart';

/// The one status pill for a post: the [PostStatusInfo] icon and label on its
/// tone colours. Home, All posts and Post details all draw it, so the same
/// post reads the same on every screen.
///
/// [compact] is the list-row size (micro text); the default is the Post
/// details header size. [sending] swaps the icon for the spinning sync icon
/// while a post is still being delivered.
class PostStatusPill extends StatelessWidget {
  const PostStatusPill({
    super.key,
    required this.info,
    this.compact = false,
    this.sending = false,
    this.wrapLabel = false,
  });

  final PostStatusInfo info;
  final bool compact;
  final bool sending;
  final bool wrapLabel;

  @override
  Widget build(BuildContext context) {
    return PostDeePublishingBadge(
      label: info.label,
      background: info.background,
      foreground: info.foreground,
      sending: sending && !info.waitsForMember,
      icon: info.icon,
      fontSize: compact ? AppTheme.fontMicro : AppTheme.fontCaption,
      wrapLabel: wrapLabel,
    );
  }
}
