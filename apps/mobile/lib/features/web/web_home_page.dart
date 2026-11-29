import 'package:flutter/widgets.dart';

import '../home/home_screen.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// The website's Home destination.
///
/// Placeholder: the web page header over the phone's Home screen, built from
/// [WebShellScope] exactly as the phone shell builds it. Replace the body of
/// [build] with the browser layout; nothing in the shell needs to change.
class WebHomePage extends StatelessWidget {
  const WebHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    return PostDeeWebPhoneScreenPage(
      destination: WebDestination.home,
      screen: HomeScreen(
        key: scope.phoneScreenKey(WebDestination.home),
        isActive: scope.isActive(WebDestination.home),
        loadSubscription: scope.loadSubscription,
        loadRecentPosts: scope.loadRecentPosts,
        loadDrafts: scope.loadHomeDrafts,
        loadClipGroups: scope.loadHomeClipGroups,
        loadConnections: scope.loadSocialConnections,
        loadScheduledPosts: scope.loadHomeScheduledPosts,
        onCreatePost: scope.openComposer,
        onResumeDraft: scope.resumeDraft,
        onPostAgain: scope.postAgain,
        onOpenConnections: scope.openConnections,
        onOpenCalendar: () => scope.open(WebDestination.calendar),
        onOpenNotifications: scope.openNotifications,
        onOpenProfile: () => scope.open(WebDestination.account),
        onOpenLinkInBio: () => scope.open(WebDestination.storeLink),
        userName: scope.displayName,
      ),
    );
  }
}
