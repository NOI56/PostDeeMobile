import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../core/localization/postdee_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../reminders/reminder_status.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_toast.dart';
import 'clip_display_name.dart';
import 'cover_editor_screen.dart';
import 'cover_image_processor.dart';
import 'first_comment_targets.dart';
import 'picture_content_box.dart';
import 'picture_content_cover.dart';
import 'platform_publish_settings.dart';
import 'reminder_post_texts_card.dart';
import 'review_localizations.dart';
import 'tiktok_publishing_settings_sheet.dart';

String? publishReviewOutcomeFor(
  SocialPlatform platform, {
  required PlatformPublishSettings settings,
  DateTime? scheduledAt,
}) {
  switch (platform) {
    case SocialPlatform.tiktok:
      return switch (settings.tiktokPublishMode) {
        TikTokPublishMode.inboxDraft =>
          '${_providerDraftTimingLabel(scheduledAt, destination: 'TikTok')} ส่งไปจริงและใช้เครดิตโพสต์',
        TikTokPublishMode.directPost => settings.canSubmit(platform)
            ? 'โพสต์ตรง (${tikTokPrivacyLabel(settings.tiktokPrivacyLevel!)}) TikTok อาจประมวลผลหลายนาที'
            : 'ตั้งค่า TikTok ยังไม่ครบ',
      };
    case SocialPlatform.youtubeShorts:
      if (!settings.canSubmit(platform)) return 'ตั้งค่า YouTube ยังไม่ครบ';
      return switch (settings.youtubeVisibility) {
        YouTubeVisibility.private => 'ส่วนตัว (Private)',
        YouTubeVisibility.unlisted => 'ไม่เป็นสาธารณะ (Unlisted)',
        YouTubeVisibility.public => 'สาธารณะ (Public)',
      };
    case SocialPlatform.instagramReels:
      return settings.instagramShareToFeed ? 'Reels + ฟีด' : 'Reels อย่างเดียว';
    case SocialPlatform.facebookReels:
      return switch (settings.facebookPublishMode) {
        FacebookPublishMode.publish => 'เผยแพร่บนเพจ',
        FacebookPublishMode.pageDraft =>
          '${scheduledAt == null ? 'เก็บเป็นร่างบนเพจ Facebook' : _providerDraftTimingLabel(scheduledAt, destination: 'Facebook Page')} ส่งไปจริงและใช้เครดิตโพสต์',
        null => 'ตั้งค่า Facebook ยังไม่ครบ',
      };
    case SocialPlatform.threads:
      // [settings] is resolved for the caption, so this is the topic sent.
      return threadsTopicOutcome(settings.threadsTopicTag ?? '');
    case SocialPlatform.instagramPersonal:
    case SocialPlatform.facebookProfile:
    case SocialPlatform.facebookGroup:
      // The review row says how a reminder works instead (reminder line).
      return reminderChannelOutcome;
    case SocialPlatform.shopeeVideo:
    case SocialPlatform.lazadaVideo:
      return null;
  }
}

String publishReviewPlatformLabel(SocialPlatform platform) => platform.label;

/// What a reminder kind's outcome is (Thai source text; the channel and
/// review localizers translate it).
const reminderChannelOutcome = 'แจ้งเตือนให้โพสต์เอง';

/// The Threads line of review and of the channel row: the topic the post
/// gets, or that it has none. Thai source text; the review and channel
/// localizers translate it and keep the topic as typed.
String threadsTopicOutcome(String topic) =>
    topic.isEmpty ? 'ไม่มีหัวข้อ' : 'หัวข้อ: #$topic';

/// Thai source text of the review note that Threads chooses the cover.
const threadsCoverReviewNote = 'Threads เลือกหน้าปกจากคลิปเอง';

/// The time [platform] will be sent at: its own entry in
/// [platformScheduledAt] when per-channel times are given (a channel missing
/// from that map falls back to the shared time), otherwise [scheduledAt].
DateTime? publishReviewTimeFor(
  SocialPlatform platform, {
  DateTime? scheduledAt,
  Map<SocialPlatform, DateTime?>? platformScheduledAt,
}) =>
    platformScheduledAt != null && platformScheduledAt.containsKey(platform)
        ? platformScheduledAt[platform]
        : scheduledAt;

