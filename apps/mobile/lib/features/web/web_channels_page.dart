import 'package:flutter/widgets.dart';

import '../../core/network/postdee_api_client.dart';
import '../platforms/connections_screen.dart';
import '../platforms/social_platform.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// A channel another page asked the Channels page to connect (Home's channel
/// rows and its needs-attention strip), until the Channels page takes it.
final _connectRequest = ValueNotifier<SocialPlatform?>(null);

/// Opens the website's Channels page and starts connecting [platform] there,
/// exactly as that channel's own connect (or reconnect) button would, once
/// the page has read the channels ([ConnectionsScreen.connectRequest]).
void openWebChannelsToConnect(WebShellScope scope, SocialPlatform platform) {
  _connectRequest.value = platform;
  scope.open(WebDestination.channels);
}

/// Drops a request no page took, so one test cannot leak into the next.
@visibleForTesting
void debugResetWebChannelsConnectRequest() => _connectRequest.value = null;

/// The website's Channels destination (the phone opens Connect channels from
/// Home and Account).
///
/// The wide window draws Connect channels as a browser page
/// ([ConnectionsScreen.webLayout]): the same screen state, flows and rules
/// as the phone, with account tabs and a grid of channel cards. A narrow
/// window has no Channels destination; should it ever show this page, it
/// keeps the phone screen under the web header.
class WebChannelsPage extends StatefulWidget {
  const WebChannelsPage({super.key, this.apiClient});

  /// Test seam; null reads the API.
  final PostDeeApiClient? apiClient;

  @override
  State<WebChannelsPage> createState() => _WebChannelsPageState();
}

class _WebChannelsPageState extends State<WebChannelsPage> {
  // Built on the first visit, not when the shell starts, so the website does
  // not read the connections a second time at start-up.
  var _opened = false;

  /// [openWebChannelsToConnect]'s request, until the wide page hands it to
  /// Connect channels.
  ConnectionsConnectRequest? _pendingConnect;

  @override
  void initState() {
    super.initState();
    _connectRequest.addListener(_takeConnectRequest);
    _takeConnectRequest();
  }

  @override
  void dispose() {
    _connectRequest.removeListener(_takeConnectRequest);
    super.dispose();
  }

  void _takeConnectRequest() {
    final platform = _connectRequest.value;
    if (platform == null) return;
    _connectRequest.value = null;
    if (!mounted) return;
    setState(() => _pendingConnect = ConnectionsConnectRequest(platform));
  }

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    final showing = scope.destination == WebDestination.channels;
    if (showing) _opened = true;
    // Handed over once, while the page is on screen; Connect channels keeps
    // it until its channels are read, and another account never gets it.
    final connect = showing && scope.wide ? _pendingConnect : null;
    if (showing) _pendingConnect = null;
    if (!_opened) return const SizedBox.shrink();
    // Keyed by account, so another account never sees this one's channels.
    final key = ValueKey(('web-channels', scope.ownerUserId));
    if (!scope.wide) {
      return PostDeeWebPhoneScreenPage(
        destination: WebDestination.channels,
        screen: ConnectionsScreen(key: key, apiClient: widget.apiClient),
      );
    }
    return ConnectionsScreen(
      key: key,
      apiClient: widget.apiClient,
      webLayout: true,
      connectRequest: connect,
    );
  }
}
