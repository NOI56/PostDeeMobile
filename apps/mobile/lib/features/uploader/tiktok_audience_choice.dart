import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import 'channel_localizations.dart';
import 'platform_publish_settings.dart';
import 'tiktok_publishing_settings_sheet.dart' show tikTokPrivacyLabel;

/// An unanswered audience stays below the channels so loading the choices
/// never moves a channel under the seller's finger.
class TikTokAudienceChoice extends StatelessWidget {
  const TikTokAudienceChoice({
    super.key,
    required this.levels,
    required this.displayName,
    required this.onSelected,
    required this.onDismiss,
  });

  final List<TikTokPrivacyLevel> levels;
  final String displayName;
  final ValueChanged<TikTokPrivacyLevel> onSelected;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('tiktok-inline-audience'),
      padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceMd),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeSheetHeader(
            leading: const SocialPlatformLogo(
                platform: SocialPlatform.tiktok, size: 32),
            title: localizeChannelMessage(context, 'ใครดูวิดีโอนี้ได้'),
            titleMaxLines: null,
            subtitle: displayName.trim().isEmpty
                ? localizeChannelMessage(context, 'ยังอ่านชื่อบัญชีไม่ได้')
                : displayName,
            closeLabel: localizeChannelMessage(context, 'ปิด'),
            closeKey: const ValueKey('tiktok-quick-audience-close'),
            onClose: onDismiss,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PostDeeBalancedWrap(
                  child: Text(
                    channelText(
                        context,
                        'เมื่อโพสต์ ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok',
                        'By posting, you agree to TikTok’s Music Usage Confirmation.'),
                    key: const ValueKey('tiktok-quick-audience-music-line'),
                    style: AppTheme.captionText.copyWith(
                        color: AppTheme.textSecondary),
                  ),
                ),
                const SizedBox(height: AppTheme.spaceSm),
                Wrap(
                  spacing: AppTheme.spaceSm,
                  runSpacing: AppTheme.spaceXs,
                  children: [
                    for (final level in levels)
                      PostDeePressFeedback(
                        child: OutlinedButton(
                          key: ValueKey('tiktok-quick-audience-${level.apiValue}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                          ),
                          onPressed: () => onSelected(level),
                          child: ChannelText(tikTokPrivacyLabel(level)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