bool publishReviewCanConfirm({
  required List<SocialPlatform> platforms,
  required PlatformPublishSettings platformSettings,
  required Map<SocialPlatform, String> connectionDisplayNames,
  DateTime? scheduledAt,
  Map<SocialPlatform, DateTime?>? platformScheduledAt,
}) =>
    platforms.isNotEmpty &&
    platforms.every(
      (platform) =>
          connectionDisplayNames[platform]?.trim().isNotEmpty == true &&
          platformSettings.canSubmit(platform) &&
          publishReviewOutcomeFor(
                platform,
                settings: platformSettings,
                scheduledAt: publishReviewTimeFor(platform,
                    scheduledAt: scheduledAt,
                    platformScheduledAt: platformScheduledAt),
              ) !=
              null,
    );

/// Review content of the final wizard step (the standalone review screen was
/// removed as unused in launch audit C21).
/// The caller owns scrolling, navigation, and the explicit publish action.
class PublishReviewSummary extends StatelessWidget {
  const PublishReviewSummary({
    super.key,
    required this.videoName,
    required this.caption,
    required this.platforms,
    required this.scheduledAt,
    this.platformSettings = const PlatformPublishSettings(),
    this.connectionDisplayNames = const {},
    this.coverResult,
    this.coverContent,
    this.onPreview,
    this.previewButtonKey,
    this.onEditPlatforms,
    this.showSchedule = true,
    this.previewImagePath,
    this.previewImageBytes,
    this.videoAspectLabel,
    this.platformScheduledAt,
    this.platformFooters = const {},
    this.tiktokDraftCaptionIncluded = true,
    this.reminderPlatforms = const {},
    this.automaticFirstCommentPlatforms = const {},
  });

  final String videoName;
  final String caption;
  final List<SocialPlatform> platforms;
  final DateTime? scheduledAt;
  final PlatformPublishSettings platformSettings;
  final Map<SocialPlatform, String> connectionDisplayNames;
  final CoverEditorResult? coverResult;

  /// See [PublishReviewThumbnail.coverContent].
  final PictureContentBox? coverContent;

  /// The TikTok connection's `inboxDraftCaptionIncluded`. False adds a line
  /// to a TikTok draft row saying the caption must be written in TikTok.
  final bool tiktokDraftCaptionIncluded;

  /// Per-channel times when each channel is scheduled separately (null value
  /// = post now). Null keeps the shared [scheduledAt] for every channel.
  final Map<SocialPlatform, DateTime?>? platformScheduledAt;
  final VoidCallback? onPreview;
  final Key? previewButtonKey;
  final VoidCallback? onEditPlatforms;
  final bool showSchedule;
  final String? previewImagePath;
  final Uint8List? previewImageBytes;

  /// The clip's real shape, such as 16:9 or 9:16. Null shows no badge.
  final String? videoAspectLabel;

  /// Extra lines the caller adds at the bottom of a channel's row (already
  /// localized), such as the part of the clip a trimmed channel is sent.
  final Map<SocialPlatform, Widget> platformFooters;

  /// See [PublishReviewChannelList.reminderPlatforms].
  final Set<SocialPlatform> reminderPlatforms;

  /// See [PublishReviewChannelList.automaticFirstCommentPlatforms].
  final Set<SocialPlatform> automaticFirstCommentPlatforms;

  String _scheduleLabel(BuildContext context) {
    final at = scheduledAt;
    if (at == null) {
      return localizeReviewMessage(context, 'โพสต์ทันที');
    }
    return postDeeDateTime(at,
        languageCode: postDeeLanguageCode(context));
  }

