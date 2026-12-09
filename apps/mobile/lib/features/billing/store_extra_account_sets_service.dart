import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/auth/auth_session.dart';
import '../../core/config/app_config.dart';
import '../../core/network/postdee_api_client.dart';
import 'store_subscription_service.dart';

typedef ExtraAccountSetsLoader = Future<ExtraAccountSetsStatus> Function();
typedef ExtraAccountSetsWait = Future<void> Function(Duration duration);

Future<void> _defaultWait(Duration duration) => Future<void>.delayed(duration);

/// Purchase readiness for extra account sets, naming the product so a
/// paused sale is refused before the store takes any payment.
Future<void> prepareExtraAccountSetsPurchase(PostDeeApiClient api) =>
    api.prepareSubscriptionPurchase(plan: PlanSalesProduct.extraAccountSets);

/// Why buying extra account sets stopped. The sheet turns each into the
/// member's language; store messages keep their own billing copy.
enum ExtraAccountSetsFailure {
  /// The member cannot buy this quantity now: selling is off, the plan
  /// cannot buy extra sets (Basic, a trial alone, or Starter's
  /// `PLAN_LIMIT`), or the option is no longer on sale. The sheet then
  /// reads the status again and says why.
  notAvailable,

  /// The member already pays for this quantity.
  alreadyCurrent,

  /// This device or app build cannot buy from the store.
  storeUnavailable,

  /// The store gave no price for the option.
  priceMissing,

  /// The store and PostDee disagree about the member's extra sets; check
  /// again before buying.
  storeMismatch,

  /// More than one extra sets subscription is active in the store.
  multipleInStore,

  /// Another purchase on this screen has not finished starting yet.
  busy,

  /// The store took the purchase, or may still take it, but PostDee has not
  /// confirmed it yet. Check again; never buy again.
  confirmationPending,

  /// The server does not sell extra sets yet.
  notConfigured,

  /// The account is being deleted.
  accountDeletion,

  /// An owner paused new extra set sales; nothing was charged.
  salesClosed,
}

class StoreExtraAccountSetsException implements Exception {
  const StoreExtraAccountSetsException(this.failure);

  final ExtraAccountSetsFailure failure;

  @override
  String toString() => 'StoreExtraAccountSetsException(${failure.name})';
}

/// The server's answer plus the store's price for each quantity on sale.
class ExtraAccountSetsOffer {
  const ExtraAccountSetsOffer({
    required this.status,
    this.quotes = const {},
    this.storeAvailable = false,
  });

  final ExtraAccountSetsStatus status;

  /// Store quotes by product id, only those with a price.
  final Map<String, StoreProductInfo> quotes;

  /// Whether the store answered. False when the device cannot buy or the
  /// price request failed; every option is then disabled.
  final bool storeAvailable;

  /// The store's own price text for [product], or null when it has none.
  String? priceFor(ExtraAccountSetsProduct product) {
    final price = quotes[product.productId]?.price;
    return price == null || price.trim().isEmpty ? null : price;
  }
}

/// A purchase PostDee confirmed, or a lower quantity the store scheduled.
class ExtraAccountSetsPurchaseResult {
  const ExtraAccountSetsPurchaseResult({
    required this.status,
    required this.boughtSets,
    required this.timing,
  });

  final ExtraAccountSetsStatus status;

  /// The bought quantity that was chosen.
  final int boughtSets;

  /// [SubscriptionChangeTiming.immediate] when the sets count now;
  /// [SubscriptionChangeTiming.nextRenewal] for a lower quantity that starts
  /// when the paid period ends.
  final SubscriptionChangeTiming timing;
}

class _PendingExtraSets {
  const _PendingExtraSets({
    required this.productId,
    required this.boughtSets,
    this.timing,
  });

  final String productId;
  final int boughtSets;

  /// Null while the store result is unknown.
  final SubscriptionChangeTiming? timing;

  _PendingExtraSets withTiming(SubscriptionChangeTiming timing) =>
      _PendingExtraSets(
          productId: productId, boughtSets: boughtSets, timing: timing);
}

class _StoreWaitExpired implements Exception {
  const _StoreWaitExpired();
}

