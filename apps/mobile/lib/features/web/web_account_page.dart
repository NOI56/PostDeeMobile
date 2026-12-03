import 'package:flutter/widgets.dart';

import '../profile/profile_screen.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// The website's Account destination.
///
/// The wide window draws the phone's Account screen as a settings page
/// ([ProfileScreen.webLayout]): the same state and flows, built from
/// [WebShellScope] exactly as the phone shell builds it, so edit profile,
/// the plans screen, help and legal pages open inside the content area. A
/// narrow window shows the phone shell's own Account tab instead; should it
/// ever show this page, it keeps the phone screen under the web header.
class WebAccountPage extends StatelessWidget {
  const WebAccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    final screen = ProfileScreen(
      // The same key in both layouts keeps the screen's state on a resize.
      key: scope.phoneScreenKey(WebDestination.account),
      isActive: scope.isActive(WebDestination.account),
      loadSubscription: scope.loadSubscription,
      languageController: scope.languageController,
      themeController: scope.themeController,
      onOpenTemplates: scope.openTemplates,
      onDeleteAccount: scope.deleteAccount,
      isDeletingAccount: scope.isDeletingAccount,
      onSignOut: scope.signOut,
      onSendEmailVerification: scope.sendEmailVerification,
      onRefreshEmailVerification: scope.refreshEmailVerification,
      runNativePhoneAuthOperation: scope.runNativePhoneAuthOperation,
      onOpenSupportChat: scope.openSupportChat,
      webLayout: scope.wide,
    );
    if (!scope.wide) {
      return PostDeeWebPhoneScreenPage(
          destination: WebDestination.account, screen: screen);
    }
    return screen;
  }
}
