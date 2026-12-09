part of '../postdee_api_client.dart';

class SubscriptionStatusResult {
  const SubscriptionStatusResult({
    required this.userId,
    required this.plan,
    this.purchasedPlan,
    required this.status,
    int? maxProfileLinks,
    this.monthlyPostLimit,
    this.monthlyAiCaptionLimit,
    this.businessPlanAvailable = false,
    bool? businessPlanOffered,
    this.planSales = PlanSales.allOpen,
    this.canUsePremiumProfileThemes = false,
    this.usedPostsThisMonth,
    this.remainingPostsThisMonth,
    this.monthlyQuotaResetsAt,
    this.baseMonthlyPostLimit,
    this.addonPostUnits = 0,
    this.addonAiCaptions = 0,
    this.addonExpiresAt,
    this.addonCreditsExpire = false,
    this.availablePostUnits,
    required this.canSchedule,
    required this.canUseAiCaptions,
    required this.canUseAnalytics,
    this.phoneVerified = false,
    this.requiresPhoneVerification = false,
    this.canUseFreePostQuota = false,
    this.canUseAiAudioReview = false,
    this.canUseAiVideoReview = false,
    this.socialAccountSets = 1,
    this.socialAccountSetsByPlan,
    this.socialAccountSetsIncluded,
    this.socialAccountSetsBought,
    this.socialAccountSetsMax,
    this.extraAccountSetsAvailable = false,
    this.extraAccountSetsByPlan,
    this.unlimitedPosts = false,
    this.platformDailyPostLimits,
    this.platformDailyDraftLimits,
    this.postStats = PostStatsAccess.off,
    this.freePlanPlatforms,
    this.freeWelcome,
    this.maxScheduleAheadDays,
  })  : _maxProfileLinks = maxProfileLinks,
        businessPlanOffered = businessPlanOffered ?? businessPlanAvailable;

  final String userId;
  final String plan;
  // Separate verified paid access from effective access augmented by a trial.
  final String? purchasedPlan;
  final String status;
  final int? _maxProfileLinks;
  final int? monthlyPostLimit;
  final int? monthlyAiCaptionLimit;
  /// Explicit server readiness for new Business sales. Old APIs default off.
  final bool businessPlanAvailable;

  /// Whether the server sells Business at all (its switch and store setup),
  /// even while Business is paused or full for this member. Older APIs
  /// send only [businessPlanAvailable], which this then repeats.
  final bool businessPlanOffered;

  /// Which products take new sales for this member now (`planSales`).
  /// Older APIs mean every product is open.
  final PlanSales planSales;
  /// Server-owned paid membership. Older APIs fail closed for member themes.
  final bool canUsePremiumProfileThemes;
  final int? usedPostsThisMonth;
  final int? remainingPostsThisMonth;
  /// Server-owned UTC month boundary, independent of purchased credit lifetime.
  final DateTime? monthlyQuotaResetsAt;
  final int? baseMonthlyPostLimit;
  final int addonPostUnits;
  final int addonAiCaptions;
  final DateTime? addonExpiresAt;
  final bool addonCreditsExpire;
  final int? availablePostUnits;
  final bool canSchedule;
  final bool canUseAiCaptions;
  final bool canUseAnalytics;
  final bool phoneVerified;
  final bool requiresPhoneVerification;
  final bool canUseFreePostQuota;
  final bool canUseAiAudioReview;
  final bool canUseAiVideoReview;

  /// How many numbered account sets the current plan may use. Older APIs,
  /// and the API while account sets are switched off, mean 1.
  final int socialAccountSets;

  /// Account sets for each plan code, sent only while account sets are
  /// switched on. Null otherwise.
  final Map<String, int>? socialAccountSetsByPlan;

  /// Sets included in the plan, sent only while extra account sets are on;
  /// [socialAccountSets] then also counts the bought sets. Null otherwise.
  final int? socialAccountSetsIncluded;

  /// Bought extra sets that count now (0 to 9), sent only while extra
  /// account sets are on. Null otherwise.
  final int? socialAccountSetsBought;

  /// The most sets a member can have, sent only while extra account sets
  /// are on. Null otherwise.
  final int? socialAccountSetsMax;

  /// Whether this member may buy extra account sets now. Older APIs, and the
  /// API while extra sets are switched off, mean false.
  final bool extraAccountSetsAvailable;