  @override
  Widget build(BuildContext context) {
    final trimmedCaption = caption.trim();
    final resolvedSettings = platformSettings.resolvedForCaption(caption);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 88,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PublishReviewThumbnail(
                    coverResult: coverResult,
                    coverContent: coverContent,
                    previewImagePath: previewImagePath,
                    previewImageBytes: previewImageBytes,
                    videoAspectLabel: videoAspectLabel,
                    onPreview: onPreview,
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    key: previewButtonKey ??
                        const ValueKey('publish-review-preview'),
                    onPressed: onPreview,
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.accentCyanInk,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 6),
                      textStyle: AppTheme.uiFont(
                          fontSize: AppTheme.fontCaption, fontWeight: FontWeight.w700),
                    ),
                    child: const ReviewText('พรีวิว', textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ReviewText(
                    'แคปชั่น',
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 5),
                  PostDeeBalancedWrap(child: Text(
                    platformSettings.usePlatformCaptions
                        ? localizeReviewMessage(context, 'ใช้แคปชั่นแยกตามช่องทางด้านล่าง')
                        : trimmedCaption.isEmpty
                            ? localizeReviewMessage(context, '(ไม่มีแคปชั่น)')
                            : trimmedCaption,
                    style: TextStyle(
                      fontSize: AppTheme.fontLabel,
                      height: 1.5,
                      color: trimmedCaption.isEmpty
                          ? AppTheme.textMuted
                          : AppTheme.textPrimary,
                    ),
                  )),
                  // A picker media id ("1000001709.mp4") tells the seller
                  // nothing, so only a real clip name is listed.
                  if (isMeaningfulClipName(videoName)) ...[
                    const SizedBox(height: 8),
                    Text(
                      videoName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppTheme.fontMicro,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (platformSettings.usePlatformCaptions) ...[
          const SizedBox(height: 14),
          for (final platform in platforms)
            Container(
              key: ValueKey('publish-review-caption-${platform.apiValue}'),
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                  color: AppTheme.glass,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  border: Border.all(color: AppTheme.border)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    SocialPlatformLogo(platform: platform, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                        child: PostDeeBalancedWrap(child: Text(platform.localizedLabel(postDeeLanguageCode(context)),
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)))),
                  ]),
                  const SizedBox(height: 8),
                  PostDeeBalancedWrap(child: Text(platformSettings
                      .effectiveCaption(platform, caption)
                      .trim())),
                ],
              ),
            ),
        ],
        if (coverResult != null) ...[
          const SizedBox(height: 12),
          ReviewText(
            'หน้าปกเลือกจากวินาทีที่ '
            '${(coverResult!.coverFrameTimeMs / 1000).toStringAsFixed(1)}',
            key: const ValueKey('publish-review-cover-time'),
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: AppTheme.fontCaption,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          CoverPlatformCapabilityNotice(
            platforms: platforms,
            compact: true,
          ),
        ],
        const SizedBox(height: 18),
        PublishReviewChannelList(
          platforms: platforms,
          platformSettings: resolvedSettings,
          connectionDisplayNames: connectionDisplayNames,
          scheduledAt: scheduledAt,
          platformScheduledAt: platformScheduledAt,
          onEditPlatforms: onEditPlatforms,
          platformFooters: platformFooters,
          tiktokDraftCaptionIncluded: tiktokDraftCaptionIncluded,
          reminderPlatforms: reminderPlatforms,
          automaticFirstCommentPlatforms: automaticFirstCommentPlatforms,
        ),
        if (showSchedule) ...[
          const SizedBox(height: 9),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: AppTheme.border),
            ),
            child: _SummaryRow(
              label: 'ตั้งเวลา',
              value: _scheduleLabel(context),
              valueColor: AppTheme.textPrimary,
            ),
          ),
        ],
      ],
    );
  }
}

/// The "โพสต์ไปยัง N ช่องทาง" part of review: one row per channel with its
/// account and how it will be posted, the YouTube upload notice, and a
/// warning when something cannot be confirmed. A single post and a clip set
/// show the same list.
class PublishReviewChannelList extends StatelessWidget {
  const PublishReviewChannelList({
    super.key,
    required this.platforms,
    required this.platformSettings,
    this.platformSettingsByPlatform = const {},
    this.connectionDisplayNames = const {},
    this.scheduledAt,
    this.platformScheduledAt,
    this.onEditPlatforms,
    this.platformFooters = const {},
    this.showYouTubeTitle = true,
    this.tiktokDraftCaptionIncluded = true,
    this.reminderPlatforms = const {},
    this.automaticFirstCommentPlatforms = const {},
  });

