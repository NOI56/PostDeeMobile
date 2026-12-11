import type { RequestHandler, Response, Router } from 'express';
import type { MonthlyAddonStore } from '../billing/monthlyAddonStore.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';

import type { TranscriptionProvider } from '../transcription/transcriptionProvider.js';
import { readAuthUser } from '../auth/authTypes.js';
import {
  MediaDownloadError,
  aiCaptionFrameMaxBytes,
  aiMediaDownloadMaxBytes,
  realClipCaptionClipMaxBytes,
  type AiMediaFetchOptions
} from '../storage/mediaDownload.js';
import { isStorageKeyOwnedByUser } from '../storage/storageKeyPolicy.js';
import {
  monthlyAiCaptionGenerationLimits,
  readPlanLabel,
  readRealClipCaptionMode
} from '../subscriptions/subscriptionEntitlements.js';
import type { SubscriptionPlan, SubscriptionStore } from '../subscriptions/subscriptionStore.js';
import type { UserStore } from '../users/userStore.js';
import type { PostStore } from '../posts/postStore.js';
import type { AuthUser } from '../auth/authTypes.js';
import {
  buildFreeWelcomeSummary,
  createFreeWelcomeService,
  createInMemoryFreeWelcomeGrantStore,
  freeWelcomeCaptionMonthKey,
  freeWelcomeUnavailableResponse,
  readFreeWelcomeCaptionLimit,
  readFreeWelcomePostAllowance,
  type FreeWelcomeService,
  type FreeWelcomeState
} from '../freeWelcome/freeWelcomeGrant.js';
import type { CaptionGenerator } from './captionGeneratorFactory.js';
import {
  generateLocalAffiliateCaption,
  generateLocalRealClipCaption,
  readRealClipPartOpenings,
  readRealClipPlatformCaptions,
  realClipCaptionCreditsPerChannel,
  realClipCaptionCreditsPerGeneration,
  validateCaptionKeywords,
  validateRealClipCaptionRequest,
  type RealClipCaptionResult,
  type RealClipCaptionTier
} from './captionService.js';
import {
  createInMemoryRealClipCaptionUsageStore,
  readCurrentRealClipCaptionMonthKey,
  type RealClipCaptionUsageReservation,
  type RealClipCaptionUsageStore
} from './captionUsageStore.js';
import type {
  GeneratedRealClipCaption,
  RealClipCaptionProvider,
  RealClipMediaLink,
  RealClipMediaPart
} from './realClipCaptionProvider.js';
import { CaptionInsufficientEvidenceError, realClipMediaSize } from './realClipCaptionProvider.js';
import { createCaptionRequestTrace } from './captionTrace.js';

// Matches the AI_CAPTION_MAX_CONCURRENT default (see ServerConfig).
const defaultMaxConcurrentMediaRequests = 3;
// A request that finds every media slot busy waits this long for one before
// answering AI_MEDIA_BUSY. A Standard caption usually takes 8-13 s, so a slot
// normally frees within the wait, and the wait counts against the request's
// own time budget. Waiting requests hold no media.
export const defaultMediaSlotWaitMs = 10_000;
// Upper bound on requests waiting for a slot in one process.
const maxMediaSlotWaiters = 50;
// Server budgets inside the app's limits: Standard answers within 60 s of the
// tap and Smart within 90 s, including the phone's upload time (owner,
// 2026-11-28; was 30 s / 60 s with 25 s / 50 s here).
export const defaultCaptionGenerationTimeoutMs = 55_000;
export const defaultSmartCaptionGenerationTimeoutMs = 85_000;
// The app counts its limit from the tap, so after preparing and uploading it
// may wait far less than the tier budget. It sends what is left as
// `clientTimeoutMs`; the server stops this much earlier, so the uncharged
// timeout reaches the phone instead of a charged answer it no longer reads.
// The margin covers the request and answer in transit and the refund.
export const captionClientResponseMarginMs = 3_000;
const readCaptionClientTimeoutMs = (value: unknown) =>
  typeof value === 'number' && Number.isFinite(value) && value > 0 ? value : undefined;
// The least time a generation needs once it holds a media slot (Standard AI
// work takes about 6-13 s). A request waits for a slot only while this much
// of its time would still be left, so it never takes a slot for work it
// cannot finish; otherwise a full queue answers AI_MEDIA_BUSY, uncharged.
// An app that says how long it waits (`clientTimeoutMs`) may wait for a slot
// as long as that allows; others keep the default wait (load review,
// 2026-11-28).
export const captionMinimumWorkMs: Record<RealClipCaptionTier, number> = { standard: 10_000, smart: 20_000 };

type CaptionInterruptionReason = 'timeout' | 'disconnected' | 'seller_cancelled';
const captionInterruptionMessages: Record<CaptionInterruptionReason, string> = {
  timeout: 'Caption generation timed out',
  disconnected: 'Caption client disconnected',
  seller_cancelled: 'Caption generation cancelled by the seller'
};

class CaptionRequestInterruptedError extends Error {
  constructor(readonly reason: CaptionInterruptionReason) {
    super(captionInterruptionMessages[reason]);
  }
}

const createCaptionRequestDeadline = (response: Response, timeoutMs: number) => {
  const controller = new AbortController();
  const startedAt = Date.now();
  const abort = (reason: CaptionInterruptionReason) => {
    if (controller.signal.aborted) return false;
    controller.abort(new CaptionRequestInterruptedError(reason));
    return true;
  };
  const timer = setTimeout(() => abort('timeout'), timeoutMs);
  const onClose = () => { if (!response.writableFinished) abort('disconnected'); };
  const dispose = () => {
    clearTimeout(timer);
    response.off('close', onClose);
    response.off('finish', dispose);
  };
  response.once('close', onClose);
  response.once('finish', dispose);
  return {
    signal: controller.signal,
    dispose,
    remainingMs: () => timeoutMs - (Date.now() - startedAt),
    // Only a generation still running can be cancelled: a time limit or a
    // closed connection that came first keeps its refund.
    cancelBySeller: () => !response.headersSent && abort('seller_cancelled'),
    // Race only provider/download/read work. A late result from an adapter
    // ignoring AbortSignal cannot continue into the next stage or charge again.
    run: async <T>(operation: () => Promise<T>): Promise<T> => {
      controller.signal.throwIfAborted();
      let onAbort!: () => void;
      const interrupted = new Promise<never>((_resolve, reject) => {
        // eslint-disable-next-line @typescript-eslint/prefer-promise-reject-errors -- forwards the abort reason unchanged
        onAbort = () => reject(controller.signal.reason);
        controller.signal.addEventListener('abort', onAbort, { once: true });
      });
      try { return await Promise.race([operation(), interrupted]); }
      finally { controller.signal.removeEventListener('abort', onAbort); }
    }
  };
};

