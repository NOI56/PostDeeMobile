import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_spring_motion.dart';
import '../shared/postdee_toast.dart';
import 'connect_account_type_rows.dart';
import 'connect_guide_sheet.dart';
import 'facebook_page_help.dart';
import 'instagram_pro_account_guide.dart';
import 'social_platform.dart';
import 'social_platform_logo.dart';

// Instagram and Facebook connect only some kinds of account: Instagram a
// professional account (or one linked to a Facebook Page), Facebook a Page.
// Sellers kept reaching the platform's page with a personal account and
// coming back with nothing, so since 2026-12-16 (owner pick, after trying a
// competitor's app) Connect asks which kind of account the seller has
// before anything is requested, instead of the connect guide.

/// How the seller went on from [showConnectAccountTypeSheet].
enum ConnectAccountType {
  /// Instagram's own sign-in with a professional account.
  professional,

  /// Instagram through the Facebook Page it is linked to.
  throughFacebook,

  /// A Facebook Page.
  page,
}

/// Whether Connect asks for the account type ([showConnectAccountTypeSheet])
/// instead of opening the connect guide.
bool asksConnectAccountType(SocialPlatform platform) =>
    platform == SocialPlatform.instagramReels ||
    platform == SocialPlatform.facebookReels;

/// Asks which kind of [platform] account the seller connects (Instagram or
/// Facebook only, [asksConnectAccountType]). Kinds that cannot post explain
/// why and how to get one that can. Null when the seller closed the sheet.
///
/// [connectsAnotherAccountSet] is true when the account joins account 2 or
/// later; the sheet then says to use another social account.
/// [offersFacebookLogin] (Instagram only) adds the sign-in through Facebook
/// where the server allows it.
Future<ConnectAccountType?> showConnectAccountTypeSheet({
  required BuildContext context,
  required SocialPlatform platform,
  bool connectsAnotherAccountSet = false,
  bool offersFacebookLogin = false,
}) {
  assert(asksConnectAccountType(platform));
  return showPostDeeSheet<ConnectAccountType>(
    context: context,
    builder: (_) => ConnectAccountTypeSheet(
      platform: platform,
      connectsAnotherAccountSet: connectsAnotherAccountSet,
      offersFacebookLogin: offersFacebookLogin,
    ),
  );
}

/// The sheet body of [showConnectAccountTypeSheet]; public for its tests.
class ConnectAccountTypeSheet extends StatefulWidget {
  const ConnectAccountTypeSheet({
    super.key,
    required this.platform,
    this.connectsAnotherAccountSet = false,
    this.offersFacebookLogin = false,
  });

  final SocialPlatform platform;

  /// The account joins account 2 or later ([showConnectAccountTypeSheet]).
  final bool connectsAnotherAccountSet;

  /// Instagram only: shows "Through Facebook" ([showConnectAccountTypeSheet]).
  final bool offersFacebookLogin;

  @override
  State<ConnectAccountTypeSheet> createState() =>
      _ConnectAccountTypeSheetState();
}

class _ConnectAccountTypeSheetState extends State<ConnectAccountTypeSheet> {
  /// Whether the rows show what each kind does.
  bool _expanded = false;

  /// Facebook only: the page that says PostDee posts only to Pages, after
  /// the seller picked a personal profile or a group.
  bool _pageOnly = false;

  bool get _instagram => widget.platform == SocialPlatform.instagramReels;

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  void _choose(ConnectAccountType type) => Navigator.of(context).pop(type);

  /// The professional-account check on [page]; connecting from there goes
  /// on as a professional account.
  Future<void> _openProGuide(InstagramProAccountGuidePage page) async {
    final connect = await showInstagramProAccountGuide(context, initialPage: page);
    if (connect && mounted) _choose(ConnectAccountType.professional);
  }

