import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as purchases;

import '../../core/auth/auth_session.dart';
import '../../core/config/app_config.dart';
import '../../core/network/postdee_api_client.dart';
import 'plan_sales_errors.dart';
import 'store_purchase_ad_measurement.dart';

export '../../core/network/postdee_api_client.dart'
    show SubscriptionChangeTiming;

part 'store_plan_renewal.dart';

typedef StorePurchaseVerifier = Future<StoreSubscriptionVerificationResult>
    Function(VerifyStorePurchaseRequest request);
typedef SubscriptionLoader = Future<SubscriptionStatusResult> Function();
typedef SubscriptionWait = Future<void> Function(Duration duration);
typedef RevenueCatSubscriptionResync = Future<String> Function();
typedef SubscriptionPurchasePreparation = Future<void> Function();
/// Purchase readiness for [plan] (a `PlanSalesProduct` value, or null).
typedef SubscriptionPlanPurchasePreparation = Future<void> Function(String? plan);
typedef BoundSubscriptionApiClientFactory = PostDeeApiClient Function(
    AuthSessionBinding sessionBinding);

/// How far a running plan purchase or restore has got, so the screen that
/// started it can say what is happening.
enum StoreSubscriptionStage {
  /// The store finished the payment; PostDee is confirming the new plan.
  confirmingPurchase,

  /// The store accepted a change that starts at the next renewal (nothing
  /// is charged now); PostDee is confirming it.
  confirmingScheduledChange,

  /// The store answered a restore; PostDee is updating the plan.
  updatingRestoredPlan,
}

typedef StoreSubscriptionStageListener = void Function(
    StoreSubscriptionStage stage);

PostDeeApiClient _createBoundSubscriptionApiClient(AuthSessionBinding binding) =>
    PostDeeApiClient(sessionBinding: binding);

class _BillingOperation {
  const _BillingOperation({
    required this.binding,
    required this.userId,
    required this.prepare,
    required this.prepareBusiness,
    required this.load,
    required this.loadForPurchase,
    required this.resync,
    required this.verify,
  });

  final AuthSessionBinding binding;
  final String? userId;
  final SubscriptionPlanPurchasePreparation prepare;
  final SubscriptionPurchasePreparation prepareBusiness;
  final SubscriptionLoader load;
  final SubscriptionLoader loadForPurchase;
  final RevenueCatSubscriptionResync resync;
  final StorePurchaseVerifier verify;
}

Future<void> _defaultSubscriptionWait(Duration duration) =>
    Future<void>.delayed(duration);

class _StoreOperationWaitExpired implements Exception {
  const _StoreOperationWaitExpired();
}

class StoreSubscriptionException implements Exception {
  const StoreSubscriptionException(this.message);

  final String message;

  @override
  String toString() => 'StoreSubscriptionException: $message';
}

class StoreSubscriptionPurchaseCancelledException
    extends StoreSubscriptionException {
  const StoreSubscriptionPurchaseCancelledException()
      : super('ยกเลิกการซื้อแล้ว');
}

/// The store is still waiting for the member's payment, so the purchase may
/// complete later. Same message as before; the type lets the extra account
/// sets flow keep the purchase as unfinished instead of offering it again.
class StoreSubscriptionPaymentPendingException
    extends StoreSubscriptionException {
  const StoreSubscriptionPaymentPendingException()
      : super(
            'การชำระเงินครั้งก่อนยังรอยืนยัน อย่าซื้อซ้ำ กรุณาตรวจสอบการซื้ออีกครั้ง');
}

StoreSubscriptionException _billingConfigurationError(String reason) {
  debugPrint('Billing setup unavailable ($reason).');
  return const StoreSubscriptionException(
      'ระบบซื้อแพ็กเกจยังไม่พร้อม กรุณาลองใหม่ภายหลัง');
}

// Provider descriptions may contain receipt or device details. Only these
// app-owned messages cross the billing UI boundary.
StoreSubscriptionException _revenueCatCustomerError(PlatformException error) {
  final index = int.tryParse(error.code);
  final code = index != null &&
          index >= 0 &&
          index < purchases.PurchasesErrorCode.values.length
      ? purchases.PurchasesErrorCode.values[index]
      : purchases.PurchasesErrorCode.unknownError;
  if (code == purchases.PurchasesErrorCode.purchaseCancelledError) {
    return const StoreSubscriptionPurchaseCancelledException();
  }
  if (code == purchases.PurchasesErrorCode.paymentPendingError) {
    return const StoreSubscriptionPaymentPendingException();
  }
  return StoreSubscriptionException(switch (code) {
    purchases.PurchasesErrorCode.storeProblemError =>
      'ร้านค้าแอปมีปัญหาชั่วคราว กรุณาลองใหม่ภายหลัง',
    purchases.PurchasesErrorCode.networkError ||
    purchases.PurchasesErrorCode.offlineConnectionError ||
    purchases.PurchasesErrorCode.productRequestTimeout ||
    purchases.PurchasesErrorCode.apiEndpointBlocked =>
      'เชื่อมต่อร้านค้าแอปไม่สำเร็จ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่',
    purchases.PurchasesErrorCode.productNotAvailableForPurchaseError =>
      'แพ็กเกจนี้ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง',
    purchases.PurchasesErrorCode.purchaseNotAllowedError ||
    purchases.PurchasesErrorCode.insufficientPermissionsError =>
      'บัญชีหรืออุปกรณ์นี้ยังไม่อนุญาตให้ซื้อ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป',
    purchases.PurchasesErrorCode.productAlreadyPurchasedError =>
      'คุณสมัครแพ็กเกจนี้อยู่แล้ว กรุณากดกู้คืนการซื้อ',
    _ => 'ดำเนินการซื้อไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
  });
}

/// The server and the store disagree about the member's current paid
/// subscription, so no payment is started. The default message keeps the
/// original Business wording; plan changes use [_planChangeReconciliationMessage].
class StoreBusinessPurchaseReconciliationException extends StoreSubscriptionException {
  const StoreBusinessPurchaseReconciliationException([
    super.message =
        'กรุณากู้คืนการซื้อ หรือตรวจสอบแพ็กเกจที่สมัครไว้ในร้านค้าแอปที่ใช้ซื้อ ก่อนสมัคร Business',
  ]);
}

const _planChangeReconciliationMessage =
    'กรุณากู้คืนการซื้อ หรือตรวจสอบแพ็กเกจที่สมัครไว้ในร้านค้าแอปที่ใช้ซื้อ ก่อนเปลี่ยนแพ็กเกจ';

/// The store already bills the member for exactly the requested product.
class StoreSubscriptionAlreadyCurrentException extends StoreSubscriptionException {
  const StoreSubscriptionAlreadyCurrentException()
      : super('คุณใช้แพ็กเกจนี้อยู่แล้ว');
}

/// Billing period of a paid subscription product. Both periods of a plan
/// grant the same plan; quotas still reset every UTC calendar month.
enum SubscriptionBillingPeriod { monthly, yearly }

/// Plan order used to decide whether a change is an upgrade.
const _paidPlanRank = {'STARTER': 1, 'PRO': 2, 'BUSINESS': 3};

/// Google Play subscriptions configured after February 2023 arrive from
/// RevenueCat as `<subscription_id>:<base_plan_id>`. Anything that is not
/// exactly two nonblank parts around a single `:` is returned unchanged.
String _baseSubscriptionProductId(String productId) {
  final separator = productId.indexOf(':');
  if (separator <= 0 ||
      separator == productId.length - 1 ||
      productId.indexOf(':', separator + 1) != -1) {
    return productId;
  }
  return productId.substring(0, separator);
}

/// True when a store subscription [identifier] is the [requestedId] itself or
/// one of its Google Play base plans. Add-on (consumable) ids stay exact.
bool _matchesSubscriptionProductId(String identifier, String requestedId) =>
    identifier == requestedId ||
    _baseSubscriptionProductId(identifier) == requestedId;

/// How many extra account sets the store product [productId] buys (1 to 9),
/// or null when it is not an extra account sets product. A Google Play
/// `:<base_plan_id>` suffix is ignored.
int? extraAccountSetsBoughtSetsOf(String productId) {
  final index = AppConfig.extraAccountSetsProductIds
      .indexOf(_baseSubscriptionProductId(productId));
  return index < 0 ? null : index + 1;
}

/// The extra account sets product that buys [boughtSets] sets, or null when
/// no product buys that many.
String? extraAccountSetsProductIdFor(int boughtSets) =>
    boughtSets >= 1 &&
            boughtSets <= AppConfig.extraAccountSetsProductIds.length
        ? AppConfig.extraAccountSetsProductIds[boughtSets - 1]
        : null;

/// Whether a RevenueCat entitlement belongs to the extra account sets
/// add-on rather than a plan: by its id or by the product granting it.
bool _isExtraAccountSetsEntitlement(
        String entitlementId, purchases.EntitlementInfo entitlement) =>
    entitlementId == AppConfig.extraAccountSetsEntitlementId ||
    entitlement.identifier == AppConfig.extraAccountSetsEntitlementId ||
    extraAccountSetsBoughtSetsOf(entitlement.productIdentifier) != null;

class StoreSubscriptionStorePendingException
    extends StoreSubscriptionException {
  const StoreSubscriptionStorePendingException()
      : super('ยังไม่ทราบผลการซื้อครั้งก่อน อย่าซื้อซ้ำ กรุณาตรวจสอบการซื้ออีกครั้ง');
}

class StoreSubscriptionConfirmationPendingException
    extends StoreSubscriptionException {
  const StoreSubscriptionConfirmationPendingException({this.cause})
      : super(
          'ร้านค้าแอปรับการซื้อแล้ว แต่ PostDee ยังยืนยันแพ็กเกจไม่ได้ อย่าซื้อซ้ำ กรุณาตรวจสอบการซื้ออีกครั้ง',
        );

  final Object? cause;
}

class _PendingSubscriptionConfirmation {
  _PendingSubscriptionConfirmation({
    required this.productId,
    required this.confirm,
    required this.operation,
  });

  final String productId;
  final Future<StoreSubscriptionVerificationResult> Function() confirm;
  final _BillingOperation operation;
  Future<StoreSubscriptionVerificationResult>? inFlight;
}

class StoreProductInfo {
  const StoreProductInfo({
    required this.id,
    required this.title,
    required this.description,
    required this.price,
    this.amount,
    this.currencyCode,
    this.subscriptionPeriod,
    this.pricePerMonth,
  });

  final String id;
  final String title;
  final String description;

  /// Store-formatted price; always the price shown to the member.
  final String price;

  /// Numeric store price in [currencyCode], for comparing two store prices.
  final double? amount;

  /// ISO 4217 currency code reported by the store.
  final String? currencyCode;

  /// ISO 8601 billing period reported by the store, for example `P1M`/`P1Y`.
  final String? subscriptionPeriod;

  /// Store-formatted average price per month, when the store provides one.
  final String? pricePerMonth;
}

class StorePurchasePayload {
  const StorePurchasePayload({
    required this.platform,
    required this.productId,
    this.purchaseToken,
    this.transactionId,
  });

  const StorePurchasePayload.android({
    required String productId,
    required String purchaseToken,
  }) : this(
          platform: 'ANDROID',
          productId: productId,
          purchaseToken: purchaseToken,
        );

  const StorePurchasePayload.ios({
    required String productId,
    required String transactionId,
  }) : this(
          platform: 'IOS',
          productId: productId,
          transactionId: transactionId,
        );

  final String platform;
  final String productId;
  final String? purchaseToken;
  final String? transactionId;
}

abstract class StoreBillingGateway {
  Future<bool> isAvailable();
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds);
  Future<StorePurchasePayload> buySubscription(String productId);
  Future<StorePurchasePayload> restoreSubscription(String productId);
}

/// Rechecks the native store's existing transaction without starting a buy.
abstract interface class PendingNativePurchaseReconciler {
  bool get hasPendingAcknowledgement;
  Future<void> reconcilePendingPurchase();
}

abstract class RevenueCatBillingGateway {
  Future<bool> isAvailable();
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds);
  Future<void> buySubscription(String productId);
  Future<void> restorePurchases();
}

/// Business always validates current store ownership before a new payment.
/// Kept optional so legacy Starter/Pro adapters retain their existing contract.
abstract interface class RevenueCatBusinessPurchaseGateway {
  Future<void> buyBusinessSubscription(String productId,
      {String? expectedOldProductId});
}

/// Changes the member's single store subscription in place instead of
/// starting a parallel one. Optional so older adapters keep their contract;
/// without it the service hides yearly products and in-app downgrades.
abstract interface class RevenueCatSubscriptionChangeGateway {
  /// Base product id of the one active purchased subscription in the current
  /// store, or null when the member has none. Throws
  /// [StoreBusinessPurchaseReconciliationException] when the store state is
  /// ambiguous or the product is not in [knownProductIds].
  Future<String?> loadActiveSubscriptionProductId(Set<String> knownProductIds);

  /// Buys [productId]. With [expectedCurrentProductIds] null the member must
  /// own no subscription (a fresh purchase, applied immediately). Otherwise
  /// exactly one of those products must be active in the current store, and
  /// [timingFor] decides whether the store applies the change now or at the
  /// end of the paid period. A refused or failed change is never retried as
  /// an independent purchase.
  Future<SubscriptionChangeTiming> purchaseSubscriptionChange(
    String productId, {
    required Set<String>? expectedCurrentProductIds,
    required SubscriptionChangeTiming Function(String currentBaseProductId)
        timingFor,
  });
}