const captionClientRequestIdPattern = /^[A-Za-z0-9_-]{16,64}$/;
const readCaptionClientRequestId = (value: unknown) =>
  typeof value === 'string' && captionClientRequestIdPattern.test(value) ? value : undefined;

type CaptionCancelQuota = { requestedCredits: number; chargedCredits: number; charged: boolean };
type CaptionCancelOutcome = { cancelled: false } | { cancelled: true; quota: CaptionCancelQuota };
const notCancelled: CaptionCancelOutcome = { cancelled: false };

export const captionCancelMemoryMs = 15 * 60 * 1000;

// Clip generations a seller can cancel by the id their app chose: those
// running now, plus ids seen by the generate route or cancelled before the
// paid request was sent, remembered for 15 minutes so one generation is never
// charged twice. It lives in this process only. Keys always include the
// account, so one account can never reach or detect another account's ids.
export const createCaptionCancelRegistry = (now: () => number = Date.now) => {
  const running = new Map<string, () => Promise<CaptionCancelOutcome>>();
  const remembered = new Map<string, { expiresAt: number; cancelled?: Promise<CaptionCancelOutcome> }>();
  // The id pattern has no newline, so the last newline splits a key uniquely.
  const keyOf = (userId: string, clientRequestId: string) => `${userId}\n${clientRequestId}`;
  const readRemembered = (key: string) => {
    const current = now();
    for (const [rememberedKey, entry] of remembered) {
      if (entry.expiresAt <= current) remembered.delete(rememberedKey);
    }
    return remembered.get(key);
  };
  return {
    // Records that the generate route saw this id. Answers true when a cancel
    // before sending already claimed it, so the generation must not run.
    markSeen: (userId: string, clientRequestId: string) => {
      const key = keyOf(userId, clientRequestId);
      const entry = readRemembered(key);
      if (entry?.cancelled) return true;
      if (!entry) remembered.set(key, { expiresAt: now() + captionCancelMemoryMs });
      return false;
    },
    register: (userId: string, clientRequestId: string, requestAbort: () => boolean) => {
      const key = keyOf(userId, clientRequestId);
      if (running.has(key)) return undefined;
      let settle: ((outcome: CaptionCancelOutcome) => void) | undefined;
      let waiting: Promise<CaptionCancelOutcome> | undefined;
      // A repeated cancel shares the first answer and never aborts twice.
      const cancel = () => waiting ??= requestAbort()
        ? new Promise<CaptionCancelOutcome>(resolve => { settle = resolve; })
        : Promise.resolve(notCancelled);
      running.set(key, cancel);
      return {
        settleCancelled: (quota: CaptionCancelQuota) => settle?.({ cancelled: true, quota }),
        // Whatever path the generation took, a waiting cancel never hangs.
        finish: () => {
          if (running.get(key) === cancel) running.delete(key);
          settle?.(notCancelled);
        }
      };
    },
    // `beforeSending` decides a cancel for a request the app says it never
    // sent. It runs at most once per remembered id: the pending decision is
    // stored before any await, so concurrent cancels share one charge.
    cancel: (userId: string, clientRequestId: string, beforeSending?: () => Promise<CaptionCancelOutcome>) => {
      const key = keyOf(userId, clientRequestId);
      const runningCancel = running.get(key);
      if (runningCancel) return runningCancel();
      const entry = readRemembered(key);
      if (entry?.cancelled) return entry.cancelled;
      if (!beforeSending || entry) return Promise.resolve(notCancelled);
      const cancelled = beforeSending();
      remembered.set(key, { expiresAt: now() + captionCancelMemoryMs, cancelled });
      // A failed decision charged nothing durable, so a retry may decide again.
      cancelled.catch(() => { if (remembered.get(key)?.cancelled === cancelled) remembered.delete(key); });
      return cancelled;
    }
  };
};

const sendMediaBusyResponse = (response: Response) => {
  response.set('Retry-After', '1').status(503).json({
    status: 'error',
    code: 'AI_MEDIA_BUSY',
    message: 'AI caption is busy right now. Please try again in a moment.'
  });
};

const sendForbiddenMediaKeyResponse = (response: Response) => {
  response.status(403).json({
    status: 'error',
    code: 'MEDIA_KEY_FORBIDDEN',
    message: 'Selected media does not belong to the authenticated user'
  });
};

const releaseFailedCaptionUsage = async (
  store: RealClipCaptionUsageStore,
  reservation?: RealClipCaptionUsageReservation
) => {
  if (!reservation?.ok) return false;
  try {
    if (reservation.records && reservation.records.length > 1) {
      return store.releaseMany ? await store.releaseMany(reservation.records) : false;
    }
    return store.release ? await store.release(reservation.record) : false;
  } catch (error) {
    console.error('Could not release failed AI caption usage:', error);
    return false;
  }
};

// Keeps the frames that fit next to the main media in Gemini's inline request
// budget, dropping from the end. Missing (oversized) frames are skipped. Each
// kept frame keeps its index in selectedFrameKeys, so its time in the clip
// (selectedFrameSeconds) still matches it.
const fitFramesToInlineBudget = (frames: Array<RealClipMediaPart | undefined>, mainMediaBytes: number) => {
  const fitted: Array<{ frame: RealClipMediaPart; index: number }> = [];
  let total = mainMediaBytes;
  for (const [index, frame] of frames.entries()) {
    if (!frame) continue;
    if (total + frame.data.length > realClipCaptionClipMaxBytes) break;
    total += frame.data.length;
    fitted.push({ frame, index });
  }
  return fitted;
};

const readUsageAfterFallback = async (
  store: RealClipCaptionUsageStore,
  input: { userId: string; monthKey: string },
  released: boolean,
  reservedCount: number
) => {
  if (!released) return { usedThisMonth: reservedCount };
  try {
    return { usedThisMonth: await store.countForMonth(input) };
  } catch (error) {
    // The refund is already committed. Keep the caption usable and show the
    // last known conservative count until the next subscription refresh.
    console.error('Could not refresh AI caption usage after refund:', error);
    return { usedThisMonth: reservedCount, usageRefreshPending: true };
  }
};

const sendMediaDownloadErrorResponse = (response: Response, error: MediaDownloadError) => {
  response.status(error.statusCode).json({
    status: 'error',
    code: error.code,
    message: error.message
  });
};

