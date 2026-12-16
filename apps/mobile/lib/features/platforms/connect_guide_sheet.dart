import 'package:flutter/material.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_spring_motion.dart';
import '../shared/postdee_toast.dart';
import 'connect_guide_art.dart';
import 'facebook_page_help.dart';
import 'instagram_pro_account_guide.dart';
import 'instagram_sign_in_help.dart';
import 'social_platform.dart';
import 'social_platform_logo.dart';
import 'youtube_channel_help.dart';

/// Tells the seller what happens before PostDee opens [platform]'s connection
/// page: the page opens, they approve PostDee there, and they come back.
/// Returns true when they tap Continue, false when they close the sheet.
///
/// [returnsAutomatically] is true where the connection page hands the seller
/// back to PostDee by itself (Android's Custom Tab or the iPhone's in-app
/// sign-in sheet, with a return link); elsewhere the last step asks them to
/// come back.
///
/// [opensInBrowserTab] is true on the website, where the page opens in a new
/// browser tab and the seller comes back to this tab, not to an app.
///
/// [connectsAnotherAccountSet] is true when the account joins account 2 or
/// later; the guide then says to use another social account and how to
/// switch on the platform's page.
/// How the seller went on from [showConnectGuideChoice].
enum ConnectGuideChoice {
  connect,

  /// Instagram only: sign in through Facebook ([instagramFacebookLoginNote]).
  connectThroughFacebook,
}

/// [showConnectGuideSheet] that may also offer Instagram's sign-in through
/// Facebook ([offersFacebookLogin], Instagram only). Null when the seller
/// closed the sheet.
Future<ConnectGuideChoice?> showConnectGuideChoice({
  required BuildContext context,
  required SocialPlatform platform,
  required bool returnsAutomatically,
  bool opensInBrowserTab = false,
  bool connectsAnotherAccountSet = false,
  bool offersFacebookLogin = false,
}) async {
  var throughFacebook = false;
  final continued = await showPostDeeSheet<bool>(
    context: context,
    builder: (_) => ConnectGuideSheet(
      platform: platform,
      returnsAutomatically: returnsAutomatically,
      opensInBrowserTab: opensInBrowserTab,
      connectsAnotherAccountSet: connectsAnotherAccountSet,
      onConnectThroughFacebook:
          offersFacebookLogin && platform == SocialPlatform.instagramReels
              ? () => throughFacebook = true
              : null,
    ),
  );
  if (continued != true) return null;
  return throughFacebook
      ? ConnectGuideChoice.connectThroughFacebook
      : ConnectGuideChoice.connect;
}

Future<bool> showConnectGuideSheet({
  required BuildContext context,
  required SocialPlatform platform,
  required bool returnsAutomatically,
  bool opensInBrowserTab = false,
  bool connectsAnotherAccountSet = false,
}) async {
  final continued = await showPostDeeSheet<bool>(
    context: context,
    builder: (_) => ConnectGuideSheet(
      platform: platform,
      returnsAutomatically: returnsAutomatically,
      opensInBrowserTab: opensInBrowserTab,
      connectsAnotherAccountSet: connectsAnotherAccountSet,
    ),
  );
  return continued ?? false;
}

/// The sheet body of [showConnectGuideSheet]; public for its tests.
///
/// Once the sheet has finished opening, its picture plays once on one clock
/// ([ConnectGuideBeat]) and the step numbers light in turn. Reduced motion
/// or a muted ticker show the settled picture at once.
class ConnectGuideSheet extends StatefulWidget {
  const ConnectGuideSheet({
    super.key,
    required this.platform,
    required this.returnsAutomatically,
    this.opensInBrowserTab = false,
    this.connectsAnotherAccountSet = false,
    this.onConnectThroughFacebook,
  });

  final SocialPlatform platform;
  final bool returnsAutomatically;

  /// Words the steps for the website: a new tab opens and the seller comes
  /// back to this one ([showConnectGuideSheet]).
  final bool opensInBrowserTab;

  /// The account joins account 2 or later ([showConnectGuideSheet]).
  final bool connectsAnotherAccountSet;

  /// Instagram only: shows "Connect through Facebook" under Continue. Called
  /// when the seller taps it, just before the sheet closes as Continue does
  /// ([showConnectGuideChoice]).
  final VoidCallback? onConnectThroughFacebook;

