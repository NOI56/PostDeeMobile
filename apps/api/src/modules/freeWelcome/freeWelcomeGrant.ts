import { createHmac, hkdfSync } from 'node:crypto';

import type { AuthUser } from '../auth/authTypes.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';

// Free plan welcome grant (owner decision 2026-12-07). Basic has no monthly
// allowance: after a member verifies a phone number they get these post
// units and AI caption credits once, for this many days. One grant per phone
// number (ever, even after account deletion) and one per account.
export const freeWelcomePostUnits = 5;
export const freeWelcomeAiCaptions = 5;
export const freeWelcomeDays = 30;
export const freeWelcomeDurationMs = freeWelcomeDays * 24 * 60 * 60 * 1000;
// Welcome AI caption usage is stored with the other caption usage under this
// fixed key instead of a calendar month. One grant per account, so counting
// the key is the grant's usage.
export const freeWelcomeCaptionMonthKey = 'free-welcome';

export type FreeWelcomeStatus = 'NOT_APPLICABLE' | 'PHONE_REQUIRED' | 'ACTIVE' | 'EXPIRED' | 'PHONE_ALREADY_USED';

export type FreeWelcomeGrant = {
  phoneHash: string;
  // Missing after the owning account was deleted.
  userId?: string;
  startedAt: string;
  expiresAt: string;
  postUnitsGranted: number;
  aiCaptionsGranted: number;
};

export type FreeWelcomeClaimInput = {
  userId: string;
  phoneHash: string;
  startedAt: string;
  expiresAt: string;
  postUnitsGranted: number;
  aiCaptionsGranted: number;
};

// The account's own grant (new or earlier, whatever number it was claimed
// with), or a refusal because another or a deleted account owns the number.
export type FreeWelcomeClaimResult =
  | { ok: true; grant: FreeWelcomeGrant; created: boolean }
  | { ok: false; reason: 'PHONE_ALREADY_USED' };

export type FreeWelcomeGrantStore = {
  // Atomic: concurrent first claims of one account create one grant, and a
  // number already used by another account is refused.
  claim: (input: FreeWelcomeClaimInput) => Promise<FreeWelcomeClaimResult>;
  // Account deletion keeps the row (so the number never claims again) and
  // only drops the owner. The Prisma store relies on onDelete: SetNull.
  deleteAllForUser?: (userId: string) => Promise<void>;
};

export type FreeWelcomeState =
  | { status: 'NOT_APPLICABLE' | 'PHONE_REQUIRED' | 'PHONE_ALREADY_USED' }
  | { status: 'ACTIVE' | 'EXPIRED'; grant: FreeWelcomeGrant };

export type FreeWelcomeService = {
  // Claims the grant lazily the first time a Basic member with a verified
  // phone is seen. The owner's User row must exist before (Prisma relation).
  read: (input: { authUser: AuthUser; plan: SubscriptionPlan; now: Date }) => Promise<FreeWelcomeState>;
};

// Only used without REVENUECAT_WEBHOOK_AUTH_TOKEN (mock and local runs);
// production with RevenueCat billing requires the token.
const developmentPhoneKeySecret = 'postdee-free-welcome-development-only';

// A subkey of a server secret, like derivePostProxyNameSecret: the secret
// itself keeps serving only its own purpose.
export const deriveFreeWelcomePhoneKey = (secret: string | undefined) => Buffer.from(hkdfSync(
  'sha256', secret && secret.length > 0 ? secret : developmentPhoneKeySecret,
  Buffer.alloc(0), 'postdee-free-welcome-phone-v1', 32));

export const buildFreeWelcomePhoneHash = (key: Buffer, value: string) =>
  createHmac('sha256', key).update(`postdee-free-welcome:v1:${value}`).digest('hex');

const e164Pattern = /^\+[1-9]\d{6,14}$/;

export const normalizeFreeWelcomePhoneNumber = (value: string | undefined) => {
  if (!value) return undefined;
  const compact = value.replace(/[\s().-]/g, '').replace(/^00/, '+');
  return e164Pattern.test(compact) ? compact : undefined;
};

// The verified number in E.164. A verified token without a usable number
// (mock auth only) counts as the account itself: one grant per account.
export const readFreeWelcomePhoneValue = (authUser: Pick<AuthUser, 'id' | 'phoneNumber'>) =>
  normalizeFreeWelcomePhoneNumber(authUser.phoneNumber) ?? `user:${authUser.id}`;

