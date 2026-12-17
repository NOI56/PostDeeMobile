import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_spring_motion.dart';
import 'ai_caption_wait_art.dart';
import 'caption_localizations.dart';
import 'instagram_hashtag_limit.dart';
import 'threads_topic.dart';

/// The channels that may have a caption of their own, in display order.
/// Every reminder kind (2026-12-17) has its own, next to its brand.
const captionPlatforms = composerChannelOrder;

/// Whether AI captions for [written] cover every channel the AI writes for:
/// each brand once, since a reminder kind takes its brand's caption
/// (2026-12-17). Such an answer leaves no caption to review.
bool aiCaptionsCoverEveryChannel(Iterable<SocialPlatform> written) =>
    brandsOf(written).length >= brandsOf(captionPlatforms).length;

class CaptionPlatformCategoryDropdown extends StatelessWidget {
  const CaptionPlatformCategoryDropdown({
    super.key,
    required this.fieldKey,
    required this.value,
    required this.platforms,
    required this.label,
    required this.onChanged,
  });

  final Key fieldKey;
  final SocialPlatform value;
  final List<SocialPlatform> platforms;
  final String label;
  final ValueChanged<SocialPlatform?>? onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<SocialPlatform>(
        key: fieldKey,
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final platform in captionPlatforms.where(platforms.contains))
            DropdownMenuItem(
                value: platform,
                child: Text(
                    platform.localizedLabel(postDeeLanguageCode(context)))),
        ],
        onChanged: onChanged,
      );
}

class PlatformCaptionAiTargets extends StatelessWidget {
  const PlatformCaptionAiTargets({
    super.key,
    required this.selectedPlatforms,
    required this.onChanged,
    this.enabled = true,
    this.platforms = captionPlatforms,
    this.showBulkActions = false,
  });

  final Set<SocialPlatform> selectedPlatforms;
  final ValueChanged<Set<SocialPlatform>> onChanged;
  final bool enabled;

  /// The channels offered, such as only the post's own channels (owner
  /// request 2026-12-11). They keep the order of [captionPlatforms].
  final Iterable<SocialPlatform> platforms;

  /// "Select all" and "Clear all" above the channels, like the channels
  /// step, when more than one channel is offered.
  final bool showBulkActions;

