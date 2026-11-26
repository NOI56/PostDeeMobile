import { createHash, randomBytes } from 'node:crypto';

import type { AuthUser } from '../auth/authTypes.js';
import { PostPeerConnectProviderError, isTrustedSocialConnectUrl } from '../socialConnections/postPeerConnectClient.js';
import type { PostProxyFlowOutcome } from '../socialConnections/postProxyConnectionFlow.js';
import {
  SocialAccountAlreadyLinkedError,
  defaultSocialAccountSet,
  readConnectionProvider,
  readConnectionSetNumber,
  type PostProxyConnectErrorCode,
  type SocialConnectAttempt,
  type SocialConnectProviderResult,
  type SocialConnectReturnTarget,
  type SocialConnection,
  type SocialConnectionStore
} from '../socialConnections/socialConnectionStore.js';
import type { SocialConnectionTraceFields } from '../socialConnections/socialConnectionTrace.js';
import type { UserStore } from '../users/userStore.js';
import { TikTokApiError, type TikTokClient, type TikTokScope, type TikTokTokenSet } from './tikTokClient.js';
import type { TikTokCredential, TikTokCredentialStore } from './tikTokCredentialStore.js';
import type { TikTokTokenBox } from './tikTokTokenBox.js';
import type { TikTokTokenService } from './tikTokTokenService.js';

/**
 * TikTok connections through PostDee's own TikTok app (TIKTOK_PUBLISHER=direct).
 *
 * - Connect stores the usual nonce attempt (provider TIKTOK) whose return
 *   token is the OAuth `state`, and answers TikTok's authorize URL.
 * - The public callback never completes anything: it seals the one-time
 *   code into the attempt (or notes that the member declined) and sends the
 *   browser back to the app.
 * - The authenticated refresh with the nonce is the only place that
 *   exchanges the code, checks the permissions and saves the connection and
 *   its sealed tokens in one store write.
 */
export const tikTokCallbackPath = '/social-connections/tiktok/callback';
export const tikTokDirectProfileId = 'tiktok-direct';
export const tikTokDirectScopes: readonly TikTokScope[] = ['user.info.basic', 'video.publish', 'video.upload'];

// Same lifetime as the other connect attempts.
const connectAttemptLifetimeMs = 10 * 60 * 1_000;
const statePattern = /^[A-Za-z0-9_-]{43}$/;
const maxCodeLength = 2048;
// eslint-disable-next-line no-control-regex
const controlCharacters = /[\u0000-\u001f\u007f]/;

const sha256 = (value: string) => createHash('sha256').update(value).digest('hex');

export const tikTokCodeContext = (returnTokenHash: string) => `tiktok-code:${returnTokenHash}`;

export const tikTokProviderAccountId = (openId: string) => `tiktok:${openId}`;

/**
 * Reads TikTok's redirect: `?code=<code>&scopes=...&state=<state>` after the
 * member approved, or `?error=access_denied&error_description=...&state=...`.
 * Values are untrusted; the code is returned only to be sealed at once.
 */
export const readTikTokCallbackQuery = (originalUrl: string): {
  state?: string;
  outcome?: { kind: 'code'; code: string } | { kind: 'failed'; errorCode: PostProxyConnectErrorCode };
} => {
  const queryStart = originalUrl.indexOf('?');
  if (queryStart < 0) return {};
  const params = new URLSearchParams(originalUrl.slice(queryStart + 1));
  const rawState = params.get('state');
  const state = rawState && statePattern.test(rawState) ? rawState : undefined;
  const withState = state ? { state } : {};
  const error = params.get('error');
  if (error !== null) {
    return { ...withState, outcome: { kind: 'failed', errorCode: error === 'access_denied' ? 'user_abandoned' : 'unknown' } };
  }
  const code = params.get('code');
  if (code && code.length <= maxCodeLength && !controlCharacters.test(code)) {
    return { ...withState, outcome: { kind: 'code', code } };
  }
  return withState;
};

const expired = (outcome: SocialConnectionTraceFields['outcome']): PostProxyFlowOutcome =>
  ({ kind: 'expired', trace: { outcome } });

const errorOutcome = (
  status: number,
  body: Record<string, unknown>,
  trace: SocialConnectionTraceFields
): PostProxyFlowOutcome => ({ kind: 'error', status, body: { status: 'error', ...body }, trace });

const connectionFailed = (trace: SocialConnectionTraceFields = {}) => errorOutcome(502, {
  code: 'SOCIAL_CONNECTION_FAILED',
  message: 'Social account linking failed. Please try again later.'
}, { outcome: 'provider_failed', ...trace });

const permissionsMissing = () => errorOutcome(409, {
  code: 'SOCIAL_TIKTOK_PERMISSIONS_MISSING',
  message: 'Allow every permission TikTok asks for, then connect again.'
}, { outcome: 'permissions_missing' });