  final List<SocialPlatform> platforms;

  /// Channels that are reminder channels of the chosen account (reminder
  /// channels, 2026-12-16): PostDee only reminds the member to post them, so
  /// their rows show that instead of automatic-post settings.
  final Set<SocialPlatform> reminderPlatforms;

  /// The automatic channels whose connection says PostDee posts the first
  /// comment (round 2, 2026-12-17; TikTok, YouTube Shorts and Threads since
  /// round 3, first_comment_targets.dart). Those among [platforms] whose
  /// own settings allow it ([firstCommentAllowedBySettings]: TikTok as a
  /// Direct Post that allows comments, YouTube not made for kids) show the
  /// post's first comment too.
  final Set<SocialPlatform> automaticFirstCommentPlatforms;

  /// Settings already resolved for the caption.
  final PlatformPublishSettings platformSettings;

  /// A channel's own settings when they come from another draft, such as the
  /// first part of a clip set that goes to it. Missing channels use
  /// [platformSettings].
  final Map<SocialPlatform, PlatformPublishSettings> platformSettingsByPlatform;
  final Map<SocialPlatform, String> connectionDisplayNames;
  final DateTime? scheduledAt;
  final Map<SocialPlatform, DateTime?>? platformScheduledAt;
  final VoidCallback? onEditPlatforms;
  final Map<SocialPlatform, Widget> platformFooters;

  /// False when the YouTube title is shown elsewhere, such as under each part
  /// of a clip set, because every part has its own.
  final bool showYouTubeTitle;

  /// See [PublishReviewSummary.tiktokDraftCaptionIncluded].
  final bool tiktokDraftCaptionIncluded;

  PlatformPublishSettings _settingsFor(SocialPlatform platform) =>
      platformSettingsByPlatform[platform] ?? platformSettings;

  bool _isReminder(SocialPlatform platform) =>
      reminderPlatforms.contains(platform) || platform.isReminder;

  /// The chosen automatic channels that take the first comment.
  Set<SocialPlatform> get _automaticFirstComment => {
        for (final platform in platforms)
          if (!_isReminder(platform) &&
              automaticFirstCommentBrands.contains(platform) &&
              automaticFirstCommentPlatforms.contains(platform) &&
              firstCommentAllowedBySettings(platform, _settingsFor(platform)))
            platform,
      };

  FirstCommentTargets? get _firstCommentTargets {
    final reminder = platforms.any(_isReminder);
    final automatic = _automaticFirstComment.isNotEmpty;
    if (reminder && automatic) return FirstCommentTargets.both;
    if (reminder) return FirstCommentTargets.reminder;
    if (automatic) return FirstCommentTargets.automatic;
    return null;
  }

