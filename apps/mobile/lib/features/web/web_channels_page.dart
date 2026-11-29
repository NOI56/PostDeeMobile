import 'package:flutter/widgets.dart';

import '../platforms/connections_screen.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// The website's Channels destination (the phone opens Connect channels from
/// Home and Account).
///
/// The wide window draws Connect channels as a browser page
/// ([ConnectionsScreen.webLayout]): the same screen state, flows and rules
/// as the phone, with account tabs and a grid of channel cards. A narrow
/// window has no Channels destination; should it ever show this page, it
/// keeps the phone screen under the web header.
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
    if (!_opened) return const SizedBox.shrink();
    // Keyed by account, so another account never sees this one's channels.
    final key = ValueKey(('web-channels', scope.ownerUserId));
    if (!scope.wide) {
      return PostDeeWebPhoneScreenPage(
        destination: WebDestination.channels,
        screen: ConnectionsScreen(key: key),
      );
    }
    return ConnectionsScreen(key: key, webLayout: true);
  }
}