/// The store reports the extra account sets add-on in a way that does not
/// match one clear product (for example a product the app does not know),
/// so nothing is bought.
class StoreExtraAccountSetsReconciliationException
    extends StoreSubscriptionException {
  const StoreExtraAccountSetsReconciliationException([
    super.message =
        'ข้อมูลชุดบัญชีเพิ่มในร้านค้าไม่ตรงกับ PostDee กรุณาตรวจสอบอีกครั้งก่อนซื้อ',
  ]);
}

/// More than one extra account sets subscription is active in the store
/// (possible on the RevenueCat Test Store), so no change is started.
class StoreExtraAccountSetsMultipleException
    extends StoreExtraAccountSetsReconciliationException {
  const StoreExtraAccountSetsMultipleException()
      : super(
            'มีการสมัครชุดบัญชีเพิ่มมากกว่า 1 รายการในร้านค้า กรุณาจัดการในร้านค้าก่อน');
}

/// Reads and changes the extra account sets add-on: its own auto-renewing
/// subscription group beside the plans, one product per bought quantity.
/// Optional so older adapters keep their contract; without it the app sells
/// no extra sets.
abstract interface class RevenueCatExtraAccountSetsGateway {
  /// Base product id of the one active extra account sets subscription in
  /// the current store, or null when there is none. Throws
  /// [StoreExtraAccountSetsMultipleException] when more than one is active
  /// and [StoreExtraAccountSetsReconciliationException] when the store state
  /// is otherwise ambiguous.
  Future<String?> loadActiveExtraAccountSetsProductId();

  /// Buys [productId]. With [expectedCurrentProductId] null the member must
  /// own no extra account sets subscription (a fresh purchase, applied
  /// immediately). Otherwise exactly that product must be active in the
  /// current store: a higher quantity applies now with a prorated charge, a
  /// lower one when the paid period ends. A refused or failed change is never
  /// retried as an independent purchase.
  Future<SubscriptionChangeTiming> purchaseExtraAccountSets(
    String productId, {
    required String? expectedCurrentProductId,
  });
}

class StoreAddonTransaction {
  const StoreAddonTransaction({required this.productId, required this.transactionId,
    this.transactionIdKind = 'STORE'});
  final String productId;
  final String transactionId;
  final String transactionIdKind;
}

class StoreAddonStorePendingException extends StoreSubscriptionException {
  const StoreAddonStorePendingException()
      : super('ร้านค้ายังไม่ยืนยันผลการซื้อ กรุณาตรวจสอบรายการเดิมก่อนซื้อซ้ำ');
}

class StoreAddonPurchaseCancelledException extends StoreSubscriptionException {
  const StoreAddonPurchaseCancelledException() : super('ยกเลิกการซื้อแพ็กเติมแล้ว');
}

class StoreAddonPurchaseNotStartedException extends StoreSubscriptionException {
  const StoreAddonPurchaseNotStartedException([super.message = 'ยังไม่เริ่มชำระเงิน กรุณาโหลดแพ็กเติมแล้วลองใหม่']);
}

abstract interface class StoreAddonGateway {
  Future<bool> isAvailable();
  Future<List<StoreProductInfo>> queryAddonProducts(Set<String> productIds);
  Future<StoreAddonTransaction> buyAddon(String productId);
}

abstract interface class PendingAddonPurchaseReconciler {
  Future<StoreAddonTransaction?> reconcilePendingAddonPurchase();
}

abstract interface class DurableAddonPurchaseGateway {
  Future<StoreAddonTransaction> buyAddonWithSnapshot(String productId,
    Future<void> Function(Set<String>) persistBeforeDispatch);
  Future<StoreAddonTransaction?> recoverAddonPurchase(String productId, Set<String> baselineTransactionIds);
}

/// Retains unfinished purchases for one signed-in user in memory only.
class StoreSubscriptionSessionCache {
  StoreSubscriptionSessionCache({
    PostDeeAuthSessionStore? sessionStore,
    StoreSubscriptionService Function()? createService,
  })  : _sessionStore = sessionStore ?? PostDeeAuthSessionStore.instance,
        _createService = createService ??
            (() => StoreSubscriptionService(sessionStore: sessionStore)) {
    _sessionStore.addListener(_handleSessionChanged);
  }

  static final instance = StoreSubscriptionSessionCache();
  final PostDeeAuthSessionStore _sessionStore;
  final StoreSubscriptionService Function() _createService;
  StoreSubscriptionService? _cachedService;
  String? _cachedOwner;
  AuthSessionBinding? _cachedBinding;
  var _generation = 0;

  String? get _currentOwner => _sessionStore.session.isSignedIn
      ? _sessionStore.session.stableUserId
      : null;

  StoreSubscriptionService get service {
    final owner = _currentOwner;
    if (_cachedOwner != owner || !(_cachedBinding?.isCurrent ?? true)) {
      _invalidateCachedService();
    }
    if (owner == null) return _newService(owner);
    _cachedOwner = owner;
    return _cachedService ??= _newService(owner);
  }

  StoreSubscriptionService _newService(String? owner) {
    final generation = _generation;
    final originalSession = _sessionStore.session;
    final binding = _sessionStore.captureSession();
    _cachedBinding = binding;
    final service = _createService();
    service._sessionStore = _sessionStore;
    service._sessionValidator = () =>
        _generation == generation &&
        binding.isCurrent &&
        (owner == null
            ? identical(_sessionStore.session, originalSession)
            : _currentOwner == owner);
    return service;
  }

  void _handleSessionChanged() {
    if (_currentOwner != _cachedOwner || !(_cachedBinding?.isCurrent ?? true)) {
      _invalidateCachedService();
    }
  }

  void _invalidateCachedService() {
    _generation += 1;
    _cachedService?._invalidateSession();
    _cachedService = null;
    _cachedOwner = null;
    _cachedBinding = null;
  }

  void dispose() {
    _sessionStore.removeListener(_handleSessionChanged);
    _invalidateCachedService();
  }
}

class StoreSubscriptionService {
  StoreSubscriptionService({
    StoreBillingGateway? gateway,
    RevenueCatBillingGateway? revenueCatGateway,
    StorePurchaseVerifier? verifyPurchase,
    SubscriptionLoader? loadSubscription,
    SubscriptionLoader? loadPurchaseSubscription,
    bool useRevenueCat = AppConfig.enableRevenueCatBilling,
    this.productId = AppConfig.storeProMonthlyProductId,
    this.starterProductId = AppConfig.storeStarterMonthlyProductId,
    this.businessProductId = AppConfig.storeBusinessMonthlyProductId,
    this.starterYearlyProductId = AppConfig.storeStarterYearlyProductId,
    this.proYearlyProductId = AppConfig.storeProYearlyProductId,
    this.businessYearlyProductId = AppConfig.storeBusinessYearlyProductId,
    int revenueCatEntitlementPollAttempts = 16,
    Duration revenueCatEntitlementPollInterval = const Duration(seconds: 1),
    SubscriptionWait? revenueCatEntitlementWait,
    RevenueCatSubscriptionResync? resyncRevenueCatSubscription,
    SubscriptionPurchasePreparation? prepareSubscriptionPurchase,
    SubscriptionPlanPurchasePreparation? preparePlanPurchase,
    SubscriptionPurchasePreparation? prepareBusinessSubscriptionPurchase,
    PostDeeAuthSessionStore? sessionStore,
    BoundSubscriptionApiClientFactory? apiClientFactory,
    this.subscriptionConfirmationTimeout = const Duration(seconds: 30),
    this.storeOperationTimeout = const Duration(minutes: 2),
    this.productQueryTimeout = const Duration(seconds: 10),
  })  : assert(revenueCatEntitlementPollAttempts > 0),
        assert(subscriptionConfirmationTimeout > Duration.zero),
        assert(storeOperationTimeout > Duration.zero),
        assert(productQueryTimeout > Duration.zero),
        _sessionStore = sessionStore ?? PostDeeAuthSessionStore.instance,
        _apiClientFactory = apiClientFactory ?? _createBoundSubscriptionApiClient,
        _revenueCatEntitlementPollAttempts = revenueCatEntitlementPollAttempts,
        _revenueCatEntitlementPollInterval = revenueCatEntitlementPollInterval,
        _revenueCatEntitlementWait =
            revenueCatEntitlementWait ?? _defaultSubscriptionWait,
        _resyncRevenueCatSubscription = resyncRevenueCatSubscription,
        _prepareSubscriptionPurchase = prepareSubscriptionPurchase,
        _preparePlanPurchase = preparePlanPurchase,
        _prepareBusinessSubscriptionPurchase = prepareBusinessSubscriptionPurchase,
        _gateway = gateway ??
            (useRevenueCat
                ? const _UnavailableStoreBillingGateway()
                : InAppPurchaseStoreBillingGateway()),
        _revenueCatGateway = useRevenueCat
            ? revenueCatGateway ??
                createRevenueCatBillingGatewayFromConfig(
                  sessionStore: sessionStore,
                )
            : null,
        _loadSubscription = loadSubscription,
        _loadPurchaseSubscription = loadPurchaseSubscription,
        _verifyPurchase = verifyPurchase;

  final StoreBillingGateway _gateway;
  final RevenueCatBillingGateway? _revenueCatGateway;
  final StorePurchaseVerifier? _verifyPurchase;
  final SubscriptionLoader? _loadSubscription;
  final SubscriptionLoader? _loadPurchaseSubscription;
  PostDeeAuthSessionStore _sessionStore;
  final BoundSubscriptionApiClientFactory _apiClientFactory;
  final int _revenueCatEntitlementPollAttempts;
  final Duration _revenueCatEntitlementPollInterval;
  final SubscriptionWait _revenueCatEntitlementWait;
  final RevenueCatSubscriptionResync? _resyncRevenueCatSubscription;
  final SubscriptionPurchasePreparation? _prepareSubscriptionPurchase;
  final SubscriptionPlanPurchasePreparation? _preparePlanPurchase;
  final SubscriptionPurchasePreparation? _prepareBusinessSubscriptionPurchase;
  final String productId;
  final String starterProductId;
  final String businessProductId;
  final String starterYearlyProductId;
  final String proYearlyProductId;
  final String businessYearlyProductId;
  final Duration subscriptionConfirmationTimeout;
  final Duration storeOperationTimeout;
  final Duration productQueryTimeout;
  Future<StoreSubscriptionVerificationResult>? _storeOperation;
  AuthSessionBinding? _storeOperationBinding;
  AuthSessionBinding? _nativeOperationBinding;
  _PendingSubscriptionConfirmation? _pendingConfirmation;
  bool Function()? _sessionValidator;
  var _sessionInvalidated = false;
  StoreSubscriptionStageListener? _stageListener;

  /// Runs [action], one purchase or restore call on this service, and
  /// reports its [StoreSubscriptionStage]s to [listener]. Each operation
  /// keeps the listener that was set when it started.
  Future<T> reportStages<T>(
    StoreSubscriptionStageListener listener,
    Future<T> Function() action,
  ) async {
    final previous = _stageListener;
    _stageListener = listener;
    try {
      return await action();
    } finally {
      if (identical(_stageListener, listener)) _stageListener = previous;
    }
  }

  static void _reportStage(
    StoreSubscriptionStageListener? listener,
    StoreSubscriptionStage stage,
  ) {
    if (listener == null) return;
    try {
      listener(stage);
    } catch (error) {
      // Progress text must never change the result of a purchase.
      debugPrint('Billing stage listener failed: ${error.runtimeType}');
    }
  }

  bool get supportsUnifiedRestore => _revenueCatGateway != null;
  bool get supportsBusinessSubscriptions =>
      _revenueCatGateway is RevenueCatBusinessPurchaseGateway ||
      _subscriptionChangeGateway != null;

  /// Moving to a lower plan can be scheduled in the app (it starts when the
  /// current paid period ends) instead of being managed in the store first.
  bool get supportsInAppDowngrade => _subscriptionChangeGateway != null;

  /// Yearly products may be offered: the gateway can replace the current
  /// subscription and all three yearly ids are valid and distinct.
  bool get supportsYearlySubscriptions =>
      _subscriptionChangeGateway != null && _yearlyProductIdsValid;

  RevenueCatSubscriptionChangeGateway? get _subscriptionChangeGateway =>
      switch (_revenueCatGateway) {
        final RevenueCatSubscriptionChangeGateway gateway => gateway,
        _ => null,
      };

  static const _addonProductIds = [
    AppConfig.storePostCaptionAddonProductId,
    AppConfig.legacyPostCaptionAddonProductId,
    AppConfig.storeSmallPostCaptionAddonProductId,
    AppConfig.storeMediumPostCaptionAddonProductId,
    AppConfig.storeLargePostCaptionAddonProductId,
  ];

  bool get _monthlyProductIdsValid {
    final monthly = [starterProductId, productId, businessProductId];
    return monthly.every((id) => id.trim().isNotEmpty && id == id.trim()) &&
        monthly.toSet().length == monthly.length;
  }

  bool get _yearlyProductIdsValid {
    final yearly = [
      starterYearlyProductId,
      proYearlyProductId,
      businessYearlyProductId,
    ];
    final reserved = {
      starterProductId,
      productId,
      businessProductId,
      ..._addonProductIds,
    };
    return yearly.every((id) =>
            id.trim().isNotEmpty && id == id.trim() && !reserved.contains(id)) &&
        yearly.toSet().length == yearly.length;
  }

  /// The configured product for a paid [plan] (`starter`, `pro` or
  /// `business`, any case) and [period].
  String productIdFor(String plan, SubscriptionBillingPeriod period) {
    final yearly = period == SubscriptionBillingPeriod.yearly;
    return switch (plan.trim().toUpperCase()) {
      'STARTER' => yearly ? starterYearlyProductId : starterProductId,
      'PRO' => yearly ? proYearlyProductId : productId,
      'BUSINESS' => yearly ? businessYearlyProductId : businessProductId,
      _ => throw ArgumentError.value(plan, 'plan', 'Not a paid plan'),
    };
  }