  /// Opens Facebook's page for creating a Page; the sheet stays open.
  Future<void> _createPage() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failure = _text('เปิดหน้าสร้างเพจ Facebook ไม่ได้ กรุณาลองใหม่อีกครั้ง',
        'Could not open Facebook to create a Page. Please try again.');
    if (await launchFacebookPageCreation()) return;
    messenger?.showSnackBar(
        postDeeToast(Text(failure), tone: PostDeeToastTone.error));
  }

  @override
  Widget build(BuildContext context) {
    final platform = widget.platform;
    final page = _pageOnly ? _pageOnlyPage() : _pickerPage();
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('connect-account-type-sheet'),
        padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: _text('เชื่อมบัญชี ${platform.label}',
                  'Connect your ${platform.label} account'),
              leading:
                  ExcludeSemantics(child: SocialPlatformLogo(platform: platform)),
              titleMaxLines: null,
              closeKey: const ValueKey('connect-account-type-close'),
              onClose: () => Navigator.of(context).pop(),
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

  Widget _padded(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
        child: child,
      );

  Widget _wrapped(String text, TextStyle style) => PostDeeBalancedWrap(
        child: Text(keepAccountTypeWords(text), style: style),
      );

  /// A text button on its own line, at the start.
  Widget _link(Widget button) => Padding(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceSm, AppTheme.spaceSm, AppTheme.spaceSm, 0),
        child: Align(alignment: AlignmentDirectional.centerStart, child: button),
      );

  Widget _pickerPage() {
    final otherAccountNote = widget.connectsAnotherAccountSet
        ? connectOtherAccountNote(context, widget.platform)
        : null;
    return Column(
      key: const ValueKey('connect-account-type-picker'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _padded(_wrapped(
            _instagram
                ? _text('บัญชี Instagram ของคุณเป็นแบบไหน',
                    'What kind of Instagram account do you have?')
                : _text('จะให้ PostDee โพสต์ลงที่ไหน', 'Where should PostDee post?'),
            AppTheme.sectionTitle)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: const ValueKey('connect-account-type-details'),
              onPressed: () => setState(() => _expanded = !_expanded),
              child: PostDeeBalancedWrap(
                child: Text(keepAccountTypeWords(_expanded
                    ? _text('ซ่อนรายละเอียด', 'Hide details')
                    : _text('ดูว่าแต่ละแบบทำอะไรได้',
                        'See what each option can do'))),
              ),
            ),
          ),
        ),
        ...(_instagram ? _instagramGroups() : _facebookGroups()),
        if (otherAccountNote != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceLg, AppTheme.spaceMd, AppTheme.spaceLg, 0),
            child: PostDeeNotice(
              key: const ValueKey('connect-account-type-other-account-note'),
              message: keepAccountTypeWords(otherAccountNote),
              color: AppTheme.warning,
              subtle: true,
            ),
          ),
        ...(_instagram ? _instagramFooter() : _facebookFooter()),
      ],
    );
  }

  List<Widget> _instagramGroups() => [
        _padded(ConnectAccountTypeCard(expanded: _expanded, kinds: [
          ConnectAccountTypeKind(
            key: const ValueKey('connect-account-type-professional'),
            title: _text('มืออาชีพ', 'Professional'),
            subtitle: _text('บัญชีธุรกิจหรือครีเอเตอร์', 'Business or creator account'),
            details: [
              _text('PostDee โพสต์และตั้งเวลาโพสต์ Reels ให้อัตโนมัติ',
                  'PostDee posts and schedules your Reels automatically'),
              _text('เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram แล้วกดอนุญาต',
                  'Sign in with your Instagram username and password, then allow PostDee'),
            ],
            onTap: () => _choose(ConnectAccountType.professional),
          ),
          ConnectAccountTypeKind(
            key: const ValueKey('connect-account-type-personal'),
            title: _text('ส่วนตัว', 'Personal'),
            subtitle: _text('บัญชีทั่วไปที่ยังไม่ได้เปลี่ยนประเภท',
                "A regular account you haven't switched yet"),
            problem: _text('ยังเชื่อมไม่ได้ เปลี่ยนเป็นมืออาชีพได้ฟรี',
                "Can't connect yet. Switching to professional is free."),
            details: [
              _text('Instagram ไม่เปิดให้แอปอื่นโพสต์ลงบัญชีส่วนตัว',
                  "Instagram doesn't let other apps post to personal accounts"),
              _text('เปลี่ยนในแอป Instagram ประมาณ 1 นาที ผู้ติดตามและโพสต์เดิมอยู่ครบ',
                  'Switch in the Instagram app in about a minute. Your followers and posts stay.'),
            ],
            onTap: () => _openProGuide(InstagramProAccountGuidePage.steps),
          ),
        ])),
        // Only where the server allows Instagram's sign-in through Facebook.
        if (widget.offersFacebookLogin) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg, AppTheme.spaceMd,
                AppTheme.spaceLg, AppTheme.spaceXs),
            child: _wrapped(
                _text('หรือเชื่อมด้วยวิธีอื่น', 'Or connect another way'),
                AppTheme.labelText.copyWith(color: AppTheme.textSecondary)),
          ),
          _padded(ConnectAccountTypeCard(expanded: _expanded, kinds: [
            ConnectAccountTypeKind(
              key: const ValueKey('connect-account-type-through-facebook'),
              logo: SocialPlatform.facebookReels,
              title: _text('ผ่าน Facebook', 'Through Facebook'),
              subtitle: _text('สำหรับ Instagram ที่ผูกกับเพจ Facebook',
                  'For Instagram linked to a Facebook Page'),
              details: [
                _text('โพสต์อัตโนมัติได้เหมือนแบบมืออาชีพ',
                    'Posts automatically, just like a professional account'),
                _text('เข้าสู่ระบบด้วย Facebook แล้วเลือกเพจที่ผูกกับ Instagram',
                    'Sign in with Facebook, then choose the Page linked to Instagram'),
              ],
              onTap: () => _choose(ConnectAccountType.throughFacebook),
            ),
          ])),
        ],
      ];

  List<Widget> _instagramFooter() => [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTheme.spaceLg, AppTheme.spaceMd, AppTheme.spaceLg, 0),
          child: PostDeeNotice(
            key: const ValueKey('connect-account-type-forgot-password'),
            message: keepAccountTypeWords(_text(
                'จำรหัส Instagram ไม่ได้ ให้กด "ลืมรหัสผ่าน" ในหน้าเข้าสู่ระบบเพื่อตั้งรหัสใหม่',
                'Forgot your Instagram password? Tap "Forgot password" on the sign-in page to set a new one.')),
            subtle: true,
          ),
        ),
        _link(TextButton(
          key: const ValueKey('connect-account-type-where'),
          onPressed: () => _openProGuide(InstagramProAccountGuidePage.ask),
          child: PostDeeBalancedWrap(
            child: Text(keepAccountTypeWords(_text('ดูประเภทบัญชีของฉันได้จากที่ไหน',
                'Where can I see my account type?'))),
          ),
        )),
      ];

  List<Widget> _facebookGroups() {
    final cannotPost =
        _text('โพสต์อัตโนมัติไม่ได้', "Can't post automatically");
    void pageOnly() => setState(() => _pageOnly = true);
    return [
      _padded(ConnectAccountTypeCard(expanded: _expanded, kinds: [
        ConnectAccountTypeKind(
          key: const ValueKey('connect-account-type-page'),
          title: _text('เพจ', 'Page'),
          subtitle: _text('สำหรับร้านค้า แบรนด์ และครีเอเตอร์',
              'For shops, brands and creators'),
          details: [
            _text('PostDee โพสต์และตั้งเวลาโพสต์ Reels ลงเพจให้อัตโนมัติ',
                'PostDee posts and schedules your Reels on your Page automatically'),
            _text('เข้าสู่ระบบด้วย Facebook ที่ดูแลเพจ แล้วเลือกเพจ',
                'Sign in with the Facebook account that manages the Page, then choose the Page'),
          ],
          onTap: () => _choose(ConnectAccountType.page),
        ),
        ConnectAccountTypeKind(
          key: const ValueKey('connect-account-type-profile'),
          title: _text('โปรไฟล์ส่วนตัว', 'Personal profile'),
          subtitle:
              _text('หน้า Facebook ของตัวคุณเอง', 'Your own Facebook profile'),
          problem: cannotPost,
          details: [
            _text('Facebook ไม่เปิดให้แอปอื่นโพสต์ลงโปรไฟล์ส่วนตัว',
                "Facebook doesn't let other apps post to personal profiles"),
          ],
          onTap: pageOnly,
        ),
        ConnectAccountTypeKind(
          key: const ValueKey('connect-account-type-group'),
          title: _text('กลุ่ม', 'Group'),
          subtitle: _text('กลุ่ม Facebook ที่คุณเป็นสมาชิกหรือผู้ดูแล',
              'A Facebook group you belong to or manage'),
          problem: cannotPost,
          details: [
            _text('Facebook ไม่เปิดให้แอปอื่นโพสต์ลงกลุ่ม',
                "Facebook doesn't let other apps post to groups"),
          ],
          onTap: pageOnly,
        ),
      ])),
    ];
  }

  List<Widget> _facebookFooter() => [
        _link(TextButton.icon(
          key: const ValueKey('connect-account-type-create-page'),
          onPressed: _createPage,
          icon: const Icon(Icons.open_in_new, size: 18),
          label: PostDeeBalancedWrap(
            child: Text(keepAccountTypeWords(_text('ยังไม่มีเพจ สร้างเพจ Facebook',
                'No Page yet? Create a Facebook Page'))),
          ),
        )),
      ];

  /// Facebook's personal profile or group: PostDee posts only to Pages.
  Widget _pageOnlyPage() => Column(
        key: const ValueKey('connect-account-type-page-only'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _padded(DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.mint,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _wrapped(
                      _text('PostDee โพสต์ได้เฉพาะเพจ',
                          'PostDee can post only to Pages'),
                      AppTheme.bodyStrong),
                  const SizedBox(height: AppTheme.spaceXs),
                  _wrapped(
                      _text(
                          'Facebook ไม่เปิดให้แอปอื่นโพสต์ลงโปรไฟล์ส่วนตัวหรือกลุ่ม สร้างเพจได้ฟรี ใช้เวลาไม่กี่นาที แล้วกลับมาเชื่อมเพจที่นี่',
                          "Facebook doesn't let other apps post to personal profiles or groups. Creating a Page is free and takes a few minutes. Then come back and connect it here."),
                      AppTheme.labelText),
                ],
              ),
            ),
          )),
          const SizedBox(height: AppTheme.spaceLg),
          _padded(PostDeePressFeedback(
            child: FilledButton(
              key: const ValueKey('connect-account-type-page-only-connect'),
              onPressed: () => _choose(ConnectAccountType.page),
              child: PostDeeBalancedWrap(
                child: Text(keepAccountTypeWords(_text(
                    'มีเพจแล้ว เชื่อมต่อเพจ', 'I have a Page. Connect it'))),
              ),
            ),
          )),
          const SizedBox(height: AppTheme.spaceSm),
          _padded(PostDeePressFeedback(
            child: OutlinedButton(
              key: const ValueKey('connect-account-type-page-only-create'),
              onPressed: _createPage,
              child: PostDeeBalancedWrap(
                child: Text(keepAccountTypeWords(
                    _text('สร้างเพจ Facebook', 'Create a Facebook Page'))),
              ),
            ),
          )),
          const SizedBox(height: AppTheme.spaceXs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('connect-account-type-page-only-back'),
                onPressed: () => setState(() => _pageOnly = false),
                icon: const Icon(Icons.chevron_left),
                label: PostDeeBalancedWrap(
                    child: Text(_text('ย้อนกลับ', 'Back'))),
              ),
            ),
          ),
        ],
      );
}