export const createTikTokConnectionFlow = ({
  client,
  tokenBox,
  tokens,
  credentials,
  store,
  userStore,
  now,
  onAccountLeft
}: {
  client: Pick<TikTokClient, 'buildAuthorizeUrl' | 'exchangeCode' | 'getUserInfo'>;
  tokenBox: TikTokTokenBox;
  tokens: TikTokTokenService;
  credentials: Pick<TikTokCredentialStore, 'getByConnection'>;
  store: SocialConnectionStore;
  userStore: UserStore;
  now: () => Date;
  // A different account replaced the slot's account: its waiting posts are
  // cancelled there. Best effort.
  onAccountLeft?: (previous: SocialConnection) => Promise<void>;
}) => {
  const isLive = (attempt: SocialConnectAttempt) =>
    Number.isFinite(Date.parse(attempt.expiresAt)) && Date.parse(attempt.expiresAt) > now().getTime();

  const cancel = (attempt: SocialConnectAttempt, nonceHash: string) =>
    store.cancelConnectAttempt({ userId: attempt.userId, platform: attempt.platform, nonceHash });

  const notifyAccountLeft = async (previous: SocialConnection) => {
    try {
      await onAccountLeft?.(previous);
    } catch {
      // The connection change is committed; posts are cleaned up best effort.
    }
  };

  const connect = async ({ authUser, setNumber, returnTarget }: {
    authUser: AuthUser;
    setNumber: number;
    returnTarget?: SocialConnectReturnTarget;
  }) => {
    if (!store.recordConnectAttemptReturn) throw new PostPeerConnectProviderError();
    // The attempt row has a foreign key to User: persist the identity first.
    await userStore.ensure(authUser);
    const nonce = randomBytes(32).toString('base64url');
    const nonceHash = sha256(nonce);
    const state = randomBytes(32).toString('base64url');
    const expiresAt = new Date(now().getTime() + connectAttemptLifetimeMs).toISOString();
    await store.beginConnectAttempt({
      userId: authUser.id,
      platform: 'TIKTOK',
      setNumber,
      profileId: tikTokDirectProfileId,
      nonceHash,
      expiresAt,
      baselineIntegrationIds: [],
      provider: 'TIKTOK',
      returnTokenHash: sha256(state),
      ...(returnTarget ? { returnTarget } : {})
    });
    try {
      const connectUrl = client.buildAuthorizeUrl({ state, scopes: tikTokDirectScopes });
      if (!isTrustedSocialConnectUrl(connectUrl, 'TIKTOK', 'tiktok.com')) throw new PostPeerConnectProviderError();
      return { connectUrl, nonce, expiresAt };
    } catch (error) {
      await store.cancelConnectAttempt({ userId: authUser.id, platform: 'TIKTOK', nonceHash });
      throw error;
    }
  };

  // Only for the public callback route: annotate a live TikTok attempt, never decide.
  const recordCallback = async (originalUrl: string): Promise<{
    attempt?: SocialConnectAttempt;
    state: boolean;
    providerError?: PostProxyConnectErrorCode;
  }> => {
    const { state, outcome } = readTikTokCallbackQuery(originalUrl);
    const providerError = outcome?.kind === 'failed' ? outcome.errorCode : undefined;
    const base = { state: state !== undefined, ...(providerError ? { providerError } : {}) };
    if (!state || !store.recordConnectAttemptReturn) return base;
    const returnTokenHash = sha256(state);
    const recordedAt = now().toISOString();
    // Read first: only a TikTok attempt takes a TikTok result, and a code
    // already sealed there is never replaced.
    const attempt = await store.recordConnectAttemptReturn({ returnTokenHash, now: recordedAt });
    if (!attempt || attempt.provider !== 'TIKTOK') return base;
    if (!outcome || attempt.providerResult?.status === 'authorized') return { ...base, attempt };
    const result: SocialConnectProviderResult = outcome.kind === 'code'
      ? { status: 'authorized', codeSealed: tokenBox.seal(outcome.code, tikTokCodeContext(returnTokenHash)) }
      : { status: 'failed', errorCode: outcome.errorCode };
    const recorded = await store.recordConnectAttemptReturn({ returnTokenHash, result, now: recordedAt });
    return { ...base, ...(recorded ? { attempt: recorded } : {}) };
  };

  const revokeFresh = async (tokenSet: TikTokTokenSet) => {
    await tokens.revokeAccessToken(tokenSet.accessToken);
  };

  const complete = async (attempt: SocialConnectAttempt, nonceHash: string, codeSealed: string): Promise<PostProxyFlowOutcome> => {
    let code: string;
    try {
      code = tokenBox.open(codeSealed, tikTokCodeContext(attempt.returnTokenHash ?? ''));
    } catch {
      await cancel(attempt, nonceHash);
      return expired('attempt_expired');
    }
    let tokenSet: TikTokTokenSet;
    try {
      tokenSet = await client.exchangeCode({ code });
    } catch (error) {
      // The code was used or expired: this attempt cannot finish.
      if (error instanceof TikTokApiError && error.kind === 'auth') {
        await cancel(attempt, nonceHash);
        return expired('attempt_expired');
      }
      throw error;
    }
    // From here the code is spent: any failure ends the attempt and gives
    // the fresh grant back to TikTok.
    if (!tikTokDirectScopes.every((scope) => tokenSet.scopes.includes(scope))) {
      await cancel(attempt, nonceHash);
      await revokeFresh(tokenSet);
      return permissionsMissing();
    }
    let profile;
    try {
      profile = await client.getUserInfo(tokenSet.accessToken);
    } catch {
      await cancel(attempt, nonceHash);
      await revokeFresh(tokenSet);
      return connectionFailed();
    }
    if (profile.openId !== tokenSet.openId) {
      await cancel(attempt, nonceHash);
      await revokeFresh(tokenSet);
      return connectionFailed();
    }

    const setNumber = attempt.setNumber ?? defaultSocialAccountSet;
    const postPeerAccountId = tikTokProviderAccountId(tokenSet.openId);
    const slotBefore = (await store.listConnections({ userId: attempt.userId, platform: 'TIKTOK' })).find((connection) =>
      readConnectionSetNumber(connection) === setNumber);
    const replacing = slotBefore !== undefined && slotBefore.postPeerAccountId !== postPeerAccountId;
    // Read before the write replaces it, so the old grant can be revoked.
    let previousCredential: TikTokCredential | undefined;
    if (replacing && readConnectionProvider(slotBefore) === 'TIKTOK' && slotBefore.id) {
      previousCredential = await credentials.getByConnection(slotBefore.id).catch(() => undefined);
    }

    let completed: SocialConnection | undefined;
    try {
      completed = await store.completeConnectAttempt({
        userId: attempt.userId,
        platform: 'TIKTOK',
        setNumber,
        profileId: attempt.profileId,
        nonceHash,
        integration: {
          provider: 'TIKTOK',
          postPeerAccountId,
          externalAccountId: tokenSet.openId,
          ...(profile.displayName ? { displayName: profile.displayName } : {})
        },
        tikTokCredential: tokens.sealTokenSet(attempt.userId, tokenSet),
        now: now().toISOString()
      });
    } catch (error) {
      if (!(error instanceof SocialAccountAlreadyLinkedError)) {
        await revokeFresh(tokenSet);
        throw error;
      }
      // Moving a direct TikTok account between members is a follow-up, so
      // no transfer is offered. The holder is named only as own set or not.
      await cancel(attempt, nonceHash);
      await revokeFresh(tokenSet);
      const holder = await store.findExternalAccountHolder?.({ platform: 'TIKTOK', externalAccountId: tokenSet.openId })
        .catch(() => undefined);
      return errorOutcome(409, {
        code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
        message: 'This social account is already linked to another user.',
        transferAvailable: false,
        ...(holder && holder.userId === attempt.userId
          ? { linkedTo: 'OWN_SET', setNumber: readConnectionSetNumber(holder) }
          : { linkedTo: 'ELSEWHERE' })
      }, { outcome: 'already_linked' });
    }
    if (!completed) {
      await revokeFresh(tokenSet);
      return expired('attempt_consume_failed');
    }
    if (replacing) {
      if (previousCredential) await tokens.revokeDetached(previousCredential);
      await notifyAccountLeft(slotBefore);
    }
    return { kind: 'ok', connectAttemptConsumed: true, trace: { outcome: 'completed' } };
  };

  const decide = async (userId: string, nonceHash: string): Promise<PostProxyFlowOutcome> => {
    const attempt = await store.getConnectAttempt({ userId, nonceHash });
    if (!attempt || !isLive(attempt)) return expired(attempt ? 'attempt_expired' : 'attempt_not_found');
    if (attempt.provider !== 'TIKTOK' || attempt.platform !== 'TIKTOK' || attempt.profileId !== tikTokDirectProfileId) {
      return expired('attempt_profile_changed');
    }
    const result = attempt.providerResult;
    if (result?.status === 'authorized') return complete(attempt, nonceHash, result.codeSealed);
    if (result?.status === 'failed') {
      if (result.errorCode === 'user_abandoned') {
        await cancel(attempt, nonceHash);
        return { kind: 'ok', connectAttemptConsumed: false, trace: { outcome: 'cancelled', providerError: result.errorCode } };
      }
      return connectionFailed({ providerError: result.errorCode });
    }
    // Nothing from TikTok yet (the member is still deciding).
    return { kind: 'ok', connectAttemptConsumed: false, trace: { outcome: 'no_new_integration' } };
  };

  // Concurrent refreshes of one nonce share one decision in this process,
  // so a code is exchanged once.
  const decisions = new Map<string, Promise<PostProxyFlowOutcome>>();
  const refresh = ({ userId, nonceHash }: { userId: string; nonceHash: string }) => {
    const key = `${userId}\u0000${nonceHash}`;
    const running = decisions.get(key);
    if (running) return running;
    const decision = decide(userId, nonceHash).finally(() => {
      if (decisions.get(key) === decision) decisions.delete(key);
    });
    decisions.set(key, decision);
    return decision;
  };

  return { connect, recordCallback, refresh };
};

export type TikTokConnectionFlow = ReturnType<typeof createTikTokConnectionFlow>;
