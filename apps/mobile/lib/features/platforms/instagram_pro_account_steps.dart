import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import 'instagram_pro_account_art.dart';

/// The five drawn steps of switching an Instagram account to a professional
/// account, with a connect button and Back. Used by the professional-account
/// check ([InstagramProAccountGuide]) and, since 2026-12-21, inside the
/// account type sheet itself, so tapping "ส่วนตัว" changes the sheet's page
/// like Facebook's personal profile does instead of sliding up a second
/// sheet (owner request).
class InstagramProAccountSteps extends StatelessWidget {
  const InstagramProAccountSteps({
    super.key,
    required this.onConnect,
    required this.onBack,
  });

  /// "เปลี่ยนเสร็จแล้ว เชื่อมต่อ Instagram".
  final VoidCallback onConnect;

  /// "ย้อนกลับ".
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    final steps = [
      (
        InstagramProAccountScreen.profileTab,
        text('เปิดแอป Instagram แล้วกดรูปโปรไฟล์ที่มุมขวาล่าง',
            'Open the Instagram app and tap your profile picture at the bottom right.'),
      ),
      (
        InstagramProAccountScreen.menuButton,
        text('กดปุ่มเมนูสามขีดที่มุมขวาบน',
            'Tap the three-line menu at the top right.'),
      ),
      (
        InstagramProAccountScreen.accountType,
        text('เลื่อนลงแล้วกด "ประเภทบัญชีและเครื่องมือ"',
            'Scroll down and tap "Account type and tools".'),
      ),
      (
        InstagramProAccountScreen.switchAccount,
        text('กด "เปลี่ยนเป็นบัญชีมืออาชีพ"',
            'Tap "Switch to professional account".'),
      ),
      (
        InstagramProAccountScreen.accountKind,
        text('เลือกหมวดหมู่ แล้วเลือก "ธุรกิจ" หรือ "ครีเอเตอร์" จนเสร็จ',
            'Pick a category, then choose "Business" or "Creator" and finish.'),
      ),
    ];
    return Column(
      key: const ValueKey('instagram-pro-guide-steps'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        instagramProGuidePadded(instagramProGuideMintBox(
          text('ต้องเปลี่ยนเป็นบัญชีมืออาชีพก่อน',
              'Switch to a professional account first'),
          text(
              'ฟรี ใช้เวลาประมาณ 1 นาที ทำในแอป Instagram ผู้ติดตามและโพสต์เดิมอยู่ครบ',
              'It is free and takes about a minute in the Instagram app. Your followers and posts stay.'),
        )),
        const SizedBox(height: AppTheme.spaceMd),
        // Swiped by touch on phones and dragged by mouse on the website.
        ScrollConfiguration(
          behavior: ScrollConfiguration.of(context)
              .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var index = 0; index < steps.length; index++) ...[
                  if (index > 0) const SizedBox(width: AppTheme.spaceSm),
                  _StepCard(
                    key: ValueKey('instagram-pro-guide-step-${index + 1}'),
                    label: text('ขั้นที่ ${index + 1} จาก ${steps.length}',
                        'Step ${index + 1} of ${steps.length}'),
                    text: steps[index].$2,
                    art: instagramProGuideArtGround(InstagramProAccountArt(
                        screen: steps[index].$1, width: 128)),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppTheme.spaceXs),
        instagramProGuidePadded(instagramProGuideWrapped(
            text('เลื่อนการ์ดไปทางซ้ายเพื่อดูขั้นต่อไป',
                'Swipe the cards to see the next step.'),
            AppTheme.captionText,
            align: TextAlign.center)),
        const SizedBox(height: AppTheme.spaceLg),
        instagramProGuideConnectButton(
            text('เปลี่ยนเสร็จแล้ว เชื่อมต่อ Instagram',
                "I've switched. Connect Instagram"),
            onConnect),
        const SizedBox(height: AppTheme.spaceXs),
        instagramProGuideBackButton(text('ย้อนกลับ', 'Back'), onBack),
      ],
    );
  }
}

/// The sheet's side margin.
Widget instagramProGuidePadded(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
      child: child,
    );

/// Text that wraps without a lone last word or a split Thai word.
Widget instagramProGuideWrapped(String text, TextStyle style,
        {TextAlign? align}) =>
    PostDeeBalancedWrap(
      child: Text(keepWordsTogether(text), style: style, textAlign: align),
    );

/// The mint ground every drawing sits on.
Widget instagramProGuideArtGround(Widget art) => DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.mint,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTheme.spaceMd),
        child: Center(child: art),
      ),
    );

/// The mint box that heads a page.
Widget instagramProGuideMintBox(String title, [String? body]) => DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.mint,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            instagramProGuideWrapped(title, AppTheme.bodyStrong),
            if (body != null) ...[
              const SizedBox(height: AppTheme.spaceXs),
              instagramProGuideWrapped(body, AppTheme.labelText),
            ],
          ],
        ),
      ),
    );

/// The page's connect button.
Widget instagramProGuideConnectButton(String label, VoidCallback onPressed) =>
    instagramProGuidePadded(
      PostDeePressFeedback(
        child: FilledButton(
          key: const ValueKey('instagram-pro-guide-connect'),
          onPressed: onPressed,
          child: PostDeeBalancedWrap(child: Text(keepWordsTogether(label))),
        ),
      ),
    );

/// The page's Back button, at the start.
Widget instagramProGuideBackButton(String label, VoidCallback onPressed) =>
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('instagram-pro-guide-back'),
          onPressed: onPressed,
          icon: const Icon(Icons.chevron_left),
          label: PostDeeBalancedWrap(child: Text(label)),
        ),
      ),
    );

/// One step of switching to a professional account: the drawn screen, the
/// step number and what to tap.
class _StepCard extends StatelessWidget {
  const _StepCard({
    super.key,
    required this.label,
    required this.text,
    required this.art,
  });

  final String label;
  final String text;
  final Widget art;

  static const double width = 168;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.border),
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spaceSm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                art,
                const SizedBox(height: AppTheme.spaceSm),
                Text(
                  label,
                  style: AppTheme.captionText.copyWith(
                    color: AppTheme.accentCyanInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                PostDeeBalancedWrap(
                  child: Text(keepWordsTogether(text),
                      style: AppTheme.labelText
                          .copyWith(color: AppTheme.textPrimary)),
                ),
              ],
            ),
          ),
        ),
      );
}
