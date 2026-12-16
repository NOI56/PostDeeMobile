import type { Response } from 'express';

import { PostProxyApiError, PostProxyRequestError } from '../postProxy/postProxyClient.js';
import { TikTokApiError, TikTokRequestError } from '../tikTok/tikTokClient.js';
import {
  PostPeerConnectProviderError,
  PostPeerConnectUnavailableError
} from './postPeerConnectClient.js';
import {
  PostPeerProfileOwnershipConflictError,
  SocialAccountAlreadyLinkedError,
  type PostProxyConnectErrorCode,
  type SocialConnectionPlatform,
  type SocialConnectReturnTarget
} from './socialConnectionStore.js';

export type SocialConnectionTraceOutcome =
  | 'connect_url_issued'
  | 'completed'
  // A refresh without a nonce completed the member's own live attempt (the
  // app lost its nonce, for example when Android stopped PostDee).
  | 'completed_without_nonce'
  | 'no_new_integration'
  | 'no_profile'
  | 'reconciled'
  | 'disconnected'
  | 'not_connected'
  | 'already_linked'
  | 'profile_conflict'
  | 'ambiguous'
  | 'attempt_not_found'
  | 'attempt_expired'
  | 'attempt_profile_changed'
  | 'attempt_consume_failed'
  | 'invalid_nonce'
  | 'invalid_return_target'
  // The connect request's instagramLogin was not instagram or facebook, or
  // asked for facebook where only Instagram's own sign-in exists.
  | 'invalid_instagram_login'
  | 'instagram_login_not_available'
  | 'unsupported_platform'
  // Threads outside the PostProxy publisher.
  | 'platform_not_available'
  | 'unauthorized'
  | 'provider_unavailable'
  | 'provider_failed'
  | 'transfer_available'
  | 'transferred'
  | 'transfer_changed'
  | 'transfer_unavailable'
  | 'invalid_connection_id'
  | 'invalid_account_set'
  | 'account_set_locked'
  // SOCIAL_FREE_PLAN_PUBLISHER=postpeer: the plan does not include the platform.
  | 'plan_platform_not_included'
  // PostProxy connections.
  | 'cancelled'
  | 'pending'
  | 'page_choice_required'
  | 'page_missing'
  | 'page_invalid'
  | 'return_recorded'
  | 'return_unknown'
  // Direct TikTok connections.
  | 'permissions_missing';

export type SocialConnectionTraceFields = {
  platform?: SocialConnectionPlatform;
  returnTarget?: SocialConnectReturnTarget;
  attempt?: boolean;
  outcome?: SocialConnectionTraceOutcome;
  providerStatus?: number;
  // PostProxy: which client call failed (our own method name, such as
  // `createProfileGroup`) and a fixed reason category, never the provider's
  // text. `limit_reached` = the PostProxy plan refused (groups used up).
  providerOperation?: string;
  providerReason?: 'limit_reached' | 'timeout' | 'network';
  existingIntegrations?: number;
  removedLeftovers?: number;
  newIntegrations?: number;
  // Refresh without a nonce: how many of the member's live attempts it
  // completed (`platform` names the first).
  completedWithoutNonce?: number;
  // Transfer only: counts of the previous holder's posts and the result of
  // removing their PostPeer integration. Never ids.
  removedPosts?: number;
  trimmedPosts?: number;
  // PostProxy disconnect: waiting platforms cancelled as FAILED.
  failedPlatforms?: number;
  holderCleanup?: 'ok' | 'failed' | 'skipped';
  // Disconnect of a row from the provider that is not active: whether its
  // account was also removed at that provider.
  providerCleanup?: 'ok' | 'failed' | 'skipped';
  postCancel?: 'ok' | 'failed' | 'skipped';
  // PostProxy: whether connect re-authorized the set's account, the failure
  // code the return URL reported, and how many Facebook Pages were offered.
  refreshConnection?: boolean;
  // PostProxy Instagram connect: the sign-in route asked for
  // (POSTPROXY_INSTAGRAM_ONBOARDING); missing means PostProxy's default.
  onboarding?: 'instagram' | 'facebook';
  providerError?: PostProxyConnectErrorCode;
  // PostProxy (2026-12-06): what PostProxy itself said when PostDee could
  // not use the attempt, through traceProviderCode. `providerErrorCode` is
  // the return URL's error_code when it is not one PostDee knows (then
  // `providerError` is `unknown`); `providerProfileStatus` is the status of
  // the attempt's profile (`missing` when a reported one is not listed yet)
  // and `providerInactiveReason` its inactive reason.
  providerErrorCode?: string;
  providerProfileStatus?: 'active' | 'expired' | 'inactive' | 'missing';
  providerInactiveReason?: string;
  pages?: number;
  // SOCIAL_FREE_PLAN_PUBLISHER=postpeer: the provider the member's plan uses.
  postingProvider?: 'POSTPEER' | 'POSTPROXY';
};