  @override
  Widget build(BuildContext context) {
    final offered = captionPlatforms.where(platforms.contains).toList();
    final selected = offered.where(selectedPlatforms.contains).toSet();
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Reserve both selected borders as well as padding, logo and label gap
        // so the chip measures wrapped text at its final available width.
        final labelWidth = ((constraints.maxWidth - 8) / 2 - 46)
            .clamp(0, double.infinity)
            .toDouble();
        Widget target(SocialPlatform platform) {
          final isSelected = selected.contains(platform);
          return PostDeePressFeedback(child: FilterChip(
            key: ValueKey('ai-caption-target-${platform.apiValue}'),
            avatar: SocialPlatformLogo(platform: platform, size: 20),
            avatarBoxConstraints:
                const BoxConstraints.tightFor(width: 20, height: 20),
            label: SizedBox(
              width: labelWidth,
              child: Builder(builder: (context) {
                // FilterChip supplies a one-line default. Reset it so full
                // platform names remain readable at larger text sizes.
                return DefaultTextStyle(
                  style: DefaultTextStyle.of(context).style,
                  softWrap: true,
                  overflow: TextOverflow.visible,
                  child: PostDeeBalancedWrap(child: Text(
                    platform.localizedLabel(postDeeLanguageCode(context)),
                    softWrap: true,
                    overflow: TextOverflow.visible,
                  )),
                );
              }),
            ),
            labelStyle: TextStyle(
              color: enabled ? colors.onSurface : colors.onSurfaceVariant,
              fontSize: AppTheme.fontCaption,
              height: 1.25,
              fontWeight: FontWeight.w600,
            ),
            labelPadding: const EdgeInsets.only(left: 7),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
            side: BorderSide(
              color: isSelected ? colors.primary : colors.outlineVariant,
              width: isSelected ? 1.5 : 1,
            ),
            backgroundColor: colors.surface,
            selectedColor: colors.surface,
            showCheckmark: false,
            selected: isSelected,
            onSelected: enabled
                ? (value) {
                    final updated = {...selected};
                    if (value) {
                      updated.add(platform);
                    } else {
                      updated.remove(platform);
                    }
                    onChanged(updated);
                  }
                : null,
          ));
        }

        Widget bulkAction(String key, String label, Set<SocialPlatform>? to) =>
            TextButton(
              key: ValueKey(key),
              onPressed: enabled && to != null ? () => onChanged(to) : null,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 9),
              ),
              child: CaptionText(label),
            );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showBulkActions && offered.length > 1) ...[
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  bulkAction('ai-caption-target-select-all', 'เลือกทั้งหมด',
                      selected.length < offered.length ? offered.toSet() : null),
                  bulkAction('ai-caption-target-clear-all', 'ล้างทั้งหมด',
                      selected.isEmpty ? null : const {}),
                ],
              ),
              const SizedBox(height: 4),
            ],
            for (var index = 0; index < offered.length; index += 2)
              Padding(
                padding:
                    EdgeInsets.only(bottom: index + 2 < offered.length ? 8 : 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: target(offered[index])),
                    const SizedBox(width: 8),
                    // An odd last channel keeps half the row, like the rest.
                    Expanded(
                        child: index + 1 < offered.length
                            ? target(offered[index + 1])
                            : const SizedBox.shrink()),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class PlatformCaptionFields extends StatefulWidget {
  const PlatformCaptionFields({
    super.key,
    required this.captions,
    required this.onChanged,
    required this.validationMessage,
    this.readOnly = false,
    this.visiblePlatforms = captionPlatforms,
    this.fieldKeyPrefix = 'uploader-caption',
    this.aiWaitStage,
    this.aiWaitPlatforms = const {},
    this.aiWaitDelay = Duration.zero,
    this.animateAiWait = true,
  });

  final Map<SocialPlatform, String> captions;
  final void Function(SocialPlatform, String) onChanged;
  final String? Function(SocialPlatform) validationMessage;
  final bool readOnly;
  final Iterable<SocialPlatform> visiblePlatforms;
  final String fieldKeyPrefix;

  /// While AI writes captions: the wait stage, else null. The boxes of
  /// [aiWaitPlatforms] then show the same moving art as the main caption
  /// field on their text rows, and their own text steps aside until the
  /// wait ends (owner pick 2026-12-14). The text is kept, only not drawn.
  final AiCaptionWaitStage? aiWaitStage;

  /// The channels AI is writing.
  final Set<SocialPlatform> aiWaitPlatforms;

  /// Holds the art back, so the boxes of a split set start in turn.
  final Duration aiWaitDelay;
  final bool animateAiWait;

  @override
  State<PlatformCaptionFields> createState() => _PlatformCaptionFieldsState();
}

class _PlatformCaptionFieldsState extends State<PlatformCaptionFields> {
  late final _controllers = {
    for (final platform in captionPlatforms)
      platform: TextEditingController(text: widget.captions[platform] ?? ''),
  };

  @override
  void didUpdateWidget(covariant PlatformCaptionFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final platform in captionPlatforms) {
      final text = widget.captions[platform] ?? '';
      if (_controllers[platform]!.text != text) {
        _controllers[platform]!.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length));
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validationMessage(BuildContext context, SocialPlatform platform) {
    final message = widget.validationMessage(platform);
    return message == null ? null : localizeCaptionMessage(context, message);
  }

  InputDecoration _decoration(BuildContext context, SocialPlatform platform,
      {bool waiting = false}) {
    final error = _validationMessage(context, platform);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    final wrapError = !captionUsesThai(context) || largeText;
    // A reminder kind's box is named by its kind, so two Instagram boxes
    // read apart.
    final label = platform.isReminder
        ? platform.localizedLabel(postDeeLanguageCode(context))
        : localizeCaptionMessage(
            context,
            platform == SocialPlatform.youtubeShorts
                ? 'คำอธิบาย YouTube'
                : platform == SocialPlatform.instagramReels
                    // Facebook posts Reels too, so the Thai label names
                    // Instagram.
                    ? 'แคปชั่น Instagram'
                    : 'แคปชั่น ${platform.shortLabel}');
    return InputDecoration(
      labelText: largeText ? null : label,
      label: largeText ? PostDeeBalancedWrap(child: Text(label, softWrap: true)) : null,
      // While the wait art sits on the text rows, the label floats above it
      // and the hint stays away, as in the main caption field.
      floatingLabelBehavior: waiting ? FloatingLabelBehavior.always : null,
      hintText: waiting
          ? null
          : localizeCaptionMessage(context, 'เขียนแคปชั่นสำหรับช่องทางนี้...'),
      errorText: wrapError ? null : error,
      error: wrapError && error != null
          ? PostDeeBalancedWrap(child: Text(error,
              softWrap: true,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error)))
          : null,
    );
  }

  /// [platform]'s field, under the AI wait art while AI writes it. The text
  /// fades out with the exit timing as the art comes in and back in with the
  /// state-change timing when the wait ends; at once without motion.
  Widget _waitingField(BuildContext context, SocialPlatform platform) {
    final stage = widget.aiWaitPlatforms.contains(platform)
        ? widget.aiWaitStage
        : null;
    final waiting = stage != null;
    final motion = postDeeMotionAllowed(context, animate: widget.animateAiWait);
    final theme = Theme.of(context);
    final textColor =
        theme.textTheme.bodyLarge?.color ?? theme.colorScheme.onSurface;
    return AiCaptionWaitOverlay(
      stage: stage,
      animate: widget.animateAiWait,
      delay: widget.aiWaitDelay,
      field: TweenAnimationBuilder<double>(
        tween: Tween(end: waiting ? 0 : 1),
        duration: !motion
            ? Duration.zero
            : waiting
                ? PostDeeMotion.stateExit
                : PostDeeMotion.stateChange,
        curve: waiting ? PostDeeMotion.exit : PostDeeMotion.enter,
        builder: (context, shown, _) => TextField(
          key: ValueKey('${widget.fieldKeyPrefix}-${platform.apiValue}'),
          controller: _controllers[platform],
          readOnly: widget.readOnly,
          minLines: 3,
          maxLines: 7,
          // At rest the field keeps its own text style.
          style: shown >= 1
              ? null
              : TextStyle(
                  color: textColor.withValues(alpha: textColor.a * shown)),
          onChanged: (text) => widget.onChanged(platform, text),
          decoration: _decoration(context, platform, waiting: waiting),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final platform
              in captionPlatforms.where(widget.visiblePlatforms.contains))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PostDeeCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      SocialPlatformLogo(platform: platform, size: 26),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PostDeeBalancedWrap(child: Text(
                          platform.localizedLabel(postDeeLanguageCode(context)),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        )),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    _waitingField(context, platform),
                    const SizedBox(height: 7),
                    CaptionText(
                      platform == SocialPlatform.youtubeShorts
                          ? 'ใช้ไป ${utf8.encode((_controllers[platform]!.text).trim()).length} / 5,000 · ชื่อคลิปตั้งในช่องทาง'
                          : platform == SocialPlatform.threads
                              ? 'Threads: ${_controllers[platform]!.text.trim().length} / $threadsCaptionMaxLength ตัวอักษร'
                              : '${_controllers[platform]!.text.trim().length} ตัวอักษร',
                      key: platform == SocialPlatform.threads
                          ? ValueKey(
                              '${widget.fieldKeyPrefix}-threads-counter')
                          : null,
                      style: TextStyle(
                          fontSize: AppTheme.fontCaption,
                          color: platform == SocialPlatform.threads &&
                                  _controllers[platform]!.text.trim().length >
                                      threadsCaptionMaxLength
                              ? Theme.of(context).colorScheme.error
                              : AppTheme.textSecondary),
                    ),
                    if (platform == SocialPlatform.instagramReels)
                      InstagramHashtagWarning(
                          key: ValueKey(
                              '${widget.fieldKeyPrefix}-instagram-hashtag-warning'),
                          caption: _controllers[platform]!.text),
                  ],
                ),
              ),
            ),
        ],
      );
}

