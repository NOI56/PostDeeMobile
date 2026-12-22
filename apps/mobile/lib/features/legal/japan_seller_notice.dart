import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/postdee_text.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_toast.dart';

/// The seller notice that Japan's Act on Specified Commercial Transactions
/// (特定商取引法) asks of anyone selling online to consumers in Japan
/// (owner decision 2026-12-03). The page itself is Japanese and lives on the
/// website, `apps/mobile/web/tokushoho.html`, so its details can change
/// without an app release.
final japanSellerNoticeUri = Uri.parse('https://postdee.app/tokushoho');

typedef JapanSellerNoticeLauncher = Future<bool> Function(Uri uri);

/// "Seller information (Japan)"; Japanese shows the notice's usual title.
String japanSellerNoticeLabel(BuildContext context) => postDeeText(
    context, 'ข้อมูลผู้ขายตามกฎหมายญี่ปุ่น', 'Seller information (Japan)');

/// Opens the notice in the browser and says so when it cannot.
Future<bool> openJapanSellerNotice(BuildContext context,
    {JapanSellerNoticeLauncher? launch}) async {
  var opened = false;
  try {
    opened = await (launch?.call(japanSellerNoticeUri) ??
        launchUrl(japanSellerNoticeUri,
            mode: LaunchMode.externalApplication,
            webOnlyWindowName: '_blank'));
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(postDeeToast(
        Text(postDeeText(context, 'เปิดหน้านี้ไม่ได้ กรุณาลองใหม่',
            'Could not open the page. Please try again.')),
        icon: Icons.open_in_new_rounded,
        tone: PostDeeToastTone.error));
  }
  return opened;
}

/// A small text link beside the paywall's terms and privacy links.
class JapanSellerNoticeLink extends StatelessWidget {
  const JapanSellerNoticeLink({super.key, this.launch});

  final JapanSellerNoticeLauncher? launch;

  @override
  Widget build(BuildContext context) => PostDeePressFeedback(
        child: TextButton(
          onPressed: () => openJapanSellerNotice(context, launch: launch),
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.accentCyanInk,
            minimumSize: const Size(0, 40),
            textStyle: AppTheme.uiFont(
                fontSize: AppTheme.fontCaption, fontWeight: FontWeight.w600),
          ),
          child: PostDeeBalancedWrap(child: Text(japanSellerNoticeLabel(context))),
        ),
      );
}
