import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import 'social_platform.dart';
import 'social_platform_logo.dart';

/// Tells the seller what happens before PostDee opens [platform]'s connection
/// page: the page opens, they approve PostDee there, and they come back.
/// Returns true when they tap Continue, false when they close the sheet.
///
/// [returnsAutomatically] is true where the connection page hands the seller
/// back to PostDee by itself (Android's Custom Tab or the iPhone's in-app
/// sign-in sheet, with a return link); elsewhere the last step asks them to
/// come back.
Future<bool> showConnectGuideSheet({
  required BuildContext context,
  required SocialPlatform platform,
  required bool returnsAutomatically,
}) async {
  final continued = await showPostDeeSheet<bool>(
    context: context,
    builder: (_) => ConnectGuideSheet(
      platform: platform,
      returnsAutomatically: returnsAutomatically,
    ),
  );
  return continued ?? false;
}

/// The sheet body of [showConnectGuideSheet]; public for its tests.
class ConnectGuideSheet extends StatelessWidget {
  const ConnectGuideSheet({
    super.key,
    required this.platform,
    required this.returnsAutomatically,
  });

  final SocialPlatform platform;
  final bool returnsAutomatically;

  String _text(BuildContext context, String thai, String english) =>
      postDeeText(context, thai, english);

  /// What the seller does on the platform's own page.
  String _approveStep(BuildContext context) => switch (platform) {
        SocialPlatform.youtubeShorts => _text(
            context,
            'เลือกบัญชี Google ของช่อง แล้วกดอนุญาต',
            'Choose the Google account of your channel and allow PostDee'),
        SocialPlatform.instagramReels => _text(
            context,
            'เข้าสู่ระบบ Instagram ด้วยบัญชีธุรกิจหรือครีเอเตอร์ แล้วกดอนุญาต',
            'Sign in to Instagram with a business or creator account and allow PostDee'),
        SocialPlatform.facebookReels => _text(
            context,
            'เข้าสู่ระบบ Facebook แล้วเลือกเพจที่จะให้ PostDee โพสต์',
            'Sign in to Facebook and choose the Page PostDee posts to'),
        _ => _text(context, 'เข้าสู่ระบบ ${platform.label} แล้วกดอนุญาต',
            'Sign in to ${platform.label} and allow PostDee'),
      };

  @override
  Widget build(BuildContext context) {
    final steps = [
      _text(context, 'หน้าเชื่อมต่อจะเปิดขึ้นมา', 'A connection page opens'),
      _approveStep(context),
      returnsAutomatically
          ? _text(context, 'เสร็จแล้ว PostDee จะเปิดกลับมาเอง',
              'PostDee comes back on its own when you are done')
          : _text(context, 'เสร็จแล้วกลับมาที่ PostDee',
              'When you are done, come back to PostDee'),
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('connect-guide-sheet'),
        padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: _text(context, 'เชื่อมบัญชี ${platform.label}',
                  'Connect your ${platform.label} account'),
              leading:
                  ExcludeSemantics(child: SocialPlatformLogo(platform: platform)),
              titleMaxLines: null,
              closeKey: const ValueKey('connect-guide-close'),
              onClose: () => Navigator.of(context).pop(false),
            ),
            for (var index = 0; index < steps.length; index++)
              _GuideStep(
                key: ValueKey('connect-guide-step-${index + 1}'),
                number: index + 1,
                text: steps[index],
              ),
            const SizedBox(height: AppTheme.spaceMd),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
              child: PostDeePressFeedback(
                child: FilledButton(
                  key: const ValueKey('connect-guide-continue'),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(_text(context, 'ไปต่อ', 'Continue')),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideStep extends StatelessWidget {
  const _GuideStep({super.key, required this.number, required this.text});

  static const double _markSize = 28;

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceSm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Container(
                width: _markSize,
                height: _markSize,
                alignment: Alignment.center,
                decoration:
                    BoxDecoration(color: AppTheme.mint, shape: BoxShape.circle),
                child: Text('$number',
                    style: AppTheme.labelText.copyWith(
                        color: AppTheme.accentCyanInk,
                        fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  keepWordsTogether(text),
                  semanticsLabel: '$number. $text',
                  style: AppTheme.bodyText,
                ),
              ),
            ),
          ],
        ),
      );
}
