import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_press_feedback.dart';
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

/// Defense in depth for the URL returned by the PostDee API. PostPeer normally
/// returns the provider's OAuth URL directly, so accepting arbitrary HTTPS
/// hosts here would make a bad upstream response look like a legitimate login.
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
    'postpeer.dev',
  ];
  return trustedDomains.any((domain) => _matchesDomain(host, domain));
}

/// Platforms PostPeer can connect a user account for. Only supported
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
  });

  final PostDeeApiClient? apiClient;
  final ConnectUrlLauncher? launchConnectUrl;
  final ValueChanged<int>? onConnectionsChanged;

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
  });

  final PostDeeApiClient? apiClient;
  final ConnectUrlLauncher? launchConnectUrl;
  final ValueChanged<int>? onConnectionsChanged;

  @override
  State<ConnectedPlatformsCard> createState() => _ConnectedPlatformsCardState();
}

enum _ConnectionStatusFailure { ownerChanged }

class _ConnectedPlatformsCardState extends State<ConnectedPlatformsCard>
    with WidgetsBindingObserver {
  late final PostDeeApiClient _apiClient =
      widget.apiClient ?? PostDeeApiClient();
  Map<String, SocialConnectionResult> _statuses = {};
  bool _loading = true;
  Object? _statusFailure;
  String? _busyPlatform;
  bool _isDisconnectConfirmationOpen = false;
  bool _isTransferConfirmationOpen = false;
  bool _waitingForOAuthReturn = false;
  bool _leftAppForOAuth = false;
  bool _pendingOAuthRefresh = false;
  String? _pendingConnectNonce;
  DateTime? _pendingConnectExpiresAt;
  SocialPlatform? _pendingConnectPlatform;
  String? _ownerUserId;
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
          languageCode: _text('th', 'en'),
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
    setState(() {
      _statuses = {};
      _busyPlatform = null;
      _isDisconnectConfirmationOpen = false;
      _isTransferConfirmationOpen = false;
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
    setState(() {
      _loading = true;
      _statusFailure = null;
    });
    try {
      final results = await _apiClient.listSocialConnections();
      if (!_loadIsCurrent(generation, owner)) return;
      setState(() {
        _statuses = {for (final result in results) result.platform: result};
        _loading = false;
      });
      widget.onConnectionsChanged?.call(_connectedCount);
    } catch (error) {
      if (!_loadIsCurrent(generation, owner)) return;
      _setStatusUnavailable(error);
    } finally {
      if (_loadIsCurrent(generation, owner)) _drainOAuthRefresh();
    }
  }

  SocialConnectionResult? _statusFor(SocialPlatform platform) =>
      _statusKnown ? _statuses[platform.apiValue] : null;

  bool get _statusKnown => !_loading && _statusError == null;

  void _setStatusUnavailable(Object error) {
    setState(() {
      _statuses = {};
      _loading = false;
      _statusFailure = error;
    });
  }

  int get _connectedCount => connectablePlatforms
      .where((platform) => _statusFor(platform)?.connected ?? false)
      .length;

  bool get _actionsLocked => !_statusKnown || _busyPlatform != null;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _clearConnectAttempt() {
    _pendingConnectNonce = null;
    _pendingConnectExpiresAt = null;
    _pendingConnectPlatform = null;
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
      final link = await _apiClient.createSocialConnectionLink(
        platform.apiValue,
        returnTarget: returnTarget,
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
        throw StateError('Could not open the PostPeer connect URL.');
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

  Future<void> _refresh() async {
    if (_loading || _busyPlatform != null) return;
    final generation = ++_loadGeneration;
    final owner = _ownerUserId;
    setState(() {
      _loading = true;
      _statusFailure = null;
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
        _statuses = {for (final result in results) result.platform: result};
        _loading = false;
      });
      widget.onConnectionsChanged?.call(_connectedCount);
    } on ApiException catch (error) {
      if (!_loadIsCurrent(generation, owner)) return;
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
      _setStatusUnavailable(error);
    } finally {
      if (_loadIsCurrent(generation, owner)) _drainOAuthRefresh();
    }
  }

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
      setState(() {
        _statuses = {for (final status in result.connections) status.platform: status};
        _statusFailure = null;
      });
      widget.onConnectionsChanged?.call(_connectedCount);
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
      final name = _statusFor(platform)?.displayName;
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
      setState(() => _isDisconnectConfirmationOpen = false);
      await _apiClient.disconnectSocialConnection(platform.apiValue);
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

    final connected = _statusFor(platform)?.connected ?? false;
    final busy = _busyPlatform == platform.apiValue;
    if (busy && connected && !_isDisconnectConfirmationOpen) {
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

    if (connected) {
      return PostDeePressFeedback(child: OutlinedButton(
        key: ValueKey('profile-platform-disconnect-${platform.apiValue}'),
        onPressed: _actionsLocked ? null : () => _disconnect(platform),
        style: _actionStyle,
        child: Text(_text('ตัดการเชื่อมต่อ', 'Disconnect'),
            semanticsLabel:
                '${_text('ตัดการเชื่อมต่อ', 'Disconnect')} ${platform.label}${_statusFor(platform)?.displayName == null ? '' : ' ${_statusFor(platform)!.displayName}'}'),
      ));
    }

    final foreground =
        AppTheme.isLightMode ? const Color(0xFF087A55) : AppTheme.accentCyan;
    return PostDeePressFeedback(child: FilledButton.icon(
      key: ValueKey('profile-platform-connect-${platform.apiValue}'),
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
      // No spinner behind the transfer question; it is waiting for the user.
      icon: busy && !_isTransferConfirmationOpen
          ? SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: foreground,
              ),
            )
          : const Icon(Icons.link_rounded, size: 16),
      label: Text(
        _text('เชื่อมต่อ', 'Connect'),
        semanticsLabel:
            '${busy ? _text('กำลังเชื่อมต่อ', 'Connecting') : _text('เชื่อมต่อ', 'Connect')} ${platform.label}',
      ),
    ));
  }

  Widget _buildRow(BuildContext context, SocialPlatform platform) {
    final status = _statusFor(platform);
    final connected = status?.connected ?? false;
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
              const Icon(Icons.check_circle, size: 16, color: AppTheme.accent),
            ],
          ]),
          if (displayName != null && displayName.isNotEmpty)
            Text(displayName,
                style:
                    TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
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
        final stacked = constraints.maxWidth < 280 ||
            MediaQuery.textScalerOf(context).scale(13.5) > 18;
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

  String _movedAwayText(BuildContext context, DateTime movedAt) {
    final date = postDeeDate(movedAt, languageCode: _text('th', 'en'));
    return _text('ย้ายไปบัญชี PostDee อื่นเมื่อ $date',
        'Moved to another PostDee account on $date');
  }

  @override
  Widget build(BuildContext context) {
    final platforms = connectablePlatforms.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                        _loading
                            ? _text('กำลังตรวจสอบช่องทาง...',
                                'Checking channels...')
                            : _statusError != null
                                ? _text('ตรวจสอบช่องทางไม่ได้',
                                    'Could not verify channels')
                                : _text(
                                    'เชื่อมต่อแล้ว $_connectedCount/${connectablePlatforms.length} ช่องทาง',
                                    'Connected $_connectedCount/${connectablePlatforms.length} channels'),
                        style: AppTheme.bodyStrong,
                      ),
                      if (_statusError != null) ...[
                        const SizedBox(height: 2),
                        Text(_statusError!, style: AppTheme.labelText),
                      ],
                    ],
                  ),
                ),
                if (_loading)
                  const Padding(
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
    (Localizations.of<PostDeeLocalizations>(context, PostDeeLocalizations)
                    ?.locale
                    .languageCode ??
                'th') ==
            'th'
        ? thai
        : english;