const sendQuotaReachedResponse = ({
  response,
  plan,
  limit,
  usedThisMonth,
  addonRemaining,
  requiredCredits
}: {
  response: Response;
  plan: Parameters<typeof readPlanLabel>[0];
  limit: number;
  usedThisMonth: number;
  addonRemaining: number;
  requiredCredits: number;
}) => {
  const remainingThisMonth = Math.max(limit - usedThisMonth, 0);
  response.status(429).json({
    status: 'error',
    code: 'AI_CAPTION_QUOTA_REACHED',
    message: `${readPlanLabel(plan)} has insufficient AI caption credits for this generation (${requiredCredits} required)`,
    quota: {
      limit,
      usedThisMonth,
      remainingThisMonth,
      addonRemaining,
      availableGenerations: remainingThisMonth + addonRemaining,
      requiredCredits
    }
  });
};

const sendKeywordCaptionQuotaReachedResponse = ({
  response,
  plan,
  limit,
  usedThisMonth
}: {
  response: Response;
  plan: Parameters<typeof readPlanLabel>[0];
  limit: number;
  usedThisMonth: number;
}) => {
  response.status(429).json({
    status: 'error',
    code: 'AI_CAPTION_QUOTA_REACHED',
    message: `${readPlanLabel(plan)} is limited to ${limit} AI caption generations per month`,
    quota: {
      limit,
      usedThisMonth,
      remainingThisMonth: 0,
      addonRemaining: 0,
      availableGenerations: 0
    }
  });
};

const readCleanupKeys = ({
  videoS3Key,
  selectedFrameKeys,
  mode,
  deleteAfterUse
}: {
  videoS3Key: string;
  selectedFrameKeys: string[];
  mode: string;
  deleteAfterUse: boolean;
}) => {
  if (!deleteAfterUse) {
    return [];
  }

  return [
    ...new Set([
      videoS3Key,
      ...(mode === 'AUDIO_WITH_FRAMES' ? selectedFrameKeys : [])
    ])
  ];
};

