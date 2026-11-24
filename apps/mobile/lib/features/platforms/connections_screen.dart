import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/localization/postdee_text.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_session.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../billing/paywall_screen.dart';
import '../billing/store_extra_account_sets_service.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_spring_motion.dart';
import 'extra_account_sets_sheet.dart';
import 'facebook_page_choice_sheet.dart';
import 'social_account_choice_sheet.dart';
import 'social_platform.dart';
import 'social_platform_logo.dart';

/// The API's social-connect return target for this build, or null when the
/// platform does not opt in. It must match the scheme the Android package
/// listens on: release is the Production package (`postdee`), while debug and
/// profile are both the Staging package (`postdee-staging`), so it follows
/// [kReleaseMode]. A debug-mode check would send profile Staging builds back
/// to the Production scheme.
@visibleForTesting
String? socialConnectReturnTarget({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  bool isReleaseMode = kReleaseMode,
}) {
  if (isWeb || (platform ?? defaultTargetPlatform) != TargetPlatform.android) {
    return null;
  }
  return isReleaseMode ? 'android' : 'android-staging';
}

typedef ConnectUrlLauncher = Future<bool> Function(Uri uri);

/// Opens the plans screen from an account set that is over the plan.
typedef ConnectionsPlansOpener = Future<void> Function(BuildContext context);
typedef SocialConnectBrowserLauncher = Future<bool> Function(
  Uri uri, {
  required LaunchMode mode,
  required BrowserConfiguration browserConfiguration,
});
typedef SocialConnectCustomTabLauncher = Future<bool> Function(Uri uri);

const MethodChannel _secureCustomTabsChannel = MethodChannel(
  'com.postdee.postdee_mobile/secure_custom_tabs',
);

