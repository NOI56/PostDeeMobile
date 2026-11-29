import 'dart:async';

import 'package:flutter/widgets.dart';

import '../calendar/calendar_screen.dart';
import 'web_page_header.dart';
import 'web_shell_scope.dart';

/// The website's Calendar destination.
///
/// Placeholder: the web page header over the phone's Calendar screen, built
/// from [WebShellScope] exactly as the phone shell builds it. Replace the
/// body of [build] with the browser layout; nothing in the shell needs to
/// change.
class WebCalendarPage extends StatelessWidget {
  const WebCalendarPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = WebShellScope.of(context);
    return PostDeeWebPhoneScreenPage(
      destination: WebDestination.calendar,
      screen: CalendarScreen(
        key: scope.phoneScreenKey(WebDestination.calendar),
        ownerUserId: scope.ownerUserId,
        refreshToken: scope.calendarRefreshToken,
        isActive: scope.isActive(WebDestination.calendar),
        loadScheduledPosts: scope.loadScheduledPosts,
        loadCalendarPosts: scope.loadCalendarPosts,
        onAddPost: () => unawaited(scope.openComposer()),
        onAddPostForDate: (date) => unawaited(scope.openComposer(date: date)),
        onAddPostForDateInAccountSet: (date, accountSet) =>
            unawaited(scope.openComposer(date: date, accountSet: accountSet)),
        loadSocialConnections: scope.loadSocialConnections,
        onOpenCalendarPostDetail: (post) =>
            unawaited(scope.openPostDetail(post)),
      ),
    );
  }
}