  /// The most extra account sets each plan code may buy and use
  /// (`extraAccountSetsByPlan`, 2026-12-09+: Basic 0, Starter 0, Pro 1,
  /// Business 5), sent only while extra account sets are on. Null otherwise
  /// and from older APIs; malformed entries are dropped.
  final Map<String, int>? extraAccountSetsByPlan;

  /// True when the plan has no monthly post limit (Business from 2026-11-24
  /// until 2026-12-09, when it became 700 post credits a month; servers
  /// since then send false for every plan). [monthlyPostLimit],
  /// [baseMonthlyPostLimit], [remainingPostsThisMonth] and
  /// [availablePostUnits] are null then, and the app never blocks on the
  /// monthly quota. Older APIs mean false.
  final bool unlimitedPosts;

  /// Posts each connected account may publish in any rolling 24 hours, by
  /// platform API value (for example `TIKTOK`). Null from older APIs.
  final Map<String, int>? platformDailyPostLimits;

  /// Inbox drafts each connected account may send in any rolling 24 hours,
  /// by platform API value (today only `TIKTOK`). Null from older APIs.
  final Map<String, int>? platformDailyDraftLimits;

  /// Post stats on Home (`postStats`). Older servers mean off: Home then
  /// keeps its connections card. `canUseAnalytics` stays a legacy false.
  final PostStatsAccess postStats;
  /// The platforms (API values, for example `TIKTOK`) the free Basic plan
  /// may connect and post to, sent only while the free plan posts through
  /// its own service (2026-12-01+). Null otherwise, and from older APIs:
  /// then every plan reaches every platform, as before.
  final List<String>? freePlanPlatforms;

  /// The free plan's one-time welcome credits (`freeWelcome`, 2026-12-07+).
  /// Null from older servers, which keep the monthly free allowance.
  final FreeWelcome? freeWelcome;

  /// How many days ahead the member's plan may schedule
  /// (`maxScheduleAheadDays`, API 2026-12-09+; 0 on Basic). Null from older
  /// servers and for a malformed value: the app then uses its own table
  /// (`postScheduleDaysByPlan`).
  final int? maxScheduleAheadDays;

  /// [freeWelcome] while it describes this Basic member (not a paid plan):
  /// the screens then show the welcome credits instead of a monthly
  /// allowance, and never the monthly reset date. Null otherwise.
  FreeWelcome? get basicFreeWelcome {
    final welcome = freeWelcome;
    if (isPaid || welcome == null) return null;
    return welcome.status == FreeWelcomeStatus.notApplicable ? null : welcome;
  }

  bool get isStarter => plan == 'STARTER';
  bool get isPro => plan == 'PRO';
  bool get isBusiness => plan == 'BUSINESS';
  bool get isPaid => isStarter || isPro || isBusiness;
  bool get hasProFeatures => isPro || isBusiness;

  /// The effective plan includes active trial access. Missing or invalid values
  /// from older servers must never mean unlimited links or grant a higher tier.
  int get maxProfileLinks {
    final planLimit = switch (plan.toUpperCase()) {
      'STARTER' => 7,
      'PRO' => 20,
      'BUSINESS' => 50,
      _ => 2,
    };
    final serverLimit = _maxProfileLinks;
    return serverLimit != null && serverLimit >= 1 && serverLimit <= 50 &&
            serverLimit < planLimit
        ? serverLimit
        : planLimit;
  }

