import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth_session.dart';
import '../../core/config/app_config.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/localization/language_controller.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/localization/postdee_ui_languages.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../auth/account_deletion_reauthenticator.dart';
import '../auth/phone_verification_screen.dart';
import '../auth/phone_verification_service.dart' show BoundPhoneAuthOperation;
import '../billing/free_welcome_copy.dart';
import '../billing/paywall_screen.dart';
import '../billing/store_subscription_service.dart'
    show
        StorePlanRenewal,
        StorePlanRenewalKind,
        StorePlanRenewalLoading,
        StoreSubscriptionSessionCache;
import '../captions/ai_caption_consent.dart';
import '../legal/help_screen.dart';
import '../legal/japan_seller_notice.dart';
import '../legal/legal_document_screen.dart';
import '../legal/security_info_screen.dart';
import '../platforms/connections_screen.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/postdee_card.dart' show PostDeeSoftPill;
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_rolling_count.dart';
import '../shared/postdee_screen_header.dart';
import '../shared/postdee_sheet.dart';
import '../shared/postdee_sounds.dart';
import '../shared/postdee_spring_motion.dart';
import '../shared/postdee_time_zone_note.dart';
import '../shared/postdee_toast.dart';
import '../shared/postdee_undo_toast.dart';
import '../support/support_chat_screen.dart';
import '../web/web_page_header.dart';
import 'account_deletion_identity_check.dart';
import 'app_version_line.dart';
import 'edit_profile_screen.dart';
import 'japan_seller_notice_visibility.dart';
import 'postdee_store_listing.dart';
import 'profile_draft_store.dart';
import 'profile_ui_motion.dart';
import 'profile_avatar.dart';

part 'profile_free_welcome.dart';
part 'profile_plan_renewal.dart';
part 'profile_web_layout.dart';

/// Gap between the "Profile saved" toast and the tab bar below it.
@visibleForTesting
const profileSavedToastBottomGap = 12.0;

