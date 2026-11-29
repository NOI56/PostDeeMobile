import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/localization/postdee_text.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/auth/auth_session.dart';
import '../../core/auth/firebase_bootstrap.dart';
import '../../core/config/app_config.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/localization/language_controller.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/network/api_error_message.dart';
import '../../core/platform/postdee_screen_awake.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../age_confirmation/age_confirmation_gate.dart';
import '../age_confirmation/age_confirmation_screen.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_message_localization.dart';
import '../auth/firebase_apple_auth_gateway.dart';
import '../auth/firebase_account_access_revoker.dart';
import '../auth/firebase_email_auth_gateway.dart';
import '../auth/firebase_google_auth_gateway.dart';
import '../auth/firebase_id_token_refresher.dart';
import '../auth/phone_verification_screen.dart';
import '../calendar/calendar_screen.dart';
import '../billing/addon_pending_store.dart';
import '../captions/caption_writing_style_store.dart';
import '../captions/caption_settings_guide_store.dart';
import '../captions/caption_tier_store.dart';
import '../home/home_screen.dart';
import '../link_in_bio/link_in_bio_draft_store.dart';
import '../link_in_bio/link_in_bio_screen.dart';
import '../notifications/firebase_push_messaging_gateway.dart';
import '../notifications/notifications_screen.dart';
import '../notifications/push_messaging_gateway.dart';
import '../notifications/push_notification.dart';
import '../onboarding/onboarding_flow.dart';
import '../platforms/connections_screen.dart';
import '../profile/profile_screen.dart';
import '../posts/post_detail_screen.dart';
import '../posts/posts_screen.dart';
import '../legal/legal_document_screen.dart';
import '../shared/post_thumbnail_store.dart';
import '../shared/postdee_haptics.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_status_sheet.dart';
import '../shared/postdee_system_bars.dart';
import '../shared/postdee_undo_toast.dart';
import '../splash/postdee_splash_screen.dart';
import '../support/support_chat_screen.dart';
import '../templates/templates_screen.dart';
import '../uploader/uploader_screen.dart';
import '../uploader/clip_group_draft.dart';
import '../uploader/clip_group_draft_list.dart';
import '../uploader/clip_group_draft_store.dart';
import '../uploader/platform_publish_defaults_store.dart';
import '../uploader/platform_publish_settings.dart';
import '../uploader/publish_draft.dart';
import '../uploader/publish_draft_store.dart';
import '../uploader/publish_draft_store_factory.dart';
import '../uploader/publish_media_probe.dart';
import '../uploader/tiktok_video_preparer.dart';
import '../uploader/video_picker_service.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_logo.dart';
import '../web/web_account_page.dart';
import '../web/web_calendar_page.dart';
import '../web/web_channels_page.dart';
import '../web/web_content_navigator.dart';
import '../web/web_home_page.dart';
import '../web/web_posts_page.dart';
import '../web/web_shell_scope.dart';
import '../web/web_store_link_page.dart';
import '../web_composer/web_composer_gateway.dart';
import '../web_composer/web_composer_screen.dart';
import 'postdee_web_sidebar.dart';

// The light "Sign in with Google" button from Google's branding guidelines
// (developers.google.com/identity/branding-guidelines). Brand values, not
// app tokens: they stay the same in both app themes.
const _googleButtonFill = Color(0xFFFFFFFF);
const _googleButtonStroke = Color(0xFF747775);
const _googleButtonText = Color(0xFF1F1F1F);

typedef AccountDeleter = Future<void> Function();
typedef AccountDeletionReadinessChecker = Future<bool> Function();
typedef AccountLocalPublishDraftDeleter = Future<void> Function();
typedef AccountLocalPublishDraftDeleterLoader
    = Future<AccountLocalPublishDraftDeleter?> Function();

class PostDeeShell extends StatefulWidget {
  const PostDeeShell({
    super.key,
    required this.languageController,
    this.firebaseBootstrapResult,
    this.themeController,
    this.loadScheduledPosts,
    this.loadCalendarPosts,
    this.loadSubscription,
    this.loadRecentPosts,
    this.pickVideo,
    this.enableClipEditor = false,
    this.createUpload,
    this.uploadVideoFile,
    this.prepareTikTokVideo,
    this.createPost,
    this.checkPublishingReadiness,
    this.loadSocialConnections,
    this.loadSocialPublishingReadiness,
    this.probePublishMedia,
    this.deleteAccount,
    this.checkAccountDeletionReady,
    this.deleteLocalPublishDrafts,
    this.loadLocalPublishDraftDeleter,
    this.uploaderDraftStore,
    this.accountAccessRevoker,
    this.pushMessagingGateway,
    this.emailAuthGateway,
    this.appleAuthGateway,
    this.ageConfirmationGate,
  });

  final FirebaseBootstrapResult? firebaseBootstrapResult;
  final PostDeeLanguageController languageController;
  final PostDeeThemeController? themeController;
  final ScheduledPostsLoader? loadScheduledPosts;
  final CalendarPostsLoader? loadCalendarPosts;
  final UploaderSubscriptionLoader? loadSubscription;
  final HomeRecentPostsLoader? loadRecentPosts;
  final UploaderVideoPicker? pickVideo;

  /// Lets the composer open the clip editor (phones only; off in tests).
  final bool enableClipEditor;
  final UploaderUploadCreator? createUpload;
  final UploaderVideoUploader? uploadVideoFile;
  final UploaderTikTokVideoPreparer? prepareTikTokVideo;
  final UploaderPostCreator? createPost;
  final UploaderPublishingReadinessChecker? checkPublishingReadiness;
  final UploaderConnectionsLoader? loadSocialConnections;
  final UploaderSocialReadinessLoader? loadSocialPublishingReadiness;
  final PublishMediaProbe? probePublishMedia;
  final AccountDeleter? deleteAccount;
  final AccountDeletionReadinessChecker? checkAccountDeletionReady;
  final AccountLocalPublishDraftDeleter? deleteLocalPublishDrafts;
  final AccountLocalPublishDraftDeleterLoader? loadLocalPublishDraftDeleter;
  final PublishDraftStore? uploaderDraftStore;
  final AccountAccessRevoker? accountAccessRevoker;
  final PushMessagingGateway? pushMessagingGateway;
  final EmailAuthGateway? emailAuthGateway;
  final AppleAuthGateway? appleAuthGateway;

  /// Asks a signed-in account to confirm the age requirement before onboarding
  /// and the app. Null (the default for tests and other embedders) shows no
  /// age screen; the real app ([PostDeeApp]) always passes one.
  final AgeConfirmationGate? ageConfirmationGate;

  @override
  State<PostDeeShell> createState() => _PostDeeShellState();
}

class _PostDeeShellState extends State<PostDeeShell> {
  static const _onboardingStore = OnboardingSeenStore();

  late final PostDeeAuthController _authController;
  late final AccountAccessRevoker _accountAccessRevoker;
  late final PushMessagingGateway _pushMessagingGateway;
  int _selectedIndex = 0;
  int _calendarRefreshToken = 0;
  bool _isDeletingAccount = false;
  bool _isHomeConnectionsOpen = false;
  MaterialPageRoute<void>? _composerRoute;
  String? _composerOwnerUserId;
  String? _notificationOwnerUserId;
  final Set<MaterialPageRoute<void>> _notificationRoutes = {};
  late AuthSessionBinding _notificationSession;
  int _linkSessionGeneration = 0;
  bool _isWebCreateNoticeOpen = false;

  // ---- Website only; phones and tablets never read these.

  // The content area beside the sidebar. One global key keeps it, and the
  // pages pushed into it, across a resize between the wide and narrow
  // layouts.
  final GlobalKey<PostDeeWebContentNavigatorState> _webContentKey =
      GlobalKey(debugLabel: 'postdee-web-content');

  // Posts and Channels, the wide website's extra destinations. Null while
  // one of the phone's tabs (`_selectedIndex`) is on screen.
  WebDestination? _webExtraDestination;

  // The phone screens a destination embeds keep one key in both layouts,
  // so a resize keeps their state. Each key changes when the phone's
  // ValueKey would (another account, a fresh Store link session).
  final Map<WebDestination, (Object, GlobalKey)> _webPhoneScreenKeys = {};

  // Account has no key on the phone, so it keeps one for the shell's life.
  final GlobalKey _webProfileKey = GlobalKey(debugLabel: 'postdee-web-account');

  // The latest plan the loaders returned, for the sidebar's plan line, with
  // the account it belongs to.
  (String, SubscriptionStatusResult)? _webSubscription;
  String? _webSubscriptionRequestedFor;
  bool _webSubscriptionCheckScheduled = false;

  // Connect channels opened from Home, while open. On the website a sidebar
  // tap can close it a moment before `_isHomeConnectionsOpen` catches up.
  Route<void>? _homeConnectionsRoute;

  // null = still loading; the main shell shows meanwhile so the flow never
  // blocks startup. true only on a genuine first run.
  bool? _showOnboarding;

  // Age confirmation for the current account and sign-in. A decision is only
  // applied while both still match, so a late answer for an earlier account or
  // sign-in can never let the current one through.
  String? _ageOwnerUserId;
  AuthSessionBinding? _ageSession;
  AgeConfirmationDecision? _ageDecision;
  bool _isSigningOutUnderAge = false;

