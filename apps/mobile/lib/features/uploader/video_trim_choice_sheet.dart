import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import 'platform_publish_preflight.dart';
import 'video_trim_localizations.dart';

/// What the seller chose when the clip is longer than some channels allow.
enum VideoTrimChoice { automatic, choose, split, later }

/// Asks how to fit a clip that is too long for the channels in [overLength].
///
/// Returns null when dismissed (the caller treats it like
/// [VideoTrimChoice.later]). Nothing is cut here; the caller acts on the
/// choice.
Future<VideoTrimChoice?> showVideoTrimChoiceSheet(
  BuildContext context, {
  required double sourceDurationSeconds,

  /// Channels that need a trim, with the rule to show; iterate in
  /// SocialPlatform.values order.
  required Map<SocialPlatform, PlatformVideoDurationRule> overLength,

  /// Channels that can keep the full clip (for the "can use the full video"
  /// line); may be empty.
  Set<SocialPlatform> fitting = const {},
  bool showSplitOption = true,
}) =>
    showPostDeeSheet<VideoTrimChoice>(
      context: context,
      builder: (_) => VideoTrimChoiceSheet(
        sourceDurationSeconds: sourceDurationSeconds,
        overLength: overLength,
        fitting: fitting,
        showSplitOption: showSplitOption,
      ),
    );

/// The body of [showVideoTrimChoiceSheet]; each button pops its choice.
class VideoTrimChoiceSheet extends StatelessWidget {
  const VideoTrimChoiceSheet({
    super.key,
    required this.sourceDurationSeconds,
    required this.overLength,
    this.fitting = const {},
    this.showSplitOption = true,
  });

  final double sourceDurationSeconds;
  final Map<SocialPlatform, PlatformVideoDurationRule> overLength;
  final Set<SocialPlatform> fitting;
  final bool showSplitOption;

  @override
  Widget build(BuildContext context) {
    final channels = [
      for (final platform in SocialPlatform.values)
        if (overLength.containsKey(platform)) platform,
    ];
    final fittingNames = joinTrimChannelNames([
      for (final platform in SocialPlatform.values)
        if (fitting.contains(platform) && !overLength.containsKey(platform))
          platform.label,
    ]);
    final duration = formatTrimClock(sourceDurationSeconds);
    void choose(VideoTrimChoice choice) => Navigator.of(context).pop(choice);

    return Column(
      key: const ValueKey('video-trim-choice-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeSheetHeader(
          title: keepWordsTogether(trimText(context, 'คลิปยาวเกินบางช่องทาง',
              'Video too long for some channels')),
          subtitle: keepWordsTogether(trimText(context,
              'คลิปนี้ยาว $duration นาที', 'This video is $duration min long')),
          titleMaxLines: null,
          subtitleMaxLines: null,
          closeKey: const ValueKey('video-trim-choice-close'),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (channels.isNotEmpty)
                  PostDeeCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < channels.length; i++) ...[
                          if (i > 0) Divider(height: 1, color: AppTheme.border),
                          _ChannelLimitRow(
                              platform: channels[i],
                              rule: overLength[channels[i]]!),
                        ],
                      ],
                    ),
                  ),
                if (fittingNames.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.spaceSm),
                  PostDeeNotice(
                    key: const ValueKey('video-trim-choice-fitting'),
                    subtle: true,
                    icon: Icons.check_circle_outline,
                    color: AppTheme.accentCyanInk,
                    message: keepWordsTogether(trimText(
                        context,
                        '$fittingNames ใช้คลิปเต็มได้',
                        '$fittingNames can use the full video')),
                  ),
                ],
                const SizedBox(height: AppTheme.spaceLg),
                PostDeePressFeedback(
                  child: FilledButton.icon(
                    key: const ValueKey('video-trim-choice-automatic'),
                    onPressed: () => choose(VideoTrimChoice.automatic),
                    icon: const Icon(Icons.content_cut),
                    label: PostDeeOneLine(
                        child: Text(trimText(
                            context, 'ตัดให้อัตโนมัติ', 'Trim automatically'))),
                  ),
                ),
                const SizedBox(height: AppTheme.spaceXs),
                Text(
                  keepWordsTogether(trimText(
                      context,
                      'เก็บช่วงต้นคลิปให้พอดีเกณฑ์ ส่วนท้ายที่เกินจะถูกตัดออก',
                      'Keeps the start of the video up to each limit; the extra at the end is cut.')),
                  key: const ValueKey('video-trim-choice-automatic-help'),
                  style: AppTheme.captionText
                      .copyWith(color: AppTheme.textSecondary),
                ),
                const SizedBox(height: AppTheme.spaceMd),
                PostDeePressFeedback(
                  child: OutlinedButton.icon(
                    key: const ValueKey('video-trim-choice-choose'),
                    onPressed: () => choose(VideoTrimChoice.choose),
                    icon: const Icon(Icons.tune),
                    label: PostDeeOneLine(
                        child: Text(trimText(context, 'เลือกช่วงเอง',
                            'Choose the part yourself'))),
                  ),
                ),
                const SizedBox(height: AppTheme.spaceSm),
                if (showSplitOption)
                  TextButton(
                    key: const ValueKey('video-trim-choice-split'),
                    onPressed: () => choose(VideoTrimChoice.split),
                    child: PostDeeOneLine(
                        child: Text(trimText(context, 'แบ่งเป็นหลายตอนแทน',
                            'Split into parts instead'))),
                  ),
                TextButton(
                  key: const ValueKey('video-trim-choice-later'),
                  onPressed: () => choose(VideoTrimChoice.later),
                  child: PostDeeOneLine(
                      child: Text(trimText(context, 'ยังไม่ตัด', 'Not now'))),
                ),
                const SizedBox(height: AppTheme.spaceSm),
                PostDeeNotice(
                  key: const ValueKey('video-trim-choice-original-note'),
                  subtle: true,
                  icon: Icons.info_outline,
                  message: keepWordsTogether(trimText(
                      context,
                      'ต้นฉบับยังอยู่ ตัดเฉพาะคลิปที่ส่งไปช่องทางเหล่านี้',
                      'Your original stays. Only the copy sent to these channels is trimmed.')),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChannelLimitRow extends StatelessWidget {
  const _ChannelLimitRow({required this.platform, required this.rule});

  final SocialPlatform platform;
  final PlatformVideoDurationRule rule;

  @override
  Widget build(BuildContext context) {
    final limit = formatTrimClock(rule.maximumSeconds.toDouble());
    final channel = platform.label;
    return Padding(
      key: ValueKey('video-trim-choice-row-${platform.apiValue}'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
      child: Row(
        children: [
          SocialPlatformLogo(platform: platform, size: 28, flat: true),
          const SizedBox(width: AppTheme.spaceMd),
          Expanded(
            child: Text(
              keepWordsTogether(trimText(
                  context,
                  '$channel รับได้ไม่เกิน $limit นาที',
                  '$channel accepts up to $limit min')),
              style: AppTheme.bodyText,
            ),
          ),
        ],
      ),
    );
  }
}