  /// The channel whose settings hold the post's texts: the first reminder
  /// channel, else the first automatic one that takes the comment.
  SocialPlatform? get _firstCommentHolder =>
      platforms.where(_isReminder).firstOrNull ??
      platforms.where(_automaticFirstComment.contains).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final hasMissingConnectionIdentity = platforms.any(
      (platform) => connectionDisplayNames[platform]?.trim().isNotEmpty != true,
    );
    final hasUnknownOutcome = platforms.isEmpty ||
        platforms.any((platform) => !publishReviewCanConfirm(
              platforms: [platform],
              platformSettings: _settingsFor(platform),
              connectionDisplayNames: connectionDisplayNames,
              scheduledAt: scheduledAt,
              platformScheduledAt: platformScheduledAt,
            ));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ReviewText(
              'โพสต์ไปยัง ${platforms.length} ช่องทาง',
              style: TextStyle(
                fontSize: AppTheme.fontLabel,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            if (onEditPlatforms != null)
              _ReviewEditButton(
                section: 'platforms',
                label: 'แก้ไข',
                onPressed: onEditPlatforms!,
              ),
          ],
        ),
        const SizedBox(height: 10),
        for (final platform in platforms)
          _PlatformOutcomeRow(
            platform: platform,
            settings: _settingsFor(platform),
            scheduledAt: publishReviewTimeFor(platform,
                scheduledAt: scheduledAt,
                platformScheduledAt: platformScheduledAt),
            connectionDisplayName: connectionDisplayNames[platform],
            footer: platformFooters[platform],
            showYouTubeTitle: showYouTubeTitle,
            tiktokDraftCaptionIncluded: tiktokDraftCaptionIncluded,
            reminder: _isReminder(platform),
          ),
        // The first comment and the note belong to the whole post, so they
        // show once under the channels (reminder channels, 2026-12-17; an
        // automatic channel takes the comment since round 2).
        if (_firstCommentHolder case final holder?)
          ReminderPostTextsSummary(
            key: const ValueKey('publish-review-reminder-texts'),
            firstComment: _settingsFor(holder).firstComment,
            note: _settingsFor(holder).reminderNote,
            targets: _firstCommentTargets!,
          ),
        if (platforms.contains(SocialPlatform.youtubeShorts)) ...[
          const YouTubeUploadNotice(),
          const SizedBox(height: 9),
        ],
        if (hasUnknownOutcome) ...[
          Container(
            key: const ValueKey('publish-review-unknown-outcome'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            margin: const EdgeInsets.only(bottom: 9),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .errorContainer
                  .withValues(alpha: 0.34),
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(
                color:
                    Theme.of(context).colorScheme.error.withValues(alpha: 0.42),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 18,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ReviewText(
                    platforms.isEmpty
                        ? 'ยังไม่ได้เลือกช่องทาง กลับไปเลือกก่อนโพสต์'
                        : hasMissingConnectionIdentity
                            ? 'ยังตรวจบัญชีหรือเพจของบางช่องทางไม่ได้ กรุณารีเฟรชหรือเชื่อมต่ออีกครั้ง'
                            : 'ยังตรวจรูปแบบเผยแพร่ของบางช่องทางไม่ได้ กรุณากลับไปเลือกช่องทางอีกครั้ง',
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The review line naming the YouTube video title, already localized.
String publishReviewYouTubeTitleLine(BuildContext context, String title) {
  final trimmed = title.trim();
  return reviewText(
      context,
      'ชื่อวิดีโอ: ${trimmed.isEmpty ? 'ยังไม่ระบุ' : trimmed}',
      'Video title: ${trimmed.isEmpty ? 'Not specified' : trimmed}');
}

/// The clip's picture in review: its cover, else [previewImagePath] or
/// [previewImageBytes], else [fallback], else a play mark. Tapping it calls
/// [onPreview].
class PublishReviewThumbnail extends StatelessWidget {
  const PublishReviewThumbnail({
    super.key,
    required this.coverResult,
    this.coverContent,
    this.previewImagePath,
    this.previewImageBytes,
    this.videoAspectLabel,
    this.onPreview,
    this.fallback,
    this.tapKey = const ValueKey('publish-review-thumbnail'),
  });

  final CoverEditorResult? coverResult;

  /// The picture between black bars in [coverResult] when the post fills
  /// the screen from it ([pictureContentInCover]): the cover is shown cut
  /// from it, as the send uploads it.
  final PictureContentBox? coverContent;
  final String? previewImagePath;
  final Uint8List? previewImageBytes;
  final String? videoAspectLabel;
  final VoidCallback? onPreview;

  /// Drawn when there is no cover or preview image, such as the clip's still.
  final Widget? fallback;
  final Key tapKey;

  @override
  Widget build(BuildContext context) {
    final bytes =
        coverResult == null ? previewImageBytes : coverResult!.imageBytes;
    final hasBytes = bytes?.isNotEmpty == true;
    final path = (coverResult?.localImagePath ?? previewImagePath)?.trim();
    final file = path == null || path.isEmpty ? null : File(path);
    final hasImage = hasBytes || file?.existsSync() == true;
    final imageKey = ValueKey(coverResult == null
        ? 'publish-review-preview-image'
        : 'publish-review-cover-image');
    final aspectLabel = videoAspectLabel?.trim();

    final thumbnail = Container(
      width: 88,
      height: 120,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE7EFE9), Color(0xFFD6E3DA)],
        ),
      ),
      child: Stack(
        children: [
          if (hasImage)
            Positioned.fill(
              child: ChosenCoverPicture(
                bytes: hasBytes ? bytes : null,
                file: hasBytes ? null : file,
                content: coverResult == null ? null : coverContent,
                imageKey: imageKey,
              ),
            )
          else if (fallback case final fallback?)
            Positioned.fill(child: fallback)
          else
            const Center(
              child: Icon(
                Icons.play_arrow_rounded,
                size: 30,
                color: Color(0xFF8FA197),
              ),
            ),
          if (aspectLabel != null && aspectLabel.isNotEmpty)
            Positioned(
              bottom: 6,
              right: 6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: PostDeeBalancedWrap(child: Text(
                    aspectLabel,
                    key: const ValueKey('publish-review-video-aspect'),
                    style: const TextStyle(
                      fontSize: AppTheme.fontMicro,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  )),
                ),
              ),
            ),
        ],
      ),
    );
    if (onPreview == null) return thumbnail;
    return Semantics(
      button: true,
      label: localizeReviewMessage(context, 'ดูตัวอย่างคลิป'),
      child: PostDeePressFeedback(child: InkWell(
        key: tapKey,
        onTap: onPreview,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: thumbnail,
      )),
    );
  }
}

class _ReviewEditButton extends StatelessWidget {
  const _ReviewEditButton({
    required this.section,
    required this.label,
    required this.onPressed,
  });