  @override
  State<ConnectGuideSheet> createState() => _ConnectGuideSheetState();
}

class _ConnectGuideSheetState extends State<ConnectGuideSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat =
      AnimationController(vsync: this, duration: ConnectGuideBeat.total);

  /// The sheet route's own opening animation, while the beat waits for it.
  Animation<double>? _opening;
  bool _started = false;

  SocialPlatform get platform => widget.platform;
  bool get returnsAutomatically => widget.returnsAutomatically;
  bool get opensInBrowserTab => widget.opensInBrowserTab;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!postDeeMotionAllowed(context)) {
      _settle();
      return;
    }
    if (_started) return;
    final opening = ModalRoute.of(context)?.animation;
    if (identical(opening, _opening)) return;
    _stopWaiting();
    if (opening == null || opening.isCompleted) {
      _start();
    } else {
      _opening = opening..addStatusListener(_onOpeningStatus);
    }
  }

  void _onOpeningStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    if (postDeeMotionAllowed(context)) {
      _start();
    } else {
      _settle();
    }
  }

  void _stopWaiting() {
    _opening?.removeStatusListener(_onOpeningStatus);
    _opening = null;
  }

  void _start() {
    _stopWaiting();
    if (_started) return;
    _started = true;
    _beat.forward(from: 0);
  }

  /// The settled picture with nothing running.
  void _settle() {
    _stopWaiting();
    _started = true;
    _beat.stop();
    _beat.value = 1;
  }

  @override
  void dispose() {
    _stopWaiting();
    _beat.dispose();
    super.dispose();
  }

  String _text(BuildContext context, String thai, String english) =>
      postDeeText(context, thai, english);

  /// Opens the professional-account check over the guide; connecting from
  /// there continues like Continue does.
  Future<void> _openProAccountGuide() async {
    final connect = await showInstagramProAccountGuide(context);
    if (connect && mounted) Navigator.of(context).pop(true);
  }

  /// Instagram's second way in (2026-12-16): sign in through Facebook, for an
  /// account linked to a Facebook Page.
  Widget _facebookLoginOption(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.spaceLg, AppTheme.spaceMd, AppTheme.spaceLg, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeNotice(
              key: const ValueKey('connect-guide-instagram-facebook-note'),
              message: keepWordsTogether(instagramFacebookLoginNote(context)),
              icon: Icons.info_outline,
              subtle: true,
            ),
            const SizedBox(height: AppTheme.spaceXs),
            PostDeePressFeedback(
              child: OutlinedButton(
                key: const ValueKey('connect-guide-instagram-facebook-login'),
                onPressed: () {
                  widget.onConnectThroughFacebook?.call();
                  Navigator.of(context).pop(true);
                },
                child: PostDeeBalancedWrap(
                    child: Text(instagramFacebookLoginLabel(context))),
              ),
            ),
          ],
        ),
      );

  /// A link under a note that opens the platform's own page for making what
  /// the note asks for (owner request 2026-12-15); the guide stays open.
  Widget _createLink(BuildContext context,
          {required Key key,
          required String label,
          required Future<bool> Function() open,
          required String failure}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: key,
            onPressed: () async {
              final messenger = ScaffoldMessenger.maybeOf(context);
              if (await open()) return;
              messenger?.showSnackBar(postDeeToast(Text(failure),
                  tone: PostDeeToastTone.error));
            },
            icon: const Icon(Icons.open_in_new, size: 18),
            label: PostDeeBalancedWrap(child: Text(keepWordsTogether(label))),
          ),
        ),
      );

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
        SocialPlatform.threads => _text(
            context,
            'เข้าสู่ระบบ Threads ด้วยบัญชี Instagram ที่ใช้กับ Threads แล้วกดอนุญาต',
            'Sign in to Threads with the Instagram account you use for Threads and allow PostDee'),
        _ => _text(context, 'เข้าสู่ระบบ ${platform.label} แล้วกดอนุญาต',
            'Sign in to ${platform.label} and allow PostDee'),
      };

  /// Account 2 or later needs a social account that no other account holds,
  /// but the platform's page reuses the account the browser is signed in to
  /// (owner request 2026-12-10). Says how to switch on each platform's page;
  /// null for the future destinations, which cannot be connected yet.
  String? _otherAccountNote(BuildContext context) => switch (platform) {
        SocialPlatform.tiktok => _text(
            context,
            'ใช้บัญชี TikTok ที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าหน้าเชื่อมเลือกบัญชีเดิมให้เอง ให้ออกจากระบบ TikTok ในเบราว์เซอร์ก่อน แล้วเชื่อมอีกครั้ง',
            'Use a TikTok account that is not connected in your other accounts. If the page picks your other TikTok account by itself, sign out of TikTok in your browser first, then connect again.'),
        SocialPlatform.youtubeShorts => _text(
            context,
            'ใช้บัญชี Google ที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าหน้าขึ้นบัญชีเดิม ให้เลือกใช้บัญชีอื่น',
            'Use a Google account that is not connected in your other accounts. If the page shows your other account, choose to use another account.'),
        SocialPlatform.instagramReels => _text(
            context,
            'ใช้บัญชี Instagram ที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าหน้าขึ้นบัญชีเดิม ให้กดเปลี่ยนบัญชีในหน้านั้น หรือออกจากระบบ Instagram ในเบราว์เซอร์ก่อน',
            'Use an Instagram account that is not connected in your other accounts. If the page shows your other account, switch accounts on that page or sign out of Instagram in your browser first.'),
        SocialPlatform.facebookReels => _text(
            context,
            'เลือกเพจที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าเพจอยู่ใน Facebook อีกบัญชี ให้กดเปลี่ยนบัญชีในหน้านั้น หรือออกจากระบบ Facebook ในเบราว์เซอร์ก่อน',
            'Choose a Page that is not connected in your other accounts. If the Page belongs to another Facebook account, switch accounts on that page or sign out of Facebook in your browser first.'),
        SocialPlatform.threads => _text(
            context,
            'ใช้บัญชี Threads ที่ยังไม่ได้เชื่อมในบัญชีอื่นของคุณ ถ้าหน้าขึ้นบัญชีเดิม ให้กดเปลี่ยนบัญชีในหน้านั้น หรือออกจากระบบ Threads ในเบราว์เซอร์ก่อน',
            'Use a Threads account that is not connected in your other accounts. If the page shows your other account, switch accounts on that page or sign out of Threads in your browser first.'),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final otherAccountNote =
        widget.connectsAnotherAccountSet ? _otherAccountNote(context) : null;
    final instagramNote = instagramSignInGuideNote(context, platform);
    // A browser tab has no app to come back to, so the website names the
    // tabs instead of PostDee.
    final steps = [
      opensInBrowserTab
          ? _text(context, 'หน้าเชื่อมต่อจะเปิดในแท็บใหม่',
              'A connection page opens in a new tab')
          : _text(context, 'หน้าเชื่อมต่อจะเปิดขึ้นมา', 'A connection page opens'),
      _approveStep(context),
      if (opensInBrowserTab)
        _text(context, 'เสร็จแล้วกลับมาที่แท็บนี้',
            'When you are done, come back to this tab')
      else if (returnsAutomatically)
        _text(context, 'เสร็จแล้ว PostDee จะเปิดกลับมาเอง',
            'PostDee comes back on its own when you are done')
      else
        _text(context, 'เสร็จแล้วกลับมาที่ PostDee',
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
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceSm),
              child: ConnectGuideArt(platform: platform, beat: _beat),
            ),
            for (var index = 0; index < steps.length; index++)
              _GuideStep(
                key: ValueKey('connect-guide-step-${index + 1}'),
                number: index + 1,
                text: steps[index],
                beat: _beat,
              ),
            if (otherAccountNote != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                    AppTheme.spaceXs, AppTheme.spaceLg, 0),
                child: PostDeeNotice(
                  key: const ValueKey('connect-guide-other-account-note'),
                  message: keepWordsTogether(otherAccountNote),
                  color: AppTheme.warning,
                  subtle: true,
                ),
              ),
            // Google lets an account without a YouTube channel approve, but
            // no account comes back to PostDee (owner report 2026-12-06).
            if (platform == SocialPlatform.youtubeShorts)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                    AppTheme.spaceXs, AppTheme.spaceLg, 0),
                child: PostDeeNotice(
                  key: const ValueKey('connect-guide-youtube-channel-note'),
                  message: keepWordsTogether(_text(
                      context,
                      'ต้องมีช่อง YouTube ก่อน ถ้าบัญชี Google ยังไม่มีช่อง ให้สร้างช่องใน YouTube ก่อนกดไปต่อ',
                      'You need a YouTube channel. If your Google account has no channel yet, create one on YouTube before you continue.')),
                  color: AppTheme.warning,
                  subtle: true,
                ),
              ),
            if (platform == SocialPlatform.youtubeShorts)
              _createLink(context,
                  key: const ValueKey('connect-guide-youtube-create-channel'),
                  label: _text(
                      context, 'สร้างช่อง YouTube', 'Create a YouTube channel'),
                  open: launchYouTubeChannelCreation,
                  failure: _text(
                      context,
                      'เปิดหน้าสร้างช่อง YouTube ไม่ได้ กรุณาลองใหม่อีกครั้ง',
                      'Could not open the YouTube channel page. Please try again.')),
            // PostDee posts only to a Facebook Page, never to a personal
            // profile (owner request 2026-12-15).
            if (platform == SocialPlatform.facebookReels) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                    AppTheme.spaceXs, AppTheme.spaceLg, 0),
                child: PostDeeNotice(
                  key: const ValueKey('connect-guide-facebook-page-note'),
                  message: keepWordsTogether(_text(
                      context,
                      'ต้องมีเพจ Facebook ที่คุณดูแลอยู่ โปรไฟล์ส่วนตัวโพสต์ไม่ได้ ถ้ายังไม่มีเพจ ให้สร้างเพจก่อนกดไปต่อ',
                      'You need a Facebook Page that you manage. A personal profile cannot post. If you have no Page yet, create one before you continue.')),
                  color: AppTheme.warning,
                  subtle: true,
                ),
              ),
              _createLink(context,
                  key: const ValueKey('connect-guide-facebook-create-page'),
                  label: _text(context, 'สร้างเพจ Facebook', 'Create a Facebook Page'),
                  open: launchFacebookPageCreation,
                  failure: _text(
                      context,
                      'เปิดหน้าสร้างเพจ Facebook ไม่ได้ กรุณาลองใหม่อีกครั้ง',
                      'Could not open Facebook to create a Page. Please try again.')),
            ],
            // Instagram's pages refuse a personal account and often ask for
            // the password again; Threads signs in through them too (owner
            // question 2026-12-13, see instagram_sign_in_help.dart).
            if (instagramNote != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                    AppTheme.spaceXs, AppTheme.spaceLg, 0),
                child: PostDeeNotice(
                  key: const ValueKey('connect-guide-instagram-sign-in-note'),
                  message: keepWordsTogether(instagramNote),
                  color: AppTheme.warning,
                  subtle: true,
                ),
              ),
            // The professional-account check (owner pick 2026-12-14): how to
            // tell a personal account and how to switch.
            if (platform == SocialPlatform.instagramReels)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.spaceSm),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    key: const ValueKey('connect-guide-instagram-pro-check'),
                    onPressed: _openProAccountGuide,
                    child: PostDeeBalancedWrap(
                      child: Text(keepWordsTogether(_text(
                          context,
                          'ดูวิธีเปลี่ยนเป็นบัญชีมืออาชีพ',
                          'How to switch to a professional account'))),
                    ),
                  ),
                ),
              ),
            // TikTok's permission page may name the partner company that
            // connects PostDee instead of PostDee, which can look like a
            // scam (launch audit 2026-12-08, B17). Never name the partner.
            if (platform == SocialPlatform.tiktok)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppTheme.spaceLg,
                    AppTheme.spaceXs, AppTheme.spaceLg, 0),
                child: PostDeeNotice(
                  key: const ValueKey('connect-guide-tiktok-partner-note'),
                  message: keepWordsTogether(_text(
                      context,
                      'หน้าขออนุญาตของ TikTok อาจแสดงชื่อบริษัทพาร์ตเนอร์ที่เชื่อม PostDee ให้ เป็นเรื่องปกติ',
                      "TikTok's permission page may show the name of a partner company that connects PostDee. This is expected.")),
                  subtle: true,
                ),
              ),
            const SizedBox(height: AppTheme.spaceMd),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
              child: PostDeePressFeedback(
                child: FilledButton(
                  key: const ValueKey('connect-guide-continue'),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: PostDeeBalancedWrap(child: Text(_text(context, 'ไปต่อ', 'Continue'))),
                ),
              ),
            ),
            if (widget.onConnectThroughFacebook != null &&
                platform == SocialPlatform.instagramReels)
              _facebookLoginOption(context),
          ],
        ),
      ),
    );
  }
}

