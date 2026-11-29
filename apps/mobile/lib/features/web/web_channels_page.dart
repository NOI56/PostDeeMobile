import 'package:flutter/widgets.dart';

import '../platforms/connections_screen.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// The website's Channels destination (the phone opens Connect channels from
/// Home and Account).
///
/// Placeholder: the web page header over the phone's Connect channels
/// screen. Replace the body of [build] with the browser layout; nothing in
/// the shell needs to change.
class WebChannelsPage extends StatefulWidget {
  const WebChannelsPage({super.key});

  @override
  State<WebChannelsPage> createState() => _WebChannelsPageState();
}

class _WebChannelsPageState extends State<WebChannelsPage> {
  // Built on the first visit, not when the shell starts, so the website does
  // not read the connections a second time at start-up.
  var _opened = false;

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    if (scope.destination == WebDestination.channels) _opened = true;
    return PostDeeWebPhoneScreenPage(
      destination: WebDestination.channels,
      screen: _opened
          ? ConnectionsScreen(
              key: ValueKey(('web-channels', scope.ownerUserId)))
          : const SizedBox.shrink(),
    );
  }
}
