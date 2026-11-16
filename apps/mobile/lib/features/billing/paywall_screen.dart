import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/auth/auth_session.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../legal/legal_document_screen.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_success_mark.dart';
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
    this.subscribeLabel = '',
    this.isCurrent = false,
    this.isRecommended = false,
  });

  final String id;
  final String name;

  /// The amount the store bills, always the most prominent price.
  final String price;

  /// Smaller secondary line under a yearly price (per-month average and
  /// saving), never more prominent than [price].
  final String? priceDetail;
  final String subscribeLabel;
  final List<_PlanFeature> features;
  final bool isCurrent;
  final bool isRecommended;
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
  });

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
  AddonCatalogResult? _addonCatalog;
  StoreProductInfo? _addonProduct;
  final _addonProducts = <String, StoreProductInfo>{};
  final _addonProductsLoading = <String>{};
  final _addonProductFailures = <String>{};
  var _addonLoading = true;
  var _addonLoadFailed = false;
  var _addonLoadGeneration = 0;
  var _showAddons = false;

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

  Future<void> _loadAddon() async {
    if (!_canUpdateScreen) return;
    final generation = ++_addonLoadGeneration;
    setState(() {
      _addonLoading = true;
      _addonLoadFailed = false;
      _addonProduct = null;
      _addonProducts.clear();
      _addonProductsLoading.clear();
      _addonProductFailures.clear();
    });
    try {
      final catalog = await _addonService.loadCatalog();
      if (!_canUpdateScreen || generation != _addonLoadGeneration) return;
      final tiers = catalog.products;
      if (tiers != null) {
        final available = tiers.where((tier) =>
            _addonService.supportsPlatform && tier.enabled && tier.eligible).toList();
        setState(() {
          _addonCatalog = catalog;
          _addonLoading = false;
          _addonProductsLoading.addAll(available.map((tier) => tier.productId));
        });
        await Future.wait(available.map((tier) async {
          StoreProductInfo? product;
          try {
            product = await _addonService.loadProductFor(catalog, tier);
          } catch (_) {
            // One unavailable store item must not hide the other packs.
          }
          if (!_canUpdateScreen || generation != _addonLoadGeneration) return;
          final loadedProduct = product;
          setState(() {
            _addonProductsLoading.remove(tier.productId);
            if (loadedProduct != null && loadedProduct.id == tier.productId &&
                loadedProduct.price.trim().isNotEmpty) {
              _addonProducts[tier.productId] = loadedProduct;
            } else {
              _addonProductFailures.add(tier.productId);
            }
          });
        }));
        return;
      }
      final product = _addonService.supportsPlatform && catalog.enabled && catalog.eligible
          ? await _addonService.loadProduct(catalog) : null;
      if (!_canUpdateScreen || generation != _addonLoadGeneration) return;
      setState(() { _addonCatalog = catalog; _addonProduct = product; _addonLoading = false; });
    } catch (_) {
      if (!_canUpdateScreen || generation != _addonLoadGeneration) return;
      setState(() { _addonLoading = false; _addonLoadFailed = true; });
    }
  }

  bool _canBuyAddonTier(AddonCatalogProduct tier) =>
      _addonService.supportsPlatform && _canUpdateScreen &&
      !_addonLoading && !_addonLoadFailed && !_isBillingInProgress &&
      !_service.hasPendingConfirmation && !_addonService.hasPendingPurchase &&
      !_isSubscriptionLoading && _subscriptionLoadError == null &&
      _subscription != null && tier.enabled && tier.eligible &&
      !_addonProductsLoading.contains(tier.productId) &&
      _addonProducts.containsKey(tier.productId);

  Future<void> _buyAddon({bool retry = false, String? productId}) async {
    final tier = _addonCatalog?.products
        ?.where((item) => item.productId == productId).firstOrNull;
    final canStart = productId == null
        ? _addonCatalog?.products == null && _addonProduct != null &&
            _addonCatalog?.enabled == true && _addonCatalog?.eligible == true
        : tier != null && _canBuyAddonTier(tier);
    if (!_canUpdateScreen || !_addonService.supportsPlatform || _isBillingInProgress || _service.hasPendingConfirmation ||
        (!retry && (_addonService.hasPendingPurchase || !canStart))) {
      return;
    }
    setState(() => _isBillingInProgress = true);
    final progress = _showProgress(retry ? 'กำลังตรวจสอบการซื้อ...' : 'กำลังซื้อแพ็กเติม...');
    try {
      final result = retry ? await _addonService.retryPendingPurchase()
          : productId == null ? await _addonService.purchase()
          : await _addonService.purchaseProduct(productId);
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
        content: Text(_paywallText(context,
          'เพิ่มโพสต์ ${result.postUnits} เครดิต และ AI แคปชั่น ${result.aiCaptions} เครดิตแล้ว เครดิตซื้อเพิ่มไม่หมดอายุ และใช้โควตารายเดือนก่อน',
          'Added ${result.postUnits} post units and ${result.aiCaptions} AI caption credits. Purchased credits do not expire. Your monthly quota is used first.'),
          textAlign: TextAlign.center),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const _PaywallText('ตกลง'))],
      ));
      unawaited(_loadAddon());
    } on AuthSessionChangedException {
      _showBillingError('บัญชีเปลี่ยนแล้ว กรุณาเปิดหน้าแพ็กเกจใหม่');
    } on StoreAddonPendingException {
      if (_canUpdateScreen) setState(() {});
    } on StoreAddonException catch (error) {
      _showBillingError(error.message);
    } on StoreSubscriptionException catch (error) {
      // Includes StoreBusinessPurchaseReconciliationException, whose message
      // names the action that needs a restore first.
      _showBillingError(error.message);
    } catch (_) {
      _showBillingError('ซื้อแพ็กเติมไม่สำเร็จ กรุณาลองใหม่');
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

  bool get _showsBusinessPlan =>
      (_service.supportsBusinessSubscriptions &&
          _subscription?.businessPlanAvailable == true) ||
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
        _subscriptionLoadError == null &&
        _subscription != null &&
        _canChangeToPlan(planId) &&
        !_isCurrentOffer(planId, period) &&
        !_isUnconfirmedOwnPlan(planId) &&
        (period == SubscriptionBillingPeriod.monthly ||
            _yearlyProductFor(planId) != null) &&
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

  String _price(String productId) {
    final price = _products[productId]?.price.trim();
    if (price != null && price.isNotEmpty) {
      return _paywallText(context, '$price/เดือน', '$price/month');
    }
    if (productId == _service.businessProductId) {
      return _isBusinessPriceLoading ? 'กำลังโหลดราคา...' : 'ตรวจราคาในร้านค้า';
    }
    return _isPriceLoading ? 'กำลังโหลดราคา...' : 'ตรวจราคาในร้านค้า';
  }

  /// The billed yearly amount, shown in the same place and style as the
  /// monthly price.
  String _yearlyPrice(String planId) {
    final price = _yearlyProductFor(planId)?.price.trim();
    if (price != null) return _paywallText(context, '$price/ปี', '$price/year');
    return _isYearlyPriceLoading ? 'กำลังโหลดราคา...' : 'ตรวจราคาในร้านค้า';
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
    final billed = _showsPeriodSwitch ? _billedPlanId : null;
    if (billed == null) {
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
      _addonProduct = null;
      _addonProducts.clear();
      _addonProductsLoading.clear();
      _addonProductFailures.clear();
      _addonLoading = false;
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

  DialogRoute<void> _showProgress(String message) => _showOwnedDialog(
        (_) => PopScope(
          canPop: false,
          child: AlertDialog(
            backgroundColor: AppTheme.charcoal,
            content: Row(children: [
              const CircularProgressIndicator(color: AppTheme.accent),
              const SizedBox(width: AppTheme.spaceLg),
              Expanded(child: _PaywallText(message)),
            ]),
          ),
        ),
        barrierDismissible: false,
      );

  void _showBillingError(String message) {
    if (!_canUpdateScreen) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Builder(builder: (context) => Text(ensureNoticeLanguage(
        _paywallMessage(context, message),
        postDeeLanguageCode(context),
        'ดำเนินการซื้อไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
        'Could not complete the purchase. Please try again later.',
      ))),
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
      offeredPlanIds: [for (final plan in plans) plan.id],
      currentPlanId: _settledCurrentPlanId,
      recommendedPlanId:
          plans.where((plan) => plan.isRecommended).firstOrNull?.id,
    );
  }

  /// "Connect N account sets" for [plan], only when the server lists account
  /// sets for every plan (account sets switched on).
  _PlanFeature? _accountSetsFeature(String plan) {
    final count = _subscription?.socialAccountSetsByPlan?[plan];
    if (count == null) return null;
    return _PlanFeature(count == 1
        ? _paywallText(
            context,
            'เชื่อมได้ 1 ชุดบัญชี (TikTok, YouTube, Instagram, Facebook)',
            'Connect 1 account set (TikTok, YouTube, Instagram and Facebook)')
        : _paywallText(
            context,
            'เชื่อมได้ $count ชุดบัญชี (แต่ละชุดมี TikTok, YouTube, Instagram, Facebook)',
            'Connect $count account sets (each with TikTok, YouTube, Instagram and Facebook)'));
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
    }) =>
        _PlanOption(
          id: id,
          name: name,
          price: yearly ? _yearlyPrice(id) : _price(monthlyProductId),
          priceDetail: yearly ? _yearlyPriceDetail(id) : null,
          subscribeLabel: _subscribeLabel(id, name, period),
          isCurrent: _isCurrentOffer(id, period),
          isRecommended: isRecommended,
          features: features,
        );

    return [
      _PlanOption(
        id: 'basic',
        name: 'Basic',
        price: _paywallText(context, 'ฟรี', 'Free'),
        isCurrent: _isCurrentOffer('basic', period),
        features: [
          const _PlanFeature('โพสต์ฟรี 3 เครดิต/เดือนหลังยืนยันเบอร์'),
          const _PlanFeature('ลิงก์ร้านสูงสุด 2 ลิงก์'),
          if (_accountSetsFeature('BASIC') case final feature?) feature,
          const _PlanFeature('ต้องยืนยันเบอร์ก่อนโพสต์', included: false),
          const _PlanFeature('ไม่มี AI แคปชั่นและการตั้งเวลา', included: false),
        ],
      ),
      paid(
        'starter',
        'Starter',
        _service.starterProductId,
        features: [
          const _PlanFeature('โพสต์หลายช่องทาง 120 เครดิต/เดือน'),
          const _PlanFeature('ลิงก์ร้านสูงสุด 7 ลิงก์'),
          if (_accountSetsFeature('STARTER') case final feature?) feature,
          const _PlanFeature('ตั้งเวลาล่วงหน้า 14 วัน + ปฏิทิน'),
          const _PlanFeature('AI แคปชั่นจากเสียง + ภาพ 50 เครดิต/เดือน'),
          const _PlanFeature('ลายน้ำอัตโนมัติ'),
        ],
      ),
      paid(
        'pro',
        'Pro',
        _service.productId,
        isRecommended: true,
        features: [
          const _PlanFeature('โพสต์หลายช่องทาง 250 เครดิต/เดือน'),
          const _PlanFeature('ลิงก์ร้านสูงสุด 20 ลิงก์'),
          if (_accountSetsFeature('PRO') case final feature?) feature,
          const _PlanFeature('รวมฟีเจอร์ใน Starter'),
          const _PlanFeature('ตั้งเวลาล่วงหน้า 30 วัน'),
          const _PlanFeature('AI แคปชั่นจากเสียง + ภาพ 120 เครดิต/เดือน'),
        ],
      ),
      if (_showsBusinessPlan)
        paid(
          'business',
          'Business',
          _service.businessProductId,
          features: [
            const _PlanFeature('โพสต์หลายช่องทาง 400 เครดิต/เดือน'),
            const _PlanFeature('ลิงก์ร้านสูงสุด 50 ลิงก์'),
            if (_accountSetsFeature('BUSINESS') case final feature?) feature,
            const _PlanFeature('รวมฟีเจอร์ใน Pro'),
            const _PlanFeature('ตั้งเวลาล่วงหน้า 30 วัน'),
            const _PlanFeature('AI แคปชั่นจากเสียง + ภาพ 220 เครดิต/เดือน'),
          ],
        ),
    ];
  }

  Future<void> _subscribe(_PlanOption plan) async {
    if (!_canUpdateScreen || !_canStartPlan(plan.id)) return;
    // The tab at the moment of the tap decides the product.
    final period = _effectivePeriod;

    setState(() => _isBillingInProgress = true);
    final progress = _showProgress('กำลังดำเนินการสั่งซื้อ...');

    try {
      // Real store purchase → backend receipt verification → entitlement.
      final result = _usesSubscriptionChange
          ? await _service
              .startSubscription(_service.productIdFor(plan.id, period))
          : switch (plan.id) {
              'business' => await _service.purchaseBusiness(),
              'pro' => await _service.startProSubscription(),
              _ => await _service.startStarterSubscription(),
            };
      if (!_canUpdateScreen) return;
      _applyVerifiedSubscription(result.subscription);
      if (result.changeTiming == SubscriptionChangeTiming.nextRenewal) {
        // The current plan stays until its paid period ends, so the plan has
        // not changed yet and onSubscribed is not called.
        if (_canUpdateScreen) _showScheduledChange();
        return;
      }
      widget.onSubscribed?.call(plan.id);
      if (_canUpdateScreen) _showSuccess(plan);
    } on StoreSubscriptionPurchaseCancelledException {
      // Closing the native payment sheet is a normal cancellation.
    } on AuthSessionChangedException {
      _showBillingError('บัญชีเปลี่ยนแล้ว กรุณาเปิดหน้าแพ็กเกจใหม่');
    } on StoreSubscriptionConfirmationPendingException {
      if (_canUpdateScreen) setState(() {});
    } on StoreSubscriptionAlreadyCurrentException catch (error) {
      _showBillingError(error.message);
      // The store disagrees with the badge on screen; read it again.
      unawaited(_loadCurrentProduct());
    } on StoreSubscriptionException catch (error) {
      // Includes StoreBusinessPurchaseReconciliationException, whose message
      // names the action (Business or a plan change) that needs a restore.
      _showBillingError(error.message);
    } catch (_) {
      _showBillingError('สมัครไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      _closeOwnedDialog(progress);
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
      _applyVerifiedSubscription(result.subscription);
      if (result.changeTiming == SubscriptionChangeTiming.nextRenewal) {
        // A confirmed scheduled change leaves the current plan in place.
        if (_canUpdateScreen) _showScheduledChange();
        return;
      }
      widget.onSubscribed?.call(result.subscription.plan.toLowerCase());
      if (_canUpdateScreen) {
        _showRestoreSuccess(
          result.subscription.plan,
          title: 'ยืนยันการซื้อสำเร็จ',
        );
      }
    } on AuthSessionChangedException {
      _showBillingError('บัญชีเปลี่ยนแล้ว กรุณาเปิดหน้าแพ็กเกจใหม่');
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

  Future<void> _restorePurchase() async {
    if (!_canUpdateScreen || _isBillingInProgress || _addonService.hasPendingPurchase) return;
    setState(() => _isBillingInProgress = true);
    final progress = _showProgress('กำลังกู้คืนการซื้อ...');

    try {
      final result = await _service.restoreSubscription();
      if (!_canUpdateScreen) return;
      _applyVerifiedSubscription(result.subscription);
      widget.onSubscribed?.call(result.subscription.plan.toLowerCase());
      if (_canUpdateScreen) _showRestoreSuccess(result.subscription.plan);
    } on StoreSubscriptionPurchaseCancelledException {
      // A canceled store flow has no error or confirmed entitlement to show.
    } on AuthSessionChangedException {
      _showBillingError('บัญชีเปลี่ยนแล้ว กรุณาเปิดหน้าแพ็กเกจใหม่');
    } on StoreSubscriptionException catch (error) {
      // Includes StoreBusinessPurchaseReconciliationException.
      _showBillingError(error.message);
    } catch (_) {
      _showBillingError('กู้คืนการซื้อไม่สำเร็จ ลองใหม่อีกครั้ง');
    } finally {
      _closeOwnedDialog(progress);
      if (_canUpdateScreen) setState(() => _isBillingInProgress = false);
    }
  }

  /// The success mark in a purchase, restore or top-up dialog. The mark
  /// lands once as the dialog opens, because the dialog itself is the result
  /// that just arrived.
  static const _successMarkSize = 64.0;

  void _showSuccess(_PlanOption plan) {
    _showOwnedDialog(
      (context) => AlertDialog(
        backgroundColor: AppTheme.charcoal,
        icon: const PostDeeSuccessMark(
            key: ValueKey('paywall-subscribe-success-mark'),
            size: _successMarkSize),
        title: Text(_paywallText(context, 'สมัคร ${plan.name} สำเร็จ', 'Subscribed to ${plan.name}')),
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

  void _showRestoreSuccess(String plan,
      {String title = 'กู้คืนการซื้อสำเร็จ'}) {
    _showOwnedDialog(
      (context) => AlertDialog(
        backgroundColor: AppTheme.charcoal,
        icon: const PostDeeSuccessMark(
            key: ValueKey('paywall-restore-success-mark'),
            size: _successMarkSize),
        title: _PaywallText(title),
        content: Text(
            _paywallText(context, 'คืนสิทธิ์แพ็กเกจ ${plan.toUpperCase()} เรียบร้อยแล้ว', '${plan.toUpperCase()} plan access has been restored.'),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.spaceLg,
                  AppTheme.spaceMd,
                  AppTheme.spaceLg,
                  AppTheme.spaceXs,
                ),
                child: Wrap(
                  spacing: AppTheme.spaceSm,
                  runSpacing: AppTheme.spaceXs,
                  children: [
                    PostDeePressFeedback(child: ChoiceChip(
                      key: const ValueKey('paywall-main-plans-category'),
                      label: const _PaywallText('แพ็กเกจหลัก'),
                      selected: !_showAddons,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _showAddons = false),
                    )),
                    PostDeePressFeedback(child: ChoiceChip(
                      key: const ValueKey('paywall-addons-category'),
                      label: const _PaywallText('แพ็กเกจเสริม'),
                      selected: _showAddons,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _showAddons = true),
                    )),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  key: ValueKey(_showAddons),
                  padding: AppTheme.screenPadding,
                  children: [
                    if (!_showAddons) ...[
                      _PaywallText(
                        const {'starter', 'pro', 'business'}
                                .contains(_settledCurrentPlanId)
                            ? 'เลือกแพ็กเกจที่เหมาะกับการใช้งานของคุณ'
                            : 'อัปเกรดเพื่อปลดล็อกการตั้งเวลาและ AI แคปชั่น',
                        style: TextStyle(
                          fontSize: AppTheme.fontLabel,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppTheme.spaceXs),
                      _PaywallText(
                        '1 เครดิต = โพสต์ 1 ช่องทาง เช่น โพสต์คลิปเดียวลง 3 ช่องทางใช้ 3 เครดิต',
                        key: const ValueKey('paywall-unit-explainer'),
                        style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary),
                      ),
                      const SizedBox(height: 16),
                    ],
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
                            : 'บัญชีเปลี่ยนแล้ว กรุณาเปิดหน้าแพ็กเกจใหม่',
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
                            ? 'ร้านค้ายังปิดรายการซื้อไม่สำเร็จ กรุณาตรวจสอบรายการเดิมก่อนซื้อซ้ำ'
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
                    if (!_showAddons && _screenBinding.isCurrent &&
                        _addonService.hasPendingPurchase) ...[
                      _PaywallSubscriptionStatus(
                        key: const ValueKey('paywall-addon-pending-main'),
                        message: const StoreAddonPendingException().message,
                        onRetry: () => setState(() => _showAddons = true),
                        retryKey: const ValueKey('paywall-open-pending-addon'),
                        retryLabel: 'ดูแพ็กเกจเสริม',
                      ),
                      const SizedBox(height: AppTheme.spaceMd),
                    ],
                    if (!_showAddons &&
                        _hasActivePurchasedBusiness &&
                        !_service.supportsInAppDowngrade)
                      Padding(
                        padding:
                            const EdgeInsets.only(bottom: AppTheme.spaceMd),
                        child: PostDeeNotice(
                          key: const ValueKey(
                              'paywall-business-manage-subscription'),
                          message: _paywallMessage(context,
                              'จัดการสมาชิกเดิมในร้านค้าก่อนเปลี่ยนเป็นแพ็กเกจที่เล็กลง'),
                          icon: Icons.info_outline,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    if (!_showAddons && showsPeriodSwitch) ...[
                      _buildPeriodSwitch(),
                      const SizedBox(height: AppTheme.spaceMd),
                    ],
                    if (!_showAddons)
                      for (
                        var index = 0;
                        index < plans.length;
                        index += 1
                      ) ...[
                        _PlanCard(
                          plan: plans[index],
                          showRecommended: !plans[index].isCurrent &&
                              plans[index].id == emphasis.recommendedPlanId,
                          isPrimary:
                              plans[index].id == emphasis.primaryPlanId,
                          onSubscribe: _canStartPlan(plans[index].id)
                              ? () => _subscribe(plans[index])
                              : null,
                        ),
                        if (index < plans.length - 1)
                          const SizedBox(height: 13),
                      ],
                    if (!_showAddons &&
                        plans.isNotEmpty &&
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
                    if (!_showAddons &&
                        showsPeriodSwitch &&
                        _effectivePeriod ==
                            SubscriptionBillingPeriod.yearly) ...[
                      const SizedBox(height: AppTheme.spaceMd),
                      _PaywallText(
                        'ต่ออายุอัตโนมัติทุกปีจนกว่าจะยกเลิก · โควตายังรีเซ็ตทุกเดือน',
                        key: const ValueKey('paywall-yearly-renewal-note'),
                        textAlign: TextAlign.center,
                        style: footerNoteStyle,
                      ),
                    ],
                    if (!_showAddons &&
                        showsPeriodSwitch &&
                        _billedPlanId != null) ...[
                      const SizedBox(height: AppTheme.spaceSm),
                      _PaywallText(
                        'สลับรายเดือน/รายปีหรือเปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด · อัปเกรดมีผลทันที',
                        key: const ValueKey('paywall-change-timing-note'),
                        textAlign: TextAlign.center,
                        style: footerNoteStyle,
                      ),
                    ],
                    if (_showAddons && _showsAddonCard)
                      _addonCatalog?.products != null
                          ? _buildAddonTiers() : _buildAddonCard(),
                    if (_showAddons && !_showsAddonCard)
                      PostDeeNotice(
                        key: const ValueKey('paywall-addons-empty'),
                        message: _paywallMessage(context, 'ยังไม่มีแพ็กเกจเสริมเปิดขาย'),
                        icon: Icons.inventory_2_outlined,
                        color: AppTheme.textSecondary,
                      ),
                    const SizedBox(height: 16),
                    if (_priceLoadFailed)
                      TextButton(
                        key: const ValueKey('paywall-price-error'),
                        onPressed:
                            !_screenBinding.isCurrent || _isBillingInProgress
                            ? null
                            : _reloadPrices,
                        child: const _PaywallText('โหลดราคาจากร้านค้าอีกครั้ง'),
                      ),
                    if (_showsBusinessPlan && _businessPriceLoadFailed)
                      TextButton(
                        key: const ValueKey('paywall-business-price-error'),
                        onPressed:
                            !_screenBinding.isCurrent || _isBillingInProgress
                                ? null
                                : _loadBusinessPrice,
                        child: const _PaywallText('โหลดราคา Business อีกครั้ง'),
                      ),
                    if (_service.supportsUnifiedRestore) ...[
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: PostDeePressFeedback(child: OutlinedButton.icon(
                          onPressed:
                              !_screenBinding.isCurrent ||
                                  _isBillingInProgress ||
                                  _addonService.hasPendingPurchase
                              ? null
                              : _restorePurchase,
                          icon: const Icon(Icons.restore, size: 19),
                          label: const _PaywallText('กู้คืนการซื้อ'),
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
                        )),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _PaywallText(
                      // App Store guideline 2.3.10: iPhone copy names only
                      // Apple's store.
                      _isApplePlatform(context)
                          ? 'ราคาจริงจะแสดงตามร้านค้าของแต่ละประเทศ · ยกเลิกการต่ออายุได้ทุกเมื่อในการตั้งค่า App Store'
                          : 'ราคาจริงจะแสดงตามร้านค้าของแต่ละประเทศ · ยกเลิกการต่ออายุได้ทุกเมื่อใน App Store หรือ Google Play',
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
                              context, 'ข้อกำหนดการใช้งาน', 'Terms of service'),
                          document: PostDeeLegalDocuments.termsOfService,
                        ),
                        _PaywallLegalLink(
                          key: const ValueKey('paywall-privacy'),
                          label: _paywallText(context,
                              'นโยบายความเป็นส่วนตัว', 'Privacy policy'),
                          document: PostDeeLegalDocuments.privacyPolicy,
                        ),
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

  // A new catalog owns its sale offers; the scalar flags belong to the legacy
  // pack. Loading, recovery, and owned credits remain visible in either format.
  bool get _showsAddonCard {
    final catalog = _addonCatalog;
    if (_addonLoading || _addonLoadFailed || catalog == null) return true;
    final hasSaleOffer = catalog.products?.any((tier) => tier.enabled)
        ?? catalog.enabled;
    return hasSaleOffer || _addonService.hasPendingPurchase ||
        catalog.addonPostUnits > 0 ||
        catalog.addonAiCaptions > 0;
  }

  String get _addonMembershipRequired => _showsBusinessPlan
      ? 'สำหรับสมาชิก Starter, Pro หรือ Business · เลือกสมัครในหมวดแพ็กเกจหลักก่อน'
      : 'สำหรับสมาชิก Starter หรือ Pro · เลือกสมัครในหมวดแพ็กเกจหลักก่อน';

  String get _addonMembershipPolicy => _showsBusinessPlan
      ? '1 ช่องทางใช้ 1 เครดิต · ใช้เครดิตได้เมื่อเป็นสมาชิก Starter, Pro หรือ Business หากสมาชิกหมดอายุ เครดิตยังคงอยู่'
      : '1 ช่องทางใช้ 1 เครดิต · ใช้เครดิตได้เมื่อเป็นสมาชิก Starter หรือ Pro หากสมาชิกหมดอายุ เครดิตยังคงอยู่';

  Widget _buildAddonTiers() {
    final catalog = _addonCatalog!;
    final tiers = catalog.products!;
    final allUnavailable = tiers.isEmpty || tiers.every((tier) => !tier.enabled);
    final pending = _addonService.hasPendingPurchase;
    return Container(
      key: const ValueKey('paywall-addon-tiers'),
      padding: const EdgeInsets.all(AppTheme.spaceLg),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _PaywallText('แพ็กเติม ซื้อครั้งเดียว',
            style: TextStyle(fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700)),
        if (pending) _buildAddonRecovery(),
        if (_addonLoading || _addonLoadFailed || allUnavailable) ...[
          const SizedBox(height: AppTheme.spaceSm),
          KeyedSubtree(
            key: allUnavailable && !_addonLoading && !_addonLoadFailed
                ? const ValueKey('paywall-addon-unavailable') : null,
            child: _PaywallText(
              _addonLoading ? 'กำลังตรวจสอบแพ็กเติม...'
                  : _addonLoadFailed ? 'ตรวจสอบแพ็กเติมไม่สำเร็จ กรุณาลองใหม่'
                  : 'แพ็กเติมยังไม่เปิดขาย',
              style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary),
            ),
          ),
        ],
        for (var index = 0; index < tiers.length; index++) ...[
          if (index > 0) const Divider(height: AppTheme.spaceXl),
          _buildAddonTier(tiers[index], showUnavailable: !allUnavailable),
        ],
        if (catalog.addonPostUnits > 0 || catalog.addonAiCaptions > 0) ...[
          const SizedBox(height: AppTheme.spaceMd),
          Text(_paywallText(context,
            'เครดิตคงเหลือ: โพสต์ ${catalog.addonPostUnits} เครดิต · AI ${catalog.addonAiCaptions} เครดิต',
            'Credits remaining: ${catalog.addonPostUnits} post units · ${catalog.addonAiCaptions} AI caption credits'),
            style: TextStyle(fontSize: AppTheme.fontCaption, fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary)),
        ],
        const SizedBox(height: AppTheme.spaceMd),
        _PaywallText('เครดิตซื้อเพิ่มไม่หมดอายุ · ใช้โควตารายเดือนก่อน · ไม่ต่ออายุอัตโนมัติ',
            style: TextStyle(fontSize: AppTheme.fontMicro, color: AppTheme.textMuted)),
        const SizedBox(height: AppTheme.spaceXs),
        _PaywallText(_addonMembershipPolicy,
            style: TextStyle(fontSize: AppTheme.fontMicro, color: AppTheme.textMuted)),
        if (_addonService.supportsPlatform && !_addonLoading &&
            (_addonLoadFailed || _addonProductFailures.isNotEmpty))
          TextButton(
            key: const ValueKey('paywall-reload-addons'),
            onPressed: _canUpdateScreen && !_isBillingInProgress ? _loadAddon : null,
            child: const _PaywallText('โหลดแพ็กเติมอีกครั้ง'),
          ),
      ]),
    );
  }

  Widget _buildAddonTier(AddonCatalogProduct tier, {required bool showUnavailable}) {
    final product = _addonProducts[tier.productId];
    final name = switch (tier.id) {
      'small' => _paywallText(context, 'เล็ก', 'Small'),
      'medium' => _paywallText(context, 'กลาง', 'Medium'),
      'large' => _paywallText(context, 'ใหญ่', 'Large'),
      _ => _paywallText(context, 'แพ็กเติม', 'Credit pack'),
    };
    final message = !_addonService.supportsPlatform
        ? _addonService.platformUnavailableMessage
        : _addonLoading || _addonProductsLoading.contains(tier.productId)
        ? 'กำลังตรวจสอบแพ็กเติม...'
        : _addonLoadFailed ? 'ตรวจสอบแพ็กเติมไม่สำเร็จ กรุณาลองใหม่'
        : !tier.enabled ? 'แพ็กเติมยังไม่เปิดขาย'
        : !tier.eligible ? _addonMembershipRequired
        : product == null ? 'ยังโหลดแพ็กเติมจากร้านค้าไม่ได้'
        : 'ซื้อเพิ่มได้หลายครั้ง';
    return Padding(
      key: ValueKey('paywall-addon-card-${tier.productId}'),
      padding: const EdgeInsets.only(top: AppTheme.spaceMd),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(name, style: const TextStyle(fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700)),
        const SizedBox(height: AppTheme.spaceXs),
        Text(_paywallText(context,
          'โพสต์เพิ่ม ${tier.postUnits} เครดิต + AI แคปชั่น ${tier.aiCaptions} เครดิต',
          '${tier.postUnits} post units + ${tier.aiCaptions} AI caption credits'),
          style: const TextStyle(fontWeight: FontWeight.w600)),
        if (showUnavailable || !tier.enabled && !_addonService.supportsPlatform) ...[
          const SizedBox(height: AppTheme.spaceXs),
          _PaywallText(message,
              style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
        ],
        const SizedBox(height: AppTheme.spaceSm),
        PostDeePressFeedback(child: FilledButton(
          key: ValueKey('paywall-buy-addon-${tier.productId}'),
          onPressed: _canBuyAddonTier(tier)
              ? () => _buyAddon(productId: tier.productId) : null,
          child: product == null ? const _PaywallText('ซื้อแพ็กเติม')
              : Text(_paywallText(context, 'ซื้อครั้งเดียว ${product.price}',
                  'One-time purchase ${product.price}')),
        )),
      ]),
    );
  }

  Widget _buildAddonRecovery() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: AppTheme.spaceMd),
      _PaywallText(const StoreAddonPendingException().message,
          style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
      TextButton(key: const ValueKey('paywall-retry-addon'),
          onPressed: _addonService.supportsPlatform && _canUpdateScreen && !_isBillingInProgress
              ? () => _buyAddon(retry: true) : null,
          child: const _PaywallText('ตรวจสอบการซื้อแพ็กเติมอีกครั้ง')),
      TextButton.icon(key: const ValueKey('paywall-addon-help'),
          onPressed: _canUpdateScreen ? _showAddonHelp : null,
          icon: const Icon(Icons.support_agent, size: 18),
          label: const _PaywallText('ขอความช่วยเหลือเรื่องการซื้อ')),
    ],
  );

  Widget _buildAddonCard() {
    final catalog = _addonCatalog;
    final pending = _addonService.hasPendingPurchase;
    final canBuy = _addonService.supportsPlatform && _canUpdateScreen && !_addonLoading && !_isBillingInProgress &&
        !_service.hasPendingConfirmation && !pending && !_isSubscriptionLoading &&
        _subscriptionLoadError == null && _subscription != null &&
        catalog?.enabled == true && catalog?.eligible == true && _addonProduct != null;
    final message = !_addonService.supportsPlatform ? _addonService.platformUnavailableMessage
        : _addonLoading ? 'กำลังตรวจสอบแพ็กเติม...'
        : _addonLoadFailed ? 'ตรวจสอบแพ็กเติมไม่สำเร็จ กรุณาลองใหม่'
        : catalog?.enabled != true ? 'แพ็กเติมยังไม่เปิดขาย'
        : catalog?.eligible == false ? _addonMembershipRequired
        : _addonProduct == null ? 'ยังโหลดแพ็กเติมจากร้านค้าไม่ได้'
        : 'ซื้อเพิ่มได้หลายครั้ง';
    return Container(
      key: const ValueKey('paywall-addon-card'), padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppTheme.glass, borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _PaywallText('แพ็กเติม ซื้อครั้งเดียว', style: TextStyle(fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        const _PaywallText('โพสต์เพิ่ม 100 เครดิต + AI แคปชั่น 50 เครดิต', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        _PaywallText('ชำระตามราคาที่ร้านค้าแสดง', style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
        const SizedBox(height: 8),
        _PaywallText(message, style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.textSecondary)),
        if (catalog != null && (catalog.addonPostUnits > 0 || catalog.addonAiCaptions > 0)) ...[
          const SizedBox(height: 6),
          Text(_paywallText(context, 'เครดิตคงเหลือ: โพสต์ ${catalog.addonPostUnits} เครดิต · AI ${catalog.addonAiCaptions} เครดิต', 'Credits remaining: ${catalog.addonPostUnits} post units · ${catalog.addonAiCaptions} AI caption credits'),
            style: TextStyle(fontSize: AppTheme.fontCaption, fontWeight: FontWeight.w600, color: AppTheme.textSecondary)),
        ],
        const SizedBox(height: 6),
        _PaywallText('เครดิตซื้อเพิ่มไม่หมดอายุ · ใช้โควตารายเดือนก่อน · ไม่ต่ออายุอัตโนมัติ',
          style: TextStyle(fontSize: AppTheme.fontMicro, color: AppTheme.textMuted)),
        const SizedBox(height: 6),
        _PaywallText(_addonMembershipPolicy,
          style: TextStyle(fontSize: AppTheme.fontMicro, color: AppTheme.textMuted)),
        if (pending) _buildAddonRecovery(),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: PostDeePressFeedback(child: FilledButton(
          key: const ValueKey('paywall-buy-addon'), onPressed: canBuy ? () => _buyAddon() : null,
          child: _addonProduct == null ? const _PaywallText('ซื้อแพ็กเติม') : Text(_paywallText(context, 'ซื้อครั้งเดียว ${_addonProduct!.price}', 'One-time purchase ${_addonProduct!.price}')),
        ))),
        if (_addonService.supportsPlatform && !_addonLoading && (_addonLoadFailed || catalog?.enabled == true && _addonProduct == null && catalog?.eligible == true))
          TextButton(onPressed: _canUpdateScreen && !_isBillingInProgress ? _loadAddon : null, child: const _PaywallText('โหลดแพ็กเติมอีกครั้ง')),
      ]),
    );
  }
}

class _PaywallSubscriptionStatus extends StatelessWidget {
  const _PaywallSubscriptionStatus({
    super.key,
    required this.message,
    this.isLoading = false,
    this.onRetry,
    this.retryKey = const ValueKey('paywall-retry-subscription'),
    this.retryLabel = 'ลองใหม่',
  });

  final String message;
  final bool isLoading;
  final VoidCallback? onRetry;
  final Key retryKey;
  final String retryLabel;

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
                  Icons.cloud_off_outlined,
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
  });

  final _PlanOption plan;
  final VoidCallback? onSubscribe;

  /// Shows the recommended badge and accent border (see [paywallPlanEmphasis]).
  final bool showRecommended;

  /// Keeps the filled subscribe button; other plans get an outlined one.
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final subscribeKey = ValueKey('paywall-subscribe-${plan.id}');
    const subscribeIcon = Icon(Icons.workspace_premium_outlined, size: 19);
    final subscribeLabel = Text(plan.subscribeLabel);
    final subscribeTextStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: AppTheme.fontBody,
          fontWeight: FontWeight.w700,
        );
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: AppTheme.glass,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: showRecommended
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
              Text(
                plan.name,
                style: TextStyle(
                  fontSize: AppTheme.fontHeading,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              if (showRecommended)
                const _PlanBadge(
                  label: 'แนะนำ',
                  background: AppTheme.actionBackground,
                  foreground: Colors.white,
                ),
              if (plan.isCurrent)
                _PlanBadge(
                  label: 'แพ็กเกจปัจจุบัน',
                  background: AppTheme.borderSoft,
                  foreground: AppTheme.textMuted,
                ),
            ],
          ),
          const SizedBox(height: 4),
          _PaywallText(
            plan.price,
            key: ValueKey('paywall-price-${plan.id}'),
            style: TextStyle(
              fontSize: 21,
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
            Text(
              detail,
              key: ValueKey('paywall-price-detail-${plan.id}'),
              style: TextStyle(
                fontSize: AppTheme.fontCaption,
                height: 1.4,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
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
          if (!plan.isCurrent && plan.id != 'basic') ...[
            const SizedBox(height: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: isPrimary
                  ? PostDeePressFeedback(child: FilledButton.icon(
                      key: subscribeKey,
                      onPressed: onSubscribe,
                      icon: subscribeIcon,
                      label: subscribeLabel,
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
                    ))
                  // Secondary plans keep the theme's outlined look, tinted
                  // like the restore button below the plans.
                  : PostDeePressFeedback(child: OutlinedButton.icon(
                      key: subscribeKey,
                      onPressed: onSubscribe,
                      icon: subscribeIcon,
                      label: subscribeLabel,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.accentCyanInk,
                        textStyle: subscribeTextStyle,
                      ),
                    )),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlanBadge extends StatelessWidget {
  const _PlanBadge({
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

class _PaywallText extends StatelessWidget {
  const _PaywallText(this.message,
      {super.key, this.style, this.textAlign, this.maxLines});

  final String message;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(
        _paywallMessage(context, message),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
      );
}

String _paywallText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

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
          child: Text(label),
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
  'ยกเลิกการสมัครแล้ว': 'Subscription canceled',
  'ร้านค้ามีปัญหาชั่วคราว กรุณาลองใหม่ภายหลัง':
      'The store has a temporary problem. Please try again later.',
  'เชื่อมต่อร้านค้าไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่':
      'Could not connect to the store. Check your internet connection and try again.',
  'ร้านค้ากำลังรอยืนยันการชำระเงิน กรุณาตรวจสอบรายการเดิมก่อนซื้อซ้ำ':
      'Your payment is pending. Check the existing purchase before buying again.',
  'แพ็กเกจนี้ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง':
      'This plan is unavailable for purchase. Please try again later.',
  'บัญชีหรืออุปกรณ์นี้ยังไม่อนุญาตให้ซื้อ กรุณาตรวจสอบการตั้งค่าร้านค้า':
      'Purchases are not allowed for this account or device. Check your store settings.',
  'มีสมาชิกแพ็กเกจนี้อยู่แล้ว กรุณากู้คืนการซื้อ':
      'You already have this subscription. Restore your purchases.',
  'ดำเนินการซื้อไม่สำเร็จ กรุณาลองใหม่ภายหลัง':
      'Could not complete the purchase. Please try again later.',
  'ระบบซื้อแพ็กเกจยังไม่พร้อม กรุณาลองใหม่ภายหลัง':
      'Purchases are not ready. Please try again later.',
  'แพ็กเกจ Business ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง':
      'Business subscriptions are unavailable for purchase. Please try again later.',
  'ยังโหลดราคา Business ไม่ได้ กรุณาลองใหม่':
      'Could not load the Business price. Please try again.',
  'ระบบกู้คืนการซื้อยังไม่พร้อม กรุณาลองใหม่ภายหลัง':
      'Restore purchases is not ready. Please try again later.',
  'อุปกรณ์นี้ยังซื้อผ่านร้านค้าไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้า':
      'Store purchases are unavailable on this device. Check your store settings.',
  'ยังยืนยันแพ็กเกจไม่ได้ กรุณาตรวจสอบการซื้ออีกครั้งโดยไม่ต้องซื้อซ้ำ':
      'Your plan is not confirmed yet. Check the existing purchase without buying again.',
  'ตรวจสอบหลักฐานการซื้อไม่สำเร็จ กรุณากู้คืนการซื้อหรือลองใหม่ภายหลัง':
      'Could not verify the purchase receipt. Restore purchases or try again later.',
  'กรุณาเข้าสู่ระบบอีกครั้งก่อนซื้อแพ็กเกจ':
      'Please sign in again before purchasing a plan.',
  'ยังเริ่มชำระเงินไม่ได้ กรุณาลองใหม่':
      'Could not start payment. Please try again.',
  'ซื้อแพ็กเกจได้บน Android และ iPhone เท่านั้น':
      'Store subscriptions are available on Android and iPhone only.',
  'กรุณากู้คืนการซื้อ หรือตรวจสอบสมาชิกเดิมในร้านค้าที่สมัครไว้ก่อนสมัคร Business':
      'Restore purchases or check your existing subscription in the original store before subscribing to Business.',
  'จัดการสมาชิกเดิมในร้านค้าก่อนเปลี่ยนเป็นแพ็กเกจที่เล็กลง':
      'Manage your current subscription in the store before moving to a lower plan.',
  'โหลดราคา Business อีกครั้ง': 'Reload Business price',
  'โพสต์หลายช่องทาง 400 เครดิต/เดือน': '400 multi-channel post units/month',
  'ลิงก์ร้านสูงสุด 50 ลิงก์': 'Up to 50 store links',
  'รวมฟีเจอร์ใน Pro': 'Includes Pro features',
  'AI แคปชั่นจากเสียง + ภาพ 220 เครดิต/เดือน':
      'AI captions from audio + images: 220 credits/month',
  'เลือกแพ็กเกจ': 'Choose a plan',
  'แพ็กเกจหลัก': 'Main plans',
  'แพ็กเกจเสริม': 'Add-ons',
  'ดูแพ็กเกจเสริม': 'View add-ons',
  'ยังไม่มีแพ็กเกจเสริมเปิดขาย': 'No add-ons are on sale right now',
  'อัปเกรดเพื่อปลดล็อกการตั้งเวลาและ AI แคปชั่น':
      'Upgrade to unlock scheduling and AI captions',
  'เลือกแพ็กเกจที่เหมาะกับการใช้งานของคุณ':
      'Choose the plan that fits how you post',
  'กำลังโหลดราคา...': 'Loading prices...',
  'ตรวจราคาในร้านค้า': 'Check prices in the store',
  'กำลังตรวจสอบแพ็กเกจปัจจุบัน...': 'Checking current plan...',
  'โหลดแพ็กเกจปัจจุบันไม่สำเร็จ กรุณาลองใหม่ก่อนสมัคร หรือกู้คืนการซื้อเดิม':
      'Could not load your current plan. Try again before subscribing, or restore your previous purchase.',
  'บัญชีเปลี่ยนแล้ว กรุณาเปิดหน้าแพ็กเกจใหม่':
      'Your account has changed. Please reopen the plans page.',
  'ร้านค้ายังปิดรายการซื้อไม่สำเร็จ กรุณาตรวจสอบรายการเดิมก่อนซื้อซ้ำ':
      'Your store has not finished the previous purchase. Check it before buying again.',
  'ตรวจสอบการซื้ออีกครั้ง': 'Check purchase again',
  'โหลดราคาจากร้านค้าอีกครั้ง': 'Reload store prices',
  'กู้คืนการซื้อ': 'Restore purchases',
  'ราคาจริงจะแสดงตามร้านค้าของแต่ละประเทศ · ยกเลิกการต่ออายุได้ทุกเมื่อใน App Store หรือ Google Play':
      'Prices vary by store and country · Cancel renewal at any time in the App Store or Google Play',
  'ราคาจริงจะแสดงตามร้านค้าของแต่ละประเทศ · ยกเลิกการต่ออายุได้ทุกเมื่อในการตั้งค่า App Store':
      'Prices vary by store and country · Cancel renewal at any time in your App Store settings',
  'ต่ออายุอัตโนมัติทุกเดือนจนกว่าจะยกเลิก': 'Renews every month until you cancel',
  'รายเดือน': 'Monthly',
  'รายปี': 'Yearly',
  'ต่ออายุอัตโนมัติทุกปีจนกว่าจะยกเลิก · โควตายังรีเซ็ตทุกเดือน':
      'Renews every year until you cancel · Monthly quota still resets every month',
  'สลับรายเดือน/รายปีหรือเปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด · อัปเกรดมีผลทันที':
      'Switching between monthly and yearly, or to a smaller plan, starts when your paid period ends · Upgrades apply at once',
  'ตั้งเปลี่ยนแพ็กเกจแล้ว': 'Plan change scheduled',
  'แพ็กเกจใหม่จะเริ่มเมื่อรอบที่จ่ายแล้วหมด ระหว่างนี้ใช้แพ็กเกจเดิมได้ตามปกติ':
      'Your new plan starts when your current paid period ends. Until then, your current plan stays active.',
  'กรุณากู้คืนการซื้อ หรือตรวจสอบสมาชิกเดิมในร้านค้าที่สมัครไว้ก่อนเปลี่ยนแพ็กเกจ':
      'Restore purchases or check your existing subscription in the original store before changing plans.',
  'คุณใช้แพ็กเกจและรอบบิลนี้อยู่แล้ว':
      'You are already on this plan and billing period.',
  'ยังโหลดราคาแพ็กเกจนี้ไม่ได้ กรุณาลองใหม่':
      'Could not load the price of this plan. Please try again.',
  'โพสต์ฟรี 3 เครดิต/เดือนหลังยืนยันเบอร์':
      '3 free post units/month after phone verification',
  'ลิงก์ร้านสูงสุด 2 ลิงก์': 'Up to 2 store links',
  'ต้องยืนยันเบอร์ก่อนโพสต์': 'Phone verification required to post',
  'ไม่มี AI แคปชั่นและการตั้งเวลา': 'No AI captions or scheduling',
  'โพสต์หลายช่องทาง 120 เครดิต/เดือน': '120 multi-channel post units/month',
  'ลิงก์ร้านสูงสุด 7 ลิงก์': 'Up to 7 store links',
  'ตั้งเวลาล่วงหน้า 14 วัน + ปฏิทิน':
      'Schedule up to 14 days ahead + Calendar',
  'AI แคปชั่นจากเสียง + ภาพ 50 เครดิต/เดือน':
      'AI captions from audio + images: 50 credits/month',
  'ลายน้ำอัตโนมัติ': 'Automatic watermark',
  'โพสต์หลายช่องทาง 250 เครดิต/เดือน': '250 multi-channel post units/month',
  'ลิงก์ร้านสูงสุด 20 ลิงก์': 'Up to 20 store links',
  'รวมฟีเจอร์ใน Starter': 'Includes Starter features',
  'ตั้งเวลาล่วงหน้า 30 วัน': 'Schedule up to 30 days ahead',
  'AI แคปชั่นจากเสียง + ภาพ 120 เครดิต/เดือน':
      'AI captions from audio + images: 120 credits/month',
  'แนะนำ': 'Recommended',
  'แพ็กเกจปัจจุบัน': 'Current plan',
  'ลองใหม่': 'Try again',
  'กำลังดำเนินการสั่งซื้อ...': 'Processing your purchase...',
  'กำลังตรวจสอบการซื้อ...': 'Checking your purchase...',
  'กำลังกู้คืนการซื้อ...': 'Restoring purchases...',
  'กำลังซื้อแพ็กเติม...': 'Buying credit pack...',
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
  'ซื้อแพ็กเติมไม่สำเร็จ กรุณาลองใหม่':
      'Could not buy the credit pack. Please try again.',
  'เติมเครดิตสำเร็จ': 'Credits added',
  'เพิ่มโพสต์ 100 เครดิต และ AI แคปชั่น 50 เครดิตแล้ว เครดิตซื้อเพิ่มไม่หมดอายุ และใช้โควตารายเดือนก่อน':
      'Added 100 post units and 50 AI caption credits. Purchased credits do not expire. Your monthly quota is used first.',
  'แพ็กเติม ซื้อครั้งเดียว': 'One-time credit pack',
  'โพสต์เพิ่ม 100 เครดิต + AI แคปชั่น 50 เครดิต':
      '100 post units + 50 AI caption credits',
  'ชำระตามราคาที่ร้านค้าแสดง': 'You pay the price shown by your store',
  'กำลังตรวจสอบแพ็กเติม...': 'Loading credit pack...',
  'ตรวจสอบแพ็กเติมไม่สำเร็จ กรุณาลองใหม่':
      'Could not load credit pack. Please try again.',
  'แพ็กเติมยังไม่เปิดขาย': 'Credit packs are not on sale yet',
  '1 เครดิต = โพสต์ 1 ช่องทาง เช่น โพสต์คลิปเดียวลง 3 ช่องทางใช้ 3 เครดิต':
      '1 unit = 1 post to 1 channel. Posting one video to 3 channels uses 3 units.',
  'สำหรับสมาชิก Starter หรือ Pro · เลือกสมัครในหมวดแพ็กเกจหลักก่อน':
      'For Starter or Pro members · Subscribe in Main plans first',
  'สำหรับสมาชิก Starter, Pro หรือ Business · เลือกสมัครในหมวดแพ็กเกจหลักก่อน':
      'For Starter, Pro or Business members · Subscribe in Main plans first',
  'ยังโหลดแพ็กเติมจากร้านค้าไม่ได้':
      'Could not load the credit pack from your store.',
  'ซื้อเพิ่มได้หลายครั้ง': 'Available for repeat purchases',
  'เครดิตซื้อเพิ่มไม่หมดอายุ · ใช้โควตารายเดือนก่อน · ไม่ต่ออายุอัตโนมัติ':
      'Purchased credits do not expire · Monthly quota is used first · No automatic renewal',
  '1 ช่องทางใช้ 1 เครดิต · ใช้เครดิตได้เมื่อเป็นสมาชิก Starter หรือ Pro หากสมาชิกหมดอายุ เครดิตยังคงอยู่':
      '1 channel uses 1 post unit · Credits are usable with Starter or Pro. Your credits are retained if your subscription expires.',
  '1 ช่องทางใช้ 1 เครดิต · ใช้เครดิตได้เมื่อเป็นสมาชิก Starter, Pro หรือ Business หากสมาชิกหมดอายุ เครดิตยังคงอยู่':
      '1 channel uses 1 post unit · Credits are usable with Starter, Pro or Business. Your credits are retained if your subscription expires.',
  'ตรวจสอบการซื้อแพ็กเติมอีกครั้ง': 'Check credit pack purchase again',
  'ขอความช่วยเหลือเรื่องการซื้อ': 'Get purchase help',
  'ซื้อแพ็กเติม': 'Buy credit pack',
  'โหลดแพ็กเติมอีกครั้ง': 'Reload credit pack',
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
  'ยังไม่ทราบผลจากร้านค้า กรุณาตรวจสอบรายการเดิมก่อนซื้อซ้ำ':
      'The store result is not known yet. Check your previous purchase before buying again.',
  'ร้านค้าดำเนินการซื้อแล้ว แต่ PostDee ยังยืนยันแพ็กเกจไม่ได้ กรุณาตรวจสอบการซื้ออีกครั้งโดยไม่ต้องซื้อซ้ำ':
      'Your store has processed the purchase, but PostDee could not confirm your plan yet. Check the purchase again without buying again.',
  'ร้านค้ายังไม่ยืนยันผลการซื้อ กรุณาตรวจสอบรายการเดิมก่อนซื้อซ้ำ':
      'Your store has not confirmed the purchase result yet. Check your previous purchase before buying again.',
  'ยกเลิกการซื้อแพ็กเติมแล้ว': 'Credit pack purchase canceled',
  'ยังไม่เริ่มชำระเงิน กรุณาโหลดแพ็กเติมแล้วลองใหม่':
      'Payment has not started. Reload the credit pack and try again.',
  'ไม่มีรายการซื้อที่รอยืนยัน': 'There is no purchase awaiting confirmation.',
  'ระบบสมาชิกยังไม่พร้อมสำหรับแอปเวอร์ชันนี้ กรุณาลองใหม่ภายหลัง':
      'Subscriptions are unavailable for this app version. Please try again later.',
  'ระบบกู้คืนสมาชิกยังตั้งค่าไม่เสร็จ กรุณาลองใหม่ภายหลัง':
      'Subscription restore setup is incomplete. Please try again later.',
  'พบรายการสมาชิกแล้ว แต่แพ็กเกจยังเชื่อมกับระบบไม่ถูกต้อง กรุณาติดต่อทีม PostDee':
      'A subscription was found, but its plan is not linked correctly. Please contact PostDee support.',
  'เชื่อมต่อระบบสมาชิกไม่สำเร็จ กรุณาลองใหม่อีกครั้ง':
      'Could not connect to the subscription service. Please try again.',
  'ไม่พบรายการสมาชิกที่กู้คืนได้ในบัญชีนี้':
      'No restorable subscription was found for this account.',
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
