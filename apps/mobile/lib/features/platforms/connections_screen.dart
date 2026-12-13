import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/localization/postdee_text.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_session.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../billing/paywall_screen.dart';
import '../billing/store_extra_account_sets_service.dart';
import '../shared/postdee_card.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_spring_motion.dart';
import '../shared/postdee_success_mark.dart';
import '../shared/postdee_toast.dart';
import '../web/web_page_header.dart';
import '../web/web_shell_scope.dart';
import 'connect_guide_sheet.dart';
import 'extra_account_sets_sheet.dart';
import 'facebook_page_choice_sheet.dart';
import 'social_account_choice_sheet.dart';
import 'social_connect_auth_session.dart';
import 'social_platform.dart';
import 'social_platform_logo.dart';
import 'threads_availability.dart';
import 'youtube_channel_help.dart';

export 'threads_availability.dart' show threadsListedOut;

part 'connections_plan_lock.dart';
part 'connections_web_layout.dart';
part 'connections_youtube_channel_hint.dart';

/// The API's social-connect return target for this build, or null when the
/// platform does not opt in. On Android it must match the scheme the package
/// listens on: release is the Production package (`postdee`), while debug and
/// profile are both the Staging package (`postdee-staging`), so it follows
/// [kReleaseMode]. A debug-mode check would send profile Staging builds back
/// to the Production scheme. The iPhone's in-app sign-in sheet
/// ([SocialConnectAuthSession]) catches whichever scheme it is given and
/// follows the same split.
@visibleForTesting
String? socialConnectReturnTarget({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  bool isReleaseMode = kReleaseMode,
}) {
  if (isWeb) return null;
  return switch (platform ?? defaultTargetPlatform) {
    TargetPlatform.android => isReleaseMode ? 'android' : 'android-staging',
    TargetPlatform.iOS => isReleaseMode ? 'ios' : 'ios-staging',
    _ => null,
  };
}

/// The app link scheme the API sends the seller back to for [returnTarget]
/// (`postdee://social-connect/return` or
/// `postdee-staging://social-connect/return`), or null without a target.
@visibleForTesting
String? socialConnectReturnScheme(String? returnTarget) =>
    switch (returnTarget) {
      'android' || 'ios' => 'postdee',
      'android-staging' || 'ios-staging' => 'postdee-staging',
      _ => null,
    };

typedef ConnectUrlLauncher = Future<bool> Function(Uri uri);

/// Opens the plans screen from an account set that is over the plan.
typedef ConnectionsPlansOpener = Future<void> Function(BuildContext context);
typedef SocialConnectBrowserLauncher = Future<bool> Function(
  Uri uri, {
  required LaunchMode mode,
  required BrowserConfiguration browserConfiguration,
});
typedef SocialConnectCustomTabLauncher = Future<bool> Function(Uri uri);
typedef SocialConnectAuthSessionLauncher = Future<bool> Function(Uri uri,
    {required String callbackScheme});

const MethodChannel _secureCustomTabsChannel = MethodChannel(
  'com.postdee.postdee_mobile/secure_custom_tabs',
);

/// How much of the screen the Android Custom Tab opens over PostDee for
/// [platform], so the seller still sees the app behind it. The seller can
/// drag it taller. Facebook asks for a Page and Instagram for a business
/// account over several pages, so those start taller. Chrome raises anything
/// under half the screen to half; browsers without partial tabs open the
/// page full screen as before.
@visibleForTesting
double socialConnectSheetHeightFraction(SocialPlatform? platform) =>
    switch (platform) {
      SocialPlatform.facebookReels ||
      SocialPlatform.instagramReels ||
      SocialPlatform.threads =>
        0.9,
      _ => 0.75,
    };

Future<bool> _launchNativeAndroidCustomTab(Uri uri,
        {double? heightFraction}) async =>
    await _secureCustomTabsChannel.invokeMethod<bool>(
      'launch',
      {
        'url': uri.toString(),
        if (heightFraction != null) 'heightFraction': heightFraction,
      },
    ) ??
    false;

Future<bool> _launchNativeAndroidApp(Uri uri) async =>
    await _secureCustomTabsChannel.invokeMethod<bool>(
      'launchApp',
      {'url': uri.toString()},
    ) ??
    false;

/// Opens social authorization without ever giving provider credentials to an
/// embedded WebView. A supported installed app gets the unchanged HTTPS URL
/// first; otherwise use a secure Android Custom Tab, the iPhone's in-app
/// sign-in sheet, or the system browser.
/// [platform] sizes the Android Custom Tab
/// ([socialConnectSheetHeightFraction]) so it opens over PostDee.
/// [returnTarget] is the target the API accepted for this attempt; on iPhone
/// it gives the sheet its return scheme ([socialConnectReturnScheme]), and
/// without one the iPhone opens the system browser as before.
Future<bool> launchSocialConnectUrl(
  Uri uri, {
  SocialConnectBrowserLauncher? launch,
  SocialConnectCustomTabLauncher? launchCustomTab,
  SocialConnectAuthSessionLauncher? launchAuthSession,
  bool? preferAndroidCustomTab,
  bool Function()? canContinue,
  SocialPlatform? platform,
  String? returnTarget,
}) async {
  bool isCurrent() => canContinue?.call() ?? true;
  if (!isCurrent() ||
      !connectablePlatforms.any(
          (platform) => isTrustedSocialConnectUrl(uri.toString(), platform))) {
    return false;
  }

  const browserConfiguration = BrowserConfiguration(showTitle: true);
  Future<bool> launchWithMode(LaunchMode mode) async {
    if (!isCurrent()) return false;
    if (launch != null) {
      return launch(uri,
          mode: mode, browserConfiguration: browserConfiguration);
    }
    return launchUrl(uri,
        mode: mode, browserConfiguration: browserConfiguration);
  }

  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    try {
      final opened = defaultTargetPlatform == TargetPlatform.android
          ? await _launchNativeAndroidApp(uri)
          : await launchWithMode(LaunchMode.externalNonBrowserApplication);
      if (opened) return isCurrent();
    } on Object {
      // Unsupported links, missing apps and platform-channel failures retain
      // the safe browser fallback without changing the OAuth URL.
    }
  }

  // A native app launch may complete after sign-out, an account switch or the
  // screen being closed. Do not open another surface for that stale request.
  if (!isCurrent()) return false;
  final authSessionScheme =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? socialConnectReturnScheme(returnTarget)
          : null;
  if (authSessionScheme != null) {
    try {
      final opened = await (launchAuthSession ??
          SocialConnectAuthSession.instance.launch)(uri,
          callbackScheme: authSessionScheme);
      if (opened) return isCurrent();
    } on Object {
      // A sheet that cannot open or a platform-channel failure falls through
      // to the external browser, never url_launcher's in-app views.
    }
    if (!isCurrent()) return false;
  }
  final shouldPreferAndroidCustomTab = preferAndroidCustomTab ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);
  if (shouldPreferAndroidCustomTab) {
    try {
      final heightFraction = socialConnectSheetHeightFraction(platform);
      final opened = await (launchCustomTab ??
          (Uri uri) => _launchNativeAndroidCustomTab(uri,
              heightFraction: heightFraction))(uri);
      if (opened) {
        return isCurrent();
      }
    } on Object {
      // A missing Custom Tab provider or platform-channel failure must fall
      // through to the external browser, never url_launcher's WebView path.
    }
  }
  return launchWithMode(LaunchMode.externalApplication);
}

const Map<SocialPlatform, List<String>> _trustedSocialConnectDomains = {
  SocialPlatform.tiktok: ['tiktok.com'],
  SocialPlatform.youtubeShorts: ['accounts.google.com'],
  SocialPlatform.instagramReels: ['instagram.com', 'facebook.com'],
  SocialPlatform.facebookReels: ['facebook.com'],
  // Threads signs in with the member's Instagram account.
  SocialPlatform.threads: [
    'threads.com',
    'threads.net',
    'instagram.com',
    'facebook.com',
  ],
};

bool _matchesDomain(String host, String domain) =>
    host == domain || host.endsWith('.$domain');

/// Hosts of the publishing providers' own connect pages, trusted for every
/// platform: `postproxy.dev` (current) and `postpeer.dev` (kept for rollback).
/// Each also covers its subdomains, never a look-alike such as
/// `postproxy.dev.evil.com` or `evilpostproxy.dev`.
const List<String> _trustedPublishingProviderDomains = [
  'postproxy.dev',
  'postpeer.dev',
];

/// Defense in depth for the URL returned by the PostDee API. The publishing
/// provider returns either the platform's OAuth URL or its own connect page,
/// so accepting arbitrary HTTPS hosts here would make a bad upstream response
/// look like a legitimate login.
bool isTrustedSocialConnectUrl(String rawUrl, SocialPlatform platform) {
  // Browsers treat a backslash like a path separator while URI parsers do not
  // always agree. Reject it before parsing so the allowlist sees the same host
  // that the browser will open.
  if (rawUrl.contains('\\')) return false;

  final uri = Uri.tryParse(rawUrl);
  if (uri == null) return false;

  final hasUserInfo = RegExp(
    r'^https://[^/?#]*@',
    caseSensitive: false,
  ).hasMatch(rawUrl);
  if (!uri.isAbsolute ||
      uri.scheme.toLowerCase() != 'https' ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      hasUserInfo) {
    return false;
  }

  final host = uri.host.toLowerCase();
  final trustedDomains = [
    ...?_trustedSocialConnectDomains[platform],
    ..._trustedPublishingProviderDomains,
  ];
  return trustedDomains.any((domain) => _matchesDomain(host, domain));
}

/// Platforms the publishing provider can connect a user account for. Only supported
/// destinations appear in the connection list; Shopee/Lazada are future targets.
/// Threads (2026-12-01) is listed by the API only where it can post; see
/// [threadsListedOut].
const List<SocialPlatform> connectablePlatforms = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
  SocialPlatform.threads,
];

/// [connectablePlatforms] without Threads when the API's connection list
/// [results] leaves it out ([threadsListedOut]): the channels a
/// "connected x/y" count is out of.
List<SocialPlatform> listedConnectablePlatforms(
    Iterable<SocialConnectionResult> results) {
  final listedOut =
      threadsListedOut(results.map((result) => result.platform));
  return [
    for (final platform in connectablePlatforms)
      if (platform != SocialPlatform.threads || !listedOut) platform,
  ];
}

/// Pushed from the profile "เชื่อมต่อช่องทาง" row (design screen #18).
class ConnectionsScreen extends StatelessWidget {
  const ConnectionsScreen({
    super.key,
    this.apiClient,
    this.launchConnectUrl,
    this.onConnectionsChanged,
    this.openPlans,
    this.extraAccountSetsService,
    this.launchStoreManagement,
    this.authSession,
    this.webLayout = false,
    this.showPlanChangeIntro = false,
    this.openExtraSetsOnStart = false,
  });

  final PostDeeApiClient? apiClient;
  final ConnectUrlLauncher? launchConnectUrl;
  final ValueChanged<int>? onConnectionsChanged;
  final ConnectionsPlansOpener? openPlans;
  final StoreExtraAccountSetsService? extraAccountSetsService;
  final StoreManagementLauncher? launchStoreManagement;

  /// The iPhone's in-app sign-in sheet; defaults to the app's one sheet.
  final SocialConnectAuthSession? authSession;

  /// Opened right after a purchase changed the member's plan: the screen
  /// explains at the top why channels must be connected again, while any
  /// account still reads `reconnectReason: plan_changed`.
  final bool showPlanChangeIntro;

  /// Opened from another screen's "ซื้อบัญชีเพิ่ม" (the Calendar's account
  /// sheet): the purchase sheet opens by itself, once, when the first
  /// answer shows the member may buy. Afterwards the member is where the
  /// new account's channels get connected.
  final bool openExtraSetsOnStart;

  /// Draws the website's Channels page (its own header, account tabs and a
  /// grid of channel cards) instead of the phone screen. The state and every
  /// action stay the same. Only the wide website sets it.
  final bool webLayout;

  @override
  Widget build(BuildContext context) {
    if (webLayout) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: ConnectedPlatformsCard(
          apiClient: apiClient,
          launchConnectUrl: launchConnectUrl,
          onConnectionsChanged: onConnectionsChanged,
          openPlans: openPlans,
          extraAccountSetsService: extraAccountSetsService,
          launchStoreManagement: launchStoreManagement,
          authSession: authSession,
          webLayout: true,
          showPlanChangeIntro: showPlanChangeIntro,
          openExtraSetsOnStart: openExtraSetsOnStart,
        ),
      );
    }
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: largeText
            ? kToolbarHeight * MediaQuery.textScalerOf(context).scale(16) / 16
            : null,
        title: Text(
          _connectionsText(context, 'เชื่อมต่อช่องทาง', 'Connect channels'),
          maxLines: largeText ? 2 : 1,
          softWrap: largeText,
          overflow: largeText ? TextOverflow.visible : TextOverflow.ellipsis,
          style: const TextStyle(fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: AppTheme.screenPadding,
          children: [
            ConnectedPlatformsCard(
              apiClient: apiClient,
              launchConnectUrl: launchConnectUrl,
              onConnectionsChanged: onConnectionsChanged,
              openPlans: openPlans,
              extraAccountSetsService: extraAccountSetsService,
              launchStoreManagement: launchStoreManagement,
              authSession: authSession,
              showPlanChangeIntro: showPlanChangeIntro,
              openExtraSetsOnStart: openExtraSetsOnStart,
            ),
          ],
        ),
      ),
    );
  }
}

class ConnectedPlatformsCard extends StatefulWidget {
  const ConnectedPlatformsCard({
    super.key,
    this.apiClient,
    this.launchConnectUrl,
    this.onConnectionsChanged,
    this.openPlans,
    this.extraAccountSetsService,
    this.launchStoreManagement,
    this.authSession,
    this.webLayout = false,
    this.showPlanChangeIntro = false,
    this.openExtraSetsOnStart = false,
  });

  final PostDeeApiClient? apiClient;
  final ConnectUrlLauncher? launchConnectUrl;
  final ValueChanged<int>? onConnectionsChanged;