export const createFreeWelcomeService = ({ store, phoneKeySecret }: {
  store: FreeWelcomeGrantStore;
  phoneKeySecret?: string;
}): FreeWelcomeService => {
  const phoneKey = deriveFreeWelcomePhoneKey(phoneKeySecret);
  return {
    read: async ({ authUser, plan, now }) => {
      // Never claimed for a paid purchase or an admin trial.
      if (plan !== 'BASIC') return { status: 'NOT_APPLICABLE' };
      if (authUser.phoneVerified !== true) return { status: 'PHONE_REQUIRED' };
      const result = await store.claim({
        userId: authUser.id,
        phoneHash: buildFreeWelcomePhoneHash(phoneKey, readFreeWelcomePhoneValue(authUser)),
        startedAt: now.toISOString(),
        expiresAt: new Date(now.getTime() + freeWelcomeDurationMs).toISOString(),
        postUnitsGranted: freeWelcomePostUnits,
        aiCaptionsGranted: freeWelcomeAiCaptions
      });
      if (!result.ok) return { status: 'PHONE_ALREADY_USED' };
      return { status: now.getTime() < Date.parse(result.grant.expiresAt) ? 'ACTIVE' : 'EXPIRED', grant: result.grant };
    }
  };
};

// Post units Basic may use now, and the window its posts count in.
export const readFreeWelcomePostAllowance = (state: FreeWelcomeState) => {
  if (state.status === 'ACTIVE') {
    return { limit: state.grant.postUnitsGranted, quotaWindow: readFreeWelcomeWindow(state.grant) };
  }
  return { limit: 0, ...(state.status === 'EXPIRED' ? { quotaWindow: readFreeWelcomeWindow(state.grant) } : {}) };
};

export const readFreeWelcomeWindow = (grant: Pick<FreeWelcomeGrant, 'startedAt' | 'expiresAt'>) =>
  ({ start: grant.startedAt, end: grant.expiresAt });

export const readFreeWelcomeCaptionLimit = (state: FreeWelcomeState) =>
  state.status === 'ACTIVE' ? state.grant.aiCaptionsGranted : 0;

export type FreeWelcomeSummary = {
  postUnits: number;
  aiCaptions: number;
  days: number;
  status: FreeWelcomeStatus;
  startedAt: string | null;
  expiresAt: string | null;
  remainingPostUnits: number;
  remainingAiCaptions: number;
};

// The `freeWelcome` object of GET /billing/subscription and GET
// /captions/quota. Counts are what the grant's window has used.
export const buildFreeWelcomeSummary = (
  state: FreeWelcomeState,
  used: { postUnits: number; aiCaptions: number }
): FreeWelcomeSummary => {
  const grant = state.status === 'ACTIVE' || state.status === 'EXPIRED' ? state.grant : undefined;
  const active = state.status === 'ACTIVE';
  return {
    postUnits: grant?.postUnitsGranted ?? freeWelcomePostUnits,
    aiCaptions: grant?.aiCaptionsGranted ?? freeWelcomeAiCaptions,
    days: freeWelcomeDays,
    status: state.status,
    startedAt: grant?.startedAt ?? null,
    expiresAt: grant?.expiresAt ?? null,
    remainingPostUnits: active && grant ? Math.max(0, grant.postUnitsGranted - used.postUnits) : 0,
    remainingAiCaptions: active && grant ? Math.max(0, grant.aiCaptionsGranted - used.aiCaptions) : 0
  };
};

// Server messages for POST /posts refusals; the app shows its own copy.
export const freeWelcomePostLimitMessage = (status: FreeWelcomeStatus | undefined) => {
  switch (status) {
    case 'EXPIRED':
      return 'The free post credits have expired. Choose a plan to keep posting.';
    case 'PHONE_ALREADY_USED':
      return 'This phone number already received the free credits. Choose a plan to keep posting.';
    default:
      return 'The free post credits are used up. Choose a plan to keep posting.';
  }
};

export const freeWelcomeUnavailableResponse = {
  status: 'error',
  code: 'FREE_WELCOME_UNAVAILABLE',
  message: 'Free credits could not be checked. Please try again.'
} as const;

export const createInMemoryFreeWelcomeGrantStore = (): FreeWelcomeGrantStore => {
  const grants = new Map<string, FreeWelcomeGrant>();
  const copy = (grant: FreeWelcomeGrant): FreeWelcomeGrant => ({ ...grant });
  return {
    // No await between the checks and the insert: concurrent claims in this
    // process cannot both create a grant.
    claim: async (input) => {
      const own = [...grants.values()].find((grant) => grant.userId === input.userId);
      if (own) return { ok: true, grant: copy(own), created: false };
      if (grants.has(input.phoneHash)) return { ok: false, reason: 'PHONE_ALREADY_USED' };
      const grant: FreeWelcomeGrant = { ...input };
      grants.set(input.phoneHash, grant);
      return { ok: true, grant: copy(grant), created: true };
    },
    deleteAllForUser: async (userId) => {
      for (const grant of grants.values()) {
        if (grant.userId === userId) delete grant.userId;
      }
    }
  };
};
