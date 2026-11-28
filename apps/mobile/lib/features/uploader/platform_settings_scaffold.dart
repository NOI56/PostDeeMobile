import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import 'channel_localizations.dart';

/// Shared sheet chrome. Short forms shrink; long forms scroll above the actions.
class PlatformSettingsScaffold extends StatelessWidget {
  const PlatformSettingsScaffold({
    super.key,
    required this.platform,
    required this.displayName,
    required this.child,
    this.onSave,
    this.validationMessage,
    this.memoryMessage,
  });

  final SocialPlatform platform;
  final String displayName;
  final Widget child;
  final VoidCallback? onSave;
  final String? validationMessage;
  final String? memoryMessage;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final height = math.max(
          0.0,
          math.min(media.size.height * .86,
              constraints.maxHeight - media.viewInsets.bottom));
      return Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: ConstrainedBox(
          key: const ValueKey('uploader-platform-settings-sheet'),
          constraints: BoxConstraints(maxHeight: height),
          child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PostDeeSheetHeader(
                    leading: SocialPlatformLogo(platform: platform, size: 34),
                    title: platform.label,
                    subtitle: displayName.trim().isEmpty
                        ? localizeChannelMessage(context, 'ยังอ่านชื่อบัญชีไม่ได้')
                        : displayName,
                    closeLabel: localizeChannelMessage(context, 'ปิด'),
                    onClose: () => Navigator.of(context).pop(),
                  ),
                  Divider(height: 1, color: AppTheme.borderSoft),
                  Flexible(
                      fit: FlexFit.loose,
                      child: SingleChildScrollView(
                          key: const ValueKey('platform-settings-scroll'),
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (memoryMessage != null) ...[
                                ChannelText(memoryMessage!,
                                    key: const ValueKey(
                                        'platform-settings-memory'),
                                    style: TextStyle(
                                        fontSize: AppTheme.fontCaption,
                                        color: AppTheme.textSecondary)),
                                const SizedBox(height: 12),
                              ],
                              child,
                            ],
                          ))),
                  Divider(height: 1, color: AppTheme.borderSoft),
                  if (validationMessage != null)
                    Padding(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                        child: Semantics(
                            liveRegion: true,
                            child: ChannelText(validationMessage!,
                                style: TextStyle(
                                    fontSize: AppTheme.fontCaption,
                                    color:
                                        Theme.of(context).colorScheme.error)))),
                  Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                      child: Row(children: [
                        Expanded(
                            child: PostDeePressFeedback(child: OutlinedButton(
                                key: const ValueKey(
                                    'uploader-platform-settings-cancel'),
                                onPressed: () => Navigator.of(context).pop(),
                                child: const ChannelText('ยกเลิก',
                                    textAlign: TextAlign.center)))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: PostDeePressFeedback(child: FilledButton(
                                key: const ValueKey(
                                    'uploader-platform-settings-save'),
                                onPressed: onSave,
                                child: const ChannelText('บันทึกการตั้งค่า',
                                    textAlign: TextAlign.center)))),
                      ])),
                ],
              )),
        ),
      );
    });
  }
}

class PlatformSettingsSection extends StatelessWidget {
  const PlatformSettingsSection(
      {super.key, required this.title, required this.child, this.description});

  final String title;
  final String? description;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
        color: AppTheme.glass,
        shape: RoundedRectangleBorder(
            side: BorderSide(color: AppTheme.borderSoft),
            borderRadius: BorderRadius.circular(AppTheme.radiusLg)),
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ChannelText(title,
                      style: TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: AppTheme.fontBody,
                          fontWeight: FontWeight.w600)),
                  if (description != null) ...[
                    const SizedBox(height: 5),
                    ChannelText(description!,
                        style: TextStyle(
                            fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
                  ],
                  const SizedBox(height: 12),
                  child,
                ])),
      );
}
