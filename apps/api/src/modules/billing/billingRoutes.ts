import type { RequestHandler, Response, Router } from 'express';

import type { ServerConfig } from '../../config/env.js';
import { readAuthUser } from '../auth/authTypes.js';
import type { PostStore } from '../posts/postStore.js';
import { readUtcMonthBounds } from '../posts/postUsage.js';
import { readPlatformDailyLimitEntitlements } from '../posts/platformDailyPostLimits.js';
import {
  canSchedulePosts,
  canViewPostStats,
  maxProfileLinksByPlan,
  hasPaidProfileThemeMembership,
  monthlyAiCaptionGenerationLimits,
  maxExtraAccountSetsByPlan,
  maxScheduleAheadDaysByPlan,
  monthlyPostUnitLimits,
  readProfileThemeMembershipPlan,
  readSocialAccountEntitlements
} from '../subscriptions/subscriptionEntitlements.js';
import type {
  PaidSubscriptionPlan,
  SubscriptionPlan,
  SubscriptionStore
} from '../subscriptions/subscriptionStore.js';
import type { UserStore } from '../users/userStore.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { OwnerOperationBusyError } from '../account/ownerOperationQueue.js';
import { readPaidPlanRequest } from './billingService.js';
import {
  StorePurchaseVerificationError,
  buildBillingSubscriptionId,
  createMockStorePurchaseVerifier,
  type StorePurchaseRequest,
  type StorePurchaseVerifier
} from './storePurchaseService.js';
import {
  type AppleSignedNotificationDecoder,
  registerStoreNotificationRoutes
} from './storeNotificationRoutes.js';
import { createStoreNotificationSubscriptionHandler } from './storeNotificationSubscriptionHandler.js';
import type { MonthlyAddonStore } from './monthlyAddonStore.js';
import type { RealClipCaptionUsageStore } from '../captions/captionUsageStore.js';
import type { AuthUser } from '../auth/authTypes.js';
import { readOfferedExtraAccountSetProducts, type MemberExtraAccountSets } from './extraAccountSetRoutes.js';
import { readExtraAccountSetProduct } from './extraAccountSetCatalog.js';
import {
  buildFreeWelcomeSummary,
  createFreeWelcomeService,
  createInMemoryFreeWelcomeGrantStore,
  freeWelcomeCaptionMonthKey,
  readFreeWelcomePostAllowance,
  type FreeWelcomeService,
  type FreeWelcomeState,
  type FreeWelcomeSummary
} from '../freeWelcome/freeWelcomeGrant.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import {
  planSalesMessages,
  readMemberPlanSalesOrOpen,
  readPurchasePlan,
  readPurchaseSalesRefusal,
  type PlanSalesService
} from '../capacity/planSales.js';