/// How long the "Profile saved" toast stays before it leaves by itself.
@visibleForTesting
const profileSavedToastDuration = Duration(seconds: 2);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    required this.languageController,
    required this.themeController,
    required this.onOpenTemplates,
    required this.onDeleteAccount,
    this.onSignOut,
    this.isActive = true,
    this.loadSubscription,
    this.runNativePhoneAuthOperation,
    this.apiClient,
    this.launchConnectUrl,
    this.onManageSubscription,
    this.launchSubscriptionManagement,
    this.launchStoreListing,
    this.isDeletingAccount = false,
    this.profileDraftStore = const SharedPreferencesProfileDraftStore(),
    this.verifyPhone,
    this.onSendEmailVerification,
    this.onRefreshEmailVerification,
    this.onOpenSupportChat,
    this.aiCaptionConsentStore,
    this.webLayout = false,
    this.loadAiCaptionQuota,
    this.accountDeletionReauthenticator,
    this.readVerifiedPhoneNumber,
    this.readAppVersion,
    this.loadPlanRenewal,
    super.key,
  });

  final PostDeeLanguageController languageController;
  final PostDeeThemeController themeController;
  final VoidCallback onOpenTemplates;
  final VoidCallback onDeleteAccount;
  final VoidCallback? onSignOut;
  final bool isActive;
  final PaywallSubscriptionLoader? loadSubscription;
  final BoundPhoneAuthOperation? runNativePhoneAuthOperation;
  final PostDeeApiClient? apiClient;
  final ConnectUrlLauncher? launchConnectUrl;
  final Future<void> Function()? onManageSubscription;
  final Future<bool> Function(Uri)? launchSubscriptionManagement;

  /// Opens PostDee's Google Play page for "Rate PostDee"; tests pass their
  /// own.
  final Future<bool> Function(Uri)? launchStoreListing;
  final bool isDeletingAccount;
  final ProfileDraftStore profileDraftStore;
  final Future<AuthSession?> Function(BuildContext context)? verifyPhone;
  final Future<bool> Function()? onSendEmailVerification;
  final Future<bool> Function()? onRefreshEmailVerification;

  /// Opens the support chat; defaults to pushing [SupportChatScreen].
  final VoidCallback? onOpenSupportChat;

  /// Where the AI caption data-sharing answer is kept; tests pass their own.
  final AiCaptionConsentStore? aiCaptionConsentStore;

  /// Draws the website's Account page (a section list beside one card per
  /// section) instead of the phone screen. The state and every action stay
  /// the same. Only the wide website sets it.
  final bool webLayout;

  /// The AI credit balance for the website's plan card; defaults to the
  /// caption credit check the create-post page uses. The phone layout never
  /// reads it.
  final Future<CaptionQuotaResult> Function()? loadAiCaptionQuota;

  /// Signs the member in again before an account deletion; defaults to the
  /// app's sign-in setup (nothing to ask with mock sign-in). Tests pass a
  /// fake.
  final AccountDeletionReauthenticator? accountDeletionReauthenticator;

  /// The verified phone number of the signed-in member, read on this device;
  /// defaults to the sign-in SDK's copy. It only decides whether the Japan
  /// seller notice row shows. Tests pass their own.
  final String? Function()? readVerifiedPhoneNumber;

  /// Reads the installed app version for the line at the bottom; defaults
  /// to the device's own record. Tests pass their own.
  final Future<InstalledAppVersion?> Function()? readAppVersion;

  /// The store's next date for the bought plan (renews, ends, trial ends or
  /// a failed payment) on the plan card; defaults to this phone's store
  /// where plans are bought through it. Tests pass their own.
  final Future<StorePlanRenewal?> Function()? loadPlanRenewal;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  late final PostDeeApiClient _apiClient =
      widget.apiClient ?? PostDeeApiClient();

  /// The Japan seller notice row shows only in Japanese or for a member
  /// whose verified phone is Japanese (+81).
  bool get _showsJapanSellerNotice => showsJapanSellerNotice(
        languageCode: postDeeLanguageCode(context),
        verifiedPhoneNumber:
            (widget.readVerifiedPhoneNumber ?? signedInVerifiedPhoneNumber)(),
      );

  InstalledAppVersion? _appVersion;

  /// "PostDee 1.0.0 (2018)" for the bottom of the screen, or null.
  String? get _appVersionText =>
      appVersionLineText(_appVersion, web: PostDeeLayout.isWeb);

  Future<void> _loadAppVersion() async {
    final installed =
        await (widget.readAppVersion ?? readInstalledAppVersion)();
    if (mounted && installed != null) setState(() => _appVersion = installed);
  }

  int? _connectedCount;
  // The channels the count is out of (Threads only where the API lists it).
  int _channelTotal = connectablePlatforms.length;
  var _isConnectedCountLoading = true;
  Object? _connectedCountLoadError;
  SubscriptionStatusResult? _subscription;
  var _isSubscriptionLoading = true;
  Object? _subscriptionLoadError;
  // The store's next date for the bought plan; null while unknown.
  StorePlanRenewal? _planRenewal;
  var _planRenewalLoadGeneration = 0;
  ProfileDraft? _profileDraft;
  var _connectedCountLoadGeneration = 0;
  var _subscriptionLoadGeneration = 0;
  var _profileDraftLoadGeneration = 0;
  String? _accountScope;
  bool _isEmailActionBusy = false;
  bool? _aiCaptionConsent;
  var _aiCaptionConsentLoadGeneration = 0;
  var _isAiCaptionConsentBusy = false;

  // The website's plan card also shows AI credits; the phone screen does
  // not read them.
  CaptionQuotaResult? _aiQuota;
  Object? _aiQuotaError;
  var _isAiQuotaLoading = false;
  var _aiQuotaLoadGeneration = 0;

  /// Whether the tab has been shown yet. The shell builds every tab at start,
  /// so a hidden Account tab waits for its first visit before it asks the
  /// server for channels and the plan, instead of competing with Home.
  var _hasBeenActive = false;

  late final AccountDeletionReauthenticator _deletionReauthenticator =
      widget.accountDeletionReauthenticator ??
          createAccountDeletionReauthenticatorFromConfig();

  /// The member is confirming who they are before the deletion starts.
  var _isConfirmingDeletionIdentity = false;

  String _text(String thai, String english) =>
      _profileText(context, thai, english);

  /// After "ลบบัญชีถาวร": sign in again where the server needs a recent
  /// sign-in, then hand over to the shell's deletion.
  Future<void> _deleteAccountAfterIdentityCheck() async {
    if (_isConfirmingDeletionIdentity) return;
    final binding = PostDeeAuthSessionStore.instance.captureSession();
    setState(() => _isConfirmingDeletionIdentity = true);
    try {
      final confirmed = await confirmIdentityBeforeAccountDeletion(
          context, _deletionReauthenticator);
      if (confirmed && mounted && binding.isCurrent) {
        widget.onDeleteAccount();
      }
    } finally {
      if (mounted) setState(() => _isConfirmingDeletionIdentity = false);
    }
  }

  /// Saves the "In-app sounds" choice; turning it on plays one preview.
  void _setResultSounds(bool value) {
    unawaited(PostDeeSounds.setEnabled(value));
    if (value) PostDeeSounds.success();
  }

  String? get _currentAccountScope {
    final session = PostDeeAuthSessionStore.instance.session;
    if (!session.isSignedIn) return null;
    return session.stableUserId ?? session.email?.trim().toLowerCase();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _accountScope = _currentAccountScope;
    PostDeeAuthSessionStore.instance.addListener(_handleSessionChanged);
    if (widget.isActive) _loadServerDataOnFirstVisit();
    _loadProfileDraft();
    _loadAiCaptionConsent();
    unawaited(PostDeeSounds.load());
    unawaited(_loadAppVersion());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PostDeeAuthSessionStore.instance.removeListener(_handleSessionChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      if (_hasBeenActive) {
        _loadSubscription();
      } else {
        _loadServerDataOnFirstVisit();
      }
    } else if (!oldWidget.webLayout &&
        widget.webLayout &&
        _aiQuota == null &&
        !_isAiQuotaLoading &&
        (_subscription?.canUseAiCaptions ?? false)) {
      // The window grew into the website's layout after the plan loaded.
      unawaited(_loadAiCaptionQuota());
    }
  }

  /// Loads the connected channels and the plan once, on the first visit, for
  /// the account signed in at that moment.
  void _loadServerDataOnFirstVisit() {
    _hasBeenActive = true;
    _loadConnectedCount();
    _loadSubscription();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.isActive &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      _loadSubscription();
    }
  }

  void _handleSessionChanged() {
    if (!mounted) return;
    final scope = _currentAccountScope;
    if (scope != _accountScope) {
      _accountScope = scope;
      _profileDraftLoadGeneration += 1;
      _connectedCountLoadGeneration += 1;
      _subscriptionLoadGeneration += 1;
      _planRenewalLoadGeneration += 1;
      _aiCaptionConsentLoadGeneration += 1;
      _aiQuotaLoadGeneration += 1;
      setState(() {
        _profileDraft = null;
        _subscription = null;
        _planRenewal = null;
        _connectedCount = null;
        _isEmailActionBusy = false;
        _aiCaptionConsent = null;
        _aiQuota = null;
        _aiQuotaError = null;
        _isAiQuotaLoading = false;
      });
      if (scope != null) {
        _loadProfileDraft();
        // Before the first visit the server data waits for that visit, which
        // then loads it for the account signed in at that time.
        if (_hasBeenActive) {
          _loadConnectedCount();
          _loadSubscription();
        }
        _loadAiCaptionConsent();
      }
    } else {
      setState(() {});
    }
  }

  AiCaptionConsentStore get _aiCaptionConsentStore =>
      resolveAiCaptionConsentStore(widget.aiCaptionConsentStore);

  String get _aiCaptionConsentOwner =>
      PostDeeAuthSessionStore.instance.session.stableUserId ?? '';

  Future<void> _loadAiCaptionConsent() async {
    final generation = ++_aiCaptionConsentLoadGeneration;
    bool consent;
    try {
      consent = await _aiCaptionConsentStore.hasConsent(_aiCaptionConsentOwner);
    } catch (_) {
      consent = false;
    }
    if (!mounted || generation != _aiCaptionConsentLoadGeneration) return;
    setState(() => _aiCaptionConsent = consent);
  }

  /// App Store guideline 5.1.2(i): the seller can withdraw the AI caption
  /// data-sharing consent here, or give it without starting a caption.
  Future<void> _manageAiCaptionConsent() async {
    final consent = _aiCaptionConsent;
    if (_isAiCaptionConsentBusy || consent == null) return;
    final owner = _aiCaptionConsentOwner;
    final scope = _currentAccountScope;
    final store = _aiCaptionConsentStore;
    _isAiCaptionConsentBusy = true;
    try {
      if (consent) {
        final withdraw = await confirmAiCaptionConsentWithdrawal(context);
        if (!withdraw || !mounted || scope != _currentAccountScope) return;
        try {
          await store.withdrawConsent(owner);
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
                Text(_text('ถอนความยินยอมไม่สำเร็จ กรุณาลองใหม่',
                    'Could not withdraw consent. Please try again.')),
                icon: Icons.shield_rounded,
                tone: PostDeeToastTone.error));
          }
          return;
        }
      } else {
        await ensureAiCaptionConsent(context,
            ownerUserId: owner, store: store, fromSettings: true);
        if (!mounted || scope != _currentAccountScope) return;
      }
    } finally {
      _isAiCaptionConsentBusy = false;
    }
    await _loadAiCaptionConsent();
  }

  /// Sign out sits just above the floating nav, so one stray tap used to end
  /// the session. Ask first; Cancel or a tap outside keeps the seller signed in.
  Future<void> _confirmSignOut() async {
    if (widget.onSignOut == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('sign-out-confirm-dialog'),
        scrollable: true,
        title: PostDeeBalancedWrap(child: Text(_profileText(dialogContext, 'ออกจากระบบไหม?', 'Sign out?'))),
        // A website sign-out ends the session in this browser, not on a phone.
        content: PostDeeBalancedWrap(child: Text(PostDeeLayout.isWeb
            ? _profileText(
                dialogContext,
                'ต้องเข้าสู่ระบบอีกครั้งเพื่อใช้งาน PostDee ในเบราว์เซอร์นี้',
                "You'll need to sign in again to use PostDee in this browser.")
            : _profileText(
                dialogContext,
                'ต้องเข้าสู่ระบบอีกครั้งเพื่อใช้งาน PostDee บนเครื่องนี้',
                "You'll need to sign in again to use PostDee on this phone."))),
        actions: [
          TextButton(
              key: const ValueKey('sign-out-cancel'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: PostDeeBalancedWrap(child: Text(_profileText(dialogContext, 'ยกเลิก', 'Cancel')))),
          PostDeePressFeedback(
              child: FilledButton(
                  key: const ValueKey('sign-out-confirm'),
                  style:
                      FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: PostDeeBalancedWrap(child: Text(_profileText(
                      dialogContext, 'ออกจากระบบ', 'Sign out'))))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    widget.onSignOut?.call();
  }

  Future<void> _loadProfileDraft() async {
    final generation = ++_profileDraftLoadGeneration;
    final scope = _currentAccountScope;
    final draft = await widget.profileDraftStore.load();
    if (!mounted ||
        draft == null ||
        generation != _profileDraftLoadGeneration ||
        scope != _currentAccountScope) {
      return;
    }

    final session = PostDeeAuthSessionStore.instance.session;
    final sessionEmail = session.email?.trim().toLowerCase() ?? '';
    if (draft.accountUserId.isNotEmpty) {
      if (draft.accountUserId != session.stableUserId) return;
    } else if (draft.accountEmail.isEmpty ||
        sessionEmail.isEmpty ||
        draft.accountEmail != sessionEmail) {
      return;
    }

    setState(() => _profileDraft = draft);
    if (draft.displayName.isNotEmpty) {
      PostDeeAuthSessionStore.instance.updateDisplayName(draft.displayName);
    }
  }

  Future<void> _loadConnectedCount() async {
    final loadGeneration = ++_connectedCountLoadGeneration;
    setState(() {
      _isConnectedCountLoading = true;
      _connectedCountLoadError = null;
    });

    try {
      final results = await _apiClient.listSocialConnections();
      if (!mounted || loadGeneration != _connectedCountLoadGeneration) return;
      // A reminder kind counts for its brand.
      final statuses = connectionsByBrand(results);
      setState(() {
        _channelTotal = listedConnectablePlatforms(results).length;
        _connectedCount = connectablePlatforms
            // An account that must be connected again cannot post.
            .where((platform) => statuses[platform.apiValue]?.usable ?? false)
            .length;
        _isConnectedCountLoading = false;
        _connectedCountLoadError = null;
      });
    } catch (error) {
      if (!mounted || loadGeneration != _connectedCountLoadGeneration) return;
      setState(() {
        _isConnectedCountLoading = false;
        _connectedCountLoadError = error;
      });
    }
  }

  Future<void> _openSubscriptionManagement() async {
    final binding = PostDeeAuthSessionStore.instance.captureSession();
    final platform = Theme.of(context).platform;
    final store = await showPostDeeSheet<String>(
      context: context,
      builder: (sheetContext) => SingleChildScrollView(
          child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeSheetHeader(
              title: _profileText(sheetContext, 'เลือกร้านค้าแอปที่สมัคร',
                  'Choose your app store')),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: PostDeeBalancedWrap(child: Text(
                _profileText(
                    sheetContext,
                    'เลือกร้านค้าแอปที่คุณเคยจ่ายเงิน แม้ตอนนี้จะใช้เครื่องอีกระบบ',
                    'Choose where you paid, even if you now use a different kind of phone.'),
                style: AppTheme.bodyText.copyWith(color: AppTheme.textSecondary))),
          ),
          for (final choice in [
            (
              id: 'google-play',
              name: 'Google Play',
              current: platform == TargetPlatform.android
            ),
            (
              id: 'app-store',
              name: 'App Store',
              current: platform == TargetPlatform.iOS
            ),
          ])
            AccountUiPress(child: ListTile(
              key: ValueKey('manage-subscription-${choice.id}'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: PostDeeBalancedWrap(child: Text(choice.name)),
              subtitle: choice.current
                  ? PostDeeBalancedWrap(child: Text(_profileText(sheetContext, 'ร้านค้าแอปบนเครื่องนี้',
                      'App store on this device')))
                  : null,
              trailing: const Icon(Icons.open_in_new),
              onTap: () => Navigator.of(sheetContext).pop(choice.id),
            )),
          const SizedBox(height: 16),
        ],
      )),
    );
    if (!mounted || !binding.isCurrent || store == null) return;
    final uri = Uri.parse(store == 'app-store'
        ? 'https://apps.apple.com/account/subscriptions'
        : 'https://play.google.com/store/account/subscriptions');
    var launched = false;

    try {
      launched = await (widget.launchSubscriptionManagement?.call(uri) ??
          launchUrl(uri, mode: LaunchMode.externalApplication));
    } catch (_) {
      launched = false;
    }

    if (!launched && mounted && binding.isCurrent) {
      ScaffoldMessenger.of(context).showSnackBar(
        postDeeToast(
          icon: Icons.open_in_new_rounded,
          tone: PostDeeToastTone.error,
          // App Store guideline 2.3.10: iPhone copy names only Apple's store.
          Text(Theme.of(context).platform == TargetPlatform.iOS
              ? _text('เปิดหน้าจัดการแพ็กเกจที่สมัครไม่ได้ กรุณาเปิดจากการตั้งค่า App Store',
                  'Could not open subscription management. Open it from your App Store settings.')
              : _text(
                  'เปิดหน้าจัดการแพ็กเกจที่สมัครไม่ได้ กรุณาเปิดจาก App Store หรือ Google Play',
                  'Could not open subscription management. Open it from the App Store or Google Play.')),
        ),
      );
    }
  }

  Future<void> _loadSubscription() async {
    final loadGeneration = ++_subscriptionLoadGeneration;

    setState(() {
      _isSubscriptionLoading = true;
      _subscriptionLoadError = null;
    });

    try {
      final loader =
          widget.loadSubscription ?? _apiClient.loadCurrentSubscription;
      final subscription = await loader();
      if (!mounted || loadGeneration != _subscriptionLoadGeneration) return;
      setState(() {
        _subscription = subscription;
        _isSubscriptionLoading = false;
        _subscriptionLoadError = null;
      });
      unawaited(_loadPlanRenewal(subscription));
      if (widget.webLayout && subscription.canUseAiCaptions) {
        unawaited(_loadAiCaptionQuota());
      }
    } on SocketException catch (error) {
      if (!mounted || loadGeneration != _subscriptionLoadGeneration) return;
      setState(() {
        _isSubscriptionLoading = false;
        _subscriptionLoadError = error;
      });
    } catch (error) {
      if (!mounted || loadGeneration != _subscriptionLoadGeneration) return;
      setState(() {
        _isSubscriptionLoading = false;
        _subscriptionLoadError = error;
      });
    }
  }

  /// Reads the store's next date for [subscription]'s plan (launch audit
  /// 2026-12-08, B7). Only a plan bought in the store has one: a plan given
  /// on top of it (an admin trial) shows another plan, so it shows no date.
  /// A failure only leaves the date line out.
  Future<void> _loadPlanRenewal(SubscriptionStatusResult subscription) async {
    final generation = ++_planRenewalLoadGeneration;
    final plan = subscription.plan.toUpperCase();
    final bought =
        (subscription.purchasedPlan ?? subscription.plan).toUpperCase();
    final hasStoreDates = subscription.isPaid &&
        subscription.status.toUpperCase() == 'ACTIVE' &&
        bought == plan;
    final loader = !hasStoreDates
        ? null
        : widget.loadPlanRenewal ??
            (PostDeeLayout.canBuyPlans && AppConfig.enableRevenueCatBilling
                ? StoreSubscriptionSessionCache.instance.service.loadPlanRenewal
                : null);
    StorePlanRenewal? renewal;
    if (loader != null) {
      try {
        renewal = await loader();
      } catch (_) {
        renewal = null;
      }
    }
    if (!mounted || generation != _planRenewalLoadGeneration) return;
    if (renewal != _planRenewal) setState(() => _planRenewal = renewal);
  }

  /// Reads the AI credit balance for the website's plan card. A failure
  /// keeps the plan on screen and offers a retry in the AI column only.
  Future<void> _loadAiCaptionQuota() async {
    final generation = ++_aiQuotaLoadGeneration;
    final scope = _currentAccountScope;
    setState(() {
      _isAiQuotaLoading = true;
      _aiQuotaError = null;
    });
    try {
      final loader =
          widget.loadAiCaptionQuota ?? _apiClient.fetchAiCaptionQuota;
      final quota = await loader();
      if (!mounted ||
          generation != _aiQuotaLoadGeneration ||
          scope != _currentAccountScope) {
        return;
      }
      setState(() {
        _aiQuota = quota;
        _isAiQuotaLoading = false;
      });
    } catch (error) {
      if (!mounted ||
          generation != _aiQuotaLoadGeneration ||
          scope != _currentAccountScope) {
        return;
      }
      setState(() {
        _isAiQuotaLoading = false;
        _aiQuotaError = error;
      });
    }
  }

  Future<void> _openPaywall() async {
    Widget paywall(BuildContext context, {String? webParentTitle}) =>
        PaywallScreen(
          onAddonPurchased: () {
            if (mounted) _loadSubscription();
          },
          loadSubscription:
              widget.loadSubscription ?? _apiClient.loadCurrentSubscription,
          webParentTitle: webParentTitle,
        );
    // The website account page opens Plans as a full-width page beside the
    // sidebar, with this page in its breadcrumb.
    final parentTitle = _profileText(
        context, 'บัญชีและการตั้งค่า', 'Account and settings');
    await Navigator.of(context).push(
      widget.webLayout
          ? PostDeeWebPageRoute<void>(
              builder: (context) =>
                  paywall(context, webParentTitle: parentTitle))
          : MaterialPageRoute<void>(builder: (context) => paywall(context)),
    );

    if (mounted) {
      await _loadSubscription();
    }
  }

  void _updateConnectedCount(int count) {
    if (!mounted) return;
    _connectedCountLoadGeneration += 1;
    if (count == _connectedCount &&
        !_isConnectedCountLoading &&
        _connectedCountLoadError == null) {
      return;
    }
    setState(() {
      _connectedCount = count;
      _isConnectedCountLoading = false;
      _connectedCountLoadError = null;
    });
  }

  Future<void> _openConnections() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => ConnectionsScreen(
          apiClient: widget.apiClient,
          launchConnectUrl: widget.launchConnectUrl,
          onConnectionsChanged: _updateConnectedCount,
        ),
      ),
    );
    // Connect channels can open the plans and sell account sets, and a plan
    // may change or end while it is open, so read the plan again too.
    if (mounted) await Future.wait([_loadConnectedCount(), _loadSubscription()]);
  }

  Future<void> _openEditProfile() async {
    final scope = _currentAccountScope;
    final session = PostDeeAuthSessionStore.instance.session;
    final email = session.email?.trim() ?? '';
    final savedDraft = _profileDraft;
    final previous = ProfileDraft(
      displayName: savedDraft?.displayName ?? session.displayLabel,
      storeName: savedDraft?.storeName ?? '',
      accountEmail: email.toLowerCase(),
      accountUserId: session.stableUserId ?? '',
    );
    final updated = await Navigator.of(context).push<ProfileDraft>(
      MaterialPageRoute<ProfileDraft>(
        builder: (context) => EditProfileScreen(
          initialDraft: previous,
          email: email.isEmpty
              ? _text('ยังไม่ได้เชื่อมอีเมล', 'Email not connected')
              : email,
          emailVerified: session.emailVerified,
          // Only the website's Account page shows the store name.
          showStoreName: widget.webLayout,
        ),
      ),
    );

    if (updated == null || !mounted || scope != _currentAccountScope) return;

    await widget.profileDraftStore.save(updated);
    if (!mounted || scope != _currentAccountScope) return;

    setState(() => _profileDraft = updated);
    PostDeeAuthSessionStore.instance.updateDisplayName(updated.displayName);

    showPostDeeUndoToast(
      context,
      message: _text('บันทึกโปรไฟล์แล้ว', 'Profile saved'),
      picture: ProfileAvatar(
        size: 40,
        fallback: ProfileInitialCircle(
            size: 40,
            initial: updated.displayName.trim().isEmpty
                ? null
                : updated.displayName.trim().characters.first.toUpperCase()),
      ),
      undoLabel: _text('เลิกทำ', 'Undo'),
      // Sit right on top of the tab bar and leave after 2 seconds.
      bottomMargin: profileSavedToastBottomGap,
      duration: profileSavedToastDuration,
      onUndo: () async {
        if (scope != _currentAccountScope) return;
        if (previous.displayName.isEmpty && previous.storeName.isEmpty) {
          await widget.profileDraftStore.clear();
        } else {
          await widget.profileDraftStore.save(previous);
        }
        if (!mounted || scope != _currentAccountScope) return;
        setState(() => _profileDraft = previous);
        PostDeeAuthSessionStore.instance
            .updateDisplayName(previous.displayName);
      },
    );
  }

  Future<void> _verifyPhone() async {
    final owner = _currentAccountScope;
    final binding = PostDeeAuthSessionStore.instance.captureSession();
    final session = widget.verifyPhone != null
        ? await widget.verifyPhone!(context)
        : await Navigator.of(context).push<AuthSession>(
            MaterialPageRoute<AuthSession>(
                builder: (_) => PhoneVerificationScreen(
                      runNativeAuthOperation:
                          widget.runNativePhoneAuthOperation,
                      onVerified: (verified) {
                        if (binding.isCurrent &&
                            _currentAccountScope == owner &&
                            verified.stableUserId ==
                                PostDeeAuthSessionStore
                                    .instance.session.stableUserId) {
                          PostDeeAuthSessionStore.instance
                              .updateCredentials(verified);
                        }
                      },
                      loadSubscription: widget.loadSubscription ??
                          _apiClient.loadCurrentSubscription,
                    )),
          );
    if (!mounted || !binding.isCurrent || owner != _currentAccountScope) return;
    if (session != null &&
        session.stableUserId ==
            PostDeeAuthSessionStore.instance.session.stableUserId) {
      PostDeeAuthSessionStore.instance.updateCredentials(session);
    }
    await _loadSubscription();
  }

  Future<void> _emailAction({required bool refresh}) async {
    if (_isEmailActionBusy) return;
    final owner = _currentAccountScope;
    setState(() => _isEmailActionBusy = true);
    final action = refresh
        ? widget.onRefreshEmailVerification
        : widget.onSendEmailVerification;
    var success = false;
    try {
      success = await action?.call() ?? false;
    } catch (_) {}
    if (!mounted || owner != _currentAccountScope) return;
    setState(() => _isEmailActionBusy = false);
    final stillUnverified =
        refresh && !PostDeeAuthSessionStore.instance.session.emailVerified;
    ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
        icon: Icons.mail_rounded,
        tone: !success
            ? PostDeeToastTone.error
            : stillUnverified
                ? PostDeeToastTone.info
                : PostDeeToastTone.success,
        Text(
      !success
          ? _text('ดำเนินการไม่สำเร็จ กรุณาลองใหม่',
              'Could not complete this action. Please try again.')
          : refresh
              ? (PostDeeAuthSessionStore.instance.session.emailVerified
                  ? _text('ยืนยันอีเมลแล้ว', 'Email verified')
                  : _text('อีเมลยังไม่ยืนยัน กรุณาเปิดลิงก์ในอีเมลก่อน',
                      'Your email is not verified yet. Open the link in your email first.'))
              : _text('ส่งลิงก์ยืนยันแล้ว กรุณาตรวจสอบกล่องอีเมลและจดหมายขยะ',
                  'Verification link sent. Check your inbox and spam folder.'),
    )));
  }

  String? get _currentTierId {
    final plan = _subscription?.plan.toUpperCase();
    return switch (plan) {
      'BUSINESS' => 'business',
      'PRO' => 'pro',
      'STARTER' => 'starter',
      'BASIC' || 'FREE' => 'free',
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (widget.webLayout) {
      return AccountUiMotionScope(
        enabled: widget.isActive,
        // The website places it straight in the content area, without the
        // phone tab's Scaffold.
        child: Material(
          type: MaterialType.transparency,
          child: _ProfileWebLayout(screen: this),
        ),
      );
    }
    final session = PostDeeAuthSessionStore.instance.session;
    final savedDisplayName = _profileDraft?.displayName.trim();
    final accountName = savedDisplayName != null && savedDisplayName.isNotEmpty
        ? savedDisplayName
        : session.isSignedIn
            ? session.displayLabel
            : _text('ยังไม่ได้เข้าสู่ระบบ', 'Not signed in');
    final accountEmail = session.email?.trim();
    final accountDetail = accountEmail == null || accountEmail.isEmpty
        ? _text('ไม่มีอีเมล', 'No email')
        : accountEmail;
    final phoneVerified = _subscription?.phoneVerified ?? false;
    // While the channel count failed, the retry card below the row explains
    // it, so the row carries no detail line instead of repeating it.
    final String? connectedLabel = _isConnectedCountLoading
        ? _text('กำลังโหลดช่องทาง...', 'Loading channels...')
        : _connectedCountLoadError != null
            ? null
            : _text(
                'เชื่อมต่อแล้ว ${_connectedCount!}/$_channelTotal ช่องทาง',
                'Connected ${_connectedCount!}/$_channelTotal channels');

    return AccountUiMotionScope(
      enabled: widget.isActive,
      child: Builder(
        builder: (motionContext) => AccountUiEntrance(
          key: const ValueKey('profile-content-motion'),
          isActive: widget.isActive,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
                20, 12, 20, AppTheme.navClearance(context)),
            children: [
              PostDeeScreenHeader(
                title: _text('บัญชีและโปรไฟล์', 'Account and profile'),
              ),
              _ProfileSection(
                title: _text('บัญชีของฉัน', 'My account'),
                children: [
                  _ProfileHeaderCard(
                    name: accountName,
                    email: accountDetail,
                    hasEmail: accountEmail != null && accountEmail.isNotEmpty,
                    emailVerified: session.emailVerified,
                    onEdit: _openEditProfile,
                  ),
                  if (!session.emailVerified &&
                      accountEmail != null &&
                      accountEmail.isNotEmpty &&
                      widget.onSendEmailVerification != null) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      children: [
                        AccountUiPress(
                          enabled: !_isEmailActionBusy,
                          child: TextButton(
                            key: const ValueKey(
                                'profile-send-email-verification'),
                            onPressed: _isEmailActionBusy
                                ? null
                                : () => _emailAction(refresh: false),
                            child: PostDeeBalancedWrap(child: Text(_text(
                                'ส่งอีเมลยืนยัน', 'Send verification email'))),
                          ),
                        ),
                        AccountUiPress(
                          enabled: !_isEmailActionBusy,
                          child: TextButton(
                            key: const ValueKey(
                                'profile-refresh-email-verification'),
                            onPressed: _isEmailActionBusy
                                ? null
                                : () => _emailAction(refresh: true),
                            child: PostDeeBalancedWrap(child: Text(_text(
                                'ฉันเปิดลิงก์แล้ว', "I've opened the link"))),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  _ProfileMenuCard(
                    rows: [
                      _ProfileMenuRow(
                        label: _text('ยืนยันเบอร์โทร', 'Verify phone number'),
                        trailing: _isSubscriptionLoading &&
                                _subscription == null
                            ? const SizedBox.square(
                                dimension: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : _subscriptionLoadError != null &&
                                    _subscription == null
                                ? PostDeeBalancedWrap(child: Text(
                                    _text('โหลดไม่สำเร็จ', 'Could not load'),
                                    style: TextStyle(
                                        color: AppTheme.textSecondary),
                                  ))
                                : _subscription == null
                                    ? null
                                    : _StatusPill(
                                        label: phoneVerified
                                            ? _text('ยืนยันแล้ว', 'Verified')
                                            : _text(
                                                'ยังไม่ยืนยัน', 'Not verified'),
                                        background: phoneVerified
                                            ? AppTheme.mint
                                            : AppTheme.glassDeep,
                                        foreground: phoneVerified
                                            ? AppTheme.accentCyanInk
                                            : AppTheme.textSecondary,
                                      ),
                        onTap: _verifyPhone,
                      ),
                    ],
                  ),
                ],
              ),
              _ProfileSection(
                title: _text('ช่องทางและเครื่องมือ', 'Channels and tools'),
                children: [
                  _ProfileMenuCard(
                    rows: [
                      _ProfileMenuRow(
                        key: const ValueKey('profile-connections-row'),
                        label: _text('เชื่อมต่อช่องทาง', 'Connect channels'),
                        detail: connectedLabel,
                        onTap: _openConnections,
                      ),
                    ],
                  ),
                  if (_connectedCountLoadError != null) ...[
                    const SizedBox(height: 10),
                    _ProfileDataStatusCard(
                      key: const ValueKey('profile-connections-error'),
                      message: _text('โหลดข้อมูลช่องทางไม่สำเร็จ',
                          'Could not load channels'),
                      retryKey: const ValueKey('profile-retry-connections'),
                      onRetry: _loadConnectedCount,
                    ),
                  ],
                ],
              ),
              _ProfileSection(
                title: _text('แพ็กเกจของฉัน', 'My plan'),
                children: [
                  // A refresh keeps the plan on screen, as Home does, so a
                  // new balance rolls in; only a first load (or another
                  // account, which clears the plan) shows the loading card.
                  if (_isSubscriptionLoading && _subscription == null)
                    _ProfileDataStatusCard(
                      key: const ValueKey('profile-subscription-loading'),
                      message:
                          _text('กำลังโหลดข้อมูลแพ็กเกจ...', 'Loading plan...'),
                      isLoading: true,
                    )
                  else if (_subscriptionLoadError != null)
                    _ProfileDataStatusCard(
                      key: const ValueKey('profile-subscription-error'),
                      message: _text(
                          'โหลดข้อมูลแพ็กเกจไม่สำเร็จ', 'Could not load plan'),
                      retryKey: const ValueKey('profile-retry-subscription'),
                      onRetry: _loadSubscription,
                    )
                  else if (_subscription != null)
                    _CurrentPlanCard(
                      key: ValueKey(
                          'profile-plan-${_currentTierId ?? 'unknown'}'),
                      subscription: _subscription!,
                      renewal: _planRenewal,
                      onFixPayment: widget.onManageSubscription ??
                          _openSubscriptionManagement,
                    ),
                  const SizedBox(height: 10),
                  _ProfileMenuCard(
                    rows: [
                      _ProfileMenuRow(
                        key: const ValueKey('profile-view-plans'),
                        label: _text('ดูแพ็กเกจทั้งหมด', 'View all plans'),
                        onTap: _openPaywall,
                      ),
                      _ProfileMenuRow(
                        label: _text('จัดการแพ็กเกจที่สมัคร', 'Manage subscription'),
                        onTap: widget.onManageSubscription ??
                            _openSubscriptionManagement,
                      ),
                    ],
                  ),
                ],
              ),
              _ProfileSection(
                title: _text('ตั้งค่าและช่วยเหลือ', 'Settings and help'),
                children: [
                  AnimatedBuilder(
                    animation: Listenable.merge([
                      widget.languageController,
                      widget.themeController,
                      PostDeeSounds.enabled,
                    ]),
                    builder: (context, _) {
                      final l10n = PostDeeLocalizations.of(context);
                      final locale = widget.languageController.locale ??
                          Localizations.localeOf(context);
                      return _ProfileMenuCard(
                        rows: [
                          _ProfileMenuRow(
                            key: const ValueKey('profile-language-row'),
                            label: l10n.profileLanguageTitle,
                            trailing: Text(
                              postDeeLanguageName(locale),
                            ),
                            onTap: () => _chooseLanguage(motionContext),
                          ),
                          _ProfileMenuRow(
                            key: const ValueKey('profile-theme-row'),
                            label: _profileText(
                                context, 'โหมดการแสดงผล', 'Display mode'),
                            trailing: Text(
                              widget.themeController.isLightMode
                                  ? _profileText(context, 'สว่าง', 'Light')
                                  : _profileText(context, 'มืด', 'Dark'),
                            ),
                            onTap: () => _chooseTheme(motionContext),
                          ),
                          _ProfileMenuRow(
                            key: const ValueKey('profile-result-sounds-row'),
                            label: _profileText(
                                context, 'เสียงในแอป', 'In-app sounds'),
                            control: Switch.adaptive(
                              key: const ValueKey(
                                  'profile-result-sounds-switch'),
                              value: PostDeeSounds.enabled.value,
                              onChanged: _setResultSounds,
                            ),
                            onTap: () => _setResultSounds(
                                !PostDeeSounds.enabled.value),
                          ),
                          _ProfileMenuRow(
                            label: _profileText(
                                context, 'ความปลอดภัย', 'Security'),
                            onTap: () => _openSecurity(context,
                                onContactTeam: widget.onOpenSupportChat ??
                                    () => _openSupportChat(context)),
                          ),
                          _ProfileMenuRow(
                            key: const ValueKey('profile-support-chat-row'),
                            label: _profileText(
                                context, 'แชทกับทีมงาน', 'Chat with the team'),
                            onTap: widget.onOpenSupportChat ??
                                () => _openSupportChat(context),
                          ),
                          _ProfileMenuRow(
                            label: _profileText(context, 'ช่วยเหลือ', 'Help'),
                            onTap: () => _openHelp(context,
                                onContactTeam: widget.onOpenSupportChat ??
                                    () => _openSupportChat(context)),
                          ),
                          if (postDeeShowsRateRow(context))
                            _ProfileMenuRow(
                              key: const ValueKey('profile-rate-app-row'),
                              label: _profileText(
                                  context, 'ให้คะแนน PostDee', 'Rate PostDee'),
                              onTap: () => unawaited(openPostDeeStoreListing(
                                  context,
                                  launch: widget.launchStoreListing)),
                            ),
                          _ProfileMenuRow(
                            key: const ValueKey('profile-ai-consent-row'),
                            label: _profileText(
                                context,
                                'ความยินยอมให้ AI เขียนแคปชั่น',
                                'AI caption consent'),
                            trailing: _aiCaptionConsent == null
                                ? null
                                : Text(_aiCaptionConsent!
                                    ? _profileText(
                                        context, 'ยินยอมแล้ว', 'Consent given')
                                    : _profileText(context, 'ยังไม่ยินยอม',
                                        'Not given yet')),
                            onTap: _manageAiCaptionConsent,
                          ),
                          _ProfileMenuRow(
                            label: _profileText(context,
                                'นโยบายความเป็นส่วนตัว', 'Privacy policy'),
                            onTap: () => _openLegal(
                              context,
                              PostDeeLegalDocuments.privacyPolicy,
                            ),
                          ),
                          _ProfileMenuRow(
                            label: _profileText(context, 'ข้อกำหนดการใช้บริการ',
                                'Terms of service'),
                            onTap: () => _openLegal(
                              context,
                              PostDeeLegalDocuments.termsOfService,
                            ),
                          ),
                          if (_showsJapanSellerNotice)
                            _ProfileMenuRow(
                              key: const ValueKey('profile-japan-seller-row'),
                              label: japanSellerNoticeLabel(context),
                              onTap: () => openJapanSellerNotice(context),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (widget.onSignOut != null) ...[
                _ProfileMenuCard(
                  rows: [
                    _ProfileMenuRow(
                      label: _text('ออกจากระบบ', 'Sign out'),
                      onTap: _confirmSignOut,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              _DeleteAccountButton(
                onDeleteAccount: _deleteAccountAfterIdentityCheck,
                onManageSubscription:
                    widget.onManageSubscription ?? _openSubscriptionManagement,
                isDeleting: widget.isDeletingAccount ||
                    _isConfirmingDeletionIdentity,
                subscription:
                    _subscriptionLoadError == null && !_isSubscriptionLoading
                        ? _subscription
                        : null,
              ),
              if (_appVersionText case final versionText?) ...[
                const SizedBox(height: 16),
                AppVersionLine(text: versionText),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseLanguage(BuildContext motionContext) async {
    final locale = await _showSettingChoices<Locale>(
      motionContext,
      titleBuilder: (sheetContext) =>
          PostDeeLocalizations.of(sheetContext).profileLanguageTitle,
      current:
          widget.languageController.locale ?? Localizations.localeOf(context),
      choicesBuilder: (sheetContext) {
        return [for (final locale in postDeeUiLocales)
          (value: locale, label: postDeeLanguageName(locale))];
      },
    );
    if (locale != null && mounted) {
      // The locale applies at once; this waits only for the saved choice,
      // whose storage errors setLocale already swallows (as theme does).
      await widget.languageController.setLocale(locale);
    }
  }

  Future<void> _chooseTheme(BuildContext motionContext) async {
    final mode = await _showSettingChoices<ThemeMode>(
      motionContext,
      titleBuilder: (sheetContext) =>
          _profileText(sheetContext, 'โหมดการแสดงผล', 'Display mode'),
      current: widget.themeController.themeMode,
      choicesBuilder: (sheetContext) => [
        (
          value: ThemeMode.light,
          label: _profileText(sheetContext, 'สว่าง', 'Light')
        ),
        (
          value: ThemeMode.dark,
          label: _profileText(sheetContext, 'มืด', 'Dark')
        ),
      ],
    );
    if (mode != null && mounted) {
      await widget.themeController.setThemeMode(mode);
    }
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 10),
            child: PostDeeBalancedWrap(child: Text(
              title,
              style: TextStyle(
                fontSize: AppTheme.fontCaption,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            )),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _ProfileDataStatusCard extends StatelessWidget {
  const _ProfileDataStatusCard({
    super.key,
    required this.message,
    this.isLoading = false,
    this.retryKey,
    this.onRetry,
  });

  final String message;
  final bool isLoading;
  final Key? retryKey;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            children: [
              if (isLoading)
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  Icons.cloud_off_outlined,
                  size: 20,
                  color: AppTheme.textSecondary,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: PostDeeBalancedWrap(child: Text(
                  message,
                  style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                )),
              ),
            ],
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 4),
            AccountUiPress(
              child: TextButton(
                key: retryKey,
                onPressed: onRetry,
                child: PostDeeBalancedWrap(child: Text(_profileText(context, 'ลองใหม่', 'Try again'))),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  const _ProfileHeaderCard({
    required this.name,
    required this.email,
    required this.hasEmail,
    required this.emailVerified,
    required this.onEdit,
  });

  final String name;
  final String email;
  final bool hasEmail;
  final bool emailVerified;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final initial =
        name.trim().isEmpty ? 'P' : name.trim().characters.first.toUpperCase();

    return AccountUiPress(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(color: AppTheme.border),
        ),
        child: Semantics(
          button: true,
          label: _profileText(context, 'แก้ไขโปรไฟล์', 'Edit profile'),
          child: InkWell(
            key: const ValueKey('profile-edit-button'),
            onTap: onEdit,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  ProfileAvatar(
                    size: 48,
                    fallback: Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppTheme.mint,
                        shape: BoxShape.circle,
                      ),
                      child: PostDeeBalancedWrap(child: Text(
                        initial,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.accentCyanInk,
                        ),
                      )),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PostDeeBalancedWrap(child: Text(
                          name,
                          style: TextStyle(
                            fontSize: AppTheme.fontHeading,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        )),
                        const SizedBox(height: 3),
                        PostDeeBalancedWrap(child: Text(
                          email,
                          style: TextStyle(
                            fontSize: AppTheme.fontCaption,
                            color: AppTheme.textSecondary,
                          ),
                        )),
                        const SizedBox(height: 3),
                        PostDeeBalancedWrap(child: Text(
                          emailVerified
                              ? _profileText(
                                  context, 'ยืนยันอีเมลแล้ว', 'Email verified')
                              : hasEmail
                                  ? _profileText(context, 'อีเมลยังไม่ยืนยัน',
                                      'Email not verified')
                                  : _profileText(context, 'ยังไม่เชื่อมอีเมล',
                                      'Email not connected'),
                          style: TextStyle(
                            fontSize: AppTheme.fontMicro,
                            color: AppTheme.textSecondary,
                          ),
                        )),
                        const SizedBox(height: 8),
                        PostDeeBalancedWrap(child: Text(
                          _profileText(context, 'แก้ไขโปรไฟล์', 'Edit profile'),
                          style: TextStyle(
                            fontSize: AppTheme.fontCaption,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accentCyanInk,
                          ),
                        )),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right,
                      size: 20, color: AppTheme.textMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width * 0.55;

        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppTheme.pillRadius),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: PostDeeBalancedWrap(child: Text(
                      label,
                      style: TextStyle(
                        fontSize: AppTheme.fontMicro,
                        fontWeight: FontWeight.w600,
                        color: foreground,
                      ),
                    )),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ProfileMenuCard extends StatelessWidget {
  const _ProfileMenuCard({required this.rows});

  final List<_ProfileMenuRow> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i += 1) ...[
            if (i > 0)
              Divider(height: 1, indent: 50, color: AppTheme.borderSoft),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  const _ProfileMenuRow({
    required this.label,
    this.detail,
    this.trailing,
    this.control,
    this.onTap,
    super.key,
  });

  final String label;
  final String? detail;
  final Widget? trailing;

  /// A switch that replaces the chevron. The row then only tints when
  /// pressed, like other switch rows, and always keeps the switch beside
  /// its label.
  final Widget? control;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final stackValue = MediaQuery.textScalerOf(context).scale(14) > 18;
    final value = trailing == null
        ? null
        : DefaultTextStyle(
            style: AppTheme.uiFont(
                fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary),
            child: trailing!,
          );
    // The switch keeps its own motion setting inside a tint-only row.
    final media = MediaQuery.of(context);
    final row = AccountUiPress(
      enabled: onTap != null && control == null,
      child: Semantics(
        button: control == null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            // The switch's own 48 dp touch area replaces most of the
            // vertical padding, so the row matches its neighbours' height.
            padding: EdgeInsets.symmetric(
                horizontal: 15, vertical: control == null ? 16 : 4),
            child: Row(
              // Text-only rows (owner decision 2026-12-01): the label
              // is clear without a leading outline icon.
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PostDeeBalancedWrap(child: Text(
                        label,
                        style: TextStyle(
                          fontSize: AppTheme.fontBody,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textPrimary,
                        ),
                      )),
                      if (detail != null) ...[
                        const SizedBox(height: 3),
                        PostDeeBalancedWrap(child: Text(
                          detail!,
                          style: TextStyle(
                            fontSize: AppTheme.fontCaption,
                            color: AppTheme.textSecondary,
                          ),
                        )),
                      ],
                      if (stackValue && value != null) ...[
                        const SizedBox(height: 6),
                        value,
                      ],
                    ],
                  ),
                ),
                if (!stackValue && value != null) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.32,
                    ),
                    child: value,
                  ),
                ],
                if (control != null) ...[
                  const SizedBox(width: 8),
                  MediaQuery(data: media, child: control!),
                ] else ...[
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_right,
                      size: 20, color: AppTheme.textMuted),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return control == null ? row : MergeSemantics(child: row);
  }
}

/// The plan's name as the plan cards show it.
String _profilePlanName(
        BuildContext context, SubscriptionStatusResult subscription) =>
    switch (subscription.plan.toUpperCase()) {
      'BASIC' || 'FREE' => 'Basic',
      'STARTER' => 'Starter',
      'PRO' => 'Pro',
      'BUSINESS' => 'Business',
      _ => _profileText(context, 'ไม่รู้จักแพ็กเกจนี้', 'Unknown plan'),
    };

/// A paid plan's status pill.
String _profilePlanStatus(
        BuildContext context, SubscriptionStatusResult subscription) =>
    switch (subscription.status.toUpperCase()) {
      'ACTIVE' => _profileText(context, 'ใช้งานอยู่', 'Active'),
      'INACTIVE' => _profileText(context, 'ยังไม่เปิดใช้งาน', 'Inactive'),
      'EXPIRED' => _profileText(context, 'หมดอายุ', 'Expired'),
      'CANCELED' ||
      'CANCELLED' =>
        _profileText(context, 'ยกเลิกแล้ว', 'Canceled'),
      _ => _profileText(context, 'ไม่ทราบสถานะ', 'Status unknown'),
    };

class _CurrentPlanCard extends StatefulWidget {
  const _CurrentPlanCard({
    required this.subscription,
    this.renewal,
    this.onFixPayment,
    super.key,
  });

  final SubscriptionStatusResult subscription;

  /// The store's next date for the plan, or null when unknown.
  final StorePlanRenewal? renewal;

  /// Opens the store's subscription page for a failed payment.
  final Future<void> Function()? onFixPayment;

  @override
  State<_CurrentPlanCard> createState() => _CurrentPlanCardState();
}

class _CurrentPlanCardState extends State<_CurrentPlanCard> {
  // Explanatory credit lines stay one tap away so the balance reads first.
  bool _detailsExpanded = false;

  @override
  Widget build(BuildContext context) {
    final subscription = widget.subscription;
    final plan = subscription.plan.toUpperCase();
    final name = _profilePlanName(context, subscription);
    final isPaid = subscription.isPaid;
    final isBasic = plan == 'BASIC' || plan == 'FREE';
    final isActive = subscription.status.toUpperCase() == 'ACTIVE';
    final status = _profilePlanStatus(context, subscription);
    final welcome = subscription.basicFreeWelcome;
    final welcomeBalance = _profileWelcomeBalance(welcome);
    final remaining = welcome == null
        ? subscription.remainingPostsThisMonth
        : welcomeBalance?.remaining;
    final limit =
        welcome == null ? subscription.monthlyPostLimit : welcomeBalance?.total;
    final monthlyKnown = remaining != null && limit != null;
    final phoneGate = welcome == null &&
        monthlyKnown &&
        subscription.requiresPhoneVerification;
    // Basic's welcome offer, or why its credits cannot pay any more.
    final welcomeNotice = _profileWelcomeNotice(context, welcome);
    // Business has no monthly post limit; its posts never use purchased
    // credits, so the purchased balance is shown for the other plans only.
    final unlimitedPosts = subscription.unlimitedPosts;
    final hasAddon = !unlimitedPosts &&
        (subscription.addonPostUnits > 0 || subscription.addonAiCaptions > 0);
    // Basic's welcome credits never reset monthly, so no reset date.
    final reset = welcome == null ? subscription.monthlyQuotaResetsAt : null;
    // Only a paid plan can spend purchased credits, so only it adds them in.
    final headlineUnits = isPaid && subscription.availablePostUnits != null
        ? subscription.availablePostUnits
        : (monthlyKnown ? remaining : null);
    final double monthlyShare = remaining != null && limit != null && limit > 0
        ? (remaining / limit).clamp(0.0, 1.0)
        : 0.0;
    final secondaryStyle = TextStyle(
      fontSize: AppTheme.fontCaption,
      color: AppTheme.textSecondary,
    );
    final detailStyle = TextStyle(
      fontSize: AppTheme.fontMicro,
      color: AppTheme.textSecondary,
    );

    final details = <Widget>[
      if (monthlyKnown)
        PostDeeBalancedWrap(child: Text(
          _profileText(context, '1 เครดิตโพสต์ = โพสต์ 1 ช่องทาง',
              '1 post credit = 1 post to 1 channel'),
          key: const ValueKey('profile-plan-unit-hint'),
          style: detailStyle,
        )),
      // Two plain lines instead of one "·"-joined line (owner decision
      // 2026-12-01).
      if (hasAddon && isPaid) ...[
        PostDeeBalancedWrap(child: Text(
            _profileText(context, 'เครดิตซื้อเพิ่มไม่หมดอายุ',
                'Purchased credits do not expire'),
            style: detailStyle)),
        PostDeeBalancedWrap(child: Text(
            _profileText(context, 'ใช้เครดิตรายเดือนก่อน',
                'Monthly credits are used first'),
            style: detailStyle)),
      ],
      if (reset != null)
        PostDeeBalancedWrap(child: Text(
            _profileText(
                context,
                'เครดิตรายเดือนเริ่มรอบใหม่ ${postDeeDateTime(reset, languageCode: 'th')}',
                'Monthly credits reset on ${postDeeDateTime(reset, languageCode: postDeeLanguageCode(context))}'),
            style: detailStyle)),
    ];
    final detailsLabel =
        _profileText(context, 'รายละเอียดเครดิต', 'Credit details');
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final detailsBody = _detailsExpanded
        ? Column(
            key: const ValueKey('profile-plan-details'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (index, line) in details.indexed) ...[
                if (index > 0) const SizedBox(height: 4),
                line,
              ],
            ],
          )
        : const SizedBox(width: double.infinity);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        // Owner decision 2026-12-01: no decorative plan chip; the status
        // pill beside the plan name stays.
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PostDeeBalancedWrap(child: Text(
                  _profileText(context, 'แพ็กเกจปัจจุบัน', 'Current plan'),
                  style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary),
                )),
                const SizedBox(height: 4),
                // The status pill wraps under the plan name when the row is
                // too narrow (small phones, large text) instead of overflowing.
                Wrap(
                  spacing: AppTheme.spaceSm,
                  runSpacing: AppTheme.spaceXs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PostDeeBalancedWrap(child: Text(
                      name,
                      style: TextStyle(
                        fontSize: AppTheme.fontHeading,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    )),
                    if (isPaid || isBasic)
                      PostDeeSoftPill(
                        key: const ValueKey('profile-plan-status'),
                        label: isPaid
                            ? status
                            : _profileText(context, 'ฟรี', 'Free'),
                        color: isPaid && !isActive
                            ? AppTheme.textMuted
                            : AppTheme.accent,
                      ),
                  ],
                ),
                // When the plan renews or ends, or a failed payment (B7).
                if (widget.renewal case final renewal?) ...[
                  const SizedBox(height: 6),
                  _ProfilePlanRenewalLine(
                      renewal: renewal, onFixPayment: widget.onFixPayment),
                ],
                if (phoneGate) ...[
                  const SizedBox(height: 8),
                  PostDeeBalancedWrap(child: Text(
                    // "0 / 3 left" before verification read as a used-up
                    // quota, so the phone gate explains the allowance.
                    _profileText(
                        context,
                        'ยืนยันเบอร์โทรเพื่อรับโพสต์ฟรี $limit เครดิตต่อเดือน',
                        'Verify your phone to get $limit free post credits per month'),
                    key: const ValueKey('profile-plan-credits-headline'),
                    style: secondaryStyle,
                  )),
                ] else if (welcomeNotice != null) ...[
                  const SizedBox(height: 8),
                  PostDeeBalancedWrap(child: Text(
                    welcomeNotice,
                    key: const ValueKey('profile-plan-credits-headline'),
                    style: secondaryStyle,
                  )),
                ] else if (unlimitedPosts) ...[
                  const SizedBox(height: 8),
                  PostDeeBalancedWrap(child: Text(
                    _profileText(context, 'โพสต์ไม่จำกัด', 'Unlimited posts'),
                    key: const ValueKey('profile-plan-credits-headline'),
                    style: TextStyle(
                      fontSize: AppTheme.fontBody,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  )),
                ] else if (headlineUnits != null) ...[
                  const SizedBox(height: 8),
                  PostDeeRollingCount(
                    value: headlineUnits,
                    text: (units) => _profileText(
                        context,
                        'เหลือ $units เครดิตโพสต์',
                        units == 1
                            ? '$units post credit left'
                            : '$units post credits left'),
                    textKey: const ValueKey('profile-plan-credits-headline'),
                    style: TextStyle(
                      fontSize: AppTheme.fontBody,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
                if (remaining != null && limit != null && !phoneGate) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    // The bar moves with the balance; a screen reader hears
                    // only the final share.
                    child: PostDeeSpringValue(
                      target: monthlyShare,
                      spring: PostDeeSprings.soft,
                      builder: (context, share, _) => LinearProgressIndicator(
                        key: const ValueKey('profile-plan-monthly-progress'),
                        value: share.clamp(0.0, 1.0),
                        minHeight: 3,
                        backgroundColor: AppTheme.border,
                        color: AppTheme.accentCyanInk,
                        semanticsLabel: welcome != null
                            ? _profileWelcomeLine(context, welcome, remaining)
                            : _profileText(
                                context,
                                'เครดิตโพสต์รายเดือนเหลือ $remaining จาก $limit เครดิต',
                                'Monthly post credits left: $remaining of $limit'),
                        semanticsValue: '${(monthlyShare * 100).round()}%',
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  PostDeeBalancedWrap(child: Text(
                    welcome != null
                        ? _profileWelcomeLine(context, welcome, remaining)
                        : _profileText(context,
                            'รายเดือน เหลือ $remaining จาก $limit',
                            'Monthly: $remaining of $limit left'),
                    key: const ValueKey('profile-plan-monthly-line'),
                    style: secondaryStyle,
                  )),
                  // The reset date on its own line, not glued on with "·"
                  // (owner decision 2026-12-01).
                  if (reset != null)
                    PostDeeBalancedWrap(child: Text(
                      _profileText(
                          context,
                          'เริ่มรอบใหม่ ${postDeeDate(reset, languageCode: 'th', withYear: false)}',
                          'Resets ${postDeeDate(reset, languageCode: postDeeLanguageCode(context), withYear: false)}'),
                      key: const ValueKey('profile-plan-monthly-reset'),
                      style: secondaryStyle,
                    )),
                ],
                if (hasAddon) ...[
                  const SizedBox(height: 2),
                  // Purchased balances always stay on screen, even when a
                  // free plan cannot spend them yet.
                  PostDeeBalancedWrap(child: Text(
                    _profileText(
                        context,
                        'ซื้อเพิ่ม: โพสต์ ${subscription.addonPostUnits}, AI ${subscription.addonAiCaptions}',
                        'Purchased: ${subscription.addonPostUnits} post, ${subscription.addonAiCaptions} AI'),
                    key: const ValueKey('profile-plan-addon-balance'),
                    style: secondaryStyle,
                  )),
                  if (!isPaid) ...[
                    const SizedBox(height: 2),
                    PostDeeBalancedWrap(child: Text(
                        _profileText(
                            context,
                            'เครดิตยังอยู่ ใช้ได้เมื่อสมัคร Starter, Pro หรือ Business',
                            'Your credits are kept. You can use them with Starter, Pro or Business.'),
                        style: detailStyle)),
                  ],
                ],
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Semantics(
                    button: true,
                    expanded: _detailsExpanded,
                    excludeSemantics: true,
                    label: detailsLabel,
                    onTap: _toggleDetails,
                    child: InkWell(
                      key: const ValueKey('profile-plan-details-toggle'),
                      onTap: _toggleDetails,
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: PostDeeBalancedWrap(child: Text(
                                detailsLabel,
                                style: TextStyle(
                                  fontSize: AppTheme.fontCaption,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.accentCyanInk,
                                ),
                              )),
                            ),
                            const SizedBox(width: 2),
                            AnimatedRotation(
                              turns: _detailsExpanded ? 0.5 : 0,
                              duration: reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 200),
                              child: Icon(
                                Icons.expand_more_rounded,
                                size: 18,
                                color: AppTheme.accentCyanInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // AnimatedSize cannot run with a zero duration, so reduced
                  // motion swaps the lines in directly.
                  if (reduceMotion)
                    detailsBody
                  else
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topLeft,
                      child: detailsBody,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _toggleDetails() =>
      setState(() => _detailsExpanded = !_detailsExpanded);
}

void _openSupportChat(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (context) => const SupportChatScreen()),
  );
}

void _openLegal(BuildContext context, LegalDocument document) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => LegalDocumentScreen(document: document),
    ),
  );
}

// Help and Security are app pages with grouped cards, not plain documents.
// Both end with a direct way to reach the team.
void _openHelp(BuildContext context, {required VoidCallback onContactTeam}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => HelpScreen(onContactTeam: onContactTeam),
    ),
  );
}

void _openSecurity(BuildContext context,
    {required VoidCallback onContactTeam}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => SecurityInfoScreen(onContactTeam: onContactTeam),
    ),
  );
}

class _DeleteAccountButton extends StatelessWidget {
  const _DeleteAccountButton({
    required this.onDeleteAccount,
    required this.onManageSubscription,
    required this.isDeleting,
    this.subscription,
    this.webStyle = false,
  });

  final VoidCallback onDeleteAccount;
  final Future<void> Function() onManageSubscription;
  final bool isDeleting;
  final SubscriptionStatusResult? subscription;

  /// The website's compact red outlined button beside Sign out.
  final bool webStyle;

  Future<void> _confirm(BuildContext context) async {
    final binding = PostDeeAuthSessionStore.instance.captureSession();
    final originTicker = TickerMode.getValuesNotifier(context);
    // A destructive confirmation is a floating card, the same family as
    // showPostDeeStatusSheet, not the standard list sheet with a drag handle.
    // A centred dialog over the whole window on the wide website.
    final confirmed = await showPostDeeFloatingCard<bool>(
      context: context,
      barrierColor: const Color(0xFF0A120E).withValues(alpha: 0.5),
      builder: (sheetContext) => AccountUiOriginScope(
        originTicker: originTicker,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Container(
            key: const ValueKey('delete-account-confirm-sheet'),
            padding: const EdgeInsets.all(22),
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.9,
            ),
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              // Flat with a hairline edge, matching the status card (owner
              // decision 2026-12-01: no drop shadow, no icon chip).
              border: Border.all(color: AppTheme.border),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PostDeeBalancedWrap(child: Text(
                    _profileText(sheetContext, 'ก่อนลบบัญชี',
                        'Before deleting your account'),
                    style: TextStyle(
                      fontSize: AppTheme.fontHeading,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  )),
                  const SizedBox(height: 8),
                  PostDeeBalancedWrap(child: Text(
                    _profileText(
                        sheetContext,
                        'ลบแล้วกู้คืนไม่ได้ ข้อมูลบัญชี PostDee จะถูกลบถาวร '
                            'โพสต์ที่ตั้งเวลาไว้จะถูกยกเลิก และช่องทางที่เชื่อมไว้จะถูกตัดการเชื่อมต่อ '
                            'ฉบับร่างและไฟล์ในเครื่องนี้ (รวมถึงข้อมูลสำรองของเครื่อง) อาจยังอยู่ '
                            'ให้ลบฉบับร่างเองหรือล้างข้อมูลแอป',
                        'This cannot be undone. Your PostDee account data is permanently deleted, scheduled posts are canceled and connected channels are disconnected. Drafts and files on this device (and device backups) may remain; delete drafts yourself or clear the app data.'),
                    style: TextStyle(
                      fontSize: AppTheme.fontLabel,
                      height: 1.55,
                      color: AppTheme.textSecondary,
                    ),
                  )),
                  const SizedBox(height: 14),
                  PostDeeBalancedWrap(child: Text(
                    subscription != null &&
                            (subscription!.addonPostUnits > 0 ||
                                subscription!.addonAiCaptions > 0)
                        ? _profileText(
                            sheetContext,
                            'คุณมีเครดิตซื้อเพิ่มคงเหลือ: โพสต์ ${subscription!.addonPostUnits} เครดิต และ AI ${subscription!.addonAiCaptions} เครดิต '
                                'หลังลบบัญชีจะใช้เครดิตเหล่านี้ไม่ได้ กรุณาตรวจสอบก่อนยืนยัน',
                            'You have purchased credits left: ${subscription!.addonPostUnits} post credits and ${subscription!.addonAiCaptions} AI credits. These credits cannot be used after account deletion. Review them before confirming.')
                        : _profileText(
                            sheetContext,
                            'หากมีเครดิตซื้อเพิ่มคงเหลือ หลังลบบัญชีจะใช้เครดิตเหล่านี้ไม่ได้ '
                                'กรุณาตรวจสอบยอดก่อนยืนยัน',
                            'Any purchased credits remaining cannot be used after account deletion. Check your balance before confirming.'),
                    style: TextStyle(
                        fontSize: AppTheme.fontLabel, height: 1.5, color: AppTheme.textPrimary),
                  )),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.statusWaitingBackground,
                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      border: Border.all(
                          color: AppTheme.warning.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 20,
                          color: AppTheme.warning,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: PostDeeBalancedWrap(child: Text(
                            Theme.of(sheetContext).platform ==
                                    TargetPlatform.iOS
                                ? (subscription?.isBusiness == true
                                    ? _profileText(
                                        sheetContext,
                                        'การลบบัญชี PostDee ไม่ได้ยกเลิกแพ็กเกจ Business และบัญชีที่ซื้อเพิ่ม '
                                            'ที่ซื้อผ่าน App Store หรือร้านค้าแอปอื่น หากไม่ต้องการต่ออายุ '
                                            'กรุณายกเลิกในร้านค้าแอปก่อนลบบัญชี',
                                        'Deleting your PostDee account does not cancel Business subscriptions or extra accounts purchased through the App Store or another app store. To stop renewal, cancel them in the app store before deleting your account.')
                                    : _profileText(
                                        sheetContext,
                                        'การลบบัญชี PostDee ไม่ได้ยกเลิกแพ็กเกจ Starter/Pro และบัญชีที่ซื้อเพิ่ม '
                                            'ที่ซื้อผ่าน App Store หรือร้านค้าแอปอื่น หากไม่ต้องการให้ต่ออายุ '
                                            'กรุณายกเลิกในร้านค้าแอปก่อนลบบัญชี',
                                        'Deleting your PostDee account does not cancel Starter/Pro subscriptions or extra accounts purchased through the App Store or another app store. To stop renewal, cancel them in the app store before deleting your account.'))
                                : subscription?.isBusiness == true
                                ? _profileText(
                                    sheetContext,
                                    'การลบบัญชี PostDee ไม่ได้ยกเลิกแพ็กเกจ Business และบัญชีที่ซื้อเพิ่ม '
                                        'ที่ซื้อผ่าน App Store หรือ Google Play หากไม่ต้องการต่ออายุ '
                                        'กรุณายกเลิกใน App Store หรือ Google Play ก่อนลบบัญชี',
                                    'Deleting your PostDee account does not cancel Business subscriptions or extra accounts purchased through the App Store or Google Play. To stop renewal, cancel them in the app store before deleting your account.')
                                : _profileText(
                                    sheetContext,
                                    'การลบบัญชี PostDee ไม่ได้ยกเลิกแพ็กเกจ Starter/Pro และบัญชีที่ซื้อเพิ่ม '
                                        'ที่ซื้อผ่าน App Store หรือ Google Play หากไม่ต้องการให้ต่ออายุ '
                                        'กรุณายกเลิกใน App Store หรือ Google Play ก่อนลบบัญชี',
                                    'Deleting your PostDee account does not cancel Starter/Pro subscriptions or extra accounts purchased through the App Store or Google Play. To stop renewal, cancel them in the app store before deleting your account.'),
                            style: TextStyle(
                              fontSize: AppTheme.fontCaption,
                              height: 1.45,
                              color: AppTheme.textPrimary,
                            ),
                          )),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: double.infinity,
                      minHeight: 46,
                    ),
                    child: AccountUiPress(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await onManageSubscription();
                        },
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: PostDeeBalancedWrap(child: Text(_profileText(sheetContext, 'จัดการแพ็กเกจที่สมัคร',
                            'Manage subscription'))),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.accentCyanInk,
                          side: BorderSide(color: AppTheme.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 50),
                          child: AccountUiPress(
                            child: OutlinedButton(
                              onPressed: () =>
                                  Navigator.of(sheetContext).pop(false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.textPrimary,
                                side: BorderSide(color: AppTheme.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                                ),
                              ),
                              child: PostDeeBalancedWrap(child: Text(_profileText(
                                  sheetContext, 'ยกเลิก', 'Cancel'))),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 50),
                          child: AccountUiPress(
                            enabled: !isDeleting,
                            child: FilledButton(
                              onPressed: isDeleting
                                  ? null
                                  : () => Navigator.of(sheetContext).pop(true),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.dangerFill,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                                ),
                              ),
                              child: isDeleting
                                  ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : PostDeeBalancedWrap(child: Text(_profileText(
                                      sheetContext,
                                      'ลบบัญชีถาวร',
                                      'Delete account permanently'))),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (confirmed == true && context.mounted && binding.isCurrent) {
      onDeleteAccount();
    }
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = AppTheme.danger;
    if (webStyle) {
      return AccountUiPress(
        enabled: !isDeleting,
        child: OutlinedButton(
          key: const ValueKey('web-account-delete'),
          onPressed: isDeleting ? null : () => _confirm(context),
          style: _webButtonStyle.merge(OutlinedButton.styleFrom(
            foregroundColor: errorColor,
            side: BorderSide(color: errorColor.withValues(alpha: 0.35)),
          )),
          child: isDeleting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : PostDeeBalancedWrap(child: Text(_profileText(context, 'ลบบัญชี', 'Delete account'))),
        ),
      );
    }

    return AccountUiPress(
      enabled: !isDeleting,
      child: Semantics(
        button: true,
        label: _profileText(context, 'ลบบัญชี', 'Delete account'),
        child: OutlinedButton.icon(
          onPressed: isDeleting ? null : () => _confirm(context),
          icon: Icon(Icons.delete_outline, color: errorColor, size: 19),
          label: PostDeeBalancedWrap(child: Text(
            _profileText(context, 'ลบบัญชี', 'Delete account'),
            style: TextStyle(
              color: errorColor,
              fontSize: AppTheme.fontLabel,
              fontWeight: FontWeight.w600,
            ),
          )),
          style: OutlinedButton.styleFrom(
            side: BorderSide.none,
            minimumSize: const Size.fromHeight(AppTheme.buttonMinHeight),
          ),
        ),
      ),
    );
  }
}

Future<T?> _showSettingChoices<T>(
  BuildContext context, {
  required String Function(BuildContext) titleBuilder,
  required T current,
  required List<({T value, String label})> Function(BuildContext)
      choicesBuilder,
}) {
  final originTicker = TickerMode.getValuesNotifier(context);
  return showPostDeeSheet<T>(
    context: context,
    builder: (context) => AccountUiOriginScope(
      originTicker: originTicker,
      child: AccountUiEntrance(
        key: const ValueKey('profile-setting-motion'),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.75,
            ),
            child: SingleChildScrollView(
              key: const ValueKey('profile-setting-sheet'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PostDeeSheetHeader(
                    title: titleBuilder(context),
                    closeLabel: _profileText(context, 'ปิด', 'Close'),
                    onClose: () => Navigator.pop(context),
                  ),
                  for (final choice in choicesBuilder(context))
                    AccountUiPress(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 4,
                        ),
                        selected: choice.value == current,
                        selectedColor: AppTheme.accentCyanInk,
                        title: PostDeeBalancedWrap(child: Text(choice.label)),
                        trailing: choice.value == current
                            ? Icon(Icons.check, color: AppTheme.accentCyanInk)
                            : null,
                        onTap: () => Navigator.pop(context, choice.value),
                      ),
                    ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

String _profileText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);