  /// See [ConnectionsScreen.showPlanChangeIntro].
  final bool showPlanChangeIntro;

  /// See [ConnectionsScreen.openExtraSetsOnStart].
  final bool openExtraSetsOnStart;

  /// Lays the card out as the website's Channels page; see
  /// [ConnectionsScreen.webLayout].
  final bool webLayout;

  /// The iPhone's in-app sign-in sheet; defaults to the app's one sheet.
  final SocialConnectAuthSession? authSession;

  /// Defaults to pushing the plans screen.
  final ConnectionsPlansOpener? openPlans;

  /// Buys extra account sets; defaults to the signed-in account's service.
  final StoreExtraAccountSetsService? extraAccountSetsService;

  /// Opens the store's subscription management; defaults to the browser.
  final StoreManagementLauncher? launchStoreManagement;

  @override
  State<ConnectedPlatformsCard> createState() => _ConnectedPlatformsCardState();
}

enum _ConnectionStatusFailure { ownerChanged }

class _ConnectedPlatformsCardState extends State<ConnectedPlatformsCard>
    with WidgetsBindingObserver {
  late final PostDeeApiClient _apiClient =
      widget.apiClient ?? PostDeeApiClient();
  late final SocialConnectAuthSession _authSession =
      widget.authSession ?? SocialConnectAuthSession.instance;
  StreamSubscription<void>? _authSessionEnded;
  Map<String, SocialConnectionResult> _statuses = {};
  // Numbered account sets, only while the API keeps several per member. The
  // rows show [_selectedSetNumber]'s accounts; without sets they show
  // [_statuses] exactly as before.
  SocialConnectionList? _accountSets;
  // Standing automatic-cleanup warnings, shown above the channels even when
  // the warning push never arrived.
  List<SocialAccountSetCleanupWarning> _cleanupWarnings = const [];
  int? _selectedSetNumber;
  // The member's extra account sets, read only while the connections answer
  // carries the extra-sets fields. Null keeps today's screen.
  ExtraAccountSetsStatus? _extraSetsStatus;
  int _extraSetsGeneration = 0;
  bool _isSetSheetOpen = false;
  bool _loading = true;
  Object? _statusFailure;
  // Why the seller's last connect attempt did not finish. The channels it
  // left unchanged stay on screen below it; the next connect or refresh
  // clears it.
  String? _attemptNotice;
  // The seller's last YouTube attempt ended without an account; see
  // [_ConnectionsYouTubeChannelHint]. Cleared with [_attemptNotice].
  bool _youTubeChannelHint = false;
  // The website's "Done connecting" asked for the next check.
  bool _webDoneCheck = false;
  String? _busyPlatform;
  bool _isDisconnectConfirmationOpen = false;
  bool _isTransferConfirmationOpen = false;
  bool _isFacebookPageSheetOpen = false;
  // The website's "open the connection page" sheet is waiting for the seller.
  bool _isWebOpenSheetOpen = false;
  // While the API is still finishing a just-connected account (for Facebook,
  // reading its Pages), the screen checks again on its own a few times and
  // shows that it is waiting.
  bool _finishingConnection = false;
  int _pendingRetryCount = 0;
  Timer? _pendingRetryTimer;
  bool _waitingForOAuthReturn = false;
  bool _leftAppForOAuth = false;
  bool _pendingOAuthRefresh = false;
  String? _pendingConnectNonce;
  DateTime? _pendingConnectExpiresAt;
  SocialPlatform? _pendingConnectPlatform;
  // Website only: the seller opened the connection page in a new tab. Every
  // return to this tab checks the attempt until it is finished or cancelled,
  // because a seller who looks back before finishing is common in a browser.
  bool _webConnectWaiting = false;
  String? _ownerUserId;
  // The row whose check pops in when it next appears: set only when the
  // seller's own connect attempt or account move turns that row connected,
  // and used up by the first check built for it.
  ({int? setNumber, String platform})? _justConnected;
  int _loadGeneration = 0;
  int _operationGeneration = 0;
  // The plan-change explanation was asked for: by the opener after a
  // purchase, or by a purchase made from this screen's plans.
  late bool _planChangeIntro = widget.showPlanChangeIntro;
  // The purchase sheet still waits to open ([ConnectionsScreen.openExtraSetsOnStart]).
  late bool _extraSetsOnStartPending = widget.openExtraSetsOnStart;

  String _text(String thai, String english) =>
      _connectionsText(context, thai, english);

  String? get _statusError => switch (_statusFailure) {
        _ConnectionStatusFailure.ownerChanged => _text(
            'กรุณาเข้าสู่ระบบใหม่เพื่อตรวจสอบช่องทาง',
            'Please sign in again to check your channels.'),
        null => null,
        final error =>
          (error is ApiException ? _connectAttemptErrorMessage(error) : null) ??
              _requestErrorMessage(
                  error,
                  'โหลดสถานะช่องทางไม่สำเร็จ กรุณาลองใหม่',
                  'Could not load channel status. Please try again.'),
      };

  String _requestErrorMessage(
      Object error, String thaiFallback, String englishFallback) {
    // The provider failed one linking step; PostDee itself is up, so say
    // which action failed instead of "PostDee is temporarily unavailable".
    if (error is ApiException && error.code == 'SOCIAL_CONNECTION_FAILED') {
      return _text(thaiFallback, englishFallback);
    }
    return apiErrorMessage(error,
        languageCode: postDeeLanguageCode(context),
        fallbackMessage: _text(thaiFallback, englishFallback));
  }

  @override
  void initState() {
    super.initState();
    _ownerUserId = PostDeeAuthSessionStore.instance.session.stableUserId;
    PostDeeAuthSessionStore.instance.addListener(_handleOwnerChanged);
    WidgetsBinding.instance.addObserver(this);
    _authSessionEnded = _authSession.ended.listen((_) => _handleSheetClosed());
    _loadConnections();
  }

  @override
  void dispose() {
    _pendingRetryTimer?.cancel();
    unawaited(_authSessionEnded?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance.removeListener(_handleOwnerChanged);
    super.dispose();
  }

  /// Whether the website waits for the seller to come back from the
  /// connection tab ([_webConnectWaiting]) for an attempt that still exists.
  bool get _webAwaitingReturn =>
      _webConnectWaiting && _pendingConnectNonce != null;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // On the web, Flutter reports the tab losing focus or being hidden as
    // inactive/hidden and coming back as resumed, so the same path works.
    if (!_waitingForOAuthReturn && !_webAwaitingReturn) return;
    // The iPhone's sheet opens over PostDee: the system "Sign in" prompt
    // before it, or leaving the app while it is open, is not the seller
    // coming back. Only the sheet closing is ([_handleSheetClosed]).
    if (_authSession.isOpen) return;

    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _leftAppForOAuth = true;
        break;
      case AppLifecycleState.resumed:
        if (!_leftAppForOAuth) return;
        _waitingForOAuthReturn = false;
        _leftAppForOAuth = false;
        _pendingOAuthRefresh = true;
        _drainOAuthRefresh();
        break;
      case AppLifecycleState.detached:
        break;
    }
  }

  /// The iPhone's sign-in sheet closed: the page reached PostDee's return
  /// link, or the seller cancelled. Either way only the authenticated API
  /// says what was connected.
  void _handleSheetClosed() {
    if (!mounted || !_waitingForOAuthReturn) return;
    _waitingForOAuthReturn = false;
    _leftAppForOAuth = false;
    _pendingOAuthRefresh = true;
    _drainOAuthRefresh();
  }

  void _handleOwnerChanged() {
    final owner = PostDeeAuthSessionStore.instance.session.stableUserId;
    if (!mounted || owner == _ownerUserId) return;
    _ownerUserId = owner;
    _loadGeneration += 1;
    _operationGeneration += 1;
    _waitingForOAuthReturn = false;
    _leftAppForOAuth = false;
    _pendingOAuthRefresh = false;
    _clearConnectAttempt();
    _justConnected = null;
    setState(() {
      _statuses = {};
      _accountSets = null;
      _cleanupWarnings = const [];
      _selectedSetNumber = null;
      _extraSetsStatus = null;
      _extraSetsGeneration += 1;
      _busyPlatform = null;
      _isDisconnectConfirmationOpen = false;
      _isTransferConfirmationOpen = false;
      _isFacebookPageSheetOpen = false;
      _isWebOpenSheetOpen = false;
      _isSetSheetOpen = false;
      _loading = false;
      _statusFailure = _ConnectionStatusFailure.ownerChanged;
      _attemptNotice = null;
      _youTubeChannelHint = false;
    });
    if (owner != null) unawaited(_loadConnections());
  }

  bool _loadIsCurrent(int generation, String? owner) =>
      mounted &&
      generation == _loadGeneration &&
      owner == PostDeeAuthSessionStore.instance.session.stableUserId;

  bool _operationIsCurrent(int generation, String? owner) =>
      mounted &&
      generation == _operationGeneration &&
      owner == PostDeeAuthSessionStore.instance.session.stableUserId;

  void _drainOAuthRefresh() {
    if (!mounted ||
        !_pendingOAuthRefresh ||
        _loading ||
        _busyPlatform != null ||
        _ownerUserId != PostDeeAuthSessionStore.instance.session.stableUserId) {
      return;
    }
    _pendingOAuthRefresh = false;
    unawaited(_refresh());
  }

  Future<void> _loadConnections() async {
    final generation = ++_loadGeneration;
    final owner = _ownerUserId;
    _justConnected = null;
    setState(() {
      _loading = true;
      _statusFailure = null;
    });
    try {
      final results = await _apiClient.listSocialConnections();
      if (!_loadIsCurrent(generation, owner)) return;
      setState(() {
        _applyConnections(results);
        _loading = false;
      });
      widget.onConnectionsChanged?.call(_reportedConnectedCount);
      _openExtraSetsIfAsked();
    } catch (error) {
      if (!_loadIsCurrent(generation, owner)) return;
      // A failed first read does not open the purchase later on its own.
      _extraSetsOnStartPending = false;
      _setStatusUnavailable(error);
    } finally {
      if (_loadIsCurrent(generation, owner)) _drainOAuthRefresh();
    }
  }

  /// Opens the purchase sheet once when the screen was opened to buy and
  /// the first answer shows the member may buy; otherwise the screen just
  /// shows the accounts.
  void _openExtraSetsIfAsked() {
    if (!_extraSetsOnStartPending) return;
    _extraSetsOnStartPending = false;
    if (!_canAddSet) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _actionsLocked || !_canAddSet) return;
      unawaited(_openExtraSets());
    });
  }

  /// Stores a connections answer. With account sets it keeps the selected
  /// set when it still exists, else selects the primary set. Call inside
  /// setState.
  void _applyConnections(List<SocialConnectionResult> results) {
    _statuses = {for (final result in results) result.platform: result};
    _cleanupWarnings =
        results is SocialConnectionList ? results.cleanupWarnings : const [];
    final sets = socialAccountSetsOf(results);
    _accountSets = sets;
    if (sets == null || !sets.extraSetsEnabled) {
      _extraSetsStatus = null;
      _extraSetsGeneration += 1;
    } else {
      unawaited(_loadExtraSetsStatus());
    }
    if (sets == null) {
      _selectedSetNumber = null;
      return;
    }
    final selected = _selectedSetNumber;
    if (selected == null || sets.setNumbered(selected) == null) {
      _selectedSetNumber =
          sets.primarySet?.setNumber ?? sets.accountSets.first.setNumber;
    }
  }

  /// Reads what the member pays for, for the billing notices. Best effort:
  /// without it the screen shows the sets and offers no notice.
  Future<void> _loadExtraSetsStatus() async {
    final generation = ++_extraSetsGeneration;
    final owner = _ownerUserId;
    try {
      final status = await _apiClient.loadExtraAccountSets();
      if (!mounted ||
          generation != _extraSetsGeneration ||
          owner != PostDeeAuthSessionStore.instance.session.stableUserId) {
        return;
      }
      setState(() => _extraSetsStatus = status.enabled ? status : null);
    } catch (_) {
      // The sets themselves are already on screen.
    }
  }

  StoreExtraAccountSetsService get _extraSetsService =>
      widget.extraAccountSetsService ??
      StoreExtraAccountSetsSessionCache.instance.service;

  /// Whether the member may add a set from this screen now.
  bool get _canAddSet {
    final sets = _accountSets;
    return sets != null && sets.extraSetsEnabled && sets.extraSetsPurchasable;
  }

  Future<void> _openExtraSets() async {
    if (_actionsLocked) return;
    // Store purchases run only in the mobile app; sets bought there already
    // count on the website, so say where to buy instead of a sheet that
    // would fail at the store step.
    if (!PostDeeLayout.canBuyPlans) {
      _showMessage(extraAccountSetsBuyInAppText(context),
          tone: PostDeeToastTone.info);
      return;
    }
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    final service = _extraSetsService;
    setState(() {
      _busyPlatform = _setBusyKey;
      _isSetSheetOpen = true;
    });
    ExtraAccountSetsPurchaseResult? result;
    try {
      result = await showExtraAccountSetsSheet(
          context: context,
          service: service,
          launchStoreManagement: widget.launchStoreManagement);
    } finally {
      if (_operationIsCurrent(generation, owner)) {
        setState(() {
          _busyPlatform = null;
          _isSetSheetOpen = false;
        });
      }
    }
    if (!_operationIsCurrent(generation, owner)) return;
    if (result != null) {
      if (result.timing == SubscriptionChangeTiming.nextRenewal) {
        // Nothing has changed yet, so a plain message and no success mark.
        _showMessage(_text('จำนวนบัญชีใหม่จะเริ่มในรอบบิลถัดไป',
            'The new number of accounts starts at your next renewal.'),
            tone: PostDeeToastTone.info);
      } else {
        _showExtraSetsAdded(result.status.accountSetLimit);
      }
    }
    if (result != null || service.hasPendingPurchase) {
      unawaited(_loadConnections());
    } else {
      _drainOAuthRefresh();
    }
  }

  /// At the maximum, whether PostDee can lower the number of extra accounts
  /// (the server lists lower quantities). False for older servers.
  bool get _canLowerExtraSets {
    final status = _extraSetsStatus;
    return status != null && status.canBuy && status.lowerOnly;
  }

  Future<void> _manageStoreSubscription() => openStoreSubscriptionManagement(
      context,
      launch: widget.launchStoreManagement);

  SocialAccountSet? get _selectedSet {
    final selected = _selectedSetNumber;
    return selected == null ? null : _accountSets?.setNumbered(selected);
  }

  SocialConnectionResult? _statusFor(SocialPlatform platform) {
    if (!_statusKnown) return null;
    final set = _selectedSet;
    return set != null
        ? set.connectionFor(platform.apiValue)
        : _statuses[platform.apiValue];
  }

  bool get _statusKnown => !_loading && _statusError == null;

  /// Threads where the shown list leaves it out ([threadsListedOut]); false
  /// while the statuses are unknown.
  bool _platformUnavailable(SocialPlatform platform) =>
      platform == SocialPlatform.threads &&
      _statusKnown &&
      threadsListedOut(_selectedSet?.connections
              .map((connection) => connection.platform) ??
          _statuses.keys);

  /// The channels the count is out of: not Threads where it is unavailable.
  int get _listedPlatformCount => connectablePlatforms
      .where((platform) => !_platformUnavailable(platform))
      .length;

  Widget _unavailableAction(SocialPlatform platform) =>
      PostDeePressFeedback(child: OutlinedButton(
        key: ValueKey('profile-platform-unavailable-${platform.apiValue}'),
        onPressed: null,
        style: _actionStyle,
        child: PostDeeBalancedWrap(child: Text(_unavailableLabel)),
      ));

  /// The short button label of a channel this server does not offer.
  String get _unavailableLabel => _text('ยังใช้ไม่ได้', 'Not available yet');

  /// Marks [platform]'s row to pop its check when it can post now but
  /// [wasConnected] says it could not (not connected, or an account that had
  /// to be connected again). Call inside setState, after the new statuses are
  /// applied and known. Returns whether it marked the row.
  bool _markIfJustConnected(SocialPlatform platform, bool wasConnected) {
    if (wasConnected || !(_statusFor(platform)?.usable ?? false)) return false;
    _justConnected = (setNumber: _selectedSetNumber, platform: platform.apiValue);
    return true;
  }

  /// Confirms the seller's own connect attempt once they are back on this
  /// screen. Replaces any message still showing, so it is not queued behind
  /// one from before they left.
  void _showConnectedMessage(SocialPlatform platform) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(postDeeToast(
          key: ValueKey('connections-connected-message-${platform.apiValue}'),
          tone: PostDeeToastTone.success,
          Text(_text('เชื่อม ${platform.label} แล้ว',
              '${platform.label} is now connected'))));
  }

  void _setStatusUnavailable(Object error) {
    _justConnected = null;
    setState(() {
      _statuses = {};
      _accountSets = null;
      _cleanupWarnings = const [];
      _loading = false;
      _statusFailure = error;
    });
  }

  /// Channels whose account can post. An account that must be connected
  /// again is not counted.
  int get _connectedCount => connectablePlatforms
      .where((platform) => _statusFor(platform)?.usable ?? false)
      .length;

  /// The count reported to the caller: channels connected in any set that
  /// may post, or, without account sets, the connected channels as before.
  /// An account that must be connected again is not counted.
  int get _reportedConnectedCount {
    final sets = _accountSets;
    if (sets == null || !_statusKnown) return _connectedCount;
    return connectablePlatforms
        .where((platform) => sets.activeSets.any((set) =>
            set.connectionFor(platform.apiValue)?.usable ?? false))
        .length;
  }

  /// Whether [status]'s row offers "Reconnect": an account saved through the
  /// earlier publishing service is connected again with the ordinary connect
  /// flow, which replaces it in the selected set. A set beyond the plan takes
  /// no new connection, so there the row keeps its disconnect action.
  /// A platform the plan does not include is never reconnected here.
  bool _offersReconnect(SocialConnectionResult? status) =>
      (status?.needsReconnect ?? false) &&
      !_planLocked(status) &&
      _selectedSet?.locked != true;

  String get _reconnectNote =>
      _text('ต้องเชื่อมต่อใหม่ก่อนโพสต์', 'Reconnect before posting');

  bool get _actionsLocked =>
      !_statusKnown || _busyPlatform != null || _finishingConnection;

  void _showMessage(String message,
      {PostDeeToastTone tone = PostDeeToastTone.error}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(postDeeToast(Text(message), tone: tone));
  }

  /// The accounts just bought are usable now: the same result dialog with
  /// the success mark as a plan bought on the paywall. The mark lands once
  /// as the dialog opens, because the dialog is the result that just arrived.
  void _showExtraSetsAdded(int accounts) {
    if (!mounted) return;
    unawaited(showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('profile-extra-sets-success-dialog'),
        icon: const PostDeeSuccessMark(
            key: ValueKey('profile-extra-sets-success-mark'), size: 64),
        content: PostDeeBalancedWrap(child: Text(
            _connectionsText(dialogContext, 'ตอนนี้มี $accounts บัญชีแล้ว',
                'You now have $accounts accounts.'),
            textAlign: TextAlign.center)),
        actions: [
          TextButton(
            key: const ValueKey('profile-extra-sets-success-ok'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: PostDeeBalancedWrap(child: Text(_connectionsText(dialogContext, 'ตกลง', 'OK'))),
          ),
        ],
      ),
    ));
  }

  Future<void> _openPlans() async {
    final open = widget.openPlans;
    var purchased = false;
    void subscribed(String _) => purchased = true;
    if (open != null) {
      await open(context);
    } else {
      // The website channels page opens Plans as a full-width page beside
      // the sidebar, with this page in its breadcrumb. A purchase made there
      // is explained here, so the plans do not open another Connect channels.
      await Navigator.of(context).push<void>(widget.webLayout
          ? PostDeeWebPageRoute<void>(
              builder: (context) => PaywallScreen(
                  onSubscribed: subscribed,
                  reconnectAfterPurchase: false,
                  webParentTitle:
                      _connectionsText(context, 'ช่องทาง', 'Channels')))
          : MaterialPageRoute<void>(
              builder: (_) => PaywallScreen(
                  onSubscribed: subscribed, reconnectAfterPurchase: false)));
    }
    if (!mounted) return;
    if (purchased) setState(() => _planChangeIntro = true);
    unawaited(_loadConnections());
  }

  /// Forgets the seller's connect attempt and stops any automatic check for
  /// it. Callers rebuild afterwards.
  void _clearConnectAttempt() {
    _pendingConnectNonce = null;
    _pendingConnectExpiresAt = null;
    _pendingConnectPlatform = null;
    _webConnectWaiting = false;
    _stopPendingRetries();
  }

  /// Opens the website's connection tab. Called inside the seller's tap, so
  /// the browser does not treat it as an unrequested pop-up.
  Future<bool> _launchConnectTab(Uri uri) {
    final customLauncher = widget.launchConnectUrl;
    return customLauncher != null
        ? customLauncher(uri)
        : launchUrl(uri, webOnlyWindowName: '_blank');
  }

  /// "เชื่อมต่อเสร็จแล้ว" on the website: the same check as coming back to
  /// the tab, for a browser that reported no focus change.
  void _webConnectDone() {
    if (!_webAwaitingReturn) return;
    _waitingForOAuthReturn = false;
    _leftAppForOAuth = false;
    _pendingOAuthRefresh = true;
    _webDoneCheck = true;
    _drainOAuthRefresh();
  }

  /// Cancel on the website's wait: forget the attempt, so no return checks it.
  void _cancelWebConnect() {
    _waitingForOAuthReturn = false;
    _leftAppForOAuth = false;
    _pendingOAuthRefresh = false;
    setState(_clearConnectAttempt);
  }

  void _stopPendingRetries() {
    _pendingRetryTimer?.cancel();
    _pendingRetryTimer = null;
    _pendingRetryCount = 0;
    _finishingConnection = false;
  }

  /// The name of account set [setNumber] as its chip shows it.
  String _setLabel(int setNumber) {
    final set = _accountSets?.setNumbered(setNumber);
    return set != null
        ? socialAccountSetLabel(context, set)
        : socialAccountSetDefaultLabel(context, setNumber);
  }

  String? _connectAttemptErrorMessage(ApiException error) {
    switch (error.code) {
      case 'SOCIAL_ACCOUNT_ALREADY_LINKED':
        final place = error.alreadyLinkedPlace;
        final ownSet = place?.setNumber;
        if (ownSet != null) {
          final label = _setLabel(ownSet);
          return _text(
              'บัญชีโซเชียลนี้เชื่อมอยู่ใน $label ของคุณแล้ว และเชื่อมได้ทีละที่เท่านั้น ตัดการเชื่อมต่อจาก $label ก่อน หรือเลือกบัญชีโซเชียลอื่น',
              'This social account is already connected in your $label. It can be connected in only one place at a time. Disconnect it from $label first, or choose a different social account.');
        }
        if (place != null) {
          return _text(
              'บัญชีโซเชียลนี้เชื่อมอยู่ที่อื่นแล้ว (บัญชีอื่นของคุณ หรือบัญชี PostDee อื่น) ตัดการเชื่อมต่อที่นั่นก่อน หรือเลือกบัญชีโซเชียลอื่น หาไม่เจอให้ติดต่อทีมงาน',
              'This social account is already connected elsewhere (another of your accounts or another PostDee account). Disconnect it there first or choose another. If you cannot find it, contact support.');
        }
        return _text(
            'บัญชีโซเชียลนี้เชื่อมกับบัญชี PostDee อื่นแล้ว ตัดการเชื่อมต่อจากบัญชีนั้นก่อน หรือเลือกบัญชีโซเชียลอื่น',
            'This social account is linked to another PostDee account. Disconnect it there first, or choose a different social account.');
      case 'SOCIAL_CONNECTION_ATTEMPT_INVALID':
      case 'SOCIAL_CONNECTION_ATTEMPT_EXPIRED':
        return _text(
            'คำขอเชื่อมต่อหมดอายุหรือใช้ไปแล้ว กรุณากดเชื่อมต่อช่องทางอีกครั้ง',
            'This connection request has expired or has already been used. Connect the channel again.');
      case 'SOCIAL_CONNECTION_COMPLETION_AMBIGUOUS':
        return _text(
            'พบหลายบัญชีที่เพิ่งเชื่อมต่อ กรุณากดเชื่อมต่อใหม่ทีละบัญชี',
            'More than one account was recently connected. Connect one account at a time.');
      case 'SOCIAL_CONNECTION_TRANSFER_CHANGED':
        return _text('ข้อมูลการเชื่อมต่อเปลี่ยนไป กรุณากดเชื่อมต่อใหม่',
            'The connection changed. Please connect again.');
      case 'SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE':
        return _text('ย้ายบัญชีนี้มาที่นี่ไม่ได้ กรุณาติดต่อทีมงาน',
            'This account cannot be moved here. Please contact support.');
      case 'SOCIAL_ACCOUNT_SET_LOCKED':
        return _text(
            'บัญชีนี้ล็อกอยู่ จึงเชื่อมช่องทางเพิ่มไม่ได้ เลือกใช้บัญชีนี้แทนบัญชีอื่นก่อน',
            'This account is locked, so you cannot connect channels to it. Use this account instead of another first.');
      case 'SOCIAL_ACCOUNT_SET_INVALID':
      case 'SOCIAL_ACCOUNT_SETS_INVALID':
        return _accountSetsChangedMessage;
      case 'SOCIAL_ACCOUNT_SET_NAME_INVALID':
        return _accountSetNameInvalidMessage;
      case planPlatformNotIncludedCode:
        return _text('ช่องทางนี้ใช้ได้เมื่อสมัครแพ็กเกจ',
            'This channel needs a paid plan');
      case socialFacebookPageMissingCode:
        return _facebookPageMissingMessage;
      case socialConnectionPendingCode:
        return _stillFinishingMessage;
      case socialFacebookPageInvalidCode:
        return _facebookPageInvalidMessage;
      // The connection provider refused PostDee itself (for example its plan
      // is full): account linking is down, not the whole app.
      case 'SOCIAL_CONNECTION_UNAVAILABLE':
        return _text('ระบบเชื่อมบัญชีใช้งานไม่ได้ชั่วคราว กรุณาลองใหม่ภายหลัง',
            'Connecting accounts is temporarily unavailable. Please try again later.');
      // This server cannot post to Threads (API.md, "Threads").
      case platformNotAvailableCode:
        return _text(
            threadsNotAvailableMessage, threadsNotAvailableEnglishMessage);
      default:
        return error.statusCode == 409
            ? _text(
                'ตรวจสอบการเชื่อมต่อไม่สำเร็จ กรุณากดเชื่อมต่อช่องทางอีกครั้ง',
                'Could not verify this connection. Connect the channel again.')
            : null;
    }
  }

  Future<void> _connect(SocialPlatform platform) async {
    if (_actionsLocked) return;
    final isWeb = PostDeeLayout.isWeb;
    final returnTarget = socialConnectReturnTarget(isWeb: isWeb);
    // Say what is about to happen before anything is requested, so closing
    // the guide leaves no connection link or attempt behind.
    final guideGeneration = _operationGeneration;
    final guideOwner = _ownerUserId;
    final continued = await showConnectGuideSheet(
      context: context,
      platform: platform,
      returnsAutomatically: returnTarget != null,
      opensInBrowserTab: isWeb,
      connectsAnotherAccountSet: (_selectedSet?.setNumber ?? 1) > 1,
    );
    if (!continued ||
        !_operationIsCurrent(guideGeneration, guideOwner) ||
        _actionsLocked) {
      return;
    }
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    _clearConnectAttempt();
    setState(() {
      _busyPlatform = platform.apiValue;
      _attemptNotice = null;
      _youTubeChannelHint = false;
    });
    try {
      final (:link, returnTarget: acceptedReturnTarget) =
          await _createConnectLink(
        platform,
        returnTarget: returnTarget,
        isCurrent: () => _operationIsCurrent(generation, owner),
      );
      if (!_operationIsCurrent(generation, owner)) return;
      if (!isTrustedSocialConnectUrl(link.connectUrl, platform)) {
        _showMessage(_text('เปิดหน้าเชื่อมต่อไม่ได้ กรุณาลองใหม่อีกครั้ง',
            'Could not open the connection page. Please try again.'));
        return;
      }
      final nonce = link.nonce;
      final expiresAt = link.expiresAt;
      if (nonce == null ||
          !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(nonce) ||
          expiresAt == null ||
          !expiresAt.isAfter(DateTime.now())) {
        _showMessage(_text(
            'เริ่มเชื่อมต่อไม่ได้ กรุณาลองใหม่ หรือติดต่อทีมงาน',
            'Could not start the connection. Try again or contact support.'));
        return;
      }
      _pendingConnectNonce = nonce;
      _pendingConnectExpiresAt = expiresAt;
      _pendingConnectPlatform = platform;
      final bool launched;
      if (isWeb) {
        // The guide and the link request ran after the seller's Connect
        // tap, so a tab opened now could be blocked as a pop-up. Ask for one
        // more tap that opens it directly.
        if (!mounted) return;
        Future<bool>? opening;
        setState(() => _isWebOpenSheetOpen = true);
        final bool tapped;
        try {
          tapped = await showConnectWebOpenSheet(
            context: context,
            platform: platform,
            onOpen: () {
              if (!_operationIsCurrent(generation, owner)) return;
              // Set before the tab opens: the blur it causes follows at once.
              _waitingForOAuthReturn = true;
              _leftAppForOAuth = false;
              _webConnectWaiting = true;
              opening = _launchConnectTab(link.connectUri);
            },
          );
        } finally {
          if (mounted) setState(() => _isWebOpenSheetOpen = false);
        }
        if (!_operationIsCurrent(generation, owner)) return;
        final started = opening;
        if (!tapped || started == null) {
          // Closed before opening the page: nothing to wait for.
          _waitingForOAuthReturn = false;
          _leftAppForOAuth = false;
          _clearConnectAttempt();
          return;
        }
        launched = await started;
      } else {
        _waitingForOAuthReturn = true;
        _leftAppForOAuth = false;
        final customLauncher = widget.launchConnectUrl;
        launched = customLauncher != null
            ? await customLauncher(link.connectUri)
            : await launchSocialConnectUrl(
                link.connectUri,
                platform: platform,
                returnTarget: acceptedReturnTarget,
                launchAuthSession: _authSession.launch,
                canContinue: () => _operationIsCurrent(generation, owner),
              );
      }
      if (!_operationIsCurrent(generation, owner)) return;
      if (!launched) {
        _waitingForOAuthReturn = false;
        throw StateError('Could not open the social connect URL.');
      }
      // Returning is only a hint to reconcile via the authenticated API. The
      // opened app/browser and callback never prove an account was connected.
      // The guide already told the seller what to do there; coming back
      // refreshes the channels on its own.
    } on ApiException catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      _waitingForOAuthReturn = false;
      _leftAppForOAuth = false;
      _pendingOAuthRefresh = false;
      _clearConnectAttempt();
      if (isPlanPlatformNotIncluded(error)) {
        _showPlanLockedRefusal();
        return;
      }
      _showMessage(_connectAttemptErrorMessage(error) ??
          _requestErrorMessage(error, 'เชื่อมบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
              'Could not connect your account. Please try again.'));
      if (const {'SOCIAL_ACCOUNT_SET_LOCKED', 'SOCIAL_ACCOUNT_SET_INVALID'}
          .contains(error.code)) {
        // The sets changed on the server; show them as they are now.
        unawaited(_loadConnections());
      }
    } catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      _waitingForOAuthReturn = false;
      _leftAppForOAuth = false;
      _pendingOAuthRefresh = false;
      _clearConnectAttempt();
      _showMessage(_requestErrorMessage(
          error,
          'เชื่อมบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not connect your account. Please try again.'));
    } finally {
      if (_operationIsCurrent(generation, owner)) {
        setState(() => _busyPlatform = null);
        _drainOAuthRefresh();
      }
    }
  }

  /// Asks the API for [platform]'s connection link with [returnTarget], and
  /// returns the link with the target the API accepted. An API from before
  /// the iPhone targets refuses `ios`/`ios-staging`; the iPhone then asks
  /// again without one and connects through the browser as before.
  Future<({SocialConnectLinkResult link, String? returnTarget})>
      _createConnectLink(
    SocialPlatform platform, {
    required String? returnTarget,
    required bool Function() isCurrent,
  }) async {
    // The new account joins the selected set; without sets the request
    // stays exactly as before.
    final setNumber = _selectedSet?.setNumber;
    Future<SocialConnectLinkResult> create(String? target) => setNumber == null
        ? _apiClient.createSocialConnectionLink(
            platform.apiValue,
            returnTarget: target,
          )
        : _apiClient.createSocialConnectionLink(
            platform.apiValue,
            returnTarget: target,
            setNumber: setNumber,
          );
    try {
      return (link: await create(returnTarget), returnTarget: returnTarget);
    } on ApiException catch (error) {
      final iosTarget = returnTarget == 'ios' || returnTarget == 'ios-staging';
      if (!iosTarget ||
          error.code != 'SOCIAL_CONNECTION_RETURN_TARGET_INVALID' ||
          !isCurrent()) {
        rethrow;
      }
      return (link: await create(null), returnTarget: null);
    }
  }

  /// [automatic] marks a check the screen started itself while a new
  /// connection is still being finished; any other refresh starts the
  /// automatic checks over.
  Future<void> _refresh({bool automatic = false}) async {
    if (_loading || _busyPlatform != null) return;
    final generation = ++_loadGeneration;
    final owner = _ownerUserId;
    // Whether the channel of the seller's pending attempt shows connected
    // now, so its check pops only if the attempt is what connected it.
    final attemptPlatform = _pendingConnectPlatform;
    final attemptWasConnected =
        attemptPlatform != null && (_statusFor(attemptPlatform)?.usable ?? false);
    // A failed attempt changes no channel, so the channels on screen now can
    // stay on screen after it.
    final hadStatuses = _statusKnown;
    final explicitCheck = !PostDeeLayout.isWeb || _webDoneCheck;
    final youTubeHintWasShown = _youTubeChannelHint;
    _webDoneCheck = false;
    String? sentNonce;
    _justConnected = null;
    _pendingRetryTimer?.cancel();
    _pendingRetryTimer = null;
    if (!automatic) _pendingRetryCount = 0;
    setState(() {
      _loading = true;
      _statusFailure = null;
      _attemptNotice = null;
      _youTubeChannelHint = false;
      // An automatic check keeps saying the connection is being finished.
      _finishingConnection = automatic;
    });
    try {
      if (_pendingConnectNonce != null &&
          !(_pendingConnectExpiresAt?.isAfter(DateTime.now()) ?? false)) {
        _clearConnectAttempt();
        _showMessage(_text(
            'คำขอเชื่อมต่อหมดอายุ กรุณากดเชื่อมต่อช่องทางอีกครั้ง',
            'This connection request has expired. Connect the channel again.'));
      }
      final nonce = _pendingConnectNonce;
      sentNonce = nonce;
      final List<SocialConnectionResult> results;
      var consumed = false;
      if (nonce == null) {
        results = await _apiClient.refreshSocialConnections();
      } else {
        final refresh = await _apiClient.refreshSocialConnectionsWithAttempt(
          nonce: nonce,
        );
        if (!_loadIsCurrent(generation, owner)) return;
        consumed = refresh.connectAttemptConsumed;
        if (consumed) _clearConnectAttempt();
        results = refresh.connections;
      }
      if (!_loadIsCurrent(generation, owner)) return;
      var justConnected = false;
      setState(() {
        _applyConnections(results);
        _loading = false;
        _finishingConnection = false;
        _pendingRetryCount = 0;
        if (nonce != null && attemptPlatform != null) {
          justConnected =
              _markIfJustConnected(attemptPlatform, attemptWasConnected);
          _youTubeChannelHint = _youTubeChannelHintAfterCheck(attemptPlatform,
              consumed: consumed,
              explicitCheck: explicitCheck,
              wasShown: youTubeHintWasShown);
        }
      });
      if (justConnected) _showConnectedMessage(attemptPlatform!);
      widget.onConnectionsChanged?.call(_reportedConnectedCount);
    } on ApiException catch (error) {
      if (!_loadIsCurrent(generation, owner)) return;
      if (_handleFacebookPageAnswer(error)) return;
      _finishingConnection = false;
      final transferPlatform = _pendingConnectPlatform;
      if (error.code == 'SOCIAL_ACCOUNT_ALREADY_LINKED' &&
          error.transferAvailable &&
          _pendingConnectNonce != null &&
          transferPlatform != null) {
        // OAuth finished for an account another PostDee member holds. Keep
        // the nonce and the current statuses, and ask before moving it here.
        setState(() => _loading = false);
        unawaited(_offerTransfer(transferPlatform));
        return;
      }
      if (error.code == 'SOCIAL_CONNECTION_FAILED' &&
          sentNonce != null &&
          hadStatuses &&
          attemptPlatform == SocialPlatform.youtubeShorts) {
        // Linking the YouTube account failed, which a Google account with
        // no channel can cause. The channels on screen are unchanged, and
        // the attempt stays so a later refresh can still finish it.
        setState(() {
          _loading = false;
          _youTubeChannelHint = true;
        });
        return;
      }
      final attemptMessage = _connectAttemptErrorMessage(error);
      if (attemptMessage != null) {
        _clearConnectAttempt();
      }
      if (attemptMessage != null && sentNonce != null && hadStatuses) {
        // Only the attempt failed: say why above the channels it left as
        // they were, instead of hiding every channel until "Try again".
        setState(() {
          _loading = false;
          _attemptNotice = attemptMessage;
        });
        if (const {
          'SOCIAL_ACCOUNT_SET_LOCKED',
          'SOCIAL_ACCOUNT_SET_INVALID',
          'SOCIAL_ACCOUNT_SETS_INVALID'
        }.contains(error.code)) {
          // The sets changed on the server; show them as they are now.
          unawaited(_loadConnections());
        }
        return;
      }
      _setStatusUnavailable(error);
    } catch (error) {
      if (!_loadIsCurrent(generation, owner)) return;
      _finishingConnection = false;
      _setStatusUnavailable(error);
    } finally {
      if (_loadIsCurrent(generation, owner)) _drainOAuthRefresh();
    }
  }

  /// Handles the Facebook Page answers of the seller's connect attempt, from
  /// a refresh or from choosing a Page, while the current statuses stay on
  /// screen. Returns false for any other answer, which keeps its old
  /// handling.
  bool _handleFacebookPageAnswer(ApiException error) {
    final platform = _pendingConnectPlatform;
    if (_pendingConnectNonce == null || platform == null) return false;
    switch (error.code) {
      case socialFacebookPageChoiceRequiredCode:
        if (error.facebookPages.isEmpty) {
          // Nothing to choose from is the same as no Page shared.
          _finishWithoutPage(_facebookPageMissingMessage);
          return true;
        }
        _stopPendingRetries();
        setState(() => _loading = false);
        unawaited(_offerFacebookPageChoice(platform, error.facebookPages));
        return true;
      case socialConnectionPendingCode:
        setState(() => _loading = false);
        _schedulePendingRetry(error.retryAfterSeconds);
        return true;
      case socialFacebookPageMissingCode:
        _finishWithoutPage(_facebookPageMissingMessage);
        return true;
      default:
        return false;
    }
  }

  /// Ends the attempt without a Page and says why; the statuses stay.
  void _finishWithoutPage(String message) {
    _clearConnectAttempt();
    setState(() => _loading = false);
    _showMessage(message);
  }

  /// Checks the attempt again after [retryAfterSeconds] (2 to 10 seconds),
  /// at most [_maxPendingRetries] times in a row; then asks the seller to
  /// refresh. The attempt stays, so that refresh can still finish it.
  void _schedulePendingRetry(int? retryAfterSeconds) {
    _pendingRetryTimer?.cancel();
    _pendingRetryTimer = null;
    if (_pendingRetryCount >= _maxPendingRetries) {
      _pendingRetryCount = 0;
      setState(() => _finishingConnection = false);
      _showMessage(_stillFinishingMessage, tone: PostDeeToastTone.info);
      return;
    }
    _pendingRetryCount += 1;
    setState(() => _finishingConnection = true);
    final nonce = _pendingConnectNonce;
    final owner = _ownerUserId;
    final seconds = (retryAfterSeconds ?? _defaultPendingRetrySeconds)
        .clamp(_minPendingRetrySeconds, _maxPendingRetrySeconds);
    _pendingRetryTimer = Timer(Duration(seconds: seconds), () {
      _pendingRetryTimer = null;
      if (!mounted ||
          nonce != _pendingConnectNonce ||
          owner != PostDeeAuthSessionStore.instance.session.stableUserId) {
        return;
      }
      if (_loading || _busyPlatform != null) {
        // Another request is running; check once it is done.
        _pendingOAuthRefresh = true;
        _drainOAuthRefresh();
        return;
      }
      unawaited(_refresh(automatic: true));
    });
  }

  /// Lets the seller pick which of [pages] the Facebook login posts to, then
  /// finishes the attempt with that Page. Closing the sheet keeps the attempt
  /// for the next refresh, which offers the Pages again.
  Future<void> _offerFacebookPageChoice(
      SocialPlatform platform, List<SocialFacebookPageOption> pages) async {
    final nonce = _pendingConnectNonce;
    final expiresAt = _pendingConnectExpiresAt;
    if (nonce == null || _actionsLocked) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    var chooseAgain = false;
    setState(() {
      _busyPlatform = platform.apiValue;
      _isFacebookPageSheetOpen = true;
    });
    try {
      final page =
          await showFacebookPageChoiceSheet(context: context, pages: pages);
      if (!_operationIsCurrent(generation, owner)) return;
      setState(() => _isFacebookPageSheetOpen = false);
      if (page == null) return;
      if (!(expiresAt?.isAfter(DateTime.now()) ?? false)) {
        _clearConnectAttempt();
        _showMessage(_text(
            'คำขอเชื่อมต่อหมดอายุ กรุณากดเชื่อมต่อช่องทางอีกครั้ง',
            'This connection request has expired. Connect the channel again.'));
        return;
      }
      final wasConnected = _statusFor(platform)?.usable ?? false;
      final result =
          await _apiClient.chooseSocialFacebookPage(nonce: nonce, pageId: page.id);
      if (!_operationIsCurrent(generation, owner)) return;
      if (result.connectAttemptConsumed) _clearConnectAttempt();
      var justConnected = false;
      setState(() {
        _applyConnections(result.connections);
        _statusFailure = null;
        justConnected = _markIfJustConnected(platform, wasConnected);
      });
      if (justConnected) _showConnectedMessage(platform);
      widget.onConnectionsChanged?.call(_reportedConnectedCount);
    } on ApiException catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      if (error.code == socialFacebookPageInvalidCode) {
        // Keep the attempt and offer its Pages again.
        _showMessage(_facebookPageInvalidMessage);
        chooseAgain = true;
      } else if (error.code == socialConnectionPendingCode) {
        _schedulePendingRetry(error.retryAfterSeconds);
      } else if (error.code == socialFacebookPageMissingCode) {
        _clearConnectAttempt();
        _showMessage(_facebookPageMissingMessage);
      } else {
        final attemptMessage = _connectAttemptErrorMessage(error);
        if (attemptMessage != null) _clearConnectAttempt();
        _showMessage(attemptMessage ??
            _requestErrorMessage(error, _facebookPageChoiceFailedThai,
                _facebookPageChoiceFailedEnglish));
      }
    } catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      _showMessage(_requestErrorMessage(error, _facebookPageChoiceFailedThai,
          _facebookPageChoiceFailedEnglish));
    } finally {
      if (_operationIsCurrent(generation, owner)) {
        setState(() {
          _busyPlatform = null;
          _isFacebookPageSheetOpen = false;
        });
        if (chooseAgain) {
          unawaited(_refresh());
        } else {
          _drainOAuthRefresh();
        }
      }
    }
  }

  static const _maxPendingRetries = 6;
  static const _defaultPendingRetrySeconds = 3;
  static const _minPendingRetrySeconds = 2;
  static const _maxPendingRetrySeconds = 10;

  static const _facebookPageChoiceFailedThai =
      'เลือกเพจไม่สำเร็จ ลองใหม่อีกครั้ง';
  static const _facebookPageChoiceFailedEnglish =
      'Could not choose the Page. Please try again.';

  String get _facebookPageMissingMessage => _text(
      'ไม่ได้แชร์เพจ Facebook ให้ PostDee กรุณากดเชื่อมต่ออีกครั้งแล้วเลือกเพจ',
      'No Facebook Page was shared. Connect again and choose a Page.');

  /// Whether the attempt being finished is a Facebook one: only Facebook
  /// waits for its Pages. Any other platform's wait is worded neutrally.
  bool get _finishingFacebook =>
      _pendingConnectPlatform == SocialPlatform.facebookReels;

  String get _finishingConnectionTitle => _finishingFacebook
      ? _text('กำลังตั้งค่าเพจ Facebook...', 'Setting up your Facebook Page...')
      : _text('กำลังเชื่อมบัญชีให้เสร็จ...', 'Finishing the connection...');

  String get _stillFinishingMessage => _finishingFacebook
      ? _text('ยังตั้งค่าเพจ Facebook ไม่เสร็จ รอสักครู่แล้วกดรีเฟรชสถานะ',
          'Your Facebook Page is still being set up. Wait a moment, then tap refresh.')
      : _text('ยังเชื่อมบัญชีไม่เสร็จ รอสักครู่แล้วกดรีเฟรชสถานะ',
          'The connection is not finished yet. Wait a moment, then tap refresh.');

  String get _facebookPageInvalidMessage => _text(
      'เลือกเพจนี้ไม่ได้ กรุณาเลือกใหม่',
      'This Page cannot be used. Please choose again.');

  Future<void> _offerTransfer(SocialPlatform platform) async {
    final nonce = _pendingConnectNonce;
    final expiresAt = _pendingConnectExpiresAt;
    if (nonce == null || _actionsLocked) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    setState(() {
      _busyPlatform = platform.apiValue;
      _isTransferConfirmationOpen = true;
    });
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: PostDeeBalancedWrap(child: Text(_connectionsText(
              dialogContext,
              'ย้าย ${platform.label} มาที่บัญชี PostDee นี้?',
              'Move ${platform.label} to this PostDee account?'))),
          content: PostDeeBalancedWrap(child: Text(_connectionsText(
              dialogContext,
              'บัญชี ${platform.label} นี้เชื่อมกับบัญชี PostDee อื่นอยู่ '
                  'ถ้าย้ายมาที่นี่ บัญชีเดิมจะโพสต์ลงช่องทางนี้ไม่ได้ '
                  'และโพสต์ ${platform.label} ที่ตั้งเวลาไว้ในบัญชีเดิมจะถูกยกเลิก',
              'This ${platform.label} account is connected to another PostDee account. '
                  'If you move it here, that account can no longer post to it, '
                  'and its scheduled ${platform.label} posts will be canceled.'))),
          actions: [
            TextButton(
                key: const ValueKey('transfer-cancel'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: PostDeeBalancedWrap(child: Text(_connectionsText(dialogContext, 'ยกเลิก', 'Cancel')))),
            PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('transfer-confirm'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: PostDeeBalancedWrap(child: Text(_connectionsText(
                    dialogContext, 'ย้ายมาที่นี่', 'Move here'))))),
          ],
        ),
      );
      if (!_operationIsCurrent(generation, owner)) return;
      setState(() => _isTransferConfirmationOpen = false);
      if (confirmed != true) {
        _clearConnectAttempt();
        return;
      }
      if (!(expiresAt?.isAfter(DateTime.now()) ?? false)) {
        _clearConnectAttempt();
        _showMessage(_text(
            'คำขอเชื่อมต่อหมดอายุ กรุณากดเชื่อมต่อช่องทางอีกครั้ง',
            'This connection request has expired. Connect the channel again.'));
        return;
      }
      final result = await _apiClient.transferSocialConnection(nonce: nonce);
      if (!_operationIsCurrent(generation, owner)) return;
      _clearConnectAttempt();
      final wasConnected = _statusFor(platform)?.usable ?? false;
      setState(() {
        _applyConnections(result.connections);
        _statusFailure = null;
        _markIfJustConnected(platform, wasConnected);
      });
      widget.onConnectionsChanged?.call(_reportedConnectedCount);
      _showMessage(_text('ย้าย ${platform.label} มาที่บัญชี PostDee นี้แล้ว',
          'Moved ${platform.label} to this PostDee account.'),
          tone: PostDeeToastTone.success);
    } on ApiException catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      _clearConnectAttempt();
      _showMessage(_connectAttemptErrorMessage(error) ??
          _requestErrorMessage(error, 'ย้ายบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
              'Could not move the account. Please try again.'));
    } catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      _clearConnectAttempt();
      _showMessage(_requestErrorMessage(error, 'ย้ายบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not move the account. Please try again.'));
    } finally {
      if (_operationIsCurrent(generation, owner)) {
        setState(() {
          _busyPlatform = null;
          _isTransferConfirmationOpen = false;
        });
        _drainOAuthRefresh();
      }
    }
  }

  Future<void> _disconnect(SocialPlatform platform) async {
    if (_actionsLocked) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    setState(() {
      _busyPlatform = platform.apiValue;
      _isDisconnectConfirmationOpen = true;
    });
    try {
      final status = _statusFor(platform);
      final name = status?.displayName;
      // With account sets the exact account goes along; without them the
      // request stays exactly as before.
      final connectionId = _selectedSet != null ? status?.connectionId : null;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: PostDeeBalancedWrap(child: Text(_connectionsText(
              dialogContext,
              'ตัดการเชื่อมต่อ ${platform.label}?',
              'Disconnect ${platform.label}?'))),
          content: PostDeeBalancedWrap(child: Text(
            '${name == null || name.isEmpty ? platform.label : name}\n\n'
            '${_connectionsText(dialogContext, 'PostDee จะส่งโพสต์ใหม่ไปช่องทางนี้ไม่ได้จนกว่าจะเชื่อมต่ออีกครั้ง '
                'โพสต์ที่ตั้งเวลาไว้อาจส่งไม่สำเร็จ กรุณาตรวจและยกเลิกรายการที่ไม่ต้องการในปฏิทิน '
                'การตัดการเชื่อมต่อไม่ได้ยกเลิกงานที่ส่งเข้าระบบแล้ว', 'PostDee cannot send new posts to this channel until you reconnect. Scheduled posts may fail. Review the calendar and cancel any posts you no longer need. Disconnecting does not cancel jobs already submitted.')}',
          )),
          actions: [
            TextButton(
                key: const ValueKey('disconnect-cancel'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: PostDeeBalancedWrap(child: Text(_connectionsText(dialogContext, 'กลับไป', 'Back')))),
            PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('disconnect-confirm'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: PostDeeBalancedWrap(child: Text(_connectionsText(
                    dialogContext, 'ตัดการเชื่อมต่อ', 'Disconnect'))))),
          ],
        ),
      );
      if (confirmed != true || !_operationIsCurrent(generation, owner)) return;
      if (_pendingConnectPlatform == platform) _clearConnectAttempt();
      if (_justConnected?.platform == platform.apiValue) _justConnected = null;
      setState(() => _isDisconnectConfirmationOpen = false);
      if (connectionId == null) {
        await _apiClient.disconnectSocialConnection(platform.apiValue);
      } else {
        await _apiClient.disconnectSocialConnection(platform.apiValue,
            connectionId: connectionId);
      }
      if (!_operationIsCurrent(generation, owner)) return;
      await _loadConnections();
    } catch (_) {
      if (!_operationIsCurrent(generation, owner)) return;
      _showMessage(_text('ตัดการเชื่อมต่อไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not disconnect. Please try again.'));
    } finally {
      if (_operationIsCurrent(generation, owner)) {
        setState(() {
          _busyPlatform = null;
          _isDisconnectConfirmationOpen = false;
        });
        _drainOAuthRefresh();
      }
    }
  }

  String get _accountSetsChangedMessage => _text(
      'รายการบนหน้านี้ไม่เป็นปัจจุบัน กรุณารีเฟรชแล้วลองอีกครั้ง',
      'This list is out of date. Refresh and try again.');

  String get _accountSetNameInvalidMessage => _text(
      'ใช้ชื่อนี้ไม่ได้ ใช้ข้อความธรรมดาไม่เกิน $socialAccountSetNameMaxLength ตัวอักษร',
      'This name cannot be used. Use plain text up to $socialAccountSetNameMaxLength characters.');

  String _setOperationError(Object error, String thai, String english) =>
      (error is ApiException ? _connectAttemptErrorMessage(error) : null) ??
      _requestErrorMessage(error, thai, english);

  /// Makes a locked [set] active. With a one-set plan it replaces the active
  /// set; otherwise the member picks which active set to swap out, and the
  /// others keep their order ahead of [set].
  Future<void> _useSet(SocialAccountSet set) async {
    final sets = _accountSets;
    if (_actionsLocked || sets == null) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    final name = socialAccountSetLabel(context, set);
    setState(() => _busyPlatform = _setBusyKey);
    try {
      final active = sets.activeSets
          .where((candidate) => candidate.setNumber != set.setNumber)
          .toList();
      final List<int> setNumbers;
      if (sets.accountSetLimit <= 1) {
        setNumbers = [set.setNumber];
      } else if (active.length < sets.accountSetLimit) {
        setNumbers = [...active.map((a) => a.setNumber), set.setNumber];
      } else {
        setState(() => _isSetSheetOpen = true);
        final swapOut = await showSocialAccountSetChoiceSheet(
          context: context,
          sets: active,
          title: _text(
              'เลือกบัญชีที่จะพักไว้', 'Choose which account to pause'),
          subtitle: _text(
              'บัญชีที่พักไว้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้ และโพสต์ที่ตั้งเวลาไว้จะไม่ถูกส่ง จนกว่าจะเลือกกลับมาใช้',
              'The paused account stays connected, but it cannot post and its scheduled posts will not be sent until you choose it again.'),
          keyPrefix: 'profile-account-set-swap',
        );
        if (!_operationIsCurrent(generation, owner)) return;
        setState(() => _isSetSheetOpen = false);
        if (swapOut == null) return;
        setNumbers = [
          for (final candidate in active)
            if (candidate.setNumber != swapOut) candidate.setNumber,
          set.setNumber,
        ];
      }
      final results = await _apiClient.setActiveSocialAccountSets(setNumbers);
      if (!_operationIsCurrent(generation, owner)) return;
      setState(() {
        _applyConnections(results);
        _statusFailure = null;
      });
      widget.onConnectionsChanged?.call(_reportedConnectedCount);
      _showMessage(_text('ตอนนี้ $name โพสต์ได้แล้ว', '$name can post now.'),
          tone: PostDeeToastTone.success);
    } catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      _showMessage(_setOperationError(
          error,
          'เปลี่ยนบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not change the account. Please try again.'));
      unawaited(_loadConnections());
    } finally {
      if (_operationIsCurrent(generation, owner)) {
        setState(() {
          _busyPlatform = null;
          _isSetSheetOpen = false;
        });
        _drainOAuthRefresh();
      }
    }
  }

  /// Renames [set], or restores its default label.
  Future<void> _renameSet(SocialAccountSet set) async {
    if (_actionsLocked) return;
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    setState(() {
      _busyPlatform = _setBusyKey;
      _isSetSheetOpen = true;
    });
    try {
      final result = await showPostDeeSheet<_SetNameChoice>(
        context: context,
        builder: (sheetContext) => _AccountSetRenameSheet(
          initialName: set.name,
          defaultLabel: socialAccountSetDefaultLabel(context, set.setNumber),
          invalidMessage: _accountSetNameInvalidMessage,
        ),
      );
      if (!_operationIsCurrent(generation, owner)) return;
      setState(() => _isSetSheetOpen = false);
      if (result == null || result.name == set.name) return;
      final results =
          await _apiClient.renameSocialAccountSet(set.setNumber, result.name);
      if (!_operationIsCurrent(generation, owner)) return;
      setState(() {
        _applyConnections(results);
        _statusFailure = null;
      });
    } catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      _showMessage(_setOperationError(error, 'เปลี่ยนชื่อไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not rename. Please try again.'));
    } finally {
      if (_operationIsCurrent(generation, owner)) {
        setState(() {
          _busyPlatform = null;
          _isSetSheetOpen = false;
        });
        _drainOAuthRefresh();
      }
    }
  }

  ButtonStyle get _actionStyle => OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        minimumSize: const Size(48, 48),
        side: BorderSide(color: AppTheme.border),
      );

  Widget _buildAction(SocialPlatform platform) {
    if (!connectablePlatforms.contains(platform)) {
      return PostDeePressFeedback(child: OutlinedButton(
        key: ValueKey('profile-platform-soon-${platform.apiValue}'),
        onPressed: null,
        style: _actionStyle,
        child: PostDeeBalancedWrap(child: Text(_text('เร็วๆ นี้', 'Coming soon'))),
      ));
    }
    if (_platformUnavailable(platform)) return _unavailableAction(platform);

    final status = _statusFor(platform);
    final connected = status?.connected ?? false;
    final reconnect = _offersReconnect(status);
    final busy = _busyPlatform == platform.apiValue;
    // A set beyond the plan takes no new account; its banner explains why.
    if (!connected && _selectedSet?.locked == true) {
      return const SizedBox.shrink();
    }
    if (busy &&
        connected &&
        !reconnect &&
        !_isDisconnectConfirmationOpen &&
        !_isFacebookPageSheetOpen) {
      return const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    if (!_statusKnown) {
      return PostDeePressFeedback(child: OutlinedButton(
        key: ValueKey('profile-platform-status-unknown-${platform.apiValue}'),
        onPressed: null,
        style: _actionStyle,
        // Still loading: say the app is checking. After a failed check the
        // status stays unknown until the member refreshes.
        child: PostDeeBalancedWrap(child: Text(_loading
            ? _text('กำลังตรวจ...', 'Checking...')
            : _text('รอสถานะ', 'Awaiting status'))),
      ));
    }

    if (!connected && _planLocked(status)) {
      return _buildPlanLockedAction(platform);
    }

    if (connected && !reconnect) {
      return PostDeePressFeedback(child: OutlinedButton(
        key: ValueKey('profile-platform-disconnect-${platform.apiValue}'),
        onPressed: _actionsLocked ? null : () => _disconnect(platform),
        style: _actionStyle,
        child: PostDeeBalancedWrap(child: Text(_text('ตัดการเชื่อมต่อ', 'Disconnect'),
            semanticsLabel:
                '${_text('ตัดการเชื่อมต่อ', 'Disconnect')} ${platform.label}${_statusFor(platform)?.displayName == null ? '' : ' ${_statusFor(platform)!.displayName}'}')),
      ));
    }

    // Reconnecting is the ordinary connect flow; only its name differs, and
    // it names the account it replaces.
    final label = reconnect
        ? _text('เชื่อมต่อใหม่', 'Reconnect')
        : _text('เชื่อมต่อ', 'Connect');
    final account = reconnect ? status?.displayName : null;
    final foreground = AppTheme.accentCyanInk;
    // No spinner behind the transfer question, the Page list or the
    // website's open step; they are waiting for the user.
    final showSpinner = busy &&
        !_isTransferConfirmationOpen &&
        !_isFacebookPageSheetOpen &&
        !_isWebOpenSheetOpen;
    final labelText = Text(
      label,
      semanticsLabel:
          '${busy ? _text('กำลังเชื่อมต่อ', 'Connecting') : label} ${platform.label}${account == null || account.isEmpty ? '' : ' $account'}',
    );
    // A plain text button (owner decision 2026-12-01: no link icon); a
    // spinner still shows while a connection is in progress.
    return PostDeePressFeedback(child: FilledButton(
      key: ValueKey(reconnect
          ? 'profile-platform-reconnect-${platform.apiValue}'
          : 'profile-platform-connect-${platform.apiValue}'),
      onPressed: _actionsLocked ? null : () => _connect(platform),
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.sel,
        foregroundColor: foreground,
        disabledBackgroundColor: AppTheme.glassDeep,
        disabledForegroundColor: AppTheme.textMuted,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(104, 40),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: AppTheme.fontLabel,
              fontWeight: FontWeight.w600,
            ),
      ),
      // The spinner takes the label's place, so the button keeps its size;
      // the hidden label still names the action to a screen reader.
      child: Stack(alignment: Alignment.center, children: [
        Opacity(
          opacity: showSpinner ? 0 : 1,
          alwaysIncludeSemantics: true,
          child: labelText,
        ),
        if (showSpinner)
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: foreground,
            ),
          ),
      ]),
    ));
  }

  /// The width a row needs to show its action beside the channel without
  /// breaking a word: the longest word of the channel name (plus its check
  /// or warning), of the account name and of the reconnect note must fit
  /// next to the button. A narrower row puts the action under the name
  /// instead, so "Instagram" never becomes "Instagra / m" on a small phone
  /// with large text.
  double _sideBySideWidth(BuildContext context, SocialPlatform platform,
      SocialConnectionResult? status) {
    final connected = status?.connected ?? false;
    final displayName = connected ? status?.displayName : null;
    final reconnect = _offersReconnect(status);
    final scaler = MediaQuery.textScalerOf(context);
    final base = DefaultTextStyle.of(context).style;
    final direction = Directionality.of(context);
    double measure(String text, TextStyle? style, {bool longestWord = false}) {
      final painter = TextPainter(
          text: TextSpan(text: text, style: base.merge(style)),
          textDirection: direction,
          textScaler: scaler)
        ..layout();
      final width = longestWord ? painter.minIntrinsicWidth : painter.width;
      painter.dispose();
      return width;
    }

    final name = measure(
            platform.label,
            const TextStyle(
                fontSize: AppTheme.fontLabel, fontWeight: FontWeight.w700),
            longestWord: true) +
        (connected ? 6 + 16 : 0);
    final account = displayName == null || displayName.isEmpty
        ? 0.0
        : measure(displayName, const TextStyle(fontSize: AppTheme.fontCaption),
            longestWord: true);
    final noteText = _channelNote(status);
    final note = noteText != null
        ? measure(keepWordsTogether(noteText), _channelNoteStyle(status),
            longestWord: true)
        : 0.0;
    final buttonText = Theme.of(context).textTheme.labelLarge;
    // Button chrome as set in _actionStyle and the connect button below.
    final action = _platformUnavailable(platform)
        ? measure(_unavailableLabel, buttonText) + 2 * 14 + 2
        : !connected && _planLocked(status)
        ? measure(_seePlansLabel, buttonText) + 2 * 14 + 2 + 16 + 8
        : connected && !reconnect
        ? measure(_text('ตัดการเชื่อมต่อ', 'Disconnect'), buttonText) + 2 * 14 + 2
        : math.max(
            104.0,
            measure(
                    reconnect
                        ? _text('เชื่อมต่อใหม่', 'Reconnect')
                        : _text('เชื่อมต่อ', 'Connect'),
                    buttonText?.copyWith(
                        fontSize: AppTheme.fontLabel,
                        fontWeight: FontWeight.w600)) +
                12 + 16 + 8 + 12);
    return 30 + 12 + math.max(math.max(name, account), note) + 10 + action;
  }

  TextStyle get _reconnectNoteStyle => TextStyle(
      fontSize: AppTheme.fontCaption,
      fontWeight: FontWeight.w600,
      color: AppTheme.warning);

  Widget _buildRow(BuildContext context, SocialPlatform platform) {
    final status = _statusFor(platform);
    final connected = status?.connected ?? false;
    // Saved through the earlier publishing service: still named, but it
    // cannot post until it is connected again.
    final planLocked = _planLocked(status);
    final needsReconnect = !planLocked && (status?.needsReconnect ?? false);
    final note = _channelNote(status);
    final displayName = connected ? status?.displayName : null;
    final movedAwayAt = connected ? null : status?.movedAwayAt;
    final identity = Row(children: [
      SocialPlatformLogo(platform: platform, size: 30),
      const SizedBox(width: 12),
      Expanded(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Flexible(
                child: PostDeeBalancedWrap(child: Text(platform.label,
                    style: TextStyle(
                        fontSize: AppTheme.fontLabel,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary)))),
            if (planLocked) ...[
              const SizedBox(width: 6),
              _planLockIcon(platform),
            ] else if (connected) ...[
              const SizedBox(width: 6),
              if (needsReconnect)
                Icon(Icons.error_rounded,
                    key: ValueKey(
                        'profile-platform-reconnect-required-${platform.apiValue}'),
                    size: 16,
                    color: AppTheme.warning)
              else
                _ConnectedCheck(
                  // A check in another set is another check.
                  key: ValueKey(('profile-platform-check', _selectedSetNumber)),
                  platform: platform,
                  pop: _justConnected ==
                      (setNumber: _selectedSetNumber, platform: platform.apiValue),
                  onShown: () => _justConnected = null,
                ),
            ],
          ]),
          if (displayName != null && displayName.isNotEmpty)
            PostDeeBalancedWrap(child: Text(displayName,
                style:
                    TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary))),
          if (note != null)
            PostDeeBalancedWrap(child: Text(
                key: ValueKey(planLocked
                    ? 'profile-platform-plan-locked-note-${platform.apiValue}'
                    : 'profile-platform-reconnect-note-${platform.apiValue}'),
                keepWordsTogether(note),
                style: _channelNoteStyle(status))),
          if (movedAwayAt != null)
            PostDeeBalancedWrap(child: Text(
                key: ValueKey('profile-platform-moved-${platform.apiValue}'),
                _movedAwayText(context, movedAwayAt),
                style: TextStyle(
                    fontSize: AppTheme.fontCaption, color: AppTheme.textMuted))),
        ],
      )),
    ]);

    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
      child: LayoutBuilder(builder: (context, constraints) {
        // All rows share one layout: when one channel needs its action
        // under the name, every row stacks, so the list stays even.
        final stacked = constraints.maxWidth < 280 ||
            MediaQuery.textScalerOf(context).scale(13.5) > 18 ||
            connectablePlatforms.any((other) =>
                _sideBySideWidth(context, other, _statusFor(other)) >
                constraints.maxWidth);
        if (stacked) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                identity,
                const SizedBox(height: 10),
                Align(
                    alignment: Alignment.centerRight,
                    child: _buildAction(platform)),
              ]);
        }
        return Row(children: [
          Expanded(child: identity),
          const SizedBox(width: 10),
          _buildAction(platform),
        ]);
      }),
    );
  }

  /// The most accounts a member can hold.
  int get _maxSets => _extraSetsStatus?.maxSets ?? _defaultMaxAccountSets;

  /// Whether the selector shows: more than one set, or extra accounts on
  /// sale, so a member with one account sees that more exist and how to get
  /// one (buy, or a plan that can buy) even before they may buy.
  bool _showsSetSelector(SocialConnectionList sets) =>
      sets.accountSets.length > 1 || sets.extraSetsEnabled;

  /// The sheet's last row and what it does: buy more accounts while that is
  /// possible, the plans for a plan that cannot buy, or manage the purchase
  /// at the maximum. Null when none applies.
  ({AccountSetSheetFooter footer, Future<void> Function() action})?
      _setSheetFooter(SocialConnectionList sets) {
    if (_canAddSet) {
      return (
        footer: AccountSetSheetFooter(
          key: const ValueKey('profile-account-set-add'),
          label: _text('ซื้อบัญชีเพิ่ม', 'Buy more accounts'),
          detail: accountSetHoldsText(context),
          enabled: !_actionsLocked,
        ),
        action: _openExtraSets,
      );
    }
    if (!sets.extraSetsEnabled) return null;
    final status = _extraSetsStatus;
    final max = _maxSets;
    final reason = status?.ineligibleReason;
    // A plan that cannot buy is checked before the maximum: since
    // 2026-12-09 Basic and Starter have a maximum of 1, which their one
    // account already reaches, and they need a plan that can buy.
    final planCannotBuy = reason == ExtraAccountSetsIneligibleReason.basicPlan ||
        reason == ExtraAccountSetsIneligibleReason.trialOnly ||
        reason == ExtraAccountSetsIneligibleReason.planLimit;
    if (!planCannotBuy &&
        (sets.accountSetLimit >= max ||
            reason == ExtraAccountSetsIneligibleReason.atMaximum)) {
      return (
        footer: AccountSetSheetFooter(
          key: const ValueKey('profile-account-set-manage'),
          label: _text('ครบ $max บัญชีแล้ว จัดการการซื้อ',
              'You have all $max accounts · Manage purchase'),
        ),
        // Google Play's subscription page can only cancel, so a member
        // who can lower the number does it in PostDee (release review
        // 2026-12-10); otherwise the store's page.
        action: () async {
          if (_canLowerExtraSets) {
            await _openExtraSets();
          } else {
            await _manageStoreSubscription();
          }
        },
      );
    }
    // Without the billing answer (still loading or failed), a member below
    // the most accounts who cannot buy is on a plan that cannot buy.
    if (status == null || planCannotBuy) {
      // A Pro or Business plan not paid for (an admin trial) already is
      // "Pro or higher": it buys a plan first (owner, 2026-12-13).
      final unpaid = extraAccountsNeedPaidPlan(status);
      return (
        footer: AccountSetSheetFooter(
          key: const ValueKey('profile-account-set-subscribe'),
          label: unpaid
              ? accountSetPlanFirstText(context)
              : _text('สมัคร Pro ขึ้นไปเพื่อซื้อบัญชีเพิ่ม',
                  'Subscribe to Pro or higher to buy more accounts'),
          detail: unpaid ? accountSetUnpaidPlanText(context) : null,
          enabled: _busyPlatform == null,
        ),
        action: _openPlans,
      );
    }
    return null;
  }

  /// Opens "เลือกบัญชี" and shows the chosen set, or runs the sheet's last
  /// row once the sheet has closed.
  Future<void> _openSetPicker(SocialConnectionList sets) async {
    if (_busyPlatform != null) return;
    final generation = _operationGeneration;
    final owner = _ownerUserId;
    final footer = _setSheetFooter(sets);
    final choice = await showAccountSetPickerSheet(
      context: context,
      sets: sets.accountSets,
      selectedSetNumber: _selectedSetNumber,
      keyPrefix: 'profile-account-set',
      footer: footer?.footer,
    );
    if (choice == null || !_operationIsCurrent(generation, owner)) return;
    if (choice.footer) {
      if (footer != null) await footer.action();
      return;
    }
    final setNumber = choice.setNumber;
    if (setNumber == null ||
        _busyPlatform != null ||
        _accountSets?.setNumbered(setNumber) == null) {
      return;
    }
    setState(() {
      _selectedSetNumber = setNumber;
      _justConnected = null;
    });
  }

  /// Shows account [setNumber], as choosing it in the account sheet does.
  /// Used by the website's account tabs.
  void _selectSetTab(int setNumber) {
    if (_busyPlatform != null ||
        setNumber == _selectedSetNumber ||
        _accountSets?.setNumbered(setNumber) == null) {
      return;
    }
    setState(() {
      _selectedSetNumber = setNumber;
      _justConnected = null;
    });
  }

  Widget _buildSetSelector(SocialConnectionList sets) {
    final selected = _selectedSet ?? sets.accountSets.first;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: AppTheme.border),
            ),
            child: AccountSetSelectorTile(
              key: const ValueKey('profile-account-set-selector'),
              set: selected,
              lockKey: const ValueKey('profile-account-set-selected-locked'),
              // The summary card below is the screen's one connection count.
              showChannelIcons: true,
              channelKeyPrefix: 'profile-account-set-selector-channel',
              onTap: _busyPlatform != null ? null : () => _openSetPicker(sets),
            ),
          ),
        ),
        // An empty set beyond the plan can hold nothing, so it has nothing
        // to name; a locked set that still holds accounts keeps the action.
        if (!(selected.locked && !selected.hasAccounts))
          IconButton(
            key: const ValueKey('profile-account-set-rename'),
            onPressed: _actionsLocked ? null : () => _renameSet(selected),
            icon: const Icon(Icons.edit_outlined, size: 20),
            tooltip: _text('เปลี่ยนชื่อบัญชี', 'Rename account'),
          ),
      ],
    );
  }

  /// "ใช้อยู่ 2 จาก 3 บัญชี": accounts that may post and hold a channel, of
  /// the accounts the member may use.
  Widget _buildSetUsage(SocialConnectionList sets) {
    final used = sets.activeSets.where((set) => set.hasAccounts).length;
    final limit = sets.accountSetLimit;
    return PostDeeBalancedWrap(child: Text(
      keepWordsTogether(_text(
          'ใช้อยู่ $used จาก $limit บัญชี', 'Using $used of $limit accounts')),
      key: const ValueKey('profile-account-set-usage'),
      style: AppTheme.captionText,
    ));
  }

  /// The notice for a selected set beyond the plan. A set holding channels
  /// can be used instead of another; plans no longer include more than one
  /// account, so the way to another account is buying one.
  Widget _buildLockedSetNotice(SocialAccountSet set) {
    final hasAccounts = set.hasAccounts;
    // While extra accounts are on sale the card also offers to buy one.
    final canAdd = _canAddSet;
    final title = hasAccounts
        ? _text('บัญชีนี้ล็อกอยู่ เพราะเกินจำนวนในแพ็กเกจ',
            'This account is locked: your plan covers fewer accounts')
        : canAdd
            ? _text('ซื้อบัญชีเพิ่มเพื่อใช้บัญชีนี้',
                'Buy another account to use this one')
            : _text('บัญชีนี้ยังใช้ไม่ได้', 'This account cannot be used yet');
    final body = hasAccounts
        ? canAdd
            ? _text(
                'ช่องทางในบัญชีนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้ และโพสต์ที่ตั้งเวลาไว้จะไม่ถูกส่ง จนกว่าจะซื้อบัญชีเพิ่ม หรือเลือกใช้บัญชีนี้แทนบัญชีอื่น',
                'Its channels stay connected, but they cannot post and scheduled posts will not be sent until you buy another account or use this account instead of another.')
            : _text(
                'ช่องทางในบัญชีนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้ และโพสต์ที่ตั้งเวลาไว้จะไม่ถูกส่ง จนกว่าจะเลือกใช้บัญชีนี้แทนบัญชีอื่น',
                'Its channels stay connected, but they cannot post and scheduled posts will not be sent until you use this account instead of another.')
        : canAdd
            ? _text(
                'ซื้อบัญชีเพิ่มเพื่อเชื่อม TikTok, YouTube, Instagram, Facebook และ Threads อีกบัญชี',
                'Buy another account to connect another TikTok, YouTube, Instagram, Facebook and Threads.')
            : _text(
                'บัญชีเพิ่มซื้อได้ในแพ็กเกจ Pro ขึ้นไป แต่ละบัญชีเชื่อม TikTok, YouTube, Instagram, Facebook และ Threads',
                'More accounts can be bought on Pro or higher. Each account connects TikTok, YouTube, Instagram, Facebook and Threads.');
    const plansKey = ValueKey('profile-account-set-plans');
    final onPlans = _busyPlatform != null ? null : _openPlans;
    final plansLabel = Text(_text('ดูแพ็กเกจ', 'See plans'));
    const addKey = ValueKey('profile-account-set-locked-add');
    final onAdd = _actionsLocked ? null : _openExtraSets;
    final addLabel = Text(_text('ซื้อบัญชีเพิ่ม', 'Buy more accounts'));
    // One outlined action per card: "use this account instead" when the set
    // holds channels, else "buy more accounts" when on sale, else the plans.
    final plansIsCardButton = !hasAccounts && !canAdd;
    return DecoratedBox(
      key: ValueKey('profile-account-set-locked-notice-${set.setNumber}'),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.lock_outline_rounded,
                  size: 20, color: AppTheme.textSecondary),
              const SizedBox(width: AppTheme.spaceSm),
              Expanded(
                  child: PostDeeBalancedWrap(child: Text(keepWordsTogether(title),
                      style: AppTheme.bodyStrong))),
            ]),
            const SizedBox(height: AppTheme.spaceXs),
            PostDeeBalancedWrap(child: Text(keepWordsTogether(body), style: AppTheme.captionText)),
            const SizedBox(height: AppTheme.spaceMd),
            Wrap(
              spacing: AppTheme.spaceSm,
              runSpacing: AppTheme.spaceXs,
              children: [
                if (hasAccounts)
                  PostDeePressFeedback(
                    child: OutlinedButton(
                      key: const ValueKey('profile-account-set-use'),
                      onPressed: _actionsLocked ? null : () => _useSet(set),
                      child: PostDeeBalancedWrap(child: Text(_text(
                          'ใช้บัญชีนี้แทน', 'Use this account instead'))),
                    ),
                  ),
                if (canAdd && hasAccounts)
                  TextButton(key: addKey, onPressed: onAdd, child: addLabel)
                else if (canAdd)
                  PostDeePressFeedback(
                    child: OutlinedButton(
                        key: addKey, onPressed: onAdd, child: addLabel),
                  ),
                // Next to another action it is the quiet second action;
                // alone it is the card's button, with visible edges so the
                // card does not end in empty space.
                if (plansIsCardButton)
                  PostDeePressFeedback(
                    child: OutlinedButton(
                        key: plansKey, onPressed: onPlans, child: plansLabel),
                  )
                else
                  TextButton(
                      key: plansKey, onPressed: onPlans, child: plansLabel),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _movedAwayText(BuildContext context, DateTime movedAt) {
    final date = postDeeDate(movedAt, languageCode: postDeeLanguageCode(context));
    return _text('ย้ายไปบัญชี PostDee อื่นเมื่อ $date',
        'Moved to another PostDee account on $date');
  }

  /// One line per standing cleanup warning; the inactive-account warning
  /// covers every set, so it shows once.
  List<String> _cleanupWarningTexts() {
    final languageCode = postDeeLanguageCode(context);
    final texts = <String>[];
    var inactiveShown = false;
    for (final warning in _cleanupWarnings) {
      final date = postDeeDate(warning.deleteAfter, languageCode: languageCode);
      final setName = _accountSets?.setNumbered(warning.setNumber)?.name ??
          socialAccountSetDefaultLabel(context, warning.setNumber);
      switch (warning.reason) {
        case SocialAccountSetCleanupReason.inactive:
          if (inactiveShown) continue;
          inactiveShown = true;
          texts.add(_text(
              'ช่องทางที่เชื่อมไว้จะถูกตัดการเชื่อมต่อตั้งแต่ $date เพราะไม่ได้ใช้ PostDee มาสักพัก ใช้งานแอปต่อเพื่อเก็บไว้',
              "Your connected channels will be disconnected on $date because PostDee wasn't used for a while. Keep using the app to keep them."));
        case SocialAccountSetCleanupReason.setLocked:
          texts.add(_text(
              'ช่องทางใน $setName จะถูกตัดการเชื่อมต่อตั้งแต่ $date เพราะเกินจำนวนที่แพ็กเกจปัจจุบันใช้ได้ ต่ออายุแพ็กเกจเพื่อเก็บไว้',
              'Channels in $setName will be disconnected on $date because this account is locked under your current plan. Renew your plan to keep them.'));
        case SocialAccountSetCleanupReason.connectionsUnhealthy:
          texts.add(_text(
              'ช่องทางใน $setName หลุดการเชื่อมต่อ และจะถูกนำออกตั้งแต่ $date เชื่อมต่ออีกครั้งเพื่อเก็บไว้',
              'Channels in $setName lost their connection and will be removed on $date. Reconnect them to keep them.'));
        case SocialAccountSetCleanupReason.extraSetEnded:
          texts.add(_text(
              'ช่องทางใน $setName จะถูกตัดการเชื่อมต่อตั้งแต่ $date เพราะบัญชีที่ซื้อเพิ่มสิ้นสุดแล้ว ซื้อบัญชีเพิ่มอีกครั้งเพื่อเก็บไว้',
              'Channels in $setName will be disconnected on $date because the extra account you bought has ended. Buy it again to keep them.'));
      }
    }
    return texts;
  }

  /// The notices about what the member pays for extra sets, most urgent
  /// first. Empty while extra sets are off or their status is unknown.
  List<Widget> _extraSetsNotices(SocialConnectionList sets) {
    final status = _extraSetsStatus;
    if (!sets.extraSetsEnabled || status == null) return const [];
    final languageCode = postDeeLanguageCode(context);
    final subscription = status.subscription;
    final notices = <Widget>[];
    final manageLabel = _text('จัดการ', 'Manage');
    final onManage = _manageStoreSubscription;
    if (subscription?.status ==
        ExtraAccountSetsSubscriptionStatus.billingIssue) {
      notices.add(PostDeeNotice(
        key: const ValueKey('connections-extra-sets-billing-issue'),
        message: keepWordsTogether(_text(
            'ร้านค้าแอปเก็บเงินค่าบัญชีที่ซื้อเพิ่มไม่สำเร็จ กรุณาอัปเดตวิธีชำระเงินในร้านค้าแอป เพื่อให้บัญชีเหล่านี้ใช้ต่อได้',
            'The app store could not take the payment for your extra accounts. Update your payment method there to keep them.')),
        icon: Icons.credit_card_off_outlined,
        color: AppTheme.warning,
        actionLabel: manageLabel,
        onAction: onManage,
      ));
    }
    final unused = status.unusedPaidSets;
    if (unused > 0 &&
        status.boughtSets == 0 &&
        status.ineligibleReason == ExtraAccountSetsIneligibleReason.basicPlan) {
      notices.add(PostDeeNotice(
        key: const ValueKey('connections-extra-sets-paid-on-basic'),
        message: keepWordsTogether(_text(
            'คุณยังจ่ายค่าบัญชีที่ซื้อเพิ่ม ${status.paidSets} บัญชี แต่แพ็กเกจ Basic ใช้บัญชีที่ซื้อเพิ่มไม่ได้ สมัคร Pro ขึ้นไปเพื่อใช้ต่อ หรือยกเลิกในร้านค้าแอป',
            'You still pay for ${status.paidSets} extra accounts, but the Basic plan cannot use them. Subscribe to Pro or higher to use them, or cancel in the app store.')),
        icon: Icons.info_outline,
        color: AppTheme.warning,
        actionLabel: manageLabel,
        onAction: onManage,
      ));
    } else if (unused > 0 &&
        status.boughtSets == 0 &&
        status.ineligibleReason == ExtraAccountSetsIneligibleReason.planLimit) {
      // Starter cannot use bought accounts since 2026-12-09; the store still
      // charges for the ones bought before.
      notices.add(PostDeeNotice(
        key: const ValueKey('connections-extra-sets-paid-on-plan-limit'),
        message: keepWordsTogether(_text(
            'คุณยังจ่ายค่าบัญชีที่ซื้อเพิ่ม ${status.paidSets} บัญชี แต่แพ็กเกจ Starter ใช้บัญชีที่ซื้อเพิ่มไม่ได้ อัปเกรดเป็น Pro ขึ้นไปเพื่อใช้ต่อ หรือยกเลิกในร้านค้าแอป',
            'You still pay for ${status.paidSets} extra accounts, but the Starter plan cannot use them. Upgrade to Pro or higher to use them, or cancel in the app store.')),
        icon: Icons.info_outline,
        color: AppTheme.warning,
        actionLabel: manageLabel,
        onAction: onManage,
      ));
    } else if (unused > 0) {
      // Google Play's subscription page can only cancel (release review
      // 2026-12-10): the number is lowered in PostDee when the server lists
      // lower quantities; otherwise cancelling in the store stops the charge.
      final canLower = _canLowerExtraSets;
      // The store it was bought in when the server names it, else this
      // device's store.
      final store = switch (subscription?.store) {
        'APP_STORE' || 'MAC_APP_STORE' => 'App Store',
        'PLAY_STORE' => 'Google Play',
        _ => Theme.of(context).platform == TargetPlatform.iOS
            ? 'App Store'
            : 'Google Play',
      };
      notices.add(PostDeeNotice(
        key: const ValueKey('connections-extra-sets-above-max'),
        message: keepWordsTogether(canLower
            ? _text(
                'คุณจ่ายค่าบัญชีที่ซื้อเพิ่ม ${status.paidSets} บัญชี แต่ใช้ได้ ${status.boughtSets} บัญชี เพราะมีได้สูงสุด ${status.maxSets} บัญชี ลดจำนวนได้ใน PostDee โดยจะเริ่มในรอบบิลถัดไป',
                'You pay for ${status.paidSets} extra accounts but can use ${status.boughtSets}, because the maximum is ${status.maxSets} accounts. Lower the number in PostDee; it changes at your next renewal.')
            : _text(
                'คุณจ่ายค่าบัญชีที่ซื้อเพิ่ม ${status.paidSets} บัญชี แต่ใช้ได้ ${status.boughtSets} บัญชี เพราะมีได้สูงสุด ${status.maxSets} บัญชี หากไม่ต้องการจ่ายต่อ ยกเลิกการสมัครบัญชีที่ซื้อเพิ่มได้ในหน้าการสมัครของ $store',
                'You pay for ${status.paidSets} extra accounts but can use ${status.boughtSets}, because the maximum is ${status.maxSets} accounts. To stop paying, cancel the extra-accounts subscription in your $store subscriptions.')),
        icon: Icons.info_outline,
        color: AppTheme.warning,
        actionLabel: canLower ? _text('เปลี่ยน', 'Change') : manageLabel,
        onAction: canLower ? (_actionsLocked ? null : _openExtraSets) : onManage,
      ));
    }
    final periodEnd = subscription?.periodEnd;
    final endingWarned = _cleanupWarnings.any((warning) =>
        warning.reason == SocialAccountSetCleanupReason.extraSetEnded);
    if (subscription != null &&
        subscription.status == ExtraAccountSetsSubscriptionStatus.active &&
        !subscription.willRenew &&
        periodEnd != null &&
        periodEnd.isAfter(DateTime.now()) &&
        !endingWarned) {
      final date = postDeeDate(periodEnd, languageCode: languageCode);
      notices.add(PostDeeNotice(
        key: const ValueKey('connections-extra-sets-ending'),
        message: keepWordsTogether(_text(
            'บัญชีที่ซื้อเพิ่มจะไม่ต่ออายุ ใช้ได้ถึง $date',
            'Your extra accounts will not renew. They stay available until $date.')),
        icon: Icons.event_outlined,
        color: AppTheme.warning,
        subtle: true,
      ));
    }
    return notices;
  }

  /// The website's wait for the connection tab: what to do there, a way to
  /// check now when no tab change was reported, and a way to stop waiting.
  Widget _buildWebConnectWait(SocialPlatform platform) {
    final checking = _loading || _busyPlatform != null || _finishingConnection;
    return DecoratedBox(
      key: const ValueKey('connections-web-waiting'),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeBalancedWrap(child: Text(
              keepWordsTogether(_text('รอเชื่อมต่อ ${platform.label}',
                  'Waiting for ${platform.label} to connect')),
              style: AppTheme.bodyStrong,
            )),
            const SizedBox(height: AppTheme.spaceXs),
            PostDeeBalancedWrap(child: Text(keepWordsTogether(connectWebReturnHint(context)),
                style: AppTheme.labelText)),
            const SizedBox(height: AppTheme.spaceMd),
            Wrap(
              spacing: AppTheme.spaceSm,
              runSpacing: AppTheme.spaceSm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PostDeePressFeedback(
                  child: FilledButton(
                    key: const ValueKey('connections-web-done'),
                    onPressed: checking ? null : _webConnectDone,
                    child: PostDeeBalancedWrap(child: Text(
                        _text('เชื่อมต่อเสร็จแล้ว', 'Done connecting'))),
                  ),
                ),
                TextButton(
                  key: const ValueKey('connections-web-cancel'),
                  onPressed: _loading ? null : _cancelWebConnect,
                  child: PostDeeBalancedWrap(child: Text(_text('ยกเลิก', 'Cancel'))),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.webLayout) return _ConnectionsWebLayout(state: this);
    final platforms = connectablePlatforms.toList();
    final sets = _statusKnown ? _accountSets : null;
    final selectedSet = sets == null ? null : _selectedSet;
    // An empty set beyond the plan has nothing to list or connect.
    final showsChannels = !(selectedSet != null &&
        selectedSet.locked &&
        !selectedSet.hasAccounts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_showsPlanChangeIntro) ...[
          _buildPlanChangeIntro(),
          const SizedBox(height: AppTheme.spaceMd),
        ],
        for (final (index, text) in _cleanupWarningTexts().indexed) ...[
          PostDeeNotice(
            key: ValueKey('connections-cleanup-warning-$index'),
            message: text,
            icon: Icons.link_off,
            color: AppTheme.warning,
          ),
          const SizedBox(height: AppTheme.spaceMd),
        ],
        if (sets != null)
          for (final notice in _extraSetsNotices(sets)) ...[
            notice,
            const SizedBox(height: AppTheme.spaceMd),
          ],
        if (sets != null && _showsSetSelector(sets)) ...[
          _buildSetSelector(sets),
          const SizedBox(height: AppTheme.spaceXs),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppTheme.spaceXs),
            child: _buildSetUsage(sets),
          ),
          const SizedBox(height: AppTheme.spaceMd),
        ],
        // One plain summary card with the only connection count on screen.
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppTheme.glass,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: AppTheme.border),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                AppTheme.spaceLg, AppTheme.spaceMd, AppTheme.spaceXs,
                AppTheme.spaceMd),
            // Owner decision 2026-12-01: no decorative icon chip.
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PostDeeBalancedWrap(child: Text(
                        keepWordsTogether(_finishingConnection
                            ? _finishingConnectionTitle
                            : _loading
                            ? _text('กำลังตรวจสอบช่องทาง...',
                                'Checking channels...')
                            : _statusError != null
                                ? _text('ตรวจสอบช่องทางไม่ได้',
                                    'Could not verify channels')
                                : _text(
                                    'เชื่อมต่อแล้ว $_connectedCount/$_listedPlatformCount ช่องทาง',
                                    'Connected $_connectedCount/$_listedPlatformCount channels')),
                        style: AppTheme.bodyStrong,
                      )),
                      if (_statusError != null) ...[
                        const SizedBox(height: 2),
                        PostDeeBalancedWrap(child: Text(_statusError!, style: AppTheme.labelText)),
                      ] else if (_attemptNotice != null && !_loading) ...[
                        const SizedBox(height: 2),
                        PostDeeBalancedWrap(child: Text(_attemptNotice!,
                            key: const ValueKey('profile-platforms-attempt-notice'),
                            style: AppTheme.labelText)),
                      ],
                    ],
                  ),
                ),
                // A set action shows progress here, but not behind a sheet
                // that is waiting for the member.
                if (_loading ||
                    _finishingConnection ||
                    (_busyPlatform == _setBusyKey && !_isSetSheetOpen))
                  const Padding(
                    key: ValueKey('profile-platforms-progress'),
                    padding: EdgeInsets.all(AppTheme.spaceMd),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  IconButton(
                    key: const ValueKey('profile-platforms-refresh'),
                    onPressed: _actionsLocked ? null : _refresh,
                    icon: const Icon(Icons.refresh, size: 20),
                    tooltip: _text(
                        'รีเฟรชสถานะการเชื่อม', 'Refresh connection status'),
                  ),
              ],
            ),
          ),
        ),
        if (_statusError != null) ...[
          const SizedBox(height: AppTheme.spaceSm),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const ValueKey('profile-platforms-retry'),
              onPressed: _loadConnections,
              child: PostDeeBalancedWrap(child: Text(_text('ลองใหม่', 'Try again'))),
            ),
          ),
        ],
        if (_youTubeChannelHint && !_loading) ...[
          const SizedBox(height: AppTheme.spaceMd),
          _buildYouTubeChannelHint(),
        ],
        if (_webAwaitingReturn && _pendingConnectPlatform != null) ...[
          const SizedBox(height: AppTheme.spaceMd),
          _buildWebConnectWait(_pendingConnectPlatform!),
        ],
        if (selectedSet != null && selectedSet.locked) ...[
          const SizedBox(height: AppTheme.spaceMd),
          _buildLockedSetNotice(selectedSet),
        ],
        if (showsChannels) ...[
          const SizedBox(height: AppTheme.spaceXl),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppTheme.spaceXs),
            child: PostDeeBalancedWrap(child: Text(
              _text('ช่องทางโซเชียล', 'Social channels'),
              style: AppTheme.labelText.copyWith(fontWeight: FontWeight.w600),
            )),
          ),
          const SizedBox(height: AppTheme.spaceSm),
          // All channels in one grouped list with dividers.
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              children: [
                for (var index = 0; index < platforms.length; index++) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: AppTheme.spaceLg,
                      endIndent: AppTheme.spaceLg,
                      color: AppTheme.borderSoft,
                    ),
                  _buildRow(context, platforms[index]),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: AppTheme.spaceLg),
        // One quiet sentence (owner decision 2026-12-01: no shield icon and
        // no bold heading above it).
        Padding(
          key: const ValueKey('profile-social-oauth-security-note'),
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceXs),
          child: PostDeeBalancedWrap(child: Text(
            _text(
                'คุณเข้าสู่ระบบในหน้าของแพลตฟอร์มเอง PostDee ไม่เห็นรหัสผ่านของคุณ',
                'You sign in on the platform\'s own page. PostDee never sees your password.'),
            style: AppTheme.captionText,
          )),
        ),
      ],
    );
  }
}