const buildSubscriptionStatus = ({
  userId,
  plan,
  phoneVerified,
  usedPostsThisMonth,
  addonCredits,
  freeWelcome
}: {
  userId: string;
  plan: SubscriptionPlan;
  phoneVerified: boolean;
  usedPostsThisMonth: number;
  addonCredits: { postUnits: number; aiCaptions: number };
  freeWelcome: FreeWelcomeSummary;
}) => {
  // Basic (2026-12-07): the legacy fields keep meaning "what you can use
  // now", from the welcome grant while it is active and 0 otherwise;
  // usedPostsThisMonth counts the grant's window.
  const freeWelcomeActive = plan === 'BASIC' && freeWelcome.status === 'ACTIVE';
  // A plan without a monthly limit (none since 2026-12-09, when Business went
  // from unlimited to 700) would get null counts; posts are still counted in
  // usedPostsThisMonth.
  const baseMonthlyPostLimit = plan === 'BASIC'
    ? (freeWelcomeActive ? freeWelcome.postUnits : 0)
    : monthlyPostUnitLimits[plan];
  const monthlyPostLimit = baseMonthlyPostLimit;
  const requiresPhoneVerification = plan === 'BASIC' && !phoneVerified;
  const canUseFreePostQuota = freeWelcomeActive;
  const remainingPostsThisMonth =
    monthlyPostLimit === null
      ? null
      : plan === 'BASIC'
        ? (freeWelcomeActive ? freeWelcome.remainingPostUnits : 0)
        : Math.max(monthlyPostLimit - usedPostsThisMonth, 0);

  return {
    userId,
    plan,
    status: plan === 'BASIC' ? 'INACTIVE' : 'ACTIVE',
    maxProfileLinks: maxProfileLinksByPlan[plan],
    unlimitedPosts: monthlyPostLimit === null,
    monthlyPostLimit,
    baseMonthlyPostLimit,
    monthlyAiCaptionLimit: plan === 'BASIC'
      ? (freeWelcomeActive ? freeWelcome.aiCaptions : 0)
      : monthlyAiCaptionGenerationLimits[plan],
    addonPostUnits: addonCredits.postUnits,
    addonAiCaptions: addonCredits.aiCaptions,
    addonExpiresAt: null,
    addonCreditsExpire: false,
    availablePostUnits: remainingPostsThisMonth === null
      ? null
      : remainingPostsThisMonth + (plan !== 'BASIC' ? addonCredits.postUnits : 0),
    usedPostsThisMonth,
    remainingPostsThisMonth,
    phoneVerified,
    requiresPhoneVerification,
    canUseFreePostQuota,
    canSchedule: canSchedulePosts(plan),
    // Days ahead this plan may schedule (0 on Basic), so the app needs no
    // build when the numbers change (2026-12-09).
    maxScheduleAheadDays: maxScheduleAheadDaysByPlan[plan],
    canUseAiCaptions: plan !== 'BASIC' || freeWelcomeActive,
    canUseAnalytics: false,
    canUseAiAudioReview: false,
    canUseAiVideoReview: false,
    // Every plan, so the app can show the offer; NOT_APPLICABLE for paid.
    freeWelcome
  };
};

type BillingRoutesConfig = Pick<
  ServerConfig,
  | 'nodeEnv'
  | 'billingProvider'
  | 'billingBusinessEnabled'
  | 'socialMultiAccountEnabled'
  | 'postStatsSync'
  | 'revenueCatRestApiV1Key'
  | 'storeStarterMonthlyProductId'
  | 'storeProMonthlyProductId'
  | 'storeBusinessMonthlyProductId'
  | 'googlePlayNotificationAuthToken'
>;

const defaultBillingRoutesConfig: BillingRoutesConfig = {
  nodeEnv: 'development',
  billingProvider: 'mock',
  billingBusinessEnabled: false,
  revenueCatRestApiV1Key: undefined,
  storeStarterMonthlyProductId: 'postdee_starter_monthly',
  storeProMonthlyProductId: 'postdee_pro_monthly',
  storeBusinessMonthlyProductId: 'postdee_business_monthly',
  googlePlayNotificationAuthToken: undefined
};

type StorePurchaseRequestResult =
  | {
      ok: true;
      purchase: StorePurchaseRequest;
    }
  | {
      ok: false;
      message: string;
    };

const readRequiredString = (value: unknown) => {
  if (typeof value !== 'string') {
    return undefined;
  }

  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : undefined;
};

const readStorePurchaseRequest = (body: unknown): StorePurchaseRequestResult => {
  const payload = body && typeof body === 'object' ? (body as Record<string, unknown>) : {};
  const platform = payload.platform;
  const productId = readRequiredString(payload.productId);

  if (platform !== 'IOS' && platform !== 'ANDROID') {
    return {
      ok: false,
      message: 'platform must be IOS or ANDROID'
    };
  }

  if (!productId) {
    return {
      ok: false,
      message: 'productId is required'
    };
  }

  if (platform === 'ANDROID') {
    const purchaseToken = readRequiredString(payload.purchaseToken);

    if (!purchaseToken) {
      return {
        ok: false,
        message: 'purchaseToken is required for Android purchases'
      };
    }

    return {
      ok: true,
      purchase: {
        platform,
        productId,
        purchaseToken
      }
    };
  }

  const transactionId = readRequiredString(payload.transactionId);

  if (!transactionId) {
    return {
      ok: false,
      message: 'transactionId is required for iOS purchases'
    };
  }

  return {
    ok: true,
    purchase: {
      platform,
      productId,
      transactionId
    }
  };
};