  /// The plan (uppercase, as the API reports it) and period of a configured
  /// product. A Google Play `:<base_plan_id>` suffix is ignored.
  ({String plan, SubscriptionBillingPeriod period})? readSubscriptionProduct(
      String productId) {
    final id = productId.trim();
    if (id.isEmpty) return null;
    final baseId = _baseSubscriptionProductId(id);
    for (final period in SubscriptionBillingPeriod.values) {
      for (final plan in _paidPlanRank.keys) {
        final configured = productIdFor(plan, period);
        if (configured.isNotEmpty && (configured == id || configured == baseId)) {
          return (plan: plan, period: period);
        }
      }
    }
    return null;
  }

  Set<String> _subscriptionProductIdsForPlan(String plan) => {
        productIdFor(plan, SubscriptionBillingPeriod.monthly),
        if (_yearlyProductIdsValid)
          productIdFor(plan, SubscriptionBillingPeriod.yearly),
      };
  bool get _isSessionValid =>
      !_sessionInvalidated && (_sessionValidator?.call() ?? true);
  bool get hasPendingConfirmation {
    if (!_isSessionValid ||
        !(_pendingConfirmation?.operation.binding.isCurrent ?? true) ||
        !(_storeOperationBinding?.isCurrent ?? true) ||
        !(_nativeOperationBinding?.isCurrent ?? true)) {
      _pendingConfirmation = null;
      _storeOperation = null;
      _storeOperationBinding = null;
    }
    return _pendingConfirmation != null || _storeOperation != null;
  }

  bool get hasPendingStoreOperation =>
      hasPendingConfirmation &&
      _storeOperation != null &&
      _pendingConfirmation == null;
  bool get hasPendingStoreAcknowledgement =>
      _isSessionValid &&
      (_nativeOperationBinding?.isCurrent ?? true) &&
      _revenueCatGateway == null &&
      _gateway is PendingNativePurchaseReconciler &&
      (_gateway as PendingNativePurchaseReconciler).hasPendingAcknowledgement;

  void _invalidateSession() {
    _sessionInvalidated = true;
    _pendingConfirmation = null;
    _storeOperation = null;
    _storeOperationBinding = null;
  }

  void _ensureSessionActive() {
    if (!_isSessionValid) {
      _pendingConfirmation = null;
      _storeOperation = null;
      _storeOperationBinding = null;
      throw const StoreSubscriptionException(
        'บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง',
      );
    }
  }

  _BillingOperation _captureOperation() {
    _ensureSessionActive();
    final binding = _sessionStore.captureSession();
    final userId = _sessionStore.session.userId;
    final api = _apiClientFactory(binding);
    binding.ensureCurrent();
    return _BillingOperation(
      binding: binding,
      userId: userId,
      prepare: (plan) => _preparePlanPurchase?.call(plan) ??
          _prepareSubscriptionPurchase?.call() ??
          api.prepareSubscriptionPurchase(plan: plan),
      prepareBusiness: _prepareBusinessSubscriptionPurchase ??
          api.prepareBusinessSubscriptionPurchase,
      load: _loadSubscription ?? api.loadCurrentSubscription,
      loadForPurchase: _loadPurchaseSubscription ?? _loadSubscription ??
          api.loadCurrentSubscription,
      resync: _resyncRevenueCatSubscription ??
          api.resyncRevenueCatPurchasedSubscription,
      verify: _verifyPurchase ?? api.verifyStoreSubscription,
    );
  }

  void _ensureOperationCurrent(_BillingOperation operation) {
    _ensureSessionActive();
    if (!operation.binding.isCurrent) {
      if (identical(_pendingConfirmation?.operation, operation)) {
        _pendingConfirmation = null;
      }
    }
    operation.binding.ensureCurrent();
  }

  void _ensureSubscriptionOwner(
    SubscriptionStatusResult subscription,
    _BillingOperation operation,
  ) {
    final userId = operation.userId;
    if (userId != null &&
        userId.trim().isNotEmpty &&
        subscription.userId != userId) {
      throw const StoreSubscriptionException(
        'บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง',
      );
    }
  }

  Future<StoreSubscriptionVerificationResult> retryPendingConfirmation() async {
    _ensureSessionActive();
    _nativeOperationBinding?.ensureCurrent();
    final operation = _storeOperation;
    if (operation != null) {
      final binding = _storeOperationBinding!;
      binding.ensureCurrent();
      if (_pendingConfirmation == null &&
          _revenueCatGateway == null &&
          _gateway is PendingNativePurchaseReconciler) {
        // Store reconciliation can emit a terminal event into the original
        // operation; continue verifying that same future and receipt once.
        await (_gateway as PendingNativePurchaseReconciler)
            .reconcilePendingPurchase()
            .timeout(productQueryTimeout)
            .catchError((_) {});
        binding.ensureCurrent();
      }
      return _awaitStoreOperation(operation, binding: binding);
    }
    return _retryReceiptConfirmation();
  }

  Future<StoreSubscriptionVerificationResult>
      _retryReceiptConfirmation() async {
    _ensureSessionActive();
    final pending = _pendingConfirmation;
    if (pending == null) {
      throw const StoreSubscriptionException('ไม่มีรายการซื้อที่รอยืนยัน');
    }
    _ensureOperationCurrent(pending.operation);

    // Share any unfinished verification so a retry cannot submit the same
    // receipt concurrently after the UI deadline expires.
    var confirmation = pending.inFlight;
    if (confirmation == null) {
      confirmation = Future<StoreSubscriptionVerificationResult>.sync(
        pending.confirm,
      );
      pending.inFlight = confirmation;
      final currentConfirmation = confirmation;
      void clearInFlight() {
        if (identical(pending.inFlight, currentConfirmation)) {
          pending.inFlight = null;
        }
      }

      unawaited(confirmation.then<void>(
        (_) => clearInFlight(),
        onError: (Object _, StackTrace __) => clearInFlight(),
      ));
    }

    try {
      final result =
          await confirmation.timeout(subscriptionConfirmationTimeout);
      _ensureOperationCurrent(pending.operation);
      if (identical(_pendingConfirmation, pending)) {
        _pendingConfirmation = null;
      }
      if (hasPendingStoreAcknowledgement && _storeOperation == null) {
        // Keep this verified result available while the native acknowledgement
        // is retried, without submitting its receipt for verification again.
        _storeOperation = Future.value(result);
        _storeOperationBinding = pending.operation.binding;
      }
      return result;
    } catch (error) {
      _ensureOperationCurrent(pending.operation);
      throw StoreSubscriptionConfirmationPendingException(cause: error);
    }
  }

  void _ensureNoPendingPurchase() {
    _ensureSessionActive();
    _nativeOperationBinding?.ensureCurrent();
    if (_storeOperation != null) {
      throw const StoreSubscriptionStorePendingException();
    }
    if (hasPendingConfirmation) {
      throw const StoreSubscriptionConfirmationPendingException();
    }
  }

  Future<StoreSubscriptionVerificationResult> _confirmCompletedPurchase({
    required String productId,
    required Future<StoreSubscriptionVerificationResult> Function() confirm,
    required _BillingOperation operation,
  }) {
    _ensureOperationCurrent(operation);
    _pendingConfirmation = _PendingSubscriptionConfirmation(
      productId: productId,
      confirm: confirm,
      operation: operation,
    );
    return _retryReceiptConfirmation();
  }

  Future<StoreSubscriptionVerificationResult> _runStoreOperation(
    Future<StoreSubscriptionVerificationResult> Function() operation,
  ) {
    _ensureSessionActive();
    _nativeOperationBinding?.ensureCurrent();
    final running = _storeOperation;
    if (running != null) {
      return _awaitStoreOperation(running, binding: _storeOperationBinding!);
    }
    final binding = _sessionStore.captureSession();
    _nativeOperationBinding ??= binding;
    final future = Future<StoreSubscriptionVerificationResult>.sync(operation);
    _storeOperation = future;
    _storeOperationBinding = binding;
    return _awaitStoreOperation(future, binding: binding);
  }

  Future<StoreSubscriptionVerificationResult> _awaitStoreOperation(
    Future<StoreSubscriptionVerificationResult> operation, {
    required AuthSessionBinding binding,
  }) async {
    _ensureSessionActive();
    binding.ensureCurrent();
    try {
      final result = await operation.timeout(storeOperationTimeout,
          onTimeout: () => throw const _StoreOperationWaitExpired());
      _ensureSessionActive();
      binding.ensureCurrent();
      if (identical(_storeOperation, operation) &&
          !hasPendingStoreAcknowledgement) {
        _storeOperation = null;
        _storeOperationBinding = null;
      }
      return result;
    } on _StoreOperationWaitExpired {
      _ensureSessionActive();
      binding.ensureCurrent();
      // Keep the actual SDK future: a UI timeout cannot cancel a store purchase.
      throw const StoreSubscriptionStorePendingException();
    } catch (_) {
      if (identical(_storeOperation, operation)) {
        _storeOperation = null;
        _storeOperationBinding = null;
      }
      _ensureSessionActive();
      binding.ensureCurrent();
      rethrow;
    }
  }

  Future<List<StoreProductInfo>> loadPaidProducts() async {
    return _queryProducts({starterProductId, productId});
  }

  /// Store quotes for the yearly Starter and Pro products (and Business when
  /// [includeBusiness]), in that order. Empty when yearly is unsupported; a
  /// product the store does not return exactly once is left out.
  Future<List<StoreProductInfo>> loadYearlyProducts(
      {bool includeBusiness = false}) async {
    _ensureSessionActive();
    if (!supportsYearlySubscriptions) return const [];
    final ids = [
      starterYearlyProductId,
      proYearlyProductId,
      if (includeBusiness) businessYearlyProductId,
    ];
    final products = await _queryProducts(ids.toSet());
    return [
      for (final id in ids)
        if (products.where((product) => product.id == id).toList()
            case [final product])
          product,
    ];
  }

  /// The store product the member is billed for now (base id, monthly or
  /// yearly), for display only. Null when unsupported, when there is none, or
  /// when the store state is ambiguous. Account changes still propagate.
  Future<String?> loadCurrentSubscriptionProductId() async {
    _ensureSessionActive();
    final gateway = _subscriptionChangeGateway;
    if (gateway == null) return null;
    final binding = _sessionStore.captureSession();
    final knownProductIds = {
      for (final plan in _paidPlanRank.keys)
        ..._subscriptionProductIdsForPlan(plan),
    };
    try {
      final productId =
          await gateway.loadActiveSubscriptionProductId(knownProductIds);
      _ensureSessionActive();
      binding.ensureCurrent();
      return productId;
    } on StoreBusinessPurchaseReconciliationException {
      _ensureSessionActive();
      binding.ensureCurrent();
      return null;
    }
  }

  StoreSubscriptionVerificationResult _recordRestoredSubscription(
    StoreSubscriptionVerificationResult result,
  ) {
    _ensureSessionActive();
    final pendingProductId = _pendingConfirmation?.productId;
    // The server restores by plan, so a pending yearly purchase is settled by
    // a restore of the same plan even though the result names the monthly id.
    final pendingPlan = pendingProductId == null
        ? null
        : readSubscriptionProduct(pendingProductId)?.plan;
    if (pendingProductId == result.purchase.productId ||
        (pendingPlan != null &&
            pendingPlan ==
                readSubscriptionProduct(result.purchase.productId)?.plan)) {
      _pendingConfirmation = null;
    }
    return result;
  }

  Future<StoreProductInfo?> loadStarterProduct() async {
    final products = await _queryProducts({starterProductId});

    return products
        .where((product) => product.id == starterProductId)
        .firstOrNull;
  }

  Future<StoreProductInfo?> loadProProduct() async {
    final products = await _queryProducts({productId});

    return products.where((product) => product.id == productId).firstOrNull;
  }

  Future<StoreProductInfo?> loadBusinessProduct() async {
    _ensureBusinessBillingSupported();
    _ensureBusinessProductConfigured();
    final products = await _queryProducts({businessProductId});
    final matching = products.where((product) => product.id == businessProductId);
    return matching.length == 1 ? matching.single : null;
  }

  void _ensureBusinessBillingSupported({bool requirePurchaseSupport = true}) {
    _ensureSessionActive();
    if (_revenueCatGateway == null) {
      throw _billingConfigurationError('business_billing_gateway_missing');
    }
    if (requirePurchaseSupport &&
        _revenueCatGateway is! RevenueCatBusinessPurchaseGateway &&
        _subscriptionChangeGateway == null) {
      throw const StoreBusinessPurchaseReconciliationException();
    }
  }

  void _ensureBusinessProductConfigured({bool yearly = false}) {
    if (yearly) {
      if (!_yearlyProductIdsValid) {
        throw _billingConfigurationError('business_yearly_product_missing');
      }
      return;
    }
    if (businessProductId.trim().isEmpty || businessProductId != businessProductId.trim() ||
        [productId, starterProductId, AppConfig.storePostCaptionAddonProductId,
          AppConfig.legacyPostCaptionAddonProductId,
          AppConfig.storeSmallPostCaptionAddonProductId,
          AppConfig.storeMediumPostCaptionAddonProductId,
          AppConfig.storeLargePostCaptionAddonProductId].contains(businessProductId)) {
      throw _billingConfigurationError('business_product_missing');
    }
  }

  Future<StoreSubscriptionVerificationResult> purchaseBusiness() =>
      startBusinessSubscription();

