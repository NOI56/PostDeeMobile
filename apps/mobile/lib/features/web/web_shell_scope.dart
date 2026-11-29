import 'package:flutter/widgets.dart';

import '../../core/localization/language_controller.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/theme_controller.dart';
import '../auth/phone_verification_service.dart';
import '../calendar/calendar_screen.dart';
import '../home/home_activity_section.dart';
import '../home/home_screen.dart';
import '../posts/post_again_request.dart';
import '../uploader/platform_publish_settings.dart';
import '../uploader/publish_draft.dart';
import '../uploader/uploader_screen.dart';

/// The places the wide website's sidebar opens. Posts and channels are
/// destinations only on the website; the phone reaches them from Home and
/// Account.
enum WebDestination { home, calendar, posts, channels, storeLink, account }

/// Opens the website's create-post page. Every argument is optional and
/// matches what the phone composer receives today: a day from the Calendar,
/// the account set on screen, or the content of a post sent again.
typedef WebComposerOpener = Future<void> Function({
  DateTime? date,
  int? accountSet,
  String? caption,
  Set<String> platformApiValues,
  PlatformPublishSettings? platformSettings,
});

/// Pushes [route] into the content area, beside the sidebar.
typedef WebPagePusher = Future<T?> Function<T extends Object?>(Route<T> route);

/// Everything the shell knows and can do, for the website's pages.
///
/// The shell places it above the content area on the web (wide and narrow
/// windows), so a destination page and every page pushed beside the sidebar
/// can read the same loaders and open the same places as the phone screens
/// without the shell passing each one down. Phones and tablets never place
/// it; use [maybeOf] in code that also runs there.
///
/// Loaders keep the exact types the phone screens take, and a null loader
/// means the same as it does there: the screen reads the API itself.
class WebShellScope extends InheritedWidget {
  const WebShellScope({
    super.key,
    required super.child,
    required this.destination,
    required this.wide,
    required this.ownerUserId,
    required this.displayName,
    required this.email,
    required this.subscription,
    required this.calendarRefreshToken,
    required this.linkSessionGeneration,
    required this.composerOpen,
    required this.connectionsOpen,
    required this.isDeletingAccount,
    required this.languageController,
    required this.themeController,
    required this.loadSubscription,
    required this.loadRecentPosts,
    required this.loadHomeDrafts,
    required this.loadHomeClipGroups,
    required this.loadHomeScheduledPosts,
    required this.loadScheduledPosts,
    required this.loadCalendarPosts,
    required this.loadSocialConnections,
    required this.phoneScreenKey,
    required this.open,
    required this.openComposer,
    required this.resumeDraft,
    required this.postAgain,
    required this.openPostDetail,
    required this.openPostDetailById,
    required this.openNotifications,
    required this.openConnections,
    required this.openSupportChat,
    required this.openTemplates,
    required this.pushPage,
    required this.refreshSubscription,
    required this.deleteAccount,
    required this.signOut,
    required this.sendEmailVerification,
    required this.refreshEmailVerification,
    required this.runNativePhoneAuthOperation,
  });

  // ------------------------------------------------------------------ state

  /// The destination on screen. On a narrow window only home, calendar,
  /// storeLink and account exist (the bottom nav's tabs).
  final WebDestination destination;

  /// Whether the window has the sidebar layout.
  final bool wide;

  /// The signed-in account. Screens key their state by it so another account
  /// never sees the previous one's data.
  final String? ownerUserId;
  final String? displayName;
  final String? email;

  /// The latest plan the shell's loaders returned for this account, or null
  /// while none has arrived. The sidebar's plan line reads it.
  final SubscriptionStatusResult? subscription;

  /// Grows when a post was accepted; Calendar reloads on a change.
  final int calendarRefreshToken;

  /// Grows on a fresh sign-in; the Store link editor is rebuilt on a change.
  final int linkSessionGeneration;

  /// A create-post page is open (it pauses the destinations behind it).
  final bool composerOpen;

  /// Connect channels, opened from Home or a notification, is open.
  final bool connectionsOpen;

