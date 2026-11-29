import 'package:flutter/widgets.dart';

import '../posts/posts_screen.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// The website's All posts destination (the phone opens the same list from
/// Home).
///
/// Placeholder: the web page header over the phone's All posts screen.
/// Replace the body of [build] with the browser layout; nothing in the shell
/// needs to change.
class WebPostsPage extends StatefulWidget {
  const WebPostsPage({super.key});

  @override
  State<WebPostsPage> createState() => _WebPostsPageState();
}

class _WebPostsPageState extends State<WebPostsPage> {
  // The list is built on the first visit, not when the shell starts, so the
  // website does not read the post history before the seller asks for it.
  var _opened = false;

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    if (scope.destination == WebDestination.posts) _opened = true;
    return PostDeeWebPhoneScreenPage(
      destination: WebDestination.posts,
      screen: _opened
          ? PostsScreen(
              // A post accepted elsewhere reads the list again, as reopening
              // it from Home does on the phone.
              key: ValueKey(
                  ('web-posts', scope.ownerUserId, scope.calendarRefreshToken)),
              onPostAgain: scope.postAgain,
            )
          : const SizedBox.shrink(),
    );
  }
}