  Future<StoreSubscriptionVerificationResult> startBusinessSubscription() async {
    if (_subscriptionChangeGateway != null) {
      _ensureBusinessBillingSupported();
      _ensureBusinessProductConfigured();
      return startSubscription(businessProductId);
    }
    return _startLegacyBusinessSubscription();
  }

  Future<StoreSubscriptionVerificationResult>
      _startLegacyBusinessSubscription() async {
    _ensureBusinessBillingSupported();
    _ensureNoPendingPurchase();
    final onStage = _stageListener;
    return _runStoreOperation(
        () => _startBusinessSubscription(onStage: onStage));
  }

  /// Buys, or changes to, one of the six paid products (Starter, Pro or
  /// Business, monthly or yearly).
  ///
  /// With a change-capable gateway a higher plan applies immediately (the
  /// store charges the prorated difference); the same plan with the other
  /// period, or a lower plan, applies when the current paid period ends and
  /// the result carries [SubscriptionChangeTiming.nextRenewal]. Without one,
  /// monthly products keep the original purchase paths and yearly products
  /// are refused.
  Future<StoreSubscriptionVerificationResult> startSubscription(
      String productId) async {
    _ensureSessionActive();
    final onStage = _stageListener;
    final target = readSubscriptionProduct(productId);
    if (target == null) {
      throw _billingConfigurationError('subscription_product_unknown');
    }
    final yearly = target.period == SubscriptionBillingPeriod.yearly;
    final changeGateway = _subscriptionChangeGateway;
    if (changeGateway == null) {
      if (yearly) throw _billingConfigurationError('yearly_billing_unsupported');
      return switch (target.plan) {
        'STARTER' => _startLegacyStarterSubscription(),
        'PRO' => _startLegacyProSubscription(),
        _ => _startLegacyBusinessSubscription(),
      };
    }
    if (!_monthlyProductIdsValid || (yearly && !_yearlyProductIdsValid)) {
      throw _billingConfigurationError('subscription_product_ids_invalid');
    }
    final targetProductId = productIdFor(target.plan, target.period);
    if (target.plan == 'BUSINESS') {
      _ensureBusinessBillingSupported();
      _ensureBusinessProductConfigured(yearly: yearly);
    }
    _ensureNoPendingPurchase();
    return _runStoreOperation(() => _startSubscriptionChange(
          changeGateway,
          productId: targetProductId,
          targetPlan: target.plan,
          onStage: onStage,
        ));
  }

  Future<StoreSubscriptionVerificationResult> _startSubscriptionChange(
    RevenueCatSubscriptionChangeGateway changeGateway, {
    required String productId,
    required String targetPlan,
    StoreSubscriptionStageListener? onStage,
  }) async {
    final business = targetPlan == 'BUSINESS';
    final operation = _captureOperation();
    var businessSalesOpen = false;
    if (business) {
      businessSalesOpen = _ensureBusinessSaleOrPeriodSwitch(
          await _loadPurchaseSnapshot(operation, operation.load));
    }
    final quote =
        await _loadSubscriptionQuote(productId).timeout(productQueryTimeout);
    _ensureOperationCurrent(operation);
    if (quote == null || quote.price.trim().isEmpty) {
      throw StoreSubscriptionException(business
          ? 'ยังโหลดราคา Business ไม่ได้ กรุณาลองใหม่'
          : 'ยังโหลดราคาแพ็กเกจนี้ไม่ได้ กรุณาลองใหม่');
    }
    // A Business member switching period while new Business sales are closed
    // uses the ordinary readiness check, which the sales gate does not refuse.
    await _prepareRevenueCatPurchase(operation,
        prepare: businessSalesOpen ? operation.prepareBusiness : null,
        plan: business && !businessSalesOpen ? null : targetPlan);
    _ensureOperationCurrent(operation);
    final subscription =
        await _loadPurchaseSnapshot(operation, operation.loadForPurchase);
    // Read the sale gate again after asynchronous store/preparation work.
    if (business) _ensureBusinessSaleOrPeriodSwitch(subscription);
    final purchasedPlan =
        (subscription.purchasedPlan ?? subscription.plan).toUpperCase();
    final String? currentPlan;
    if (purchasedPlan == 'BASIC') {
      currentPlan = null;
    } else if (_paidPlanRank.containsKey(purchasedPlan)) {
      currentPlan = subscription.status == 'ACTIVE' ? purchasedPlan : null;
    } else {
      throw const StoreBusinessPurchaseReconciliationException(
          _planChangeReconciliationMessage);
    }
    final timing = await changeGateway.purchaseSubscriptionChange(
      productId,
      expectedCurrentProductIds: currentPlan == null
          ? null
          : _subscriptionProductIdsForPlan(currentPlan),
      timingFor: (currentBaseProductId) {
        final current = readSubscriptionProduct(currentBaseProductId);
        if (current == null || current.plan != currentPlan) {
          throw const StoreBusinessPurchaseReconciliationException(
              _planChangeReconciliationMessage);
        }
        return _paidPlanRank[targetPlan]! > _paidPlanRank[current.plan]!
            ? SubscriptionChangeTiming.immediate
            : SubscriptionChangeTiming.nextRenewal;
      },
    );
    _ensureOperationCurrent(operation);
    if (currentPlan == null || timing == SubscriptionChangeTiming.immediate) {
      _reportStage(onStage, StoreSubscriptionStage.confirmingPurchase);
      return _confirmCompletedPurchase(
        productId: productId,
        operation: operation,
        confirm: () => _readRevenueCatSubscription(
          expectedProductsByPlan: {targetPlan: productId},
          operation: 'purchase',
          sessionOperation: operation,
        ),
      );
    }
    final scheduledFromPlan = currentPlan;
    _reportStage(onStage, StoreSubscriptionStage.confirmingScheduledChange);
    return _confirmCompletedPurchase(
      productId: productId,
      operation: operation,
      confirm: () => _confirmScheduledChange(
        productId: productId,
        currentPlan: scheduledFromPlan,
        targetPlan: targetPlan,
        operation: operation,
      ),
    );
  }

  /// The store keeps the current product until its paid period ends, so the
  /// server plan normally stays [currentPlan]. A store that applied the change
  /// at once is reported as immediate.
  Future<StoreSubscriptionVerificationResult> _confirmScheduledChange({
    required String productId,
    required String currentPlan,
    required String targetPlan,
    required _BillingOperation operation,
  }) async {
    final result = await _readRevenueCatSubscription(
      expectedProductsByPlan: {currentPlan: productId, targetPlan: productId},
      operation: 'purchase',
      sessionOperation: operation,
    );
    final confirmedPlan =
        (result.subscription.purchasedPlan ?? result.subscription.plan)
            .toUpperCase();
    return StoreSubscriptionVerificationResult(
      purchase: result.purchase,
      subscription: result.subscription,
      changeTiming: confirmedPlan == currentPlan
          ? SubscriptionChangeTiming.nextRenewal
          : SubscriptionChangeTiming.immediate,
    );
  }

  Future<SubscriptionStatusResult> _loadPurchaseSnapshot(
    _BillingOperation operation,
    SubscriptionLoader load,
  ) async {
    _ensureOperationCurrent(operation);
    final subscription = await load().timeout(subscriptionConfirmationTimeout);
    _ensureOperationCurrent(operation);
    _ensureSubscriptionOwner(subscription, operation);
    return subscription;
  }

  /// True when new Business sales are open. A member who already has an
  /// active purchased Business may still switch its period while sales are
  /// closed (returns false); anyone else is refused.
  bool _ensureBusinessSaleOrPeriodSwitch(SubscriptionStatusResult subscription) {
    if (subscription.businessPlanAvailable) return true;
    if (subscription.purchasedPlan?.toUpperCase() == 'BUSINESS' &&
        subscription.status == 'ACTIVE') {
      return false;
    }
    throwIfBusinessSalesPaused(subscription);
    throw const StoreSubscriptionException(
        'แพ็กเกจ Business ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง');
  }

  Future<StoreProductInfo?> _loadSubscriptionQuote(String productId) async {
    final products = await _queryProducts({productId});
    final matching = products.where((product) => product.id == productId);
    return matching.length == 1 ? matching.single : null;
  }

  Future<SubscriptionStatusResult> _ensureBusinessPurchaseAvailable(_BillingOperation operation) async {
    _ensureOperationCurrent(operation);
    final subscription = await operation.load().timeout(subscriptionConfirmationTimeout);
    _ensureOperationCurrent(operation);
    _ensureSubscriptionOwner(subscription, operation);
    if (!subscription.businessPlanAvailable) {
      throwIfBusinessSalesPaused(subscription);
      throw const StoreSubscriptionException('แพ็กเกจ Business ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง');
    }
    return subscription;
  }

  Future<StoreSubscriptionVerificationResult> _startBusinessSubscription(
      {StoreSubscriptionStageListener? onStage}) async {
    _ensureBusinessProductConfigured();
    final operation = _captureOperation();
    await _ensureBusinessPurchaseAvailable(operation);
    final product = await loadBusinessProduct().timeout(productQueryTimeout);
    _ensureOperationCurrent(operation);
    if (product == null || product.price.trim().isEmpty) {
      throw const StoreSubscriptionException('ยังโหลดราคา Business ไม่ได้ กรุณาลองใหม่');
    }
    await _prepareRevenueCatPurchase(operation,
        prepare: operation.prepareBusiness, plan: PlanSalesProduct.business);
    _ensureOperationCurrent(operation);
    // Read the current sale gate again after asynchronous store/preparation work.
    // This never gates recovery of a receipt that has already been charged.
    final subscription = await _ensureBusinessPurchaseAvailable(operation);
    final purchasedPlan = subscription.purchasedPlan ?? subscription.plan;
    final oldProductId = switch (purchasedPlan) {
      'STARTER' => starterProductId,
      'PRO' => productId,
      'BASIC' => null,
      _ => throw const StoreBusinessPurchaseReconciliationException(),
    };
    await (_revenueCatGateway as RevenueCatBusinessPurchaseGateway)
        .buyBusinessSubscription(businessProductId, expectedOldProductId: oldProductId);
    _ensureOperationCurrent(operation);
    _reportStage(onStage, StoreSubscriptionStage.confirmingPurchase);
    return _confirmCompletedPurchase(
      productId: businessProductId,
      operation: operation,
      confirm: () => _readRevenueCatSubscription(
        expectedProductsByPlan: { 'BUSINESS': businessProductId },
        operation: 'purchase', sessionOperation: operation),
    );
  }

  Future<StoreSubscriptionVerificationResult> startStarterSubscription() async {
    if (_subscriptionChangeGateway != null) {
      return startSubscription(starterProductId);
    }
    return _startLegacyStarterSubscription();
  }

  Future<StoreSubscriptionVerificationResult>
      _startLegacyStarterSubscription() async {
    _ensureNoPendingPurchase();
    final onStage = _stageListener;
    return _runStoreOperation(
        () => _startStarterSubscription(onStage: onStage));
  }

  /// Legacy paths only: without a change-capable gateway a lower plan would
  /// start a parallel subscription, so a Business member manages it in-store.
  Future<void> _ensureLowerPlanPurchaseAllowed(_BillingOperation operation) async {
    _ensureOperationCurrent(operation);
    final subscription = await operation.loadForPurchase()
        .timeout(subscriptionConfirmationTimeout);
    _ensureOperationCurrent(operation);
    _ensureSubscriptionOwner(subscription, operation);
    final purchasedPlan = subscription.purchasedPlan ?? subscription.plan;
    if (purchasedPlan == 'BUSINESS' && subscription.status == 'ACTIVE') {
      throw const StoreSubscriptionException(
        'จะลดแพ็กเกจ ให้เปลี่ยนหรือยกเลิกแพ็กเกจปัจจุบันในร้านค้าแอปก่อน',
      );
    }
  }

  Future<StoreSubscriptionVerificationResult> _startStarterSubscription(
      {StoreSubscriptionStageListener? onStage}) async {
    final operation = _captureOperation();
    final revenueCatGateway = _revenueCatGateway;

    if (revenueCatGateway != null) {
      return _startRevenueCatSubscription(
        gateway: revenueCatGateway,
        productId: starterProductId,
        expectedPlan: 'STARTER',
        operation: operation,
        onStage: onStage,
      );
    }

    await _ensureStoreAvailable();
    _ensureOperationCurrent(operation);
    await _ensureLowerPlanPurchaseAllowed(operation);
    final payload = await _gateway.buySubscription(starterProductId);
    _ensureOperationCurrent(operation);
    _reportStage(onStage, StoreSubscriptionStage.confirmingPurchase);

    return _confirmCompletedPurchase(
      productId: starterProductId,
      confirm: () => _verifyPayload(payload, starterProductId, operation),
      operation: operation,
    );
  }

  Future<StoreSubscriptionVerificationResult> startProSubscription() async {
    if (_subscriptionChangeGateway != null) {
      return startSubscription(productId);
    }
    return _startLegacyProSubscription();
  }

  Future<StoreSubscriptionVerificationResult>
      _startLegacyProSubscription() async {
    _ensureNoPendingPurchase();
    final onStage = _stageListener;
    return _runStoreOperation(() => _startProSubscription(onStage: onStage));
  }

  Future<StoreSubscriptionVerificationResult> _startProSubscription(
      {StoreSubscriptionStageListener? onStage}) async {
    final operation = _captureOperation();
    final revenueCatGateway = _revenueCatGateway;

    if (revenueCatGateway != null) {
      return _startRevenueCatSubscription(
        gateway: revenueCatGateway,
        productId: productId,
        expectedPlan: 'PRO',
        operation: operation,
        onStage: onStage,
      );
    }

    await _ensureStoreAvailable();
    _ensureOperationCurrent(operation);
    await _ensureLowerPlanPurchaseAllowed(operation);
    final payload = await _gateway.buySubscription(productId);
    _ensureOperationCurrent(operation);
    _reportStage(onStage, StoreSubscriptionStage.confirmingPurchase);

    return _confirmCompletedPurchase(
      productId: productId,
      confirm: () => _verifyPayload(payload, productId, operation),
      operation: operation,
    );
  }