/// Owns one account's unfinished extra sets purchase across sheet visits.
class StoreExtraAccountSetsSessionCache {
  StoreExtraAccountSetsSessionCache({
    PostDeeAuthSessionStore? sessionStore,
    StoreExtraAccountSetsService Function()? createService,
  })  : _sessionStore = sessionStore ?? PostDeeAuthSessionStore.instance,
        _createService = createService ??
            (() => StoreExtraAccountSetsService(sessionStore: sessionStore)) {
    _sessionStore.addListener(_sessionChanged);
  }

  static final instance = StoreExtraAccountSetsSessionCache();
  final PostDeeAuthSessionStore _sessionStore;
  final StoreExtraAccountSetsService Function() _createService;
  StoreExtraAccountSetsService? _service;

  StoreExtraAccountSetsService get service {
    _sessionChanged();
    return _service ??= _createService();
  }

  void _sessionChanged() {
    if (!(_service?.isCurrent ?? true)) _service = null;
  }

  void dispose() {
    _sessionStore.removeListener(_sessionChanged);
    _service = null;
  }
}

/// Buys, raises or lowers the member's extra account sets through the store,
/// then waits until PostDee counts them.
///
/// The server decides what is on sale and what counts; the store decides
/// the price and owns the payment. After the store takes a purchase every
/// failure keeps it as unfinished ([ExtraAccountSetsFailure.confirmationPending]),
/// and a new purchase is refused until a check confirms it, so the member is
/// never charged twice by this screen.
class StoreExtraAccountSetsService {
  StoreExtraAccountSetsService({
    PostDeeAuthSessionStore? sessionStore,
    RevenueCatBillingGateway? gateway,
    bool billingEnabled = AppConfig.enableRevenueCatBilling,
    ExtraAccountSetsLoader? loadStatus,
    ExtraAccountSetsLoader? refreshStatus,
    Future<void> Function()? preparePurchase,
    ExtraAccountSetsWait? wait,
    bool? supportsPlatform,
    this.confirmationAttempts = 10,
    this.confirmationInterval = const Duration(seconds: 2),
    this.confirmationTimeout = const Duration(seconds: 30),
    this.requestTimeout = const Duration(seconds: 20),
    this.productQueryTimeout = const Duration(seconds: 10),
    this.storeOperationTimeout = const Duration(minutes: 2),
  })  : assert(confirmationAttempts > 0),
        _binding =
            (sessionStore ?? PostDeeAuthSessionStore.instance).captureSession(),
        _gateway = billingEnabled
            ? gateway ??
                createRevenueCatBillingGatewayFromConfig(
                    sessionStore: sessionStore)
            : null,
        _loadStatus = loadStatus,
        _refreshStatus = refreshStatus,
        _preparePurchase = preparePurchase,
        _wait = wait ?? _defaultWait,
        _supportsPlatform = supportsPlatform ??
            (!kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.android ||
                    defaultTargetPlatform == TargetPlatform.iOS));

  final AuthSessionBinding _binding;
  final RevenueCatBillingGateway? _gateway;
  final ExtraAccountSetsLoader? _loadStatus;
  final ExtraAccountSetsLoader? _refreshStatus;
  final Future<void> Function()? _preparePurchase;
  final ExtraAccountSetsWait _wait;
  final bool _supportsPlatform;
  final int confirmationAttempts;
  final Duration confirmationInterval;
  final Duration confirmationTimeout;
  final Duration requestTimeout;
  final Duration productQueryTimeout;
  final Duration storeOperationTimeout;

  Future<ExtraAccountSetsPurchaseResult>? _starting;
  Future<SubscriptionChangeTiming>? _storeOperation;
  _PendingExtraSets? _pending;
  Future<ExtraAccountSetsPurchaseResult>? _confirming;

  bool get isCurrent => _binding.isCurrent;

  /// Whether this build can buy extra sets on this device at all.
  bool get supportsPurchases => _supportsPlatform && _extraSetsGateway != null;

  /// A purchase the store took (or may still take) that PostDee has not
  /// confirmed. While true, [purchase] is refused; use
  /// [retryPendingConfirmation].
  bool get hasPendingPurchase =>
      isCurrent && (_storeOperation != null || _pending != null);

  /// The quantity of the unfinished purchase, if any.
  int? get pendingBoughtSets => isCurrent ? _pending?.boughtSets : null;

  RevenueCatExtraAccountSetsGateway? get _extraSetsGateway =>
      switch (_gateway) {
        final RevenueCatExtraAccountSetsGateway gateway => gateway,
        _ => null,
      };

  PostDeeApiClient get _api => PostDeeApiClient(sessionBinding: _binding);

  /// The server's answer, as is.
  Future<ExtraAccountSetsStatus> loadStatus() async {
    _binding.ensureCurrent();
    return _readStatus(_loadStatus ?? _api.loadExtraAccountSets, requestTimeout);
  }

  /// The server's answer with the store's price for every quantity on sale.
  /// A store that cannot answer leaves every option without a price. With
  /// [refresh] the server reads the store again first, which settles a
  /// difference between the two.
  Future<ExtraAccountSetsOffer> loadOffer({bool refresh = false}) async {
    _binding.ensureCurrent();
    final status = refresh
        ? await _readStatus(
            _refreshStatus ?? _api.refreshExtraAccountSets, requestTimeout)
        : await loadStatus();
    final gateway = _gateway;
    if (!status.canBuy || !supportsPurchases || gateway == null) {
      return ExtraAccountSetsOffer(status: status);
    }
    try {
      final available =
          await gateway.isAvailable().timeout(productQueryTimeout);
      _binding.ensureCurrent();
      if (!available) return ExtraAccountSetsOffer(status: status);
      final ids = {for (final product in status.products) product.productId};
      final products =
          await gateway.queryProducts(ids).timeout(productQueryTimeout);
      _binding.ensureCurrent();
      final quotes = <String, StoreProductInfo>{};
      for (final id in ids) {
        final quote = _singleQuote(products, id);
        if (quote != null) quotes[id] = quote;
      }
      return ExtraAccountSetsOffer(
          status: status,
          quotes: Map.unmodifiable(quotes),
          storeAvailable: true);
    } on AuthSessionChangedException {
      rethrow;
    } catch (_) {
      _binding.ensureCurrent();
      return ExtraAccountSetsOffer(status: status);
    }
  }

  /// Buys [boughtSets] extra sets, or changes the current quantity to it.
  /// More sets count once PostDee confirms them; fewer start at renewal.
  ///
  /// [onStage] hears when the store has answered and PostDee starts
  /// confirming: [StoreSubscriptionStage.confirmingPurchase] after a payment,
  /// [StoreSubscriptionStage.confirmingScheduledChange] for a lower quantity
  /// that starts at renewal. It only words progress; it never changes the
  /// result.
  Future<ExtraAccountSetsPurchaseResult> purchase(int boughtSets,
      {StoreSubscriptionStageListener? onStage}) {
    _binding.ensureCurrent();
    if (hasPendingPurchase) {
      return Future.error(const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.confirmationPending));
    }
    if (_starting != null) {
      return Future.error(
          const StoreExtraAccountSetsException(ExtraAccountSetsFailure.busy));
    }
    final gateway = _extraSetsGateway;
    if (!_supportsPlatform || gateway == null) {
      return Future.error(const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.storeUnavailable));
    }
    final productId = extraAccountSetsProductIdFor(boughtSets);
    if (productId == null) {
      return Future.error(const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.notAvailable));
    }
    final starting = _purchase(gateway, productId, boughtSets, onStage);
    _starting = starting;
    void clear() {
      if (identical(_starting, starting)) _starting = null;
    }

    starting.then<void>((_) => clear(), onError: (Object _) => clear());
    return starting;
  }

  /// Checks an unfinished purchase again, without buying. Throws
  /// [ExtraAccountSetsFailure.confirmationPending] while PostDee still does
  /// not count it.
  Future<ExtraAccountSetsPurchaseResult> retryPendingConfirmation() async {
    _binding.ensureCurrent();
    final operation = _storeOperation;
    if (operation != null) {
      await _awaitStoreOperation(operation);
    }
    if (_pending == null) {
      throw const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.notAvailable);
    }
    return _confirm(attempts: 1);
  }

  Future<ExtraAccountSetsPurchaseResult> _purchase(
    RevenueCatExtraAccountSetsGateway gateway,
    String productId,
    int boughtSets,
    StoreSubscriptionStageListener? onStage,
  ) async {
    _ensureOnSale(await loadStatus(), productId, boughtSets);

    final store = _gateway!;
    final available = await store.isAvailable().timeout(productQueryTimeout);
    _binding.ensureCurrent();
    if (!available) {
      throw const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.storeUnavailable);
    }
    final quotes =
        await store.queryProducts({productId}).timeout(productQueryTimeout);
    _binding.ensureCurrent();
    if (_singleQuote(quotes, productId) == null) {
      throw const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.priceMissing);
    }

    await _prepare();

    // Read the server again after the asynchronous store and readiness work.
    final status = await loadStatus();
    _ensureOnSale(status, productId, boughtSets);
    final expectedCurrent = _billedProductId(status);

    final operation = Future<SubscriptionChangeTiming>.sync(() =>
        gateway.purchaseExtraAccountSets(productId,
            expectedCurrentProductId: expectedCurrent));
    _storeOperation = operation;
    _pending = _PendingExtraSets(productId: productId, boughtSets: boughtSets);
    // A late store answer still settles the purchase after the UI stopped
    // waiting, so a later check knows whether anything was bought.
    unawaited(operation.then<void>(
        (timing) => _settle(operation, timing: timing),
        onError: (Object error) => _settle(operation, error: error)));
    await _awaitStoreOperation(operation);
    _reportStage(
        onStage,
        _pending?.timing == SubscriptionChangeTiming.nextRenewal
            ? StoreSubscriptionStage.confirmingScheduledChange
            : StoreSubscriptionStage.confirmingPurchase);
    return _confirm(attempts: confirmationAttempts);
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
      debugPrint('Extra sets stage listener failed: ${error.runtimeType}');
    }
  }

  /// Records the store's answer to [operation] once: a timing keeps the
  /// purchase for confirmation, a refusal that cannot charge ends it.
  void _settle(Future<SubscriptionChangeTiming> operation,
      {SubscriptionChangeTiming? timing, Object? error}) {
    if (!identical(_storeOperation, operation)) return;
    _storeOperation = null;
    final pending = _pending;
    if (pending == null) return;
    if (timing != null) {
      _pending = pending.withTiming(timing);
    } else if (error != null && !_mayStillCharge(error)) {
      _pending = null;
    }
  }

  /// Waits for the store's answer. A UI deadline cannot cancel a payment, so
  /// it keeps the purchase unfinished; a store refusal ends it.
  Future<void> _awaitStoreOperation(
      Future<SubscriptionChangeTiming> operation) async {
    try {
      final timing = await operation.timeout(storeOperationTimeout,
          onTimeout: () => throw const _StoreWaitExpired());
      _binding.ensureCurrent();
      _settle(operation, timing: timing);
    } on _StoreWaitExpired {
      _binding.ensureCurrent();
      throw const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.confirmationPending);
    } on AuthSessionChangedException {
      rethrow;
    } catch (error) {
      _binding.ensureCurrent();
      _settle(operation, error: error);
      if (_mayStillCharge(error)) {
        throw const StoreExtraAccountSetsException(
            ExtraAccountSetsFailure.confirmationPending);
      }
      throw _storeFailure(error);
    }
  }

  /// Polls the server until it counts the purchase. A lower quantity starts
  /// at renewal, so one successful read settles it.
  Future<ExtraAccountSetsPurchaseResult> _confirm({required int attempts}) {
    final running = _confirming;
    if (running != null) return running;
    final confirming = _runConfirm(attempts);
    _confirming = confirming;
    void clear() {
      if (identical(_confirming, confirming)) _confirming = null;
    }

    confirming.then<void>((_) => clear(), onError: (Object _) => clear());
    return confirming;
  }

  Future<ExtraAccountSetsPurchaseResult> _runConfirm(int attempts) async {
    final elapsed = Stopwatch()..start();
    for (var attempt = 0; attempt < attempts; attempt++) {
      if (_pending == null) break;
      if (attempt > 0) {
        if (elapsed.elapsed + confirmationInterval >= confirmationTimeout) {
          break;
        }
        await _wait(confirmationInterval);
        _binding.ensureCurrent();
      }
      final remaining = confirmationTimeout - elapsed.elapsed;
      if (remaining <= Duration.zero) break;
      final ExtraAccountSetsStatus status;
      try {
        status = await _readStatus(
            _refreshStatus ?? _api.refreshExtraAccountSets,
            remaining < requestTimeout ? remaining : requestTimeout);
      } on AuthSessionChangedException {
        rethrow;
      } catch (_) {
        // Any failure after the store took the payment keeps it unfinished.
        _binding.ensureCurrent();
        continue;
      }
      final pending = _pending;
      if (pending == null) break;
      final SubscriptionChangeTiming timing;
      if (status.paidSets == pending.boughtSets) {
        timing = SubscriptionChangeTiming.immediate;
      } else if (pending.timing == SubscriptionChangeTiming.nextRenewal) {
        timing = SubscriptionChangeTiming.nextRenewal;
      } else {
        continue;
      }
      _pending = null;
      return ExtraAccountSetsPurchaseResult(
          status: status, boughtSets: pending.boughtSets, timing: timing);
    }
    debugPrint('Extra account sets purchase is not confirmed yet.');
    throw const StoreExtraAccountSetsException(
        ExtraAccountSetsFailure.confirmationPending);
  }

  Future<ExtraAccountSetsStatus> _readStatus(
      ExtraAccountSetsLoader read, Duration timeout) async {
    try {
      final status = await read().timeout(timeout);
      _binding.ensureCurrent();
      return status;
    } on ApiException catch (error) {
      _binding.ensureCurrent();
      throw _apiFailure(error) ?? error;
    }
  }

  Future<void> _prepare() async {
    try {
      await (_preparePurchase?.call() ??
              prepareExtraAccountSetsPurchase(_api))
          .timeout(requestTimeout);
      _binding.ensureCurrent();
    } on ApiException catch (error) {
      _binding.ensureCurrent();
      if (error.code == 'PURCHASE_READINESS_UNSUPPORTED' ||
          error.statusCode == 404 ||
          error.statusCode == 501) {
        throw const StoreExtraAccountSetsException(
            ExtraAccountSetsFailure.notConfigured);
      }
      throw _apiFailure(error) ?? error;
    }
  }

  void _ensureOnSale(
      ExtraAccountSetsStatus status, String productId, int boughtSets) {
    final product = status.productFor(boughtSets);
    if (status.ineligibleReason ==
        ExtraAccountSetsIneligibleReason.salesClosed) {
      throw const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.salesClosed);
    }
    if (!status.canBuy || product == null || product.productId != productId) {
      throw const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.notAvailable);
    }
    if (product.current || _billedProductId(status) == productId) {
      throw const StoreExtraAccountSetsException(
          ExtraAccountSetsFailure.alreadyCurrent);
    }
  }

  /// The product the store still bills, as the server last read it.
  static String? _billedProductId(ExtraAccountSetsStatus status) {
    final subscription = status.subscription;
    if (subscription == null ||
        subscription.status == ExtraAccountSetsSubscriptionStatus.expired) {
      return null;
    }
    final periodEnd = subscription.periodEnd;
    if (periodEnd != null && !periodEnd.isAfter(DateTime.now())) return null;
    return subscription.productId;
  }

  static StoreProductInfo? _singleQuote(
      List<StoreProductInfo> products, String productId) {
    final matching = products
        .where((product) =>
            product.id == productId && product.price.trim().isNotEmpty)
        .toList();
    return matching.length == 1 ? matching.single : null;
  }

  /// Store answers after which the payment may still go through.
  static bool _mayStillCharge(Object error) =>
      error is StoreSubscriptionPaymentPendingException ||
      error is StoreSubscriptionStorePendingException ||
      error is! StoreSubscriptionException;

  static Object _storeFailure(Object error) => switch (error) {
        StoreExtraAccountSetsMultipleException() =>
          const StoreExtraAccountSetsException(
              ExtraAccountSetsFailure.multipleInStore),
        StoreExtraAccountSetsReconciliationException() ||
        StoreBusinessPurchaseReconciliationException() =>
          const StoreExtraAccountSetsException(
              ExtraAccountSetsFailure.storeMismatch),
        StoreSubscriptionAlreadyCurrentException() =>
          const StoreExtraAccountSetsException(
              ExtraAccountSetsFailure.alreadyCurrent),
        _ => error,
      };

  static StoreExtraAccountSetsException? _apiFailure(ApiException error) =>
      switch (error.code) {
        'EXTRA_ACCOUNT_SETS_NOT_CONFIGURED' =>
          const StoreExtraAccountSetsException(
              ExtraAccountSetsFailure.notConfigured),
        'ACCOUNT_DELETION_IN_PROGRESS' => const StoreExtraAccountSetsException(
            ExtraAccountSetsFailure.accountDeletion),
        PlanSalesClosedException.closedCode ||
        PlanSalesClosedException.fullCode =>
          const StoreExtraAccountSetsException(
              ExtraAccountSetsFailure.salesClosed),
        // An API from before extra sets has no such route.
        null when error.statusCode == 404 =>
          const StoreExtraAccountSetsException(
              ExtraAccountSetsFailure.notConfigured),
        _ => null,
      };
}