  @override
  void initState() {
    super.initState();
    _loadOnboardingSeen();
    _authController = PostDeeAuthController(
      setupMessage: describeFirebaseAuthSetup(
        firebaseBootstrapResult: widget.firebaseBootstrapResult,
      ),
      googleAuthGateway: createGoogleAuthGatewayFromConfig(
        firebaseBootstrapResult: widget.firebaseBootstrapResult,
      ),
      emailAuthGateway: widget.emailAuthGateway ??
          createEmailAuthGatewayFromConfig(
            firebaseBootstrapResult: widget.firebaseBootstrapResult,
          ),
      appleAuthGateway: widget.appleAuthGateway ??
          createAppleAuthGatewayFromConfig(
            firebaseBootstrapResult: widget.firebaseBootstrapResult,
          ),
    );
    _authController.addListener(_handleComposerOwnerChanged);
    _notificationSession = PostDeeAuthSessionStore.instance.captureSession();
    _authController.addListener(_handleNotificationSessionChanged);
    _accountAccessRevoker = widget.accountAccessRevoker ??
        createAccountAccessRevokerFromConfig(
          firebaseBootstrapResult: widget.firebaseBootstrapResult,
        );
    // With Firebase enabled, fetch a fresh ID token per request so API calls
    // never carry an expired token (Firebase tokens expire ~1 hour after sign
    // in). In mock/dev the cached session token is used instead.
    if (AppConfig.enableFirebaseAuth &&
        (widget.firebaseBootstrapResult?.isInitialized ?? false)) {
      PostDeeAuthSessionStore.instance
          .setAuthCredentialRefresher(firebaseAuthCredentialRefresher);
    }
    // Start push delivery. The factory returns a no-op gateway unless Firebase
    // is enabled and initialized, so this is harmless in dev and tests.
    _pushMessagingGateway = widget.pushMessagingGateway ??
        createPushMessagingGatewayFromConfig(
          firebaseBootstrapResult: widget.firebaseBootstrapResult,
          registerBoundToken: (token, binding) => PostDeeApiClient(sessionBinding: binding)
              .registerDeviceToken(token,
                  language: widget.languageController.locale?.languageCode ?? 'en'),
          unregisterToken: (token, session) =>
              PostDeeApiClient(authTokenProvider: () async => session.idToken)
                  .unregisterDeviceToken(token),
          onOpenPost: (postId) {
            final binding = PostDeeAuthSessionStore.instance.captureSession();
            final owner = _authController.session.stableUserId;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && binding.isCurrent && owner == _authController.session.stableUserId) {
                unawaited(_openNotificationPost(postId));
              }
            });
          },
          onOpenSupportChat: () {
            final binding = PostDeeAuthSessionStore.instance.captureSession();
            final owner = _authController.session.stableUserId;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              // A chat already on screen refreshes itself on resume.
              if (mounted &&
                  binding.isCurrent &&
                  owner == _authController.session.stableUserId &&
                  !SupportChatScreen.isOpen) {
                unawaited(_openNotificationSupportChat());
              }
            });
          },
          // An account-set cleanup notice opens Connect channels, where the
          // member can renew, reconnect or connect again.
          onOpenConnectChannels: () {
            final binding = PostDeeAuthSessionStore.instance.captureSession();
            final owner = _authController.session.stableUserId;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted &&
                  binding.isCurrent &&
                  owner == _authController.session.stableUserId) {
                unawaited(_openHomeConnections());
              }
            });
          },
        );
    _notificationOwnerUserId = _authController.session.stableUserId;
    widget.languageController.addListener(_handlePushLanguageChanged);
    final gateway = _pushMessagingGateway;
    if (gateway is PushMessagingLifecycle) {
      unawaited((gateway as PushMessagingLifecycle).start().catchError((_) {}));
    }
  }

  @override
  void didUpdateWidget(covariant PostDeeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.languageController != widget.languageController) {
      oldWidget.languageController.removeListener(_handlePushLanguageChanged);
      widget.languageController.addListener(_handlePushLanguageChanged);
      _handlePushLanguageChanged();
    }
  }

  void _handlePushLanguageChanged() {
    final gateway = _pushMessagingGateway;
    if (gateway is PushMessagingLanguageSync) {
      unawaited((gateway as PushMessagingLanguageSync)
          .refreshRegisteredToken().catchError((_) {}));
    }
  }

  /// [mobileKey] on phones and tablets; on the website the key that the
  /// destination page gives the same screen, so a window resize across the
  /// wide layout keeps the screen's state.
  Key? _tabScreenKey(WebDestination destination, Key? mobileKey) =>
      PostDeeLayout.isWeb ? _webPhoneScreenKey(destination) : mobileKey;

  Key _webPhoneScreenKey(WebDestination destination) {
    if (destination == WebDestination.account) return _webProfileKey;
    final owner = _authController.session.stableUserId;
    final Object identity = destination == WebDestination.storeLink
        ? (owner, _linkSessionGeneration)
        : (owner,);
    final current = _webPhoneScreenKeys[destination];
    if (current != null && current.$1 == identity) return current.$2;
    final key = GlobalKey(debugLabel: 'postdee-web-${destination.name}');
    _webPhoneScreenKeys[destination] = (identity, key);
    return key;
  }

  List<Widget> _buildScreens() => [
        HomeScreen(
          key: _tabScreenKey(WebDestination.home,
              ValueKey('home-${_authController.session.stableUserId}')),
          isActive: _selectedIndex == 0 &&
              _composerRoute == null &&
              !_isHomeConnectionsOpen,
          loadSubscription: widget.loadSubscription,
          loadRecentPosts: widget.loadRecentPosts,
          loadDrafts: _loadHomeDrafts,
          loadClipGroups: _loadHomeClipGroups,
          loadConnections: widget.loadSocialConnections,
          loadScheduledPosts: widget.loadScheduledPosts == null
              ? null
              : _loadHomeScheduledPosts,
          onCreatePost: _openPostComposer,
          onResumeDraft: _resumeHomeDraft,
          onPostAgain: _postAgain,
          onOpenConnections: () => unawaited(_openHomeConnections()),
          onOpenCalendar: () => _selectTab(3),
          onOpenNotifications: _openNotifications,
          onOpenProfile: () => _selectTab(5),
          onOpenLinkInBio: () => _selectTab(1),
          userName: _authController.session.displayName,
        ),
        LinkInBioScreen(
          key: _tabScreenKey(
              WebDestination.storeLink,
              ValueKey((
                _authController.session.stableUserId,
                _linkSessionGeneration
              ))),
          onBack: () => _selectTab(0),
          embeddedInTab: true,
          isActive: _selectedIndex == 1,
        ),
        const SizedBox.shrink(),
        CalendarScreen(
          key: _tabScreenKey(WebDestination.calendar,
              ValueKey('calendar-${_authController.session.stableUserId}')),
          ownerUserId: _authController.session.stableUserId,
          refreshToken: _calendarRefreshToken,
          isActive: _selectedIndex == 3 && _composerRoute == null,
          loadScheduledPosts: widget.loadScheduledPosts,
          loadCalendarPosts: widget.loadCalendarPosts,
          onAddPost: () => _selectTab(2),
          onAddPostForDate: (date) =>
              unawaited(_openPostComposer(initialScheduleDate: date)),
          onAddPostForDateInAccountSet: (date, accountSet) => unawaited(
              _openPostComposer(
                  initialScheduleDate: date, initialAccountSet: accountSet)),
          loadSocialConnections: widget.loadSocialConnections,
          onOpenCalendarPostDetail: _openCalendarPostDetail,
        ),
        // Preserve existing tab indices after retiring post analytics.
        const SizedBox.shrink(),
        // Profile is the 5th nav tab per the design handoff (no pushed route).
        ProfileScreen(
          key: _tabScreenKey(WebDestination.account, null),
          isActive: _selectedIndex == 5 && _composerRoute == null,
          loadSubscription: widget.loadSubscription,
          languageController: widget.languageController,
          themeController:
              widget.themeController ?? PostDeeThemeController.instance,
          onOpenTemplates: _openTemplates,
          onDeleteAccount: _handleDeleteAccount,
          isDeletingAccount: _isDeletingAccount,
          onSignOut: _authController.signOut,
          onSendEmailVerification: _authController.supportsEmailRecovery
              ? _authController.sendEmailVerification
              : null,
          onRefreshEmailVerification: _authController.supportsEmailRecovery
              ? _authController.refreshEmailVerification
              : null,
          runNativePhoneAuthOperation: _authController.runBoundNativeAuthOperation,
        ),
      ];

  @override
  void dispose() {
    widget.languageController.removeListener(_handlePushLanguageChanged);
    unawaited(_pushMessagingGateway.dispose());
    _authController.removeListener(_handleComposerOwnerChanged);
    _authController.removeListener(_handleNotificationSessionChanged);
    _authController.dispose();
    super.dispose();
  }

  // The notifications list the bell opened, while it is open. Extra taps are
  // ignored so a slow permission check can never stack several lists.
  MaterialPageRoute<void>? _notificationsListRoute;

  void _openNotifications() {
    final open = _notificationsListRoute;
    if (open != null && open.isActive) return;
    unawaited(_openNotificationsAfterPermission());
  }

  // A queued post gives notification permission clear context: its result
  // and any later scheduling failure may arrive while the app is closed.
  // Asking here keeps sign-in uninterrupted. The system decides whether a
  // prompt appears again; the bell remains the explicit retry.
  Future<void> _requestPostResultNotifications() async {
    try {
      await _pushMessagingGateway.initialize();
    } catch (_) {
      // Optional here: a later post or the bell retries and reports failures.
    }
  }

  Future<void> _openNotificationsAfterPermission() async {
    final binding = PostDeeAuthSessionStore.instance.captureSession();
    final owner = _authController.session.stableUserId;
    if (!mounted ||
        !binding.isCurrent ||
        !_authController.session.isSignedIn ||
        owner != _authController.session.stableUserId) {
      return;
    }
    final route = MaterialPageRoute<void>(
      builder: (context) => NotificationsScreen(
        onOpenPost: (postId) => unawaited(_openNotificationPost(postId)),
        onOpenSupportChat: () => unawaited(_openNotificationSupportChat()),
        onOpenConnectChannels: () => unawaited(_openHomeConnections()),
        onPostAgain: _postAgain,
      ),
    );
    _notificationsListRoute = route;
    _notificationRoutes.add(route);
    // The list opens at once. The permission check runs alongside it, so a
    // slow network never leaves the bell looking dead; the system prompt may
    // appear over the open list.
    unawaited(_connectNotifications(binding));
    try {
      await _pageNavigator.push<void>(route);
    } finally {
      _notificationRoutes.remove(route);
      if (identical(_notificationsListRoute, route)) {
        _notificationsListRoute = null;
      }
    }
  }

  // The bell asks again for anyone who has not allowed notifications yet,
  // including sellers who later enabled them in system settings.
  Future<void> _connectNotifications(AuthSessionBinding binding) async {
    try {
      // The gateway bounds its own work; a deadline here would also count the
      // time the user spends answering the system permission prompt.
      await _pushMessagingGateway.initialize();
    } catch (_) {
      if (mounted && binding.isCurrent) {
        final languageCode = Localizations.of<PostDeeLocalizations>(
                    context, PostDeeLocalizations)
                ?.locale
                .languageCode ??
            'th';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(postDeeTextForLocale(languageCode,
                  'เปิดการแจ้งเตือนไม่สำเร็จ กรุณาลองอีกครั้ง',
                  'Could not turn on notifications. Please try again.'))),
        );
      }
    }
  }

  Future<void> _openNotificationPost(String postId) async {
    if (!mounted ||
        !_authController.session.isSignedIn ||
        _authController.session.stableUserId == null) {
      return;
    }
    final route = MaterialPageRoute<void>(
      builder: (_) =>
          PostDetailLoaderScreen(postId: postId, onPostAgain: _postAgain),
    );
    _notificationRoutes.add(route);
    await _pageNavigator.push<void>(route);
    _notificationRoutes.remove(route);
  }

  /// Opens the support chat from a "the team replied" notification. Like a
  /// notification's post, it closes when the signed-in account changes.
  Future<void> _openNotificationSupportChat() async {
    if (!mounted ||
        !_authController.session.isSignedIn ||
        _authController.session.stableUserId == null) {
      return;
    }
    final route = MaterialPageRoute<void>(
      builder: (_) => const SupportChatScreen(),
    );
    _notificationRoutes.add(route);
    await _pageNavigator.push<void>(route);
    _notificationRoutes.remove(route);
  }

  void _handleNotificationSessionChanged() {
    if (_notificationSession.isCurrent) return;
    _notificationSession = PostDeeAuthSessionStore.instance.captureSession();
    _linkSessionGeneration += 1;
    PostDeeNotificationCenter.instance.clear();
    for (final route in _notificationRoutes.toList()) {
      if (route.isActive) route.navigator?.removeRoute(route);
    }
    _notificationRoutes.clear();
    _notificationsListRoute = null;
  }

  void _openTemplates() {
    _pageNavigator.push(
      MaterialPageRoute<void>(
        builder: (context) {
          final l10n = PostDeeLocalizations.of(context);

          return Scaffold(
            appBar: AppBar(
              title: Text(
                l10n.templatesTitle,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            body: const SafeArea(child: TemplatesScreen()),
          );
        },
      ),
    );
  }

  /// Where the shell opens a page: the content area on the website (beside
  /// the sidebar on a wide window), the app's navigator on phones.
  NavigatorState get _pageNavigator =>
      (PostDeeLayout.isWeb ? _webContentKey.currentState?.navigator : null) ??
      Navigator.of(context);

  /// A tap on the bottom nav: touch feedback only for a real change.
  void _selectNavTab(int index) {
    if (index == 2) {
      PostDeeHaptics.primary(context);
    } else if (index != _selectedIndex) {
      PostDeeHaptics.selection(context);
    }
    _selectTab(index);
  }

  void _selectTab(int index) {
    if (index == 2) {
      unawaited(_openPostComposer());
      return;
    }
    setState(() {
      _selectedIndex = index;
      _webExtraDestination = null;
    });
  }

  // ------------------------------------------------------------- website

  static int? _tabIndexOf(WebDestination destination) => switch (destination) {
        WebDestination.home => 0,
        WebDestination.storeLink => 1,
        WebDestination.calendar => 3,
        WebDestination.account => 5,
        WebDestination.posts || WebDestination.channels => null,
      };

  static WebDestination _destinationOfTab(int index) => switch (index) {
        1 => WebDestination.storeLink,
        3 => WebDestination.calendar,
        5 => WebDestination.account,
        _ => WebDestination.home,
      };

  bool get _isWideWebShell =>
      PostDeeLayout.isWideWeb(MediaQuery.sizeOf(context).width);

  /// The destination on screen: one of the phone's tabs, or on a wide window
  /// Posts or Channels.
  WebDestination get _webDestination {
    final extra = _webExtraDestination;
    if (extra != null && _isWideWebShell) return extra;
    return _destinationOfTab(_selectedIndex);
  }

  /// Shows [destination]. Pages pushed beside the sidebar close first; a page
  /// that asks before leaving (the create-post page with a clip or caption)
  /// asks, and the switch happens once it has closed.
  void _openWebDestination(WebDestination destination) {
    if (!mounted) return;
    final content = _webContentKey.currentState;
    if (content != null &&
        !content.popUntil(null,
            then: () => _openWebDestination(destination))) {
      return;
    }
    final index = _tabIndexOf(destination);
    if (index == null && !_isWideWebShell) {
      // A narrow window has no sidebar row for these; open them as the phone
      // does.
      if (destination == WebDestination.channels) {
        unawaited(_openHomeConnections());
      } else {
        unawaited(_pageNavigator.push<void>(MaterialPageRoute<void>(
          builder: (_) => PostsScreen(onPostAgain: _postAgain),
        )));
      }
      return;
    }
    if (destination != _webDestination) PostDeeHaptics.selection(context);
    setState(() {
      if (index != null) _selectedIndex = index;
      _webExtraDestination = index == null ? destination : null;
    });
  }

  /// The sidebar's create button. With the create-post page already open it
  /// comes back to the front; otherwise pages beside the sidebar close (as a
  /// destination switch does) and a new one opens.
  void _openWebCreate() {
    if (!mounted) return;
    PostDeeHaptics.primary(context);
    final content = _webContentKey.currentState;
    final composer = _composerRoute;
    if (composer != null && composer.isActive) {
      content?.popUntil(composer);
      return;
    }
    if (content != null && !content.popUntil(null, then: _openWebCreate)) {
      return;
    }
    unawaited(_openPostComposer());
  }

  Future<void> _openWebComposerFromPage({
    DateTime? date,
    int? accountSet,
    String? caption,
    Set<String> platformApiValues = const {},
    PlatformPublishSettings? platformSettings,
  }) =>
      _openPostComposer(
        initialScheduleDate: date,
        initialAccountSet: accountSet,
        initialCaption: caption,
        initialPlatformApiValues: platformApiValues,
        initialPlatformSettings: platformSettings,
      );

  Future<T?> _pushWebPage<T extends Object?>(Route<T> route) =>
      _pageNavigator.push<T>(route);

  /// The website's subscription loader: the shell's own (or the API's, as
  /// the phone screens fall back to), remembering the answer for the
  /// sidebar's plan line.
  Future<SubscriptionStatusResult> _loadWebSubscription() async {
    final owner = _authController.session.stableUserId;
    _webSubscriptionRequestedFor = owner;
    final loader =
        widget.loadSubscription ?? PostDeeApiClient().loadCurrentSubscription;
    final result = await loader();
    if (mounted &&
        owner != null &&
        owner == _authController.session.stableUserId &&
        _authController.session.isSignedIn) {
      _rememberWebSubscription(owner, result);
    }
    return result;
  }

  void _rememberWebSubscription(String owner, SubscriptionStatusResult result) {
    void apply() {
      if (!mounted || owner != _authController.session.stableUserId) return;
      setState(() => _webSubscription = (owner, result));
    }

    // A loader can answer while a frame is being built; the sidebar then
    // updates on the next one.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  Future<void> _refreshWebSubscription() async {
    try {
      await _loadWebSubscription();
    } catch (_) {
      // The sidebar keeps its last line; the screens show their own errors.
    }
  }

  /// The sidebar shows the plan from the first frame of a wide window, even
  /// when Home and Account already loaded theirs while the window was narrow.
  void _ensureWebSubscription() {
    if (_webSubscriptionCheckScheduled) return;
    _webSubscriptionCheckScheduled = true;
    // After the frame, so Home's own first read (through the same loader)
    // counts and the plan is not asked for twice.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _webSubscriptionCheckScheduled = false;
      final owner = _authController.session.stableUserId;
      if (!mounted ||
          owner == null ||
          !_authController.session.isSignedIn ||
          _webSubscription?.$1 == owner ||
          _webSubscriptionRequestedFor == owner) {
        return;
      }
      unawaited(_refreshWebSubscription());
    });
  }

  SubscriptionStatusResult? get _currentWebSubscription {
    final known = _webSubscription;
    return known != null && known.$1 == _authController.session.stableUserId
        ? known.$2
        : null;
  }

  Future<List<PublishDraft>> _loadHomeDrafts() async {
    final owner = _authController.session.stableUserId;
    if (owner == null || !_authController.session.isSignedIn) return const [];
    final store =
        widget.uploaderDraftStore ?? await createPublishDraftStoreForSession();
    if (!mounted || owner != _authController.session.stableUserId) {
      return const [];
    }
    if (store == null) throw StateError('Draft store is unavailable.');
    var drafts = await store.listDrafts();
    if (!mounted || owner != _authController.session.stableUserId) {
      return const [];
    }
    var groups = const <ClipGroupDraft>[];
    if (store is ClipGroupDraftStore) {
      groups = await (store as ClipGroupDraftStore).listClipGroups();
      drafts = projectClipGroupDrafts(drafts, groups);
    }
    if (!mounted || owner != _authController.session.stableUserId) {
      return const [];
    }
    // Home asks for the records right after the drafts; hand over this read.
    _homeClipGroupsRead = (owner, groups);
    return drafts.where((draft) => draft.ownerUserId == owner).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  /// Clip-set records from the drafts read [_loadHomeDrafts] just made,
  /// consumed once so a later call reads the store again.
  (String, List<ClipGroupDraft>)? _homeClipGroupsRead;

  /// Home names a clip set by its record (shared caption, latest save time),
  /// the same way the composer's drafts sheet does.
  Future<List<ClipGroupDraft>> _loadHomeClipGroups() async {
    final owner = _authController.session.stableUserId;
    final handedOver = _homeClipGroupsRead;
    _homeClipGroupsRead = null;
    if (owner == null || !_authController.session.isSignedIn) return const [];
    List<ClipGroupDraft> groups;
    if (handedOver != null && handedOver.$1 == owner) {
      groups = handedOver.$2;
    } else {
      final store = widget.uploaderDraftStore ??
          await createPublishDraftStoreForSession();
      if (!mounted || owner != _authController.session.stableUserId) {
        return const [];
      }
      if (store == null) throw StateError('Draft store is unavailable.');
      if (store is! ClipGroupDraftStore) return const [];
      groups = await (store as ClipGroupDraftStore).listClipGroups();
    }
    if (!mounted || owner != _authController.session.stableUserId) {
      return const [];
    }
    return groups.where((group) => group.ownerUserId == owner).toList();
  }

  Future<List<PostSummaryResult>> _loadHomeScheduledPosts() async {
    final owner = _authController.session.stableUserId;
    if (owner == null || !_authController.session.isSignedIn) return const [];
    final posts = await widget.loadScheduledPosts!();
    if (!mounted || owner != _authController.session.stableUserId) {
      return const [];
    }
    return posts
        .where((post) => post.userId == null || post.userId == owner)
        .map((post) => PostSummaryResult(
              id: post.id,
              caption: post.caption,
              videoS3Key: post.videoS3Key,
              platforms: post.platforms,
              status: post.status,
              createdAt: post.createdAt,
              scheduledAt: post.scheduledAt,
              publishedAt: post.publishedAt,
              platformResults: post.platformResults,
              changeRules: post.changeRules,
            ))
        .toList();
  }

  Future<void> _resumeHomeDraft(PublishDraft draft) async {
    if (!mounted ||
        !_authController.session.isSignedIn ||
        draft.ownerUserId != _authController.session.stableUserId) {
      return;
    }
    await _openPostComposer(initialDraftId: draft.id);
  }

  // Same verification the Account tab opens, reachable from the composer's
  // posting checklist. Credentials update only for the account that began it.
  Future<void> _verifyPhoneFromComposer(BuildContext context) async {
    final sessions = PostDeeAuthSessionStore.instance;
    final binding = sessions.captureSession();
    bool sameAccount(AuthSession verified) =>
        binding.isCurrent &&
        verified.stableUserId == sessions.session.stableUserId;
    final session = await Navigator.of(context).push<AuthSession>(
      MaterialPageRoute<AuthSession>(
        builder: (_) => PhoneVerificationScreen(
          runNativeAuthOperation: _authController.runBoundNativeAuthOperation,
          onVerified: (verified) {
            if (sameAccount(verified)) sessions.updateCredentials(verified);
          },
        ),
      ),
    );
    if (session != null && sameAccount(session)) {
      sessions.updateCredentials(session);
    }
  }

  Future<void> _openHomeConnections() async {
    if (!mounted ||
        _isHomeConnectionsOpen ||
        _composerRoute != null ||
        !_authController.session.isSignedIn) {
      return;
    }
    // The wide website has a Channels page of its own; every way into
    // Connect channels (Home's Manage, a notification) opens it.
    if (_isWideWebShell) {
      _openWebDestination(WebDestination.channels);
      return;
    }
    final route = MaterialPageRoute<void>(
      builder: (_) => const ConnectionsScreen(),
    );
    setState(() {
      _isHomeConnectionsOpen = true;
      _homeConnectionsRoute = route;
    });
    try {
      await _pageNavigator.push<void>(route);
    } finally {
      if (identical(_homeConnectionsRoute, route)) _homeConnectionsRoute = null;
      if (mounted) setState(() => _isHomeConnectionsOpen = false);
    }
  }

  // On the website the sidebar can close Connect channels just before the
  // create button opens the composer; the route itself is current then,
  // while `_isHomeConnectionsOpen` is cleared a moment later.
  bool get _homeConnectionsCoverHome => PostDeeLayout.isWeb
      ? _homeConnectionsRoute?.isActive ?? false
      : _isHomeConnectionsOpen;

  Future<void> _postAgain(PostAgainRequest request) async {
    if (!request.session.isCurrent ||
        request.session.userId != _authController.session.stableUserId) {
      return;
    }
    await _openPostComposer(
      initialCaption: request.caption,
      initialPlatformApiValues: request.platformApiValues,
      initialPlatformSettings: request.platformSettings);
  }

  Future<void> _openPostComposer(
      {String? initialDraftId,
      DateTime? initialScheduleDate,
      int? initialAccountSet,
      String? initialCaption,
      Set<String> initialPlatformApiValues = const {},
      PlatformPublishSettings? initialPlatformSettings}) async {
    // Every way into the composer (create buttons, Calendar, resume draft,
    // post again) comes through here, so the web build stops them once.
    if (!PostDeeLayout.canCreatePosts) {
      await _showWebCreateUnavailable();
      return;
    }
    if (!mounted ||
        _composerRoute != null ||
        _homeConnectionsCoverHome ||
        !_authController.session.isSignedIn) {
      return;
    }
    if (PostDeeLayout.isWeb) {
      // The website keeps no drafts, so a draft asked for from Home opens an
      // empty page.
      await _openWebComposer(
        initialScheduleDate: initialScheduleDate,
        initialAccountSet: initialAccountSet,
        initialCaption: initialCaption,
        initialPlatformApiValues: initialPlatformApiValues,
        initialPlatformSettings: initialPlatformSettings,
      );
      return;
    }

    late final MaterialPageRoute<void> route;
    route = MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/create-post'),
      builder: (context) => DecoratedBox(
        decoration: AppTheme.screenBackground,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: UploaderScreen(
              fullScreen: true,
              draftStore: widget.uploaderDraftStore,
              initialDraftId: initialDraftId,
              initialScheduleDate: initialScheduleDate,
              initialAccountSet: initialAccountSet,
              initialCaption: initialCaption,
              initialPlatformApiValues: initialPlatformApiValues,
              initialPlatformSettings: initialPlatformSettings,
              loadSubscription: widget.loadSubscription,
              pickVideo: widget.pickVideo,
              enableClipEditor: widget.enableClipEditor,
              createUpload: widget.createUpload,
              uploadVideoFile: widget.uploadVideoFile,
              prepareTikTokVideo: widget.prepareTikTokVideo,
              createPost: widget.createPost,
              checkPublishingReadiness: widget.checkPublishingReadiness,
              loadSocialConnections: widget.loadSocialConnections,
              loadSocialPublishingReadiness: widget.loadSocialPublishingReadiness,
              probePublishMedia: widget.probePublishMedia,
              onScheduledPostCreated: (post) {
                if (_composerBelongsToCurrentOwner(route)) {
                  _handleScheduledPostCreated(post);
                }
              },
              onPostAccepted: (_) {
                if (_composerBelongsToCurrentOwner(route)) {
                  unawaited(_requestPostResultNotifications());
                }
              },
              onPublishFinished: () => _finishPostComposer(route, 0),
              verifyPhone: _verifyPhoneFromComposer,
            ),
          ),
        ),
      ),
    );
    setState(() {
      _composerRoute = route;
      _composerOwnerUserId = _authController.session.stableUserId;
    });
    try {
      await Navigator.of(context).push<void>(route);
    } finally {
      if (mounted && identical(_composerRoute, route)) {
        setState(() {
          _composerRoute = null;
          _composerOwnerUserId = null;
        });
      }
    }
  }

  /// The website's create-post page, framed wider than other pushed pages.
  /// It pops `true` once the server accepted a post: Calendar reloads, and
  /// Home reloads as it becomes the active tab again, as after the phone's
  /// composer finishes.
  Future<void> _openWebComposer({
    DateTime? initialScheduleDate,
    int? initialAccountSet,
    String? initialCaption,
    Set<String> initialPlatformApiValues = const {},
    PlatformPublishSettings? initialPlatformSettings,
  }) async {
    var openCalendar = false;
    final owner = _authController.session.stableUserId;
    final route = MaterialPageRoute<bool>(
      settings: const RouteSettings(name: PostDeeLayout.webComposerRouteName),
      builder: (context) => DecoratedBox(
        decoration: AppTheme.screenBackground,
        child: WebComposerScreen(
          gateway: ApiWebComposerGateway(
            loadConnections: widget.loadSocialConnections,
            loadSubscription: widget.loadSubscription,
            createUpload: widget.createUpload,
            createPost: widget.createPost,
          ),
          initialScheduleDate: initialScheduleDate,
          initialAccountSet: initialAccountSet,
          initialCaption: initialCaption,
          initialPlatformApiValues: initialPlatformApiValues,
          initialPlatformSettings: initialPlatformSettings,
          onOpenCalendar: () => openCalendar = true,
        ),
      ),
    );
    setState(() {
      _composerRoute = route;
      _composerOwnerUserId = owner;
    });
    bool? posted;
    try {
      posted = await _pageNavigator.push<bool>(route);
    } finally {
      if (mounted && identical(_composerRoute, route)) {
        setState(() {
          _composerRoute = null;
          _composerOwnerUserId = null;
        });
      }
    }
    // An account change closes the page without a result.
    if (posted != true ||
        !mounted ||
        !_authController.session.isSignedIn ||
        owner != _authController.session.stableUserId) {
      return;
    }
    setState(() => _calendarRefreshToken += 1);
    // Pages the composer was opened over (Post details for "post again")
    // close too, so the seller lands on the destination, not an old result.
    _openWebDestination(
        openCalendar ? WebDestination.calendar : WebDestination.home);
  }

  Future<void> _showWebCreateUnavailable() async {
    if (!mounted || _isWebCreateNoticeOpen) return;
    _isWebCreateNoticeOpen = true;
    try {
      await showPostDeeStatusSheet(
        context,
        data: PostDeeStatusSheetData(
          icon: Icons.smartphone_rounded,
          iconColor: AppTheme.accentCyanInk,
          iconTint: AppTheme.mint,
          title: postDeeText(context, 'สร้างโพสต์บนเว็บยังไม่เปิดใช้',
              'Creating posts on the web is not available yet'),
          body: keepWordsTogether(postDeeText(
              context,
              'ตอนนี้สร้างและตั้งเวลาโพสต์ได้ในแอปมือถือ ส่วนโพสต์และช่องทางของคุณดูได้จากเว็บนี้',
              'For now, create and schedule posts in the mobile app. You can view your posts and channels on this website.')),
          primaryLabel: postDeeText(context, 'ตกลง', 'OK'),
          secondaryLabel: null,
        ),
      );
    } finally {
      _isWebCreateNoticeOpen = false;
    }
  }

  void _finishPostComposer(MaterialPageRoute<void> route, int targetIndex) {
    if (!route.isCurrent || !_composerBelongsToCurrentOwner(route)) {
      return;
    }
    // A new attempt can start above an old failed detail or notifications.
    // Finish returns to the shell, so that old result cannot look like the
    // outcome of the new attempt. Ordinary Cancel still pops only the composer.
    route.navigator?.popUntil((candidate) => candidate.isFirst);
    _selectTab(targetIndex);
  }

  bool _composerBelongsToCurrentOwner(MaterialPageRoute<void> route) =>
      mounted &&
      identical(_composerRoute, route) &&
      route.isActive &&
      _authController.session.isSignedIn &&
      _authController.session.stableUserId == _composerOwnerUserId;

  void _handleComposerOwnerChanged() {
    final owner = _authController.session.isSignedIn
        ? _authController.session.stableUserId
        : null;
    if (owner != _notificationOwnerUserId) {
      _notificationOwnerUserId = owner;
      PostDeeNotificationCenter.instance.clear();
      Navigator.of(context).popUntil((route) => route.isFirst);
      // The website's pages beside the sidebar belong to the old account too.
      _webContentKey.currentState?.closeAllPages();
      _webExtraDestination = null;
      _notificationRoutes.clear();
      _notificationsListRoute = null;
    }
    final route = _composerRoute;
    if (route == null ||
        (_authController.session.isSignedIn &&
            _authController.session.stableUserId == _composerOwnerUserId)) {
      return;
    }
    final navigator = route.navigator;
    if (navigator == null || !route.isActive) return;
    navigator.popUntil(
        (candidate) => identical(candidate, route) || candidate.isFirst);
    if (route.isCurrent) navigator.pop();
  }

  void _handleScheduledPostCreated(QueuedPostResult _) {
    setState(() {
      _calendarRefreshToken += 1;
      _selectedIndex = 3;
    });
  }

  Future<void> _openCalendarPostDetail(CalendarPostResult post) =>
      _openPostDetail(post);

  /// Post details for [post]; true when the post changed, after which
  /// Calendar reloads.
  Future<bool> _openPostDetail(PostSummaryResult post) async {
    final changed = await _pageNavigator.push<bool>(
      MaterialPageRoute<bool>(
        builder: (context) => PostDetailScreen(
          post: post,
          onPostAgain: _postAgain,
        ),
      ),
    );

    if (changed == true && mounted) {
      setState(() => _calendarRefreshToken += 1);
    }
    return changed == true;
  }

  Future<void> _handleDeleteAccount() async {
    if (_isDeletingAccount) {
      return;
    }

    String deletionText(String thai, String english) =>
        postDeeText(context, thai, english);

    String deletionError(Object error) {
      final language = postDeeLanguageCode(context);
      final fallback = deletionText('ลบบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not delete your account. Please try again.');
      // Unknown server/revocation text is never customer copy.
      final safeError = error is ApiException
          ? ApiException(fallback, code: error.code, statusCode: error.statusCode)
          : error;
      return ensureNoticeLanguage(
          apiErrorMessage(safeError, languageCode: language, fallbackMessage: fallback),
          language, 'ลบบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not delete your account. Please try again.');
    }

    setState(() => _isDeletingAccount = true);
    // Permanently deletes the account via DELETE /account, then signs out so the
    // user lands back on the login gate. Only sign out after the delete succeeds.
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final deletionSession = PostDeeAuthSessionStore.instance.captureSession();
    final addonPendingStore = SharedPreferencesAddonPendingStore();
    final apiClient = PostDeeApiClient(sessionBinding: deletionSession);
    final capturedOwnerUserId = _authController.session.stableUserId;
    final deleteAccount = widget.deleteAccount ?? apiClient.deleteAccount;
    final checkAccountDeletionReady = widget.checkAccountDeletionReady ??
        (widget.deleteAccount == null
            ? apiClient.checkAccountDeletionReady
            : () async => false);
    var localDraftCleanupFailed = false;
    final localDraftDeleterFuture = widget.deleteLocalPublishDrafts != null
        ? Future<AccountLocalPublishDraftDeleter?>.value(
            widget.deleteLocalPublishDrafts,
          )
        : (widget.loadLocalPublishDraftDeleter ??
            () async {
              final store = await createPublishDraftStoreForSession();
              return store?.deleteAllDrafts;
            })();
    // From the confirm to the result: a progress dialog that cannot be closed,
    // and the screen stays on so the phone does not pause the app meanwhile.
    final screenAwake = PostDeeScreenAwake.hold();
    final progress = _showAccountDeletionProgress(navigator);
    // A deadline after DELETE /account was sent does not mean it failed: the
    // server may still be finishing. Earlier steps change nothing.
    var deleteRequestSent = false;
    String? deletionTimeoutMessage(Object error) {
      final timedOut = error is TimeoutException ||
          (error is ApiException &&
              (error.code == apiRequestTimeoutCode || error.statusCode == 408));
      if (!deleteRequestSent || !timedOut) return null;
      return deletionText(
          'ระบบอาจยังลบบัญชีอยู่ กรุณารอสักครู่ แล้วกดลบบัญชีอีกครั้งเพื่อตรวจสอบ',
          'Your account may still be being deleted. Please wait a minute, then tap Delete account again to check.');
    }

    try {
      final identityAlreadyDeleted = await checkAccountDeletionReady();
      deletionSession.ensureCurrent();
      if (!identityAlreadyDeleted) {
        await _authController.runBoundNativeAuthOperation(sessionBinding: deletionSession,
          operation: _accountAccessRevoker.revokeBeforeAccountDeletion);
      }
      deletionSession.ensureCurrent();
      deleteRequestSent = true;
      await deleteAccount();
      deletionSession.ensureCurrent();
      try {
        final deleteLocalPublishDrafts = await localDraftDeleterFuture;
        deletionSession.ensureCurrent();
        await deleteLocalPublishDrafts?.call();
      } catch (_) {
        // The server account is already deleted. Continue signing out, but
        // tell the user how to remove any local files the OS would not delete.
        localDraftCleanupFailed = true;
      }

      if (capturedOwnerUserId != null) {
        try {
          await addonPendingStore.clearForDeletedAccount();
        } catch (_) {
          localDraftCleanupFailed = true;
        }
        try {
          await clearLinkInBioDraftForUser(capturedOwnerUserId);
        } catch (_) {
          localDraftCleanupFailed = true;
        }
        try {
          await const SharedPreferencesCaptionWritingStyleStore()
              .clearForDeletedAccount(capturedOwnerUserId);
        } catch (_) {
          localDraftCleanupFailed = true;
        }
        try {
          await const SharedPreferencesCaptionTierStore()
              .clearForDeletedAccount(capturedOwnerUserId);
        } catch (_) {
          localDraftCleanupFailed = true;
        }
        try {
          await const SharedPreferencesCaptionSettingsGuideStore()
              .clearForDeletedAccount(capturedOwnerUserId);
        } catch (_) {
          // Only a "guide seen" mark; nothing for the seller to remove.
        }
        try {
          await const SharedPreferencesPlatformPublishDefaultsStore()
              .clearForDeletedAccount(capturedOwnerUserId);
        } catch (_) {
          localDraftCleanupFailed = true;
        }
        try {
          await PostThumbnailStore.instance
              .clearForDeletedAccount(capturedOwnerUserId);
        } catch (_) {
          localDraftCleanupFailed = true;
        }
        final ageConfirmationGate = widget.ageConfirmationGate;
        if (ageConfirmationGate != null) {
          try {
            await ageConfirmationGate
                .clearForDeletedAccount(capturedOwnerUserId);
          } catch (_) {
            localDraftCleanupFailed = true;
          }
        }
      }

      if (!mounted || !deletionSession.isCurrent) {
        return;
      }

      navigator.popUntil((route) => route.isFirst);
      _webContentKey.currentState?.closeAllPages();
      AuthSessionBinding? signedOutSession;
      try {
        final signOut = _authController.signOut(sessionBinding: deletionSession);
        signedOutSession = PostDeeAuthSessionStore.instance.captureSession();
        await signOut;
      } catch (_) {
        // The controller always clears the local session in a finally block.
      }
      if (!mounted || signedOutSession?.isCurrent != true) {
        return;
      }
      // The auth change swaps the signed-in Scaffold for the login Scaffold.
      // Wait until that frame is mounted so the success toast attaches to the
      // screen the user actually lands on instead of the Scaffold being removed.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || signedOutSession?.isCurrent != true) {
        return;
      }
      showPostDeeUndoToast(
        context,
        message: localDraftCleanupFailed
            ? deletionText(
                'ลบบัญชีแล้ว แต่ยังมีข้อมูลค้างในเครื่อง ให้ลบแอปออกจากเครื่องเพื่อล้างข้อมูลที่เหลือ',
                'Account deleted, but some data is still on this phone. Uninstall the app to remove it.',
              )
            : deletionText('ลบบัญชีและออกจากระบบแล้ว',
                'Account deleted and signed out'),
      );
    } on AuthSessionChangedException {
      // A late deletion result must not sign out or navigate a later account.
    } on AccountAccessRevocationException catch (error) {
      _closeAccountDeletionProgress(progress);
      if (!deletionSession.isCurrent || !mounted) return;
      final message = switch (error.message) {
        'Apple ไม่ส่งรหัสยืนยัน กรุณาลองลบบัญชีอีกครั้ง' => deletionText(
            'ยืนยันกับ Apple ไม่สำเร็จ กรุณาลองลบบัญชีอีกครั้ง',
            'Could not confirm with Apple. Please try deleting your account again.',
          ),
        'ถอนสิทธิ์ Sign in with Apple ไม่สำเร็จ บัญชียังไม่ถูกลบ กรุณาลองใหม่' =>
          deletionText(
            error.message,
            'Could not revoke Sign in with Apple access. Your account has not been deleted. Please try again.',
          ),
        _ => deletionError(error),
      };
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } on ApiException catch (error) {
      _closeAccountDeletionProgress(progress);
      if (!deletionSession.isCurrent || !mounted) return;
      final message = deletionTimeoutMessage(error) ?? switch (error.code) {
        'ACCOUNT_DELETION_UNAVAILABLE' => deletionText(
            'ระบบลบบัญชียังไม่พร้อม กรุณาลองใหม่ภายหลัง',
            'Account deletion is unavailable. Please try again later.',
          ),
        'ACCOUNT_MEDIA_CLEANUP_UNAVAILABLE' => deletionText(
            'ระบบลบวิดีโอยังไม่พร้อม กรุณาลองใหม่ภายหลัง',
            'Video deletion is unavailable. Please try again later.',
          ),
        'ACCOUNT_MEDIA_CLEANUP_FAILED' => deletionText(
            'ลบวิดีโอยังไม่สำเร็จ บัญชีของคุณยังอยู่ กรุณาลองใหม่',
            'Could not delete your videos. Your account still exists. Please try again.',
          ),
        'ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE' => deletionText(
            'ตอนนี้ยังตัดการเชื่อมต่อช่องทางไม่ได้ กรุณาลองใหม่ภายหลัง',
            'Channel disconnection is unavailable. Please try again later.',
          ),
        'ACCOUNT_SOCIAL_CLEANUP_FAILED' => deletionText(
            'ตัดการเชื่อมต่อช่องทางยังไม่ครบ บัญชียังไม่ถูกลบ กรุณาลองใหม่',
            'Could not disconnect all channels. Your account has not been deleted. Please try again.',
          ),
        'ACCOUNT_IDENTITY_DELETE_FAILED' => deletionText(
            'ลบข้อมูลแล้ว แต่ยังลบการเข้าสู่ระบบไม่สำเร็จ กรุณากดลบบัญชีอีกครั้ง',
            'Your data was deleted, but your sign-in could not be removed. Please tap Delete account again.',
          ),
        'ACCOUNT_REAUTHENTICATION_REQUIRED' => deletionText(
            'เพื่อความปลอดภัย ต้องเข้าสู่ระบบใหม่ก่อนลบบัญชี: ออกจากระบบ เข้าใหม่ แล้วกดลบบัญชีภายใน 5 นาที',
            'For your safety, sign in again before deleting: sign out, sign in, then tap Delete account within 5 minutes.',
          ),
        _ => deletionError(error),
      };
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      _closeAccountDeletionProgress(progress);
      if (!deletionSession.isCurrent || !mounted) return;
      messenger.showSnackBar(
        SnackBar(
            content: Text(
                deletionTimeoutMessage(error) ?? deletionError(error))),
      );
    } finally {
      _closeAccountDeletionProgress(progress);
      screenAwake.release();
      if (mounted) {
        setState(() => _isDeletingAccount = false);
      }
    }
  }

  DialogRoute<void> _showAccountDeletionProgress(NavigatorState navigator) {
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      settings: const RouteSettings(name: '/account-deletion-progress'),
      builder: (_) => const PopScope(
        canPop: false,
        child: _AccountDeletionProgressDialog(),
      ),
    );
    unawaited(navigator.push(route));
    return route;
  }

  // Safe to call more than once and after the route already left (a finished
  // deletion pops every route; an account change pops them as well).
  void _closeAccountDeletionProgress(DialogRoute<void> route) {
    void remove() {
      final navigator = route.navigator;
      if (navigator != null && navigator.mounted && route.isActive) {
        navigator.removeRoute(route);
      }
    }

    final phase = WidgetsBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.transientCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => remove());
    } else {
      remove();
    }
  }

  Future<void> _loadOnboardingSeen() async {
    final seen = await _onboardingStore.loadSeen();
    if (!mounted) return;
    setState(() => _showOnboarding = !seen);
  }

  bool _isCurrentAgeCheck(String owner, AuthSessionBinding session) =>
      mounted &&
      identical(_ageSession, session) &&
      session.isCurrent &&
      _authController.session.isSignedIn &&
      _authController.session.stableUserId == owner;

  void _startAgeCheck(AgeConfirmationGate gate, String owner) {
    final session = PostDeeAuthSessionStore.instance.captureSession();
    _ageOwnerUserId = owner;
    _ageSession = session;
    _isSigningOutUnderAge = false;
    if (gate.isKnownConfirmed(owner)) {
      _ageDecision = AgeConfirmationDecision.confirmed;
      unawaited(gate.syncPending(owner, session));
      return;
    }
    _ageDecision = null;
    unawaited(gate.decide(owner, session).then(
      (decision) {
        if (!_isCurrentAgeCheck(owner, session)) return;
        setState(() => _ageDecision = decision);
      },
      onError: (Object _) {
        if (!_isCurrentAgeCheck(owner, session)) return;
        setState(() => _ageDecision = AgeConfirmationDecision.required);
      },
    ));
  }

  /// Returns the age screen or its loading look while the current account
  /// still has to confirm, or null when it may continue.
  Widget? _buildAgeConfirmation() {
    final gate = widget.ageConfirmationGate;
    final owner = _authController.session.stableUserId;
    // Without a stable account id there is nothing to bind a confirmation to;
    // real sign-in always provides one.
    if (gate == null || owner == null) return null;
    final session = _ageSession;
    if (owner != _ageOwnerUserId || session == null || !session.isCurrent) {
      _startAgeCheck(gate, owner);
    }
    return switch (_ageDecision) {
      AgeConfirmationDecision.confirmed => null,
      null => const PostDeeSplashScreen(
          key: ValueKey('age-confirmation-loading')),
      AgeConfirmationDecision.required => AgeConfirmationScreen(
          onConfirmed: () => _confirmAge(gate, owner),
          onUnderAge: () => _signOutUnderAge(owner),
          onLocaleChanged: widget.languageController.setLocale,
        ),
    };
  }

  void _confirmAge(AgeConfirmationGate gate, String owner) {
    final session = _ageSession;
    if (session == null || !_isCurrentAgeCheck(owner, session)) return;
    // Let the member through now; saving and sending continue in the
    // background and never bring this screen back.
    setState(() => _ageDecision = AgeConfirmationDecision.confirmed);
    unawaited(gate.confirm(owner, session).catchError((Object _) {}));
  }

  void _signOutUnderAge(String owner) {
    final session = _ageSession;
    if (_isSigningOutUnderAge ||
        session == null ||
        !_isCurrentAgeCheck(owner, session)) {
      return;
    }
    _isSigningOutUnderAge = true;
    unawaited(_authController
        .signOut(sessionBinding: session)
        .catchError((Object _) {}));
  }

  void _finishOnboarding() {
    unawaited(_onboardingStore.markSeen());
    setState(() => _showOnboarding = false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _authController,
      builder: (context, _) {
        if (!_authController.session.isSignedIn) {
          // A wide browser window gets the split sign-in page; the narrow
          // one keeps the phone column.
          if (PostDeeLayout.isWideWeb(MediaQuery.sizeOf(context).width)) {
            return _LoginGate(controller: _authController, webSplit: true);
          }
          return _framePreShell(_LoginGate(controller: _authController));
        }

        final ageConfirmation = _buildAgeConfirmation();
        if (ageConfirmation != null) return _framePreShell(ageConfirmation);

        if (_showOnboarding == true) {
          return _framePreShell(OnboardingFlow(
              onFinished: _finishOnboarding,
              onLocaleChanged: widget.languageController.setLocale));
        }

        return _buildMainShell(context);
      },
    );
  }

  /// On the web the sign-in, age and onboarding screens keep a phone-sized
  /// column instead of stretching across a desktop window.
  Widget _framePreShell(Widget screen) {
    if (!PostDeeLayout.isWeb) return screen;
    return PostDeeWebFrame(
      key: const ValueKey('web-pre-shell-frame'),
      maxWidth: PostDeeLayout.webPreShellMaxWidth,
      decoration: AppTheme.screenBackground,
      child: screen,
    );
  }

  Widget _buildTabs() => PostDeeFadeThrough(
        index: _selectedIndex,
        fadeKey: const ValueKey('postdee-tab-fade'),
        child: IndexedStack(
          index: _selectedIndex,
          children: _buildScreens(),
        ),
      );

  Widget _buildMainShell(BuildContext context) {
    if (!PostDeeLayout.isWeb) return _buildMobileShell(context, _buildTabs());
    final wide = _isWideWebShell;
    if (wide) _ensureWebSubscription();
    // One content navigator in both layouts, so pages pushed in one survive
    // a window resize into the other.
    final content = PostDeeWebContentNavigator(
      key: _webContentKey,
      root: _buildWebContentRoot,
    );
    return _buildWebShellScope(
      wide: wide,
      child: wide ? _buildWideWebShell(context, content) : content,
    );
  }

  /// The content navigator's first page: the destinations beside the
  /// sidebar on a wide window, the phone's bottom-nav shell on a narrow one.
  Widget _buildWebContentRoot(BuildContext context) {
    if (!WebShellScope.of(context).wide) {
      return _buildMobileShell(
        context,
        PostDeeNavClearanceScope(hasFloatingNav: true, child: _buildTabs()),
      );
    }
    final index = _webStackIndex(_webDestination);
    return PostDeeNavClearanceScope(
      hasFloatingNav: false,
      child: PostDeeFadeThrough(
        index: index,
        fadeKey: const ValueKey('postdee-tab-fade'),
        child: IndexedStack(
          key: const ValueKey('web-destinations'),
          index: index,
          // The phone's tab indices, with the two unused slots (the create
          // button and retired analytics) holding the website's extras.
          children: const [
            WebHomePage(),
            WebStoreLinkPage(),
            WebPostsPage(),
            WebCalendarPage(),
            WebChannelsPage(),
            WebAccountPage(),
          ],
        ),
      ),
    );
  }

  static int _webStackIndex(WebDestination destination) =>
      _tabIndexOf(destination) ??
      (destination == WebDestination.posts ? 2 : 4);

  Widget _buildWebShellScope({required bool wide, required Widget child}) {
    final session = _authController.session;
    return WebShellScope(
      destination: _webDestination,
      wide: wide,
      ownerUserId: session.stableUserId,
      displayName: session.displayName,
      email: session.email,
      subscription: _currentWebSubscription,
      calendarRefreshToken: _calendarRefreshToken,
      linkSessionGeneration: _linkSessionGeneration,
      composerOpen: _composerRoute != null,
      connectionsOpen: _isHomeConnectionsOpen,
      isDeletingAccount: _isDeletingAccount,
      languageController: widget.languageController,
      themeController:
          widget.themeController ?? PostDeeThemeController.instance,
      loadSubscription: _loadWebSubscription,
      loadRecentPosts: widget.loadRecentPosts,
      loadHomeDrafts: _loadHomeDrafts,
      loadHomeClipGroups: _loadHomeClipGroups,
      loadHomeScheduledPosts:
          widget.loadScheduledPosts == null ? null : _loadHomeScheduledPosts,
      loadScheduledPosts: widget.loadScheduledPosts,
      loadCalendarPosts: widget.loadCalendarPosts,
      loadSocialConnections: widget.loadSocialConnections,
      phoneScreenKey: _webPhoneScreenKey,
      open: _openWebDestination,
      openComposer: _openWebComposerFromPage,
      resumeDraft: _resumeHomeDraft,
      postAgain: _postAgain,
      openPostDetail: _openPostDetail,
      openPostDetailById: _openNotificationPost,
      openNotifications: _openNotifications,
      openConnections: () => unawaited(_openHomeConnections()),
      openSupportChat: () => unawaited(_openNotificationSupportChat()),
      openTemplates: _openTemplates,
      pushPage: _pushWebPage,
      refreshSubscription: _refreshWebSubscription,
      deleteAccount: _handleDeleteAccount,
      signOut: _authController.signOut,
      sendEmailVerification: _authController.supportsEmailRecovery
          ? _authController.sendEmailVerification
          : null,
      refreshEmailVerification: _authController.supportsEmailRecovery
          ? _authController.refreshEmailVerification
          : null,
      runNativePhoneAuthOperation: _authController.runBoundNativeAuthOperation,
      child: child,
    );
  }

  /// Desktop-width web: the sidebar in place of the bottom nav and the
  /// content area beside it, where destinations and pushed pages open.
  Widget _buildWideWebShell(BuildContext context, Widget content) {
    final l10n = PostDeeLocalizations.of(context);
    final session = _authController.session;
    return DecoratedBox(
      decoration: AppTheme.screenBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostDeeWebSidebar(
                selected: _webDestination,
                onDestination: _openWebDestination,
                onCreate: _openWebCreate,
                displayName: session.displayName,
                email: session.email,
                subscription: _currentWebSubscription,
                l10n: l10n,
              ),
              Expanded(
                // Pages size themselves from MediaQuery, so they are told the
                // content area's width rather than the window's.
                child: PostDeeWebFrame(
                  key: const ValueKey('web-content-area'),
                  maxWidth: double.infinity,
                  alignment: AlignmentDirectional.topStart,
                  child: content,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileShell(BuildContext context, Widget tabs) {
    final l10n = PostDeeLocalizations.of(context);

    return DecoratedBox(
      decoration: AppTheme.screenBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        // The docked nav overlays the content; tab screens reserve
        // AppTheme.navClearance at the bottom to scroll clear.
        extendBody: true,
        body: SafeArea(
          top: true,
          bottom: false,
          // The incoming tab fades in instead of cutting; tab state and
          // the bottom nav are untouched.
          child: tabs,
        ),
        bottomNavigationBar: _PostDeeBottomNav(
          currentIndex: _selectedIndex,
          onHome: () => _selectNavTab(0),
          onCalendar: () => _selectNavTab(3),
          onCreate: () => _selectNavTab(2),
          onLinkInBio: () => _selectNavTab(1),
          onProfile: () => _selectNavTab(5),
          l10n: l10n,
        ),
      ),
    );
  }
}

class _PostDeeBottomNav extends StatefulWidget {
  const _PostDeeBottomNav({
    required this.currentIndex,
    required this.onHome,
    required this.onCalendar,
    required this.onCreate,
    required this.onLinkInBio,
    required this.onProfile,
    required this.l10n,
  });

  final int currentIndex;
  final VoidCallback onHome;
  final VoidCallback onCalendar;
  final VoidCallback onCreate;
  final VoidCallback onLinkInBio;
  final VoidCallback onProfile;
  final PostDeeLocalizations l10n;

  // Includes 8 dp above the surface for the raised upload action.
  static const _height = AppTheme.navBarHeight;
  static const _iconSize = 26.0;
  static const _iconBackgroundSize = 42.0;
  static const _labelHeight = 18.0;

  int? get _selectedSlot => switch (currentIndex) {
        0 => 0,
        3 => 1,
        1 => 3,
        5 => 4,
        _ => null,
      };

  @override
  State<_PostDeeBottomNav> createState() => _PostDeeBottomNavState();
}

class _PostDeeBottomNavState extends State<_PostDeeBottomNav>
    with WidgetsBindingObserver {
  late bool _resumed;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _resumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (mounted && resumed != _resumed) {
      setState(() => _resumed = resumed);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = !_resumed ||
        !TickerMode.valuesOf(context).enabled ||
        MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        // Screens without an AppBar also inherit status-bar contrast here.
        // Transparent is stated outright: left unset, the status bar keeps
        // whatever was applied last, which on a cold start is Android's grey
        // scrim.
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            AppTheme.isLightMode ? Brightness.dark : Brightness.light,
        statusBarBrightness:
            AppTheme.isLightMode ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: AppTheme.navSurface,
        systemNavigationBarDividerColor: AppTheme.navSurface,
        systemNavigationBarIconBrightness:
            AppTheme.isLightMode ? Brightness.dark : Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: DecoratedBox(
        key: const ValueKey('postdee-reference-bottom-nav'),
        decoration: const BoxDecoration(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // A flat top hairline (no shadow) keeps white cards scrolling
            // underneath from merging with the nav. The surface reaches one
            // hairline past the left, right and bottom screen edges so the
            // border shows only along the rounded top edge.
            Positioned.fill(
              top: 8,
              left: -1,
              right: -1,
              bottom: -1,
              child: Material(
                key: const ValueKey('postdee-nav-surface'),
                color: AppTheme.navSurface,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  side: BorderSide(color: AppTheme.border),
                  borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(AppTheme.radiusLg)),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: SizedBox(
                  height: _PostDeeBottomNav._height,
                  child: Stack(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _ReferenceNavButton(
                              slot: 0,
                              reduceMotion: reduceMotion,
                              label: widget.l10n.navigationHome,
                              icon: Icons.home_outlined,
                              selected: widget.currentIndex == 0,
                              onPressed: widget.onHome,
                            ),
                          ),
                          Expanded(
                            child: _ReferenceNavButton(
                              slot: 1,
                              reduceMotion: reduceMotion,
                              label: widget.l10n.captionTab,
                              icon: Icons.calendar_today_outlined,
                              iconSize: 22,
                              selected: widget.currentIndex == 3,
                              onPressed: widget.onCalendar,
                            ),
                          ),
                          Expanded(
                            child: _ReferenceCreateNavButton(
                              reduceMotion: reduceMotion,
                              label: widget.l10n.createPostTab,
                              selected: widget.currentIndex == 2,
                              onPressed: widget.onCreate,
                            ),
                          ),
                          Expanded(
                            child: _ReferenceNavButton(
                              slot: 3,
                              reduceMotion: reduceMotion,
                              label: widget.l10n.navigationStoreLink,
                              icon: Icons.link_outlined,
                              selected: widget.currentIndex == 1,
                              onPressed: widget.onLinkInBio,
                            ),
                          ),
                          Expanded(
                            child: _ReferenceNavButton(
                              slot: 4,
                              reduceMotion: reduceMotion,
                              label: widget.l10n.navigationAccount,
                              icon: Icons.person_outline_rounded,
                              selected: widget.currentIndex == 5,
                              onPressed: widget.onProfile,
                            ),
                          ),
                        ],
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: _RunningNavDot(
                              selectedSlot: widget._selectedSlot,
                              reduceMotion: reduceMotion,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RunningNavDot extends StatefulWidget {
  const _RunningNavDot({
    required this.selectedSlot,
    required this.reduceMotion,
  });

  final int? selectedSlot;
  final bool reduceMotion;

  @override
  State<_RunningNavDot> createState() => _RunningNavDotState();
}

class _RunningNavDotState extends State<_RunningNavDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  late double _fromSlot = (widget.selectedSlot ?? 0).toDouble();
  late double _toSlot = _fromSlot;
  double _fromWidth = 4;

  double get _position =>
      _fromSlot +
      (_toSlot - _fromSlot) * Curves.easeInOutCubic.transform(_motion.value);

  double get _width {
    final progress = _motion.value;
    return progress < .5
        ? _fromWidth +
            (22 - _fromWidth) * Curves.easeOut.transform(progress * 2)
        : 22 - 18 * Curves.easeIn.transform((progress - .5) * 2);
  }

  @override
  void didUpdateWidget(_RunningNavDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedSlot == widget.selectedSlot &&
        oldWidget.reduceMotion == widget.reduceMotion) {
      return;
    }
    final target = widget.selectedSlot;
    final animate = !widget.reduceMotion &&
        target != null &&
        oldWidget.selectedSlot != null &&
        oldWidget.selectedSlot != target;
    if (animate) {
      // A second tap starts from the current position and width, not the
      // previous destination, so rapid navigation never jumps backwards.
      _fromSlot = _position;
      _fromWidth = _width;
      _toSlot = target.toDouble();
      _motion.forward(from: 0);
    } else {
      _motion.stop();
      _fromSlot = _toSlot = (target ?? _toSlot).toDouble();
      _fromWidth = 4;
      _motion.value = 1;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.selectedSlot == null) return const SizedBox.shrink();
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: _motion,
        builder: (context, _) {
          final slot = isRtl ? 4 - _position : _position;
          final center = constraints.maxWidth * (slot + .5) / 5;
          return Stack(
            children: [
              Positioned(
                left: center - _width / 2,
                // Align with the reserved 4 dp space beneath every label.
                bottom: 7,
                width: _width,
                height: 4,
                child: DecoratedBox(
                  key: const ValueKey('postdee-nav-selected-indicator'),
                  decoration: BoxDecoration(
                    color: AppTheme.navActive,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ReferenceNavButton extends StatefulWidget {
  const _ReferenceNavButton({
    required this.slot,
    required this.reduceMotion,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
    this.iconSize = _PostDeeBottomNav._iconSize,
    this.isCreateAction = false,
  });

  final int slot;
  final bool reduceMotion;
  final String label;
  final IconData icon;
  final double iconSize;
  final bool selected;
  final VoidCallback onPressed;
  final bool isCreateAction;

  @override
  State<_ReferenceNavButton> createState() => _ReferenceNavButtonState();
}

class _ReferenceNavButtonState extends State<_ReferenceNavButton>
    with TickerProviderStateMixin {
  late final AnimationController _selection = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.selected ? 1 : 0,
  );

  @override
  void initState() {
    super.initState();
    // Initialize even for the center action, which never animates it.
    // Creating a previously unused ticker during disposal is unsafe.
    // ignore: unnecessary_statements
    _selection;
  }

  @override
  void didUpdateWidget(_ReferenceNavButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduceMotion) {
      _selection.stop();
      _selection.value = widget.selected ? 1 : 0;
    } else if (!widget.isCreateAction &&
        oldWidget.selected != widget.selected) {
      _selection.animateTo(
        widget.selected ? 1 : 0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  Widget _animatedIcon() {
    return AnimatedBuilder(
      animation: _selection,
      builder: (context, _) {
        final progress = _selection.value;
        return Transform.translate(
            key: ValueKey('postdee-nav-icon-lift-${widget.slot}'),
            offset: Offset(0, -2 * progress),
            transformHitTests: false,
            child: Center(
              child: Icon(
                widget.icon,
                size: widget.iconSize,
                color: Color.lerp(
                    AppTheme.textSecondary, AppTheme.navActive, progress),
              ),
            ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.label,
      button: true,
      selected: widget.selected,
      onTap: widget.onPressed,
      child: ExcludeSemantics(
        // The whole item sinks with the shared press, the create button too.
        child: PostDeePressFeedback(
          key: ValueKey('postdee-nav-press-${widget.slot}'),
          child: Tooltip(
          message: widget.label,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: widget.onPressed,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              child: SizedBox(
                height: _PostDeeBottomNav._height,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(2, 4, 2, 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: widget.isCreateAction
                            ? Transform.translate(
                                offset: const Offset(0, -7),
                                transformHitTests: false,
                                child: Center(
                                    child: SizedBox.square(
                                      dimension:
                                          _PostDeeBottomNav._iconBackgroundSize,
                                      child: DecoratedBox(
                                        key: const ValueKey(
                                            'postdee-nav-create-surface'),
                                        decoration: const BoxDecoration(
                                          color: AppTheme.accent,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: Icon(
                                            widget.icon,
                                            color: Colors.white,
                                            size: widget.iconSize,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              )
                            : _animatedIcon(),
                      ),
                      const SizedBox(height: 1),
                      if (widget.isCreateAction)
                        const SizedBox(height: _PostDeeBottomNav._labelHeight)
                      else
                        _ReferenceNavLabel(
                            label: widget.label, selected: widget.selected),
                      const SizedBox(height: 3),
                      const SizedBox(width: 4, height: 4),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

class _ReferenceCreateNavButton extends StatelessWidget {
  const _ReferenceCreateNavButton({
    required this.reduceMotion,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final bool reduceMotion;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return _ReferenceNavButton(
      slot: 2,
      reduceMotion: reduceMotion,
      label: label,
      // Creating is the action, so the centre button shows a plus.
      icon: Icons.add_rounded,
      selected: selected,
      onPressed: onPressed,
      isCreateAction: true,
    );
  }
}

class _ReferenceNavLabel extends StatelessWidget {
  const _ReferenceNavLabel({
    required this.label,
    required this.selected,
  });

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: SizedBox(
        width: double.infinity,
        height: _PostDeeBottomNav._labelHeight,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: selected ? AppTheme.navActive : AppTheme.textSecondary,
              fontSize: AppTheme.fontCaption,
              height: 1.1,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginGate extends StatelessWidget {
  const _LoginGate({required this.controller, this.webSplit = false});

  final PostDeeAuthController controller;

  /// The wide website's sign-in: a mint panel about PostDee on the left and
  /// the same sign-in card, buttons and links on the right.
  final bool webSplit;

  @override
  Widget build(BuildContext context) {
    final l10n = PostDeeLocalizations.of(context);
    final isThai = l10n.locale.languageCode == 'th';
    // App Store guideline 4.8: an app that offers Google sign-in on iPhone
    // must offer Sign in with Apple with at least the same prominence.
    final showAppleSignIn = Theme.of(context).platform == TargetPlatform.iOS;
    final setupMessage = controller.setupMessage ?? '';
    final helperMessage = setupMessage.toLowerCase().contains('local mock auth')
        ? l10n.loginMockHelper
        : setupMessage.isNotEmpty
            ? ensureNoticeLanguage(
                localizeAuthMessage(context, setupMessage),
                l10n.locale.languageCode,
                'ยังเข้าสู่ระบบไม่ได้ กรุณาลองใหม่ภายหลัง',
                'Sign-in is not available right now. Please try again later.')
            : showAppleSignIn
                ? postDeeText(
                    context,
                    'เข้าสู่ระบบด้วย Apple, Google หรืออีเมลเพื่อเริ่มใช้งาน',
                    'Sign in with Apple, Google or email to get started.')
                : postDeeText(context, l10n.loginDefaultHelper,
                    'Sign in with Google or email to get started.');
    final appleLabel =
        postDeeText(context, 'เข้าสู่ระบบด้วย Apple', 'Sign in with Apple');
    final appleOnDark = Theme.of(context).brightness == Brightness.dark;
    final heroTitle = keepWordsTogether(postDeeText(context,
        'ลงครั้งเดียว ขายได้ทุกที่', 'Post once. Sell everywhere.'));
    final heroSubtitle = postDeeText(context,
        'โพสต์วิดีโอเดียวไป TikTok, Shorts,\nReels และ Facebook พร้อมกัน',
        'Post one video to TikTok, Shorts,\nReels and Facebook at once.');
    final requirement = postDeeText(context,
        'เชื่อมต่อบัญชีเพียงครั้งเดียว ปลอดภัย ไม่เก็บรหัสผ่านของคุณ',
        'Connect your account once. Sign in securely. PostDee does not store your password.');
    final googleLabel = isThai ? 'เข้าสู่ระบบด้วย Google' : l10n.loginButton;
    final emailLabel = postDeeText(context, 'เข้าสู่ระบบด้วยอีเมล', 'Sign in with email');

    return PostDeeSystemBars(child: Scaffold(
      body: _withWebPanel(DecoratedBox(
        decoration: AppTheme.screenBackground,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 32, 28, 40),
              child: ConstrainedBox(
                // The split page's form column; unbounded on the phone.
                constraints: BoxConstraints(
                    maxWidth: webSplit
                        ? PostDeeWebMetrics.signInFormMaxWidth
                        : double.infinity),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The split page's panel carries the brand and headline.
                  if (webSplit) ...[
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.loginTitle,
                        key: const ValueKey('web-sign-in-title'),
                        style: AppTheme.screenTitle,
                      ),
                    ),
                    const SizedBox(height: AppTheme.spaceXl),
                  ] else ...[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          key: const ValueKey('login-brand-mark-box'),
                          width: 64,
                          height: 64,
                          child: Transform.scale(
                            scale: 1.55,
                            child: Image.asset(
                              'assets/images/brand/postdee_mark.png',
                              key: const ValueKey('login-brand-mark'),
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                            ),
                          ),
                        ),
                        const SizedBox(
                          key: ValueKey('login-brand-gap'),
                          width: 4,
                        ),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'Post',
                                style: TextStyle(color: AppTheme.textPrimary),
                              ),
                              TextSpan(
                                text: 'Dee',
                                style: TextStyle(color: AppTheme.accentCyanInk),
                              ),
                            ],
                          ),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.64,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),
                  Text(
                    heroTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.25,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    heroSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: AppTheme.fontBody,
                      height: 1.55,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 38),
                  ],
                  // One flat card (hairline border, no shadow) with the
                  // security note as a plain row, per the card rules.
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppTheme.glass,
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.verified_user_outlined,
                                color: AppTheme.accentCyanInk,
                                size: 22,
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Text(
                                  requirement,
                                  style: TextStyle(
                                    fontSize: AppTheme.fontCaption,
                                    height: 1.5,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          if (showAppleSignIn) ...[
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 54),
                              child: PostDeePressFeedback(child: FilledButton(
                                key: const ValueKey('login-apple-sign-in'),
                                onPressed: controller.isSigningIn
                                    ? null
                                    : controller.signInWithApple,
                                // Apple's button styles: black on light
                                // backgrounds, white on dark ones.
                                style: FilledButton.styleFrom(
                                  backgroundColor:
                                      appleOnDark ? Colors.white : Colors.black,
                                  foregroundColor:
                                      appleOnDark ? Colors.black : Colors.white,
                                  disabledBackgroundColor: (appleOnDark
                                          ? Colors.white
                                          : Colors.black)
                                      .withValues(alpha: 0.6),
                                  disabledForegroundColor:
                                      appleOnDark ? Colors.black : Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                        AppTheme.radiusLg),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.apple, size: 24),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        appleLabel,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: AppTheme.fontBody,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )),
                            ),
                            const SizedBox(height: 11),
                          ],
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 54),
                            child: PostDeePressFeedback(child: FilledButton(
                              key: const ValueKey('login-google-sign-in'),
                              onPressed: controller.isSigningIn
                                  ? null
                                  : controller.signInWithGoogle,
                              // Google's sign-in branding rules allow the
                              // standard colour "G" only on a light, dark or
                              // neutral button. The light one (white fill,
                              // 1 px #747775 stroke, #1F1F1F text) is used in
                              // both themes, as Apple's button turns white on
                              // dark screens. Google Sans has no Thai, so the
                              // label keeps the app font.
                              style: FilledButton.styleFrom(
                                backgroundColor: _googleButtonFill,
                                foregroundColor: _googleButtonText,
                                disabledBackgroundColor: _googleButtonFill,
                                disabledForegroundColor:
                                    _googleButtonText.withValues(alpha: 0.6),
                                side: const BorderSide(
                                    color: _googleButtonStroke),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: Image.asset(
                                      'assets/images/brand/google_g_logo.png',
                                      key: const ValueKey(
                                        'google-sign-in-logo',
                                      ),
                                      fit: BoxFit.contain,
                                      filterQuality: FilterQuality.high,
                                      excludeFromSemantics: true,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      controller.isSigningIn
                                          ? l10n.signingInButton
                                          : googleLabel,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: AppTheme.fontBody,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )),
                          ),
                          const SizedBox(height: 11),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 54),
                            child: PostDeePressFeedback(child: OutlinedButton(
                              key: const ValueKey('login-email-sign-in'),
                              onPressed: controller.isSigningIn
                                  ? null
                                  : () => showDialog<void>(
                                        context: context,
                                        builder: (context) =>
                                            _EmailSignInDialog(
                                          controller: controller,
                                        ),
                                      ),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: AppTheme.border),
                                foregroundColor: AppTheme.textPrimary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.mail_outline,
                                    size: 21,
                                    color: AppTheme.textPrimary,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      emailLabel,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: AppTheme.fontBody,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            helperMessage,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: AppTheme.fontCaption,
                              height: 1.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                          if (controller.errorMessage != null) ...[
                            const SizedBox(height: 14),
                            Text(
                              localizeAuthMessage(
                                  context, controller.errorMessage!),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: postDeeText(context,
                              'การเข้าใช้งานถือว่ายอมรับ', 'By continuing you accept our '),
                        ),
                        TextSpan(
                          children: [
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: TextButton(
                                key: const ValueKey('login-terms'),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  foregroundColor: AppTheme.accentCyanInk,
                                  textStyle: AppTheme.uiFont(
                                      fontSize: AppTheme.fontCaption,
                                      fontWeight: FontWeight.w600),
                                ),
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) => const LegalDocumentScreen(
                                            document: PostDeeLegalDocuments
                                                .termsOfService,
                                          )),
                                ),
                                child: Text(postDeeText(context,
                                    'เงื่อนไขการใช้บริการ', 'Terms of Service')),
                              ),
                            ),
                          ],
                        ),
                        TextSpan(text: postDeeText(context, '\nและ', '\nand ')),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: TextButton(
                            key: const ValueKey('login-privacy'),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              foregroundColor: AppTheme.accentCyanInk,
                              textStyle: AppTheme.uiFont(
                                  fontSize: AppTheme.fontCaption, fontWeight: FontWeight.w600),
                            ),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                  builder: (_) => const LegalDocumentScreen(
                                        document:
                                            PostDeeLegalDocuments.privacyPolicy,
                                      )),
                            ),
                            child: Text(postDeeText(context,
                                'นโยบายความเป็นส่วนตัว', 'Privacy Policy')),
                          ),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      height: 1.6,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
              ),
            ),
          ),
        ),
      )),
    ));
  }

  Widget _withWebPanel(Widget form) {
    if (!webSplit) return form;
    return Row(
      key: const ValueKey('web-sign-in-split'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(child: _WebSignInPanel()),
        Expanded(child: form),
      ],
    );
  }
}

/// The left half of the wide website's sign-in page: what PostDee does, on
/// the mint brand surface, beside the sign-in form.
class _WebSignInPanel extends StatelessWidget {
  const _WebSignInPanel();

  static const _channels = [
    SocialPlatform.tiktok,
    SocialPlatform.youtubeShorts,
    SocialPlatform.instagramReels,
    SocialPlatform.facebookReels,
  ];

  static const _checkSize = 20.0;

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        postDeeText(context, thai, english);
    // The wordmark's lettering is dark ink in one file and white in the
    // other, as in the sidebar.
    final logo = AppTheme.isLightMode
        ? 'assets/images/brand/postdee_logo.png'
        : 'assets/images/brand/postdee_logo_dark.png';
    // The phone's two-line hero subtitle, as one paragraph.
    final paragraph = keepWordsTogether(text(
            'โพสต์วิดีโอเดียวไป TikTok, Shorts,\nReels และ Facebook พร้อมกัน',
            'Post one video to TikTok, Shorts,\nReels and Facebook at once.')
        .replaceAll('\n', ' '));
    final benefits = [
      text('ใช้บัญชีเดียวกับแอปมือถือ',
          'Use the same account as the mobile app'),
      text('ช่องทางและโพสต์ที่เคยทำตามมาครบ',
          'Your channels and posts are all here'),
      text('อัปโหลดคลิปจากคอมได้เลย',
          'Upload clips straight from your computer'),
    ];
    return ColoredBox(
      key: const ValueKey('web-sign-in-panel'),
      color: AppTheme.mint,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(PostDeeWebMetrics.signInPanelPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Image.asset(
                logo,
                key: const ValueKey('web-sign-in-wordmark'),
                height: PostDeeWebMetrics.sidebarWordmarkHeight,
                semanticLabel: 'PostDee',
              ),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: Wrap(
                            spacing: AppTheme.spaceMd,
                            runSpacing: AppTheme.spaceMd,
                            children: [
                              for (final platform in _channels)
                                SocialPlatformLogo(
                                  platform: platform,
                                  size: PostDeeWebMetrics.signInLogoSize,
                                  flat: true,
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppTheme.spaceXl),
                        Semantics(
                          header: true,
                          child: Text(
                            keepWordsTogether(text('ลงครั้งเดียว ขายได้ทุกที่',
                                'Post once. Sell everywhere.')),
                            key: const ValueKey('web-sign-in-headline'),
                            style: AppTheme.uiFont(
                              fontSize: PostDeeWebMetrics.signInHeadlineSize,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ).copyWith(height: 1.25),
                          ),
                        ),
                        const SizedBox(height: AppTheme.spaceLg),
                        Text(
                          paragraph,
                          key: const ValueKey('web-sign-in-paragraph'),
                          style: AppTheme.uiFont(
                            fontSize: AppTheme.fontHeading,
                            color: AppTheme.textSecondary,
                          ).copyWith(height: 1.5),
                        ),
                        const SizedBox(height: AppTheme.spaceXl),
                        for (final benefit in benefits)
                          Padding(
                            padding: const EdgeInsets.only(
                                bottom: AppTheme.spaceMd),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.check_circle_rounded,
                                    size: _checkSize,
                                    color: AppTheme.accentCyanInk),
                                const SizedBox(width: AppTheme.spaceMd),
                                Expanded(
                                  child: Text(keepWordsTogether(benefit),
                                      style: AppTheme.bodyText),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmailSignInDialog extends StatefulWidget {
  const _EmailSignInDialog({required this.controller});

  final PostDeeAuthController controller;

  @override
  State<_EmailSignInDialog> createState() => _EmailSignInDialogState();
}

class _EmailSignInDialogState extends State<_EmailSignInDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  var _createAccount = false;
  var _isSubmitting = false;
  String? _validationMessage;
  String? _recoveryMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (!email.contains('@')) {
      setState(() => _validationMessage = 'กรอกอีเมลให้ถูกต้อง');
      return;
    }

    if (password.length < 6) {
      setState(() => _validationMessage = 'รหัสผ่านต้องมีอย่างน้อย 6 ตัวอักษร');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _validationMessage = null;
    });

    await widget.controller.signInWithEmail(
      email: email,
      password: password,
      createAccount: _createAccount,
    );

    if (!mounted) {
      return;
    }

    if (widget.controller.session.isSignedIn) {
      // A new account owner makes the shell close every route above the
      // first one, and that already closes this dialog. Popping again here
      // would remove the root route and leave an empty black screen.
      final route = ModalRoute.of(context);
      if (route != null && route.isCurrent) {
        Navigator.of(context).pop();
      }
      return;
    }

    setState(() {
      _isSubmitting = false;
      _validationMessage = widget.controller.errorMessage;
    });
  }

  Future<void> _resetPassword() async {
    setState(() {
      _isSubmitting = true;
      _validationMessage = null;
      _recoveryMessage = null;
    });
    final success =
        await widget.controller.resetEmailPassword(_emailController.text);
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      if (success) {
        _recoveryMessage =
            'หากอีเมลนี้มีบัญชี คุณจะได้รับลิงก์ตั้งรหัสผ่าน กรุณาตรวจสอบกล่องอีเมลและจดหมายขยะ';
      } else {
        _validationMessage = widget.controller.errorMessage;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) => postDeeText(context, thai, english);
    final title = _createAccount
        ? text('สร้างบัญชีด้วยอีเมล', 'Create an account with email')
        : text('เข้าสู่ระบบด้วยอีเมล', 'Sign in with email');
    final submitLabel = _createAccount
        ? text('สร้างบัญชี', 'Create account')
        : text('เข้าสู่ระบบ', 'Sign in');

    return AlertDialog(
      key: const ValueKey('email-sign-in-form'),
      scrollable: true,
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _emailController,
              enabled: !_isSubmitting,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                label: Text(text('อีเมล', 'Email')),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              enabled: !_isSubmitting,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                label: Text(text('รหัสผ่าน', 'Password')),
              ),
            ),
            if (_validationMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                localizeAuthMessage(context, _validationMessage!),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: AppTheme.fontCaption,
                ),
              ),
            ],
            if (_recoveryMessage != null) ...[
              const SizedBox(height: 12),
              Text(localizeAuthMessage(context, _recoveryMessage!),
                  style: const TextStyle(fontSize: AppTheme.fontCaption)),
            ],
            if (!_createAccount && widget.controller.supportsEmailRecovery)
              TextButton(
                key: const ValueKey('email-forgot-password'),
                onPressed: _isSubmitting ? null : _resetPassword,
                child: Text(text('ลืมรหัสผ่าน?', 'Forgot password?')),
              ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _isSubmitting
                  ? null
                  : () => setState(() => _createAccount = !_createAccount),
              child: Text(
                _createAccount
                    ? text('มีบัญชีอยู่แล้ว? เข้าสู่ระบบ',
                        'Already have an account? Sign in')
                    : text('ยังไม่มีบัญชี? สร้างบัญชีใหม่',
                        'New to PostDee? Create an account'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: Text(text('ยกเลิก', 'Cancel')),
        ),
        PostDeePressFeedback(child: FilledButton(
          onPressed: _isSubmitting ? null : _submit,
          child: Text(_isSubmitting
              ? text('กำลังดำเนินการ...', 'Please wait...')
              : submitLabel),
        )),
      ],
    );
  }
}

/// Shown from the delete confirmation until the result, so a deletion that
/// takes a while never looks frozen. It cannot be closed by hand.
class _AccountDeletionProgressDialog extends StatelessWidget {
  const _AccountDeletionProgressDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('account-deletion-progress'),
      backgroundColor: AppTheme.glass,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      content: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: SizedBox.square(
              dimension: 28,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: AppTheme.accent,
              ),
            ),
          ),
          const SizedBox(width: AppTheme.spaceLg),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  postDeeText(context, 'กำลังลบบัญชี', 'Deleting your account'),
                  style: TextStyle(
                    fontSize: AppTheme.fontBody,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: AppTheme.spaceSm),
                Text(
                  postDeeText(
                      context,
                      'อาจใช้เวลาสักครู่ กรุณาเปิดแอปไว้จนกว่าจะเสร็จ',
                      'This may take a while. Please keep the app open until it finishes.'),
                  style: TextStyle(
                    fontSize: AppTheme.fontLabel,
                    height: 1.45,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