  Future<StoreSubscriptionVerificationResult>
      restoreStarterSubscription() async {
    return _runStoreOperation(_restoreStarterSubscription);
  }

  Future<StoreSubscriptionVerificationResult>
      _restoreStarterSubscription() async {
    _ensureSessionActive();
    final operation = _captureOperation();
    final revenueCatGateway = _revenueCatGateway;

    if (revenueCatGateway != null) {
      return _restoreRevenueCatSubscription(
        gateway: revenueCatGateway,
        productId: starterProductId,
        expectedPlan: 'STARTER',
        operation: operation,
      );
    }

    await _ensureStoreAvailable();
    _ensureOperationCurrent(operation);
    final payload = await _gateway.restoreSubscription(starterProductId);
    _ensureOperationCurrent(operation);

    return _recordRestoredSubscription(
      await _verifyPayload(payload, starterProductId, operation),
    );
  }

  Future<StoreSubscriptionVerificationResult> restoreProSubscription() async {
    return _runStoreOperation(_restoreProSubscription);
  }

  Future<StoreSubscriptionVerificationResult> _restoreProSubscription() async {
    _ensureSessionActive();
    final operation = _captureOperation();
    final revenueCatGateway = _revenueCatGateway;

    if (revenueCatGateway != null) {
      return _restoreRevenueCatSubscription(
        gateway: revenueCatGateway,
        productId: productId,
        expectedPlan: 'PRO',
        operation: operation,
      );
    }

    await _ensureStoreAvailable();
    _ensureOperationCurrent(operation);
    final payload = await _gateway.restoreSubscription(productId);
    _ensureOperationCurrent(operation);

    return _recordRestoredSubscription(
      await _verifyPayload(payload, productId, operation),
    );
  }

  Future<StoreSubscriptionVerificationResult> restoreSubscription() async {
    final onStage = _stageListener;
    return _runStoreOperation(() => _restoreSubscription(onStage: onStage));
  }

  Future<StoreSubscriptionVerificationResult> restoreBusinessSubscription() async {
    _ensureBusinessBillingSupported(requirePurchaseSupport: false);
    return _runStoreOperation(_restoreBusinessSubscription);
  }

  Future<StoreSubscriptionVerificationResult> _restoreBusinessSubscription() async {
    _ensureBusinessProductConfigured();
    final operation = _captureOperation();
    return _restoreRevenueCatSubscription(
      gateway: _revenueCatGateway!, productId: businessProductId,
      expectedPlan: 'BUSINESS', operation: operation);
  }

  Future<StoreSubscriptionVerificationResult> _restoreSubscription(
      {StoreSubscriptionStageListener? onStage}) async {
    _ensureSessionActive();
    final operation = _captureOperation();
    final revenueCatGateway = _revenueCatGateway;

    if (revenueCatGateway == null) {
      throw const StoreSubscriptionException(
        'ระบบกู้คืนการซื้อยังไม่พร้อม กรุณาลองใหม่ภายหลัง',
      );
    }

    await _ensureRevenueCatAvailable(revenueCatGateway);
    _ensureOperationCurrent(operation);
    await revenueCatGateway.restorePurchases();
    _ensureOperationCurrent(operation);
    _reportStage(onStage, StoreSubscriptionStage.updatingRestoredPlan);
    final resyncedPlan = await _resyncRevenueCatForRestore(operation);
    final expectedProductsByPlan = {
      'BUSINESS': businessProductId,
      'STARTER': starterProductId,
      'PRO': productId,
    };
    _ensureRestorablePlan(resyncedPlan, expectedProductsByPlan.keys);

    return _recordRestoredSubscription(
      await _readRevenueCatSubscription(
        expectedProductsByPlan: expectedProductsByPlan,
        operation: 'restore',
        sessionOperation: operation,
      ),
    );
  }

  Future<void> _ensureStoreAvailable() async {
    _ensureSessionActive();
    final available = await _gateway.isAvailable();
    _ensureSessionActive();
    if (!available) {
      throw const StoreSubscriptionException(
        'อุปกรณ์นี้ยังซื้อผ่านร้านค้าแอปไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป',
      );
    }
  }

  Future<List<StoreProductInfo>> _queryProducts(Set<String> productIds) async {
    _ensureSessionActive();
    final binding = _sessionStore.captureSession();
    final revenueCatGateway = _revenueCatGateway;

    if (revenueCatGateway != null) {
      await _ensureRevenueCatAvailable(revenueCatGateway);
      binding.ensureCurrent();
      final products = await revenueCatGateway.queryProducts(productIds);
      _ensureSessionActive();
      binding.ensureCurrent();
      return products;
    }

    await _ensureStoreAvailable();
    binding.ensureCurrent();
    final products = await _gateway.queryProducts(productIds);
    _ensureSessionActive();
    binding.ensureCurrent();
    return products;
  }

  Future<void> _ensureRevenueCatAvailable(
    RevenueCatBillingGateway gateway,
  ) async {
    _ensureSessionActive();
    final available = await gateway.isAvailable();
    _ensureSessionActive();
    if (!available) {
      throw const StoreSubscriptionException(
        'อุปกรณ์นี้ยังซื้อผ่านร้านค้าแอปไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป',
      );
    }
  }

  Future<StoreSubscriptionVerificationResult> _startRevenueCatSubscription({
    required RevenueCatBillingGateway gateway,
    required String productId,
    required String expectedPlan,
    required _BillingOperation operation,
    StoreSubscriptionStageListener? onStage,
  }) async {
    _ensureOperationCurrent(operation);
    await _ensureRevenueCatAvailable(gateway);
    _ensureOperationCurrent(operation);
    await _prepareRevenueCatPurchase(operation, plan: expectedPlan);
    _ensureOperationCurrent(operation);
    await _ensureLowerPlanPurchaseAllowed(operation);
    await gateway.buySubscription(productId);
    _ensureOperationCurrent(operation);
    _reportStage(onStage, StoreSubscriptionStage.confirmingPurchase);

    return _confirmCompletedPurchase(
      productId: productId,
      operation: operation,
      confirm: () => _readRevenueCatSubscription(
        expectedProductsByPlan: {expectedPlan: productId},
        operation: 'purchase',
        sessionOperation: operation,
      ),
    );
  }

  Future<StoreSubscriptionVerificationResult> _restoreRevenueCatSubscription({
    required RevenueCatBillingGateway gateway,
    required String productId,
    required String expectedPlan,
    required _BillingOperation operation,
  }) async {
    _ensureOperationCurrent(operation);
    await _ensureRevenueCatAvailable(gateway);
    _ensureOperationCurrent(operation);
    await gateway.restorePurchases();
    _ensureOperationCurrent(operation);
    final resyncedPlan = await _resyncRevenueCatForRestore(operation);
    _ensureRestorablePlan(resyncedPlan, {expectedPlan});

    return _recordRestoredSubscription(
      await _readRevenueCatSubscription(
        expectedProductsByPlan: {expectedPlan: productId},
        operation: 'restore',
        sessionOperation: operation,
      ),
    );
  }

  Future<void> _prepareRevenueCatPurchase(_BillingOperation operation,
      {SubscriptionPurchasePreparation? prepare, String? plan}) async {
    _ensureOperationCurrent(operation);
    try {
      await (prepare != null ? prepare() : operation.prepare(plan));
      _ensureOperationCurrent(operation);
    } on ApiException catch (error) {
      _ensureOperationCurrent(operation);
      throwIfPlanSalesRefused(error, plan);
      if (error.statusCode == HttpStatus.notFound ||
          error.statusCode == HttpStatus.notImplemented ||
          error.code == 'PURCHASE_READINESS_UNSUPPORTED') {
        throw const StoreSubscriptionException(
          'ตอนนี้ยังซื้อแพ็กเกจในแอปไม่ได้ กรุณาลองใหม่ภายหลัง',
        );
      }
      rethrow;
    }
  }

  Future<String> _resyncRevenueCatForRestore(_BillingOperation operation) async {
    _ensureOperationCurrent(operation);
    try {
      final plan = await operation.resync();
      _ensureOperationCurrent(operation);
      return plan;
    } on ApiException catch (error) {
      _ensureOperationCurrent(operation);
      final code = error.code;
      final statusCode = error.statusCode;

      if (code == 'REVENUECAT_RESYNC_NOT_CONFIGURED' ||
          (code == null && statusCode == HttpStatus.notImplemented)) {
        throw const StoreSubscriptionException(
          'ตอนนี้ยังกู้คืนการซื้อไม่ได้ กรุณาลองใหม่ภายหลัง',
        );
      }

      if (code == 'REVENUECAT_ENTITLEMENT_NOT_MAPPED' ||
          (code == null && statusCode == HttpStatus.conflict)) {
        throw const StoreSubscriptionException(
          'พบการซื้อของคุณแล้ว แต่ยังเปิดแพ็กเกจให้ไม่ได้ กรุณาติดต่อทีม PostDee',
        );
      }

      if (code == 'REVENUECAT_RESYNC_FAILED' ||
          (code == null && statusCode == HttpStatus.badGateway)) {
        throw const StoreSubscriptionException(
          'ตรวจสอบแพ็กเกจที่สมัครไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
        );
      }

      throw const StoreSubscriptionException(
        'กู้คืนการซื้อไม่สำเร็จ ลองใหม่อีกครั้ง',
      );
    }
  }

  void _ensureRestorablePlan(String plan, Iterable<String> expectedPlans) {
    final normalizedPlan = plan.toUpperCase();
    if (expectedPlans.any((expected) => expected == normalizedPlan)) {
      return;
    }

    throw const StoreSubscriptionException(
      'ไม่พบการซื้อที่กู้คืนได้',
    );
  }

  Future<StoreSubscriptionVerificationResult> _readRevenueCatSubscription({
    required Map<String, String> expectedProductsByPlan,
    required String operation,
    required _BillingOperation sessionOperation,
  }) async {
    final elapsed = Stopwatch()..start();
    Duration remainingTime() {
      final remaining = subscriptionConfirmationTimeout - elapsed.elapsed;
      if (remaining <= Duration.zero) {
        throw TimeoutException('Timed out confirming the subscription.');
      }
      return remaining;
    }

    for (var attempt = 0;
        attempt < _revenueCatEntitlementPollAttempts;
        attempt += 1) {
      _ensureOperationCurrent(sessionOperation);
      late final SubscriptionStatusResult subscription;

      try {
        final remaining = remainingTime();
        subscription = await sessionOperation.load().timeout(remaining);
        _ensureOperationCurrent(sessionOperation);
      } catch (error) {
        _ensureOperationCurrent(sessionOperation);
        final hasAnotherAttempt =
            attempt + 1 < _revenueCatEntitlementPollAttempts;
        if (!hasAnotherAttempt ||
            elapsed.elapsed >= subscriptionConfirmationTimeout ||
            !_isRetryableSubscriptionLoadError(error)) {
          rethrow;
        }

        final remaining = remainingTime();
        await _revenueCatEntitlementWait(
          _revenueCatEntitlementPollInterval,
        ).timeout(remaining);
        _ensureOperationCurrent(sessionOperation);
        continue;
      }

      _ensureSubscriptionOwner(subscription, sessionOperation);
      final purchasePlan = subscription.purchasedPlan ?? subscription.plan;
      final productId = expectedProductsByPlan[purchasePlan.toUpperCase()];

      if (productId != null) {
        return StoreSubscriptionVerificationResult(
          purchase: StorePurchaseResult(
            provider: 'revenuecat',
            platform: 'REVENUECAT',
            productId: productId,
            verifiedAt: DateTime.now(),
          ),
          subscription: subscription,
        );
      }

      if (attempt + 1 < _revenueCatEntitlementPollAttempts) {
        final remaining = remainingTime();
        await _revenueCatEntitlementWait(
          _revenueCatEntitlementPollInterval,
        ).timeout(remaining);
        _ensureOperationCurrent(sessionOperation);
      }
    }

    debugPrint(
        'Billing $operation confirmation did not receive the expected plan entitlement.');
    throw const StoreSubscriptionException(
      'ยังยืนยันแพ็กเกจไม่ได้ อย่าซื้อซ้ำ กรุณาตรวจสอบการซื้ออีกครั้ง',
    );
  }

  bool _isRetryableSubscriptionLoadError(Object error) {
    if (error is ApiException) {
      final statusCode = error.statusCode;
      return statusCode == HttpStatus.requestTimeout ||
          statusCode == HttpStatus.tooManyRequests ||
          (statusCode != null && statusCode >= 500 && statusCode < 600);
    }

    return error is SocketException ||
        error is HttpException ||
        error is HandshakeException ||
        error is TimeoutException;
  }