  factory SubscriptionStatusResult.fromJson(Map<String, Object?> json) =>
      SubscriptionStatusResult(
        userId: json['userId'] as String,
        plan: json['plan'] as String,
        purchasedPlan: json['purchasedPlan'] as String?,
        status: json['status'] as String,
        maxProfileLinks: json['maxProfileLinks'] is int
            ? json['maxProfileLinks'] as int : null,
        monthlyPostLimit: json['monthlyPostLimit'] as int?,
        monthlyAiCaptionLimit: json['monthlyAiCaptionLimit'] is int
            ? json['monthlyAiCaptionLimit'] as int : null,
        businessPlanAvailable: json['businessPlanAvailable'] == true,
        businessPlanOffered: json['businessPlanOffered'] is bool
            ? json['businessPlanOffered'] as bool : null,
        planSales: PlanSales.read(json['planSales']),
        canUsePremiumProfileThemes: json['canUsePremiumProfileThemes'] == true,
        usedPostsThisMonth: json['usedPostsThisMonth'] as int?,
        remainingPostsThisMonth: json['remainingPostsThisMonth'] as int?,
        monthlyQuotaResetsAt: DateTime.tryParse(
            json['monthlyQuotaResetsAt'] as String? ?? '')?.toUtc(),
        baseMonthlyPostLimit: json['baseMonthlyPostLimit'] as int?,
        addonPostUnits: json['addonPostUnits'] as int? ?? 0,
        addonAiCaptions: json['addonAiCaptions'] as int? ?? 0,
        addonExpiresAt: DateTime.tryParse(json['addonExpiresAt'] as String? ?? ''),
        addonCreditsExpire: json['addonCreditsExpire'] as bool? ?? (json['addonExpiresAt'] != null),
        availablePostUnits: json['availablePostUnits'] as int?,
        phoneVerified: json['phoneVerified'] as bool? ?? false,
        requiresPhoneVerification:
            json['requiresPhoneVerification'] as bool? ?? false,
        canUseFreePostQuota: json['canUseFreePostQuota'] as bool? ?? false,
        canSchedule: json['canSchedule'] as bool,
        canUseAiCaptions: json['canUseAiCaptions'] as bool,
        canUseAnalytics: json['canUseAnalytics'] as bool,
        canUseAiAudioReview: json['canUseAiAudioReview'] as bool? ?? false,
        canUseAiVideoReview: json['canUseAiVideoReview'] as bool? ?? false,
        socialAccountSets:
            readSocialAccountSetCount(json['socialAccountSets']) ?? 1,
        socialAccountSetsByPlan:
            _readAccountSetsPerPlan(json['socialAccountSetsByPlan']),
        socialAccountSetsIncluded:
            readSocialAccountSetCount(json['socialAccountSetsIncluded']),
        socialAccountSetsBought:
            readExtraAccountSetCount(json['socialAccountSetsBought']),
        socialAccountSetsMax:
            readSocialAccountSetCount(json['socialAccountSetsMax']),
        extraAccountSetsAvailable: json['extraAccountSetsAvailable'] == true,
        extraAccountSetsByPlan:
            _readExtraAccountSetsPerPlan(json['extraAccountSetsByPlan']),
        unlimitedPosts: json['unlimitedPosts'] == true,
        platformDailyPostLimits:
            _readPlatformDailyLimits(json['platformDailyPostLimits']),
        platformDailyDraftLimits:
            _readPlatformDailyLimits(json['platformDailyDraftLimits']),
        postStats: PostStatsAccess.read(json['postStats']),
        freePlanPlatforms: _readFreePlanPlatforms(json['freePlanPlatforms']),
        freeWelcome: FreeWelcome.read(json['freeWelcome']),
        maxScheduleAheadDays:
            readMaxScheduleAheadDays(json['maxScheduleAheadDays']),
      );

  /// The known platform codes in [value], in their order, without repeats.
  /// Anything that is not a list reads as null; unknown codes are dropped.
  static List<String>? _readFreePlanPlatforms(Object? value) {
    if (value is! List) return null;
    final result = <String>[];
    for (final item in value.take(_socialPlatformCodes.length * 2)) {
      if (item is String &&
          _socialPlatformCodes.contains(item) &&
          !result.contains(item)) {
        result.add(item);
      }
    }
    return List.unmodifiable(result);
  }

  /// A platform-keyed map of positive whole numbers; anything malformed is
  /// dropped, and an empty or missing map reads as null.
  static Map<String, int>? _readPlatformDailyLimits(Object? value) {
    if (value is! Map) return null;
    final result = <String, int>{};
    for (final entry in value.entries) {
      final key = entry.key;
      final limit = entry.value;
      if (key is String && key.isNotEmpty && limit is int && limit > 0) {
        result[key] = limit;
      }
    }
    return result.isEmpty ? null : Map.unmodifiable(result);
  }

  /// Extra sets each plan may buy (0 to 9); like [_readAccountSetsPerPlan]
  /// but 0 is a real answer ("cannot buy").
  static Map<String, int>? _readExtraAccountSetsPerPlan(Object? value) {
    if (value is! Map) return null;
    final result = <String, int>{};
    for (final plan in const ['BASIC', 'STARTER', 'PRO', 'BUSINESS']) {
      final limit = readExtraAccountSetCount(value[plan]);
      if (limit != null) result[plan] = limit;
    }
    return result.isEmpty ? null : Map.unmodifiable(result);
  }

  static Map<String, int>? _readAccountSetsPerPlan(Object? value) {
    if (value is! Map) return null;
    final result = <String, int>{};
    for (final plan in const ['BASIC', 'STARTER', 'PRO', 'BUSINESS']) {
      final limit = readSocialAccountSetCount(value[plan]);
      if (limit != null) result[plan] = limit;
    }
    return result.isEmpty ? null : Map.unmodifiable(result);
  }
}

