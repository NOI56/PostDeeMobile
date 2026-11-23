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
enum VideoTrimChoice { automatic, choose, split }

/// Asks how to fit a clip that is too long for the channels in [overLength]:
/// trim it automatically or choose the part. The seller opens it on purpose
/// (the clip step's length card, a too-long channel row), so closing it is
/// the way to leave the clip as it is.
///
/// Returns null when closed or dismissed. Nothing is cut here; the caller
/// acts on the choice.
Future<VideoTrimChoice?> showVideoTrimChoiceSheet(
  BuildContext context, {
  required double sourceDurationSeconds,

  /// Channels that need a trim, with the rule to show; iterate in
  /// SocialPlatform.values order.
  required Map<SocialPlatform, PlatformVideoDurationRule> overLength,

  /// Channels that can keep the full clip (for the "can use the full video"
  /// line); may be empty.
  Set<SocialPlatform> fitting = const {},
  bool showSplitOption = false,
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

/// The body of [showVideoTrimChoiceSheet]; each choice pops its value.
class VideoTrimChoiceSheet extends StatelessWidget {
  const VideoTrimChoiceSheet({
    super.key,
    required this.sourceDurationSeconds,
    required this.overLength,
    this.fitting = const {},
    this.showSplitOption = false,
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
          title: keepWordsTogether(
              trimText(context, 'ตัดคลิปให้พอดี', 'Trim video to fit')),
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
                          if (i > 0)
                            Divider(height: 1, color: AppTheme.borderSoft),
                          _ChannelLimitRow(
                              platform: channels[i],
                              rule: overLength[channels[i]]!),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: AppTheme.spaceLg),
                Text(
                  trimText(context, 'เลือกวิธีตัด', 'How to trim'),
                  style: AppTheme.labelText
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppTheme.spaceSm),
                _TrimChoiceTile(
                  key: const ValueKey('video-trim-choice-automatic'),
                  icon: Icons.content_cut_rounded,
                  title: trimText(context, 'ตัดอัตโนมัติ', 'Trim automatically'),
                  detail: trimText(
                      context,
                      'เก็บช่วงต้นคลิป ตัดส่วนท้ายที่เกินออก',
                      'Keeps the start of the video up to each limit; the extra at the end is cut.'),
                  onTap: () => choose(VideoTrimChoice.automatic),
                ),
                const SizedBox(height: AppTheme.spaceSm),
                _TrimChoiceTile(
                  key: const ValueKey('video-trim-choice-choose'),
                  icon: Icons.tune_rounded,
                  title: trimText(
                      context, 'เลือกช่วงเอง', 'Choose the part yourself'),
                  detail: trimText(
                      context,
                      'เลื่อนเลือกช่วงที่อยากโพสต์ได้เอง',
                      'Slide to pick the part you want to post.'),
                  onTap: () => choose(VideoTrimChoice.choose),
                ),
                if (showSplitOption) ...[
                  const SizedBox(height: AppTheme.spaceSm),
                  TextButton(
                    key: const ValueKey('video-trim-choice-split'),
                    onPressed: () => choose(VideoTrimChoice.split),
                    child: PostDeeOneLine(
                        child: Text(trimText(context, 'แบ่งเป็นหลายตอนแทน',
                            'Split into parts instead'))),
                  ),
                ],
                const SizedBox(height: AppTheme.spaceMd),
                if (fittingNames.isNotEmpty) ...[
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
                  const SizedBox(height: AppTheme.spaceXs),
                ],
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

/// One way to trim: a tappable tile with an icon, a name and what it does.
class _TrimChoiceTile extends StatelessWidget {
  const _TrimChoiceTile({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      side: BorderSide(color: AppTheme.border),
    );
    return PostDeePressFeedback(
      child: Semantics(
        button: true,
        child: Material(
          color: AppTheme.glass,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            customBorder: shape,
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.spaceMd),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppTheme.mint,
                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    ),
                    child:
                        Icon(icon, size: 22, color: AppTheme.accentCyanInk),
                  ),
                  const SizedBox(width: AppTheme.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(keepWordsTogether(title),
                            style: AppTheme.bodyStrong),
                        const SizedBox(height: 2),
                        Text(
                          keepWordsTogether(detail),
                          style: AppTheme.labelText,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTheme.spaceSm),
                  Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Facebook Reels · Up to 1:30 min": a channel the clip is too long for.
class _ChannelLimitRow extends StatelessWidget {
  const _ChannelLimitRow({required this.platform, required this.rule});

  final SocialPlatform platform;
  final PlatformVideoDurationRule rule;

  @override
  Widget build(BuildContext context) {
    final limit = formatTrimClock(rule.maximumSeconds.toDouble());
    return Padding(
      key: ValueKey('video-trim-choice-row-${platform.apiValue}'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceMd, vertical: AppTheme.spaceMd),
      child: Row(
        children: [
          SocialPlatformLogo(platform: platform, size: 28, flat: true),
          const SizedBox(width: AppTheme.spaceMd),
          Expanded(
            // The limit moves under the name when both do not fit one line.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppTheme.spaceSm,
              runSpacing: 2,
              children: [
                Text(platform.label, style: AppTheme.bodyStrong),
                Text(
                  keepWordsTogether(trimText(context,
                      'รับได้ไม่เกิน $limit นาที', 'Up to $limit min')),
                  style: AppTheme.labelText.copyWith(color: AppTheme.danger),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