  Future<StoreSubscriptionVerificationResult> _verifyPayload(
    StorePurchasePayload payload,
    String expectedProductId,
    _BillingOperation operation,
  ) async {
    _ensureOperationCurrent(operation);
    if (payload.productId != expectedProductId) {
      throw const StoreSubscriptionException(
        'ตรวจสอบหลักฐานการซื้อไม่สำเร็จ กรุณากู้คืนการซื้อหรือลองใหม่ภายหลัง',
      );
    }

    if (payload.platform == 'ANDROID') {
      final purchaseToken = payload.purchaseToken;

      if (purchaseToken == null || purchaseToken.isEmpty) {
        throw const StoreSubscriptionException(
          'ตรวจสอบหลักฐานการซื้อไม่สำเร็จ กรุณากู้คืนการซื้อหรือลองใหม่ภายหลัง',
        );
      }

      final result = await operation.verify(
        VerifyStorePurchaseRequest.android(
          productId: payload.productId,
          purchaseToken: purchaseToken,
        ),
      );
      _ensureOperationCurrent(operation);
      _ensureSubscriptionOwner(result.subscription, operation);
      return result;
    }

    if (payload.platform == 'IOS') {
      final transactionId = payload.transactionId;

      if (transactionId == null || transactionId.isEmpty) {
        throw const StoreSubscriptionException(
          'ตรวจสอบหลักฐานการซื้อไม่สำเร็จ กรุณากู้คืนการซื้อหรือลองใหม่ภายหลัง',
        );
      }

      final result = await operation.verify(
        VerifyStorePurchaseRequest.ios(
          productId: payload.productId,
          transactionId: transactionId,
        ),
      );
      _ensureOperationCurrent(operation);
      _ensureSubscriptionOwner(result.subscription, operation);
      return result;
    }

    throw const StoreSubscriptionException(
      'อุปกรณ์นี้ยังซื้อผ่านร้านค้าแอปไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป',
    );
  }
}

PurchasesRevenueCatBillingGateway? createRevenueCatBillingGatewayFromConfig({
  PostDeeAuthSessionStore? sessionStore,
}) {
  if (!AppConfig.enableRevenueCatBilling) {
    return null;
  }

  return PurchasesRevenueCatBillingGateway(
    apiKey: AppConfig.revenueCatApiKey,
    androidApiKey: AppConfig.revenueCatAndroidApiKey,
    iosApiKey: AppConfig.revenueCatIosApiKey,
    sessionStore: sessionStore,
    acceptTestStoreSubscriptions: revenueCatAcceptsTestStore(
      stagingBuild: AppConfig.isStagingBuild,
      apiKey: PurchasesRevenueCatBillingGateway.apiKeyForPlatform(
        defaultTargetPlatform,
        apiKey: AppConfig.revenueCatApiKey,
        androidApiKey: AppConfig.revenueCatAndroidApiKey,
        iosApiKey: AppConfig.revenueCatIosApiKey,
      ),
    ),
  );
}

/// Whether RevenueCat Test Store subscriptions count as bought in the device
/// store, so plan changes can be tried on Staging. True only for a Staging
/// build whose SDK key is a RevenueCat Test Store public key (`test_`);
/// release builds use real `goog_` / `appl_` keys and never accept it.
bool revenueCatAcceptsTestStore({
  required bool stagingBuild,
  required String apiKey,
}) =>
    stagingBuild && apiKey.trim().startsWith('test_');

abstract class RevenueCatPurchasesSdk {
  Future<bool> get isConfigured;
  Future<String> get appUserId;
  Future<void> setDebugLogLevel();
  Future<void> configure(String apiKey, String appUserId);
  Future<void> logIn(String appUserId);
  Future<bool> canMakePayments();
  Future<List<purchases.StoreProduct>> getProducts(List<String> productIds);
  Future<void> purchase(purchases.StoreProduct product);
  Future<void> restorePurchases();
}

/// Fresh customer snapshots and purchases with store replacement info. Used
/// for every paid-plan purchase and change, not only Business.
abstract interface class RevenueCatBusinessPurchasesSdk {
  Future<purchases.CustomerInfo> loadCustomerInfoForBusinessPurchase();
  Future<void> purchaseBusiness(purchases.StoreProduct product,
      {purchases.StoreProductChangeInfo? productChangeInfo});
}

/// Optional consumable support keeps subscription-only SDK test adapters small.
abstract interface class RevenueCatConsumablePurchasesSdk {
  Future<List<purchases.StoreProduct>> getNonSubscriptionProducts(List<String> productIds);
  Future<StoreAddonTransaction> purchaseConsumable(purchases.StoreProduct product);
  Future<List<StoreAddonTransaction>> getAddonTransactions();
}

class _RevenueCatPurchasesSdk implements RevenueCatPurchasesSdk, RevenueCatConsumablePurchasesSdk, RevenueCatBusinessPurchasesSdk {
  const _RevenueCatPurchasesSdk();

  @override
  Future<bool> get isConfigured => purchases.Purchases.isConfigured;

  @override
  Future<String> get appUserId => purchases.Purchases.appUserID;

  @override
  Future<void> setDebugLogLevel() =>
      purchases.Purchases.setLogLevel(purchases.LogLevel.debug);

  @override
  Future<void> configure(String apiKey, String appUserId) =>
      purchases.Purchases.configure(
        purchases.PurchasesConfiguration(apiKey)..appUserID = appUserId,
      );

  @override
  Future<void> logIn(String appUserId) async {
    await purchases.Purchases.logIn(appUserId);
  }

  @override
  Future<bool> canMakePayments() => purchases.Purchases.canMakePayments();

  @override
  Future<List<purchases.StoreProduct>> getProducts(List<String> productIds) =>
      purchases.Purchases.getProducts(productIds);

  @override
  Future<void> purchase(purchases.StoreProduct product) async {
    await purchases.Purchases.purchase(
      purchases.PurchaseParams.storeProduct(product),
    );
    logStorePurchaseForAds(product);
  }

  @override
  Future<purchases.CustomerInfo> loadCustomerInfoForBusinessPurchase() async {
    await purchases.Purchases.invalidateCustomerInfoCache();
    return purchases.Purchases.getCustomerInfo();
  }

  @override
  Future<void> purchaseBusiness(purchases.StoreProduct product,
      {purchases.StoreProductChangeInfo? productChangeInfo}) async {
    await purchases.Purchases.purchase(purchases.PurchaseParams.storeProduct(
        product, productChangeInfo: productChangeInfo));
    logStorePurchaseForAds(product);
  }

  @override
  Future<void> restorePurchases() async {
    await purchases.Purchases.restorePurchases();
  }

  @override
  Future<List<purchases.StoreProduct>> getNonSubscriptionProducts(List<String> productIds) =>
      purchases.Purchases.getProducts(productIds,
        productCategory: purchases.ProductCategory.nonSubscription);

  @override
  Future<StoreAddonTransaction> purchaseConsumable(purchases.StoreProduct product) async {
    final result = await purchases.Purchases.purchase(purchases.PurchaseParams.storeProduct(product));
    return StoreAddonTransaction(productId: result.storeTransaction.productIdentifier,
      transactionId: result.storeTransaction.transactionIdentifier, transactionIdKind: 'STORE');
  }

  @override
  Future<List<StoreAddonTransaction>> getAddonTransactions() async {
    await purchases.Purchases.invalidateCustomerInfoCache();
    final customer = await purchases.Purchases.getCustomerInfo();
    return customer.nonSubscriptionTransactions.map((transaction) => StoreAddonTransaction(
      productId: transaction.productIdentifier, transactionId: transaction.transactionIdentifier,
      transactionIdKind: 'REVENUECAT')).toList();
  }
}

class PurchasesRevenueCatBillingGateway implements RevenueCatBillingGateway, RevenueCatBusinessPurchaseGateway, RevenueCatSubscriptionChangeGateway, RevenueCatExtraAccountSetsGateway, StoreAddonGateway, PendingAddonPurchaseReconciler, DurableAddonPurchaseGateway {
  PurchasesRevenueCatBillingGateway({
    required this.apiKey,
    required this.androidApiKey,
    required this.iosApiKey,
    this.appUserIdProvider,
    PostDeeAuthSessionStore? sessionStore,
    RevenueCatPurchasesSdk? sdk,
    this.acceptTestStoreSubscriptions = false,
  })  : _sessionStore = sessionStore ?? PostDeeAuthSessionStore.instance,
        _sdk = sdk ?? const _RevenueCatPurchasesSdk();

  final String apiKey;
  final String androidApiKey;
  final String iosApiKey;

  /// Also treats RevenueCat Test Store subscriptions as bought in the device
  /// store. Only Staging Test Store builds turn this on; see
  /// [revenueCatAcceptsTestStore].
  final bool acceptTestStoreSubscriptions;
  final Future<String?> Function()? appUserIdProvider;
  final PostDeeAuthSessionStore _sessionStore;
  final RevenueCatPurchasesSdk _sdk;
  AuthSessionBinding? _pendingAddonBinding;
  String? _pendingAddonProduct;
  Set<String>? _addonTransactionsBeforePurchase;

  // RevenueCat's native identity is global. Keep configuration through the
  // terminal purchase/restore callback serialized across gateway instances.
  // A dispatched native operation cannot be canceled on a session change.
  static Future<void> _sdkQueue = Future<void>.value();

  Future<T> _runWithSession<T>(
    Future<T> Function(AuthSessionBinding binding, String userId) operation,
  ) async {
    final binding = _sessionStore.captureSession();
    final session = _sessionStore.session;
    final userId = session.userId;
    if (!session.isSignedIn || userId == null || userId.trim().isEmpty) {
      throw const StoreSubscriptionException(
        'กรุณาเข้าสู่ระบบอีกครั้งก่อนซื้อแพ็กเกจ',
      );
    }
    final result = _sdkQueue.then((_) async {
      binding.ensureCurrent();
      try {
        final value = await operation(binding, userId);
        binding.ensureCurrent();
        return value;
      } catch (_) {
        binding.ensureCurrent();
        rethrow;
      }
    });
    _sdkQueue = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  @override
  Future<bool> isAvailable() => _runWithSession((binding, userId) async {
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final available = await _sdk.canMakePayments();
        binding.ensureCurrent();
        return available;
      });

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds) =>
      _runWithSession((binding, userId) async {
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final products = await _sdk.getProducts(productIds.toList());
        binding.ensureCurrent();

        final matchCounts = {
          for (final id in productIds)
            id: products
                .where((product) =>
                    _matchesSubscriptionProductId(product.identifier, id))
                .length,
        };
        return [
          for (final product in products)
            // Several store products for one requested id (for example two
            // base plans) are ambiguous: none of them is quoted, so none can
            // be bought, matching the purchase lookup that refuses them.
            if (!productIds.any((id) =>
                (matchCounts[id] ?? 0) > 1 &&
                _matchesSubscriptionProductId(product.identifier, id)))
              _subscriptionProductInfo(product, productIds),
        ];
      });

  static StoreProductInfo _subscriptionProductInfo(
    purchases.StoreProduct product,
    Set<String> requestedIds,
  ) {
    String? text(String? value) =>
        value == null || value.trim().isEmpty ? null : value;
    final identifier = product.identifier;
    final baseId = _baseSubscriptionProductId(identifier);
    return StoreProductInfo(
      // Google Play reports `<subscription_id>:<base_plan_id>`; callers look a
      // quote up by the configured subscription id they asked for.
      id: !requestedIds.contains(identifier) && requestedIds.contains(baseId)
          ? baseId
          : identifier,
      title: product.title,
      description: product.description,
      price: product.priceString,
      amount: product.price.isFinite && product.price >= 0 ? product.price : null,
      currencyCode: text(product.currencyCode),
      subscriptionPeriod: text(product.subscriptionPeriod),
      pricePerMonth: text(product.pricePerMonthString),
    );
  }

  @override
  Future<void> buySubscription(String productId) =>
      _runWithSession((binding, userId) async {
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final product = await _loadProduct(productId, binding);
        binding.ensureCurrent();

        try {
          await _sdk.purchase(product);
          binding.ensureCurrent();
        } on PlatformException catch (error) {
          binding.ensureCurrent();
          throw _revenueCatCustomerError(error);
        }
      });

  @override
  Future<void> buyBusinessSubscription(String productId,
          {String? expectedOldProductId}) =>
      _purchaseSubscriptionChange(
        productId,
        expectedCurrentProductIds:
            expectedOldProductId == null ? null : {expectedOldProductId},
        timingFor: (_) => SubscriptionChangeTiming.immediate,
        reconciliation: const StoreBusinessPurchaseReconciliationException(),
      );

  @override
  Future<SubscriptionChangeTiming> purchaseSubscriptionChange(
    String productId, {
    required Set<String>? expectedCurrentProductIds,
    required SubscriptionChangeTiming Function(String currentBaseProductId)
        timingFor,
  }) =>
      _purchaseSubscriptionChange(
        productId,
        expectedCurrentProductIds: expectedCurrentProductIds,
        timingFor: timingFor,
        reconciliation: const StoreBusinessPurchaseReconciliationException(
            _planChangeReconciliationMessage),
      );

  @override
  Future<String?> loadActiveSubscriptionProductId(
          Set<String> knownProductIds) =>
      _runWithSession((binding, userId) async {
        const reconciliation = StoreBusinessPurchaseReconciliationException(
            _planChangeReconciliationMessage);
        final sdk = _sdk;
        final store = _currentSubscriptionStore;
        if (sdk is! RevenueCatBusinessPurchasesSdk || store == null) {
          throw reconciliation;
        }
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final customer = await _mapStoreErrors(binding,
            (sdk as RevenueCatBusinessPurchasesSdk).loadCustomerInfoForBusinessPurchase);
        final current = _activeStoreSubscription(customer, store, reconciliation);
        if (current == null) return null;
        if (knownProductIds.contains(current.baseId)) return current.baseId;
        if (knownProductIds.contains(current.fullId)) return current.fullId;
        throw reconciliation;
      });

