import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'channel_localizations.dart';

/// YouTube's audience in the phone's and the website's YouTube settings.
/// Every post goes out public (owner decision 2026-12-15), so it is shown,
/// not chosen; the seller can still change a video in YouTube afterwards.
class YouTubePublicAudience extends StatelessWidget {
  const YouTubePublicAudience({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        key: const ValueKey('uploader-youtube-visibility-public'),
        container: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ChannelText('ใครดูได้', style: AppTheme.labelText),
          const SizedBox(height: AppTheme.spaceXs),
          ChannelText('สาธารณะ (Public)', style: AppTheme.bodyStrong),
          const SizedBox(height: AppTheme.spaceXs),
          PostDeeBalancedWrap(
              child: Text(
                  channelText(
                      context,
                      'ทุกคนดูได้ และอาจพบวิดีโอนี้ในการค้นหาหรือหน้าแนะนำ',
                      'Anyone can watch. This video may appear in search or recommendations.'),
                  key: const ValueKey('uploader-youtube-visibility-help'),
                  style: AppTheme.captionText)),
          const SizedBox(height: 8),
          ChannelText(
              'การมองเห็นจริงขึ้นอยู่กับสถานะวิดีโอและบัญชี YouTube '
              'กรุณาตรวจผลหลังเผยแพร่',
              style: TextStyle(
                  color: AppTheme.textMuted, fontSize: AppTheme.fontCaption)),
        ]),
      );
}
