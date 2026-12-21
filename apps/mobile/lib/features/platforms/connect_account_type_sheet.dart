import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/motion/postdee_motion_tokens.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_spring_motion.dart';
import '../shared/postdee_toast.dart';
import 'connect_account_type_reminder.dart';
import 'connect_account_type_rows.dart';
import 'connect_guide_sheet.dart';
import 'facebook_page_help.dart';
import 'instagram_pro_account_guide.dart';
import 'instagram_pro_account_steps.dart';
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

  /// A reminder channel (reminder channels, 2026-12-16): an Instagram
  /// personal account, PostDee reminds the seller to post it by hand.
  reminderPersonal,

  /// A reminder channel for a Facebook personal profile.
  reminderProfile,

  /// A reminder channel for a Facebook group.
  reminderGroup,

  /// The member's plan does not include automatic posting here (the free
  /// plan, [showConnectAccountTypeSheet]'s `automaticNeedsPlan`): open the
  /// plans instead of connecting.
  plans;

  /// The reminder channel's kind; null for an automatic connection.
  ReminderAccountKind? get reminderKind => switch (this) {
        reminderPersonal => ReminderAccountKind.personal,
        reminderProfile => ReminderAccountKind.profile,
        reminderGroup => ReminderAccountKind.group,
        _ => null,
      };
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
/// where the server allows it. [offersReminder] (the server's reminder
/// channels switch) lets the kinds that cannot post automatically become a
/// reminder channel instead. [automaticNeedsPlan] (with [offersReminder],
/// for the free plan, owner rule 2026-12-16) locks the automatic kinds,
/// which then answer [ConnectAccountType.plans]. The order is the same
/// on every plan. [addedKinds] (2026-12-18) are the kinds the account set
/// already has, each with its account name: one of each kind per set, so
/// they show as added and cannot be chosen.
Future<ConnectAccountType?> showConnectAccountTypeSheet({
  required BuildContext context,
  required SocialPlatform platform,
  bool connectsAnotherAccountSet = false,
  bool offersFacebookLogin = false,
  bool offersReminder = false,
  bool automaticNeedsPlan = false,
  Map<SocialPlatform, String?> addedKinds = const {},
}) {
  assert(asksConnectAccountType(platform));
  return showPostDeeSheet<ConnectAccountType>(
    context: context,
    builder: (_) => ConnectAccountTypeSheet(
      platform: platform,
      connectsAnotherAccountSet: connectsAnotherAccountSet,
      offersFacebookLogin: offersFacebookLogin,
      offersReminder: offersReminder,
      automaticNeedsPlan: automaticNeedsPlan && offersReminder,
      addedKinds: addedKinds,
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
    this.offersReminder = false,
    this.automaticNeedsPlan = false,
    this.addedKinds = const {},
  });

  final SocialPlatform platform;

  /// The account joins account 2 or later ([showConnectAccountTypeSheet]).
  final bool connectsAnotherAccountSet;

  /// Instagram only: shows "Through Facebook" ([showConnectAccountTypeSheet]).
  final bool offersFacebookLogin;

  /// The kinds that cannot post automatically lead to a reminder channel
  /// ([showConnectAccountTypeSheet]). False keeps the sheet as it was.
  final bool offersReminder;

  /// The free plan: automatic kinds are locked and open the plans
  /// ([showConnectAccountTypeSheet]).
  final bool automaticNeedsPlan;

  /// The kinds the account set already has, with their account names
  /// ([showConnectAccountTypeSheet]). Instagram's professional account and
  /// its sign-in through Facebook are one kind (`INSTAGRAM_REELS`).
  final Map<SocialPlatform, String?> addedKinds;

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

  /// The reminder page for this kind, after the seller picked a kind that
  /// cannot post automatically while reminders are offered.
  ReminderAccountKind? _reminderKind;

  /// Instagram only: the steps of switching to a professional account,
  /// shown in this sheet after "ส่วนตัว" (or the reminder page's switch)
  /// instead of a second sheet (owner request 2026-12-21). Back returns to
  /// the page it came from.
  bool _proSteps = false;

  bool get _instagram => widget.platform == SocialPlatform.instagramReels;

  /// Whether the account set already has [kind].
  bool _added(SocialPlatform kind) => widget.addedKinds.containsKey(kind);

  /// What an added kind's row says: "เพิ่มแล้ว", with its account.
  String _addedLabel(SocialPlatform kind) {
    final added = _text('เพิ่มแล้ว', 'Added');
    final name = widget.addedKinds[kind]?.trim() ?? '';
    return name.isEmpty ? added : '$added · $name';
  }

  /// The automatic kind of this sheet's platform (Instagram's professional
  /// account or a Facebook Page) is already in the set.
  bool get _automaticAdded => _added(widget.platform);

  String _text(String thai, String english) =>
      postDeeText(context, thai, english);

  void _choose(ConnectAccountType type) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).pop(type);
  }

  /// Shows or leaves the switching steps in this sheet ([_proSteps]).
  void _showProSteps(bool show) => setState(() => _proSteps = show);

  /// "เปลี่ยนเสร็จแล้ว เชื่อมต่อ Instagram" on the switching steps: goes on as
  /// a professional account. One already in the set is not connected again,
  /// so the sheet goes back to the picker, which shows it added.
  void _connectAfterSwitch() {
    if (_automaticAdded) {
      setState(() {
        _proSteps = false;
        _reminderKind = null;
      });
      return;
    }
    _choose(widget.automaticNeedsPlan
        ? ConnectAccountType.plans
        : ConnectAccountType.professional);
  }

  /// The professional-account check on [page]; connecting from there goes
  /// on as a professional account.
  Future<void> _openProGuide(InstagramProAccountGuidePage page) async {
    final connect = await showInstagramProAccountGuide(context, initialPage: page);
    // A professional account already in the set is not connected again.
    if (connect && mounted && !_automaticAdded) {
      _choose(widget.automaticNeedsPlan
          ? ConnectAccountType.plans
          : ConnectAccountType.professional);
    }
  }

  /// Opens Facebook's page for creating a Page; the sheet stays open.
  Future<void> _createPage() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failure = _text('เปิดหน้าสร้างเพจ Facebook ไม่ได้ กรุณาลองใหม่อีกครั้ง',
        'Could not open Facebook to create a Page. Please try again.');
    if (await launchFacebookPageCreation()) return;
    messenger?.showSnackBar(
        postDeeToast(Text(failure), picture: const SocialPlatformLogo(
                platform: SocialPlatform.facebookReels, size: 40), tone: PostDeeToastTone.error));
  }

  @override
  Widget build(BuildContext context) {
    final platform = widget.platform;
    final reminderKind = _reminderKind;
    final page = _proSteps
        ? InstagramProAccountSteps(
            key: const ValueKey('connect-account-type-pro-steps'),
            onConnect: _connectAfterSwitch,
            onBack: () => _showProSteps(false),
          )
        : reminderKind != null
        ? ConnectReminderOptionPage(
            kind: reminderKind,
            onUseReminder: () => _choose(switch (reminderKind) {
              ReminderAccountKind.personal => ConnectAccountType.reminderPersonal,
              ReminderAccountKind.profile => ConnectAccountType.reminderProfile,
              ReminderAccountKind.group => ConnectAccountType.reminderGroup,
            }),
            onSwitchToProfessional: () => _showProSteps(true),
            onConnectPage: () => _choose(ConnectAccountType.page),
            onCreatePage: _createPage,
            onBack: () => setState(() => _reminderKind = null),
            onSeePlans: widget.automaticNeedsPlan
                ? () => _choose(ConnectAccountType.plans)
                : null,
            automaticAdded: _automaticAdded,
          )
        : _pageOnly
            ? _pageOnlyPage()
            : _pickerPage();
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
        if (widget.automaticNeedsPlan)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceMd),
            child: PostDeeNotice(
              key: const ValueKey('connect-account-type-free-plan'),
              message: keepAccountTypeWords(_text(
                  'แพ็กเกจฟรีใช้การแจ้งเตือนให้โพสต์ได้ ส่วนโพสต์อัตโนมัติต้องสมัครแพ็กเกจ',
                  'On the free plan, use reminders to post. Automatic posting needs a paid plan.')),
              color: AppTheme.accentCyanInk,
              subtle: true,
            ),
          ),
        ...(_instagram ? _instagramGroups() : _facebookGroups()),
        // One of each kind per account (2026-12-18): why an added kind
        // cannot be chosen, and where another one goes.
        if (widget.addedKinds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spaceLg, AppTheme.spaceMd, AppTheme.spaceLg, 0),
            child: PostDeeNotice(
              key: const ValueKey('connect-account-type-one-each'),
              message: keepAccountTypeWords(_text(
                  'แต่ละบัญชีเพิ่มได้อย่างละ 1 ถ้าต้องการเพิ่มอีก ใช้บัญชีอื่น',
                  'Each account can have one of each. To add another, use another account.')),
              subtle: true,
            ),
          ),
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

  /// What a locked automatic kind says (the free plan).
  String get _needsPlan =>
      _text('ต้องสมัครแพ็กเกจ แตะเพื่อดูแพ็กเกจ', 'Needs a paid plan. Tap to see plans.');

  /// An automatic kind's tap: connect it, or open the plans on the free plan.
  VoidCallback _automaticTap(ConnectAccountType type) => widget.automaticNeedsPlan
      ? () => _choose(ConnectAccountType.plans)
      : () => _choose(type);

  List<Widget> _instagramGroups() {
    final locked = widget.automaticNeedsPlan;
    // Professional and "through Facebook" share one kind.
    final proAdded = _added(SocialPlatform.instagramReels);
    final personalAdded = _added(SocialPlatform.instagramPersonal);
    final professional = ConnectAccountTypeKind(
      key: const ValueKey('connect-account-type-professional'),
      title: _text('มืออาชีพ', 'Professional'),
      subtitle: _text('บัญชีธุรกิจหรือครีเอเตอร์', 'Business or creator account'),
      problem: locked ? _needsPlan : null,
      locked: locked,
      added: proAdded,
      addedLabel: _addedLabel(SocialPlatform.instagramReels),
      details: [
        _text('PostDee โพสต์และตั้งเวลาโพสต์ Reels ให้อัตโนมัติ',
            'PostDee posts and schedules your Reels automatically'),
        _text('เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram แล้วกดอนุญาต',
            'Sign in with your Instagram username and password, then allow PostDee'),
      ],
      onTap: _automaticTap(ConnectAccountType.professional),
    );
    final personal = ConnectAccountTypeKind(
      key: const ValueKey('connect-account-type-personal'),
      title: _text('ส่วนตัว', 'Personal'),
      subtitle: _text('บัญชีทั่วไปที่ยังไม่ได้เปลี่ยนประเภท',
          "A regular account you haven't switched yet"),
      added: personalAdded,
      addedLabel: _addedLabel(SocialPlatform.instagramPersonal),
      problem: widget.offersReminder
          ? _cannotPostWithReminder
          : _text('ยังเชื่อมไม่ได้ เปลี่ยนเป็นมืออาชีพได้ฟรี',
              "Can't connect yet. Switching to professional is free."),
      details: [
        _text('Instagram ไม่เปิดให้แอปอื่นโพสต์ลงบัญชีส่วนตัว',
            "Instagram doesn't let other apps post to personal accounts"),
        if (widget.offersReminder) _reminderDetail('Instagram'),
        _text('เปลี่ยนในแอป Instagram ประมาณ 1 นาที ผู้ติดตามและโพสต์เดิมอยู่ครบ',
            'Switch in the Instagram app in about a minute. Your followers and posts stay.'),
      ],
      onTap: widget.offersReminder
          ? () => setState(() => _reminderKind = ReminderAccountKind.personal)
          : () => _showProSteps(true),
    );
    return [
      _padded(ConnectAccountTypeCard(
          expanded: _expanded, kinds: [professional, personal])),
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
            problem: locked ? _needsPlan : null,
            locked: locked,
            added: proAdded,
            addedLabel: _addedLabel(SocialPlatform.instagramReels),
            details: [
              _text('โพสต์อัตโนมัติได้เหมือนแบบมืออาชีพ',
                  'Posts automatically, just like a professional account'),
              _text('เข้าสู่ระบบด้วย Facebook แล้วเลือกเพจที่ผูกกับ Instagram',
                  'Sign in with Facebook, then choose the Page linked to Instagram'),
            ],
            onTap: _automaticTap(ConnectAccountType.throughFacebook),
          ),
        ])),
      ],
    ];
  }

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

  /// Under a kind that cannot post automatically while reminders are
  /// offered: what the seller can do instead (owner request 2026-12-21).
  String get _cannotPostWithReminder => _text(
      'โพสต์อัตโนมัติไม่ได้ แต่ PostDee เตือนให้โพสต์ได้',
      "Can't post automatically, but PostDee can remind you to post.");

  /// The details line that says how a reminder works on [app].
  String _reminderDetail(String app) => _text(
      'ถึงเวลาโพสต์ PostDee จะแจ้งเตือน แล้วส่งคลิปกับแคปชั่นไปที่แอป $app ให้คุณกดโพสต์เอง',
      'When it is time, PostDee reminds you and hands the clip and caption to the $app app, where you post it yourself.');

  List<Widget> _facebookGroups() {
    // A Facebook profile or group cannot post automatically: with reminders
    // offered it says PostDee can remind the seller, otherwise it points to
    // a Page (owner request 2026-12-21).
    final cannotPost = widget.offersReminder
        ? _cannotPostWithReminder
        : _text('โพสต์อัตโนมัติไม่ได้ ใช้เพจแทนได้',
            "Can't post automatically. Use a Page instead.");
    final insteadDetail = widget.offersReminder
        ? _reminderDetail('Facebook')
        : _text('ถ้าอยากให้ PostDee โพสต์ให้ สร้างเพจได้ฟรี แล้วเชื่อมเพจแทน',
            'For PostDee to post for you, create a Page for free and connect it instead.');
    void pageOnly() => setState(() => _pageOnly = true);
    // With reminders offered, a profile or group leads to its reminder page.
    VoidCallback kindTap(ReminderAccountKind kind) => widget.offersReminder
        ? () => setState(() => _reminderKind = kind)
        : pageOnly;
    final locked = widget.automaticNeedsPlan;
    final page = ConnectAccountTypeKind(
      key: const ValueKey('connect-account-type-page'),
      title: _text('เพจ', 'Page'),
      subtitle: _text('สำหรับร้านค้า แบรนด์ และครีเอเตอร์',
          'For shops, brands and creators'),
      problem: locked ? _needsPlan : null,
      locked: locked,
      added: _added(SocialPlatform.facebookReels),
      addedLabel: _addedLabel(SocialPlatform.facebookReels),
      details: [
        _text('PostDee โพสต์และตั้งเวลาโพสต์ Reels ลงเพจให้อัตโนมัติ',
            'PostDee posts and schedules your Reels on your Page automatically'),
        _text('เข้าสู่ระบบด้วย Facebook ที่ดูแลเพจ แล้วเลือกเพจ',
            'Sign in with the Facebook account that manages the Page, then choose the Page'),
      ],
      onTap: _automaticTap(ConnectAccountType.page),
    );
    final kinds = [
      ConnectAccountTypeKind(
          key: const ValueKey('connect-account-type-profile'),
          title: _text('โปรไฟล์ส่วนตัว', 'Personal profile'),
          subtitle:
              _text('หน้า Facebook ของตัวคุณเอง', 'Your own Facebook profile'),
          problem: cannotPost,
          added: _added(SocialPlatform.facebookProfile),
          addedLabel: _addedLabel(SocialPlatform.facebookProfile),
          details: [
            _text('Facebook ไม่เปิดให้แอปอื่นโพสต์ลงโปรไฟล์ส่วนตัว',
                "Facebook doesn't let other apps post to personal profiles"),
            insteadDetail,
          ],
          onTap: kindTap(ReminderAccountKind.profile),
        ),
        ConnectAccountTypeKind(
          key: const ValueKey('connect-account-type-group'),
          title: _text('กลุ่ม', 'Group'),
          subtitle: _text('กลุ่ม Facebook ที่คุณเป็นสมาชิกหรือผู้ดูแล',
              'A Facebook group you belong to or manage'),
          problem: cannotPost,
          added: _added(SocialPlatform.facebookGroup),
          addedLabel: _addedLabel(SocialPlatform.facebookGroup),
          details: [
            _text('Facebook ไม่เปิดให้แอปอื่นโพสต์ลงกลุ่ม',
                "Facebook doesn't let other apps post to groups"),
            insteadDetail,
          ],
          onTap: kindTap(ReminderAccountKind.group),
        ),
    ];
    return [
      _padded(ConnectAccountTypeCard(expanded: _expanded, kinds: [page, ...kinds])),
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