String _generatedCaptionCredits(BuildContext context, int credits) => captionText(
    context,
    credits > 0
        ? 'ใช้ไป $credits เครดิตตอนสร้างผลแล้ว เปิดดูและเลือกใช้ก็ไม่หักเพิ่ม'
        : 'ผลนี้ไม่หักเครดิต เปิดดูและเลือกใช้ก็ไม่หักเพิ่ม',
    credits > 0
        ? '$credits ${credits == 1 ? 'credit was' : 'credits were'} used to generate these results. Viewing or applying them costs no more.'
        : 'No credits were used for these results. Viewing or applying them costs no more.');

class CaptionOptionsPreviewSheet extends StatefulWidget {
  const CaptionOptionsPreviewSheet(
      {super.key, required this.captions, this.creditsUsed});

  final List<String> captions;
  final int? creditsUsed;

  @override
  State<CaptionOptionsPreviewSheet> createState() =>
      _CaptionOptionsPreviewSheetState();
}

class _CaptionOptionsPreviewSheetState
    extends State<CaptionOptionsPreviewSheet> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) => SizedBox(
        key: const ValueKey('uploader-shared-ai-preview'),
        height: MediaQuery.sizeOf(context).height * .85,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PostDeeSheetHeader(
            titleMaxLines: null,
            subtitleMaxLines: null,
            title: localizeCaptionMessage(context, 'เลือกแคปชั่นที่ชอบ'),
            closeKey: const ValueKey('uploader-shared-ai-close'),
            closeLabel: localizeCaptionMessage(context, 'กลับไปเขียนเอง'),
            onClose: () => Navigator.pop(context),
          ),
          Expanded(
              child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: CaptionText(
                        'เลือกได้โดยไม่ใช้เครดิตเพิ่ม ข้อความเดิมจะอยู่จนกดใช้',
                        style: TextStyle(color: AppTheme.textSecondary)),
                  ),
                  if (widget.creditsUsed case final credits?)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: PostDeeBalancedWrap(child: Text(_generatedCaptionCredits(context, credits),
                            style: TextStyle(color: AppTheme.textSecondary)))),
                  PostDeeCard(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      for (var index = 0;
                          index < widget.captions.length;
                          index++) ...[
                        if (index > 0) const Divider(height: 1),
                        Semantics(
                          selected: _selected == index,
                          button: true,
                          child: PostDeePressFeedback(child: InkWell(
                            key: ValueKey('uploader-shared-ai-option-$index'),
                            onTap: () => setState(() => _selected = index),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                        _selected == index
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_off,
                                        color: _selected == index
                                            ? AppTheme.accentCyanInk
                                            : AppTheme.textMuted),
                                    const SizedBox(width: 12),
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          PostDeeBalancedWrap(child: Text(
                                              captionText(
                                                  context,
                                                  'แบบที่ ${index + 1}',
                                                  'Option ${index + 1}'),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelLarge)),
                                          const SizedBox(height: 8),
                                          PostDeeBalancedWrap(child: Text(widget.captions[index])),
                                        ])),
                                  ]),
                            ),
                          )),
                        ),
                      ],
                    ]),
                  ),
                ]),
          )),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('uploader-shared-ai-apply'),
                onPressed: widget.captions.isEmpty
                    ? null
                    : () => Navigator.pop(context, widget.captions[_selected]),
                child: const CaptionText('ใช้แคปชั่นนี้'),
              )),
            ),
          ),
        ]),
      );
}