/// Website only: the connection link is ready, and the seller opens it in a
/// new tab with their own tap. Browsers block a tab opened later than the
/// click that asked for it (after the guide and the link request), so
/// [onOpen] must open the tab synchronously, before anything is awaited.
/// Returns true when the seller tapped open, false when they closed the
/// sheet.
Future<bool> showConnectWebOpenSheet({
  required BuildContext context,
  required SocialPlatform platform,
  required VoidCallback onOpen,
}) async {
  final opened = await showPostDeeSheet<bool>(
    context: context,
    builder: (_) => ConnectWebOpenSheet(platform: platform, onOpen: onOpen),
  );
  return opened ?? false;
}

/// The sheet body of [showConnectWebOpenSheet]; public for its tests.
class ConnectWebOpenSheet extends StatelessWidget {
  const ConnectWebOpenSheet({
    super.key,
    required this.platform,
    required this.onOpen,
  });

  final SocialPlatform platform;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('connect-web-open-sheet'),
        padding: const EdgeInsets.only(bottom: AppTheme.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: text('เชื่อมบัญชี ${platform.label}',
                  'Connect your ${platform.label} account'),
              leading:
                  ExcludeSemantics(child: SocialPlatformLogo(platform: platform)),
              titleMaxLines: null,
              closeKey: const ValueKey('connect-web-open-close'),
              onClose: () => Navigator.of(context).pop(false),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceLg, 0, AppTheme.spaceLg, AppTheme.spaceMd),
              child: PostDeeBalancedWrap(child: Text(
                keepWordsTogether(connectWebReturnHint(context)),
                style: AppTheme.bodyText,
              )),
            ),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
              child: PostDeePressFeedback(
                child: FilledButton.icon(
                  key: const ValueKey('connect-web-open'),
                  onPressed: () {
                    // Opens the tab inside this click; see the sheet's note.
                    onOpen();
                    Navigator.of(context).pop(true);
                  },
                  icon: const Icon(Icons.open_in_new),
                  label: PostDeeBalancedWrap(child: Text(text('เปิดหน้าเชื่อมต่อ', 'Open the connection page'))),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the seller does after the website opened the connection tab. Shared
/// by the open sheet and the Connections screen's wait, so both say the same.
String connectWebReturnHint(BuildContext context) => postDeeText(
    context,
    'ทำขั้นตอนในแท็บใหม่ให้เสร็จ แล้วกลับมาที่แท็บนี้ ระบบจะตรวจการเชื่อมต่อให้เอง',
    'Finish the steps in the new tab, then come back to this tab. PostDee checks the connection for you.');

class _GuideStep extends StatelessWidget {
  const _GuideStep({
    super.key,
    required this.number,
    required this.text,
    required this.beat,
  });

  static const double _markSize = 28;

  final int number;
  final String text;

  /// The guide's clock; the number lights in its turn (paint only).
  final Animation<double> beat;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceSm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: AnimatedBuilder(
                animation: beat,
                builder: (context, _) {
                  final light = ConnectGuideBeat.stepLightAt(
                      number - 1, ConnectGuideBeat.msAt(beat.value));
                  return Container(
                    key: ValueKey('connect-guide-step-$number-mark'),
                    width: _markSize,
                    height: _markSize,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: Color.lerp(
                            AppTheme.mint, AppTheme.actionBackground, light),
                        shape: BoxShape.circle),
                    child: PostDeeBalancedWrap(child: Text('$number',
                        style: AppTheme.labelText.copyWith(
                            color: Color.lerp(AppTheme.accentCyanInk,
                                AppTheme.onDarkPrimary, light),
                            fontWeight: FontWeight.w600))),
                  );
                },
              ),
            ),
            const SizedBox(width: AppTheme.spaceMd),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: PostDeeBalancedWrap(child: Text(
                  keepWordsTogether(text),
                  semanticsLabel: '$number. $text',
                  style: AppTheme.bodyText,
                )),
              ),
            ),
          ],
        ),
      );
}
