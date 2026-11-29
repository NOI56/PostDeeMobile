import 'package:flutter/widgets.dart';

import '../../core/layout/postdee_layout.dart';
import '../billing/paywall_screen.dart';
import '../link_in_bio/link_in_bio_screen.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// The website's Store link destination.
///
/// On the wide website it is the phone's Store link editor in its web
/// layout (`LinkInBioScreen.webLayout`): the same state, drafts, plan rules
/// and messages, arranged as a page header, an editor card with tabs and a
/// live preview. A narrow window keeps the phone screen as it is today.
class WebStoreLinkPage extends StatelessWidget {
  const WebStoreLinkPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    final screen = LinkInBioScreen(
      key: scope.phoneScreenKey(WebDestination.storeLink),
      onBack: () => scope.open(WebDestination.home),
      embeddedInTab: true,
      isActive: scope.isActive(WebDestination.storeLink),
      webLayout: scope.wide,
      // Plans open as a website page beside the sidebar, with this page in
      // its breadcrumb; the phone screen keeps its own pushed paywall.
      openMembershipPlans: scope.wide
          ? () => scope.pushPage<void>(PostDeeWebPageRoute<void>(
                builder: (_) => PaywallScreen(
                  webParentTitle:
                      webDestinationTitle(context, WebDestination.storeLink),
                ),
              ))
          : null,
    );
    if (scope.wide) return screen;
    return PostDeeWebPhoneScreenPage(
      destination: WebDestination.storeLink,
      screen: screen,
    );
  }
}