  @override
  Future<String?> loadActiveExtraAccountSetsProductId() =>
      _runWithSession((binding, userId) async {
        const reconciliation = StoreExtraAccountSetsReconciliationException();
        final sdk = _sdk;
        final store = _currentSubscriptionStore;
        if (sdk is! RevenueCatBusinessPurchasesSdk || store == null) {
          throw reconciliation;
        }
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final customer = await _mapStoreErrors(binding,
            (sdk as RevenueCatBusinessPurchasesSdk).loadCustomerInfoForBusinessPurchase);
        return _activeStoreSubscription(customer, store, reconciliation,
                extraAccountSets: true)
            ?.baseId;
      });

  @override
  Future<SubscriptionChangeTiming> purchaseExtraAccountSets(
    String productId, {
    required String? expectedCurrentProductId,
  }) {
    const reconciliation = StoreExtraAccountSetsReconciliationException();
    final target = extraAccountSetsBoughtSetsOf(productId);
    if (target == null || productId != extraAccountSetsProductIdFor(target)) {
      return Future.error(reconciliation);
    }
    if (expectedCurrentProductId != null &&
        extraAccountSetsBoughtSetsOf(expectedCurrentProductId) == null) {
      return Future.error(reconciliation);
    }
    return _purchaseSubscriptionChange(
      productId,
      expectedCurrentProductIds:
          expectedCurrentProductId == null ? null : {expectedCurrentProductId},
      // More sets apply now with a prorated charge; fewer wait for renewal.
      timingFor: (currentBaseProductId) {
        final current = extraAccountSetsBoughtSetsOf(currentBaseProductId);
        if (current == null) throw reconciliation;
        return target > current
            ? SubscriptionChangeTiming.immediate
            : SubscriptionChangeTiming.nextRenewal;
      },
      reconciliation: reconciliation,
      extraAccountSets: true,
    );
  }

  /// [extraAccountSets] picks the subscription group: the plans (default)
  /// or the extra account sets add-on. Each change only ever looks at, and
  /// replaces, a product of its own group.
  Future<SubscriptionChangeTiming> _purchaseSubscriptionChange(
    String productId, {
    required Set<String>? expectedCurrentProductIds,
    required SubscriptionChangeTiming Function(String currentBaseProductId)
        timingFor,
    required StoreSubscriptionException reconciliation,
    bool extraAccountSets = false,
  }) =>
      _runWithSession((binding, userId) async {
        final sdk = _sdk;
        final store = _currentSubscriptionStore;
        if (sdk is! RevenueCatBusinessPurchasesSdk || store == null) {
          throw reconciliation;
        }
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final changeSdk = sdk as RevenueCatBusinessPurchasesSdk;
        final customer = await _mapStoreErrors(
            binding, changeSdk.loadCustomerInfoForBusinessPurchase);
        final current = _activeStoreSubscription(customer, store, reconciliation,
            extraAccountSets: extraAccountSets);
        String? oldProductIdentifier;
        var timing = SubscriptionChangeTiming.immediate;
        if (expectedCurrentProductIds == null) {
          // A fresh purchase while the store still bills a subscription would
          // start a second, parallel subscription.
          if (current != null) throw reconciliation;
        } else {
          if (current == null ||
              expectedCurrentProductIds.isEmpty ||
              expectedCurrentProductIds
                  .any((id) => id.trim().isEmpty || id != id.trim()) ||
              (!expectedCurrentProductIds.contains(current.baseId) &&
                  !expectedCurrentProductIds.contains(current.fullId))) {
            throw reconciliation;
          }
          if (current.baseId == productId || current.fullId == productId) {
            throw const StoreSubscriptionAlreadyCurrentException();
          }
          timing = timingFor(current.baseId);
          oldProductIdentifier = current.fullId;
        }
        final products = await _mapStoreErrors(
            binding, () => sdk.getProducts([productId]));
        final matching = products
            .where((product) =>
                _matchesSubscriptionProductId(product.identifier, productId))
            .toList();
        if (matching.length != 1 || matching.single.priceString.trim().isEmpty) {
          throw reconciliation;
        }
        // originalAppUserId can be a legitimate historical/anonymous alias. The
        // current native identity, re-read after the fresh snapshot, owns this call.
        final currentUserId = await sdk.appUserId;
        binding.ensureCurrent();
        if (currentUserId != userId) throw reconciliation;
        // Android replaces the exact old product (with its base plan): a higher
        // plan now with a prorated charge, anything else when the paid period
        // ends. iOS requires all paid products in one App Store subscription
        // group, which applies the same timing to a plain purchase.
        final changeInfo = store == purchases.Store.playStore &&
                oldProductIdentifier != null
            ? purchases.StoreProductChangeInfo(oldProductIdentifier,
                replacementMode: timing == SubscriptionChangeTiming.immediate
                    ? purchases.StoreReplacementMode.chargeProratedPrice
                    : purchases.StoreReplacementMode.deferred)
            : null;
        // A failed change must never be retried as an independent purchase.
        await _mapStoreErrors(
            binding,
            () => changeSdk.purchaseBusiness(matching.single,
                productChangeInfo: changeInfo));
        return timing;
      });

  static purchases.Store? get _currentSubscriptionStore {
    if (kIsWeb) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => purchases.Store.playStore,
      TargetPlatform.iOS => purchases.Store.appStore,
      _ => null,
    };
  }

  /// Keeps provider descriptions out of the billing UI.
  Future<T> _mapStoreErrors<T>(
    AuthSessionBinding binding,
    Future<T> Function() call,
  ) async {
    try {
      final value = await call();
      binding.ensureCurrent();
      return value;
    } on PlatformException catch (error) {
      binding.ensureCurrent();
      throw _revenueCatCustomerError(error);
    }
  }

  /// Whether an entitlement from [store] counts as bought in [currentStore]
  /// (the device store): the same store, or the RevenueCat Test Store when
  /// [acceptTestStoreSubscriptions] is on.
  bool _isInCurrentStore(purchases.Store store, purchases.Store currentStore) =>
      store == currentStore ||
      (acceptTestStoreSubscriptions && store == purchases.Store.testStore);

  /// Whether the member bought [entitlement] themselves. Real stores report
  /// a purchased ownership; the RevenueCat Test Store reports none (the SDK
  /// maps it to unknown), so only an accepted Test Store entitlement may
  /// carry an unknown ownership. Family sharing is never an own purchase.
  bool _isOwnPurchase(purchases.EntitlementInfo entitlement) =>
      entitlement.ownershipType == purchases.OwnershipType.purchased ||
      (acceptTestStoreSubscriptions &&
          entitlement.store == purchases.Store.testStore &&
          entitlement.ownershipType == purchases.OwnershipType.unknown);

  /// The single active purchased subscription in [currentStore], or null when
  /// the customer has neither an active subscription nor an active
  /// entitlement. Anything ambiguous throws [reconciliation], including
  /// entitlements from more than one store.
  ///
  /// Only one subscription group is read: the plans by default, or the extra
  /// account sets add-on with [extraAccountSets]. The other group's
  /// entitlements and products are left out, so an active extra-sets
  /// subscription never blocks a plan change and the other way round. Two
  /// active extra-sets products throw [StoreExtraAccountSetsMultipleException].
  ({String baseId, String fullId})? _activeStoreSubscription(
    purchases.CustomerInfo customer,
    purchases.Store currentStore,
    StoreSubscriptionException reconciliation, {
    bool extraAccountSets = false,
  }) {
    bool inGroup(MapEntry<String, purchases.EntitlementInfo> entry) =>
        _isExtraAccountSetsEntitlement(entry.key, entry.value) ==
        extraAccountSets;
    final active = Map.fromEntries(
        customer.entitlements.active.entries.where(inGroup));
    final all =
        Map.fromEntries(customer.entitlements.all.entries.where(inGroup));
    final flaggedActiveIds = all.entries.where((entry) => entry.value.isActive)
        .map((entry) => entry.key).toSet();
    if (flaggedActiveIds.length != active.length ||
        !flaggedActiveIds.containsAll(active.keys) ||
        active.entries.any((entry) => !entry.value.isActive ||
            entry.value != all[entry.key])) {
      throw reconciliation;
    }
    final subscriptions = customer.activeSubscriptions
        .where((id) =>
            (extraAccountSetsBoughtSetsOf(id) != null) == extraAccountSets)
        .toList();
    if (extraAccountSets &&
        subscriptions.map(_baseSubscriptionProductId).toSet().length > 1) {
      throw const StoreExtraAccountSetsMultipleException();
    }
    if (subscriptions.isEmpty && active.isEmpty) return null;
    if (subscriptions.length != 1 || active.isEmpty) throw reconciliation;
    if (active.values.map((entitlement) => entitlement.store).toSet().length !=
        1) {
      throw reconciliation;
    }
    final identifiers = <({String baseId, String fullId})>{};
    for (final entitlement in active.values) {
      final oldId = entitlement.productIdentifier;
      final basePlan = entitlement.productPlanIdentifier;
      if (oldId.trim().isEmpty || oldId != oldId.trim() ||
          (basePlan != null && (basePlan.trim().isEmpty || basePlan != basePlan.trim())) ||
          !_isInCurrentStore(entitlement.store, currentStore) ||
          !_isOwnPurchase(entitlement)) {
        throw reconciliation;
      }
      final separator = oldId.indexOf(':');
      final baseId = separator == -1 ? oldId : oldId.substring(0, separator);
      if (separator != -1 && (currentStore != purchases.Store.playStore ||
          separator == 0 || separator == oldId.length - 1 ||
          oldId.indexOf(':', separator + 1) != -1 ||
          (basePlan != null && oldId.substring(separator + 1) != basePlan))) {
        throw reconciliation;
      }
      final fullId = separator != -1 || basePlan == null ? oldId : '$oldId:$basePlan';
      if (subscriptions.single != baseId && subscriptions.single != fullId) {
        throw reconciliation;
      }
      identifiers.add((baseId: baseId, fullId: fullId));
    }
    if (identifiers.length != 1) throw reconciliation;
    return identifiers.single;
  }

  RevenueCatConsumablePurchasesSdk get _consumableSdk {
    final sdk = _sdk;
    if (sdk is RevenueCatConsumablePurchasesSdk) return sdk as RevenueCatConsumablePurchasesSdk;
    throw const StoreSubscriptionException('ร้านค้ายังไม่รองรับแพ็กเติมในรุ่นนี้');
  }

  void _ensureAddonPlatformSupported() {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) {
      throw const StoreAddonPurchaseNotStartedException('แพ็กเติมนี้รองรับบน Android และ iPhone เท่านั้น');
    }
  }

  @override
  Future<List<StoreProductInfo>> queryAddonProducts(Set<String> productIds) =>
      _runWithSession((binding, userId) async {
        _ensureAddonPlatformSupported();
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final products = await _consumableSdk.getNonSubscriptionProducts(productIds.toList());
        binding.ensureCurrent();
        return products.map((product) => StoreProductInfo(id: product.identifier,
          title: product.title, description: product.description, price: product.priceString)).toList();
      });

  @override
  Future<StoreAddonTransaction> buyAddon(String productId) => _buyAddon(productId);

  @override
  Future<StoreAddonTransaction> buyAddonWithSnapshot(String productId,
    Future<void> Function(Set<String>) persistBeforeDispatch) =>
      _buyAddon(productId, persistBeforeDispatch: persistBeforeDispatch);

  Future<StoreAddonTransaction> _buyAddon(String productId,
    {Future<void> Function(Set<String>)? persistBeforeDispatch}) =>
      _runWithSession((binding, userId) async {
        _ensureAddonPlatformSupported();
        late final purchases.StoreProduct product;
        try {
          await _ensureConfigured(binding, userId);
          binding.ensureCurrent();
          final products = await _consumableSdk.getNonSubscriptionProducts([productId]);
          binding.ensureCurrent();
          final matching = products.where((item) => item.identifier == productId).firstOrNull;
          if (matching == null) throw const StoreAddonPurchaseNotStartedException();
          product = matching;
          final previousTransactions = await _consumableSdk.getAddonTransactions();
          binding.ensureCurrent();
          final baseline = previousTransactions.map((item) => item.transactionId).toSet();
          await persistBeforeDispatch?.call(baseline);
          binding.ensureCurrent();
          _pendingAddonBinding = binding;
          _pendingAddonProduct = productId;
          _addonTransactionsBeforePurchase = baseline;
        } on AuthSessionChangedException {
          rethrow;
        } catch (_) {
          binding.ensureCurrent();
          throw const StoreAddonPurchaseNotStartedException();
        }
        try {
          final transaction = await _consumableSdk.purchaseConsumable(product);
          binding.ensureCurrent();
          _clearPendingAddon();
          return transaction;
        } on PlatformException catch (error) {
          binding.ensureCurrent();
          if (int.tryParse(error.code) == purchases.PurchasesErrorCode.purchaseCancelledError.index) {
            _clearPendingAddon();
            throw const StoreAddonPurchaseCancelledException();
          }
          throw const StoreAddonStorePendingException();
        } on AuthSessionChangedException {
          rethrow;
        } catch (_) {
          binding.ensureCurrent();
          throw const StoreAddonStorePendingException();
        }
      });

  @override
  Future<StoreAddonTransaction?> recoverAddonPurchase(String productId, Set<String> baselineTransactionIds) =>
      _runWithSession((binding, userId) async {
        _ensureAddonPlatformSupported();
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final transactions = await _consumableSdk.getAddonTransactions();
        binding.ensureCurrent();
        final candidates = transactions.where((item) => item.productId == productId &&
          item.transactionId.trim().isNotEmpty && !baselineTransactionIds.contains(item.transactionId)).toList();
        return candidates.length == 1 ? candidates.single : null;
      });

  void _clearPendingAddon() {
    _pendingAddonBinding = null;
    _pendingAddonProduct = null;
    _addonTransactionsBeforePurchase = null;
  }

  @override
  Future<StoreAddonTransaction?> reconcilePendingAddonPurchase() =>
      _runWithSession((binding, userId) async {
        _ensureAddonPlatformSupported();
        final originalBinding = _pendingAddonBinding;
        final originalTransactions = _addonTransactionsBeforePurchase;
        final productId = _pendingAddonProduct;
        if (originalBinding == null || originalTransactions == null || productId == null) return null;
        originalBinding.ensureCurrent();
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();
        final transactions = await _consumableSdk.getAddonTransactions();
        binding.ensureCurrent();
        originalBinding.ensureCurrent();
        final candidates = transactions.where((item) => item.productId == productId &&
          item.transactionId.trim().isNotEmpty && !originalTransactions.contains(item.transactionId)).toList();
        if (candidates.length != 1) return null;
        _clearPendingAddon();
        return candidates.single;
      });

  @override
  Future<void> restorePurchases() => _runWithSession((binding, userId) async {
        await _ensureConfigured(binding, userId);
        binding.ensureCurrent();

        try {
          await _sdk.restorePurchases();
          binding.ensureCurrent();
        } on PlatformException catch (error) {
          binding.ensureCurrent();
          throw _revenueCatCustomerError(error);
        }
      });

  Future<purchases.StoreProduct> _loadProduct(
    String productId,
    AuthSessionBinding binding,
  ) async {
    binding.ensureCurrent();
    final products = await _sdk.getProducts([productId]);
    binding.ensureCurrent();
    final matchingProducts = products
        .where((product) =>
            _matchesSubscriptionProductId(product.identifier, productId))
        .toList();

    if (matchingProducts.isEmpty) {
      throw const StoreSubscriptionException(
        'แพ็กเกจนี้ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง',
      );
    }
    if (matchingProducts.length > 1) {
      // Never guess which base plan to charge.
      throw _billingConfigurationError('subscription_product_ambiguous');
    }

    return matchingProducts.single;
  }

  Future<void> _ensureConfigured(
    AuthSessionBinding binding,
    String appUserId,
  ) async {
    binding.ensureCurrent();
    final selectedApiKey = _apiKeyForCurrentPlatform();

    if (selectedApiKey.isEmpty) {
      throw _billingConfigurationError('revenuecat_sdk_key_missing');
    }

    // Retain the injection seam as a consistency check, never as a source of a
    // later account's UID. Identity comes from the session captured at admission.
    final provider = appUserIdProvider;
    if (provider != null) {
      final providedUserId = await provider();
      binding.ensureCurrent();
      if (providedUserId != appUserId) {
        throw const StoreSubscriptionException(
          'บัญชีที่เข้าสู่ระบบเปลี่ยนไปแล้ว กรุณาเปิดหน้าแพ็กเกจอีกครั้ง',
        );
      }
    }

    final isConfigured = await _sdk.isConfigured;
    binding.ensureCurrent();
    if (!isConfigured) {
      if (!kReleaseMode) {
        await _sdk.setDebugLogLevel();
        binding.ensureCurrent();
      }

      await _sdk.configure(selectedApiKey, appUserId);
      binding.ensureCurrent();
      return;
    }

    final currentAppUserId = await _sdk.appUserId;
    binding.ensureCurrent();

    if (currentAppUserId != appUserId) {
      await _sdk.logIn(appUserId);
      binding.ensureCurrent();
    }
  }

  String _apiKeyForCurrentPlatform() => apiKeyForPlatform(
        defaultTargetPlatform,
        apiKey: apiKey,
        androidApiKey: androidApiKey,
        iosApiKey: iosApiKey,
      );

  /// The SDK key [platform] configures RevenueCat with: its own key when set,
  /// otherwise the shared [apiKey].
  static String apiKeyForPlatform(
    TargetPlatform platform, {
    required String apiKey,
    required String androidApiKey,
    required String iosApiKey,
  }) {
    final platformKey = switch (platform) {
      TargetPlatform.android => androidApiKey,
      TargetPlatform.iOS => iosApiKey,
      TargetPlatform.fuchsia ||
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows =>
        '',
    };
    final selected = platformKey.trim();

    if (selected.isNotEmpty) {
      return selected;
    }

    return apiKey.trim();
  }
}