class PlatformCaptionPreviewSheet extends StatelessWidget {
  const PlatformCaptionPreviewSheet({
    super.key,
    required this.captions,
    required this.isFallback,
    required this.charged,
    this.creditsUsed,
  });

  final Map<SocialPlatform, String> captions;
  final bool isFallback;
  final bool charged;
  final int? creditsUsed;

  @override
  Widget build(BuildContext context) {
    final platforms = captionPlatforms.where(captions.containsKey).toList();
    final count = platforms.length;
    final countLabel = '$count ช่องทาง';
    return SizedBox(
      key: const ValueKey('uploader-platform-ai-preview'),
      height: MediaQuery.sizeOf(context).height * .85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PostDeeSheetHeader(
                      titleMaxLines: null,
                      subtitleMaxLines: null,
                      title: localizeCaptionMessage(
                          context,
                          isFallback
                              ? 'ตรวจแคปชั่นที่เขียนโดยไม่ได้ดูคลิป $countLabel'
                              : 'แคปชั่นจาก AI $countLabel'),
                      closeLabel: localizeCaptionMessage(context, 'กลับไปเขียนเอง'),
                      onClose: () => Navigator.pop(context, false),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: CaptionText(
                          isFallback
                              ? 'AI วิเคราะห์คลิปไม่สำเร็จ กรุณาตรวจข้อความ $count ช่องทางก่อนใช้'
                                  '${charged ? '' : ' ไม่ใช้เครดิต AI'}'
                              : 'เลือกใช้แล้วแก้ต่อได้ ข้อความเดิมจะยังอยู่จนกดใช้',
                          style: TextStyle(color: AppTheme.textSecondary)),
                    ),
                    if (creditsUsed case final credits?)
                      Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: PostDeeBalancedWrap(child: Text(
                              _generatedCaptionCredits(context, credits),
                              style: TextStyle(color: AppTheme.textSecondary)))),
                    for (final platform in platforms)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        child: PostDeeCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(children: [
                                SocialPlatformLogo(
                                    platform: platform, size: 24),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: PostDeeBalancedWrap(
                                      child: Text(platform.localizedLabel(
                                          postDeeLanguageCode(context)))),
                                ),
                              ]),
                              const SizedBox(height: 10),
                              PostDeeBalancedWrap(child: Text(captions[platform]!)),
                            ],
                          ),
                        ),
                      ),
                  ]),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('uploader-platform-ai-apply'),
                onPressed:
                    count > 0 ? () => Navigator.pop(context, true) : null,
                child: CaptionText(
                    'ใช้ $count แคปชั่น'),
              )),
            ),
          ),
        ],
      ),
    );
  }
}