const readPlanForProductId = (
  config: BillingRoutesConfig,
  productId: string
): PaidSubscriptionPlan | undefined => {
  if (productId === (config.storeBusinessMonthlyProductId ?? 'postdee_business_monthly')) {
    return 'BUSINESS';
  }
  if (productId === config.storeStarterMonthlyProductId) {
    return 'STARTER' as const;
  }

  if (productId === config.storeProMonthlyProductId) {
    return 'PRO' as const;
  }

  return undefined;
};

const readStorePurchaseVerifier = ({
  config,
  verifier
}: {
  config: BillingRoutesConfig;
  verifier?: StorePurchaseVerifier;
}) => {
  if (verifier) {
    return verifier;
  }

  if (config.billingProvider === 'mock' && config.nodeEnv !== 'production') {
    return createMockStorePurchaseVerifier();
  }

  return undefined;
};

// Prisma unique-constraint violation: another account already activated this
// exact purchase (billingSubscriptionId is @unique), i.e. a reused receipt.
const isUniqueConstraintViolation = (error: unknown) =>
  typeof error === 'object' &&
  error !== null &&
  'code' in error &&
  (error as { code?: unknown }).code === 'P2002';

const handleStorePurchaseError = (response: Response, error: unknown) => {
  if (error instanceof StorePurchaseVerificationError) {
    response.status(error.statusCode).json({
      status: 'error',
      code: error.code,
      message: error.message
    });
    return;
  }

  if (isUniqueConstraintViolation(error)) {
    response.status(409).json({
      status: 'error',
      code: 'PURCHASE_ALREADY_LINKED',
      message: 'This purchase is already linked to another account.'
    });
    return;
  }

  response.status(502).json({
    status: 'error',
    code: 'STORE_VERIFICATION_FAILED',
    message: 'Store purchase verification failed'
  });
};


