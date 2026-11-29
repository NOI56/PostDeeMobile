import 'package:flutter/widgets.dart';

import '../profile/profile_screen.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// The website's Account destination.
///
/// Placeholder: the web page header over the phone's Account screen, built
/// from [WebShellScope] exactly as the phone shell builds it. Replace the
/// body of [build] with the browser layout; nothing in the shell needs to
/// change.
class WebAccountPage extends StatelessWidget {
  const WebAccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    return PostDeeWebPhoneScreenPage(
      destination: WebDestination.account,
      screen: ProfileScreen(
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
      ),
    );
  }
}