Future<bool> _launchNativeAndroidCustomTab(Uri uri) async =>
    await _secureCustomTabsChannel.invokeMethod<bool>(
      'launch',
      {'url': uri.toString()},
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
/// first; otherwise use a secure Android Custom Tab or the system browser.
Future<bool> launchSocialConnectUrl(
  Uri uri, {
  SocialConnectBrowserLauncher? launch,
  SocialConnectCustomTabLauncher? launchCustomTab,
  bool? preferAndroidCustomTab,
  bool Function()? canContinue,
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
  final shouldPreferAndroidCustomTab = preferAndroidCustomTab ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);
  if (shouldPreferAndroidCustomTab) {
    try {
      final opened = await (launchCustomTab ?? _launchNativeAndroidCustomTab)(
        uri,
      );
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
const List<SocialPlatform> connectablePlatforms = [
  SocialPlatform.tiktok,
  SocialPlatform.youtubeShorts,
  SocialPlatform.instagramReels,
  SocialPlatform.facebookReels,
];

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
  });

  final PostDeeApiClient? apiClient;
  final ConnectUrlLauncher? launchConnectUrl;
  final ValueChanged<int>? onConnectionsChanged;
  final ConnectionsPlansOpener? openPlans;
  final StoreExtraAccountSetsService? extraAccountSetsService;
  final StoreManagementLauncher? launchStoreManagement;

  @override
  Widget build(BuildContext context) {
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
  });

  final PostDeeApiClient? apiClient;
  final ConnectUrlLauncher? launchConnectUrl;
  final ValueChanged<int>? onConnectionsChanged;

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
  Map<String, int>? _accountSetsByPlan;
  bool _accountSetsByPlanRequested = false;
  bool _isSetSheetOpen = false;
  bool _loading = true;
  Object? _statusFailure;
  String? _busyPlatform;
  bool _isDisconnectConfirmationOpen = false;
  bool _isTransferConfirmationOpen = false;
  bool _isFacebookPageSheetOpen = false;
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
  String? _ownerUserId;
  // The row whose check pops in when it next appears: set only when the
  // seller's own connect attempt or account move turns that row connected,
  // and used up by the first check built for it.
  ({int? setNumber, String platform})? _justConnected;
  int _loadGeneration = 0;
  int _operationGeneration = 0;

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
          Object error, String thaiFallback, String englishFallback) =>
      apiErrorMessage(error,
          languageCode: postDeeLanguageCode(context),
          fallbackMessage: _text(thaiFallback, englishFallback));

  @override
  void initState() {
    super.initState();
    _ownerUserId = PostDeeAuthSessionStore.instance.session.stableUserId;
    PostDeeAuthSessionStore.instance.addListener(_handleOwnerChanged);
    WidgetsBinding.instance.addObserver(this);
    _loadConnections();
  }

  @override
  void dispose() {
    _pendingRetryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance.removeListener(_handleOwnerChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_waitingForOAuthReturn) return;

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
      _accountSetsByPlan = null;
      _accountSetsByPlanRequested = false;
      _busyPlatform = null;
      _isDisconnectConfirmationOpen = false;
      _isTransferConfirmationOpen = false;
      _isFacebookPageSheetOpen = false;
      _isSetSheetOpen = false;
      _loading = false;
      _statusFailure = _ConnectionStatusFailure.ownerChanged;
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
    } catch (error) {
      if (!_loadIsCurrent(generation, owner)) return;
      _setStatusUnavailable(error);
    } finally {
      if (_loadIsCurrent(generation, owner)) _drainOAuthRefresh();
    }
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
    if (!_accountSetsByPlanRequested) {
      _accountSetsByPlanRequested = true;
      unawaited(_loadAccountSetsByPlan());
    }
  }

  /// Reads which plan opens each set, for the hint on a set beyond the plan.
  /// Best effort: without it the hint names no plan.
  Future<void> _loadAccountSetsByPlan() async {
    final owner = _ownerUserId;
    try {
      final subscription = await _apiClient.loadCurrentSubscription();
      if (!mounted ||
          owner != PostDeeAuthSessionStore.instance.session.stableUserId) {
        return;
      }
      setState(() => _accountSetsByPlan = subscription.socialAccountSetsByPlan);
    } catch (_) {
      // The generic upgrade hint stays.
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
      _showMessage(result.timing == SubscriptionChangeTiming.nextRenewal
          ? _text('จำนวนชุดใหม่จะเริ่มในรอบบิลถัดไป',
              'The new number of sets starts at your next renewal.')
          : _text('ตอนนี้มี ${result.status.accountSetLimit} ชุดแล้ว',
              'You now have ${result.status.accountSetLimit} sets.'));
    }
    if (result != null || service.hasPendingPurchase) {
      unawaited(_loadConnections());
    } else {
      _drainOAuthRefresh();
    }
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

  /// Marks [platform]'s row to pop its check when it can post now but
  /// [wasConnected] says it could not (not connected, or an account that had
  /// to be connected again). Call inside setState, after the new statuses are
  /// applied and known.
  void _markIfJustConnected(SocialPlatform platform, bool wasConnected) {
    if (wasConnected || !(_statusFor(platform)?.usable ?? false)) return;
    _justConnected = (setNumber: _selectedSetNumber, platform: platform.apiValue);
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
  bool _offersReconnect(SocialConnectionResult? status) =>
      (status?.needsReconnect ?? false) && _selectedSet?.locked != true;

  String get _reconnectNote =>
      _text('ต้องเชื่อมต่อใหม่ก่อนโพสต์', 'Reconnect before posting');

  bool get _actionsLocked =>
      !_statusKnown || _busyPlatform != null || _finishingConnection;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openPlans() async {
    final open = widget.openPlans;
    if (open != null) {
      await open(context);
    } else {
      await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const PaywallScreen()));
    }
    if (mounted) unawaited(_loadConnections());
  }

  /// Forgets the seller's connect attempt and stops any automatic check for
  /// it. Callers rebuild afterwards.
  void _clearConnectAttempt() {
    _pendingConnectNonce = null;
    _pendingConnectExpiresAt = null;
    _pendingConnectPlatform = null;
    _stopPendingRetries();
  }

  void _stopPendingRetries() {
    _pendingRetryTimer?.cancel();
    _pendingRetryTimer = null;
    _pendingRetryCount = 0;
    _finishingConnection = false;
  }

  String? _connectAttemptErrorMessage(ApiException error) {
    switch (error.code) {
      case 'SOCIAL_ACCOUNT_ALREADY_LINKED':
        return _text(
            'บัญชีช่องทางนี้เชื่อมกับบัญชี PostDee อื่นแล้ว กรุณาตัดการเชื่อมต่อจากบัญชีเดิมก่อน หรือเลือกบัญชีช่องทางอื่น',
            'This social account is linked to another PostDee account. Disconnect it from the original account first, or choose a different social account.');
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
            'ชุดนี้เกินแพ็กเกจ จึงเชื่อมบัญชีเพิ่มไม่ได้ ใช้ชุดนี้แทน หรืออัปเกรดแพ็กเกจก่อน',
            'This set is over your plan, so you cannot connect accounts to it. Use this set instead or upgrade first.');
      case 'SOCIAL_ACCOUNT_SET_INVALID':
      case 'SOCIAL_ACCOUNT_SETS_INVALID':
        return _accountSetsChangedMessage;
      case 'SOCIAL_ACCOUNT_SET_NAME_INVALID':
        return _accountSetNameInvalidMessage;
      case socialFacebookPageMissingCode:
        return _facebookPageMissingMessage;
      case socialConnectionPendingCode:
        return _stillFinishingMessage;
      case socialFacebookPageInvalidCode:
        return _facebookPageInvalidMessage;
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
    final generation = ++_operationGeneration;
    final owner = _ownerUserId;
    _clearConnectAttempt();
    setState(() => _busyPlatform = platform.apiValue);
    try {
      final returnTarget = socialConnectReturnTarget();
      // The new account joins the selected set; without sets the request
      // stays exactly as before.
      final setNumber = _selectedSet?.setNumber;
      final link = setNumber == null
          ? await _apiClient.createSocialConnectionLink(
              platform.apiValue,
              returnTarget: returnTarget,
            )
          : await _apiClient.createSocialConnectionLink(
              platform.apiValue,
              returnTarget: returnTarget,
              setNumber: setNumber,
            );
      if (!_operationIsCurrent(generation, owner)) return;
      if (!isTrustedSocialConnectUrl(link.connectUrl, platform)) {
        _showMessage(_text('ลิงก์เชื่อมบัญชีไม่ปลอดภัย กรุณาลองใหม่อีกครั้ง',
            'This connection link is not safe. Please try again.'));
        return;
      }
      final nonce = link.nonce;
      final expiresAt = link.expiresAt;
      if (nonce == null ||
          !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(nonce) ||
          expiresAt == null ||
          !expiresAt.isAfter(DateTime.now())) {
        _showMessage(_text(
            'เริ่มเชื่อมต่ออย่างปลอดภัยไม่ได้ กรุณาลองใหม่ หรือติดต่อผู้ดูแลให้อัปเดตระบบ',
            'Could not start a secure connection. Try again, or ask the administrator to update the system.'));
        return;
      }
      _pendingConnectNonce = nonce;
      _pendingConnectExpiresAt = expiresAt;
      _pendingConnectPlatform = platform;
      _waitingForOAuthReturn = true;
      _leftAppForOAuth = false;
      final customLauncher = widget.launchConnectUrl;
      final launched = customLauncher != null
          ? await customLauncher(link.connectUri)
          : await launchSocialConnectUrl(
              link.connectUri,
              canContinue: () => _operationIsCurrent(generation, owner),
            );
      if (!_operationIsCurrent(generation, owner)) return;
      if (!launched) {
        _waitingForOAuthReturn = false;
        throw StateError('Could not open the social connect URL.');
      }
      // Returning is only a hint to reconcile via the authenticated API. The
      // opened app/browser and callback never prove an account was connected.
      _showMessage(
        _text(
            'เปิดหน้าการเชื่อมต่อแล้ว เมื่อเชื่อมเสร็จให้กลับเข้า PostDee หากไม่กลับอัตโนมัติให้ปิดหน้าต่างหรือกลับเข้าแอป แล้วกดรีเฟรชสถานะได้',
            'Connection page opened. When finished, return to PostDee. If you do not return automatically, close the window or return to the app, then refresh the status.'),
      );
    } on ApiException catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      _waitingForOAuthReturn = false;
      _leftAppForOAuth = false;
      _pendingOAuthRefresh = false;
      _clearConnectAttempt();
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
    _justConnected = null;
    _pendingRetryTimer?.cancel();
    _pendingRetryTimer = null;
    if (!automatic) _pendingRetryCount = 0;
    setState(() {
      _loading = true;
      _statusFailure = null;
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
      final List<SocialConnectionResult> results;
      if (nonce == null) {
        results = await _apiClient.refreshSocialConnections();
      } else {
        final refresh = await _apiClient.refreshSocialConnectionsWithAttempt(
          nonce: nonce,
        );
        if (!_loadIsCurrent(generation, owner)) return;
        if (refresh.connectAttemptConsumed) _clearConnectAttempt();
        results = refresh.connections;
      }
      if (!_loadIsCurrent(generation, owner)) return;
      setState(() {
        _applyConnections(results);
        _loading = false;
        _finishingConnection = false;
        _pendingRetryCount = 0;
        if (nonce != null && attemptPlatform != null) {
          _markIfJustConnected(attemptPlatform, attemptWasConnected);
        }
      });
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
      if (_connectAttemptErrorMessage(error) != null) {
        _clearConnectAttempt();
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
      _showMessage(_stillFinishingMessage);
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
      setState(() {
        _applyConnections(result.connections);
        _statusFailure = null;
        _markIfJustConnected(platform, wasConnected);
      });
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
          title: Text(_connectionsText(
              dialogContext,
              'ย้าย ${platform.label} มาที่บัญชีนี้?',
              'Move ${platform.label} to this account?')),
          content: Text(_connectionsText(
              dialogContext,
              'บัญชี ${platform.label} นี้เชื่อมกับบัญชี PostDee อื่นอยู่ '
                  'ถ้าย้ายมาที่นี่ บัญชีเดิมจะโพสต์ลงช่องทางนี้ไม่ได้ '
                  'และโพสต์ ${platform.label} ที่ตั้งเวลาไว้ในบัญชีเดิมจะถูกยกเลิก',
              'This ${platform.label} account is connected to another PostDee account. '
                  'If you move it here, that account can no longer post to it, '
                  'and its scheduled ${platform.label} posts will be cancelled.')),
          actions: [
            TextButton(
                key: const ValueKey('transfer-cancel'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(_connectionsText(dialogContext, 'ยกเลิก', 'Cancel'))),
            PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('transfer-confirm'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(_connectionsText(
                    dialogContext, 'ย้ายมาที่นี่', 'Move here')))),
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
      _showMessage(_text('ย้าย ${platform.label} มาที่บัญชีนี้แล้ว',
          'Moved ${platform.label} to this account.'));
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
          title: Text(_connectionsText(
              dialogContext,
              'ตัดการเชื่อมต่อ ${platform.label}?',
              'Disconnect ${platform.label}?')),
          content: Text(
            '${name == null || name.isEmpty ? platform.label : name}\n\n'
            '${_connectionsText(dialogContext, 'PostDee จะส่งโพสต์ใหม่ไปช่องทางนี้ไม่ได้จนกว่าจะเชื่อมต่ออีกครั้ง '
                'โพสต์ที่ตั้งเวลาไว้อาจส่งไม่สำเร็จ กรุณาตรวจและยกเลิกรายการที่ไม่ต้องการในปฏิทิน '
                'การตัดการเชื่อมต่อไม่ได้ยกเลิกงานที่ส่งเข้าระบบแล้ว', 'PostDee cannot send new posts to this channel until you reconnect. Scheduled posts may fail. Review the calendar and cancel any posts you no longer need. Disconnecting does not cancel jobs already submitted.')}',
          ),
          actions: [
            TextButton(
                key: const ValueKey('disconnect-cancel'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(_connectionsText(dialogContext, 'กลับไป', 'Back'))),
            PostDeePressFeedback(child: FilledButton(
                key: const ValueKey('disconnect-confirm'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(_connectionsText(
                    dialogContext, 'ตัดการเชื่อมต่อ', 'Disconnect')))),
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
      _showMessage(_text('ยกเลิกการเชื่อมไม่สำเร็จ ลองใหม่อีกครั้ง',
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
      'ข้อมูลชุดบัญชีเปลี่ยนไปแล้ว กรุณารีเฟรชแล้วลองอีกครั้ง',
      'Your account sets have changed. Refresh and try again.');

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
          title: _text('เลือกชุดที่จะสลับออก', 'Choose which set to swap out'),
          subtitle: _text(
              'ชุดที่สลับออกยังเชื่อมอยู่ แต่จะโพสต์ไม่ได้จนกว่าจะเลือกกลับมาใช้',
              'The swapped-out set stays connected but cannot post until you choose it again.'),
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
      _showMessage(_text('ตอนนี้ $name โพสต์ได้แล้ว', '$name can post now.'));
    } catch (error) {
      if (!_operationIsCurrent(generation, owner)) return;
      _showMessage(_setOperationError(
          error,
          'เปลี่ยนชุดบัญชีไม่สำเร็จ ลองใหม่อีกครั้ง',
          'Could not change the account set. Please try again.'));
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
        child: Text(_text('เร็วๆ นี้', 'Coming soon')),
      ));
    }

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
        child: Text(_text('รอสถานะ', 'Awaiting status')),
      ));
    }

    if (connected && !reconnect) {
      return PostDeePressFeedback(child: OutlinedButton(
        key: ValueKey('profile-platform-disconnect-${platform.apiValue}'),
        onPressed: _actionsLocked ? null : () => _disconnect(platform),
        style: _actionStyle,
        child: Text(_text('ตัดการเชื่อมต่อ', 'Disconnect'),
            semanticsLabel:
                '${_text('ตัดการเชื่อมต่อ', 'Disconnect')} ${platform.label}${_statusFor(platform)?.displayName == null ? '' : ' ${_statusFor(platform)!.displayName}'}'),
      ));
    }

    // Reconnecting is the ordinary connect flow; only its name differs, and
    // it names the account it replaces.
    final label = reconnect
        ? _text('เชื่อมต่อใหม่', 'Reconnect')
        : _text('เชื่อมต่อ', 'Connect');
    final account = reconnect ? status?.displayName : null;
    final foreground = AppTheme.accentCyanInk;
    return PostDeePressFeedback(child: FilledButton.icon(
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
      // No spinner behind the transfer question or the Page list; they are
      // waiting for the user.
      icon: busy && !_isTransferConfirmationOpen && !_isFacebookPageSheetOpen
          ? SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: foreground,
              ),
            )
          : const Icon(Icons.link_rounded, size: 16),
      label: Text(
        label,
        semanticsLabel:
            '${busy ? _text('กำลังเชื่อมต่อ', 'Connecting') : label} ${platform.label}${account == null || account.isEmpty ? '' : ' $account'}',
      ),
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
    final note = status?.needsReconnect ?? false
        ? measure(keepWordsTogether(_reconnectNote), _reconnectNoteStyle,
            longestWord: true)
        : 0.0;
    final buttonText = Theme.of(context).textTheme.labelLarge;
    // Button chrome as set in _actionStyle and the connect button below.
    final action = connected && !reconnect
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
    final needsReconnect = status?.needsReconnect ?? false;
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
                child: Text(platform.label,
                    style: TextStyle(
                        fontSize: AppTheme.fontLabel,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary))),
            if (connected) ...[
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
            Text(displayName,
                style:
                    TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
          if (needsReconnect)
            Text(
                key: ValueKey(
                    'profile-platform-reconnect-note-${platform.apiValue}'),
                keepWordsTogether(_reconnectNote),
                style: _reconnectNoteStyle),
          if (movedAwayAt != null)
            Text(
                key: ValueKey('profile-platform-moved-${platform.apiValue}'),
                _movedAwayText(context, movedAwayAt),
                style: TextStyle(
                    fontSize: AppTheme.fontCaption, color: AppTheme.textMuted)),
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

  /// The plan that first offers set [setNumber], from the billing answer.
  String? _planForSet(int setNumber) {
    final byPlan = _accountSetsByPlan;
    if (byPlan == null) return null;
    for (final (code, label) in const [
      ('BASIC', 'Basic'),
      ('STARTER', 'Starter'),
      ('PRO', 'Pro'),
      ('BUSINESS', 'Business'),
    ]) {
      if ((byPlan[code] ?? 0) >= setNumber) return label;
    }
    return null;
  }

  Widget _buildSetSelector(SocialConnectionList sets) {
    final selected = _selectedSet;
    final overPlan = _text('เกินแพ็กเกจ', 'Over your plan');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Wrap(
            spacing: AppTheme.spaceSm,
            runSpacing: AppTheme.spaceXs,
            children: [
              for (final set in sets.accountSets)
                PostDeePressFeedback(
                  child: ChoiceChip(
                    key: ValueKey('profile-account-set-${set.setNumber}'),
                    label: Text(socialAccountSetLabel(context, set),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    avatar: set.locked
                        ? Icon(Icons.lock_outline_rounded,
                            key: ValueKey(
                                'profile-account-set-locked-${set.setNumber}'),
                            size: 16,
                            semanticLabel: overPlan)
                        : null,
                    tooltip: set.locked ? overPlan : null,
                    selected: set.setNumber == selected?.setNumber,
                    showCheckmark: false,
                    onSelected: _busyPlatform != null
                        ? null
                        : (_) => setState(() {
                              _selectedSetNumber = set.setNumber;
                              _justConnected = null;
                            }),
                  ),
                ),
              if (_canAddSet)
                PostDeePressFeedback(
                  child: ActionChip(
                    key: const ValueKey('profile-account-set-add'),
                    avatar: Icon(Icons.add_rounded,
                        size: 18, color: AppTheme.accentCyanInk),
                    label: Text(_text('เพิ่มชุด', 'Add a set'),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    onPressed: _actionsLocked ? null : _openExtraSets,
                  ),
                ),
            ],
          ),
        ),
        // An empty set beyond the plan can hold nothing, so it has nothing
        // to name; a locked set that still holds accounts keeps the action.
        if (selected != null && !(selected.locked && !selected.hasAccounts))
          IconButton(
            key: const ValueKey('profile-account-set-rename'),
            onPressed: _actionsLocked ? null : () => _renameSet(selected),
            icon: const Icon(Icons.edit_outlined, size: 20),
            tooltip: _text('เปลี่ยนชื่อบัญชี', 'Rename account'),
          ),
      ],
    );
  }

  /// The notice for a selected set beyond the plan: a set holding accounts
  /// can be used instead of another; an empty one names the plan that opens
  /// it.
  Widget _buildLockedSetNotice(SocialAccountSet set) {
    final hasAccounts = set.hasAccounts;
    final plan = _planForSet(set.setNumber);
    // While extra sets are on sale the card also offers to add a set.
    final canAdd = _canAddSet;
    final title = hasAccounts
        ? _text('ชุดนี้เกินแพ็กเกจ', 'This set is over your plan')
        : plan != null
            ? _text('ใช้ได้ในแพ็กเกจ $plan', 'Available on the $plan plan')
            : canAdd
                ? _text('เพิ่มชุดเพื่อใช้บัญชีนี้', 'Add a set to use this account')
                : _text('อัปเกรดแพ็กเกจเพื่อใช้บัญชีนี้',
                    'Upgrade your plan to use this account');
    final body = hasAccounts
        ? canAdd
            ? _text(
                'บัญชีในชุดนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้จนกว่าจะเพิ่มชุด อัปเกรด หรือเลือกใช้ชุดนี้แทนชุดอื่น',
                'Its accounts stay connected but cannot post until you add a set, upgrade or use this set instead of another.')
            : _text(
                'บัญชีในชุดนี้ยังเชื่อมอยู่ แต่โพสต์ไม่ได้จนกว่าจะอัปเกรด หรือเลือกใช้ชุดนี้แทนชุดอื่น',
                'Its accounts stay connected but cannot post until you upgrade or use this set instead of another.')
        // "อีกชุด" comes first so a narrow screen never leaves "ชุด" alone
        // on the last line.
        : canAdd
            ? _text(
                'เพิ่มชุดหรืออัปเกรดเพื่อเชื่อมอีกชุด ทั้ง TikTok, YouTube, Instagram และ Facebook',
                'Add a set or upgrade to connect another set of TikTok, YouTube, Instagram and Facebook.')
            : _text(
                'อัปเกรดเพื่อเชื่อมอีกชุด ทั้ง TikTok, YouTube, Instagram และ Facebook',
                'Upgrade to connect another set of TikTok, YouTube, Instagram and Facebook.');
    const plansKey = ValueKey('profile-account-set-plans');
    final onPlans = _busyPlatform != null ? null : _openPlans;
    final plansLabel = Text(_text('ดูแพ็กเกจ', 'See plans'));
    const addKey = ValueKey('profile-account-set-locked-add');
    final onAdd = _actionsLocked ? null : _openExtraSets;
    final addLabel = Text(_text('เพิ่มชุด', 'Add a set'));
    // One outlined action per card: "use this set instead" when the set
    // holds accounts, else "add a set" when it is on sale, else the plans.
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
              Expanded(child: Text(title, style: AppTheme.bodyStrong)),
            ]),
            const SizedBox(height: AppTheme.spaceXs),
            Text(body, style: AppTheme.captionText),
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
                      child: Text(
                          _text('ใช้ชุดนี้แทน', 'Use this set instead')),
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
              'ช่องทางที่เชื่อมไว้จะถูกยกเลิกการเชื่อมต่อตั้งแต่ $date เพราะไม่ได้ใช้ PostDee มาสักพัก ใช้งานแอปต่อเพื่อเก็บไว้',
              "Your connected channels will be disconnected from $date because PostDee wasn't used for a while. Keep using the app to keep them."));
        case SocialAccountSetCleanupReason.setLocked:
          texts.add(_text(
              'ช่องทางใน $setName จะถูกยกเลิกการเชื่อมต่อตั้งแต่ $date เพราะเกินจำนวนที่แพ็กเกจปัจจุบันใช้ได้ ต่ออายุแพ็กเกจเพื่อเก็บไว้',
              'Channels in $setName will be disconnected from $date because the set is beyond what your plan includes. Renew your plan to keep them.'));
        case SocialAccountSetCleanupReason.connectionsUnhealthy:
          texts.add(_text(
              'ช่องทางใน $setName หลุดการเชื่อมต่อ และจะถูกนำออกตั้งแต่ $date เชื่อมต่อใหม่เพื่อเก็บไว้',
              'Channels in $setName lost their connection and will be removed from $date. Reconnect them to keep this set.'));
        case SocialAccountSetCleanupReason.extraSetEnded:
          texts.add(_text(
              'ช่องทางใน $setName จะถูกยกเลิกการเชื่อมต่อตั้งแต่ $date เพราะชุดที่ซื้อเพิ่มสิ้นสุดแล้ว ซื้อชุดเพิ่มอีกครั้งเพื่อเก็บไว้',
              'Channels in $setName will be disconnected from $date because the extra set you bought has ended. Add the set again to keep them.'));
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
            'ร้านค้าเก็บเงินค่าชุดที่ซื้อเพิ่มไม่สำเร็จ กรุณาอัปเดตวิธีชำระเงินในร้านค้า เพื่อให้ชุดเหล่านี้ใช้ต่อได้',
            'The store could not take the payment for your extra sets. Update your payment method in the store to keep them.')),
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
            'คุณยังจ่ายค่าชุดที่ซื้อเพิ่ม ${status.paidSets} ชุด แต่แพ็กเกจ Basic ใช้ชุดเพิ่มไม่ได้ สมัครแพ็กเกจเพื่อใช้ต่อ หรือยกเลิกในร้านค้า',
            'You still pay for ${status.paidSets} extra sets, but the Basic plan cannot use them. Subscribe to a plan to use them, or cancel in the store.')),
        icon: Icons.info_outline,
        color: AppTheme.warning,
        actionLabel: manageLabel,
        onAction: onManage,
      ));
    } else if (unused > 0) {
      notices.add(PostDeeNotice(
        key: const ValueKey('connections-extra-sets-above-max'),
        message: keepWordsTogether(_text(
            'คุณจ่ายค่าชุดที่ซื้อเพิ่ม ${status.paidSets} ชุด แต่ใช้ได้ ${status.boughtSets} ชุด เพราะมีได้สูงสุด ${status.maxSets} ชุด ลดจำนวนได้ในร้านค้า',
            'You pay for ${status.paidSets} extra sets but can use ${status.boughtSets}, because the most is ${status.maxSets} sets. You can lower the number in the store.')),
        icon: Icons.info_outline,
        color: AppTheme.warning,
        actionLabel: manageLabel,
        onAction: onManage,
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
            'ชุดที่ซื้อเพิ่มจะไม่ต่ออายุ ใช้ได้ถึง $date',
            'Your extra sets will not renew. They stay available until $date.')),
        icon: Icons.event_outlined,
        color: AppTheme.warning,
        subtle: true,
      ));
    }
    return notices;
  }

  /// "4 ชุด: ในแพ็กเกจ 2 + ซื้อเพิ่ม 2", only when bought sets count.
  Widget? _extraSetsSummary(SocialConnectionList sets) {
    final included = sets.accountSetIncluded;
    final bought = sets.accountSetBought;
    if (!sets.extraSetsEnabled ||
        included == null ||
        bought == null ||
        bought == 0) {
      return null;
    }
    return Text(
      keepWordsTogether(extraAccountSetsSummaryText(
          context, sets.accountSetLimit, included, bought)),
      key: const ValueKey('connections-extra-sets-summary'),
      style: AppTheme.labelText,
    );
  }

  @override
  Widget build(BuildContext context) {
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
        if (sets != null) ...[
          _buildSetSelector(sets),
          if (_extraSetsSummary(sets) case final summary?) ...[
            const SizedBox(height: AppTheme.spaceXs),
            Padding(
              padding:
                  const EdgeInsetsDirectional.only(start: AppTheme.spaceXs),
              child: summary,
            ),
          ],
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
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppTheme.mint,
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                  child: Icon(Icons.hub_outlined,
                      color: AppTheme.accentCyanInk, size: 24),
                ),
                const SizedBox(width: AppTheme.spaceMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        keepWordsTogether(_finishingConnection
                            ? _finishingConnectionTitle
                            : _loading
                            ? _text('กำลังตรวจสอบช่องทาง...',
                                'Checking channels...')
                            : _statusError != null
                                ? _text('ตรวจสอบช่องทางไม่ได้',
                                    'Could not verify channels')
                                : _text(
                                    'เชื่อมต่อแล้ว $_connectedCount/${connectablePlatforms.length} ช่องทาง',
                                    'Connected $_connectedCount/${connectablePlatforms.length} channels')),
                        style: AppTheme.bodyStrong,
                      ),
                      if (_statusError != null) ...[
                        const SizedBox(height: 2),
                        Text(_statusError!, style: AppTheme.labelText),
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
            child: TextButton.icon(
              key: const ValueKey('profile-platforms-retry'),
              onPressed: _loadConnections,
              icon: const Icon(Icons.refresh),
              label: Text(_text('ลองใหม่', 'Try again')),
            ),
          ),
        ],
        if (selectedSet != null && selectedSet.locked) ...[
          const SizedBox(height: AppTheme.spaceMd),
          _buildLockedSetNotice(selectedSet),
        ],
        if (showsChannels) ...[
          const SizedBox(height: AppTheme.spaceXl),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppTheme.spaceXs),
            child: Text(
              _text('ช่องทางโซเชียล', 'Social channels'),
              style: AppTheme.labelText.copyWith(fontWeight: FontWeight.w600),
            ),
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
        Padding(
          key: const ValueKey('profile-social-oauth-security-note'),
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spaceXs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified_user_outlined,
                  size: 18, color: AppTheme.textMuted),
              const SizedBox(width: AppTheme.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _text('เข้าสู่ระบบอย่างปลอดภัย', 'Secure sign-in'),
                      style: AppTheme.captionText.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _text(
                          'เปิดด้วยแอปที่รองรับ หรือเบราว์เซอร์ที่ระบบเชื่อถือ PostDee ไม่ได้รับรหัสผ่านของคุณ เมื่อเสร็จให้กลับเข้า PostDee แล้วรีเฟรชสถานะได้',
                          'Opens in a supported app or trusted system browser. PostDee does not receive your password. When finished, return to PostDee, then refresh the status.'),
                      style: AppTheme.captionText,
                    ),
                  ],
                ),
              ),
            ],
          ),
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
                      child: Text(text('บันทึก', 'Save')),
                    ),
                  ),
                  if (widget.initialName != null) ...[
                    const SizedBox(height: AppTheme.spaceXs),
                    TextButton(
                      key: const ValueKey('account-set-rename-reset'),
                      onPressed: () =>
                          Navigator.of(context).pop(const _SetNameChoice(null)),
                      child: Text(text('ใช้ชื่อเดิม', 'Use the default name')),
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