String _connectionsText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// The check beside a connected channel. When [pop] is true as it first
/// appears it pops in once; later builds neither replay nor cut that short,
/// and a check built again later (after a refresh) simply shows.
class _ConnectedCheck extends StatefulWidget {
  const _ConnectedCheck({
    super.key,
    required this.platform,
    required this.pop,
    required this.onShown,
  });

  final SocialPlatform platform;
  final bool pop;

  /// Called once when a popping check is first built, so the screen's mark
  /// is used up and a rebuilt row does not pop again.
  final VoidCallback onShown;

  @override
  State<_ConnectedCheck> createState() => _ConnectedCheckState();
}

class _ConnectedCheckState extends State<_ConnectedCheck> {
  late final bool _pop;

  @override
  void initState() {
    super.initState();
    _pop = widget.pop;
    if (_pop) widget.onShown();
  }

  @override
  Widget build(BuildContext context) {
    final check = Icon(Icons.check_circle,
        key: ValueKey('profile-platform-connected-${widget.platform.apiValue}'),
        size: 16,
        color: AppTheme.accentCyanInk);
    return _pop ? PostDeeSpringPop(child: check) : check;
  }
}

/// Marks the screen busy with an account set action rather than a channel.
const _setBusyKey = 'ACCOUNT_SET';