const traceCodePattern = /^[A-Za-z0-9_.-]{1,64}$/;

/**
 * A code a provider sent (an error code or an inactive reason) as the trace
 * may log it: unchanged when it looks like a code, otherwise `unreadable`,
 * so provider text, names and anything a visitor typed into a public return
 * URL never reach the log.
 */
export const traceProviderCode = (value: string): string =>
  traceCodePattern.test(value) ? value : 'unreadable';

/** Maps the provider and store errors the routes answer to a trace outcome. */
export const socialConnectionErrorTrace = (error: unknown): SocialConnectionTraceFields | undefined => {
  if (error instanceof SocialAccountAlreadyLinkedError) return { outcome: 'already_linked' };
  if (error instanceof PostPeerProfileOwnershipConflictError) return { outcome: 'profile_conflict' };
  if (error instanceof PostPeerConnectUnavailableError) return { outcome: 'provider_unavailable' };
  if (error instanceof PostPeerConnectProviderError) {
    return {
      outcome: 'provider_failed',
      ...(error.providerStatus === undefined ? {} : { providerStatus: error.providerStatus })
    };
  }
  if (error instanceof PostProxyApiError) {
    return {
      outcome: error.kind === 'unauthorized' ? 'provider_unavailable' : 'provider_failed',
      ...(error.status === undefined ? {} : { providerStatus: error.status }),
      providerOperation: error.operation,
      ...(error.limitReached ? { providerReason: 'limit_reached' as const } : {})
    };
  }
  if (error instanceof PostProxyRequestError) {
    return { outcome: 'provider_failed', providerOperation: error.operation, providerReason: error.kind };
  }
  if (error instanceof TikTokApiError) {
    return {
      outcome: error.kind === 'client' ? 'provider_unavailable' : 'provider_failed',
      ...(error.status === undefined ? {} : { providerStatus: error.status })
    };
  }
  if (error instanceof TikTokRequestError) return { outcome: 'provider_failed' };
  return undefined;
};

/**
 * One operations-log line per social connect, refresh or disconnect request,
 * written when the response closes. Handled 409/502/503 answers otherwise
 * leave no server record of why a seller's connection was refused. Never logs
 * user, profile, integration or platform account ids, display names, nonces,
 * connect URLs, raw request values or provider error text (a PostProxy
 * refusal is logged as the failing method name and a fixed reason category).
 */
export const startSocialConnectionTrace = (
  response: Response,
  action: 'connect' | 'refresh' | 'disconnect' | 'transfer' | 'page' | 'return'
) => {
  const startedAt = Date.now();
  const fields: SocialConnectionTraceFields = {};
  let logged = false;
  const log = (finished: boolean) => {
    if (logged) return;
    logged = true;
    const { outcome, ...details } = fields;
    console.info('Social connection trace', JSON.stringify({
      action,
      ...details,
      status: finished ? response.statusCode : null,
      outcome: outcome ?? (finished ? 'error' : 'client_closed'),
      totalMs: Date.now() - startedAt
    }));
  };

  response.once('finish', () => log(true));
  response.once('close', () => log(response.writableFinished));

  return {
    set: (values: SocialConnectionTraceFields) => {
      Object.assign(fields, values);
    }
  };
};
