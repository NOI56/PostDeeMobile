import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_spring_motion.dart';
import 'instagram_pro_account_art.dart';
import 'instagram_pro_account_steps.dart';
import 'social_platform.dart';
import 'social_platform_logo.dart';

/// Opens the Instagram professional-account check (owner pick 2026-12-14,
/// option 3 of three samples). Instagram sends PostDee no reason when a
/// connect fails, so instead of guessing, the sheet asks whether the
/// seller's profile shows the professional dashboard: without it, it shows
/// how to switch to a professional account in five drawn steps; with it, it
/// lists the other common causes. Returns true when the seller taps connect,
/// false when they close the sheet.
///
/// [initialPage] opens it on another page than the question: the account
/// type sheet opens the five steps directly for a personal account
/// (2026-12-16). Back still goes to the question.
Future<bool> showInstagramProAccountGuide(BuildContext context,
    {InstagramProAccountGuidePage initialPage =
        InstagramProAccountGuidePage.ask}) async {
  final connect = await showPostDeeSheet<bool>(
    context: context,
    builder: (_) => InstagramProAccountGuide(initialPage: initialPage),
  );
  return connect ?? false;
}

/// The pages of [InstagramProAccountGuide]: the question, the five steps of
/// switching to a professional account, and the tips for one that already
/// is.
enum InstagramProAccountGuidePage { ask, steps, tips }

/// The sheet body of [showInstagramProAccountGuide]; public for its tests.
class InstagramProAccountGuide extends StatefulWidget {
  const InstagramProAccountGuide(
      {super.key, this.initialPage = InstagramProAccountGuidePage.ask});

  /// The page the sheet opens on.
  final InstagramProAccountGuidePage initialPage;

  @override
  State<InstagramProAccountGuide> createState() =>
      _InstagramProAccountGuideState();
}

typedef _GuidePage = InstagramProAccountGuidePage;

class _InstagramProAccountGuideState extends State<InstagramProAccountGuide> {
  late var _page = widget.initialPage;

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  void _show(_GuidePage page) => setState(() => _page = page);

