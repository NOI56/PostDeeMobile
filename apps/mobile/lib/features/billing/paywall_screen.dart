import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/auth/auth_session.dart';
import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../legal/japan_seller_notice.dart';
import '../legal/legal_document_screen.dart';
import '../platforms/social_platform.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart' show PostDeeFade, PostDeeMotion;
import '../shared/postdee_notice.dart';
import '../shared/postdee_spring_motion.dart' show postDeeMotionAllowed;
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_success_mark.dart';
import '../shared/postdee_toast.dart';
import '../web/web_page_header.dart';
import '../web/web_shell_scope.dart';
import 'free_welcome_copy.dart';
import 'paid_plan_platforms.dart';
import 'paywall_plan_sales.dart';
import 'plan_change_reconnect.dart';
import 'plan_sales_errors.dart';
import 'store_payment_pending.dart';
import 'store_subscription_service.dart';
import 'store_addon_service.dart';

typedef PaywallSubscriptionLoader = Future<SubscriptionStatusResult> Function();

class _PlanFeature {
  const _PlanFeature(this.text, {this.included = true});

  final String text;

  /// Limitations render with a gray dash — never a green check, per the
  /// design handoff.
  final bool included;
}

class _PlanOption {
  const _PlanOption({
    required this.id,
    required this.name,
    required this.price,
    required this.features,
    this.priceDetail,
    this.footnote,
    this.subscribeLabel = '',
    this.isCurrent = false,
    this.isRecommended = false,
    this.salesClosed = false,
  });

  final String id;
  final String name;

  /// The amount the store bills, always the most prominent price.
  final String price;

  /// Smaller secondary line under a yearly price (per-month average and
  /// saving), never more prominent than [price].
  final String? priceDetail;

  /// A quiet note under the plan's features, or null.
  final String? footnote;
  final String subscribeLabel;
  final List<_PlanFeature> features;
  final bool isCurrent;
  final bool isRecommended;

  /// Not taking new members now (paused or full): the card keeps its
  /// benefits and shows [PlanSalesClosedLabel] instead of its button.
  final bool salesClosed;
}

const _paywallPlanOrder = ['basic', 'starter', 'pro', 'business'];

/// Decides which main-plan card the paywall emphasises.
///
/// Plans rank basic < starter < pro < business. A null or unrecognised
/// [currentPlanId] (still loading, failed to load, or unknown) ranks below
/// every plan. [recommendedPlanId] keeps its badge and accent border only
/// when it is offered and ranks above the current plan. The primary plan,
/// whose subscribe button stays filled, is that recommended plan when its
/// badge shows; otherwise the lowest offered paid plan above the current one;
/// otherwise none.
({String? recommendedPlanId, String? primaryPlanId}) paywallPlanEmphasis({
  required List<String> offeredPlanIds,
  required String? currentPlanId,
  required String? recommendedPlanId,
}) {
  int rank(String? id) => id == null ? -1 : _paywallPlanOrder.indexOf(id);
  final currentRank = rank(currentPlanId);
  final recommended = recommendedPlanId != null &&
          offeredPlanIds.contains(recommendedPlanId) &&
          rank(recommendedPlanId) > currentRank
      ? recommendedPlanId
      : null;
  if (recommended != null) {
    return (recommendedPlanId: recommended, primaryPlanId: recommended);
  }
  String? primary;
  for (final id in offeredPlanIds) {
    if (id == 'basic' || rank(id) <= currentRank) continue;
    if (primary == null || rank(id) < rank(primary)) primary = id;
  }
  return (recommendedPlanId: null, primaryPlanId: primary);
}

class PaywallScreen extends StatefulWidget {
  const PaywallScreen({
    super.key,
    this.onSubscribed,
    this.service,
    this.loadSubscription,
    this.sessionCache,
    this.sessionStore,
    this.addonService,
    this.onAddonPurchased,
    this.webParentTitle,
    this.reconnectAfterPurchase = true,
    this.loadConnections,
    this.openReconnect,
    this.launchJapanSellerNotice,
  });

  /// Opens the Japan seller notice; injectable for tests, defaults to the
  /// browser.
  final JapanSellerNoticeLauncher? launchJapanSellerNotice;

  /// After a purchase or restore that moved the member to another posting
  /// service (some channel reads `reconnectReason: plan_changed`), replace
  /// this screen with Connect channels and its explanation card once the
  /// success dialog closes. Checked only while the server sends
  /// `freePlanPlatforms`. Connect channels opens the plans with false and
  /// explains on its own.
  final bool reconnectAfterPurchase;

  /// Reads the channels after a purchase; defaults to the backend.
  final PlanChangeConnectionsLoader? loadConnections;

  /// Opens Connect channels after a purchase; defaults to
  /// [openPlanChangeReconnect].
  final PlanChangeReconnectOpener? openReconnect;

  /// On the wide website, the page the plans were opened from (for example
  /// "Account"): the screen then shows the website's page header,
  /// "Account / Plans", whose first step goes back, instead of the AppBar.
  /// Null, the default, keeps the AppBar everywhere.
  final String? webParentTitle;

  /// Called with the chosen plan id after a verified purchase.
  final ValueChanged<String>? onSubscribed;

  /// Injectable for tests; defaults to the real store + backend verifier.
  final StoreSubscriptionService? service;