/// A schedule-ahead allowance in days: a whole number from 0 to 365, or null
/// for anything else (older servers, a fraction, a negative number).
int? readMaxScheduleAheadDays(Object? value) =>
    value is int && value >= 0 && value <= 365 ? value : null;

/// A count of account sets: a whole number from 1 to 10, or null for
/// anything else so a malformed value never widens a limit.
int? readSocialAccountSetCount(Object? value) =>
    value is int && value >= 1 && value <= 10 ? value : null;

/// A count of bought extra account sets: a whole number from 0 to 9, or null
/// for anything else so a malformed value never widens a limit.
int? readExtraAccountSetCount(Object? value) =>
    value is int && value >= 0 && value <= 9 ? value : null;

/// Why a member cannot buy extra account sets now.
enum ExtraAccountSetsIneligibleReason {
  /// Selling is switched off on the server.
  disabled,

  /// The Basic plan cannot use extra sets.
  basicPlan,

  /// A trial alone (no bought plan) cannot buy extra sets.
  trialOnly,

  /// The member's plan, or the plan they bought under a trial, cannot buy
  /// extra sets at all (`PLAN_LIMIT`, 2026-12-09+: Starter). Pro and above
  /// can. Older APIs never send it.
  planLimit,

  /// An owner paused new extra set sales for now (`SALES_CLOSED`).
  salesClosed,

  /// The member already has the most sets.
  atMaximum,

  /// A reason this app version does not know.
  other,
}

/// The state of the member's extra account sets add-on in the store.
enum ExtraAccountSetsSubscriptionStatus {
  active,

  /// The store could not take the renewal payment; the sets still count
  /// during the store's grace period.
  billingIssue,
  expired,
}

/// The member's extra account sets add-on as PostDee last read it.
class ExtraAccountSetsSubscription {
  const ExtraAccountSetsSubscription({
    required this.productId,
    required this.boughtSets,
    required this.status,
    this.periodEnd,
    this.willRenew = true,
    this.store,
  });

  final String productId;

  /// Sets the product buys (1 to 9).
  final int boughtSets;
  final ExtraAccountSetsSubscriptionStatus status;

  /// When the paid access ends, including any grace period.
  final DateTime? periodEnd;
  final bool willRenew;

  /// The store it was bought in, as the server names it (for example
  /// `PLAY_STORE`); only for support, never shown.
  final String? store;

  static ExtraAccountSetsSubscription? _read(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final productId = raw['productId'];
    final boughtSets = raw['boughtSets'];
    if (productId is! String ||
        boughtSets is! int ||
        _extraAccountSetsQuantityOf(productId) != boughtSets) {
      return null;
    }
    final status = switch (raw['status']) {
      'ACTIVE' => ExtraAccountSetsSubscriptionStatus.active,
      'BILLING_ISSUE' => ExtraAccountSetsSubscriptionStatus.billingIssue,
      'EXPIRED' => ExtraAccountSetsSubscriptionStatus.expired,
      _ => null,
    };
    if (status == null) return null;
    final periodEnd = raw['periodEnd'];
    final store = raw['store'];
    return ExtraAccountSetsSubscription(
      productId: productId,
      boughtSets: boughtSets,
      status: status,
      periodEnd: periodEnd is String ? DateTime.tryParse(periodEnd) : null,
      willRenew: raw['willRenew'] != false,
      store: store is String && store.trim().isNotEmpty ? store : null,
    );
  }
}

/// One quantity the member may choose. Prices come only from the store.
class ExtraAccountSetsProduct {
  const ExtraAccountSetsProduct({
    required this.productId,
    required this.boughtSets,
    required this.totalSets,
    this.current = false,
  });

  final String productId;

  /// Sets this product buys (1 to 9).
  final int boughtSets;

  /// All the member's sets with this product: plan sets plus bought sets.
  final int totalSets;

  /// Whether the member pays for this quantity now.
  final bool current;

  static ExtraAccountSetsProduct? _read(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final productId = raw['productId'];
    final boughtSets = raw['boughtSets'];
    final totalSets = raw['totalSets'];
    if (productId is! String ||
        boughtSets is! int ||
        _extraAccountSetsQuantityOf(productId) != boughtSets ||
        totalSets is! int ||
        totalSets <= boughtSets ||
        totalSets > _maxSocialAccountSets) {
      return null;
    }
    return ExtraAccountSetsProduct(
      productId: productId,
      boughtSets: boughtSets,
      totalSets: totalSets,
      current: raw['current'] == true,
    );
  }
}