export const registerCaptionRoutes = (
  router: Router,
  generator: CaptionGenerator,
  authMiddleware: RequestHandler,
  subscriptionStore: SubscriptionStore,
  transcriptionProvider?: TranscriptionProvider,
  realClipCaptionUsageStore: RealClipCaptionUsageStore = createInMemoryRealClipCaptionUsageStore(),
  realClipCaptionProvider?: RealClipCaptionProvider,
  fetchClipMedia?: (videoS3Key: string, options?: AiMediaFetchOptions) => Promise<RealClipMediaPart>,
  deleteClipMedia?: (videoS3Key: string) => Promise<void>,
  userStore?: UserStore,
  options: {
    monthlyAddonStore?: Pick<MonthlyAddonStore, 'readCredits'>;
    billingAddonsEnabled?: boolean;
    now?: () => Date;
    maxConcurrentMediaRequests?: number;
    // How long a request waits for a busy media slot (default 10 s; 0 = refuse at once).
    mediaSlotWaitMs?: number;
    captionGenerationTimeoutMs?: number;
    smartCaptionGenerationTimeoutMs?: number;
    // Smart captions stay hidden and rejected until an operator enables them.
    smartCaptionsEnabled?: boolean;
    // Given only with AI_CAPTION_MEDIA_INPUT=url: the clip goes to Gemini as
    // a signed link instead of downloaded bytes. Frames stay inline.
    linkClipMedia?: (videoS3Key: string, options?: AiMediaFetchOptions) => Promise<RealClipMediaLink>;
    // The tiers that use `linkClipMedia` (default: every tier); the others
    // download the clip as in inline mode (captionClipLinks.ts).
    linkClipTiers?: readonly RealClipCaptionTier[];
    // Basic's one-time welcome grant: its AI caption credits (Standard 1,
    // Smart 2, never add-on credits). Missing: an in-memory grant store
    // (tests and local runs); the app passes the shared service.
    freeWelcome?: FreeWelcomeService;
    // Post units used inside the grant's window, for the `freeWelcome`
    // object of GET /captions/quota. Missing: 0.
    postStore?: Pick<PostStore, 'countMonthlyPostUnits'>;
  } = {}
) => {
  const freeWelcome = options.freeWelcome ??
    createFreeWelcomeService({ store: createInMemoryFreeWelcomeGrantStore() });
  // The grant row points at the User row, so a verified member's account
  // exists before a claim; a deleted owner is refused by ensure as before.
  const readBasicFreeWelcome = async (authUser: AuthUser, now: Date) => {
    if (authUser.phoneVerified === true) await userStore?.ensure(authUser);
    return freeWelcome.read({ authUser, plan: 'BASIC', now });
  };
  const reportFreeWelcomeFailure = (error: unknown) => {
    reportMonitoringError(error, { operation: 'captions.freeWelcome' });
    console.error('Free welcome grant read failed:', error instanceof Error ? error.message : error);
  };
  const smartCaptionsEnabled = options.smartCaptionsEnabled ?? false;
  const readCaptionTiers = () => [
    { id: 'standard' as const, creditsPerGeneration: realClipCaptionCreditsPerGeneration.standard,
      creditsPerChannel: realClipCaptionCreditsPerChannel.standard, enabled: true },
    { id: 'smart' as const, creditsPerGeneration: realClipCaptionCreditsPerGeneration.smart,
      creditsPerChannel: realClipCaptionCreditsPerChannel.smart, enabled: smartCaptionsEnabled }
  ];
  const readGenerationTimeoutMs = (tier: RealClipCaptionTier) => tier === 'smart'
    ? options.smartCaptionGenerationTimeoutMs ?? defaultSmartCaptionGenerationTimeoutMs
    : options.captionGenerationTimeoutMs ?? defaultCaptionGenerationTimeoutMs;
  // Both Gemini and legacy transcription hold media in this shared process.
  // Admit only a few requests at once, before downloading or reserving usage.
  const maxConcurrentMediaRequests = options.maxConcurrentMediaRequests ?? defaultMaxConcurrentMediaRequests;
  const mediaSlotWaitMs = Math.max(0, options.mediaSlotWaitMs ?? defaultMediaSlotWaitMs);
  let activeMediaRequests = 0;
  // First come, first served: a released slot passes straight to the oldest
  // waiter, so a new request can never take it ahead of one already waiting.
  const mediaSlotWaiters: Array<() => void> = [];
  const createMediaSlotRelease = () => {
    let released = false;
    return () => {
      if (released) return;
      released = true;
      const next = mediaSlotWaiters.shift();
      if (next) next();
      else activeMediaRequests -= 1;
    };
  };
  // Resolves with the slot's release, or undefined when none frees within
  // `waitMs`. Rejects with the signal's reason if the request ends while waiting.
  const acquireMediaSlot = (signal: AbortSignal, waitMs: number): Promise<(() => void) | undefined> => {
    signal.throwIfAborted();
    if (activeMediaRequests < maxConcurrentMediaRequests) {
      activeMediaRequests += 1;
      return Promise.resolve(createMediaSlotRelease());
    }
    if (waitMs <= 0 || mediaSlotWaiters.length >= maxMediaSlotWaiters) return Promise.resolve(undefined);
    return new Promise((resolve, reject) => {
      const leaveQueue = () => {
        clearTimeout(timer);
        signal.removeEventListener('abort', onAbort);
        const index = mediaSlotWaiters.indexOf(grant);
        if (index >= 0) mediaSlotWaiters.splice(index, 1);
      };
      const grant = () => { leaveQueue(); resolve(createMediaSlotRelease()); };
      // eslint-disable-next-line @typescript-eslint/prefer-promise-reject-errors -- forwards the abort reason unchanged
      const onAbort = () => { leaveQueue(); reject(signal.reason); };
      const timer = setTimeout(() => { leaveQueue(); resolve(undefined); }, waitMs);
      signal.addEventListener('abort', onAbort, { once: true });
      mediaSlotWaiters.push(grant);
    });
  };
  const captionCancels = createCaptionCancelRegistry(() => (options.now?.() ?? new Date()).getTime());
  // One generation's price, monthly credits first and then purchased credits.
  // Basic's welcome pool (`includeAddons: false`) never takes add-on credits.
  const reserveGenerationCredits = (input: {
    userId: string; monthKey: string; limit: number; credits: number; now: string; includeAddons: boolean;
  }) =>
    realClipCaptionUsageStore.reserve({
      userId: input.userId,
      monthKey: input.monthKey,
      limit: input.limit,
      ...(input.credits > 1 ? { units: input.credits } : {}),
      ...(input.includeAddons ? { includeMonthlyAddons: true } : { lockActiveOwner: true }),
      now: input.now
    });
  // Where one generation is charged: the plan's month and add-on credits, or
  // Basic's welcome grant.
  const readChargePool = (plan: SubscriptionPlan, now: string, welcome: FreeWelcomeState | undefined) => welcome
    ? { monthKey: freeWelcomeCaptionMonthKey, limit: readFreeWelcomeCaptionLimit(welcome), includeAddons: false }
    : { monthKey: readCurrentRealClipCaptionMonthKey(new Date(now)), limit: monthlyAiCaptionGenerationLimits[plan],
        includeAddons: true };
  // The seller confirmed the shown price before the paid request left the
  // phone. Charge it only when that price is the current one for an available
  // tier on a plan with AI captions, and the account has the credits.
  const chargeCancelBeforeSending = async (
    authUser: NonNullable<ReturnType<typeof readAuthUser>>,
    body: Record<string, unknown>
  ): Promise<CaptionCancelOutcome> => {
    const tier: RealClipCaptionTier | undefined = body.captionTier === undefined ? 'standard'
      : body.captionTier === 'standard' || body.captionTier === 'smart' ? body.captionTier : undefined;
    const price = tier ? realClipCaptionCreditsPerGeneration[tier] : 0;
    const reserveConfirmedPrice = async () => {
      if (!tier || (tier === 'smart' && !smartCaptionsEnabled)) return false;
      if (body.pricingModel !== 'per_generation' || body.expectedCredits !== price) return false;
      const plan = await subscriptionStore.getPlan(authUser);
      const nowDate = options.now?.() ?? new Date();
      let welcome: FreeWelcomeState | undefined;
      if (plan === 'BASIC') {
        try {
          welcome = await readBasicFreeWelcome(authUser, nowDate);
        } catch (error) {
          // Unconfirmed grant: nothing is charged.
          reportFreeWelcomeFailure(error);
          return false;
        }
      }
      if (!readRealClipCaptionMode(plan, welcome?.status === 'ACTIVE')) return false;
      const now = nowDate.toISOString();
      await userStore?.ensure(authUser);
      const reservation = await reserveGenerationCredits({ userId: authUser.id,
        ...readChargePool(plan, now, welcome), credits: price, now });
      return reservation.ok;
    };
    const charged = await reserveConfirmedPrice();
    const chargedCredits = charged ? price : 0;
    // Operations log without account or request ids.
    console.info('AI caption cancel trace', JSON.stringify({ tier: tier ?? 'unknown', started: false, chargedCredits }));
    return { cancelled: true, quota: { requestedCredits: price, chargedCredits, charged } };
  };
  const readAddonRemaining = async (userId: string, now: string) => {
    const [grants, used] = await Promise.all([
      options.monthlyAddonStore?.readCredits({ userId, now }),
      realClipCaptionUsageStore.countAddonUsages({ userId })
    ]);
    return Math.max(0, (grants?.aiCaptions ?? 0) - used);
  };
  const readFinalAddonRemaining = async (userId: string, now: string, fallback: number) => {
    try { return await readAddonRemaining(userId, now); }
    catch { return Math.max(0, fallback); }
  };
  router.get('/captions/quota', authMiddleware, async (_request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    const plan = await subscriptionStore.getPlan(authUser);
    const nowDate = options.now?.() ?? new Date();
    const now = nowDate.toISOString();
    if (plan === 'BASIC') {
      // Basic: the welcome grant's credits only, never add-on credits.
      let welcome: FreeWelcomeState;
      try {
        welcome = await readBasicFreeWelcome(authUser, nowDate);
      } catch (error) {
        reportFreeWelcomeFailure(error);
        welcome = { status: 'NOT_APPLICABLE' };
      }
      const window = readFreeWelcomePostAllowance(welcome).quotaWindow;
      const [usedWelcome, usedPostUnits] = window ? await Promise.all([
        realClipCaptionUsageStore.countForMonth({ userId: authUser.id, monthKey: freeWelcomeCaptionMonthKey }),
        options.postStore?.countMonthlyPostUnits({ userId: authUser.id, now, quotaWindow: window }) ?? 0
      ]) : [0, 0];
      const summary = buildFreeWelcomeSummary(welcome, { postUnits: usedPostUnits, aiCaptions: usedWelcome });
      response.set('Cache-Control', 'no-store').json({
        status: 'ok',
        plan,
        quota: {
          limit: readFreeWelcomeCaptionLimit(welcome),
          usedThisMonth: usedWelcome,
          remainingThisMonth: summary.remainingAiCaptions,
          addonRemaining: 0,
          availableGenerations: summary.remainingAiCaptions,
          ...(welcome.status === 'ACTIVE' ? { expiresAt: welcome.grant.expiresAt } : {})
        },
        captionPricingModel: 'per_generation',
        captionTiers: readCaptionTiers(),
        freeWelcome: summary
      });
      return;
    }
    const monthKey = readCurrentRealClipCaptionMonthKey(new Date(now));
    const limit = monthlyAiCaptionGenerationLimits[plan];
    const [usedThisMonth, addonRemaining] = await Promise.all([
      realClipCaptionUsageStore.countForMonth({ userId: authUser.id, monthKey }),
      readAddonRemaining(authUser.id, now)
    ]);
    const remainingThisMonth = Math.max(limit - usedThisMonth, 0);

    response.set('Cache-Control', 'no-store').json({
      status: 'ok',
      plan,
      quota: {
        limit,
        usedThisMonth,
        remainingThisMonth,
        addonRemaining,
        availableGenerations: remainingThisMonth + addonRemaining
      },
      captionPricingModel: 'per_generation',
      captionTiers: readCaptionTiers()
    });
  });

  router.post('/captions/generate', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    const plan = await subscriptionStore.getPlan(authUser);

    if (plan === 'BASIC') {
      response.status(402).json({
        status: 'error',
        code: 'PRO_REQUIRED',
        message: 'AI Caption Assistant requires a paid plan'
      });
      return;
    }

    const validation = validateCaptionKeywords(request.body?.keywords);

    if (!validation.ok) {
      response.status(400).json({
        status: 'error',
        message: validation.message
      });
      return;
    }

    const now = (options.now?.() ?? new Date()).toISOString();
    const monthKey = readCurrentRealClipCaptionMonthKey(new Date(now));
    const baseLimit = monthlyAiCaptionGenerationLimits[plan];
    const includeMonthlyAddons = true;
    const addonRemaining = await readAddonRemaining(authUser.id, now);
    const limit = baseLimit;
    await userStore?.ensure(authUser);
    const reservation = await realClipCaptionUsageStore.reserve({
      userId: authUser.id,
      monthKey,
      limit: baseLimit,
      ...(includeMonthlyAddons ? { includeMonthlyAddons: true, now } : {})
    });

    if (!reservation.ok) {
      sendKeywordCaptionQuotaReachedResponse({
        response,
        plan,
        limit,
        usedThisMonth: reservation.usedThisMonth
      });
      return;
    }

    let caption;
    let isFallback = false;
    let releasedFallbackUsage = false;

    try {
      caption = await generator.generate(validation.keywords);
    } catch (error) {
      reportMonitoringError(error, { operation: 'captions.provider' });
      // Fall back to the local template caption so a transient provider
      // outage (e.g. Gemini returning 503 under high demand) still returns a
      // usable caption instead of surfacing a 500 to the user. Log it so a
      // persistently broken provider/key is visible in ops and Sentry
      // instead of silently degrading to template captions forever.
      console.error(
        'Caption generation failed; using local fallback:',
        error instanceof Error ? error.message : error
      );
      caption = generateLocalAffiliateCaption(validation.keywords);
      isFallback = true;
      releasedFallbackUsage = await releaseFailedCaptionUsage(realClipCaptionUsageStore, reservation);
    }

    const finalUsage = await readUsageAfterFallback(realClipCaptionUsageStore,
      { userId: authUser.id, monthKey }, releasedFallbackUsage, reservation.usedThisMonth);
    const finalAddonRemaining = await readFinalAddonRemaining(authUser.id, now,
      addonRemaining - (reservation.record.usesAddonCredit && !releasedFallbackUsage ? 1 : 0));
    response.json({
      status: 'ok',
      ...caption,
      ...(isFallback ? { isFallback: true } : {}),
      quota: {
        limit,
        ...finalUsage,
        remainingThisMonth: Math.max(limit - finalUsage.usedThisMonth, 0),
        addonRemaining: finalAddonRemaining,
        availableGenerations: Math.max(limit - finalUsage.usedThisMonth, 0) + finalAddonRemaining,
        ...(isFallback ? { charged: !releasedFallbackUsage } : {})
      }
    });
  });

  router.post('/captions/generate-from-clip', authMiddleware, async (request, response) => {
    // The app's remaining time counts from when its request arrived here.
    const receivedAt = Date.now();
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    const clientRequestId = readCaptionClientRequestId(request.body?.clientRequestId);
    // Recorded before any await, so a cancel can never charge this id as unsent.
    const cancelledBeforeSending = clientRequestId ? captionCancels.markSeen(authUser.id, clientRequestId) : false;
    const plan = await subscriptionStore.getPlan(authUser);
    // Basic: allowed only while its welcome grant is active.
    let welcome: FreeWelcomeState | undefined;
    if (plan === 'BASIC') {
      try {
        welcome = await readBasicFreeWelcome(authUser, options.now?.() ?? new Date());
      } catch (error) {
        // Fail closed: no AI work or charge without a confirmed grant.
        reportFreeWelcomeFailure(error);
        response.status(503).json(freeWelcomeUnavailableResponse);
        return;
      }
    }
    const mode = readRealClipCaptionMode(plan, welcome?.status === 'ACTIVE');

    if (!mode) {
      response.status(402).json({
        status: 'error',
        code: 'PAID_PLAN_REQUIRED',
        message: 'AI caption from a real clip requires Starter or Pro',
        ...(welcome ? { freeWelcomeStatus: welcome.status } : {})
      });
      return;
    }

    const validation = validateRealClipCaptionRequest(request.body);

    if (!validation.ok) {
      response.status(400).json({
        status: 'error',
        ...('code' in validation ? { code: validation.code } : {}),
        message: validation.message
      });
      return;
    }

    if (
      !isStorageKeyOwnedByUser({
        videoS3Key: validation.request.videoS3Key,
        userId: authUser.id
      })
    ) {
      sendForbiddenMediaKeyResponse(response);
      return;
    }

    if (
      mode === 'AUDIO_WITH_FRAMES' &&
      validation.request.selectedFrameKeys.some(
        (videoS3Key) => !isStorageKeyOwnedByUser({ videoS3Key, userId: authUser.id })
      )
    ) {
      sendForbiddenMediaKeyResponse(response);
      return;
    }

    const cleanupKeys = readCleanupKeys({
      videoS3Key: validation.request.videoS3Key,
      selectedFrameKeys: validation.request.selectedFrameKeys,
      mode,
      deleteAfterUse: validation.request.deleteAfterUse
    });
    let cleanupPromise: Promise<void> | undefined;
    const cleanupRequestedMedia = () => cleanupPromise ??= (async () => {
      if (!deleteClipMedia || cleanupKeys.length === 0) {
        return;
      }

      const cleanup = Promise.allSettled(
        cleanupKeys.map((videoS3Key) => Promise.resolve().then(() => deleteClipMedia(videoS3Key)))
      ).then(results => {
        for (const result of results) {
          if (result.status === 'rejected') {
            console.error(
              'AI caption media cleanup failed:',
              result.reason instanceof Error ? result.reason.message : result.reason
            );
          }
        }
      });
      let timer!: ReturnType<typeof setTimeout>;
      try {
        await Promise.race([cleanup, new Promise<void>(resolve => { timer = setTimeout(resolve, 5000); })]);
      } finally { clearTimeout(timer); }
    })();

    const captionTier: RealClipCaptionTier = validation.request.captionTier ?? 'standard';
    if (captionTier === 'smart' && !smartCaptionsEnabled) {
      await cleanupRequestedMedia();
      response.status(409).json({
        status: 'error',
        code: 'AI_CAPTION_TIER_UNAVAILABLE',
        message: 'Smart AI captions are not available right now. Please use Standard.',
        quota: { chargedCredits: 0 }
      });
      return;
    }

    // Price belongs to the whole generation, not its number of variants. An
    // installed client can confirm its former exact quote, but is charged only
    // the lower current price. Explicit new quotes must match exactly; arbitrary
    // overpayments and unknown pricing models never authorize a debit.
    const requiredCredits = realClipCaptionCreditsPerGeneration[captionTier];
    const legacyRequiredCredits = (validation.request.platforms?.length ?? 1) * realClipCaptionCreditsPerChannel[captionTier];
    const pricingModel: unknown = request.body?.pricingModel;
    const expectedCredits: unknown = request.body?.expectedCredits;
    const knownPricingModel = pricingModel === undefined || pricingModel === 'per_generation';
    const confirmedCurrentPrice = expectedCredits === requiredCredits;
    const confirmedLegacyPrice = pricingModel === undefined && expectedCredits === legacyRequiredCredits;
    const implicitStandardPrice = pricingModel === undefined && expectedCredits === undefined && requiredCredits === 1;
    if (!knownPricingModel || !(confirmedCurrentPrice || confirmedLegacyPrice || implicitStandardPrice)) {
      await cleanupRequestedMedia();
      response.status(409).json({
        status: 'error',
        code: 'AI_CAPTION_COST_CONFIRMATION_REQUIRED',
        message: 'Please update the app to confirm the AI caption credit cost.',
        quota: { requiredCredits, chargedCredits: 0 }
      });
      return;
    }

    // The seller already paid for this generation by cancelling it before the
    // app sent it; running it now would charge a second time.
    if (cancelledBeforeSending) {
      await cleanupRequestedMedia();
      response.status(409).json({
        status: 'error',
        code: 'CAPTION_GENERATION_CANCELLED',
        message: 'Caption generation was cancelled.',
        quota: { requestedCredits: requiredCredits, chargedCredits: 0, charged: false }
      });
      return;
    }

    const now = (options.now?.() ?? new Date()).toISOString();
    // Basic's welcome pool, or the plan's month plus add-on credits.
    const chargePool = readChargePool(plan, now, welcome);
    const monthKey = chargePool.monthKey;
    const baseLimit = chargePool.limit;
    const readGenerationAddonRemaining = (fallback: number) => chargePool.includeAddons
      ? readFinalAddonRemaining(authUser.id, now, fallback) : Promise.resolve(0);
    const addonRemaining = chargePool.includeAddons ? await readAddonRemaining(authUser.id, now) : 0;
    const limit = baseLimit;
    const usedThisMonth = await realClipCaptionUsageStore.countForMonth({
      userId: authUser.id,
      monthKey
    });

    if (Math.max(limit - usedThisMonth, 0) + addonRemaining < requiredCredits) {
      await cleanupRequestedMedia();
      sendQuotaReachedResponse({
        response,
        plan,
        limit,
        usedThisMonth,
        addonRemaining,
        requiredCredits
      });
      return;
    }

    let caption: GeneratedRealClipCaption | RealClipCaptionResult;
    let reservation: RealClipCaptionUsageReservation | undefined;
    let isFallback = false;
    let releasedFallbackUsage = false;
    let fallbackReason: 'INSUFFICIENT_EVIDENCE' | 'PROVIDER_UNAVAILABLE' | undefined;
    // Set when the route refused the generation (media busy, no credits) before
    // any AI work; a cancel landing during that answer charges nothing.
    let refusedBeforeWork = false;
    const clientTimeoutMs = readCaptionClientTimeoutMs(request.body?.clientTimeoutMs);
    const tierTimeoutMs = readGenerationTimeoutMs(captionTier);
    // Never longer than the tier budget; at least 1 ms so an app that is
    // already out of time gets the uncharged timeout at once.
    const generationTimeoutMs = clientTimeoutMs === undefined ? tierTimeoutMs : Math.max(1, Math.min(
      tierTimeoutMs, Math.floor(clientTimeoutMs - captionClientResponseMarginMs - (Date.now() - receivedAt))));
    const deadline = createCaptionRequestDeadline(response, generationTimeoutMs);
    const reserveThisGeneration = () => reserveGenerationCredits({
      userId: authUser.id, monthKey, limit: baseLimit, credits: requiredCredits, now,
      includeAddons: chargePool.includeAddons
    });
    const cancelEntry = clientRequestId
      ? captionCancels.register(authUser.id, clientRequestId, deadline.cancelBySeller) : undefined;
    const clipParts = validation.request.parts;
    const trace = createCaptionRequestTrace({ tier: captionTier, mode, channels: validation.request.platforms?.length ?? 1,
      deadlineMs: generationTimeoutMs, ...(clientTimeoutMs === undefined ? {} : { clientTimeoutMs: Math.floor(clientTimeoutMs) }),
      ...(clipParts ? { clipSeconds: Math.max(...clipParts.map((part) => part.endSeconds)) } : {}) });
    response.once('close', () => trace.log(response.statusCode, response.writableFinished));
    // A full queue is waited out only while the AI work could still finish
    // afterwards. An app that sent its time may use all of it for the queue;
    // without it the default wait still caps the queue.
    const takeMediaSlot = async () => {
      const latestUseful = deadline.remainingMs() - captionMinimumWorkMs[captionTier];
      const waitMs = clientTimeoutMs === undefined ? Math.min(mediaSlotWaitMs, latestUseful) : latestUseful;
      const waitStartedAt = Date.now();
      const release = await acquireMediaSlot(deadline.signal, waitMs);
      trace.slotWaited(Date.now() - waitStartedAt);
      return release;
    };
    const handleInterruption = async (error: unknown) => {
      if (!(error instanceof CaptionRequestInterruptedError)) return false;
      trace.setOutcome(error.reason === 'disconnected' ? 'client_closed' : error.reason);
      // The seller confirmed paying for work the AI already started. Every
      // other interruption is outside their choice and is refunded.
      if (error.reason !== 'seller_cancelled' && !releasedFallbackUsage) {
        releasedFallbackUsage = await releaseFailedCaptionUsage(realClipCaptionUsageStore, reservation);
      }
      // The confirmed price applies even before the AI started, so a cancel
      // that lands before the reservation reserves it here. The provider is
      // never called afterwards.
      if (error.reason === 'seller_cancelled' && !reservation && !releasedFallbackUsage && !refusedBeforeWork) {
        try {
          await userStore?.ensure(authUser);
          const cancelReservation = await reserveThisGeneration();
          if (cancelReservation.ok) reservation = cancelReservation;
        } catch (reserveError) {
          console.error('Could not reserve credits for a cancelled AI caption:',
            reserveError instanceof Error ? reserveError.message : reserveError);
        }
      }
      // Deleting temporary media is best effort and must not hold a timed-out
      // request or its account operation ticket open behind a stuck storage API.
      void cleanupRequestedMedia();
      deadline.dispose();
      const charged = Boolean(reservation?.ok && !releasedFallbackUsage);
      const quota = { requestedCredits: requiredCredits, chargedCredits: charged ? requiredCredits : 0, charged };
      if (error.reason === 'disconnected') {
        // End the handler even with a dead socket: owner-operation lifetime is
        // released by end/finish only after the reservation refund has settled.
        if (charged) response.status(500);
        response.end();
      } else if (error.reason === 'seller_cancelled') {
        cancelEntry?.settleCancelled(quota);
        // Below 500, so the account's operation ticket is released at once.
        response.status(409).json({ status: 'error', code: 'CAPTION_GENERATION_CANCELLED',
          message: 'Caption generation was cancelled.', quota });
      } else {
        response.status(504).json({ status: 'error', code: 'CAPTION_GENERATION_TIMEOUT',
          message: 'Caption generation took too long. Please try again.', quota });
      }
      return true;
    };
    const reserveUsageOrRespond = async () => {
      deadline.signal.throwIfAborted();
      if (reservation) {
        return reservation;
      }

      await userStore?.ensure(authUser);
      deadline.signal.throwIfAborted();
      const nextReservation = await reserveThisGeneration();

      // Do not race a durable reservation: if its write completes after the
      // deadline, retain its exact rows so the caller can refund before ending.
      if (nextReservation.ok) reservation = nextReservation;
      // A refused reservation was already this generation's charge decision.
      if (!nextReservation.ok) refusedBeforeWork = true;
      deadline.signal.throwIfAborted();

      if (!nextReservation.ok) {
        trace.setOutcome('quota_reached');
        await deadline.run(cleanupRequestedMedia);
        sendQuotaReachedResponse({
          response,
          plan,
          limit,
          usedThisMonth: nextReservation.usedThisMonth,
          addonRemaining: await deadline.run(() => readGenerationAddonRemaining(0)),
          requiredCredits
        });
        return undefined;
      }

      reservation = nextReservation;
      return reservation;
    };

    try {
      if (realClipCaptionProvider && fetchClipMedia) {
        // Primary path: Gemini listens to the clip (Starter) and also looks at
        // selected frames (Pro) to write the caption — no Whisper here.
        const releaseMediaSlot = await takeMediaSlot();
        if (!releaseMediaSlot) {
          trace.setOutcome('media_busy');
          refusedBeforeWork = true;
          await deadline.run(cleanupRequestedMedia);
          sendMediaBusyResponse(response);
          return;
        }

        try {
          try {
            if (!(await reserveUsageOrRespond())) {
              return;
            }

            const clipOptions: AiMediaFetchOptions = {
              kind: validation.request.mediaKind ?? 'video',
              maxBytes: realClipCaptionClipMaxBytes,
              signal: deadline.signal
            };
            const linkClip = options.linkClipTiers?.includes(captionTier) === false ? undefined : options.linkClipMedia;
            const audio = await deadline.run<RealClipMediaPart | RealClipMediaLink>(() => linkClip
              ? linkClip(validation.request.videoS3Key, clipOptions)
              : fetchClipMedia(validation.request.videoS3Key, clipOptions)).catch((error: unknown) => {
              // A legacy full video this large was always rejected by Gemini and
              // fell back to the template; keep that outcome without the download.
              // Beyond the general AI media limit it stays a 413 as before.
              if (
                validation.request.mediaKind !== 'audio' &&
                error instanceof MediaDownloadError &&
                error.code === 'AI_MEDIA_TOO_LARGE' &&
                (error.declaredSizeBytes ?? 0) <= aiMediaDownloadMaxBytes
              ) {
                throw new Error('Clip exceeds the Gemini inline caption budget');
              }

              throw error;
            });
            let frames: RealClipMediaPart[] | undefined;
            let frameSeconds: number[] | undefined;

            if (
              mode === 'AUDIO_WITH_FRAMES' &&
              validation.request.selectedFrameKeys.length > 0
            ) {
              // All media goes inline (base64) and Gemini rejects requests over
              // 20 MB, so frames only use what the main media leaves. A frame
              // that does not fit is dropped; it never fails the caption.
              const remainingBytes = realClipCaptionClipMaxBytes - realClipMediaSize(audio);
              const downloaded = remainingBytes <= 0 ? [] : await deadline.run(() => Promise.all(
                validation.request.selectedFrameKeys.map((key) =>
                  fetchClipMedia(key, {
                    kind: 'frame',
                    maxBytes: Math.min(aiCaptionFrameMaxBytes, remainingBytes),
                    signal: deadline.signal
                  }).catch((error: unknown) => {
                    if (error instanceof MediaDownloadError && error.code === 'AI_MEDIA_TOO_LARGE') return undefined;
                    throw error;
                  })
                )
              ));
              const fitted = fitFramesToInlineBudget(downloaded, realClipMediaSize(audio));
              frames = fitted.map(({ frame }) => frame);
              // Present only with parts: the AI then knows when each frame is from.
              const seconds = validation.request.selectedFrameSeconds;
              if (seconds) frameSeconds = fitted.map(({ index }) => seconds[index]!);
            }
            trace.mediaReady(
              realClipMediaSize(audio) + (frames ?? []).reduce((total, frame) => total + frame.data.length, 0),
              frames?.length ?? 0,
              linkClip ? 'url' : 'inline'
            );
            trace.providerStarted();

            caption = await deadline.run(() => realClipCaptionProvider.generate({
              request: validation.request,
              mode,
              audio,
              frames,
              ...(frameSeconds ? { frameSeconds } : {}),
              signal: deadline.signal,
              onTrace: trace.onProviderEvent
            }));
            if (validation.request.platforms) {
              const platformCaptions = readRealClipPlatformCaptions(caption.platformCaptions, validation.request.platforms);
              if (!platformCaptions) {
                throw new Error('Real-clip AI provider returned incomplete or invalid platform captions');
              }
              caption = { ...caption, platformCaptions };
            }
          } catch (error) {
            if (await handleInterruption(error)) return;
            if (error instanceof MediaDownloadError) {
              trace.setOutcome('media_error');
              releasedFallbackUsage = await releaseFailedCaptionUsage(realClipCaptionUsageStore, reservation);
              await deadline.run(cleanupRequestedMedia);
              sendMediaDownloadErrorResponse(response, error);
              return;
            }

            if (!(await reserveUsageOrRespond())) {
              return;
            }

            // Keep a visibly editable fallback when AI cannot produce grounded
            // copy. Provider outages remain visible in ops and Sentry.
            if (!(error instanceof CaptionInsufficientEvidenceError)) {
              reportMonitoringError(error, { operation: 'captions.provider' });
              console.error(
                'Real-clip AI caption failed; using local template:',
                error instanceof Error ? error.message : error
              );
            }
            caption = generateLocalRealClipCaption({ request: validation.request, mode });
            isFallback = true;
            fallbackReason = error instanceof CaptionInsufficientEvidenceError ? 'INSUFFICIENT_EVIDENCE' : 'PROVIDER_UNAVAILABLE';
            releasedFallbackUsage = await releaseFailedCaptionUsage(realClipCaptionUsageStore, reservation);
          }
        } finally {
          releaseMediaSlot();
        }
      } else if (transcriptionProvider) {
        // Legacy path: transcription -> local template.
        let transcript;
        const releaseMediaSlot = await takeMediaSlot();
        if (!releaseMediaSlot) {
          trace.setOutcome('media_busy');
          refusedBeforeWork = true;
          await deadline.run(cleanupRequestedMedia);
          sendMediaBusyResponse(response);
          return;
        }

        try {
          if (!(await reserveUsageOrRespond())) {
            return;
          }

          transcript = await deadline.run(() => transcriptionProvider.transcribe({
            mediaS3Key: validation.request.videoS3Key,
            mediaKind: validation.request.mediaKind === 'audio' ? 'audio' : 'legacy-video'
          }));
        } catch (error) {
          if (await handleInterruption(error)) return;
          releasedFallbackUsage = await releaseFailedCaptionUsage(realClipCaptionUsageStore, reservation);
          if (error instanceof MediaDownloadError) {
            trace.setOutcome('media_error');
            await deadline.run(cleanupRequestedMedia);
            sendMediaDownloadErrorResponse(response, error);
            return;
          }

          await deadline.run(cleanupRequestedMedia);
          reportMonitoringError(error, { operation: 'ai.transcription' });
          response.status(502).json({
            status: 'error',
            code: 'AI_CAPTION_TRANSCRIPTION_FAILED',
            message: 'Could not read audio from the selected clip'
          });
          return;
        } finally {
          releaseMediaSlot();
        }

        caption = generateLocalRealClipCaption({
          request: validation.request,
          mode,
          transcript
        });
      } else {
        if (!(await reserveUsageOrRespond())) {
          return;
        }

        caption = generateLocalRealClipCaption({ request: validation.request, mode });
      }

      if (caption.model === 'local-real-clip-template' && !isFallback) {
        isFallback = true;
        fallbackReason = 'PROVIDER_UNAVAILABLE';
        releasedFallbackUsage = await releaseFailedCaptionUsage(realClipCaptionUsageStore, reservation);
      }

      await deadline.run(cleanupRequestedMedia);

      const finalUsage = await deadline.run(() => readUsageAfterFallback(realClipCaptionUsageStore,
        { userId: authUser.id, monthKey }, releasedFallbackUsage,
        reservation?.usedThisMonth ?? usedThisMonth));
      const chargedAddonCredits = reservation?.ok && !releasedFallbackUsage
        ? (reservation.records ?? [reservation.record]).filter(record => record.usesAddonCredit).length : 0;
      const finalAddonRemaining = await deadline.run(() => readGenerationAddonRemaining(
        addonRemaining - chargedAddonCredits));
      if (isFallback) {
        trace.setOutcome(fallbackReason === 'INSUFFICIENT_EVIDENCE'
          ? 'fallback_insufficient_evidence' : 'fallback_provider_unavailable');
      } else {
        trace.setOutcome('ok', {
          answeredBy: 'answeredBy' in caption && caption.answeredBy ? caption.answeredBy : 'primary',
          model: caption.model
        });
      }
      // Part openings answer only a request with parts (possibly `{}`); they
      // never change the price, and missing ones never fail the caption.
      const { partOpenings: answeredPartOpenings, ...captionFields } = caption;
      const requestedParts = validation.request.parts;
      const partOpenings = requestedParts ? readRealClipPartOpenings(answeredPartOpenings, requestedParts) : undefined;
      if (requestedParts && partOpenings) trace.partOpenings(requestedParts.length, Object.keys(partOpenings).length);
      response.json({
        status: 'ok',
        ...captionFields,
        ...(partOpenings ? { partOpenings } : {}),
        captionTier,
        ...(isFallback ? { isFallback: true } : {}),
        ...(isFallback ? {} : { answeredBy: 'answeredBy' in caption && caption.answeredBy ? caption.answeredBy : 'primary' }),
        ...(fallbackReason ? { fallbackReason } : {}),
        quota: {
          limit,
          ...finalUsage,
          remainingThisMonth: Math.max(limit - finalUsage.usedThisMonth, 0),
          addonRemaining: finalAddonRemaining,
          availableGenerations: Math.max(limit - finalUsage.usedThisMonth, 0) + finalAddonRemaining,
          requestedCredits: requiredCredits,
          chargedCredits: releasedFallbackUsage ? 0 : requiredCredits,
          ...(isFallback ? { charged: !releasedFallbackUsage } : {})
        }
      });
    } catch (error) {
      if (!(await handleInterruption(error))) throw error;
    } finally {
      deadline.dispose();
      cancelEntry?.finish();
    }
  });

  router.post('/captions/generate-from-clip/cancel', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    const clientRequestId = readCaptionClientRequestId(request.body?.clientRequestId);
    if (!clientRequestId) {
      response.status(400).json({
        status: 'error',
        code: 'CAPTION_CANCEL_REQUEST_INVALID',
        message: 'clientRequestId must be 16-64 letters, digits, underscores or hyphens'
      });
      return;
    }

    // A running generation settles the cancel when it has kept its charge and
    // answered, or ended on its own. Otherwise only a request the app says it
    // never sent (`requestSent: false`) is charged here, once per id.
    const body = request.body ?? {};
    const beforeSending = body.requestSent === false
      ? () => chargeCancelBeforeSending(authUser, body) : undefined;
    response.json({ status: 'ok', ...(await captionCancels.cancel(authUser.id, clientRequestId, beforeSending)) });
  });
};