  /// Loads the current subscription so the right plan is marked as active.
  /// Injectable for tests; defaults to the real backend.
  final PaywallSubscriptionLoader? loadSubscription;
  final StoreSubscriptionSessionCache? sessionCache;
  final PostDeeAuthSessionStore? sessionStore;
  final StoreAddonService? addonService;
  final VoidCallback? onAddonPurchased;

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  late final _sessionStore =
      widget.sessionStore ?? PostDeeAuthSessionStore.instance;
  late final _screenBinding = _sessionStore.captureSession();
  late final String? _owner = _sessionStore.session.stableUserId;
  late final StoreSubscriptionService _service = widget.service ??
      (widget.sessionCache ?? StoreSubscriptionSessionCache.instance).service;
  late final _apiClient = PostDeeApiClient(sessionBinding: _screenBinding);
  late final _addonService = widget.addonService ??
      (widget.sessionStore == null ? StoreAddonSessionCache.instance.service :
        StoreAddonService(sessionStore: widget.sessionStore));
  final _ownedDialogs = <DialogRoute<void>>{};
  SubscriptionStatusResult? _subscription;
  var _isSubscriptionLoading = true;
  Object? _subscriptionLoadError;
  var _subscriptionLoadGeneration = 0;
  var _isBillingInProgress = false;
  final Map<String, StoreProductInfo> _products = {};
  var _isPriceLoading = true;
  var _priceLoadFailed = false;
  var _priceLoadGeneration = 0;
  Timer? _priceTimer;
  var _isBusinessPriceLoading = false;
  var _businessPriceLoadFailed = false;
  var _businessPriceLoadGeneration = 0;
  // Yearly store quotes by product id. Empty keeps the page monthly-only.
  final Map<String, StoreProductInfo> _yearlyProducts = {};
  var _isYearlyPriceLoading = false;
  var _yearlyPriceLoadGeneration = 0;
  // The store product the member is billed for (plan id lowercase), or null
  // while unknown. Display only; the purchase service rechecks everything.
  ({String plan, SubscriptionBillingPeriod period})? _currentProduct;
  var _currentProductGeneration = 0;
  var _period = SubscriptionBillingPeriod.monthly;
  var _periodChosenByMember = false;
  // Credit packs are retired from sale (2026-11-24). The catalog is still
  // read so a purchase that was already charged can be confirmed, and so
  // leftover purchased credits stay visible.
  AddonCatalogResult? _addonCatalog;
  var _addonLoadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _screenBinding.ensureCurrent();
    _sessionStore.addListener(_handleSessionChanged);
    _loadSubscription();
    _loadPrices();
    _loadYearlyPrices();
    _loadCurrentProduct();
    _loadAddon();
  }

  /// Reads the credit pack catalog. Loading it also restores an unfinished
  /// purchase from this phone, which [_recheckAddon] can then confirm.
  Future<void> _loadAddon() async {
    if (!_canUpdateScreen) return;
    final generation = ++_addonLoadGeneration;
    try {
      final catalog = await _addonService.loadCatalog();
      if (!_canUpdateScreen || generation != _addonLoadGeneration) return;
      setState(() => _addonCatalog = catalog);
    } catch (_) {
      // Leftover credits then come from the subscription; a pending purchase
      // that could not be read still shows its recovery.
      if (!_canUpdateScreen || generation != _addonLoadGeneration) return;
      setState(() {});
    }
  }

  /// Confirms a credit pack purchase that was already charged. Starting a
  /// new purchase is no longer possible.
  Future<void> _recheckAddon() async {
    if (!_canUpdateScreen || !_addonService.supportsPlatform ||
        _isBillingInProgress || _service.hasPendingConfirmation) {
      return;
    }
    setState(() => _isBillingInProgress = true);
    final progress = _showProgress('กำลังตรวจสอบการซื้อ...');
    try {
      final result = await _addonService.retryPendingPurchase();
      if (!_canUpdateScreen || !result.confirmed) return;
      await _loadSubscription();
      if (!_canUpdateScreen) return;
      widget.onAddonPurchased?.call();
      if (!_canUpdateScreen) return;
      _showOwnedDialog((context) => AlertDialog(
        icon: const PostDeeSuccessMark(
            key: ValueKey('paywall-topup-success-mark'),
            size: _successMarkSize),
        title: const _PaywallText('เติมเครดิตสำเร็จ'),
        content: PostDeeBalancedWrap(child: Text(_paywallText(context,
          'เพิ่มเครดิตโพสต์ ${result.postUnits} เครดิต และเครดิต AI ${result.aiCaptions} เครดิตแล้ว เครดิตซื้อเพิ่มไม่หมดอายุ และจะใช้เครดิตรายเดือนก่อน',
          'Added ${result.postUnits} post credits and ${result.aiCaptions} AI credits. Purchased credits do not expire. Your monthly credits are used first.'),
          textAlign: TextAlign.center)),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const _PaywallText('ตกลง'))],
      ));
      unawaited(_loadAddon());
    } on AuthSessionChangedException {
      _showBillingError('บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง');
    } on StoreAddonPendingException {
      if (_canUpdateScreen) setState(() {});
    } on StoreAddonException catch (error) {
      _showBillingError(error.message);
    } on StoreSubscriptionException catch (error) {
      _showBillingError(error.message);
    } catch (_) {
      _showBillingError('ตรวจสอบการซื้อไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      _closeOwnedDialog(progress);
      if (_canUpdateScreen) setState(() => _isBillingInProgress = false);
    }
  }

  Future<void> _loadPrices() async {
    if (!_screenBinding.isCurrent) return;
    final generation = ++_priceLoadGeneration;
    _priceTimer?.cancel();
    setState(() { _isPriceLoading = true; _priceLoadFailed = false; });
    _priceTimer = Timer(_service.productQueryTimeout, () {
      if (!_canUpdateScreen || generation != _priceLoadGeneration) return;
      _priceLoadGeneration++;
      setState(() { _isPriceLoading = false; _priceLoadFailed = true; });
    });
    try {
      final products = await _service.loadPaidProducts();
      if (!_canUpdateScreen || generation != _priceLoadGeneration) return;
      _priceTimer?.cancel();
      setState(() {
        final business = _products[_service.businessProductId];
        _products..clear()..addEntries(products.map((product) => MapEntry(product.id, product)));
        if (business != null && _showsBusinessPlan) {
          _products.putIfAbsent(_service.businessProductId, () => business);
        }
        _isPriceLoading = false;
        _priceLoadFailed = products.isEmpty;
      });
    } catch (_) {
      if (!_canUpdateScreen || generation != _priceLoadGeneration) return;
      _priceTimer?.cancel();
      setState(() { _isPriceLoading = false; _priceLoadFailed = true; });
    }
  }

  // The website sells nothing and has no store gateway, so it lists Business
  // whenever the server has it on sale, with the "see prices in the mobile
  // app" label like the other paid plans.
  bool get _showsBusinessPlan =>
      ((_service.supportsBusinessSubscriptions || !PostDeeLayout.canBuyPlans) &&
          (_subscription?.businessPlanAvailable == true ||
              paywallShowsPausedBusiness(_subscription))) ||
      _currentPlanId == 'business';

  // New Business sales need the server's sale gate. A member who already
  // pays for Business may still switch its billing period on the change path.
  bool get _businessSaleOrPeriodSwitchOpen =>
      _subscription?.businessPlanAvailable == true ||
      (_service.supportsYearlySubscriptions && _hasActivePurchasedBusiness);

  bool _canPurchaseBusinessFor(SubscriptionBillingPeriod period) {
    if (!_service.supportsBusinessSubscriptions ||
        !_businessSaleOrPeriodSwitchOpen) {
      return false;
    }
    if (period == SubscriptionBillingPeriod.yearly) {
      return _yearlyProductFor('business') != null;
    }
    final quote = _products[_service.businessProductId];
    return !_isBusinessPriceLoading &&
        !_businessPriceLoadFailed &&
        quote != null &&
        quote.id == _service.businessProductId &&
        quote.price.trim().isNotEmpty;
  }

  bool get _hasActivePurchasedBusiness {
    final subscription = _subscription;
    return subscription != null &&
        subscription.status.toUpperCase() == 'ACTIVE' &&
        (subscription.purchasedPlan ?? subscription.plan).toUpperCase() ==
            'BUSINESS';
  }

  // The change-capable gateway schedules a lower plan in place; the legacy
  // path would start a parallel subscription, so Business manages it in-store.
  bool _canChangeToPlan(String id) =>
      _service.supportsInAppDowngrade ||
      !_hasActivePurchasedBusiness ||
      (id != 'starter' && id != 'pro');

  /// Every paid card goes through `startSubscription` when the gateway can
  /// replace the member's subscription; older gateways keep the plan calls.
  bool get _usesSubscriptionChange =>
      _service.supportsInAppDowngrade || _service.supportsYearlySubscriptions;

  /// The plan the member pays for always counts as open, so renewals and
  /// period switches never show as full.
  bool _planSaleOpen(String planId) =>
      planId == _billedPlanId || paywallPlanSaleOpen(_subscription, planId);

  List<String> get _offeredPaidPlanIds =>
      ['starter', 'pro', if (_showsBusinessPlan) 'business'];

  /// The loaded yearly quote of a paid plan, when it has a price to show.
  StoreProductInfo? _yearlyProductFor(String planId) {
    final product = _yearlyProducts[
        _service.productIdFor(planId, SubscriptionBillingPeriod.yearly)];
    return product != null && product.price.trim().isNotEmpty ? product : null;
  }

  /// The Monthly / Yearly switch appears only when the gateway supports yearly
  /// and at least one offered plan has a yearly store price.
  bool get _showsPeriodSwitch =>
      _service.supportsYearlySubscriptions &&
      _offeredPaidPlanIds.any((id) => _yearlyProductFor(id) != null);

  /// Monthly by default; a member billed yearly opens on Yearly. Once the
  /// member picks a tab, that choice stays.
  SubscriptionBillingPeriod get _effectivePeriod {
    if (!_showsPeriodSwitch) return SubscriptionBillingPeriod.monthly;
    if (_periodChosenByMember) return _period;
    return _knownCurrentProduct?.period ?? SubscriptionBillingPeriod.monthly;
  }

  /// Percent saved by paying yearly, computed from the two store prices of
  /// [planId]. Null unless both amounts are positive in the same currency and
  /// the saving is at least 1%.
  int? _yearlySavingPercent(String planId) {
    final monthly = _products[
        _service.productIdFor(planId, SubscriptionBillingPeriod.monthly)];
    final yearly = _yearlyProductFor(planId);
    final monthlyAmount = monthly?.amount;
    final yearlyAmount = yearly?.amount;
    final monthlyCurrency = monthly?.currencyCode?.trim().toUpperCase();
    final yearlyCurrency = yearly?.currencyCode?.trim().toUpperCase();
    if (monthlyAmount == null ||
        yearlyAmount == null ||
        !monthlyAmount.isFinite ||
        !yearlyAmount.isFinite ||
        monthlyAmount <= 0 ||
        yearlyAmount <= 0 ||
        monthlyCurrency == null ||
        monthlyCurrency.isEmpty ||
        monthlyCurrency != yearlyCurrency) {
      return null;
    }
    final percent = ((1 - yearlyAmount / (12 * monthlyAmount)) * 100).round();
    return percent >= 1 ? percent : null;
  }

  int? get _largestYearlySaving {
    int? largest;
    for (final id in _offeredPaidPlanIds) {
      final saving = _yearlySavingPercent(id);
      if (saving != null && (largest == null || saving > largest)) {
        largest = saving;
      }
    }
    return largest;
  }

  /// The member's active purchased paid plan (lowercase), which decides
  /// whether a card upgrades, downgrades or switches period. Null for Basic,
  /// an inactive subscription, or a plan the app does not know.
  String? get _billedPlanId {
    final subscription = _subscription;
    if (subscription == null ||
        subscription.status.toUpperCase() != 'ACTIVE') {
      return null;
    }
    final plan = (subscription.purchasedPlan ?? subscription.plan).toLowerCase();
    return const {'starter', 'pro', 'business'}.contains(plan) ? plan : null;
  }

  /// The store product, trusted only when it agrees with the server's
  /// purchased plan; otherwise the period is unknown.
  ({String plan, SubscriptionBillingPeriod period})? get _knownCurrentProduct {
    final product = _currentProduct;
    return product != null && product.plan == _billedPlanId ? product : null;
  }

  /// A known store product makes only its own plan and period current. While
  /// the product is unknown (or the switch is hidden) the plan alone decides,
  /// on both tabs, as before yearly billing: the effective plan (which may be
  /// an admin trial) and the billed plan whose period is unknown, so its cards
  /// never offer a period switch the app cannot confirm.
  bool _isCurrentOffer(String planId, SubscriptionBillingPeriod period) {
    final product = _showsPeriodSwitch ? _knownCurrentProduct : null;
    if (product != null && planId == product.plan) {
      return period == product.period;
    }
    return planId == _currentPlanId || _isUnconfirmedOwnPlan(planId);
  }

  /// The member pays for [planId] but the store product (and so its period)
  /// is unknown: never start a purchase of the member's own plan.
  bool _isUnconfirmedOwnPlan(String planId) =>
      _showsPeriodSwitch &&
      _knownCurrentProduct == null &&
      planId == _billedPlanId;

  bool _canStartPlan(String planId) {
    final period = _effectivePeriod;
    return planId != 'basic' &&
        _screenBinding.isCurrent &&
        !_isSubscriptionLoading &&
        !_isBillingInProgress &&
        !_service.hasPendingConfirmation &&
        !_addonService.hasPendingPurchase &&
        _pendingPaymentPlan == null &&
        _subscriptionLoadError == null &&
        _subscription != null &&
        _canChangeToPlan(planId) &&
        !_isCurrentOffer(planId, period) &&
        !_isUnconfirmedOwnPlan(planId) &&
        (period == SubscriptionBillingPeriod.monthly ||
            _yearlyProductFor(planId) != null) &&
        _planSaleOpen(planId) &&
        (planId != 'business' || _canPurchaseBusinessFor(period));
  }

  Future<void> _loadYearlyPrices() async {
    if (!_canUpdateScreen || !_service.supportsYearlySubscriptions) return;
    final generation = ++_yearlyPriceLoadGeneration;
    setState(() => _isYearlyPriceLoading = true);
    try {
      final products = await _service
          .loadYearlyProducts(
              includeBusiness: _service.supportsBusinessSubscriptions)
          .timeout(_service.productQueryTimeout);
      if (!_canUpdateScreen || generation != _yearlyPriceLoadGeneration) {
        return;
      }
      setState(() {
        _yearlyProducts
          ..clear()
          ..addEntries(products
              .where((product) => product.price.trim().isNotEmpty)
              .map((product) => MapEntry(product.id, product)));
        _isYearlyPriceLoading = false;
      });
    } catch (_) {
      if (!_canUpdateScreen || generation != _yearlyPriceLoadGeneration) {
        return;
      }
      // Earlier quotes stay; with none the page simply stays monthly-only.
      setState(() => _isYearlyPriceLoading = false);
    }
  }

  Future<void> _loadCurrentProduct() async {
    if (!_canUpdateScreen || !_usesSubscriptionChange) return;
    final generation = ++_currentProductGeneration;
    ({String plan, SubscriptionBillingPeriod period})? product;
    try {
      final productId = await _service
          .loadCurrentSubscriptionProductId()
          .timeout(_service.productQueryTimeout);
      final parsed =
          productId == null ? null : _service.readSubscriptionProduct(productId);
      product = parsed == null
          ? null
          : (plan: parsed.plan.toLowerCase(), period: parsed.period);
    } catch (_) {
      product = null;
    }
    if (!_canUpdateScreen || generation != _currentProductGeneration) return;
    setState(() => _currentProduct = product);
  }

  void _reloadPrices() {
    _loadPrices();
    _loadYearlyPrices();
  }

  void _selectPeriod(SubscriptionBillingPeriod period) {
    if (!_canUpdateScreen) return;
    setState(() {
      _period = period;
      _periodChosenByMember = true;
    });
  }

  void _syncBusinessOffer() {
    if (!_canUpdateScreen) return;
    if (!_showsBusinessPlan || !_service.supportsBusinessSubscriptions) {
      _businessPriceLoadGeneration++;
      setState(() {
        _products.remove(_service.businessProductId);
        _isBusinessPriceLoading = false;
        _businessPriceLoadFailed = false;
      });
    } else if (!_products.containsKey(_service.businessProductId) &&
        !_isBusinessPriceLoading &&
        !_businessPriceLoadFailed) {
      unawaited(_loadBusinessPrice());
    }
  }

  Future<void> _loadBusinessPrice() async {
    if (!_canUpdateScreen ||
        !_showsBusinessPlan ||
        !_service.supportsBusinessSubscriptions) {
      return;
    }
    final generation = ++_businessPriceLoadGeneration;
    setState(() {
      _isBusinessPriceLoading = true;
      _businessPriceLoadFailed = false;
      _products.remove(_service.businessProductId);
    });
    try {
      final quote = await _service
          .loadBusinessProduct()
          .timeout(_service.productQueryTimeout);
      if (!_canUpdateScreen || generation != _businessPriceLoadGeneration) {
        return;
      }
      final valid = quote != null &&
          quote.id == _service.businessProductId &&
          quote.price.trim().isNotEmpty;
      setState(() {
        if (valid) _products[_service.businessProductId] = quote;
        _isBusinessPriceLoading = false;
        _businessPriceLoadFailed = !valid;
      });
    } catch (_) {
      if (!_canUpdateScreen || generation != _businessPriceLoadGeneration) {
        return;
      }
      setState(() {
        _isBusinessPriceLoading = false;
        _businessPriceLoadFailed = true;
      });
    }
  }

  @override
  void dispose() {
    _sessionStore.removeListener(_handleSessionChanged);
    _subscriptionLoadGeneration++;
    _priceLoadGeneration++;
    _businessPriceLoadGeneration++;
    _yearlyPriceLoadGeneration++;
    _currentProductGeneration++;
    _addonLoadGeneration++;
    _priceTimer?.cancel();
    final ownedDialogs = _ownedDialogs.toList();
    _ownedDialogs.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final route in ownedDialogs) {
        _removeOwnedRoute(route);
      }
    });
    super.dispose();
  }

  // The website has no store to quote from; the app shows the real price.
  static const _webPriceLabel = 'ดูราคาในแอปมือถือ';

  String _price(String productId) {
    if (!PostDeeLayout.canBuyPlans) return _webPriceLabel;
    final price = _products[productId]?.price.trim();
    if (price != null && price.isNotEmpty) {
      return _paywallText(context, '$price/เดือน', '$price/month');
    }
    if (productId == _service.businessProductId) {
      return _isBusinessPriceLoading ? 'กำลังโหลดราคา...' : 'ยังโหลดราคาไม่ได้';
    }
    return _isPriceLoading ? 'กำลังโหลดราคา...' : 'ยังโหลดราคาไม่ได้';
  }

  /// The billed yearly amount, shown in the same place and style as the
  /// monthly price.
  String _yearlyPrice(String planId) {
    if (!PostDeeLayout.canBuyPlans) return _webPriceLabel;
    final price = _yearlyProductFor(planId)?.price.trim();
    if (price != null) return _paywallText(context, '$price/ปี', '$price/year');
    return _isYearlyPriceLoading ? 'กำลังโหลดราคา...' : 'ยังโหลดราคาไม่ได้';
  }

  /// The store's per-month average and the computed saving, when available.
  String? _yearlyPriceDetail(String planId) {
    final product = _yearlyProductFor(planId);
    if (product == null) return null;
    final perMonth = product.pricePerMonth?.trim();
    final saving = _yearlySavingPercent(planId);
    final parts = [
      if (perMonth != null && perMonth.isNotEmpty)
        _paywallText(context, 'เฉลี่ย $perMonth/เดือน',
            '$perMonth/month on average'),
      if (saving != null)
        _paywallText(context, 'ประหยัด $saving% เทียบรายเดือน',
            'Save $saving% vs monthly'),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String _subscribeLabel(
      String planId, String name, SubscriptionBillingPeriod period) {
    final yearly = period == SubscriptionBillingPeriod.yearly;
    // A member paying for a plan changes it in place (the store replaces
    // the subscription), so their cards say "change", never "subscribe".
    final billed = _service.supportsInAppDowngrade ? _billedPlanId : null;
    // Without the Monthly / Yearly switch the member's own plan has no
    // period to switch to; it keeps the plain label.
    if (billed == null || (planId == billed && !_showsPeriodSwitch)) {
      return yearly
          ? _paywallText(context, 'สมัคร $name รายปี', 'Subscribe $name yearly')
          : _paywallText(context, 'สมัคร $name', 'Subscribe $name');
    }
    if (planId == billed) {
      return yearly
          ? _paywallText(context, 'เปลี่ยนเป็นรายปี', 'Switch to yearly')
          : _paywallText(context, 'เปลี่ยนเป็นรายเดือน', 'Switch to monthly');
    }
    return _paywallPlanOrder.indexOf(planId) > _paywallPlanOrder.indexOf(billed)
        ? _paywallText(context, 'อัปเกรดเป็น $name', 'Upgrade to $name')
        : _paywallText(context, 'เปลี่ยนเป็น $name', 'Switch to $name');
  }

  Future<void> _loadSubscription() async {
    if (!_screenBinding.isCurrent) return;
    final loadGeneration = ++_subscriptionLoadGeneration;

    setState(() {
      _isSubscriptionLoading = true;
      _subscriptionLoadError = null;
    });

    try {
      final loader =
          widget.loadSubscription ?? _apiClient.loadCurrentSubscription;
      final subscription = await loader();

      if (!_canUpdateScreen || loadGeneration != _subscriptionLoadGeneration) {
        return;
      }

      _settlePendingPayment(subscription);
      setState(() {
        _subscription = subscription;
        _isSubscriptionLoading = false;
        _subscriptionLoadError = null;
      });
      _syncBusinessOffer();
    } catch (error) {
      if (!_canUpdateScreen || loadGeneration != _subscriptionLoadGeneration) {
        return;
      }

      setState(() {
        _isSubscriptionLoading = false;
        _subscriptionLoadError = error;
      });
    }
  }

  void _applyVerifiedSubscription(SubscriptionStatusResult subscription) {
    if (!_canUpdateScreen) return;
    _settlePendingPayment(subscription);
    _subscriptionLoadGeneration += 1;
    setState(() {
      _subscription = subscription;
      _isSubscriptionLoading = false;
      _subscriptionLoadError = null;
    });
    _syncBusinessOffer();
    unawaited(_loadAddon());
    // The billed product may have changed; the badge follows the store.
    unawaited(_loadCurrentProduct());
  }

  bool get _canUpdateScreen => mounted && _screenBinding.isCurrent;

  /// The plan waiting for a pay-later payment on this account, or null
  /// (launch audit 2026-12-08, B8).
  String? get _pendingPaymentPlan => StorePaymentPendingNotes.planFor(_owner);

  /// The payment arrived: the plan that was waiting is now the bought one.
  void _settlePendingPayment(SubscriptionStatusResult subscription) {
    if (subscription.status.toUpperCase() != 'ACTIVE') return;
    StorePaymentPendingNotes.settleWith(
        _owner, subscription.purchasedPlan ?? subscription.plan);
  }

  void _showPaymentStillPending() {
    if (!_canUpdateScreen) return;
    ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
      const _PaywallText(
          'ร้านค้าแอปยังไม่ได้รับการชำระเงิน แพ็กเกจจะเริ่มเมื่อชำระเงินแล้ว'),
      tone: PostDeeToastTone.info,
    ));
  }

  void _handleSessionChanged() {
    if (_screenBinding.isCurrent || !mounted) return;
    _subscriptionLoadGeneration++;
    _priceLoadGeneration++;
    _businessPriceLoadGeneration++;
    _yearlyPriceLoadGeneration++;
    _currentProductGeneration++;
    _addonLoadGeneration++;
    _priceTimer?.cancel();
    for (final route in _ownedDialogs.toList()) {
      _closeOwnedDialog(route);
    }
    setState(() {
      _subscription = null;
      _subscriptionLoadError = const AuthSessionChangedException();
      _isSubscriptionLoading = false;
      _products.clear();
      _isPriceLoading = false;
      _priceLoadFailed = false;
      _isBusinessPriceLoading = false;
      _businessPriceLoadFailed = false;
      _yearlyProducts.clear();
      _isYearlyPriceLoading = false;
      _currentProduct = null;
      _period = SubscriptionBillingPeriod.monthly;
      _periodChosenByMember = false;
      _isBillingInProgress = false;
      _addonCatalog = null;
    });
  }

  DialogRoute<void> _showOwnedDialog(WidgetBuilder builder,
      {bool barrierDismissible = true}) {
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: builder,
    );
    _ownedDialogs.add(route);
    unawaited(Navigator.of(context, rootNavigator: true).push(route).then<void>(
      (_) => _ownedDialogs.remove(route),
      onError: (Object _, StackTrace __) => _ownedDialogs.remove(route),
    ));
    return route;
  }

  static void _removeOwnedRoute(DialogRoute<void> route) {
    final navigator = route.navigator;
    if (navigator != null && navigator.mounted && route.isActive) {
      navigator.removeRoute(route);
    }
  }

  void _closeOwnedDialog(DialogRoute<void> route) {
    _ownedDialogs.remove(route);
    final phase = WidgetsBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.transientCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _removeOwnedRoute(route));
    } else {
      _removeOwnedRoute(route);
    }
  }

  /// A progress dialog that cannot be closed. With [lines] its text follows
  /// them (one message per line) instead of the fixed [message].
  DialogRoute<void> _showProgress(String message,
          {ValueListenable<List<String>>? lines}) =>
      _showOwnedDialog(
        (_) => PopScope(
          canPop: false,
          child: AlertDialog(
            backgroundColor: AppTheme.charcoal,
            content: Row(children: [
              const CircularProgressIndicator(color: AppTheme.accent),
              const SizedBox(width: AppTheme.spaceLg),
              Expanded(
                child: lines == null
                    ? _PaywallText(message)
                    : ValueListenableBuilder<List<String>>(
                        valueListenable: lines,
                        builder: (_, current, __) => Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < current.length; i++)
                              Padding(
                                padding: EdgeInsets.only(
                                    top: i == 0 ? 0 : AppTheme.spaceSm),
                                child: _PaywallText(current[i]),
                              ),
                          ],
                        ),
                      ),
              ),
            ]),
          ),
        ),
        barrierDismissible: false,
      );

  /// The progress dialog for a store purchase or restore, worded by the
  /// stage the billing service reports. Close it with [_closeBillingProgress].
  ({DialogRoute<void> route, _BillingProgressText text}) _showBillingProgress(
      String firstMessage) {
    final text = _BillingProgressText(firstMessage);
    return (
      route: _showProgress(firstMessage, lines: text.lines),
      text: text,
    );
  }

  void _closeBillingProgress(
      ({DialogRoute<void> route, _BillingProgressText text}) progress) {
    _closeOwnedDialog(progress.route);
    progress.text.close();
  }

  void _showBillingError(String message) {
    if (!_canUpdateScreen) return;
    ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
      Builder(builder: (context) => PostDeeBalancedWrap(child: Text(ensureNoticeLanguage(
        _paywallMessage(context, message),
        postDeeLanguageCode(context),
        'ดำเนินการซื้อไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
        'Could not complete the purchase. Please try again later.',
      )))),
      tone: PostDeeToastTone.error,
    ));
  }

  // Maps a backend plan code (e.g. PRO, FREE) to a paywall card id.
  String? get _currentPlanId {
    final plan = _subscription?.plan.toUpperCase();

    return switch (plan) {
      'BUSINESS' => 'business',
      'PRO' => 'pro',
      'STARTER' => 'starter',
      'BASIC' || 'FREE' => 'basic',
      _ => null,
    };
  }

  // The current plan for emphasis and heading. It is the same source the
  // "current plan" badge uses, so a reload (after a top-up, or a retry) keeps
  // the last known plan and the heading, badges and primary button never
  // contradict each other. It is unknown only before the first load.
  String? get _settledCurrentPlanId => _currentPlanId;

  ({String? recommendedPlanId, String? primaryPlanId}) get _planEmphasis {
    final plans = _plans;
    return paywallPlanEmphasis(
      // A full or paused plan is never the recommended or primary one.
      offeredPlanIds: [for (final plan in plans) if (!plan.salesClosed) plan.id],
      currentPlanId: _settledCurrentPlanId,
      recommendedPlanId:
          plans.where((plan) => plan.isRecommended).firstOrNull?.id,
    );
  }

  List<_PlanOption> get _plans {
    final period = _effectivePeriod;
    final yearly = period == SubscriptionBillingPeriod.yearly;
    _PlanOption paid(
      String id,
      String name,
      String monthlyProductId, {
      required List<_PlanFeature> features,
      bool isRecommended = false,
      String? footnote,
    }) =>
        _PlanOption(
          id: id,
          name: name,
          price: yearly ? _yearlyPrice(id) : _price(monthlyProductId),
          priceDetail: yearly ? _yearlyPriceDetail(id) : null,
          subscribeLabel: _subscribeLabel(id, name, period),
          isCurrent: _isCurrentOffer(id, period),
          isRecommended: isRecommended,
          salesClosed: !_planSaleOpen(id),
          features: features,
          footnote: footnote,
        );

    return [
      _PlanOption(
        id: 'basic',
        name: 'Basic',
        price: _paywallText(context, 'ฟรี', 'Free'),
        isCurrent: _isCurrentOffer('basic', period),
        features: [
          // One-time welcome credits (2026-12-07); the server's offer, or
          // the default one from an older server.
          _PlanFeature(freeWelcomePlanFeatureText(
              postDeeLanguageCode(context), _subscription?.freeWelcome)),
          // Only while the free plan posts through its own service.
          if (freePlanPlatformsList(_subscription, _platformLabel)
              case final platforms?)
            _PlanFeature(_paywallText(context, 'โพสต์ได้เฉพาะ $platforms',
                'Posts to $platforms only')),
          const _PlanFeature('ลิงก์ร้าน: ใส่ได้ 2 ลิงก์'),
          const _PlanFeature('ไม่มีการตั้งเวลา', included: false),
        ],
      ),
      paid(
        'starter',
        'Starter',
        _service.starterProductId,
        features: [
          const _PlanFeature('โพสต์ 120 เครดิต/เดือน'),
          if (paidPlanExtraPlatformsList(_subscription, _platformLabel)
              case final platforms?)
            _PlanFeature(_paywallText(context,
                'โพสต์ได้ทุกช่องทาง รวม $platforms',
                'Posts to every channel, including $platforms')),
          const _PlanFeature('ลิงก์ร้าน: ใส่ได้ 7 ลิงก์'),
          const _PlanFeature('ตั้งเวลาล่วงหน้า 14 วัน'),
          const _PlanFeature('AI แคปชั่น 50 เครดิต/เดือน'),
          if (_subscription?.postStats.enabled == true)
            const _PlanFeature('สถิติโพสต์: ยอดวิว ไลก์ คอมเมนต์ และแชร์'),
          const _PlanFeature('ธีมลิงก์ร้าน: 3D การ์ตูน และพรีเมียม'),
          if (_extraAccountsFeature('STARTER') case final feature?) feature,
        ],
      ),
      paid(
        'pro',
        'Pro',
        _service.productId,
        isRecommended: true,
        features: [
          const _PlanFeature('โพสต์ 250 เครดิต/เดือน'),
          const _PlanFeature('ลิงก์ร้าน: ใส่ได้ 20 ลิงก์'),
          const _PlanFeature('รวมฟีเจอร์ใน Starter'),
          const _PlanFeature('ตั้งเวลาล่วงหน้า 30 วัน'),
          const _PlanFeature('AI แคปชั่น 120 เครดิต/เดือน'),
          if (_extraAccountsFeature('PRO') case final feature?) feature,
        ],
      ),
      if (_showsBusinessPlan)
        paid(
          'business',
          'Business',
          _service.businessProductId,
          // Business has 700 post credits a month (2026-12-09; unlimited from
          // 2026-11-24). Every plan also caps posts at 15 per connected
          // account per platform per day.
          footnote: 'บัญชีโซเชียลแต่ละบัญชีโพสต์ได้วันละไม่เกิน 15 โพสต์',
          features: [
            const _PlanFeature('โพสต์ 700 เครดิต/เดือน'),
            const _PlanFeature('ลิงก์ร้าน: ใส่ได้ 50 ลิงก์'),
            const _PlanFeature('รวมฟีเจอร์ใน Pro'),
            const _PlanFeature('ตั้งเวลาล่วงหน้า 30 วัน'),
            const _PlanFeature('AI แคปชั่น 220 เครดิต/เดือน'),
            if (_extraAccountsFeature('BUSINESS') case final feature?) feature,
          ],
        ),
    ];
  }

  /// How many more accounts [plan] can buy, from the server's
  /// `extraAccountSetsByPlan` (2026-12-09+): "buy up to N" for a plan that
  /// can, a greyed "cannot buy" line for one that cannot. Null without the
  /// field (older servers, or extra accounts switched off), so the cards
  /// stay as before.
  _PlanFeature? _extraAccountsFeature(String plan) {
    final most = _subscription?.extraAccountSetsByPlan?[plan];
    if (most == null) return null;
    if (most <= 0) {
      return _PlanFeature(
          _paywallText(context, 'ซื้อบัญชีเพิ่มไม่ได้', 'Cannot buy more accounts'),
          included: false);
    }
    return _PlanFeature(most == 1
        ? _paywallText(
            context, 'ซื้อบัญชีเพิ่มได้ 1 บัญชี', 'Buy up to 1 more account')
        : _paywallText(context, 'ซื้อบัญชีเพิ่มได้ $most บัญชี',
            'Buy up to $most more accounts'));
  }

  Future<void> _subscribe(_PlanOption plan) async {
    if (!_canUpdateScreen || !_canStartPlan(plan.id)) return;
    // The tab at the moment of the tap decides the product.
    final period = _effectivePeriod;

    setState(() => _isBillingInProgress = true);
    final progress = _showBillingProgress(_BillingProgressText.openingPayment);

    try {
      // Real store purchase → backend receipt verification → entitlement.
      final result = await _service.reportStages(
        progress.text.onStage,
        () => _usesSubscriptionChange
            ? _service.startSubscription(_service.productIdFor(plan.id, period))
            : switch (plan.id) {
                'business' => _service.purchaseBusiness(),
                'pro' => _service.startProSubscription(),
                _ => _service.startStarterSubscription(),
              },
      );
      if (!_canUpdateScreen) return;
      final before = _subscription;
      _applyVerifiedSubscription(result.subscription);
      if (result.changeTiming == SubscriptionChangeTiming.nextRenewal) {
        // The current plan stays until its paid period ends, so the plan has
        // not changed yet and onSubscribed is not called.
        if (_canUpdateScreen) _showScheduledChange();
        return;
      }
      widget.onSubscribed?.call(plan.id);
      if (_canUpdateScreen) {
        _reconnectAfter(_showSuccess(plan), before, result.subscription);
      }
    } on StoreSubscriptionPurchaseCancelledException {
      // Closing the native payment sheet is a normal cancellation.
    } on StoreSubscriptionPaymentPendingException {
      // A pay-later payment (for example at a convenience store) waits for
      // the store. It is not an error, even on a first purchase (B8).
      StorePaymentPendingNotes.note(_owner, plan.id);
      if (_canUpdateScreen) setState(() {});
    } on AuthSessionChangedException {
      _showBillingError('บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง');
    } on StoreSubscriptionConfirmationPendingException {
      if (_canUpdateScreen) setState(() {});
    } on StoreSubscriptionAlreadyCurrentException catch (error) {
      _showBillingError(error.message);
      // The store disagrees with the badge on screen; read it again.
      unawaited(_loadCurrentProduct());
    } on StorePlanSalesClosedException catch (error) {
      // The plan filled up after the page opened; show it as it is now.
      _showBillingError(error.message);
      unawaited(_loadSubscription());
    } on StoreSubscriptionException catch (error) {
      // Includes StoreBusinessPurchaseReconciliationException, whose message
      // names the action (Business or a plan change) that needs a restore.
      _showBillingError(error.message);
    } catch (_) {
      _showBillingError('สมัครไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      _closeBillingProgress(progress);
      if (_canUpdateScreen) setState(() => _isBillingInProgress = false);
    }
  }

  Future<void> _recheckPurchase() async {
    if (!_canUpdateScreen ||
        _isBillingInProgress ||
        !_service.hasPendingConfirmation) {
      return;
    }
    setState(() => _isBillingInProgress = true);
    final progress = _showProgress('กำลังตรวจสอบการซื้อ...');

    try {
      final result = await _service.retryPendingConfirmation();
      if (!_canUpdateScreen) return;
      final before = _subscription;
      _applyVerifiedSubscription(result.subscription);
      if (result.changeTiming == SubscriptionChangeTiming.nextRenewal) {
        // A confirmed scheduled change leaves the current plan in place.
        if (_canUpdateScreen) _showScheduledChange();
        return;
      }
      widget.onSubscribed?.call(result.subscription.plan.toLowerCase());
      if (_canUpdateScreen) {
        _reconnectAfter(
            _showRestoreSuccess(
              result.subscription.plan,
              title: 'ยืนยันการซื้อสำเร็จ',
            ),
            before,
            result.subscription);
      }
    } on AuthSessionChangedException {
      _showBillingError('บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง');
    } on StoreSubscriptionException catch (error) {
      // Includes StoreBusinessPurchaseReconciliationException.
      _showBillingError(error.message);
    } catch (_) {
      _showBillingError('ตรวจสอบการซื้อไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      _closeOwnedDialog(progress);
      if (_canUpdateScreen) setState(() => _isBillingInProgress = false);
    }
  }

  /// "ตรวจสอบอีกครั้ง" on a pay-later payment: asks the store again through
  /// the restore path. The plan starts once the store has the money.
  Future<void> _recheckPendingPayment() async {
    if (!_canUpdateScreen ||
        _isBillingInProgress ||
        _pendingPaymentPlan == null) {
      return;
    }
    setState(() => _isBillingInProgress = true);
    final progress = _showProgress('กำลังตรวจสอบการซื้อ...');
    try {
      final result = await _service.restoreSubscription();
      if (!_canUpdateScreen) return;
      final before = _subscription;
      _applyVerifiedSubscription(result.subscription);
      // Another plan came back (the one paid before): still waiting.
      if (_pendingPaymentPlan != null) {
        _showPaymentStillPending();
        return;
      }
      widget.onSubscribed?.call(result.subscription.plan.toLowerCase());
      if (_canUpdateScreen) {
        _reconnectAfter(
            _showRestoreSuccess(result.subscription.plan,
                title: 'ยืนยันการซื้อสำเร็จ'),
            before,
            result.subscription);
      }
    } on StoreSubscriptionPaymentPendingException {
      _showPaymentStillPending();
    } on StoreSubscriptionPurchaseCancelledException {
      // Nothing changed.
    } on AuthSessionChangedException {
      _showBillingError('บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง');
    } on StoreSubscriptionException catch (error) {
      // Nothing to restore yet: the store is still waiting for the money.
      if (error.message == 'ไม่พบการซื้อที่กู้คืนได้') {
        _showPaymentStillPending();
      } else {
        _showBillingError(error.message);
      }
    } catch (_) {
      _showBillingError('ตรวจสอบการซื้อไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      _closeOwnedDialog(progress);
      if (_canUpdateScreen) setState(() => _isBillingInProgress = false);
    }
  }

  Future<void> _restorePurchase() async {
    if (!_canUpdateScreen || _isBillingInProgress || _addonService.hasPendingPurchase) return;
    setState(() => _isBillingInProgress = true);
    final progress = _showBillingProgress(_BillingProgressText.checkingStore);

    try {
      final result = await _service.reportStages(
          progress.text.onStage, _service.restoreSubscription);
      if (!_canUpdateScreen) return;
      final before = _subscription;
      _applyVerifiedSubscription(result.subscription);
      widget.onSubscribed?.call(result.subscription.plan.toLowerCase());
      if (_canUpdateScreen) {
        _reconnectAfter(_showRestoreSuccess(result.subscription.plan), before,
            result.subscription);
      }
    } on StoreSubscriptionPurchaseCancelledException {
      // A canceled store flow has no error or confirmed entitlement to show.
    } on StoreSubscriptionPaymentPendingException {
      _showPaymentStillPending();
    } on AuthSessionChangedException {
      _showBillingError('บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง');
    } on StoreSubscriptionException catch (error) {
      // Includes StoreBusinessPurchaseReconciliationException.
      _showBillingError(error.message);
    } catch (_) {
      _showBillingError('กู้คืนการซื้อไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      _closeBillingProgress(progress);
      if (_canUpdateScreen) setState(() => _isBillingInProgress = false);
    }
  }

  /// The success mark in a purchase, restore or top-up dialog. The mark
  /// lands once as the dialog opens, because the dialog itself is the result
  /// that just arrived.
  static const _successMarkSize = 64.0;

  /// After [dialog] closes, opens Connect channels when the new plan needs
  /// channels connected again (see [PaywallScreen.reconnectAfterPurchase]).
  void _reconnectAfter(DialogRoute<void> dialog,
      SubscriptionStatusResult? before, SubscriptionStatusResult after) {
    if (!widget.reconnectAfterPurchase ||
        !planChangeMayNeedReconnect(before, after)) {
      return;
    }
    unawaited(() async {
      final needed = await planChangeNeedsReconnect(
          widget.loadConnections ?? _apiClient.listSocialConnections);
      if (!needed || !_canUpdateScreen) return;
      await dialog.popped;
      if (!mounted ||
          !_canUpdateScreen ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      await (widget.openReconnect ?? openPlanChangeReconnect)(context);
      // The purchase is done and so are the channels: go back to where the
      // plans were opened, which reads the channels again.
      if (mounted &&
          _canUpdateScreen &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    }());
  }

  DialogRoute<void> _showSuccess(_PlanOption plan) {
    return _showOwnedDialog(
      (context) => AlertDialog(
        backgroundColor: AppTheme.charcoal,
        icon: const PostDeeSuccessMark(
            key: ValueKey('paywall-subscribe-success-mark'),
            size: _successMarkSize),
        title: PostDeeBalancedWrap(child: Text(_paywallText(context, 'สมัคร ${plan.name} สำเร็จ', 'Subscribed to ${plan.name}'))),
        content: const _PaywallText('ปลดล็อกฟีเจอร์ของแพ็กเกจเรียบร้อยแล้ว',
            textAlign: TextAlign.center),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const _PaywallText('ตกลง'),
          ),
        ],
      ),
    );
  }

  void _showScheduledChange() {
    _showOwnedDialog(
      (context) => AlertDialog(
        key: const ValueKey('paywall-change-scheduled-dialog'),
        backgroundColor: AppTheme.charcoal,
        title: const _PaywallText('ตั้งเปลี่ยนแพ็กเกจแล้ว'),
        content: const _PaywallText(
            'แพ็กเกจใหม่จะเริ่มเมื่อรอบที่จ่ายแล้วหมด ระหว่างนี้ใช้แพ็กเกจเดิมได้ตามปกติ'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const _PaywallText('ตกลง'),
          ),
        ],
      ),
    );
  }

  DialogRoute<void> _showRestoreSuccess(String plan,
      {String title = 'กู้คืนการซื้อสำเร็จ'}) {
    return _showOwnedDialog(
      (context) => AlertDialog(
        backgroundColor: AppTheme.charcoal,
        icon: const PostDeeSuccessMark(
            key: ValueKey('paywall-restore-success-mark'),
            size: _successMarkSize),
        title: _PaywallText(title),
        content: PostDeeBalancedWrap(child: Text(
            _paywallText(
                context,
                'คืนสิทธิ์แพ็กเกจ ${_planDisplayName(plan)} เรียบร้อยแล้ว',
                '${_planDisplayName(plan)} plan access has been restored.'),
            textAlign: TextAlign.center)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const _PaywallText('ตกลง'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final emphasis = _planEmphasis;
    final plans = _plans;
    final showsPeriodSwitch = _showsPeriodSwitch;
    final footerNoteStyle = TextStyle(
      fontSize: AppTheme.fontMicro,
      height: 1.5,
      color: AppTheme.textMuted,
    );
    if (_showsWideWebLayout(context)) return _buildWideWeb(context);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: kToolbarHeight * (titleScale < 1 ? 1 : titleScale),
        title: const _PaywallText(
          'เลือกแพ็กเกจ',
          maxLines: 2,
          style: TextStyle(fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: DecoratedBox(
          decoration: AppTheme.screenBackground,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: AppTheme.screenPadding,
                  children: [
                    // A paying member needs no prompt: the title already
                    // says "Choose a plan".
                    if (!const {'starter', 'pro', 'business'}
                        .contains(_settledCurrentPlanId)) ...[
                      _PaywallText(
                        'อัปเกรดเพื่อปลดล็อกการตั้งเวลาและ AI แคปชั่น',
                        style: TextStyle(
                          fontSize: AppTheme.fontLabel,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceXs),
                    ],
                    _PaywallText(
                      '1 เครดิตโพสต์ = โพสต์ 1 ช่องทาง เช่น โพสต์คลิปเดียวลง 3 ช่องทางใช้ 3 เครดิต',
                      key: const ValueKey('paywall-unit-explainer'),
                      style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    ..._statusRows(),
                    if (!PostDeeLayout.canBuyPlans)
                      Padding(
                        padding:
                            const EdgeInsets.only(bottom: AppTheme.spaceMd),
                        child: PostDeeNotice(
                          key: const ValueKey('paywall-web-buy-in-app'),
                          subtle: true,
                          icon: Icons.smartphone_rounded,
                          message: _paywallMessage(context,
                              'สมัครหรือเปลี่ยนแพ็กเกจได้ในแอปมือถือ แพ็กเกจที่สมัครไว้ใช้บนเว็บนี้ได้เลย'),
                        ),
                      ),
                    if (showsPeriodSwitch) ...[
                      _buildPeriodSwitch(),
                      const SizedBox(height: AppTheme.spaceMd),
                    ],
                    for (
                        var index = 0;
                        index < plans.length;
                        index += 1
                      ) ...[
                        _PlanCard(
                          plan: plans[index],
                          period: _effectivePeriod,
                          showRecommended: !plans[index].isCurrent &&
                              plans[index].id == emphasis.recommendedPlanId,
                          isPrimary:
                              plans[index].id == emphasis.primaryPlanId,
                          showsSubscribe: PostDeeLayout.canBuyPlans,
                          onSubscribe: _canStartPlan(plans[index].id)
                              ? () => _subscribe(plans[index])
                              : null,
                        ),
                        if (index < plans.length - 1)
                          const SizedBox(height: 13),
                      ],
                    if (                        plans.isNotEmpty &&
                        _effectivePeriod ==
                            SubscriptionBillingPeriod.monthly) ...[
                      const SizedBox(height: AppTheme.spaceMd),
                      _PaywallText(
                        'ต่ออายุอัตโนมัติทุกเดือนจนกว่าจะยกเลิก',
                        key: const ValueKey('paywall-monthly-renewal-note'),
                        textAlign: TextAlign.center,
                        style: footerNoteStyle,
                      ),
                    ],
                    if (                        showsPeriodSwitch &&
                        _effectivePeriod ==
                            SubscriptionBillingPeriod.yearly) ...[
                      const SizedBox(height: AppTheme.spaceMd),
                      _PaywallText(
                        'ต่ออายุอัตโนมัติทุกปีจนกว่าจะยกเลิก เครดิตรายเดือนยังเริ่มรอบใหม่ทุกเดือน',
                        key: const ValueKey('paywall-yearly-renewal-note'),
                        textAlign: TextAlign.center,
                        style: footerNoteStyle,
                      ),
                    ],
                    if (                        showsPeriodSwitch &&
                        _billedPlanId != null) ...[
                      const SizedBox(height: AppTheme.spaceSm),
                      _PaywallText(
                        'สลับรายเดือน/รายปีหรือเปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด อัปเกรดมีผลทันที',
                        key: const ValueKey('paywall-change-timing-note'),
                        textAlign: TextAlign.center,
                        style: footerNoteStyle,
                      ),
                    ] else if (PostDeeLayout.canBuyPlans &&
                        _service.supportsInAppDowngrade &&
                        _billedPlanId != null) ...[
                      // Monthly only: an upgrade is charged and applies now
                      // (Google Play charges the prorated difference); a
                      // lower plan is scheduled for the next renewal.
                      const SizedBox(height: AppTheme.spaceSm),
                      _PaywallText(
                        'เปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด อัปเกรดมีผลทันที',
                        key: const ValueKey('paywall-change-timing-note'),
                        textAlign: TextAlign.center,
                        style: footerNoteStyle,
                      ),
                    ],
                    if (_leftoverCreditsLine() case final line?) ...[
                      const SizedBox(height: AppTheme.spaceSm),
                      PostDeeBalancedWrap(child: Text(
                        line,
                        key: const ValueKey('paywall-addon-balance'),
                        textAlign: TextAlign.center,
                        style: footerNoteStyle,
                      )),
                    ],
                    const SizedBox(height: 16),
                    if (_priceLoadFailed && PostDeeLayout.canBuyPlans)
                      TextButton(
                        key: const ValueKey('paywall-price-error'),
                        onPressed:
                            !_screenBinding.isCurrent || _isBillingInProgress
                            ? null
                            : _reloadPrices,
                        child: const _PaywallText('โหลดราคาอีกครั้ง'),
                      ),
                    if (_showsBusinessPlan &&
                        _businessPriceLoadFailed &&
                        PostDeeLayout.canBuyPlans)
                      TextButton(
                        key: const ValueKey('paywall-business-price-error'),
                        onPressed:
                            !_screenBinding.isCurrent || _isBillingInProgress
                                ? null
                                : _loadBusinessPrice,
                        child: const _PaywallText('โหลดราคา Business อีกครั้ง'),
                      ),
                    if (_service.supportsUnifiedRestore &&
                        PostDeeLayout.canBuyPlans) ...[
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: PostDeePressFeedback(child: OutlinedButton(
                          onPressed:
                              !_screenBinding.isCurrent ||
                                  _isBillingInProgress ||
                                  _addonService.hasPendingPurchase
                              ? null
                              : _restorePurchase,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.accentCyanInk,
                            side: BorderSide(color: AppTheme.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                            ),
                            textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                              fontSize: AppTheme.fontBody,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: const _PaywallText('กู้คืนการซื้อ'),
                        )),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _PaywallText(
                      // App Store guideline 2.3.10: iPhone copy names only
                      // Apple's store.
                      _isApplePlatform(context)
                          ? 'ราคาที่ต้องจ่ายคือราคาที่ App Store แสดง ยกเลิกการต่ออายุได้ทุกเมื่อในการตั้งค่า App Store'
                          : 'ราคาที่ต้องจ่ายคือราคาที่ร้านค้าแอปแสดง ยกเลิกการต่ออายุได้ทุกเมื่อใน App Store หรือ Google Play',
                      textAlign: TextAlign.center,
                      style: footerNoteStyle,
                    ),
                    const SizedBox(height: AppTheme.spaceXs),
                    // App Store guideline 3.1.2: subscriptions link the terms
                    // of use and the privacy policy where people buy them.
                    Wrap(
                      key: const ValueKey('paywall-legal-links'),
                      alignment: WrapAlignment.center,
                      spacing: AppTheme.spaceSm,
                      children: [
                        _PaywallLegalLink(
                          key: const ValueKey('paywall-terms'),
                          label: _paywallText(
                              context, 'ข้อกำหนดการใช้บริการ', 'Terms of service'),
                          document: PostDeeLegalDocuments.termsOfService,
                        ),
                        _PaywallLegalLink(
                          key: const ValueKey('paywall-privacy'),
                          label: _paywallText(context,
                              'นโยบายความเป็นส่วนตัว', 'Privacy policy'),
                          document: PostDeeLegalDocuments.privacyPolicy,
                        ),
                        JapanSellerNoticeLink(
                            key: const ValueKey('paywall-japan-seller'),
                            launch: widget.launchJapanSellerNotice),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The status rows above the plans (current plan loading or failed, a
  /// purchase or credit pack waiting for confirmation, the Business
  /// downgrade note), shared by the phone list and the wide website page.
  List<Widget> _statusRows() => [
        if (_isSubscriptionLoading)
          const _PaywallSubscriptionStatus(
            key: ValueKey('paywall-subscription-loading'),
            message: 'กำลังตรวจสอบแพ็กเกจปัจจุบัน...',
            isLoading: true,
          )
        else if (_subscriptionLoadError != null)
          _PaywallSubscriptionStatus(
            key: const ValueKey('paywall-subscription-error'),
            message: _screenBinding.isCurrent
                ? 'โหลดแพ็กเกจปัจจุบันไม่สำเร็จ กรุณาลองใหม่ก่อนสมัคร หรือกู้คืนการซื้อเดิม'
                : 'บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง',
            onRetry: _screenBinding.isCurrent
                ? _loadSubscription
                : null,
          ),
        if (_isSubscriptionLoading ||
            _subscriptionLoadError != null)
          const SizedBox(height: 13),
        if (_screenBinding.isCurrent &&
            _service.hasPendingConfirmation) ...[
          _PaywallSubscriptionStatus(
            key: const ValueKey(
              'paywall-purchase-awaiting-confirmation',
            ),
            message: _service.hasPendingStoreAcknowledgement
                ? 'การซื้อครั้งก่อนยังไม่เสร็จ อย่าซื้อซ้ำ กด "ตรวจสอบการซื้ออีกครั้ง"'
                : _service.hasPendingStoreOperation
                ? const StoreSubscriptionStorePendingException()
                      .message
                : const StoreSubscriptionConfirmationPendingException()
                      .message,
            onRetry: _isBillingInProgress ? null : _recheckPurchase,
            retryKey: const ValueKey('paywall-retry-purchase'),
            retryLabel: 'ตรวจสอบการซื้ออีกครั้ง',
          ),
          const SizedBox(height: 13),
        ],
        // A pay-later payment: calm, not red, and no second purchase.
        if (_screenBinding.isCurrent && _pendingPaymentPlan != null) ...[
          _PaywallSubscriptionStatus(
            key: const ValueKey('paywall-payment-pending'),
            icon: Icons.schedule,
            message:
                'รอร้านค้าแอปยืนยันการชำระเงิน แพ็กเกจจะเริ่มเมื่อชำระเงินแล้ว ไม่ต้องซื้อซ้ำ',
            onRetry: _isBillingInProgress ? null : _recheckPendingPayment,
            retryKey: const ValueKey('paywall-recheck-payment'),
            retryLabel: 'ตรวจสอบอีกครั้ง',
          ),
          const SizedBox(height: 13),
        ],
        // A credit pack bought before packs were retired, still
        // waiting for confirmation: credit it without a new sale.
        if (_screenBinding.isCurrent &&
            _addonService.hasPendingPurchase) ...[
          _buildAddonRecovery(),
          const SizedBox(height: AppTheme.spaceMd),
        ],
        if (                        _hasActivePurchasedBusiness &&
            !_service.supportsInAppDowngrade)
          Padding(
            padding:
                const EdgeInsets.only(bottom: AppTheme.spaceMd),
            child: PostDeeNotice(
              key: const ValueKey(
                  'paywall-business-manage-subscription'),
              message: _paywallMessage(context,
                  'จะลดแพ็กเกจ ให้เปลี่ยนหรือยกเลิกแพ็กเกจปัจจุบันในร้านค้าแอปก่อน'),
              icon: Icons.info_outline,
              color: AppTheme.textSecondary,
            ),
          ),
      ];

  /// The website's own plans page, beside the sidebar of a wide window.
  /// Phones, tablets and narrow windows never take it.
  bool _showsWideWebLayout(BuildContext context) =>
      PostDeeLayout.isWeb && (WebShellScope.maybeOf(context)?.wide ?? false);

  /// Content width from which the four plans sit in one row; below it they
  /// are two by two.
  static const _webFourColumnMinWidth = 1000.0;

  /// Plans side by side, with the same plan text, benefit and dash rules,
  /// status rows and notes as the phone list. The website cannot sell
  /// plans, so the "subscribe in the app" line leads the page as a notice
  /// bar and the member's own plan carries the accent border.
  Widget _buildWideWeb(BuildContext context) {
    final plans = _plans;
    final showsPeriodSwitch = _showsPeriodSwitch;
    final footerNoteStyle = TextStyle(
      fontSize: AppTheme.fontCaption,
      height: 1.5,
      color: AppTheme.textSecondary,
    );
    final monthly = _effectivePeriod == SubscriptionBillingPeriod.monthly;
    final content = PostDeeWebPageBody(
      key: const ValueKey('paywall-web-body'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const ValueKey('paywall-web-buy-in-app'),
            padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spaceLg, vertical: AppTheme.spaceMd),
            decoration: BoxDecoration(
              color: AppTheme.glass,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: [
                Icon(Icons.smartphone_rounded,
                    size: 20, color: AppTheme.accentCyanInk),
                const SizedBox(width: AppTheme.spaceMd),
                Expanded(
                  child: Wrap(
                    spacing: AppTheme.spaceMd,
                    runSpacing: AppTheme.spaceXs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _PaywallText(
                        'สมัครหรือเปลี่ยนแพ็กเกจได้ในแอปมือถือ แพ็กเกจที่สมัครไว้ใช้บนเว็บนี้ได้เลย',
                        style: AppTheme.bodyText
                            .copyWith(fontSize: AppTheme.fontButton),
                      ),
                      if (plans.isNotEmpty && monthly)
                        _PaywallText(
                          'ต่ออายุอัตโนมัติทุกเดือนจนกว่าจะยกเลิก',
                          key: const ValueKey('paywall-monthly-renewal-note'),
                          style: AppTheme.labelText,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.spaceLg + AppTheme.spaceXs),
          ..._statusRows(),
          if (showsPeriodSwitch) ...[
            _buildPeriodSwitch(),
            const SizedBox(height: AppTheme.spaceLg),
          ],
          LayoutBuilder(
            builder: (context, constraints) => _webPlanGrid(
              plans,
              columns: constraints.maxWidth >= _webFourColumnMinWidth ? 4 : 2,
            ),
          ),
          const SizedBox(height: AppTheme.spaceXl),
          _PaywallText(
            '1 เครดิตโพสต์ = โพสต์ 1 ช่องทาง เช่น โพสต์คลิปเดียวลง 3 ช่องทางใช้ 3 เครดิต',
            key: const ValueKey('paywall-unit-explainer'),
            textAlign: TextAlign.center,
            style: footerNoteStyle,
          ),
          if (showsPeriodSwitch && !monthly) ...[
            const SizedBox(height: AppTheme.spaceSm),
            _PaywallText(
              'ต่ออายุอัตโนมัติทุกปีจนกว่าจะยกเลิก เครดิตรายเดือนยังเริ่มรอบใหม่ทุกเดือน',
              key: const ValueKey('paywall-yearly-renewal-note'),
              textAlign: TextAlign.center,
              style: footerNoteStyle,
            ),
          ],
          if (showsPeriodSwitch && _billedPlanId != null) ...[
            const SizedBox(height: AppTheme.spaceSm),
            _PaywallText(
              'สลับรายเดือน/รายปีหรือเปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด อัปเกรดมีผลทันที',
              key: const ValueKey('paywall-change-timing-note'),
              textAlign: TextAlign.center,
              style: footerNoteStyle,
            ),
          ],
          if (_leftoverCreditsLine() case final line?) ...[
            const SizedBox(height: AppTheme.spaceSm),
            PostDeeBalancedWrap(child: Text(
              line,
              key: const ValueKey('paywall-addon-balance'),
              textAlign: TextAlign.center,
              style: footerNoteStyle,
            )),
          ],
          const SizedBox(height: AppTheme.spaceSm),
          _PaywallText(
            _isApplePlatform(context)
                ? 'ราคาที่ต้องจ่ายคือราคาที่ App Store แสดง ยกเลิกการต่ออายุได้ทุกเมื่อในการตั้งค่า App Store'
                : 'ราคาที่ต้องจ่ายคือราคาที่ร้านค้าแอปแสดง ยกเลิกการต่ออายุได้ทุกเมื่อใน App Store หรือ Google Play',
            textAlign: TextAlign.center,
            style: footerNoteStyle,
          ),
          const SizedBox(height: AppTheme.spaceXs),
          Wrap(
            key: const ValueKey('paywall-legal-links'),
            alignment: WrapAlignment.center,
            spacing: AppTheme.spaceLg,
            children: [
              _PaywallLegalLink(
                key: const ValueKey('paywall-terms'),
                label: _paywallText(
                    context, 'ข้อกำหนดการใช้บริการ', 'Terms of service'),
                document: PostDeeLegalDocuments.termsOfService,
              ),
              _PaywallLegalLink(
                key: const ValueKey('paywall-privacy'),
                label: _paywallText(
                    context, 'นโยบายความเป็นส่วนตัว', 'Privacy policy'),
                document: PostDeeLegalDocuments.privacyPolicy,
              ),
              JapanSellerNoticeLink(
                  key: const ValueKey('paywall-japan-seller'),
                  launch: widget.launchJapanSellerNotice),
            ],
          ),
        ],
      ),
    );
    final parent = widget.webParentTitle;
    if (parent == null) {
      final titleScale = MediaQuery.textScalerOf(context).scale(16) / 16;
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: kToolbarHeight * (titleScale < 1 ? 1 : titleScale),
          title: const _PaywallText(
            'เลือกแพ็กเกจ',
            maxLines: 2,
            style: TextStyle(
                fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700),
          ),
        ),
        body: content,
      );
    }
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PostDeeWebPageHeader(
            title: _paywallText(context, 'แพ็กเกจ', 'Plans'),
            breadcrumbs: [
              WebBreadcrumb(
                parent,
                key: const ValueKey('paywall-web-breadcrumb'),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          Expanded(child: content),
        ],
      ),
    );
  }

  /// [plans] in rows of [columns] equal-height cards. A short last row keeps
  /// the cards at the same width as the rows above it.
  Widget _webPlanGrid(List<_PlanOption> plans, {required int columns}) {
    final rows = <Widget>[];
    for (var start = 0; start < plans.length; start += columns) {
      final row = plans.skip(start).take(columns).toList();
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < columns; index++) ...[
              if (index > 0) const SizedBox(width: AppTheme.spaceLg),
              Expanded(
                child: index < row.length
                    ? _PlanCard(
                        plan: row[index],
                        period: _effectivePeriod,
                        webStyle: true,
                        showsSubscribe: PostDeeLayout.canBuyPlans,
                        onSubscribe: _canStartPlan(row[index].id)
                            ? () => _subscribe(row[index])
                            : null,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ));
    }
    return Column(
      key: ValueKey('paywall-web-plans-$columns'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < rows.length; index++) ...[
          if (index > 0) const SizedBox(height: AppTheme.spaceLg),
          rows[index],
        ],
      ],
    );
  }

  /// Monthly / Yearly choice for the main plans; the Yearly label carries the
  /// largest saving the store prices allow.
  Widget _buildPeriodSwitch() {
    final saving = _largestYearlySaving;
    final period = _effectivePeriod;
    return Wrap(
      key: const ValueKey('paywall-period-switch'),
      spacing: AppTheme.spaceSm,
      runSpacing: AppTheme.spaceXs,
      children: [
        PostDeePressFeedback(child: ChoiceChip(
          key: const ValueKey('paywall-period-monthly'),
          label: const _PaywallText('รายเดือน'),
          selected: period == SubscriptionBillingPeriod.monthly,
          showCheckmark: false,
          onSelected: (_) => _selectPeriod(SubscriptionBillingPeriod.monthly),
        )),
        PostDeePressFeedback(child: ChoiceChip(
          key: const ValueKey('paywall-period-yearly'),
          label: Text(saving == null
              ? _paywallText(context, 'รายปี', 'Yearly')
              : _paywallText(context, 'รายปี · ประหยัดสูงสุด $saving%',
                  'Yearly · Save up to $saving%')),
          selected: period == SubscriptionBillingPeriod.yearly,
          showCheckmark: false,
          onSelected: (_) => _selectPeriod(SubscriptionBillingPeriod.yearly),
        )),
      ],
    );
  }

  void _showAddonHelp() {
    if (!_canUpdateScreen) return;
    _showOwnedDialog((dialogContext) => AlertDialog(
      title: const _PaywallText('ช่วยตรวจสอบการซื้อ'),
      scrollable: true,
      content: SelectableText(_paywallMessage(dialogContext,
        _isApplePlatform(dialogContext)
            ? 'อย่าซื้อซ้ำระหว่างที่รายการเดิมยังรอยืนยัน '
                'คุณปิดหน้านี้ได้ แล้วกลับมาตรวจสอบการซื้อแพ็กเติมอีกครั้ง\n\n'
                'หากชำระเงินแล้วแต่เครดิตยังไม่เข้า ติดต่อ postdee.support@gmail.com '
                'พร้อมเลขคำสั่งซื้อหรือหลักฐานจาก App Store '
                'และอีเมลบัญชี PostDee ที่ใช้ซื้อ ไม่ต้องส่งรหัสผ่าน'
            : 'อย่าซื้อซ้ำระหว่างที่รายการเดิมยังรอยืนยัน '
                'คุณปิดหน้านี้ได้ แล้วกลับมาตรวจสอบการซื้อแพ็กเติมอีกครั้ง\n\n'
                'หากชำระเงินแล้วแต่เครดิตยังไม่เข้า ติดต่อ postdee.support@gmail.com '
                'พร้อมเลขคำสั่งซื้อหรือหลักฐานจาก Google Play / App Store '
                'และอีเมลบัญชี PostDee ที่ใช้ซื้อ ไม่ต้องส่งรหัสผ่าน',
      )),
      actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(),
        child: const _PaywallText('รับทราบ'))],
    ));
  }

  /// Leftover purchased credits, shown while any remain. Every paid plan,
  /// Business included since it has a monthly limit again (2026-12-09), can
  /// spend them; a plan without a monthly limit (an older server's
  /// unlimited Business) shows none.
  String? _leftoverCreditsLine() {
    final subscription = _subscription;
    if (subscription == null || subscription.unlimitedPosts) {
      return null;
    }
    final catalog = _addonCatalog;
    final posts = catalog?.addonPostUnits ?? subscription.addonPostUnits;
    final captions = catalog?.addonAiCaptions ?? subscription.addonAiCaptions;
    if (posts <= 0 && captions <= 0) return null;
    return _paywallText(context,
        'เครดิตซื้อเพิ่มคงเหลือ: โพสต์ $posts · AI $captions',
        'Purchased credits left: $posts post · $captions AI');
  }

  Widget _buildAddonRecovery() => _PaywallSubscriptionStatus(
        key: const ValueKey('paywall-addon-pending-main'),
        message: const StoreAddonPendingException().message,
        onRetry: _addonService.supportsPlatform && _canUpdateScreen &&
                !_isBillingInProgress
            ? _recheckAddon
            : null,
        retryKey: const ValueKey('paywall-retry-addon'),
        retryLabel: 'ตรวจสอบการซื้อแพ็กเติมอีกครั้ง',
        trailing: TextButton(
            key: const ValueKey('paywall-addon-help'),
            onPressed: _canUpdateScreen ? _showAddonHelp : null,
            child: const _PaywallText('ขอความช่วยเหลือเรื่องการซื้อ')),
      );
}

class _PaywallSubscriptionStatus extends StatelessWidget {
  const _PaywallSubscriptionStatus({
    super.key,
    required this.message,
    this.isLoading = false,
    this.onRetry,
    this.retryKey = const ValueKey('paywall-retry-subscription'),
    this.retryLabel = 'ลองใหม่',
    this.trailing,
    this.icon = Icons.cloud_off_outlined,
  });

  final String message;
  final IconData icon;
  final bool isLoading;
  final VoidCallback? onRetry;
  final Key retryKey;
  final String retryLabel;
  final Widget? trailing;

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  icon,
                  size: 20,
                  color: AppTheme.textSecondary,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: _PaywallText(
                  message,
                  style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          if (onRetry != null)
            TextButton(
              key: retryKey,
              onPressed: onRetry,
              child: _PaywallText(retryLabel),
            ),
          if (trailing case final trailing?) trailing,
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.onSubscribe,
    this.showRecommended = false,
    this.isPrimary = false,
    this.period = SubscriptionBillingPeriod.monthly,
    this.showsSubscribe = true,
    this.webStyle = false,
  });

  final _PlanOption plan;
  final VoidCallback? onSubscribe;

  /// The wide website's card: the web card radius and, because nothing can
  /// be bought there, the accent border and an "Active" badge on the
  /// member's own plan instead of the recommended plan.
  final bool webStyle;

  /// False on the website, which cannot sell plans; the card then lists
  /// what the plan includes without a button.
  final bool showsSubscribe;

  /// The billing period [plan]'s price is shown for; a change cross-fades
  /// the price lines (see [_PaywallPriceSwap]).
  final SubscriptionBillingPeriod period;

  /// Shows the recommended badge and accent border (see [paywallPlanEmphasis]).
  final bool showRecommended;

  /// Keeps the filled subscribe button; other plans get an outlined one.
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final subscribeKey = ValueKey('paywall-subscribe-${plan.id}');
    final subscribeLabel = Text(plan.subscribeLabel);
    final subscribeTextStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: AppTheme.fontBody,
          fontWeight: FontWeight.w700,
        );
    final accentBorder = webStyle ? plan.isCurrent : showRecommended;
    return Container(
      key: webStyle ? ValueKey('paywall-web-plan-${plan.id}') : null,
      padding: EdgeInsets.all(
          webStyle ? AppTheme.spaceLg + AppTheme.spaceXs : 17),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(
            webStyle ? AppTheme.radiusMd : AppTheme.radiusLg),
        border: accentBorder
            ? Border.all(color: AppTheme.accent, width: 2)
            : Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PostDeeBalancedWrap(child: Text(
                plan.name,
                style: TextStyle(
                  fontSize: AppTheme.fontHeading,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              )),
              if (showRecommended)
                const _PlanBadge(
                  label: 'แนะนำ',
                  background: AppTheme.actionBackground,
                  foreground: Colors.white,
                ),
              if (plan.isCurrent && webStyle)
                _PlanBadge(
                  key: const ValueKey('paywall-web-current-badge'),
                  label: 'ใช้งานอยู่',
                  background: AppTheme.statusDoneBackground,
                  foreground: AppTheme.statusDoneInk,
                )
              else if (plan.isCurrent)
                _PlanBadge(
                  label: 'แพ็กเกจปัจจุบัน',
                  background: AppTheme.borderSoft,
                  foreground: AppTheme.textMuted,
                ),
            ],
          ),
          const SizedBox(height: 4),
          _PaywallPriceSwap(
            period: period,
            content: (plan.price, plan.priceDetail),
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
          _PaywallText(
            plan.price,
            key: ValueKey('paywall-price-${plan.id}'),
            style: TextStyle(
              fontSize: AppTheme.fontTitle,
              fontWeight: FontWeight.w700,
              color: plan.id == 'basic'
                  ? AppTheme.textSecondary
                  : AppTheme.accentCyanInk,
            ),
          ),
          // Store rules: the billed amount above stays the most prominent
          // price; this line is smaller and never bolder.
          if (plan.priceDetail case final detail?) ...[
            const SizedBox(height: 2),
            PostDeeBalancedWrap(child: Text(
              detail,
              key: ValueKey('paywall-price-detail-${plan.id}'),
              style: TextStyle(
                fontSize: AppTheme.fontCaption,
                height: 1.4,
                color: AppTheme.textSecondary,
              ),
            )),
          ],
          ],
            ),
          ),
          const SizedBox(height: 13),
          for (final feature in plan.features)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      feature.included ? Icons.check_circle : Icons.remove,
                      color: feature.included
                          ? AppTheme.accentCyanInk
                          : AppTheme.textMuted,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PaywallText(
                      feature.text,
                      style: TextStyle(
                        fontSize: AppTheme.fontCaption,
                        height: 1.4,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (plan.footnote case final footnote?)
            Padding(
              padding: const EdgeInsets.only(left: 26, bottom: 8),
              child: _PaywallText(
                footnote,
                key: ValueKey('paywall-plan-footnote-${plan.id}'),
                style: TextStyle(
                  fontSize: AppTheme.fontMicro,
                  height: 1.4,
                  color: AppTheme.textMuted,
                ),
              ),
            ),
          if (plan.salesClosed && !plan.isCurrent && plan.id != 'basic') ...[
            // The website shows it too, although it sells nothing.
            const SizedBox(height: 7),
            PlanSalesClosedLabel(
              label: planSalesFullLabel(context),
              note: planSalesFullNote(context),
              buttonKey: ValueKey('paywall-sales-closed-${plan.id}'),
              noteKey: ValueKey('paywall-sales-closed-note-${plan.id}'),
              textStyle: subscribeTextStyle,
            ),
          ] else if (showsSubscribe && !plan.isCurrent && plan.id != 'basic') ...[
            const SizedBox(height: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: isPrimary
                  ? PostDeePressFeedback(child: FilledButton(
                      key: subscribeKey,
                      onPressed: onSubscribe,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.actionBackground,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusMd),
                        ),
                        textStyle: subscribeTextStyle,
                      ),
                      child: subscribeLabel,
                    ))
                  // Secondary plans keep the theme's outlined look, tinted
                  // like the restore button below the plans.
                  : PostDeePressFeedback(child: OutlinedButton(
                      key: subscribeKey,
                      onPressed: onSubscribe,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.accentCyanInk,
                        textStyle: subscribeTextStyle,
                      ),
                      child: subscribeLabel,
                    )),
            ),
          ],
        ],
      ),
    );
  }
}

/// Cross-fades a plan's price lines in place when the seller switches
/// Monthly / Yearly: the old lines leave upward over
/// [PostDeeMotion.stateExit] while the new ones arrive from just below over
/// [PostDeeMotion.stateChange]. The box follows the new lines, so nothing
/// around it moves more than their real size difference. Only a [period]
/// change that also changes [content] plays; the first build, prices
/// arriving from the store, a plan refresh and reduced motion simply show
/// the new lines. The leaving copy takes no taps and is hidden from screen
/// readers.
class _PaywallPriceSwap extends StatefulWidget {
  const _PaywallPriceSwap({
    required this.period,
    required this.content,
    required this.child,
  });

  final SubscriptionBillingPeriod period;
  final Object? content;
  final Widget child;

  @override
  State<_PaywallPriceSwap> createState() => _PaywallPriceSwapState();
}

class _PaywallPriceSwapState extends State<_PaywallPriceSwap>
    with SingleTickerProviderStateMixin {
  static const _travel = 6.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PostDeeMotion.stateChange,
    value: 1,
  );
  Widget? _leaving;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!postDeeMotionAllowed(context)) _settle();
  }

  @override
  void didUpdateWidget(covariant _PaywallPriceSwap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!postDeeMotionAllowed(context)) {
      _settle();
      return;
    }
    if (widget.period == oldWidget.period ||
        widget.content == oldWidget.content) {
      return;
    }
    _leaving = oldWidget.child;
    _controller.forward(from: 0).whenCompleteOrCancel(() {
      if (!mounted || _controller.value < 1) return;
      setState(() => _leaving = null);
    });
  }

  void _settle() {
    _controller.stop();
    _controller.value = 1;
    _leaving = null;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final t = _controller.value;
          final arrive = PostDeeMotion.enter.transform(t);
          final exitShare = PostDeeMotion.stateExit.inMicroseconds /
              PostDeeMotion.stateChange.inMicroseconds;
          final leave =
              PostDeeMotion.exit.transform((t / exitShare).clamp(0.0, 1.0));
          final leaving = _leaving;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Transform.translate(
                offset: Offset(0, _travel * (1 - arrive)),
                child: PostDeeFade(opacity: arrive, child: child),
              ),
              if (leaving != null && t < 1)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Transform.translate(
                        offset: Offset(0, -_travel * leave),
                        child: PostDeeFade(opacity: 1 - leave, child: leaving),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

class _PlanBadge extends StatelessWidget {
  const _PlanBadge({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTheme.pillRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: _PaywallText(
          label,
          style: TextStyle(
            fontSize: AppTheme.fontMicro,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
      ),
    );
  }
}

/// Progress text for one store purchase or restore. It follows the billing
/// service's stages and, when confirming a payment takes a while, adds a
/// note not to buy again.
class _BillingProgressText {
  _BillingProgressText(String firstMessage)
      : lines = ValueNotifier<List<String>>([firstMessage]);

  static const openingPayment = 'กำลังเปิดหน้าชำระเงิน...';
  static const paymentReceived = 'ชำระเงินแล้ว กำลังยืนยันแพ็กเกจ...';
  static const confirmingPlan = 'กำลังยืนยันแพ็กเกจ...';
  static const slowConfirmation = 'อาจใช้เวลาสักครู่ ไม่ต้องกดซื้อซ้ำ';
  static const checkingStore = 'กำลังตรวจสอบกับร้านค้าแอป...';
  static const updatingPlan = 'กำลังอัปเดตแพ็กเกจ...';

  /// How long confirming may run before the do-not-buy-again note shows.
  static const slowConfirmationDelay = Duration(seconds: 10);

  final ValueNotifier<List<String>> lines;
  Timer? _slowTimer;
  var _closed = false;

  void onStage(StoreSubscriptionStage stage) {
    if (_closed) return;
    switch (stage) {
      case StoreSubscriptionStage.confirmingPurchase:
        _confirm(paymentReceived);
      case StoreSubscriptionStage.confirmingScheduledChange:
        _confirm(confirmingPlan);
      case StoreSubscriptionStage.updatingRestoredPlan:
        lines.value = const [updatingPlan];
    }
  }

  void _confirm(String message) {
    lines.value = [message];
    _slowTimer?.cancel();
    _slowTimer = Timer(slowConfirmationDelay, () {
      if (!_closed) lines.value = [message, slowConfirmation];
    });
  }

  /// Stops all updates. The notifier is disposed after the next frame,
  /// once the closed dialog can no longer be built; removing its listener
  /// from a disposed notifier is allowed.
  void close() {
    if (_closed) return;
    _closed = true;
    _slowTimer?.cancel();
    SchedulerBinding.instance.addPostFrameCallback((_) => lines.dispose());
  }
}

class _PaywallText extends StatelessWidget {
  const _PaywallText(this.message,
      {super.key, this.style, this.textAlign, this.maxLines});

  final String message;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => PostDeeBalancedWrap(child: Text(
        _paywallMessage(context, message),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
      ));
}

String _paywallText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

/// A plan's usual name ("Starter") for an API plan id such as "STARTER".
String _planDisplayName(String plan) =>
    switch (plan.trim().toUpperCase()) {
      'BASIC' => 'Basic',
      'STARTER' => 'Starter',
      'PRO' => 'Pro',
      'BUSINESS' => 'Business',
      _ => plan,
    };

String _platformLabel(String apiValue) {
  for (final platform in SocialPlatform.values) {
    if (platform.apiValue == apiValue) return platform.label;
  }
  return apiValue;
}

bool _isApplePlatform(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.iOS;

/// A small text link from the paywall to an in-app legal document.
class _PaywallLegalLink extends StatelessWidget {
  const _PaywallLegalLink(
      {super.key, required this.label, required this.document});

  final String label;
  final LegalDocument document;

  @override
  Widget build(BuildContext context) => PostDeePressFeedback(
        child: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => LegalDocumentScreen(document: document))),
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.accentCyanInk,
            minimumSize: const Size(0, 40),
            textStyle: AppTheme.uiFont(
                fontSize: AppTheme.fontCaption, fontWeight: FontWeight.w600),
          ),
          child: PostDeeBalancedWrap(child: Text(label)),
        ),
      );
}

String _paywallMessage(BuildContext context, String message) {
  return localizePaywallMessage(context, message);
}

/// Translate known billing copy only; store product text and unknown messages
/// must not acquire a meaning from another feature's translation catalog.
String localizePaywallMessage(BuildContext context, String message) {
  final languageCode = postDeeLanguageCode(context);
  final localized = localizeApiErrorMessage(message, languageCode);
  if (localized != message || languageCode == 'th') return localized;
  final english = _englishPaywallMessages[message] ??
      (_englishPaywallMessages.containsValue(message) ? message : null);
  return english == null ? message
      : translatePostDeeEnglish(languageCode, english);
}

// Translate app-owned messages at presentation time. Prices and product names
// remain store content; only the error renderer applies the language guard.
const _englishPaywallMessages = <String, String>{
  'ใช้งานอยู่': 'Active',
  'ยกเลิกการซื้อแล้ว': 'Purchase canceled',
  'ร้านค้าแอปมีปัญหาชั่วคราว กรุณาลองใหม่ภายหลัง':
      'The app store has a temporary problem. Please try again later.',
  'เชื่อมต่อร้านค้าแอปไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่':
      'Could not connect to the app store. Check your internet connection and try again.',
  'การชำระเงินครั้งก่อนยังรอยืนยัน อย่าซื้อซ้ำ กรุณาตรวจสอบการซื้ออีกครั้ง':
      'Your last payment is still pending. Do not buy again. Check your purchase again.',
  'แพ็กเกจนี้ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง':
      'This plan is unavailable for purchase. Please try again later.',
  'บัญชีหรืออุปกรณ์นี้ยังไม่อนุญาตให้ซื้อ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป':
      'Purchases are not allowed for this account or device. Check your app store settings.',
  'คุณสมัครแพ็กเกจนี้อยู่แล้ว กรุณากดกู้คืนการซื้อ':
      'You already have this subscription. Restore your purchases.',
  'ดำเนินการซื้อไม่สำเร็จ กรุณาลองใหม่ภายหลัง':
      'Could not complete the purchase. Please try again later.',
  'ระบบซื้อแพ็กเกจยังไม่พร้อม กรุณาลองใหม่ภายหลัง':
      'Purchases are not ready. Please try again later.',
  planSalesClosedMessage:
      'This plan is full for now. You have not been charged. Try another plan or come back later.',
  'แพ็กเกจ Business ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง':
      'Business subscriptions are unavailable for purchase. Please try again later.',
  'ยังโหลดราคา Business ไม่ได้ กรุณาลองใหม่':
      'Could not load the Business price. Please try again.',
  'ระบบกู้คืนการซื้อยังไม่พร้อม กรุณาลองใหม่ภายหลัง':
      'Restore purchases is not ready. Please try again later.',
  'อุปกรณ์นี้ยังซื้อผ่านร้านค้าแอปไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป':
      'App store purchases are unavailable on this device. Check your app store settings.',
  'ยังยืนยันแพ็กเกจไม่ได้ อย่าซื้อซ้ำ กรุณาตรวจสอบการซื้ออีกครั้ง':
      'Your plan is not confirmed yet. Do not buy again. Check your purchase again.',
  'ตรวจสอบหลักฐานการซื้อไม่สำเร็จ กรุณากู้คืนการซื้อหรือลองใหม่ภายหลัง':
      'Could not verify the purchase receipt. Restore purchases or try again later.',
  'กรุณาเข้าสู่ระบบอีกครั้งก่อนซื้อแพ็กเกจ':
      'Please sign in again before purchasing a plan.',
  'ยังเริ่มชำระเงินไม่ได้ กรุณาลองใหม่':
      'Could not start payment. Please try again.',
  'ซื้อแพ็กเกจได้บน Android และ iPhone เท่านั้น':
      'Store subscriptions are available on Android and iPhone only.',
  'กรุณากู้คืนการซื้อ หรือตรวจสอบแพ็กเกจที่สมัครไว้ในร้านค้าแอปที่ใช้ซื้อ ก่อนสมัคร Business':
      'Restore purchases or check your current subscription in the app store you used before subscribing to Business.',
  'จะลดแพ็กเกจ ให้เปลี่ยนหรือยกเลิกแพ็กเกจปัจจุบันในร้านค้าแอปก่อน':
      'To move to a lower plan, change or cancel your current subscription in the app store first.',
  'โหลดราคา Business อีกครั้ง': 'Reload Business price',
  'โพสต์ 700 เครดิต/เดือน': '700 post credits/month',
  'บัญชีโซเชียลแต่ละบัญชีโพสต์ได้วันละไม่เกิน 15 โพสต์':
      'Each social account can post up to 15 times a day',
  'ลิงก์ร้าน: ใส่ได้ 50 ลิงก์': 'Store link: up to 50 links',
  'รวมฟีเจอร์ใน Pro': 'Includes Pro features',
  'AI แคปชั่น 220 เครดิต/เดือน':
      'AI captions: 220 credits/month',
  'เลือกแพ็กเกจ': 'Choose a plan',
  'อัปเกรดเพื่อปลดล็อกการตั้งเวลาและ AI แคปชั่น':
      'Upgrade to unlock scheduling and AI captions',
  'กำลังโหลดราคา...': 'Loading prices...',
  'ยังโหลดราคาไม่ได้': 'Price not loaded',
  'ดูราคาในแอปมือถือ': 'See prices in the mobile app',
  'สมัครหรือเปลี่ยนแพ็กเกจได้ในแอปมือถือ แพ็กเกจที่สมัครไว้ใช้บนเว็บนี้ได้เลย':
      'Subscribe or change your plan in the mobile app. Your plan works on this website too.',
  'กำลังตรวจสอบแพ็กเกจปัจจุบัน...': 'Checking current plan...',
  'โหลดแพ็กเกจปัจจุบันไม่สำเร็จ กรุณาลองใหม่ก่อนสมัคร หรือกู้คืนการซื้อเดิม':
      'Could not load your current plan. Try again before subscribing, or restore your previous purchase.',
  'บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง':
      'The signed-in account has changed. Please reopen the plans page.',
  'การซื้อครั้งก่อนยังไม่เสร็จ อย่าซื้อซ้ำ กด "ตรวจสอบการซื้ออีกครั้ง"':
      'Your last purchase is not finished yet. Do not buy again. Tap "Check purchase again".',
  'ตรวจสอบการซื้ออีกครั้ง': 'Check purchase again',
  'โหลดราคาอีกครั้ง': 'Reload prices',
  'กู้คืนการซื้อ': 'Restore purchases',
  'ราคาที่ต้องจ่ายคือราคาที่ร้านค้าแอปแสดง ยกเลิกการต่ออายุได้ทุกเมื่อใน App Store หรือ Google Play':
      'You pay the price your app store shows. Cancel renewal at any time in the App Store or Google Play.',
  'ราคาที่ต้องจ่ายคือราคาที่ App Store แสดง ยกเลิกการต่ออายุได้ทุกเมื่อในการตั้งค่า App Store':
      'You pay the price the App Store shows. Cancel renewal at any time in your App Store settings.',
  'ต่ออายุอัตโนมัติทุกเดือนจนกว่าจะยกเลิก': 'Renews automatically every month until you cancel',
  'รายเดือน': 'Monthly',
  'รายปี': 'Yearly',
  'ต่ออายุอัตโนมัติทุกปีจนกว่าจะยกเลิก เครดิตรายเดือนยังเริ่มรอบใหม่ทุกเดือน':
      'Renews automatically every year until you cancel. Monthly credits still reset every month.',
  'สลับรายเดือน/รายปีหรือเปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด อัปเกรดมีผลทันที':
      'Switching between monthly and yearly, or to a lower plan, starts when your paid period ends. Upgrades apply at once.',
  'เปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด อัปเกรดมีผลทันที':
      'A lower plan starts when your paid period ends. Upgrades apply at once.',
  'ตั้งเปลี่ยนแพ็กเกจแล้ว': 'Plan change scheduled',
  'แพ็กเกจใหม่จะเริ่มเมื่อรอบที่จ่ายแล้วหมด ระหว่างนี้ใช้แพ็กเกจเดิมได้ตามปกติ':
      'Your new plan starts when your current paid period ends. Until then, your current plan stays active.',
  'กรุณากู้คืนการซื้อ หรือตรวจสอบแพ็กเกจที่สมัครไว้ในร้านค้าแอปที่ใช้ซื้อ ก่อนเปลี่ยนแพ็กเกจ':
      'Restore purchases or check your current subscription in the app store you used before changing plans.',
  'คุณใช้แพ็กเกจนี้อยู่แล้ว':
      'You are already on this plan.',
  'ยังโหลดราคาแพ็กเกจนี้ไม่ได้ กรุณาลองใหม่':
      'Could not load the price of this plan. Please try again.',
  'ลิงก์ร้าน: ใส่ได้ 2 ลิงก์': 'Store link: up to 2 links',
  'ไม่มีการตั้งเวลา': 'No scheduling',
  'โพสต์ 120 เครดิต/เดือน': '120 post credits/month',
  'ลิงก์ร้าน: ใส่ได้ 7 ลิงก์': 'Store link: up to 7 links',
  'ตั้งเวลาล่วงหน้า 14 วัน': 'Schedule up to 14 days ahead',
  'AI แคปชั่น 50 เครดิต/เดือน':
      'AI captions: 50 credits/month',
  'สถิติโพสต์: ยอดวิว ไลก์ คอมเมนต์ และแชร์':
      'Post stats: views, likes, comments and shares',
  'ธีมลิงก์ร้าน: 3D การ์ตูน และพรีเมียม':
      'Store link themes: 3D, Cartoon and Premium',
  'โพสต์ 250 เครดิต/เดือน': '250 post credits/month',
  'ลิงก์ร้าน: ใส่ได้ 20 ลิงก์': 'Store link: up to 20 links',
  'รวมฟีเจอร์ใน Starter': 'Includes Starter features',
  'ตั้งเวลาล่วงหน้า 30 วัน': 'Schedule up to 30 days ahead',
  'AI แคปชั่น 120 เครดิต/เดือน':
      'AI captions: 120 credits/month',
  'แนะนำ': 'Recommended',
  'แพ็กเกจปัจจุบัน': 'Current plan',
  'ลองใหม่': 'Try again',
  'กำลังตรวจสอบการซื้อ...': 'Checking your purchase...',
  'กำลังเปิดหน้าชำระเงิน...': 'Opening payment...',
  'ชำระเงินแล้ว กำลังยืนยันแพ็กเกจ...':
      'Payment received. Confirming your plan...',
  'กำลังยืนยันแพ็กเกจ...': 'Confirming your plan...',
  'อาจใช้เวลาสักครู่ ไม่ต้องกดซื้อซ้ำ':
      "This can take a moment. Please don't buy again.",
  'กำลังตรวจสอบกับร้านค้าแอป...': 'Checking with the app store...',
  'กำลังอัปเดตแพ็กเกจ...': 'Updating your plan...',
  'ยืนยันการซื้อสำเร็จ': 'Purchase confirmed',
  'กู้คืนการซื้อสำเร็จ': 'Purchases restored',
  'ปลดล็อกฟีเจอร์ของแพ็กเกจเรียบร้อยแล้ว':
      'Your plan features are now unlocked.',
  'ตกลง': 'OK',
  'สมัครไม่สำเร็จ ลองใหม่อีกครั้ง': 'Could not subscribe. Please try again.',
  'ตรวจสอบการซื้อไม่สำเร็จ ลองใหม่อีกครั้ง':
      'Could not check your purchase. Please try again.',
  'กู้คืนการซื้อไม่สำเร็จ ลองใหม่อีกครั้ง':
      'Could not restore purchases. Please try again.',
  'เติมเครดิตสำเร็จ': 'Credits added',
  'เพิ่มเครดิตโพสต์ 100 เครดิต และเครดิต AI 50 เครดิตแล้ว เครดิตซื้อเพิ่มไม่หมดอายุ และจะใช้เครดิตรายเดือนก่อน':
      'Added 100 post credits and 50 AI credits. Purchased credits do not expire. Your monthly credits are used first.',
  '1 เครดิตโพสต์ = โพสต์ 1 ช่องทาง เช่น โพสต์คลิปเดียวลง 3 ช่องทางใช้ 3 เครดิต':
      '1 post credit = 1 post to 1 channel. One video to 3 channels uses 3 credits.',
  'ตรวจสอบการซื้อแพ็กเติมอีกครั้ง': 'Check credit pack purchase again',
  'ขอความช่วยเหลือเรื่องการซื้อ': 'Get purchase help',
  'ช่วยตรวจสอบการซื้อ': 'Purchase help',
  'รับทราบ': 'Got it',
  'อย่าซื้อซ้ำระหว่างที่รายการเดิมยังรอยืนยัน '
      'คุณปิดหน้านี้ได้ แล้วกลับมาตรวจสอบการซื้อแพ็กเติมอีกครั้ง\n\n'
      'หากชำระเงินแล้วแต่เครดิตยังไม่เข้า ติดต่อ postdee.support@gmail.com '
      'พร้อมเลขคำสั่งซื้อหรือหลักฐานจาก Google Play / App Store '
      'และอีเมลบัญชี PostDee ที่ใช้ซื้อ ไม่ต้องส่งรหัสผ่าน':
      'Do not buy again while your previous purchase is awaiting confirmation. You can close this page and check the credit pack purchase again later.\n\n'
          'If you have paid but your credits have not arrived, contact postdee.support@gmail.com with your order number or proof of purchase from Google Play / App Store and the PostDee account email used for the purchase. Do not send your password.',
  'อย่าซื้อซ้ำระหว่างที่รายการเดิมยังรอยืนยัน '
      'คุณปิดหน้านี้ได้ แล้วกลับมาตรวจสอบการซื้อแพ็กเติมอีกครั้ง\n\n'
      'หากชำระเงินแล้วแต่เครดิตยังไม่เข้า ติดต่อ postdee.support@gmail.com '
      'พร้อมเลขคำสั่งซื้อหรือหลักฐานจาก App Store '
      'และอีเมลบัญชี PostDee ที่ใช้ซื้อ ไม่ต้องส่งรหัสผ่าน':
      'Do not buy again while your previous purchase is awaiting confirmation. You can close this page and check the credit pack purchase again later.\n\n'
          'If you have paid but your credits have not arrived, contact postdee.support@gmail.com with your order number or proof of purchase from the App Store and the PostDee account email used for the purchase. Do not send your password.',
  'รายการเดิมยังรอยืนยัน กรุณาตรวจสอบการซื้ออีกครั้งโดยไม่ต้องซื้อซ้ำ':
      'Your previous purchase is awaiting confirmation. Check it again without buying again.',
  'ยังไม่ทราบผลการซื้อครั้งก่อน อย่าซื้อซ้ำ กรุณาตรวจสอบการซื้ออีกครั้ง':
      'The result of your last purchase is not known yet. Do not buy again. Check your purchase again.',
  'ร้านค้าแอปรับการซื้อแล้ว แต่ PostDee ยังยืนยันแพ็กเกจไม่ได้ อย่าซื้อซ้ำ กรุณาตรวจสอบการซื้ออีกครั้ง':
      'The app store has processed your purchase, but PostDee has not confirmed your plan yet. Do not buy again. Check your purchase again.',
  'ร้านค้ายังไม่ยืนยันผลการซื้อ กรุณาตรวจสอบรายการเดิมก่อนซื้อซ้ำ':
      'Your store has not confirmed the purchase result yet. Check your previous purchase before buying again.',
  'ยกเลิกการซื้อแพ็กเติมแล้ว': 'Credit pack purchase canceled',
  'ยังไม่เริ่มชำระเงิน กรุณาโหลดแพ็กเติมแล้วลองใหม่':
      'Payment has not started. Reload the credit pack and try again.',
  'ไม่มีรายการซื้อที่รอยืนยัน': 'There is no purchase awaiting confirmation.',
  'รอร้านค้าแอปยืนยันการชำระเงิน แพ็กเกจจะเริ่มเมื่อชำระเงินแล้ว ไม่ต้องซื้อซ้ำ':
      'Waiting for the app store to confirm your payment. Your plan starts once it is paid. No need to buy again.',
  'ร้านค้าแอปยังไม่ได้รับการชำระเงิน แพ็กเกจจะเริ่มเมื่อชำระเงินแล้ว':
      'The app store has not received your payment yet. Your plan starts once it is paid.',
  'ตรวจสอบอีกครั้ง': 'Check again',
  'ตอนนี้ยังซื้อแพ็กเกจในแอปไม่ได้ กรุณาลองใหม่ภายหลัง':
      'Plans cannot be bought in the app right now. Please try again later.',
  'ตอนนี้ยังกู้คืนการซื้อไม่ได้ กรุณาลองใหม่ภายหลัง':
      'Purchases cannot be restored right now. Please try again later.',
  'พบการซื้อของคุณแล้ว แต่ยังเปิดแพ็กเกจให้ไม่ได้ กรุณาติดต่อทีม PostDee':
      'We found your purchase but could not turn on your plan. Please contact PostDee support.',
  'ตรวจสอบแพ็กเกจที่สมัครไม่สำเร็จ กรุณาลองใหม่อีกครั้ง':
      'Could not check your subscription. Please try again.',
  'ไม่พบการซื้อที่กู้คืนได้':
      'No purchase to restore was found.',
  'ร้านค้ายังไม่รองรับแพ็กเติมในรุ่นนี้':
      'Your store does not support credit packs in this version.',
  'แพ็กเติมนี้รองรับบน Android และ iPhone เท่านั้น':
      'Credit packs are supported on Android and iPhone only.',
  'แพ็กเติมยังไม่พร้อมซื้อสำหรับบัญชีนี้ กรุณาตรวจสอบแพ็กเกจอีกครั้ง':
      'Credit packs are not available for this account. Please check your plan again.',
  'ยังโหลดแพ็กเติมจากร้านค้าไม่ได้ กรุณาลองใหม่':
      'Could not load the credit pack from your store. Please try again.',
  'ระบบซื้อเครดิตยังไม่พร้อม กรุณาโหลดแพ็กเติมใหม่':
      'Credit purchases are unavailable. Please reload the credit pack.',
  'รายการนี้ได้รับการคืนเงินหรือยกเลิกแล้ว จึงไม่เพิ่มเครดิต':
      'This purchase was refunded or canceled, so no credits were added.',
};