/// GET /billing/extra-account-sets and its refresh answer.
class ExtraAccountSetsStatus {
  const ExtraAccountSetsStatus({
    required this.enabled,
    this.eligible = false,
    this.ineligibleReason,
    this.entitlementId,
    this.includedSets = 1,
    this.boughtSets = 0,
    this.paidSets = 0,
    int? accountSetLimit,
    this.maxSets = _maxSocialAccountSets,
    this.maxBoughtSets = 0,
    this.subscription,
    this.products = const [],
  }) : accountSetLimit = accountSetLimit ?? includedSets + boughtSets;

  final bool enabled;
  final bool eligible;

  /// Null while [eligible].
  final ExtraAccountSetsIneligibleReason? ineligibleReason;

  /// The store entitlement the server reads; the app buys only when it
  /// matches [AppConfig.extraAccountSetsEntitlementId].
  final String? entitlementId;

  /// Sets included in the plan.
  final int includedSets;

  /// Bought sets that count now.
  final int boughtSets;

  /// Bought sets the member pays for now; more than [boughtSets] when some
  /// cannot be used (on Basic, or above [maxSets]).
  final int paidSets;
  final int accountSetLimit;
  final int maxSets;
  final int maxBoughtSets;
  final ExtraAccountSetsSubscription? subscription;

  /// The quantities on sale, fewest first. Empty when the member cannot buy,
  /// except at the maximum ([lowerOnly]): then only the quantities up to the
  /// one paid for now, so the member can lower it.
  final List<ExtraAccountSetsProduct> products;

  /// Whether the member may choose a quantity now: buy or change it while
  /// [eligible], or only lower it at the maximum ([lowerOnly]). Never a
  /// quantity outside [products].
  bool get canBuy =>
      enabled &&
      (eligible || lowerOnly) &&
      products.isNotEmpty &&
      (entitlementId == null ||
          entitlementId == AppConfig.extraAccountSetsEntitlementId);

  /// At the most sets the member can buy (`AT_MAXIMUM`) the server lists
  /// the quantities up to the one paid for now (release review 2026-12-10):
  /// Google Play's subscription page can only cancel, so lowering happens
  /// here. True when one of them is lower than the current one. An older
  /// server lists none, which keeps this false.
  bool get lowerOnly =>
      !eligible &&
      ineligibleReason == ExtraAccountSetsIneligibleReason.atMaximum &&
      products.any((product) => !product.current);

  /// Paid sets that do not count now.
  int get unusedPaidSets => paidSets > boughtSets ? paidSets - boughtSets : 0;

  /// The quantity the member pays for now, if it is on sale.
  ExtraAccountSetsProduct? get currentProduct {
    for (final product in products) {
      if (product.current) return product;
    }
    return null;
  }

  ExtraAccountSetsProduct? productFor(int boughtSets) {
    for (final product in products) {
      if (product.boughtSets == boughtSets) return product;
    }
    return null;
  }