  final String section;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        key: ValueKey('publish-review-edit-$section'),
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: AppTheme.accentCyanInk,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          textStyle: AppTheme.uiFont(fontSize: AppTheme.fontCaption, fontWeight: FontWeight.w700),
        ),
        child: ReviewText(label, textAlign: TextAlign.center),
      );
}

class _PlatformOutcomeRow extends StatelessWidget {
  const _PlatformOutcomeRow({
    required this.platform,
    required this.settings,
    required this.scheduledAt,
    this.connectionDisplayName,
    this.footer,
    this.showYouTubeTitle = true,
    this.tiktokDraftCaptionIncluded = true,
    this.reminder = false,
  });

  final SocialPlatform platform;
  final PlatformPublishSettings settings;
  final DateTime? scheduledAt;
  final String? connectionDisplayName;
  final Widget? footer;
  final bool showYouTubeTitle;
  final bool tiktokDraftCaptionIncluded;

  /// A reminder channel: one line on how it works replaces the outcome, the
  /// detail lines and the Instagram note, which are for automatic posts.
  final bool reminder;

  @override
  Widget build(BuildContext context) {
    final outcome = publishReviewOutcomeFor(
      platform,
      settings: settings,
      scheduledAt: scheduledAt,
    );
    final hasConnectionIdentity =
        connectionDisplayName?.trim().isNotEmpty == true;
    final isKnown = outcome != null &&
        settings.canSubmit(platform) &&
        hasConnectionIdentity;
    // The draft carries only the video, so the seller writes the caption in
    // TikTok; said here as well as in the TikTok settings sheet.
    final tiktokDraftWithoutCaption = platform == SocialPlatform.tiktok &&
        settings.tiktokPublishMode == TikTokPublishMode.inboxDraft &&
        !tiktokDraftCaptionIncluded;
    final app = reminderAppName(platform.apiValue);
    final reminderLine = reminder
        ? reviewText(
            context,
            'PostDee จะเตือนเมื่อถึงเวลา แล้วคุณกดโพสต์ในแอป $app เอง',
            'PostDee will remind you when it is time. Then you post it in the $app app yourself.')
        : null;
    final details = reminder ? const <String>[] : switch (platform) {
      SocialPlatform.tiktok
          when settings.tiktokPublishMode == TikTokPublishMode.directPost =>
        [
          'ความคิดเห็น: ${settings.tiktokAllowComment ? 'เปิด' : 'ปิด'}, Duet: ${settings.tiktokAllowDuet ? 'เปิด' : 'ปิด'}, Stitch: ${settings.tiktokAllowStitch ? 'เปิด' : 'ปิด'}',
          'โปรโมตแบรนด์ตนเอง: ${_answerLabel(settings.tiktokBrandOrganicToggle, yes: 'ใช่', no: 'ไม่ใช่')}',
          'เนื้อหาที่มีผู้สนับสนุน: ${_answerLabel(settings.tiktokBrandContentToggle, yes: 'ใช่', no: 'ไม่ใช่')}',
          'สร้างโดย AI: ${_answerLabel(settings.tiktokIsAigc, yes: 'ใช่', no: 'ไม่ใช่')}',
          // TikTok's own declaration, shown before the seller posts: a
          // channel set up when chosen never showed its settings sheet
          // (owner decision 2026-12-17).
          settings.tiktokMusicUsageConfirmed
              ? 'เมื่อโพสต์ ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok'
              : 'ข้อกำหนดการใช้เพลง TikTok: ยังไม่ยืนยัน',
          if (settings.tiktokBrandContentToggle)
            'นโยบายเนื้อหาที่มีผู้สนับสนุน: ${settings.tiktokBrandedContentPolicyConfirmed ? 'ยืนยันแล้ว' : 'ยังไม่ยืนยัน'}',
        ],
      SocialPlatform.youtubeShorts => [
          'สำหรับเด็ก: ${_answerLabel(settings.youtubeMadeForKids, yes: 'ใช่', no: 'ไม่ใช่')}',
          'ภาพหรือเสียงจาก AI ที่ดูเหมือนจริง: ${_answerLabel(settings.youtubeContainsSyntheticMedia, yes: 'มี', no: 'ไม่มี')}',
        ],
      SocialPlatform.instagramReels => [
          _optionalAiDeclarationLabel(settings.instagramIsAiGenerated),
        ],
      SocialPlatform.facebookReels => [
          _optionalAiDeclarationLabel(settings.facebookIsAiGenerated),
        ],
      // No cover choice is sent to Threads.
      SocialPlatform.threads => const [threadsCoverReviewNote],
      _ => const <String>[],
    };
    // Every line is localized; the title is localized as a whole sentence.
    final lines = [
      if (platform == SocialPlatform.youtubeShorts && showYouTubeTitle)
        publishReviewYouTubeTitleLine(context, settings.youtubeTitle),
      for (final detail in details) localizeReviewMessage(context, detail),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          SocialPlatformLogo(platform: platform, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PostDeeBalancedWrap(child: Text(
                  platform.localizedLabel(postDeeLanguageCode(context)),
                  style: TextStyle(
                    fontSize: AppTheme.fontLabel,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                )),
                // A reminder channel still named after its kind shows the
                // name once (owner's emulator walk, 2026-12-17).
                if (hasConnectionIdentity &&
                    !(platform.isReminder &&
                        reminderNameRepeats(connectionDisplayName,
                            platform.localizedLabel(
                                postDeeLanguageCode(context))))) ...[
                  const SizedBox(height: 1),
                  PostDeeBalancedWrap(child: Text(
                    connectionDisplayName!.trim(),
                    style: TextStyle(
                      fontSize: AppTheme.fontMicro,
                      color: AppTheme.textMuted,
                    ),
                  )),
                  // A hidden repeat still has its account: only a channel
                  // without one says it could not be checked.
                ] else if (!hasConnectionIdentity) ...[
                  const SizedBox(height: 1),
                  ReviewText(
                    'ยังตรวจบัญชีของช่องทางนี้ไม่ได้',
                    style: TextStyle(
                      fontSize: AppTheme.fontMicro,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 2),
                if (reminderLine != null)
                  PostDeeBalancedWrap(
                    key: ValueKey(
                        'publish-review-outcome-${platform.apiValue}'),
                    child: Text(
                      keepWordsTogether(reminderLine),
                      style: TextStyle(
                        fontSize: AppTheme.fontCaption,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: isKnown
                            ? AppTheme.textSecondary
                            : Theme.of(context).colorScheme.error,
                      ),
                    ),
                  )
                else
                  ReviewText(
                    outcome ?? 'ยังไม่ทราบรูปแบบเผยแพร่',
                    key: ValueKey(
                      'publish-review-outcome-${platform.apiValue}',
                    ),
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      fontWeight: FontWeight.w600,
                      color: isKnown
                          ? AppTheme.textSecondary
                          : Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (lines.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: PostDeeBalancedWrap(child: Text(
                        line,
                        style: TextStyle(
                          fontSize: AppTheme.fontCaption,
                          height: 1.4,
                          color: AppTheme.textSecondary,
                        ),
                      )),
                    ),
                ],
                if (tiktokDraftWithoutCaption) ...[
                  const SizedBox(height: 5),
                  PostDeeBalancedWrap(child: Text(
                    reviewText(
                        context,
                        'แคปชั่นจะไม่ถูกส่งไปกับร่างใน TikTok '
                            'เขียนแคปชั่นในแอป TikTok ตอนโพสต์',
                        'The caption is not sent with the TikTok draft. '
                            'Write it in the TikTok app when you post.'),
                    key: const ValueKey('publish-review-tiktok-draft-no-caption'),
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                    ),
                  )),
                ],
                if (platform == SocialPlatform.instagramReels && !reminder) ...[
                  const SizedBox(height: 5),
                  ReviewText(
                    'Instagram ตั้งเป็นส่วนตัวรายโพสต์ไม่ได้ ถ้าบัญชีเป็นสาธารณะ ทุกคนจะเห็นวิดีโอนี้',
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      height: 1.4,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
                if (footer case final footer?) ...[
                  const SizedBox(height: 5),
                  footer,
                ],
              ],
            ),
          ),
          Icon(
            isKnown ? Icons.check_circle : Icons.error_outline,
            size: 20,
            color: isKnown
                ? AppTheme.accentCyanInk
                : Theme.of(context).colorScheme.error,
          ),
        ],
      ),
    );
  }
}

