import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import 'channel_trim.dart';
import 'platform_publish_preflight.dart';
import 'platform_publish_settings.dart';
import 'uploader_localizations.dart';
import 'video_trim_localizations.dart';

/// A duration-only guide for the clip selection step. Passing a time limit
/// does not establish account readiness or verify the file's other properties.
class VideoDurationGuide extends StatelessWidget {
  const VideoDurationGuide({
    super.key,
    this.durationSeconds,
    this.tikTokMaxDurationSeconds,
    this.tikTokPublishMode = TikTokPublishMode.inboxDraft,
    this.tikTokConnected = false,
    this.isLoadingTikTokLimit = false,
    this.tikTokLimitFailed = false,
    this.onRetryTikTokLimit,
    this.tikTokDirectPostAvailable = true,
    this.trimmedRanges = const {},
    this.onEditTrim,
    this.visiblePlatforms,
  });

  final double? durationSeconds;
  final int? tikTokMaxDurationSeconds;
  final TikTokPublishMode tikTokPublishMode;
  final bool tikTokConnected;
  final bool isLoadingTikTokLimit;
  final bool tikTokLimitFailed;
  final VoidCallback? onRetryTikTokLimit;

  /// False while PostDee has not opened TikTok Direct Post: the guide then
  /// shows only the draft limit, without a Direct Post account check.
  final bool tikTokDirectPostAvailable;

  /// Channels sent a chosen part of the clip instead of the whole clip. Each
  /// shows as fitting, with the part's length, instead of as too long.
  final Map<SocialPlatform, ChannelTrimRange> trimmedRanges;

  /// "Edit part" on a channel in [trimmedRanges]. Null hides the action.
  final ValueChanged<SocialPlatform>? onEditTrim;

  /// The channels to list, normally the connected ones (owner decision
  /// 2026-12-06). Rows keep the card's own order. Null, an empty list, or a
  /// list with none of the card's channels lists [platforms].
  final List<SocialPlatform>? visiblePlatforms;

  /// The rows drawn: [listable] filtered by [visiblePlatforms].
  List<SocialPlatform> get listedPlatforms {
    final visible = visiblePlatforms;
    if (visible == null || visible.isEmpty) return platforms;
    final listed = [
      for (final platform in listable)
        if (visible.contains(platform)) platform,
    ];
    return listed.isEmpty ? platforms : listed;
  }

  /// Every channel the guide can list, in order: [platforms], each followed
  /// by its reminder kinds, which have its limit.
  static final List<SocialPlatform> listable = [
    for (final platform in platforms) ...kindsOf(platform),
  ];

  /// The channels listed while none is chosen or connected, in order.
  static const platforms = [
    SocialPlatform.tiktok,
    SocialPlatform.facebookReels,
    SocialPlatform.instagramReels,
    SocialPlatform.youtubeShorts,
    // Threads' 5-minute limit exists only in the app (API.md, "Threads").
    SocialPlatform.threads,
  ];

  bool get _hasCreatorLimit =>
      tikTokMaxDurationSeconds != null && tikTokMaxDurationSeconds! > 0;

  bool get _isTikTokDirect => tikTokPublishMode == TikTokPublishMode.directPost;

  PlatformVideoDurationRule _rule(SocialPlatform platform) =>
      platformVideoDurationRule(platform,
          tikTokMaxDurationSeconds:
              _isTikTokDirect ? tikTokMaxDurationSeconds : null)!;

  String _directRange(BuildContext context) {
    if (!_hasCreatorLimit) {
      return uploaderText(context, 'โพสต์ตรง: รอตรวจบัญชี',
          'Direct post: account check pending');
    }
    final maximum = platformVideoDurationRule(SocialPlatform.tiktok,
            tikTokMaxDurationSeconds: tikTokMaxDurationSeconds)!
        .maximumSeconds;
    return uploaderText(context, 'โพสต์ตรง: สูงสุด $maximum วินาที',
        'Direct post: up to $maximum seconds');
  }

  /// The TikTok send mode sits beside the channel name, so the limit line
  /// keeps the same short shape as the other channels.
  String _tikTokModeLabel(BuildContext context) => _isTikTokDirect
      ? uploaderText(context, 'โพสต์ตรง', 'Direct post')
      : uploaderText(context, 'ส่งเป็นร่างใน TikTok', 'Send as TikTok draft');

  /// A third TikTok line, shown only when it adds something: the Direct Post
  /// limit when the account allows less than a draft transfer (or its check
  /// failed and can be retried), and PostDee's ceiling when that ceiling,
  /// not the account, sets the Direct Post limit.
  String? _tikTokNote(BuildContext context) {
    if (_isTikTokDirect) {
      final ceilingSetsLimit = !_hasCreatorLimit ||
          tikTokMaxDurationSeconds! > tikTokPostDeeMaxDurationSeconds;
      return ceilingSetsLimit
          ? uploaderText(
              context,
              'PostDee รองรับไม่เกิน $tikTokPostDeeMaxDurationSeconds วินาที',
              'PostDee limit: $tikTokPostDeeMaxDurationSeconds seconds')
          : null;
    }
    if (!tikTokDirectPostAvailable) return null;
    if (!_hasCreatorLimit) {
      return tikTokLimitFailed && tikTokConnected
          ? _directRange(context)
          : null;
    }
    final directMaximum = platformVideoDurationRule(SocialPlatform.tiktok,
            tikTokMaxDurationSeconds: tikTokMaxDurationSeconds)!
        .maximumSeconds;
    return directMaximum < _rule(SocialPlatform.tiktok).maximumSeconds
        ? _directRange(context)
        : null;
  }