  factory ExtraAccountSetsStatus.fromJson(Map<String, Object?> json) {
    if (json['status'] != 'ok' || json['enabled'] is! bool) {
      throw const ApiException('Extra account sets response is invalid',
          code: extraAccountSetsInvalidCode);
    }
    final enabled = json['enabled'] == true;
    final eligible = enabled && json['eligible'] == true;
    final includedSets = readSocialAccountSetCount(json['includedSets']) ?? 1;
    final boughtSets = readExtraAccountSetCount(json['boughtSets']) ?? 0;
    final products = <ExtraAccountSetsProduct>[];
    final seen = <String>{};
    final rawProducts = json['products'];
    if (rawProducts is List) {
      for (final item
          in rawProducts.take(AppConfig.extraAccountSetsProductIds.length)) {
        final product = ExtraAccountSetsProduct._read(item);
        if (product != null && seen.add(product.productId)) {
          products.add(product);
        }
      }
    }
    products.sort((a, b) => a.boughtSets.compareTo(b.boughtSets));
    final entitlementId = json['entitlementId'];
    final subscription =
        ExtraAccountSetsSubscription._read(json['subscription']);
    // At the maximum the server lists lower quantities only for an active
    // extra-sets subscription, and never more than it buys now.
    final lowerCeiling = enabled &&
            !eligible &&
            json['ineligibleReason'] == 'AT_MAXIMUM' &&
            subscription?.status == ExtraAccountSetsSubscriptionStatus.active
        ? subscription!.boughtSets
        : null;
    return ExtraAccountSetsStatus(
      enabled: enabled,
      eligible: eligible,
      ineligibleReason: eligible
          ? null
          : switch (json['ineligibleReason']) {
              'DISABLED' => ExtraAccountSetsIneligibleReason.disabled,
              'BASIC_PLAN' => ExtraAccountSetsIneligibleReason.basicPlan,
              'TRIAL_ONLY' => ExtraAccountSetsIneligibleReason.trialOnly,
              'PLAN_LIMIT' => ExtraAccountSetsIneligibleReason.planLimit,
              'SALES_CLOSED' => ExtraAccountSetsIneligibleReason.salesClosed,
              'AT_MAXIMUM' => ExtraAccountSetsIneligibleReason.atMaximum,
              _ when !enabled => ExtraAccountSetsIneligibleReason.disabled,
              _ => ExtraAccountSetsIneligibleReason.other,
            },
      entitlementId: entitlementId is String ? entitlementId : null,
      includedSets: includedSets,
      boughtSets: boughtSets,
      paidSets: readExtraAccountSetCount(json['paidSets']) ?? boughtSets,
      accountSetLimit: readSocialAccountSetCount(json['accountSetLimit']) ??
          (includedSets + boughtSets).clamp(1, _maxSocialAccountSets),
      maxSets:
          readSocialAccountSetCount(json['maxSets']) ?? _maxSocialAccountSets,
      maxBoughtSets: readExtraAccountSetCount(json['maxBoughtSets']) ?? 0,
      subscription: subscription,
      products: eligible
          ? List.unmodifiable(products)
          : lowerCeiling != null
              ? List.unmodifiable([
                  for (final product in products)
                    if (product.boughtSets <= lowerCeiling) product,
                ])
              : const [],
    );
  }
}

/// The code of an extra account sets answer the app cannot read.
const extraAccountSetsInvalidCode = 'EXTRA_ACCOUNT_SETS_INVALID';

/// Sets an extra account sets product buys, or null for any other id. The
/// API sends base product ids, so the match is exact.
int? _extraAccountSetsQuantityOf(String productId) {
  final index = AppConfig.extraAccountSetsProductIds.indexOf(productId);
  return index < 0 ? null : index + 1;
}

/// A sale offer for an immutable credit grant. Store-localized prices remain
/// separate from this Thai reference price and never determine credited units.
class AddonCatalogProduct {
  const AddonCatalogProduct({required this.id, required this.productId,
    required this.postUnits, required this.aiCaptions, required this.priceThb,
    required this.enabled, required this.eligible});

  final String id;
  final String productId;
  final int postUnits;
  final int aiCaptions;
  final int priceThb;
  final bool enabled;
  final bool eligible;

  static const approvedDefinitions = <AddonCatalogProduct>[
    AddonCatalogProduct(id: 'small',
      productId: AppConfig.storeSmallPostCaptionAddonProductId,
      postUnits: 40, aiCaptions: 25, priceThb: 49,
      enabled: false, eligible: false),
    AddonCatalogProduct(id: 'medium',
      productId: AppConfig.storeMediumPostCaptionAddonProductId,
      postUnits: 90, aiCaptions: 50, priceThb: 99,
      enabled: false, eligible: false),
    AddonCatalogProduct(id: 'large',
      productId: AppConfig.storeLargePostCaptionAddonProductId,
      postUnits: 190, aiCaptions: 100, priceThb: 199,
      enabled: false, eligible: false),
  ];

  static AddonCatalogProduct? definitionFor(String productId) {
    for (final product in approvedDefinitions) {
      if (product.productId == productId) return product;
    }
    return null;
  }

  bool get hasApprovedDefinition {
    final definition = definitionFor(productId);
    return definition != null && id == definition.id &&
        postUnits == definition.postUnits && aiCaptions == definition.aiCaptions &&
        priceThb == definition.priceThb;
  }

  bool sameOfferAs(AddonCatalogProduct other) =>
      id == other.id && productId == other.productId &&
      postUnits == other.postUnits && aiCaptions == other.aiCaptions &&
      priceThb == other.priceThb && enabled == other.enabled && eligible == other.eligible;