export const registerBillingRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  userStore: UserStore,
  subscriptionStore: SubscriptionStore,
  postStore: PostStore,
  options: {
    config?: BillingRoutesConfig;
    storePurchaseVerifier?: StorePurchaseVerifier;
    appleSignedNotificationDecoder?: AppleSignedNotificationDecoder;
    monthlyAddonStore?: Pick<MonthlyAddonStore, 'readCredits'>;
    realClipCaptionUsageStore?: Pick<RealClipCaptionUsageStore, 'countAddonUsages'> &
      Partial<Pick<RealClipCaptionUsageStore, 'countForMonth'>>;
    // Basic's one-time welcome grant. Missing: an in-memory grant store
    // (tests and local runs); the app passes the shared service.
    freeWelcome?: FreeWelcomeService;
    billingAddonsEnabled?: boolean;
    // Paid extra account sets (extraAccountSetRoutes.ts). While they are on,
    // the subscription answer counts bought sets.
    readExtraAccountSets?: (authUser: AuthUser, plan: SubscriptionPlan) => Promise<MemberExtraAccountSets>;
    // SOCIAL_FREE_PLAN_PUBLISHER=postpeer: the platforms the free plan
    // includes, answered as `freePlanPlatforms` for every plan. Missing (the
    // switch off) leaves the field out.
    freePlanPlatforms?: readonly string[];
    // Plan sales limits (admin "capacity and sales" page). Missing: every
    // plan and extra sets are open, as before.
    planSales?: Pick<PlanSalesService, 'readForMember'>;
    now?: () => Date;
  } = {}
) => {
  const config = options.config ?? defaultBillingRoutesConfig;
  const freeWelcome = options.freeWelcome ??
    createFreeWelcomeService({ store: createInMemoryFreeWelcomeGrantStore() });
  // The status answer never fails on the grant: a failed read is reported
  // and answered as no usable grant (0 everywhere) until the next refresh.
  const readFreeWelcomeState = async (authUser: AuthUser, plan: SubscriptionPlan, now: Date): Promise<FreeWelcomeState> => {
    try {
      return await freeWelcome.read({ authUser, plan, now });
    } catch (error) {
      reportMonitoringError(error, { operation: 'billing.freeWelcome' });
      console.error('Free welcome grant read failed:', error instanceof Error ? error.message : error);
      return { status: 'NOT_APPLICABLE' };
    }
  };
  // The environment gate for new Business sales; businessPlanAvailable also
  // needs Business open for the member (planSales).
  const businessPlanOffered = config.billingBusinessEnabled === true &&
    config.billingProvider === 'revenuecat' && Boolean(config.revenueCatRestApiV1Key);
  const businessPlanUnavailable = { status: 'error', code: 'BUSINESS_PLAN_UNAVAILABLE',
    message: 'The Business subscription is not available for new purchases yet.' } as const;
  // A failed read counts every product as open (reported, never blocking).
  const readPlanSales = (purchasedPlan: SubscriptionPlan, operation: string) =>
    readMemberPlanSalesOrOpen(options.planSales, purchasedPlan, operation);

  router.post('/billing/purchase-readiness', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    const requested = readPurchasePlan(request.body?.plan);
    if (!requested.ok) {
      response.status(400).json({ status: 'error', code: 'PURCHASE_PLAN_INVALID', message: planSalesMessages.PURCHASE_PLAN_INVALID });
      return;
    }
    if (requested.plan === 'BUSINESS' && !businessPlanOffered) {
      response.status(409).json(businessPlanUnavailable);
      return;
    }
    await userStore.ensure(authUser);
    let purchased: SubscriptionPlan;
    if (subscriptionStore.getPurchasedPlan) {
      const effective = await subscriptionStore.getPlan(authUser);
      purchased = await subscriptionStore.getPurchasedPlan(authUser);
      if (effective !== purchased && request.body?.purchaseConfirmationProtocol !== 2) {
        response.status(409).json({ status: 'error', code: 'PURCHASE_READINESS_UNSUPPORTED',
          message: 'Update the app to confirm a purchase separately from trial access.' });
        return;
      }
    } else {
      purchased = await subscriptionStore.getPlan(authUser);
    }
    // Sales limits stop only new sign-ups; a purchase the store already
    // charged is never refused (webhooks, restore and resync are unchanged).
    const refusal = readPurchaseSalesRefusal({ plan: requested.plan, salesProtocol: request.body?.salesProtocol,
      purchasedPlan: purchased, sales: await readPlanSales(purchased, 'billing.planSales.readiness') });
    if (refusal?.code === 'BUSINESS_PLAN_UNAVAILABLE') {
      response.status(409).json(businessPlanUnavailable);
      return;
    }
    if (refusal) {
      response.status(409).json({ status: 'error', code: refusal.code, plan: refusal.plan, message: planSalesMessages[refusal.code] });
      return;
    }
    // Extra sets while they are on (2026-12-10): ready only while GET
    // /billing/extra-account-sets offers the member a quantity, and, when the
    // app names the store product (productId), only for one it offers. A
    // member at the cap is offered only quantities up to the one billed, so
    // it can lower but never raise. A failed read never blocks: the store's
    // answer is still recorded and counted as before.
    if (requested.plan === 'EXTRA_ACCOUNT_SETS' && options.readExtraAccountSets) {
      let offered: Array<{ productId: string }> | undefined;
      try {
        offered = readOfferedExtraAccountSetProducts(
          await options.readExtraAccountSets(authUser, await subscriptionStore.getPlan(authUser)));
      } catch (error) {
        reportMonitoringError(error, { operation: 'billing.extraSets.readiness' });
      }
      const named = request.body?.productId;
      const productId = named === undefined ? undefined : readExtraAccountSetProduct(named)?.productId ?? '';
      if (offered && (productId === undefined ? offered.length === 0
        : !offered.some((product) => product.productId === productId))) {
        response.status(409).json({ status: 'error', code: 'EXTRA_ACCOUNT_SETS_PRODUCT_UNAVAILABLE',
          message: 'This number of extra account sets is not available for your account right now.' });
        return;
      }
    }
    response.json({ status: 'ok', purchaseReady: true, preparationProtocol: 1,
      ...(requested.plan ? { plan: requested.plan } : {}) });
  });

  router.get('/billing/subscription', authMiddleware, async (_request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    // Retain legacy bootstrap during the additive readiness rollout. The
    // repository's final owner fence still prevents a deleted-owner revival.
    await userStore.ensure(authUser);
    const plan = await subscriptionStore.getPlan(authUser);
    const nowDate = options.now?.() ?? new Date();
    const now = nowDate.toISOString();
    // Basic: the welcome grant is claimed here the first time a verified
    // member is seen, and its usage counts inside the grant's window.
    const freeWelcomeState = await readFreeWelcomeState(authUser, plan, nowDate);
    const welcomeWindow = plan === 'BASIC' ? readFreeWelcomePostAllowance(freeWelcomeState).quotaWindow : undefined;
    const usedPostsThisMonth = plan !== 'BASIC'
      ? await postStore.countMonthlyPostUnits({ userId: authUser.id, now })
      : welcomeWindow
        ? await postStore.countMonthlyPostUnits({ userId: authUser.id, now, quotaWindow: welcomeWindow })
        : 0;
    const usedWelcomeCaptions = welcomeWindow && options.realClipCaptionUsageStore?.countForMonth
      ? await options.realClipCaptionUsageStore.countForMonth({ userId: authUser.id, monthKey: freeWelcomeCaptionMonthKey })
      : 0;
    const purchasedPlan = subscriptionStore.getPurchasedPlan ? await subscriptionStore.getPurchasedPlan(authUser) : plan;
    const [addonGrants, usedAddonPostUnits, usedAddonAiCaptions] = await Promise.all([
      options.monthlyAddonStore?.readCredits({ userId: authUser.id, now }),
      postStore.countAddonPostUnits({ userId: authUser.id }),
      options.realClipCaptionUsageStore?.countAddonUsages({ userId: authUser.id }) ?? 0
    ]);
    const extraSets = options.readExtraAccountSets ? await options.readExtraAccountSets(authUser, plan) : undefined;
    // Worked out for this member: a plan they already pay for stays open.
    const planSales = await readPlanSales(purchasedPlan, 'billing.planSales.subscription');

    response.json({
      status: 'ok',
      subscription: { ...buildSubscriptionStatus({
        userId: authUser.id,
        plan,
        phoneVerified: authUser.phoneVerified === true,
        usedPostsThisMonth,
        addonCredits: {
          postUnits: Math.max(0, (addonGrants?.postUnits ?? 0) - usedAddonPostUnits),
          aiCaptions: Math.max(0, (addonGrants?.aiCaptions ?? 0) - usedAddonAiCaptions)
        },
        freeWelcome: buildFreeWelcomeSummary(freeWelcomeState,
          { postUnits: usedPostsThisMonth, aiCaptions: usedWelcomeCaptions })
      }), businessPlanAvailable: businessPlanOffered && planSales.BUSINESS.open, businessPlanOffered, planSales,
      ...readSocialAccountEntitlements(plan, config.socialMultiAccountEnabled),
      // Only while extra sets are on: `socialAccountSets` then counts bought
      // sets too (it keeps its place in the answer).
      ...(extraSets?.enabled ? {
        socialAccountSets: extraSets.allowance.limit,
        socialAccountSetsIncluded: extraSets.allowance.included,
        socialAccountSetsBought: extraSets.allowance.bought,
        socialAccountSetsMax: extraSets.allowance.max,
        extraAccountSetsAvailable: extraSets.eligible,
        // The most extra sets each plan may buy (2026-12-09), for the plans page.
        extraAccountSetsByPlan: { ...maxExtraAccountSetsByPlan }
      } : {}),
      // Posts per connected account in any rolling 24 hours, every plan.
      ...readPlatformDailyLimitEntitlements(),
      ...(options.freePlanPlatforms ? { freePlanPlatforms: [...options.freePlanPlatforms] } : {}),
      canUsePremiumProfileThemes: hasPaidProfileThemeMembership(await readProfileThemeMembershipPlan(subscriptionStore, authUser)),
      // Post stats on Home (POST_STATS_SYNC): `enabled` is the switch,
      // `included` whether the plan includes them. canUseAnalytics stays false.
      postStats: { enabled: config.postStatsSync === 'on', included: canViewPostStats(plan) },
      monthlyQuotaResetsAt: readUtcMonthBounds(new Date(now)).end.toISOString(),
      ...(subscriptionStore.getPurchasedPlan ? { purchasedPlan } : {}) }
    });
  });

  router.post('/billing/mock-success', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    const paidPlanRequest = readPaidPlanRequest(request.body);

    if (config.nodeEnv === 'production' || config.billingProvider !== 'mock') {
      response.status(403).json({
        status: 'error',
        code: 'MOCK_BILLING_DISABLED',
        message: 'Mock billing activation is only available in local mock development'
      });
      return;
    }

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    if (!paidPlanRequest.ok) {
      response.status(400).json({
        status: 'error',
        message: paidPlanRequest.message
      });
      return;
    }

    if (paidPlanRequest.plan === 'BUSINESS' && config.billingBusinessEnabled !== true) {
      response.status(409).json({ status: 'error', code: 'BUSINESS_PLAN_UNAVAILABLE',
        message: 'The Business subscription is not available for new purchases yet.' });
      return;
    }

    await userStore.ensure(authUser);
    const subscription = await subscriptionStore.activatePlan(
      authUser,
      paidPlanRequest.plan,
      { currentPeriodEnd: null }
    );

    response.json({
      status: 'ok',
      subscription
    });
  });

  router.post('/billing/store/verify', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    const storePurchaseRequest = readStorePurchaseRequest(request.body);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    if (!storePurchaseRequest.ok) {
      response.status(400).json({
        status: 'error',
        message: storePurchaseRequest.message
      });
      return;
    }

    const plan = readPlanForProductId(config, storePurchaseRequest.purchase.productId);

    if (!plan) {
      response.status(400).json({
        status: 'error',
        message: 'productId must match a configured paid subscription store product'
      });
      return;
    }

    if (plan === 'BUSINESS' && (config.billingProvider !== 'mock' || config.nodeEnv === 'production')) {
      response.status(409).json({ status: 'error', code: 'BUSINESS_DIRECT_STORE_UNSUPPORTED',
        message: 'Business subscriptions require RevenueCat verification. Direct store verification is not supported.' });
      return;
    }

    const verifier = readStorePurchaseVerifier({
      config,
      verifier: options.storePurchaseVerifier
    });

    if (!verifier) {
      response.status(501).json({
        status: 'error',
        code: 'STORE_VERIFIER_NOT_CONFIGURED',
        message: 'Real Apple App Store / Google Play verification is not configured yet'
      });
      return;
    }

    try {
      const purchase = await verifier.verify(storePurchaseRequest.purchase);
      const billingSubscriptionId = buildBillingSubscriptionId(purchase);

      await userStore.ensure(authUser);
      const activateOptions = {
        ...(billingSubscriptionId ? { billingSubscriptionId } : {}),
        currentPeriodEnd: null
      };
      const subscription = await subscriptionStore.activatePlan(
        authUser,
        plan,
        activateOptions
      );

      response.json({
        status: 'ok',
        purchase,
        subscription
      });
    } catch (error) {
      if (error instanceof UploadSessionConflictError || error instanceof OwnerOperationBusyError) throw error;
      handleStorePurchaseError(response, error);
    }
  });

  registerStoreNotificationRoutes(
    router,
    createStoreNotificationSubscriptionHandler({ subscriptionStore }),
    {
      appleSignedNotificationDecoder: options.appleSignedNotificationDecoder,
      googlePlayNotificationAuthToken: config.googlePlayNotificationAuthToken
    }
  );
};
