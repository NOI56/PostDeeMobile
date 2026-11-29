import 'package:flutter/widgets.dart';

import '../link_in_bio/link_in_bio_screen.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// The website's Store link destination.
///
/// Placeholder: the web page header over the phone's Store link editor,
/// built from [WebShellScope] exactly as the phone shell builds it. Replace
/// the body of [build] with the browser layout; nothing in the shell needs
/// to change.
class WebStoreLinkPage extends StatelessWidget {
  const WebStoreLinkPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    return PostDeeWebPhoneScreenPage(
      destination: WebDestination.storeLink,
      screen: LinkInBioScreen(
        key: scope.phoneScreenKey(WebDestination.storeLink),
        onBack: () => scope.open(WebDestination.home),
        embeddedInTab: true,
        isActive: scope.isActive(WebDestination.storeLink),
      ),
    );
  }
}