  factory AddonCatalogProduct.fromJson(Map<String, Object?> json) {
    if (json['id'] is! String || json['productId'] is! String ||
        json['postUnits'] is! int || json['aiCaptions'] is! int ||
        json['priceThb'] is! int || json['enabled'] is! bool ||
        json['eligible'] is! bool ||
        (json['eligible'] == true && json['enabled'] != true)) {
      throw const ApiException('Invalid add-on product response');
    }
    final product = AddonCatalogProduct(id: json['id'] as String,
        productId: json['productId'] as String, postUnits: json['postUnits'] as int,
        aiCaptions: json['aiCaptions'] as int, priceThb: json['priceThb'] as int,
        enabled: json['enabled'] as bool, eligible: json['eligible'] as bool);
    if (!product.hasApprovedDefinition) {
      throw const ApiException('Unknown or changed add-on product');
    }
    return product;
  }
}

class AddonCatalogResult {
  const AddonCatalogResult({required this.enabled, required this.eligible,
    required this.productId, required this.postUnits, required this.aiCaptions,
    required this.priceThb, required this.policyVersion, required this.creditsExpire,
    this.expiresAt, required this.purchasedPacks,
    this.addonPostUnits = 0, this.addonAiCaptions = 0,
    this.catalogVersion, this.products});
  final bool enabled;
  final bool eligible;
  final String productId;
  final int postUnits;
  final int aiCaptions;
  final int priceThb;
  final int policyVersion;
  final bool creditsExpire;
  final DateTime? expiresAt;
  final int purchasedPacks;
  final int addonPostUnits;
  final int addonAiCaptions;
  final int? catalogVersion;
  /// Null means the legacy single-product API. An empty list is an explicit
  /// multi-product catalog with no sale offers, never a legacy fallback.
  final List<AddonCatalogProduct>? products;
  bool get hasNonExpiringPolicy => policyVersion == 2 && !creditsExpire && expiresAt == null;

  factory AddonCatalogResult.fromJson(Map<String, Object?> json) {
    if (json['status'] != 'ok' || json['enabled'] is! bool ||
        json['eligible'] is! bool || json['productId'] is! String ||
        json['postUnits'] is! int || json['aiCaptions'] is! int ||
        json['priceThb'] is! int || json['policyVersion'] != 2 ||
        json['creditsExpire'] != false || !json.containsKey('expiresAt') || json['expiresAt'] != null ||
        json['addonPostUnits'] is! int || json['addonAiCaptions'] is! int ||
        (json['addonPostUnits'] as int) < 0 || (json['addonAiCaptions'] as int) < 0 ||
        json['purchasedPacks'] is! int) {
      throw const ApiException('Invalid add-on catalog response');
    }
    List<AddonCatalogProduct>? products;
    if (json.containsKey('catalogVersion') || json['products'] != null) {
      final rawProducts = json['products'];
      if (json['catalogVersion'] != 3 || rawProducts is! List) {
        throw const ApiException('Invalid add-on catalog version');
      }
      final ids = <String>{};
      final productIds = <String>{};
      products = [];
      for (final raw in rawProducts) {
        if (raw is! Map<String, Object?>) {
          throw const ApiException('Invalid add-on catalog product');
        }
        final product = AddonCatalogProduct.fromJson(raw);
        if (!ids.add(product.id) || !productIds.add(product.productId)) {
          throw const ApiException('Duplicate add-on catalog product');
        }
        products.add(product);
      }
      products = List.unmodifiable(products);
    }
    return AddonCatalogResult(enabled: json['enabled'] as bool,
      eligible: json['eligible'] as bool, productId: json['productId'] as String,
      postUnits: json['postUnits'] as int, aiCaptions: json['aiCaptions'] as int,
      priceThb: json['priceThb'] as int, policyVersion: 2, creditsExpire: false,
      expiresAt: null, purchasedPacks: json['purchasedPacks'] as int,
      addonPostUnits: json['addonPostUnits'] as int, addonAiCaptions: json['addonAiCaptions'] as int,
      catalogVersion: products == null ? null : 3, products: products);
  }
}

class AddonConfirmationResult {
  const AddonConfirmationResult({required this.confirmed,
    required this.transactionId, this.transactionIdKind = 'STORE', this.postUnits = 0, this.aiCaptions = 0,
    required this.policyVersion, required this.creditsExpire, this.expiresAt,
    this.productId});
  final bool confirmed;
  final String transactionId;
  final String transactionIdKind;
  final int postUnits;
  final int aiCaptions;
  final String? productId;
  final DateTime? expiresAt;
  final int policyVersion;
  final bool creditsExpire;
  bool get hasNonExpiringPolicy => policyVersion == 2 && !creditsExpire && expiresAt == null;