  /// Account deletion is running.
  final bool isDeletingAccount;

  final PostDeeLanguageController languageController;
  final PostDeeThemeController themeController;

  // ---------------------------------------------------------------- loaders

  /// Plan and credits. On the website it also updates [subscription].
  final UploaderSubscriptionLoader? loadSubscription;
  final HomeRecentPostsLoader? loadRecentPosts;

  /// Home's drafts and clip-set records. The website keeps no drafts, so
  /// these normally return nothing; they stay so Home works unchanged.
  final Future<List<PublishDraft>> Function() loadHomeDrafts;
  final HomeClipGroupsLoader loadHomeClipGroups;

  /// Home's upcoming posts (only the signed-in account's), or null when the
  /// shell has no scheduled-posts loader.
  final HomeRecentPostsLoader? loadHomeScheduledPosts;
  final ScheduledPostsLoader? loadScheduledPosts;
  final CalendarPostsLoader? loadCalendarPosts;
  final UploaderConnectionsLoader? loadSocialConnections;

  /// The key a page gives the phone screen it embeds for [destination], so
  /// the screen keeps its state when the window is resized across the wide
  /// layout (the narrow layout shows the same screen with the same key).
  final Key Function(WebDestination destination) phoneScreenKey;

  // ---------------------------------------------------------------- actions

  /// Shows [WebDestination]. Pages pushed beside the sidebar close first; a
  /// page that asks before leaving asks, and the switch happens once it has
  /// closed.
  final void Function(WebDestination destination) open;

  /// Opens the create-post page in the content area.
  final WebComposerOpener openComposer;

  /// What Home's continue card does. The website has no drafts, so it opens
  /// an empty create-post page.
  final Future<void> Function(PublishDraft draft) resumeDraft;

  /// Sends a post again (Post details, notifications, All posts).
  final PostAgainHandler postAgain;

  /// Opens Post details in the content area. Completes with true when the
  /// post changed (published now, cancelled, rescheduled); Calendar then
  /// reloads.
  final Future<bool> Function(PostSummaryResult post) openPostDetail;

  /// Opens Post details for a post known only by id (a notification).
  final Future<void> Function(String postId) openPostDetailById;

  /// Opens the notifications list in the content area.
  final VoidCallback openNotifications;

  /// Opens Connect channels in the content area, as Home's Manage does.
  final VoidCallback openConnections;

  /// Opens the support chat in the content area.
  final VoidCallback openSupportChat;

  /// Account's templates entry (kept for the phone screen's constructor).
  final VoidCallback openTemplates;

  /// Pushes a route into the content area. Use [PostDeeWebPageRoute] for a
  /// page drawn across the whole area; a plain `MaterialPageRoute` gets the
  /// phone-width column.
  final WebPagePusher pushPage;

  /// Reads the plan again (updates [subscription]).
  final Future<void> Function() refreshSubscription;

  /// Account's delete-account flow, with its confirmations.
  final VoidCallback deleteAccount;
  final Future<void> Function() signOut;

  /// Email verification, or null when the sign-in has no email recovery.
  final Future<bool> Function()? sendEmailVerification;
  final Future<bool> Function()? refreshEmailVerification;
  final BoundPhoneAuthOperation runNativePhoneAuthOperation;

  /// Whether the phone screen for [destination] should treat itself as the
  /// active tab, with the same rules the phone's shell uses.
  bool isActive(WebDestination destination) {
    if (this.destination != destination) return false;
    return switch (destination) {
      WebDestination.home => !composerOpen && !connectionsOpen,
      WebDestination.storeLink => true,
      _ => !composerOpen,
    };
  }

  static WebShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WebShellScope>();

  static WebShellScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'No WebShellScope above this page.');
    return scope!;
  }

  // The shell builds a new scope only when its own state changed, and its
  // actions are new closures each time, so a field-by-field comparison would
  // say "changed" anyway.
  @override
  bool updateShouldNotify(WebShellScope oldWidget) => true;
}