/// The most accounts a member can hold when the billing answer is unknown.
const _defaultMaxAccountSets = 10;

/// The rename sheet's answer: a new name, or null for the default label.
class _SetNameChoice {
  const _SetNameChoice(this.name);
  final String? name;
}

final _setNameControlCharacters = RegExp(r'[\u0000-\u001F\u007F]');

class _AccountSetRenameSheet extends StatefulWidget {
  const _AccountSetRenameSheet({
    required this.initialName,
    required this.defaultLabel,
    required this.invalidMessage,
  });

  final String? initialName;
  final String defaultLabel;
  final String invalidMessage;

  @override
  State<_AccountSetRenameSheet> createState() => _AccountSetRenameSheetState();
}

class _AccountSetRenameSheetState extends State<_AccountSetRenameSheet> {
  late final _controller = TextEditingController(text: widget.initialName);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();
    if (name.length > socialAccountSetNameMaxLength ||
        _setNameControlCharacters.hasMatch(name)) {
      setState(() => _error = widget.invalidMessage);
      return;
    }
    Navigator.of(context).pop(_SetNameChoice(name.isEmpty ? null : name));
  }

  @override
  Widget build(BuildContext context) {
    String text(String thai, String english) =>
        _connectionsText(context, thai, english);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const ValueKey('account-set-rename-sheet'),
        padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom + AppTheme.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostDeeSheetHeader(
              title: text('เปลี่ยนชื่อบัญชี', 'Rename account'),
              subtitle: text('ตั้งชื่อให้จำง่าย เช่น ชื่อร้านหรือแบรนด์',
                  'Pick a name that is easy to recognise, such as a shop or brand name.'),
              subtitleMaxLines: null,
              closeKey: const ValueKey('account-set-rename-close'),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('account-set-rename-field'),
                    controller: _controller,
                    autofocus: true,
                    maxLength: socialAccountSetNameMaxLength,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _save(),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    decoration: InputDecoration(
                      labelText: text('ชื่อบัญชี', 'Account name'),
                      hintText: widget.defaultLabel,
                      errorText: _error,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spaceMd),
                  PostDeePressFeedback(
                    child: FilledButton(
                      key: const ValueKey('account-set-rename-save'),
                      onPressed: _save,
                      child: PostDeeBalancedWrap(child: Text(text('บันทึก', 'Save'))),
                    ),
                  ),
                  if (widget.initialName != null) ...[
                    const SizedBox(height: AppTheme.spaceXs),
                    TextButton(
                      key: const ValueKey('account-set-rename-reset'),
                      onPressed: () =>
                          Navigator.of(context).pop(const _SetNameChoice(null)),
                      child: PostDeeBalancedWrap(child: Text(text('ใช้ชื่อเริ่มต้น', 'Use the default name'))),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