  factory AddonConfirmationResult.fromJson(Map<String, Object?> json) {
    final transactionIdKind = json.containsKey('transactionIdKind') ? json['transactionIdKind'] : 'STORE';
    if (json['status'] != 'ok' || json['confirmed'] is! bool ||
        json['transactionId'] is! String ||
        (json['transactionId'] as String).isEmpty || json['policyVersion'] != 2 ||
        json['creditsExpire'] != false || !json.containsKey('expiresAt') || json['expiresAt'] != null ||
        (transactionIdKind != 'STORE' && transactionIdKind != 'REVENUECAT') ||
        (json.containsKey('productId') && (json['productId'] is! String ||
            (json['productId'] as String).isEmpty ||
            (json['productId'] as String).trim() != json['productId']))) {
      throw const ApiException('Invalid add-on confirmation response');
    }
    final confirmed = json['confirmed'] as bool;
    if (confirmed && (json['postUnits'] is! int ||
        json['aiCaptions'] is! int)) {
      throw const ApiException('Add-on confirmation is missing verified credits');
    }
    return AddonConfirmationResult(confirmed: confirmed,
      transactionId: json['transactionId'] as String,
      transactionIdKind: transactionIdKind as String,
      postUnits: json['postUnits'] as int? ?? 0,
      aiCaptions: json['aiCaptions'] as int? ?? 0,
      productId: json['productId'] as String?,
      policyVersion: 2, creditsExpire: false, expiresAt: null);
  }
}

class VerifyStorePurchaseRequest {
  const VerifyStorePurchaseRequest({
    required this.platform,
    this.productId = AppConfig.storeProMonthlyProductId,
    this.purchaseToken,
    this.transactionId,
  });

  const VerifyStorePurchaseRequest.android({
    required String purchaseToken,
    String productId = AppConfig.storeProMonthlyProductId,
  }) : this(
          platform: 'ANDROID',
          productId: productId,
          purchaseToken: purchaseToken,
        );

  const VerifyStorePurchaseRequest.ios({
    required String transactionId,
    String productId = AppConfig.storeProMonthlyProductId,
  }) : this(
          platform: 'IOS',
          productId: productId,
          transactionId: transactionId,
        );

  final String platform;
  final String productId;
  final String? purchaseToken;
  final String? transactionId;

  Map<String, Object?> toJson() => {
        'platform': platform,
        'productId': productId,
        if (purchaseToken != null) 'purchaseToken': purchaseToken,
        if (transactionId != null) 'transactionId': transactionId,
      };
}

class StorePurchaseResult {
  const StorePurchaseResult({
    required this.provider,
    required this.platform,
    required this.productId,
    required this.verifiedAt,
    this.purchaseToken,
    this.transactionId,
  });

  final String provider;
  final String platform;
  final String productId;
  final DateTime verifiedAt;
  final String? purchaseToken;
  final String? transactionId;

  factory StorePurchaseResult.fromJson(Map<String, Object?> json) =>
      StorePurchaseResult(
        provider: json['provider'] as String,
        platform: json['platform'] as String,
        productId: json['productId'] as String,
        verifiedAt: DateTime.parse(json['verifiedAt'] as String),
        purchaseToken: json['purchaseToken'] as String?,
        transactionId: json['transactionId'] as String?,
      );
}

/// When a confirmed store purchase changes the member's paid plan.
enum SubscriptionChangeTiming {
  /// The purchased product (and its plan) applies now.
  immediate,

  /// The store accepted the change, but the current product stays in effect
  /// until its paid period ends; the server plan does not change yet.
  nextRenewal,
}

class StoreSubscriptionVerificationResult {
  const StoreSubscriptionVerificationResult({
    required this.purchase,
    required this.subscription,
    this.changeTiming = SubscriptionChangeTiming.immediate,
  });

  final StorePurchaseResult purchase;
  final SubscriptionStatusResult subscription;
  final SubscriptionChangeTiming changeTiming;

  factory StoreSubscriptionVerificationResult.fromJson(
    Map<String, Object?> json,
  ) {
    final purchase = json['purchase'];
    final subscription = json['subscription'];

    if (purchase is! Map<String, Object?>) {
      throw const ApiException('Store response is missing purchase data');
    }

    if (subscription is! Map<String, Object?>) {
      throw const ApiException('Store response is missing subscription data');
    }

    return StoreSubscriptionVerificationResult(
      purchase: StorePurchaseResult.fromJson(purchase),
      subscription: SubscriptionStatusResult.fromJson(subscription),
    );
  }
}