class InAppPurchaseStoreBillingGateway
    implements StoreBillingGateway, PendingNativePurchaseReconciler {
  InAppPurchaseStoreBillingGateway({
    InAppPurchase? store,
    this.purchaseTimeout = const Duration(minutes: 2),
    this.acknowledgementTimeout = const Duration(seconds: 5),
  }) : _store = store ?? InAppPurchase.instance;

  final InAppPurchase _store;

  /// Kept for source compatibility. The service owns UI deadlines; this gateway
  /// must keep listening while the native store still has an unknown result.
  final Duration purchaseTimeout;
  final Duration acknowledgementTimeout;
  Future<StorePurchasePayload>? _activeOperation;
  String? _activeProductId;
  Set<PurchaseStatus>? _activeStatuses;
  Future<void>? _reconciliationFuture;
  final Map<String, PurchaseDetails> _pendingAcknowledgements = {};
  final Map<String, Future<void>> _acknowledgementOperations = {};
  @override
  bool get hasPendingAcknowledgement => _pendingAcknowledgements.isNotEmpty;

  @override
  Future<bool> isAvailable() => _store.isAvailable();

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds) async {
    final response = await _store.queryProductDetails(productIds);

    if (response.error != null) {
      throw const StoreSubscriptionException('ร้านค้าแอปมีปัญหาชั่วคราว กรุณาลองใหม่ภายหลัง');
    }

    return response.productDetails
        .map(
          (product) => StoreProductInfo(
            id: product.id,
            title: product.title,
            description: product.description,
            price: product.price,
          ),
        )
        .toList();
  }

  @override
  Future<StorePurchasePayload> buySubscription(String productId) async {
    if (_activeOperation != null || _pendingAcknowledgements.isNotEmpty) {
      throw const StoreSubscriptionStorePendingException();
    }
    return _retainPurchaseFlow(
      productId: productId,
      startFlow: () async {
        final product = await _loadProduct(productId);
        late final bool started;
        try {
          started = await _store.buyNonConsumable(
            purchaseParam: PurchaseParam(productDetails: product),
          );
        } catch (_) {
          // The request may have reached the store. Its purchase stream or a
          // later reconciliation must determine the outcome before buying again.
          return;
        }

        if (!started) {
          throw const StoreSubscriptionException(
            'ยังเริ่มชำระเงินไม่ได้ กรุณาลองใหม่',
          );
        }
      },
      acceptedStatuses: const {PurchaseStatus.purchased},
    );
  }

  @override
  Future<StorePurchasePayload> restoreSubscription(String productId) async {
    final active = _activeOperation;
    if (active != null) {
      if (_activeProductId != productId) {
        throw const StoreSubscriptionStorePendingException();
      }
      unawaited(reconcilePendingPurchase().catchError((_) {}));
      return active;
    }
    return _retainPurchaseFlow(
      productId: productId,
      startFlow: () async {
        await _retryAcknowledgements();
        try {
          await _store.restorePurchases();
        } catch (_) {
          // A transport error does not prove that the store has no transaction.
        }
      },
      acceptedStatuses: const {
        PurchaseStatus.purchased,
        PurchaseStatus.restored,
      },
    );
  }

  Future<StorePurchasePayload> _retainPurchaseFlow({
    required String productId,
    required Future<void> Function() startFlow,
    required Set<PurchaseStatus> acceptedStatuses,
  }) {
    final statuses = Set<PurchaseStatus>.of(acceptedStatuses);
    _activeProductId = productId;
    _activeStatuses = statuses;
    late final Future<StorePurchasePayload> operation;
    operation = _runPurchaseFlow(
      productId: productId,
      startFlow: startFlow,
      acceptedStatuses: statuses,
    ).whenComplete(() {
      if (identical(_activeOperation, operation)) {
        _activeOperation = null;
        _activeProductId = null;
        _activeStatuses = null;
      }
    });
    _activeOperation = operation;
    return operation;
  }

  @override
  Future<void> reconcilePendingPurchase() {
    final running = _reconciliationFuture;
    if (running != null) return running;
    _activeStatuses?.add(PurchaseStatus.restored);
    late final Future<void> operation;
    operation = (() async {
      await _retryAcknowledgements();
      await _store.restorePurchases();
    })()
        .whenComplete(() {
      if (identical(_reconciliationFuture, operation)) {
        _reconciliationFuture = null;
      }
    });
    _reconciliationFuture = operation;
    return operation;
  }

  String _receiptKey(PurchaseDetails purchase) =>
      '${purchase.productID}:${purchase.purchaseID ?? purchase.verificationData.serverVerificationData}';

  Future<void> _acknowledge(PurchaseDetails purchase) {
    final key = _receiptKey(purchase);
    final running = _acknowledgementOperations[key];
    if (running != null) return running;
    _pendingAcknowledgements[key] = purchase;
    late final Future<void> operation;
    operation = Future<void>.sync(() => _store.completePurchase(purchase))
        .then<void>((_) {
      _pendingAcknowledgements.remove(key);
    }).whenComplete(() {
      if (identical(_acknowledgementOperations[key], operation)) {
        _acknowledgementOperations.remove(key);
      }
    });
    _acknowledgementOperations[key] = operation;
    return operation;
  }

  Future<void> _retryAcknowledgements() async {
    for (final purchase in _pendingAcknowledgements.values.toList()) {
      try {
        await _acknowledge(purchase);
      } catch (_) {
        // Keep this known receipt for another explicit reconciliation attempt.
      }
    }
  }

  Future<ProductDetails> _loadProduct(String productId) async {
    final response = await _store.queryProductDetails({productId});

    if (response.error != null) {
      throw const StoreSubscriptionException('ร้านค้าแอปมีปัญหาชั่วคราว กรุณาลองใหม่ภายหลัง');
    }

    if (response.productDetails.isEmpty) {
      throw const StoreSubscriptionException(
        'แพ็กเกจนี้ยังไม่พร้อมให้ซื้อ กรุณาลองใหม่ภายหลัง',
      );
    }

    return response.productDetails.first;
  }

  Future<StorePurchasePayload> _runPurchaseFlow({
    required String productId,
    required Future<void> Function() startFlow,
    required Set<PurchaseStatus> acceptedStatuses,
  }) async {
    final completer = Completer<StorePurchasePayload>();
    var isHandlingTerminal = false;
    late final StreamSubscription<List<PurchaseDetails>> subscription;

    subscription = _store.purchaseStream.listen(
      (purchases) async {
        for (final purchase in purchases) {
          if (purchase.productID != productId ||
              completer.isCompleted ||
              isHandlingTerminal) {
            continue;
          }

          if (acceptedStatuses.contains(purchase.status)) {
            isHandlingTerminal = true;
            try {
              if (purchase.pendingCompletePurchase) {
                try {
                  await _acknowledge(purchase).timeout(acknowledgementTimeout);
                } catch (_) {
                  // A purchased/restored receipt is still available to verify.
                  // Keep its acknowledgement queued and never start a second buy.
                }
              }

              completer.complete(_payloadFromPurchase(purchase));
            } catch (_) {
              if (!completer.isCompleted) {
                completer.completeError(
                  const StoreSubscriptionException(
                    'ดำเนินการซื้อไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
                  ),
                );
              }
            }
            continue;
          }

          if (purchase.status == PurchaseStatus.error) {
            completer.completeError(
              const StoreSubscriptionException(
                'ดำเนินการซื้อไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
              ),
            );
            continue;
          }

          if (purchase.status == PurchaseStatus.canceled) {
            completer.completeError(
              const StoreSubscriptionPurchaseCancelledException(),
            );
          }
        }
      },
      onError: (Object error) {
        // Transport failure is an unknown result, not store cancellation.
        // Keep the listener and original future for a late event or restore.
      },
    );

    try {
      unawaited(startFlow().then<void>((_) {},
          onError: (Object error, StackTrace stack) {
        if (!completer.isCompleted && !isHandlingTerminal) {
          completer.completeError(error, stack);
        }
      }));
      return await completer.future;
    } finally {
      await subscription.cancel();
    }
  }

  StorePurchasePayload _payloadFromPurchase(PurchaseDetails purchase) {
    final platform = _currentStorePlatform();
    final serverVerificationData =
        purchase.verificationData.serverVerificationData;

    if (platform == 'ANDROID') {
      return StorePurchasePayload.android(
        productId: purchase.productID,
        purchaseToken: serverVerificationData,
      );
    }

    return StorePurchasePayload.ios(
      productId: purchase.productID,
      transactionId: purchase.purchaseID ?? serverVerificationData,
    );
  }

  String _currentStorePlatform() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'ANDROID';
      case TargetPlatform.iOS:
        return 'IOS';
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        throw const StoreSubscriptionException(
          'ซื้อแพ็กเกจได้บน Android และ iPhone เท่านั้น',
        );
    }
  }
}

class _UnavailableStoreBillingGateway implements StoreBillingGateway {
  const _UnavailableStoreBillingGateway();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<List<StoreProductInfo>> queryProducts(Set<String> productIds) async =>
      const [];

  @override
  Future<StorePurchasePayload> buySubscription(String productId) async {
    throw const StoreSubscriptionException(
      'อุปกรณ์นี้ยังซื้อผ่านร้านค้าแอปไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป',
    );
  }

  @override
  Future<StorePurchasePayload> restoreSubscription(String productId) async {
    throw const StoreSubscriptionException(
      'อุปกรณ์นี้ยังซื้อผ่านร้านค้าแอปไม่ได้ กรุณาตรวจสอบการตั้งค่าร้านค้าแอป',
    );
  }
}
