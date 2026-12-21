import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../profile/postdee_store_listing.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_toast.dart';

/// PostDee's support address, shown as text on the website's sign-in so it
/// still helps a visitor with no mail app.
const postDeeSupportEmail = 'postdee.support@gmail.com';

/// The website's sign-in notes: 14 px secondary ink, as the Terms line.
TextStyle _noteStyle() => AppTheme.uiFont(
      fontSize: PostDeeWebMetrics.signInNoteSize,
      color: AppTheme.textSecondary,
    ).copyWith(height: 1.6);

/// Opens a new mail to [postDeeSupportEmail]. [launch] replaces the real
/// launcher in tests. When no mail app opens, a toast repeats the address.
Future<void> openPostDeeSupportEmail(BuildContext context,
    {Future<bool> Function(Uri uri)? launch}) async {
  final uri = Uri(scheme: 'mailto', path: postDeeSupportEmail);
  var opened = false;
  try {
    opened = await (launch?.call(uri) ?? launchUrl(uri));
  } catch (_) {
    opened = false;
  }
  if (opened || !context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(postDeeToast(
    Text(postDeeText(context, 'เปิดแอปอีเมลไม่ได้ เขียนถึงเราที่ {email}',
            'Could not open your mail app. Write to us at {email}.')
        .replaceAll('{email}', postDeeSupportEmail)),
    icon: Icons.mail_rounded,
    tone: PostDeeToastTone.error,
  ));
}

/// The website sign-in's last line: where to write when signing in does
/// not work, with the address as a link that opens the mail app.
class SignInWebHelpLine extends StatelessWidget {
  const SignInWebHelpLine({super.key});

  /// Replaces the mail launcher in widget tests. Reset it to null in a
  /// tear-down.
  @visibleForTesting
  static Future<bool> Function(Uri uri)? debugLaunchOverride;

  @override
  Widget build(BuildContext context) {
    final style = _noteStyle();
    return Text.rich(
      TextSpan(children: [
        TextSpan(
            text: postDeeText(context, 'เข้าสู่ระบบไม่ได้? เขียนถึงเราที่ ',
                'Trouble signing in? Write to us at ')),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: TextButton(
            key: const ValueKey('login-help-email'),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: AppTheme.accentCyanInk,
              textStyle: AppTheme.uiFont(
                  fontSize: PostDeeWebMetrics.signInNoteSize,
                  fontWeight: FontWeight.w600),
            ),
            onPressed: () =>
                openPostDeeSupportEmail(context, launch: debugLaunchOverride),
            child: const Text(postDeeSupportEmail),
          ),
        ),
      ]),
      textAlign: TextAlign.center,
      style: style,
    );
  }
}

/// The website sign-in's offer of the mobile app, for visitors on an
/// Android phone ([postDeeShowsGetTheApp]): a note on what only the app
/// does and one outlined button to the Google Play page. The Google button
/// stays the page's one filled button.
class SignInWebGetTheApp extends StatelessWidget {
  const SignInWebGetTheApp({super.key});

  /// Replaces the store launcher in widget tests. Reset it to null in a
  /// tear-down.
  @visibleForTesting
  static Future<bool> Function(Uri uri)? debugLaunchOverride;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostDeeBalancedWrap(child: Text(
          keepWordsTogether(postDeeText(
              context,
              'ตัดคลิปและสมัครแพ็กเกจทำได้ในแอปมือถือ',
              'Trimming clips and buying plans happen in the mobile app.')),
          textAlign: TextAlign.center,
          style: _noteStyle(),
        )),
        const SizedBox(height: AppTheme.spaceMd),
        ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: AppTheme.buttonMinHeight),
          child: PostDeePressFeedback(
            child: OutlinedButton(
              key: const ValueKey('sign-in-get-the-app'),
              onPressed: () =>
                  openPostDeeStoreListing(context, launch: debugLaunchOverride),
              // The look of the page's "sign in with email" button.
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppTheme.border),
                foregroundColor: AppTheme.textPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                ),
              ),
              child: PostDeeBalancedWrap(child: Text(
                postDeeText(context, 'ดาวน์โหลดแอปจาก Google Play',
                    'Get the app on Google Play'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: AppTheme.fontBody,
                  fontWeight: FontWeight.w700,
                ),
              )),
            ),
          ),
        ),
      ],
    );
  }
}

/// The website sign-in's lines under the Terms line: the app offer (Android
/// phones only) and the help line. Nothing in the phone app.
class SignInWebExtras extends StatelessWidget {
  const SignInWebExtras({super.key});

  @override
  Widget build(BuildContext context) {
    if (!PostDeeLayout.isWeb) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (postDeeShowsGetTheApp(context)) ...[
          const SizedBox(height: AppTheme.spaceXl),
          const SignInWebGetTheApp(),
        ],
        const SizedBox(height: AppTheme.spaceLg),
        const SignInWebHelpLine(),
      ],
    );
  }
}
