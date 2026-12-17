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

/// TikTok's one question when it is chosen and its account lets the seller
/// pick who can view (owner decision 2026-12-17, the free plan): TikTok does
/// not let an app choose the audience for the seller, so this sheet asks
/// only that, with no answer picked in advance, and closes as soon as one
/// is tapped. Every other TikTok option is set up for the seller, and the
/// full settings sheet still changes them. Pops the chosen level, or null
/// when closed without a choice.
class TikTokAudienceQuickSheet extends StatelessWidget {
  const TikTokAudienceQuickSheet({
    super.key,
    required this.levels,
    required this.displayName,
  });

  /// The audiences TikTok offers this account, in TikTok's order.
  final List<TikTokPrivacyLevel> levels;

  /// The TikTok account's name; TikTok asks apps to show whose account the
  /// video goes to.
  final String displayName;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        key: const ValueKey('tiktok-quick-audience-sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeSheetHeader(
            leading: const SocialPlatformLogo(
                platform: SocialPlatform.tiktok, size: 34),
            title: SocialPlatform.tiktok.label,
            subtitle: displayName.trim().isEmpty
                ? localizeChannelMessage(context, 'ยังอ่านชื่อบัญชีไม่ได้')
                : displayName,
            closeLabel: localizeChannelMessage(context, 'ปิด'),
            closeKey: const ValueKey('tiktok-quick-audience-close'),
            onClose: () => Navigator.of(context).pop(),
          ),
          Divider(height: 1, color: AppTheme.borderSoft),
          Flexible(
            fit: FlexFit.loose,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ChannelText('ใครดูวิดีโอนี้ได้',
                      style: TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: AppTheme.fontBody,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 5),
                  ChannelText(
                      'เลือกครั้งเดียว ค่าอื่นของ TikTok ตั้งให้แล้ว แก้ได้ทีหลัง',
                      style: TextStyle(
                          fontSize: AppTheme.fontCaption,
                          color: AppTheme.textSecondary)),
                  const SizedBox(height: 14),
                  for (final level in levels)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: PostDeePressFeedback(
                        child: OutlinedButton(
                          key: ValueKey(
                              'tiktok-quick-audience-${level.apiValue}'),
                          style: OutlinedButton.styleFrom(
                            alignment: AlignmentDirectional.centerStart,
                            minimumSize: const Size.fromHeight(52),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                          ),
                          onPressed: () => Navigator.of(context).pop(level),
                          child: ChannelText(tikTokPrivacyLabel(level)),
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  PostDeeBalancedWrap(
                    child: Text(
                      channelText(
                          context,
                          'เมื่อโพสต์ ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok',
                          'By posting, you agree to TikTok’s Music Usage Confirmation.'),
                      key: const ValueKey('tiktok-quick-audience-music-line'),
                      style: TextStyle(
                          fontSize: AppTheme.fontCaption,
                          color: AppTheme.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