  String _range(BuildContext context, SocialPlatform platform) {
    final rule = _rule(platform);
    final maximum = rule.maximumSeconds;
    if (platform == SocialPlatform.tiktok &&
        _isTikTokDirect &&
        !_hasCreatorLimit) {
      return uploaderText(context, 'รอตรวจบัญชี', 'Account check pending');
    }
    if (rule.minimumSeconds case final minimum?) {
      return uploaderText(
          context, '$minimum–$maximum วินาที', '$minimum–$maximum seconds');
    }
    return uploaderText(
        context, 'สูงสุด $maximum วินาที', 'Up to $maximum seconds');
  }

  (String, Color)? _status(
      BuildContext context, SocialPlatform platform) {
    final duration = durationSeconds;
    if (duration == null || !duration.isFinite || duration <= 0) return null;
    if (trimmedRanges[platform] case final range?) {
      final length = formatTrimTime(range.durationSeconds);
      return (
        uploaderText(context, 'ตัดเหลือ $length', 'Trimmed to $length'),
        AppTheme.successInk,
      );
    }
    final rule = _rule(platform);
    final maximum = rule.maximumSeconds;
    final problem = validatePlatformVideoDuration(
        platform: platform,
        durationSeconds: duration,
        tikTokMaxDurationSeconds:
            _isTikTokDirect ? tikTokMaxDurationSeconds : null);
    if (problem != null && duration > maximum) {
      final excess = (duration - maximum).ceil();
      return (
        uploaderText(
            context, 'ยาวเกินไป $excess วินาที', '$excess ${excess == 1 ? 'second' : 'seconds'} too long'),
        Theme.of(context).colorScheme.error,
      );
    }
    if (problem != null) {
      return (
        uploaderText(context, 'ต้องยาวอย่างน้อย ${rule.minimumSeconds} วินาที',
            'At least ${rule.minimumSeconds} seconds required'),
        Theme.of(context).colorScheme.error,
      );
    }
    // The limit line already says the Direct Post account check is pending.
    if (platform == SocialPlatform.tiktok &&
        _isTikTokDirect &&
        !_hasCreatorLimit) {
      return null;
    }
    return (
      uploaderText(context, 'ผ่านเกณฑ์เวลา', 'Within time limit'),
      AppTheme.successInk,
    );
  }