  @override
  Widget build(BuildContext context) {
    final page = switch (_page) {
      _GuidePage.ask => _askPage(),
      _GuidePage.steps => _stepsPage(),
      _GuidePage.tips => _tipsPage(),
    };
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('instagram-pro-guide'),
        padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: _text('เช็กบัญชี Instagram', 'Check your Instagram account'),
              leading: const ExcludeSemantics(
                child: SocialPlatformLogo(platform: SocialPlatform.instagramReels),
              ),
              titleMaxLines: null,
              closeKey: const ValueKey('instagram-pro-guide-close'),
              onClose: () => Navigator.of(context).pop(false),
            ),
            AnimatedSwitcher(
              duration: postDeeMotionAllowed(context)
                  ? PostDeeMotion.contentFade
                  : Duration.zero,
              child: page,
            ),
          ],
        ),
      ),
    );
  }

  Widget _padded(Widget child) => instagramProGuidePadded(child);

  Widget _wrapped(String text, TextStyle style, {TextAlign? align}) =>
      instagramProGuideWrapped(text, style, align: align);

  Widget _artGround(Widget art) => instagramProGuideArtGround(art);

  Widget _mintBox(String title, [String? body]) =>
      instagramProGuideMintBox(title, body);

  Widget _connectButton(String label) => instagramProGuideConnectButton(
      label, () => Navigator.of(context).pop(true));

  Widget _backButton() => instagramProGuideBackButton(
      _text('ย้อนกลับ', 'Back'), () => _show(_GuidePage.ask));

  Widget _askPage() => Column(
        key: const ValueKey('instagram-pro-guide-ask'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _padded(_wrapped(
              _text('บัญชี Instagram ของคุณมีปุ่มนี้ไหม',
                  'Does your Instagram profile have this button?'),
              AppTheme.sectionTitle)),
          const SizedBox(height: AppTheme.spaceXs),
          _padded(_wrapped(
              _text('เปิดหน้าโปรไฟล์ในแอป Instagram แล้วดูใต้ชื่อ',
                  'Open your profile in the Instagram app and look under your name.'),
              AppTheme.labelText)),
          const SizedBox(height: AppTheme.spaceMd),
          _padded(_artGround(const InstagramProAccountArt(
              screen: InstagramProAccountScreen.dashboard, width: 156))),
          const SizedBox(height: AppTheme.spaceMd),
          _padded(_Choice(
            key: const ValueKey('instagram-pro-guide-personal'),
            title: _text('ไม่มีปุ่มนี้', "My profile doesn't have it"),
            subtitle: _text('ยังเป็นบัญชีส่วนตัว ดูวิธีเปลี่ยน',
                "It's still a personal account. See how to switch."),
            onTap: () => _show(_GuidePage.steps),
          )),
          const SizedBox(height: AppTheme.spaceSm),
          _padded(_Choice(
            key: const ValueKey('instagram-pro-guide-professional'),
            title: _text('มีปุ่มนี้', 'My profile has it'),
            subtitle: _text(
                'เป็นบัญชีมืออาชีพแล้ว', "It's already a professional account."),
            onTap: () => _show(_GuidePage.tips),
          )),
        ],
      );

  Widget _stepsPage() => InstagramProAccountSteps(
        onConnect: () => Navigator.of(context).pop(true),
        onBack: () => _show(_GuidePage.ask),
      );

  Widget _tipsPage() {
    final tips = [
      (
        _text('เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram',
            'Sign in with your Instagram username and password'),
        _text('เป็นคนละรหัสกับ Facebook และอย่ากดปุ่ม Facebook เพราะหน้าอาจค้าง',
            "It is not your Facebook password. Don't use the Facebook button: the page can get stuck there."),
      ),
      (
        _text('ไม่มีรหัส Instagram หรือจำไม่ได้', 'No Instagram password, or forgot it?'),
        _text(
            'ถ้าเคยสมัครด้วย Facebook อาจยังไม่มีรหัส ให้กด "ลืมรหัสผ่าน" ในหน้านั้น ตั้งรหัสใหม่ แล้วเชื่อมต่ออีกครั้ง',
            'If you signed up with Facebook, you may not have one. Tap "Forgot password" on that page, set one, then connect again.'),
      ),
      (
        _text('มีหลายบัญชี', 'More than one account?'),
        _text(
            'เลือกบัญชีที่เป็นมืออาชีพ ถ้าหน้าขึ้นบัญชีอื่น ให้กดเปลี่ยนบัญชีในหน้านั้น',
            'Choose the professional one. If the page shows another account, switch accounts on that page.'),
      ),
    ];
    return Column(
      key: const ValueKey('instagram-pro-guide-tips'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _padded(_mintBox(_text('บัญชีพร้อมแล้ว ตอนเชื่อมต่อให้ทำแบบนี้',
            'Your account is ready. When you connect:'))),
        const SizedBox(height: AppTheme.spaceMd),
        _padded(DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.border),
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < tips.length; index++) ...[
                if (index > 0) Divider(height: 1, color: AppTheme.border),
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _wrapped(tips[index].$1, AppTheme.bodyStrong),
                      const SizedBox(height: 2),
                      _wrapped(tips[index].$2, AppTheme.labelText),
                    ],
                  ),
                ),
              ],
            ],
          ),
        )),
        const SizedBox(height: AppTheme.spaceLg),
        _connectButton(_text('เชื่อมต่อ Instagram', 'Connect Instagram')),
        const SizedBox(height: AppTheme.spaceXs),
        _backButton(),
      ],
    );
  }
}

/// One answer to the question: a bordered row that opens the next page.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      side: BorderSide(color: AppTheme.border, width: 1.5),
    );
    return PostDeePressFeedback(
      child: Material(
        color: Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PostDeeBalancedWrap(
                        child: Text(keepWordsTogether(title),
                            style: AppTheme.bodyStrong),
                      ),
                      const SizedBox(height: 2),
                      PostDeeBalancedWrap(
                        child: Text(keepWordsTogether(subtitle),
                            style: AppTheme.labelText),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppTheme.spaceSm),
                Icon(Icons.chevron_right, color: AppTheme.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