String _optionalAiDeclarationLabel(bool? value) =>
    'สร้างโดย AI: ${value == null ? 'ยังไม่ระบุ (ไม่บังคับ)' : _answerLabel(value, yes: 'ใช่', no: 'ไม่ใช่')}';

String _answerLabel(bool? value, {required String yes, required String no}) =>
    value == null
        ? 'ยังไม่ระบุ'
        : value
            ? yes
            : no;

/// YouTube requires this notice on the screen where an upload is confirmed.
class YouTubeUploadNotice extends StatelessWidget {
  const YouTubeUploadNotice({super.key});

  Future<void> _openTerms(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse('https://m.youtube.com/terms'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // A missing browser/plugin must not interrupt or confirm a post.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(postDeeToast(
        const ReviewText(
            'เปิดข้อกำหนด YouTube ไม่สำเร็จ ลองใหม่หรือเปิด m.youtube.com/terms ในเบราว์เซอร์'),
        icon: Icons.open_in_new_rounded,
        tone: PostDeeToastTone.error,
      ));
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('publish-review-youtube-notice'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(color: AppTheme.borderSoft),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ReviewText(
              'เมื่อกดยืนยันโพสต์หรือตั้งเวลา คุณรับรองว่าเนื้อหาที่อัปโหลดเป็นไปตามข้อกำหนดการให้บริการ YouTube รวมถึงกฎชุมชน โปรดอย่าละเมิดลิขสิทธิ์หรือความเป็นส่วนตัวของผู้อื่น',
              style: TextStyle(
                fontSize: AppTheme.fontCaption,
                height: 1.5,
                color: AppTheme.textSecondary,
              ),
            ),
            TextButton(
              key: const ValueKey('publish-review-youtube-terms'),
              onPressed: () => _openTerms(context),
              child: const ReviewText('อ่านข้อกำหนด YouTube'),
            ),
          ],
        ),
      );
}

String _providerDraftTimingLabel(
  DateTime? scheduledAt, {
  required String destination,
}) {
  if (scheduledAt == null) return 'ส่งเป็นร่างเข้า $destination';
  // A sentence ("send to drafts at …"), so it keeps "เวลา … น." around the
  // shared short date and clock. review_localizations.dart parses this shape.
  final date = postDeeDate(scheduledAt, languageCode: 'th', withYear: false);
  return 'ส่งเข้าร่าง $destination เวลา $date ${postDeeTime(scheduledAt)} น.';
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: ReviewText(
              label,
              style: TextStyle(
                fontSize: AppTheme.fontLabel,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: PostDeeBalancedWrap(child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: AppTheme.fontLabel,
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            )),
          ),
        ],
      ),
    );
  }
}