  Widget _buildRow(BuildContext context, SocialPlatform platform) {
    final status = _status(context, platform);
    final trimmed = trimmedRanges[platform];
    final editTrim = onEditTrim;
    final isTikTok = platform == SocialPlatform.tiktok;
    final tikTokNote = isTikTok ? _tikTokNote(context) : null;
    final labelStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: AppTheme.textPrimary,
        );
    return Padding(
      key: ValueKey('video-duration-${platform.apiValue}'),
      padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SocialPlatformLogo(platform: platform),
          const SizedBox(width: AppTheme.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isTikTok)
                  // Wraps instead of overflowing at large text sizes.
                  Wrap(
                    spacing: AppTheme.spaceXs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      PostDeeBalancedWrap(child: Text(platform.localizedLabel(postDeeLanguageCode(context)), style: labelStyle)),
                      PostDeeBalancedWrap(child: Text('·',
                          style: labelStyle?.copyWith(
                              color: AppTheme.textSecondary))),
                      PostDeeBalancedWrap(child: Text(
                        _tikTokModeLabel(context),
                        style: labelStyle?.copyWith(
                          fontWeight: FontWeight.w400,
                          color: AppTheme.textSecondary,
                        ),
                      )),
                    ],
                  )
                else
                  PostDeeBalancedWrap(child: Text(platform.localizedLabel(postDeeLanguageCode(context)), style: labelStyle)),
                const SizedBox(height: AppTheme.spaceXs),
                Wrap(
                  spacing: AppTheme.spaceMd,
                  runSpacing: AppTheme.spaceXs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PostDeeBalancedWrap(child: Text(
                      _range(context, platform),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                    )),
                    if (status != null)
                      PostDeeBalancedWrap(child: Text(
                        status.$1,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: status.$2),
                      )),
                  ],
                ),
                if (trimmed != null) ...[
                  // The part sent, with "Edit part" beside it; the action
                  // moves under the part when both do not fit one line.
                  Wrap(
                    spacing: AppTheme.spaceSm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: AppTheme.spaceXs),
                        child: PostDeeBalancedWrap(child: Text(
                          keepWordsTogether(uploaderText(
                              context,
                              'ส่งช่วง ${formatTrimTime(trimmed.startSeconds)}–${formatTrimTime(trimmed.endSeconds)}',
                              'Sends ${formatTrimTime(trimmed.startSeconds)}–${formatTrimTime(trimmed.endSeconds)}')),
                          key: ValueKey(
                              'video-duration-part-${platform.apiValue}'),
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppTheme.textSecondary,
                                  ),
                        )),
                      ),
                      if (editTrim != null)
                        TextButton(
                          key: ValueKey(
                              'video-duration-edit-trim-${platform.apiValue}'),
                          onPressed: () => editTrim(platform),
                          child: PostDeeOneLine(
                              child: Text(
                                  trimText(context, 'แก้ช่วง', 'Edit trim'))),
                        ),
                    ],
                  ),
                ],
                if (isTikTok &&
                    (_isTikTokDirect || tikTokDirectPostAvailable)) ...[
                  if (tikTokNote != null) ...[
                    const SizedBox(height: AppTheme.spaceXs),
                    PostDeeBalancedWrap(child: Text(tikTokNote,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppTheme.textSecondary,
                            ))),
                  ],
                  if (isLoadingTikTokLimit)
                    Padding(
                        padding: const EdgeInsets.only(top: AppTheme.spaceXs),
                        child: Row(children: [
                          const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: AppTheme.spaceSm),
                          Expanded(
                              child: PostDeeBalancedWrap(child: Text(
                                  uploaderText(
                                      context,
                                      'กำลังตรวจบัญชี TikTok...',
                                      'Checking TikTok account...'),
                                  style:
                                      Theme.of(context).textTheme.bodySmall))),
                        ])),
                  if (tikTokLimitFailed && tikTokConnected) ...[
                    PostDeeBalancedWrap(child: Text(
                        uploaderText(context, 'ตรวจขีดจำกัดบัญชีไม่สำเร็จ',
                            'Could not check the account limit'),
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppTheme.textSecondary))),
                    Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          key: const ValueKey('video-duration-tiktok-retry'),
                          onPressed:
                              isLoadingTikTokLimit ? null : onRetryTikTokLimit,
                          child:
                              PostDeeBalancedWrap(child: Text(uploaderText(context, 'ลองใหม่', 'Try again'))),
                        )),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duration = durationSeconds;
    final measured = duration != null && duration.isFinite && duration > 0;
    final displayedSeconds = measured
        ? (duration == duration.roundToDouble()
            ? duration.toInt().toString()
            : duration.toStringAsFixed(1))
        : null;
    final listed = listedPlatforms;
    final noteStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppTheme.textSecondary,
          height: 1.5,
        );
    // Each note belongs to one channel's row and shows only with it.
    final notes = [
      // One short sentence per line (owner, 2026-12-06): the TikTok row
      // already shows the account's limit, so the note no longer repeats
      // that the length depends on the account. Only a draft needs finishing
      // in the TikTok app; a Direct Post goes live by itself.
      if (listed.contains(SocialPlatform.tiktok) && !_isTikTokDirect)
        PostDeeBalancedWrap(
          key: const ValueKey('video-duration-note-tiktok'),
          child: Text(
            keepWordsTogether(trimText(
                context,
                'ร่างใน TikTok ต้องไปโพสต์ต่อในแอป TikTok',
                'Finish TikTok drafts in the TikTok app.')),
            style: noteStyle,
          ),
        ),
      if (listed.contains(SocialPlatform.youtubeShorts))
        PostDeeBalancedWrap(
          key: const ValueKey('video-duration-note-shorts'),
          child: Text(
            keepWordsTogether(trimText(
                context,
                'คลิปแนวนอนจะเติมแถบดำให้เป็น Shorts อัตโนมัติ',
                'Landscape clips get black bars to post as Shorts.')),
            style: noteStyle,
          ),
        ),
    ];
    return PostDeeCard(
      key: const ValueKey('video-duration-guide'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeBalancedWrap(child: Text(
            uploaderText(context, 'ความยาวคลิปที่แต่ละช่องทางรับได้',
                'Video length by channel'),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
          )),
          const SizedBox(height: AppTheme.spaceXs),
          PostDeeBalancedWrap(child: Text(
            measured
                ? uploaderText(
                    context,
                    'คลิปนี้ยาว $displayedSeconds วินาที',
                    displayedSeconds == '1'
                        ? 'This clip: 1 second'
                        : 'This clip: $displayedSeconds seconds')
                : uploaderText(context, 'เงื่อนไขการส่งผ่าน PostDee',
                    'Limits when sending through PostDee'),
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppTheme.textSecondary),
          )),
          const SizedBox(height: AppTheme.spaceXs),
          for (var index = 0; index < listed.length; index++) ...[
            if (index > 0) Divider(height: 1, color: AppTheme.borderSoft),
            _buildRow(context, listed[index]),
          ],
          if (notes.isNotEmpty) ...[
            Divider(height: 1, color: AppTheme.borderSoft),
            const SizedBox(height: AppTheme.spaceMd),
            for (var index = 0; index < notes.length; index++) ...[
              if (index > 0) const SizedBox(height: AppTheme.spaceXs),
              notes[index],
            ],
          ],
        ],
      ),
    );
  }
}
