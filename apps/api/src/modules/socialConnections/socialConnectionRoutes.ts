import { createHash, randomBytes } from 'node:crypto';

import type { Request, RequestHandler, Response, Router } from 'express';

import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import { socialAccountSetCleanupReasonCodes } from '../notifications/postProxyGroupCleanupNotifier.js';
import type { NotifySocialConnectionMoved } from '../notifications/socialConnectionMovedNotifier.js';
import { PostProxyApiError, PostProxyRequestError, type PostProxyClient } from '../postProxy/postProxyClient.js';
import type { CancelPendingPlatformPosts } from '../posts/pendingPlatformPostCanceller.js';
import type { UserStore } from '../users/userStore.js';
import { TikTokApiError, TikTokRequestError, type TikTokClient } from '../tikTok/tikTokClient.js';
import { createTikTokConnectionFlow, tikTokCallbackPath } from '../tikTok/tikTokConnectionFlow.js';
import type { TikTokCredentialStore } from '../tikTok/tikTokCredentialStore.js';
import type { TikTokTokenBox } from '../tikTok/tikTokTokenBox.js';
import type { TikTokTokenService } from '../tikTok/tikTokTokenService.js';
import {
  PostPeerConnectProviderError,
  PostPeerConnectUnavailableError,
  postPeerReturnUriByTarget,
  type PostPeerConnectClient,
  type PostPeerIntegration
} from './postPeerConnectClient.js';
import { completeLostPostPeerAttempts } from './lostPostPeerConnectAttempts.js';
import {
  createPostProxyConnectionFlow,
  isPostProxyInstagramLogin,
  postProxyReturnPath,
  readPostProxyReturnQuery,
  renderPostProxyReturnPage,
  type PostProxyConnectionSettings,
  type PostProxyFlowOutcome
} from './postProxyConnectionFlow.js';
import {
  PostPeerProfileOwnershipConflictError,
  SocialAccountAlreadyLinkedError,
  buildSocialAccountSetStatuses,
  defaultSocialAccountSet,
  isSocialAccountSetLocked,
  isSocialAccountSetNumber,
  isReminderConnection,
  isSocialConnectReturnTarget,
  isSocialConnectionPlatform,
  listSocialAccountSetNumbers,
  maxSocialAccountSets,
  primarySocialAccountSet,
  rankSocialAccountSets,
  readConnectionProvider,
  readConnectionSetNumber,
  type SocialConnection,
  type SocialConnectionStatus,
  type SocialConnectAttempt,
  type SocialConnectionPlatform,
  type SocialConnectionStore
} from './socialConnectionStore.js';
import {
  connectionKey,
  createSocialProviderRules,
  readReconnectRequiredKeys,
  type SocialProviderRules
} from './socialConnectionProviders.js';
import {
  isPlanLockedPlatform,
  planChangedReconnectReason,
  providerDisconnectedReconnectReason,
  planPlatformNotIncludedResponse,
  type MemberPostingReader
} from './memberPostingProvider.js';
import { socialConnectionErrorTrace, startSocialConnectionTrace, traceProviderCode } from './socialConnectionTrace.js';
import { listSocialConnectionPlatforms, readClientListsThreads, readClientReminderPlatforms } from './socialPlatformListing.js';
import { registerReminderConnectionRoutes } from './reminderConnectionRoutes.js';
import { platformNotAvailableResponse } from '../posts/threadsPlatform.js';
import { isAutomaticPlatform } from '../reminders/reminderChannels.js';
import { socialAccountSetMaxWithoutExtras, type SocialAccountSetAllowance } from '../subscriptions/socialAccountSetLimit.js';

// The member's account sets for these routes; `purchasable` is true when the
// member can buy (more) extra sets now.
export type SocialAccountSetRouteAllowance = SocialAccountSetAllowance & { purchasable: boolean };

export type SocialConnectionRouteDependencies = {
  store: SocialConnectionStore;
  connectClient: PostPeerConnectClient;
  userStore: UserStore;
  now?: () => Date;
  // Transfer support. Without assertOwnerActive no transfer is offered.
  assertOwnerActive?: (userId: string) => Promise<void>;
  cancelPendingPlatformPosts?: CancelPendingPlatformPosts;
  notifyConnectionMoved?: NotifySocialConnectionMoved;
  // Member-chosen TikTok Direct Post. Missing means off (fail closed).
  tikTokDirectPostEnabled?: boolean;
  // POSTPROXY_TIKTOK_PRIVATE_ONLY: PostProxy TikTok accounts post as Only me,
  // so they are not described as public-only.
  postProxyTikTokPrivateOnly?: boolean;
  // Account sets (SOCIAL_MULTI_ACCOUNT_ENABLED). The limit reader answers how
  // many account sets the member's plan allows; missing means 1 for everyone.
  multiAccountEnabled?: boolean;
  readAccountLimit?: (authUser: AuthUser) => Promise<number>;
  // Paid extra account sets: the member's full allowance (limit, included,
  // bought, max). Used instead of readAccountLimit when given; the extra
  // fields are answered only while extra sets are on.
  readAccountSetAllowance?: (authUser: AuthUser) => Promise<SocialAccountSetRouteAllowance>;
  // Highest valid set number: 10 with extra sets on, else 3 (the default).
  accountSetMax?: number;
  // SOCIAL_PUBLISHER=postproxy: connect, refresh, transfer and disconnect use
  // PostProxy, and the public return route and Facebook Page route exist.
  // Missing means PostPeer (today's behaviour).
  postProxy?: PostProxyConnectionSettings & {
    // Address-keyed limit in front of the public return route.
    returnRateLimit?: RequestHandler;
  };
  // SOCIAL_GROUP_CLEANUP=on: GET /social-connections lists the standing
  // cleanup warnings. Missing means off, so a warning stored before the
  // cleanup was switched off is never shown.
  groupCleanupWarningsEnabled?: boolean;
  // PostPeer mode after a rollback, when the PostProxy key is still set:
  // disconnecting a PostProxy row also deletes its PostProxy profile. Never
  // used in postproxy mode (the flow owns PostProxy calls there).
  legacyPostProxyClient?: Pick<PostProxyClient, 'deleteProfile'>;
  // TIKTOK_PUBLISHER=direct (with postProxy): TikTok connects through
  // PostDee's own TikTok app, the public TikTok callback route exists, and
  // `rules` decide which TikTok rows can post. Missing means TikTok stays on
  // the active publisher (today's behaviour).
  tikTokDirect?: {
    client: Pick<TikTokClient, 'buildAuthorizeUrl' | 'exchangeCode' | 'getUserInfo'>;
    tokenBox: TikTokTokenBox;
    tokens: TikTokTokenService;
    credentials: Pick<TikTokCredentialStore, 'getByConnection'>;
    rules: SocialProviderRules;
    // Address-keyed limit in front of the public callback route.
    callbackRateLimit?: RequestHandler;
  };
  // SOCIAL_FREE_PLAN_PUBLISHER=postpeer (with postProxy): each member connects
  // through the provider of their plan (memberPostingProvider.ts), PostPeer
  // for free members and PostProxy for paid ones (and the grace after a paid
  // plan); a connect attempt completes with its own provider. Rows of the
  // other provider read `reconnectRequired` with `reconnectReason:
  // 'plan_changed'`; BASIC members see `planLocked` on the platforms the free
  // plan does not include, and connecting one answers 403
  // PLAN_PLATFORM_NOT_INCLUDED. Missing means every member uses the active
  // publisher (today's behaviour).
  memberPosting?: MemberPostingReader;
  // POSTPEER_TIKTOK_APP_ID: PostPeer TikTok connect URLs carry `appId`
  // (PostDee's own TikTok app saved at PostPeer). Missing sends none.
  postPeerTikTokAppId?: string;
  // REMINDER_CHANNELS=on: members may save reminder channels (the reminder
  // routes, reminderConnectionRoutes.ts). Off (the default) refuses new ones
  // and renames; saved ones still list, and can be removed.
  reminderChannelsEnabled?: boolean;
};

// PostPeer connect URLs are single-use and expire after 10 minutes.
const connectAttemptLifetimeMs = 10 * 60 * 1_000;
// The previous holder sees the "moved" notice for this long.
const movedAwayNoticeLifetimeMs = 30 * 24 * 60 * 60 * 1_000;
const noncePattern = /^[A-Za-z0-9_-]{43}$/;
const hashNonce = (nonce: string): string =>
  createHash('sha256').update(nonce).digest('hex');

// 400: the connect request's instagramLogin is not instagram or facebook.
const instagramLoginInvalidResponse = {
  status: 'error',
  code: 'SOCIAL_CONNECTION_LOGIN_INVALID',
  message: 'instagramLogin must be instagram or facebook when provided'
} as const;

// 409: Facebook sign-in for Instagram where the member connects through
// PostPeer (free plan), which has only Instagram's own sign-in.
const instagramLoginNotAvailableResponse = {
  status: 'error',
  code: 'SOCIAL_CONNECTION_LOGIN_NOT_AVAILABLE',
  message: 'Connecting Instagram through Facebook is not available for this account'
} as const;

const sendAttemptExpired = (response: Response) => {
  response.status(409).json({
    status: 'error',
    code: 'SOCIAL_CONNECTION_ATTEMPT_EXPIRED',
    message: 'This connection attempt is no longer available. Please connect again.'
  });
};

const sendUnauthorized = (response: Response) => {
  response.status(401).json({
    status: 'error',
    message: 'Authenticated user is required'
  });
};

const sendTransferChanged = (response: Response) => {
  response.status(409).json({
    status: 'error',
    code: 'SOCIAL_CONNECTION_TRANSFER_CHANGED',
    message: 'The connection changed. Please connect again.'
  });
};

const sendTransferUnavailable = (response: Response) => {
  response.status(409).json({
    status: 'error',
    code: 'SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE',
    message: 'This social account cannot be moved here. Please contact support.'
  });
};

const sendInvalidNonce = (response: Response) => {
  response.status(400).json({
    status: 'error',
    code: 'SOCIAL_CONNECTION_ATTEMPT_INVALID',
    message: 'A valid connection attempt nonce is required.'
  });
};

const sendAccountSetInvalid = (response: Response, max: number = maxSocialAccountSets) => {
  response.status(400).json({
    status: 'error',
    code: 'SOCIAL_ACCOUNT_SET_INVALID',
    message: `The account set must be a number from 1 to ${max}.`
  });
};

const sendAccountSetLocked = (response: Response, accountSetLimit: number) => {
  response.status(409).json({
    status: 'error',
    code: 'SOCIAL_ACCOUNT_SET_LOCKED',
    accountSetLimit,
    message: 'This account set is over your plan. Upgrade or choose it as an active set first.'
  });
};

// Optional account set in a request body: undefined, or an integer 1..max.
const readSetNumber = (value: unknown, max: number): { ok: true; value?: number } | { ok: false } => {
  if (value === undefined) return { ok: true };
  return isSocialAccountSetNumber(value, max) ? { ok: true, value } : { ok: false };
};

const maxAccountSetNameLength = 40;
// eslint-disable-next-line no-control-regex
const controlCharacters = /[\u0000-\u001f\u007f]/;

const maxConnectionIdLength = 256;
const readConnectionId = (value: unknown): { ok: true; value?: string } | { ok: false } => {
  if (value === undefined) return { ok: true };
  if (typeof value !== 'string' || value.trim() === '' || value.length > maxConnectionIdLength) return { ok: false };
  return { ok: true, value };
};

const sendUnsupportedPlatform = (response: Response) => {
  response.status(400).json({
    status: 'error',
    message: 'Unsupported social connection platform'
  });
};

// Maps PostPeer connect failures to API responses. Returns true when handled.
const sendConnectError = (response: Response, error: unknown): boolean => {
  if (error instanceof SocialAccountAlreadyLinkedError) {
    response.status(409).json({
      status: 'error',
      code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
      message: 'This social account is already linked to another user.'
    });
    return true;
  }

  if (error instanceof PostPeerProfileOwnershipConflictError) {
    response.status(409).json({
      status: 'error',
      code: 'SOCIAL_CONNECTION_CONFLICT',
      message: 'Social account linking could not be completed. Please contact support.'
    });
    return true;
  }

  if (error instanceof PostPeerConnectUnavailableError) {
    response.status(503).json({
      status: 'error',
      code: 'SOCIAL_CONNECTION_UNAVAILABLE',
      message: 'Social account linking is not available. Please try again later.'
    });
    return true;
  }

  // PostProxy refused our key: a configuration problem, not the member's.
  if (error instanceof PostProxyApiError && error.kind === 'unauthorized') {
    response.status(503).json({
      status: 'error',
      code: 'SOCIAL_CONNECTION_UNAVAILABLE',
      message: 'Social account linking is not available. Please try again later.'
    });
    return true;
  }

  // TikTok refused PostDee's app credentials or redirect URI: configuration.
  if (error instanceof TikTokApiError && error.kind === 'client') {
    response.status(503).json({
      status: 'error',
      code: 'SOCIAL_CONNECTION_UNAVAILABLE',
      message: 'Social account linking is not available. Please try again later.'
    });
    return true;
  }

  if (error instanceof PostPeerConnectProviderError || error instanceof PostProxyApiError ||
      error instanceof PostProxyRequestError || error instanceof TikTokApiError || error instanceof TikTokRequestError) {
    response.status(502).json({
      status: 'error',
      code: 'SOCIAL_CONNECTION_FAILED',
      message: 'Social account linking failed. Please try again later.'
    });
    return true;
  }

  return false;
};

const maxFacebookPageIdLength = 256;
// eslint-disable-next-line no-control-regex
const pageIdControlCharacters = /[\u0000-\u001f\u007f]/;

// PostPeer groups a user's connected accounts under one profile id. Create it
// once per user and reuse it for connect URLs and integration polling.
const ensureProfileId = async (
  store: SocialConnectionStore,
  connectClient: PostPeerConnectClient,
  userStore: UserStore,
  authUser: AuthUser,
  inFlightCreations: Map<string, Promise<string>>
): Promise<string> => {
  const existing = await store.getProfileId(authUser.id);

  if (existing) {
    return existing;
  }

  const inFlight = inFlightCreations.get(authUser.id);

  if (inFlight) {
    return inFlight;
  }

  const creation = (async () => {
    // PostPeerProfile has a foreign key to User in Prisma. Persist the fresh
    // Firebase identity before creating the external profile so an FK failure
    // cannot leave an avoidable orphan at PostPeer.
    await userStore.ensure(authUser);

    // Another API instance may have saved a profile while the user upsert was
    // running. Re-check before making the external request.
    const profileCreatedElsewhere = await store.getProfileId(authUser.id);

    if (profileCreatedElsewhere) {
      return profileCreatedElsewhere;
    }

    const { profileId } = await connectClient.createProfile({ userId: authUser.id });
    return store.setProfileId({ userId: authUser.id, profileId });
  })();

  inFlightCreations.set(authUser.id, creation);

  try {
    return await creation;
  } finally {
    if (inFlightCreations.get(authUser.id) === creation) {
      inFlightCreations.delete(authUser.id);
    }
  }
};

export const registerSocialConnectionRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  {
    store,
    connectClient,
    userStore,
    now = () => new Date(),
    assertOwnerActive,
    cancelPendingPlatformPosts,
    notifyConnectionMoved,
    tikTokDirectPostEnabled = false,
    postProxyTikTokPrivateOnly = false,
    multiAccountEnabled = false,
    readAccountLimit,
    readAccountSetAllowance,
    accountSetMax = maxSocialAccountSets,
    postProxy,
    groupCleanupWarningsEnabled = false,
    legacyPostProxyClient,
    tikTokDirect: tikTokDirectSettings,
    memberPosting: memberPostingSettings,
    postPeerTikTokAppId,
    reminderChannelsEnabled = false
  }: SocialConnectionRouteDependencies
) => {
  // Direct TikTok needs the PostProxy publisher for the other platforms.
  const tikTokDirect = postProxy ? tikTokDirectSettings : undefined;
  // The free plan on PostPeer runs only beside PostProxy.
  const memberPosting = postProxy ? memberPostingSettings : undefined;
  // Which provider can post for each platform (postproxy mode only).
  const providerRules = tikTokDirect?.rules ?? createSocialProviderRules();
  const allowanceFor = async (authUser: AuthUser): Promise<SocialAccountSetRouteAllowance> => {
    if (multiAccountEnabled && readAccountSetAllowance) {
      const allowance = await readAccountSetAllowance(authUser);
      return { ...allowance, limit: Math.max(1, allowance.limit) };
    }
    const limit = multiAccountEnabled && readAccountLimit ? Math.max(1, await readAccountLimit(authUser)) : 1;
    return { included: limit, paid: 0, bought: 0, limit, max: Math.max(socialAccountSetMaxWithoutExtras, limit),
      extraSetsEnabled: false, purchasable: false };
  };
  const accountLimitFor = async (authUser: AuthUser) => (await allowanceFor(authUser)).limit;

  // Coalesce same-user connect requests inside this API instance. This avoids
  // duplicate external profiles when a user double-taps or two platforms are
  // opened at nearly the same time.
  const inFlightProfileCreations = new Map<string, Promise<string>>();
  // PostPeer integration deletes running in this API instance, so a new
  // connect attempt does not repeat a delete an explicit disconnect owns.
  const integrationDeletesInFlight = new Set<string>();
  const deleteIntegration = async (
    disconnectIntegration: NonNullable<PostPeerConnectClient['disconnectIntegration']>,
    integrationId: string
  ) => {
    integrationDeletesInFlight.add(integrationId);
    try {
      await disconnectIntegration({ integrationId });
    } finally {
      integrationDeletesInFlight.delete(integrationId);
    }
  };
  // Connection statuses. The legacy `connections` list is the primary set's
  // accounts; a platform that is not connected there and whose account moved
  // to another PostDee member within the notice window carries `movedAway`.
  // `accountSets` lists every set with its four platform statuses. The TIKTOK
  // entries always carry `directPostEnabled`, connected or not.
  const connectionsPayload = async (authUser: AuthUser, request?: Pick<Request, 'get'>) => {
    const userId = authUser.id;
    const allowance = await allowanceFor(authUser);
    const accountSetLimit = allowance.limit;
    const [connections, sets] = await Promise.all([
      store.listConnections({ userId }),
      store.listAccountSets(userId)
    ]);
    const ranked = rankSocialAccountSets(sets, connections, accountSetLimit);
    const primary = primarySocialAccountSet(ranked);
    // THREADS and the reminder platforms only for an app that names them
    // (socialPlatformListing.ts).
    const clientReminderPlatforms = readClientReminderPlatforms(request);
    const listedPlatforms = listSocialConnectionPlatforms({
      clientListsThreads: readClientListsThreads(request), clientReminderPlatforms,
      postProxy: Boolean(postProxy), connections
    });
    // With the free plan on PostPeer: the member's plan and provider. A
    // member on PostPeer gets PostPeer's shape below.
    const member = memberPosting ? await memberPosting.read(authUser, { connections }) : undefined;
    const postProxyShape = Boolean(postProxy) && member?.provider !== 'POSTPEER';
    // FACEBOOK_REELS entries carry `pageDraftEnabled`: PostProxy has no Page
    // draft, so it is false with the PostProxy publisher. With the PostProxy
    // publisher TIKTOK entries also say how its TikTok accounts post: Direct
    // Post videos are always public, and an inbox draft goes without the
    // caption. With direct TikTok (PostDee's own TikTok app) the creator's
    // own privacy choices apply and inbox drafts keep the caption. PostPeer
    // mode keeps today's shape. Every automatic platform's entries carry
    // `firstCommentEnabled` (2026-12-17; TikTok, YouTube and Threads since
    // round 3): only PostProxy posts an automatic first comment, and POST
    // /posts refuses one elsewhere. On TikTok also not with direct TikTok
    // (PostDee's own runner posts none) or POSTPROXY_TIKTOK_PRIVATE_ONLY (an
    // Only me post never turns public, and TikTok adds it only then).
    const withDirectPost = (status: SocialConnectionStatus) =>
      status.platform === 'TIKTOK'
        ? {
            ...status, directPostEnabled: tikTokDirectPostEnabled,
            ...(postProxyShape
              ? tikTokDirect
                ? { directPostPublicOnly: false, inboxDraftCaptionIncluded: false }
                : { directPostPublicOnly: !postProxyTikTokPrivateOnly, inboxDraftCaptionIncluded: false }
              : {}),
            firstCommentEnabled: postProxyShape && !tikTokDirect && !postProxyTikTokPrivateOnly
          }
        : status.platform === 'YOUTUBE_SHORTS' || status.platform === 'THREADS'
          ? { ...status, firstCommentEnabled: postProxyShape }
        : status.platform === 'FACEBOOK_REELS'
          ? { ...status, pageDraftEnabled: !postProxyShape, firstCommentEnabled: postProxyShape }
          // Instagram can also be connected through Facebook sign-in (an
          // account linked to a Page) where PostProxy connects it
          // (2026-12-16): the connect request's `instagramLogin`.
          : status.platform === 'INSTAGRAM_REELS'
            ? { ...status, facebookLoginAvailable: postProxyShape, firstCommentEnabled: postProxyShape }
            : status;
    // With the PostProxy publisher an account the provider rules do not
    // accept cannot post: one saved through PostPeer, or with direct TikTok a
    // TikTok account saved through PostProxy or without stored tokens. It
    // carries `reconnectRequired` until the member connects it again (the
    // connect replaces it in the same slot). Other modes keep today's shape.
    // With the free plan on PostPeer the member's provider is the active one,
    // and the flag carries why: the plan changed.
    // A reminder channel never needs a reconnect: nothing posts to it.
    const reconnectKeys = member?.provider === 'POSTPEER'
      ? new Set(connections.filter((connection) => readConnectionProvider(connection) !== 'POSTPEER' &&
        !isReminderConnection(connection)).map(connectionKey))
      : postProxy ? await readReconnectRequiredKeys(providerRules, connections) : new Set<string>();
    // A PostProxy account PostProxy reported disconnected (the platform
    // rejected its credentials) also needs a reconnect, unless the member
    // posts through PostPeer; a reason above wins.
    const withReconnect = (setNumber: number) => (status: SocialConnectionStatus) => {
      if (!postProxy || !status.connected || status.deliveryMode === 'REMINDER') return status;
      const saved = connections.find((connection) =>
        connection.platform === status.platform && readConnectionSetNumber(connection) === setNumber);
      if (!saved) return status;
      if (reconnectKeys.has(connectionKey(saved))) {
        return { ...status, reconnectRequired: true, ...(member ? { reconnectReason: planChangedReconnectReason } : {}) };
      }
      return saved.providerDisconnectedAt && readConnectionProvider(saved) === 'POSTPROXY' && member?.provider !== 'POSTPEER'
        ? { ...status, reconnectRequired: true, reconnectReason: providerDisconnectedReconnectReason }
        : status;
    };
    // BASIC with the free plan on PostPeer: platforms the plan does not include.
    // A reminder channel is open to every plan (owner decision 2026-12-16).
    const withPlanLock = <Status extends SocialConnectionStatus>(status: Status) =>
      member && status.deliveryMode !== 'REMINDER' && isPlanLockedPlatform(member.plan, status.platform)
        ? { ...status, planLocked: true } : status;
    const since = new Date(now().getTime() - movedAwayNoticeLifetimeMs).toISOString();
    // Newest first, so find() picks the latest move for each platform.
    const notices = store.listMovedAway ? await store.listMovedAway({ userId, since }) : [];
    const legacy = buildSocialAccountSetStatuses(connections, primary, listedPlatforms)
      .map(withDirectPost).map(withReconnect(primary))
      .map(withPlanLock).map((status) => {
      const notice = status.connected ? undefined : notices.find(({ platform }) => platform === status.platform);
      return notice ? {
        ...status,
        movedAway: { movedAt: notice.movedAt, ...(notice.displayName ? { displayName: notice.displayName } : {}) }
      } : status;
    });
    // With the switch on: the sets the member can use now (1..limit unless
    // other sets were chosen as active) plus any set that still holds an
    // account, locked when over the limit; no empty locked sets (2026-11-24).
    // With it off only set 1 and any other set that still holds an account.
    const setNumbers = listSocialAccountSetNumbers({ ranked, connections, accountSetLimit, multiAccountEnabled });
    // Automatic group cleanup warnings that still stand, so Connect channels
    // shows them even when the warning push never arrived. Present only while
    // there is one.
    const cleanupWarnings = postProxy && groupCleanupWarningsEnabled && store.listPostProxyGroupsForCleanup
      ? (await store.listPostProxyGroupsForCleanup({
        userId, limit: Math.max(maxSocialAccountSets, allowance.max) * 2
      })).flatMap((group) =>
        group.cleanupWarnedAt && group.cleanupWarnReason ? [{
          setNumber: group.setNumber,
          reason: socialAccountSetCleanupReasonCodes[group.cleanupWarnReason],
          deleteAfter: group.cleanupDeleteAfter ?? group.cleanupWarnedAt
        }] : [])
      : [];
    return {
      ...(cleanupWarnings.length > 0 ? { cleanupWarnings } : {}),
      multiAccountEnabled,
      accountSetLimit,
      accountSetMax: allowance.max,
      // Paid extra account sets, only while they are on.
      ...(allowance.extraSetsEnabled ? {
        accountSetIncluded: allowance.included,
        accountSetBought: allowance.bought,
        extraSetsPurchasable: allowance.purchasable
      } : {}),
      connections: legacy,
      accountSets: setNumbers.map((setNumber) => ({
        setNumber,
        name: sets.find((set) => set.setNumber === setNumber)?.name ?? null,
        locked: isSocialAccountSetLocked(ranked, setNumber, accountSetLimit),
        primary: setNumber === primary,
        connections: buildSocialAccountSetStatuses(connections, setNumber, listedPlatforms)
          .map(withDirectPost).map(withReconnect(setNumber)).map(withPlanLock)
      })),
      // Whether the member may add reminder channels now (REMINDER_CHANNELS),
      // for an app that names at least one reminder platform.
      ...(clientReminderPlatforms.length > 0 ? { reminderChannelsEnabled } : {})
    };
  };

  // The account set a new connect saves into: the requested one, else the
  // primary set. A locked set refuses the connect.
  const readConnectSet = async (authUser: AuthUser, requested?: number) => {
    const [connections, sets] = await Promise.all([
      store.listConnections({ userId: authUser.id }),
      store.listAccountSets(authUser.id)
    ]);
    const accountSetLimit = await accountLimitFor(authUser);
    const ranked = rankSocialAccountSets(sets, connections, accountSetLimit);
    const setNumber = requested ?? primarySocialAccountSet(ranked);
    return { setNumber, accountSetLimit, locked: isSocialAccountSetLocked(ranked, setNumber, accountSetLimit) };
  };

  const transferSupported = () => Boolean(
    assertOwnerActive && store.findExternalAccountHolder && store.transferConnection
  );

  // The member whose saved connection claims this integration's platform
  // account, when a transfer to `userId` could be offered. Undefined when the
  // conflict is anything else (for example a reused provider integration id).
  const findTransferableHolder = async (
    userId: string,
    platform: SocialConnectionPlatform,
    integration: PostPeerIntegration
  ): Promise<(SocialConnection & { externalAccountId: string }) | undefined> => {
    const externalAccountId = integration.platformUserId?.trim();
    if (!transferSupported() || !externalAccountId) return undefined;
    const holder = await store.findExternalAccountHolder!({ platform, externalAccountId });
    // A direct TikTok account is never moved between members (a follow-up).
    if (!holder || holder.userId === userId || holder.externalAccountId !== externalAccountId ||
        holder.postPeerAccountId === integration.id || readConnectionProvider(holder) === 'TIKTOK') {
      return undefined;
    }
    try {
      await assertOwnerActive!(holder.userId);
    } catch {
      return undefined;
    }
    return { ...holder, externalAccountId };
  };

  const accountLeftHook = cancelPendingPlatformPosts ? {
    onAccountLeft: async (previous: SocialConnection) => {
      await cancelPendingPlatformPosts({
        userId: previous.userId, platform: previous.platform, accountId: previous.postPeerAccountId,
        ...(previous.externalAccountId ? { externalAccountId: previous.externalAccountId } : {}),
        mode: 'fail'
      });
    }
  } : {};

  const postProxyFlow = postProxy ? createPostProxyConnectionFlow({
    settings: postProxy,
    store,
    userStore,
    now,
    findTransferableHolder: (userId, platform, claim) => findTransferableHolder(userId, platform, claim),
    ...accountLeftHook
  }) : undefined;

  const tikTokFlow = tikTokDirect ? createTikTokConnectionFlow({
    client: tikTokDirect.client,
    tokenBox: tikTokDirect.tokenBox,
    tokens: tikTokDirect.tokens,
    credentials: tikTokDirect.credentials,
    store,
    userStore,
    now,
    ...accountLeftHook
  }) : undefined;

  // A direct TikTok attempt of the caller, read from a nonce hash.
  const readTikTokAttempt = async (userId: string, nonceHash: string) => {
    if (!tikTokFlow) return undefined;
    const attempt = await store.getConnectAttempt({ userId, nonceHash });
    return attempt?.provider === 'TIKTOK' ? attempt : undefined;
  };

  // Answers a PostProxy refresh or Page choice: errors carry their own body;
  // success is the usual connections payload.
  const sendPostProxyOutcome = async (
    response: Response,
    trace: ReturnType<typeof startSocialConnectionTrace>,
    authUser: AuthUser,
    outcome: PostProxyFlowOutcome
  ) => {
    trace.set(outcome.trace);
    if (outcome.kind === 'expired') {
      sendAttemptExpired(response);
      return;
    }
    if (outcome.kind === 'error') {
      response.status(outcome.status).json(outcome.body);
      return;
    }
    response.set('Cache-Control', 'private, no-store');
    response.json({
      status: 'ok',
      ...(await connectionsPayload(authUser, response.req)),
      ...(outcome.connectAttemptConsumed === undefined ? {} : { connectAttemptConsumed: outcome.connectAttemptConsumed })
    });
  };

  // PostProxy sends the browser here after a connect. Public (no sign-in):
  // it only notes what the URL reported on the attempt and sends the browser
  // back to the app, never completing anything or revealing details.
  if (postProxyFlow) {
    router.get(postProxyReturnPath, ...(postProxy?.returnRateLimit ? [postProxy.returnRateLimit] : []),
      async (request, response) => {
        const trace = startSocialConnectionTrace(response, 'return');
        const { token, result, unknownErrorCode } = readPostProxyReturnQuery(request.originalUrl);
        let attempt: SocialConnectAttempt | undefined;
        try {
          attempt = await postProxyFlow.recordReturn({ ...(token ? { token } : {}), ...(result ? { result } : {}) });
        } catch {
          attempt = undefined;
        }
        trace.set({
          attempt: token !== undefined,
          outcome: attempt ? 'return_recorded' : 'return_unknown',
          ...(attempt ? { platform: attempt.platform } : {}),
          ...(result?.status === 'failed' ? { providerError: result.errorCode } : {}),
          ...(unknownErrorCode ? { providerErrorCode: traceProviderCode(unknownErrorCode) } : {})
        });
        response.set('Cache-Control', 'no-store');
        response.set('Referrer-Policy', 'no-referrer');
        if (attempt?.returnTarget) {
          trace.set({ returnTarget: attempt.returnTarget });
          response.redirect(302, postPeerReturnUriByTarget[attempt.returnTarget]);
          return;
        }
        const nonce = randomBytes(16).toString('base64');
        response.set('Content-Security-Policy',
          `default-src 'none'; script-src 'none'; style-src 'nonce-${nonce}'; img-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'`);
        response.type('html').send(renderPostProxyReturnPage(nonce));
      });
  }

  // TikTok sends the browser here after Login Kit (TIKTOK_PUBLISHER=direct).
  // Public (no sign-in): it seals the one-time code into the attempt, or
  // notes that the member declined, then sends the browser back to the app.
  // It never exchanges the code, completes anything or reveals details.
  if (tikTokFlow) {
    router.get(tikTokCallbackPath, ...(tikTokDirect?.callbackRateLimit ? [tikTokDirect.callbackRateLimit] : []),
      async (request, response) => {
        const trace = startSocialConnectionTrace(response, 'return');
        let recorded: Awaited<ReturnType<typeof tikTokFlow.recordCallback>> = { state: false };
        try {
          recorded = await tikTokFlow.recordCallback(request.originalUrl);
        } catch {
          recorded = { state: recorded.state };
        }
        const { attempt } = recorded;
        trace.set({
          attempt: recorded.state,
          outcome: attempt ? 'return_recorded' : 'return_unknown',
          ...(attempt ? { platform: attempt.platform } : {}),
          ...(recorded.providerError ? { providerError: recorded.providerError } : {})
        });
        response.set('Cache-Control', 'no-store');
        response.set('Referrer-Policy', 'no-referrer');
        if (attempt?.returnTarget) {
          trace.set({ returnTarget: attempt.returnTarget });
          response.redirect(302, postPeerReturnUriByTarget[attempt.returnTarget]);
          return;
        }
        const nonce = randomBytes(16).toString('base64');
        response.set('Content-Security-Policy',
          `default-src 'none'; script-src 'none'; style-src 'nonce-${nonce}'; img-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'`);
        response.type('html').send(renderPostProxyReturnPage(nonce));
      });
  }

  registerReminderConnectionRoutes(router, authMiddleware, {
    store,
    enabled: reminderChannelsEnabled,
    accountSetMax,
    readConnectSet,
    connectionsPayload
  });

  router.get('/social-connections', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      sendUnauthorized(response);
      return;
    }

    response.json({
      status: 'ok',
      ...(await connectionsPayload(authUser, request))
    });
  });

  // Reads the caller's attempt from a raw nonce. Undefined means expired,
  // replaced, consumed or not the caller's.
  const readLiveAttempt = async (userId: string, nonceHash: string): Promise<SocialConnectAttempt | undefined> => {
    const attempt = await store.getConnectAttempt({ userId, nonceHash });
    if (!attempt || !Number.isFinite(Date.parse(attempt.expiresAt)) ||
        Date.parse(attempt.expiresAt) <= now().getTime()) {
      return undefined;
    }
    return attempt;
  };

  // With the free plan on PostPeer both flows run: a connect attempt
  // completes (or transfers) with its own provider, and anything else uses
  // the member's provider. Without it the PostProxy flow handles everything
  // whenever it exists (today's behaviour).
  const usesPostProxyFlow = async (authUser: AuthUser, nonceHash?: string): Promise<boolean> => {
    if (!postProxyFlow) return false;
    if (!memberPosting) return true;
    const attempt = nonceHash === undefined ? undefined : await store.getConnectAttempt({ userId: authUser.id, nonceHash });
    if (attempt) return attempt.provider === 'POSTPROXY';
    return (await memberPosting.read(authUser)).provider === 'POSTPROXY';
  };

  router.post(
    '/social-connections/:platform/connect',
    authMiddleware,
    async (request, response) => {
      const trace = startSocialConnectionTrace(response, 'connect');
      const authUser = readAuthUser(response.locals);
      const platform = request.params.platform;

      if (!authUser) {
        trace.set({ outcome: 'unauthorized' });
        sendUnauthorized(response);
        return;
      }

      // A reminder platform is added by name (reminderConnectionRoutes.ts),
      // never through a provider sign-in.
      if (!isAutomaticPlatform(platform)) {
        trace.set({ outcome: 'unsupported_platform' });
        sendUnsupportedPlatform(response);
        return;
      }

      trace.set({ platform });
      // Threads connects only through PostProxy (threadsPlatform.ts).
      if (platform === 'THREADS' && !postProxyFlow) {
        trace.set({ outcome: 'platform_not_available' });
        response.status(409).json(platformNotAvailableResponse);
        return;
      }
      const payload =
        request.body && typeof request.body === 'object'
          ? (request.body as Record<string, unknown>)
          : {};
      const returnTarget = payload.returnTarget;

      if (returnTarget !== undefined && !isSocialConnectReturnTarget(returnTarget)) {
        trace.set({ outcome: 'invalid_return_target' });
        response.status(400).json({
          status: 'error',
          code: 'SOCIAL_CONNECTION_RETURN_TARGET_INVALID',
          message: 'returnTarget must be android, android-staging, ios or ios-staging when provided'
        });
        return;
      }

      const redirectUri =
        returnTarget === undefined ? undefined : postPeerReturnUriByTarget[returnTarget];
      if (returnTarget !== undefined) trace.set({ returnTarget });

      // Optional Instagram sign-in for this attempt (2026-12-16): `facebook`
      // connects through Facebook sign-in, `instagram` through Instagram's
      // own. Only Instagram uses it; other platforms ignore it.
      const instagramLogin = payload.instagramLogin;
      if (instagramLogin !== undefined && !isPostProxyInstagramLogin(instagramLogin)) {
        trace.set({ outcome: 'invalid_instagram_login' });
        response.status(400).json(instagramLoginInvalidResponse);
        return;
      }
      const requestedInstagramLogin = platform === 'INSTAGRAM_REELS' ? instagramLogin : undefined;

      // Optional account set (account 1, 2, ...). The completed connect saves
      // into it and replaces that set's previous account of the platform.
      const setNumberResult = readSetNumber(payload.setNumber, accountSetMax);
      if (!setNumberResult.ok) {
        trace.set({ outcome: 'invalid_account_set' });
        sendAccountSetInvalid(response, accountSetMax);
        return;
      }

      try {
        // With the free plan on PostPeer: refuse platforms the plan does not
        // include, then connect through the member's provider.
        const member = memberPosting ? await memberPosting.read(authUser) : undefined;
        if (member) trace.set({ postingProvider: member.provider });
        if (member && isPlanLockedPlatform(member.plan, platform)) {
          trace.set({ outcome: 'plan_platform_not_included' });
          response.status(403).json(planPlatformNotIncludedResponse);
          return;
        }

        const connectSet = await readConnectSet(authUser, setNumberResult.value);
        if (connectSet.locked) {
          trace.set({ outcome: 'account_set_locked' });
          sendAccountSetLocked(response, connectSet.accountSetLimit);
          return;
        }

        if (tikTokFlow && platform === 'TIKTOK') {
          const issued = await tikTokFlow.connect({
            authUser,
            setNumber: connectSet.setNumber,
            ...(isSocialConnectReturnTarget(returnTarget) ? { returnTarget } : {})
          });
          trace.set({ outcome: 'connect_url_issued' });
          response.set('Cache-Control', 'private, no-store');
          response.json({ status: 'ok', connectUrl: issued.connectUrl, nonce: issued.nonce, expiresAt: issued.expiresAt });
          return;
        }

        if (postProxyFlow && member?.provider !== 'POSTPEER') {
          const issued = await postProxyFlow.connect({
            authUser,
            platform,
            setNumber: connectSet.setNumber,
            ...(isSocialConnectReturnTarget(returnTarget) ? { returnTarget } : {}),
            ...(requestedInstagramLogin ? { instagramLogin: requestedInstagramLogin } : {})
          });
          trace.set({ ...issued.trace, outcome: 'connect_url_issued' });
          response.set('Cache-Control', 'private, no-store');
          response.json({ status: 'ok', connectUrl: issued.connectUrl, nonce: issued.nonce, expiresAt: issued.expiresAt });
          return;
        }

        // PostPeer has only Instagram's own sign-in.
        if (requestedInstagramLogin === 'facebook') {
          trace.set({ outcome: 'instagram_login_not_available' });
          response.status(409).json(instagramLoginNotAvailableResponse);
          return;
        }

        const profileId = await ensureProfileId(
          store,
          connectClient,
          userStore,
          authUser,
          inFlightProfileCreations
        );
        // Snapshot before issuing the URL. Pre-existing integrations cannot
        // prove completion of this authenticated user's new connect attempt.
        let integrations = await connectClient.listIntegrations({ profileId });
        trace.set({
          existingIntegrations: integrations.filter((integration) => integration.platform === platform).length,
          removedLeftovers: 0
        });

        // PostPeer saves an integration before redirecting and reuses its id
        // when the same account reconnects to the same profile. A leftover from
        // an abandoned attempt would sit in every later baseline and block that
        // account for good, so remove this platform's unsaved integrations
        // before taking the baseline. The profile belongs to this user only.
        if (
          connectClient.supportsIntegrationCleanup !== false &&
          connectClient.disconnectIntegration
        ) {
          const savedIntegrationIds = new Set(
            (await store.listConnections({ userId: authUser.id, platform })).map(({ postPeerAccountId }) => postPeerAccountId)
          );
          const leftoverIds = integrations
            .filter((integration) =>
              integration.platform === platform &&
              !savedIntegrationIds.has(integration.id) &&
              // An explicit disconnect already owns this delete.
              !integrationDeletesInFlight.has(integration.id)
            )
            .map(({ id }) => id);
          for (const integrationId of leftoverIds) {
            await deleteIntegration(connectClient.disconnectIntegration, integrationId);
          }
          trace.set({ removedLeftovers: leftoverIds.length });
          integrations = integrations.filter(({ id }) => !leftoverIds.includes(id));
        }

        const nonce = randomBytes(32).toString('base64url');
        const nonceHash = hashNonce(nonce);
        const expiresAt = new Date(now().getTime() + connectAttemptLifetimeMs).toISOString();
        await store.beginConnectAttempt({
          userId: authUser.id,
          platform,
          setNumber: connectSet.setNumber,
          profileId,
          nonceHash,
          expiresAt,
          baselineIntegrationIds: [...new Set(integrations.map(({ id }) => id))]
        });

        try {
          const { connectUrl } = await connectClient.createConnectUrl({
            platform,
            profileId,
            ...(redirectUri === undefined ? {} : { redirectUri }),
            ...(platform === 'TIKTOK' && postPeerTikTokAppId ? { appId: postPeerTikTokAppId } : {})
          });

          trace.set({ outcome: 'connect_url_issued' });
          response.set('Cache-Control', 'private, no-store');
          response.json({ status: 'ok', connectUrl, nonce, expiresAt });
        } catch (error) {
          // A failed older request must not cancel a newer concurrent attempt.
          await store.cancelConnectAttempt({ userId: authUser.id, platform, nonceHash });
          throw error;
        }
      } catch (error) {
        const errorTrace = socialConnectionErrorTrace(error);
        if (errorTrace) trace.set(errorTrace);

        if (sendConnectError(response, error)) {
          return;
        }

        throw error;
      }
    }
  );

  // The app retains the nonce from connect in its authenticated session. A
  // browser return URI alone never authorizes importing an integration.
  // Without a nonce (the app lost it), only the caller's own live attempt
  // completes, and only on a clean success; every other answer is as before
  // (lostPostPeerConnectAttempts.ts, postProxyConnectionFlow.ts).
  router.post('/social-connections/refresh', authMiddleware, async (request, response) => {
    const trace = startSocialConnectionTrace(response, 'refresh');
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      trace.set({ outcome: 'unauthorized' });
      sendUnauthorized(response);
      return;
    }

    const payload = request.body && typeof request.body === 'object'
      ? request.body as Record<string, unknown> : {};
    const nonce = payload.nonce;
    trace.set({ attempt: nonce !== undefined });
    if (nonce !== undefined &&
        (typeof nonce !== 'string' || !noncePattern.test(nonce))) {
      trace.set({ outcome: 'invalid_nonce' });
      sendInvalidNonce(response);
      return;
    }

    try {
      const nonceHash = typeof nonce === 'string' ? hashNonce(nonce) : undefined;
      // A direct TikTok attempt completes only here. A plain refresh (no
      // nonce) never touches direct TikTok rows: PostProxy upkeep skips
      // every row that is not a PostProxy one.
      const tikTokAttempt = nonceHash === undefined ? undefined : await readTikTokAttempt(authUser.id, nonceHash);
      if (tikTokFlow && tikTokAttempt && nonceHash !== undefined) {
        trace.set({ platform: tikTokAttempt.platform });
        const outcome = await tikTokFlow.refresh({ userId: authUser.id, nonceHash });
        await sendPostProxyOutcome(response, trace, authUser, outcome);
        return;
      }
      if (postProxyFlow && await usesPostProxyFlow(authUser, nonceHash)) {
        const outcome = await postProxyFlow.refresh({
          userId: authUser.id, ...(nonceHash === undefined ? {} : { nonceHash })
        });
        await sendPostProxyOutcome(response, trace, authUser, outcome);
        return;
      }
      const attempt = nonceHash === undefined ? undefined :
        await store.getConnectAttempt({ userId: authUser.id, nonceHash });
      if (attempt) trace.set({ platform: attempt.platform });
      if (nonceHash !== undefined &&
          (!attempt || !Number.isFinite(Date.parse(attempt.expiresAt)) ||
            Date.parse(attempt.expiresAt) <= now().getTime())) {
        trace.set({ outcome: attempt ? 'attempt_expired' : 'attempt_not_found' });
        sendAttemptExpired(response);
        return;
      }

      let profileId = await store.getProfileId(authUser.id);

      if (!profileId && connectClient.findProfile) {
        const recoveredProfile = await connectClient.findProfile({ userId: authUser.id });

        if (recoveredProfile) {
          await userStore.ensure(authUser);
          profileId = await store.setProfileId({
            userId: authUser.id,
            profileId: recoveredProfile.profileId
          });
        }
      }

      if (attempt && attempt.profileId !== profileId) {
        trace.set({ outcome: 'attempt_profile_changed' });
        sendAttemptExpired(response);
        return;
      }

      let connectAttemptConsumed = false;
      if (profileId) {
        // Capture known identities before polling. A provider response can be
        // stale by the time it arrives; never apply it to a connection that
        // completed while this refresh was awaiting PostPeer.
        const existingConnections = await store.listConnections({ userId: authUser.id });
        const integrations = (await connectClient.listIntegrations({ profileId })).filter(
          (integration) => integration.platform !== undefined
        );
        // Slots this refresh completed; reconciliation below leaves them.
        const completedSlots: Array<{ platform: SocialConnectionPlatform; setNumber: number }> = [];
        if (nonceHash === undefined) {
          completedSlots.push(...await completeLostPostPeerAttempts({
            store, now: now(), userId: authUser.id, profileId, integrations
          }));
        }
        if (attempt && nonceHash) {
          const candidates = integrations.filter((integration) =>
            integration.platform === attempt.platform &&
            !attempt.baselineIntegrationIds.includes(integration.id)
          );
          trace.set({ newIntegrations: candidates.length });
          if (candidates.length > 1) {
            trace.set({ outcome: 'ambiguous' });
            response.status(409).json({
              status: 'error',
              code: 'SOCIAL_CONNECTION_COMPLETION_AMBIGUOUS',
              message: 'More than one new social account was found. Please connect again.'
            });
            return;
          }

          const integration = candidates[0];
          if (integration) {
            let completed: SocialConnection | undefined;
            try {
              completed = await store.completeConnectAttempt({
                userId: authUser.id,
                platform: attempt.platform,
                profileId,
                nonceHash,
                integration: {
                  postPeerAccountId: integration.id,
                  displayName: integration.displayName,
                  externalAccountId: integration.platformUserId
                },
                now: now().toISOString(),
                setNumber: attempt.setNumber ?? defaultSocialAccountSet
              });
            } catch (error) {
              // The attempt stays pending. When another member's saved
              // connection holds this platform account, a newer app may ask
              // the caller to confirm a transfer with the same nonce.
              if (error instanceof SocialAccountAlreadyLinkedError &&
                  await findTransferableHolder(authUser.id, attempt.platform, integration)) {
                trace.set({ outcome: 'transfer_available' });
                response.status(409).json({
                  status: 'error',
                  code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
                  message: 'This social account is already linked to another user.',
                  transferAvailable: true,
                  platform: attempt.platform
                });
                return;
              }
              throw error;
            }
            if (!completed) {
              trace.set({ outcome: 'attempt_consume_failed' });
              sendAttemptExpired(response);
              return;
            }
            connectAttemptConsumed = true;
            completedSlots.push({ platform: attempt.platform, setNumber: attempt.setNumber ?? defaultSocialAccountSet });
          }
        }
        if (!attempt && completedSlots[0]) {
          trace.set({
            platform: completedSlots[0].platform,
            completedWithoutNonce: completedSlots.length,
            outcome: 'completed_without_nonce'
          });
        } else {
          trace.set({
            outcome: !attempt ? 'reconciled' : connectAttemptConsumed ? 'completed' : 'no_new_integration'
          });
        }

        // Legacy refreshes remain useful for known connections, but cannot
        // import or silently replace any provider/external account identity.
        for (const existing of existingConnections) {
          // PostProxy rows are not PostPeer's to retire; they read as
          // "reconnect needed" while PostPeer is the active provider.
          if (readConnectionProvider(existing) !== 'POSTPEER') continue;
          // The completed connect already replaced this set's old account.
          if (completedSlots.some((slot) => slot.platform === existing.platform &&
              slot.setNumber === readConnectionSetNumber(existing))) {
            continue;
          }
          const integration = integrations.find((candidate) =>
            candidate.platform === existing.platform &&
            candidate.id === existing.postPeerAccountId &&
            candidate.platformUserId === existing.externalAccountId
          );
          // The store compares the current identity atomically. An older
          // refresh cannot overwrite/remove a newer completed connection or
          // cancel a pending connect attempt during ordinary reconciliation.
          await store.reconcileExistingConnection({
            userId: authUser.id,
            platform: existing.platform,
            expectedPostPeerAccountId: existing.postPeerAccountId,
            expectedExternalAccountId: existing.externalAccountId,
            ...(integration ? {
              integration: {
                postPeerAccountId: existing.postPeerAccountId,
                externalAccountId: existing.externalAccountId,
                displayName: integration.displayName
              }
            } : {})
          });
        }
      } else {
        trace.set({ outcome: 'no_profile' });
      }

      response.set('Cache-Control', 'private, no-store');
      response.json({
        status: 'ok',
        ...(await connectionsPayload(authUser, request)),
        ...(nonceHash === undefined ? {} : { connectAttemptConsumed })
      });
    } catch (error) {
      const errorTrace = socialConnectionErrorTrace(error);
      // A store or provider failure replaces any outcome set before it threw.
      trace.set({ outcome: undefined, ...errorTrace });

      if (sendConnectError(response, error)) {
        return;
      }

      throw error;
    }
  });

  // PostProxy Facebook: the member picks one of the profile's Pages after
  // refresh answered SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED. Answers like a
  // completed refresh. The path names FACEBOOK, not FACEBOOK_REELS (contract).
  if (postProxyFlow) {
    router.post('/social-connections/FACEBOOK/page', authMiddleware, async (request, response) => {
      const trace = startSocialConnectionTrace(response, 'page');
      const authUser = readAuthUser(response.locals);

      if (!authUser) {
        trace.set({ outcome: 'unauthorized' });
        sendUnauthorized(response);
        return;
      }

      trace.set({ attempt: true, platform: 'FACEBOOK_REELS' });
      const payload = request.body && typeof request.body === 'object'
        ? request.body as Record<string, unknown> : {};
      const { nonce, pageId } = payload;
      if (typeof nonce !== 'string' || !noncePattern.test(nonce)) {
        trace.set({ outcome: 'invalid_nonce' });
        sendInvalidNonce(response);
        return;
      }
      if (typeof pageId !== 'string' || pageId.trim() === '' || pageId.length > maxFacebookPageIdLength ||
          pageIdControlCharacters.test(pageId)) {
        trace.set({ outcome: 'page_invalid' });
        response.status(400).json({
          status: 'error',
          code: 'SOCIAL_FACEBOOK_PAGE_INVALID',
          message: 'Choose one of the Facebook Pages offered for this account.'
        });
        return;
      }

      try {
        const outcome = await postProxyFlow.choosePage({ userId: authUser.id, nonceHash: hashNonce(nonce), pageId });
        await sendPostProxyOutcome(response, trace, authUser, outcome);
      } catch (error) {
        const errorTrace = socialConnectionErrorTrace(error);
        trace.set({ outcome: undefined, ...errorTrace });

        if (sendConnectError(response, error)) {
          return;
        }

        throw error;
      }
    });
  }

  // Moves a social account that another member's saved connection holds to
  // the caller, after the caller completed OAuth for it (refresh answered
  // `transferAvailable`) and confirmed in the app. Everything is checked again
  // here; the previous holder learns nothing about the caller.
  router.post('/social-connections/transfer', authMiddleware, async (request, response) => {
    const trace = startSocialConnectionTrace(response, 'transfer');
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      trace.set({ outcome: 'unauthorized' });
      sendUnauthorized(response);
      return;
    }

    const payload = request.body && typeof request.body === 'object'
      ? request.body as Record<string, unknown> : {};
    const nonce = payload.nonce;
    trace.set({ attempt: true });
    if (typeof nonce !== 'string' || !noncePattern.test(nonce)) {
      trace.set({ outcome: 'invalid_nonce' });
      sendInvalidNonce(response);
      return;
    }

    try {
      const nonceHash = hashNonce(nonce);
      // Moving a direct TikTok account between members is not offered yet.
      const tikTokAttempt = await readTikTokAttempt(authUser.id, nonceHash);
      if (tikTokAttempt) {
        trace.set({ platform: tikTokAttempt.platform, outcome: 'transfer_unavailable' });
        sendTransferUnavailable(response);
        return;
      }
      // The caller's attempt, its provider profile (PostPeer profile or
      // PostProxy group) and the account its OAuth proved.
      let attempt: SocialConnectAttempt;
      let profileId: string;
      let integrationInput: Parameters<SocialConnectionStore['completeConnectAttempt']>[0]['integration'];
      let claim: { id: string; platformUserId?: string };
      const viaPostProxy = postProxyFlow && await usesPostProxyFlow(authUser, nonceHash) ? postProxyFlow : undefined;
      if (viaPostProxy) {
        const scope = await viaPostProxy.readAttemptScope(authUser.id, nonceHash);
        if ('outcome' in scope) {
          trace.set(scope.outcome.trace);
          sendAttemptExpired(response);
          return;
        }
        attempt = scope.attempt;
        profileId = attempt.profileId;
        trace.set({ platform: attempt.platform });
        const candidate = await viaPostProxy.readTransferCandidate(attempt, scope.profiles);
        trace.set({ newIntegrations: candidate ? 1 : 0 });
        if (!candidate) {
          trace.set({ outcome: 'transfer_changed' });
          sendTransferChanged(response);
          return;
        }
        integrationInput = candidate.integration;
        claim = {
          id: candidate.profile.id,
          ...(candidate.integration.externalAccountId ? { platformUserId: candidate.integration.externalAccountId } : {})
        };
      } else {
        const liveAttempt = await readLiveAttempt(authUser.id, nonceHash);
        if (liveAttempt) trace.set({ platform: liveAttempt.platform });
        const postPeerProfileId = await store.getProfileId(authUser.id);
        if (!liveAttempt || !postPeerProfileId || liveAttempt.profileId !== postPeerProfileId) {
          trace.set({ outcome: liveAttempt ? 'attempt_profile_changed' : 'attempt_not_found' });
          sendAttemptExpired(response);
          return;
        }
        attempt = liveAttempt;
        profileId = postPeerProfileId;

        const candidates = (await connectClient.listIntegrations({ profileId })).filter((integration) =>
          integration.platform === liveAttempt.platform &&
          !liveAttempt.baselineIntegrationIds.includes(integration.id)
        );
        trace.set({ newIntegrations: candidates.length });
        const integration = candidates.length === 1 ? candidates[0] : undefined;
        if (!integration) {
          trace.set({ outcome: 'transfer_changed' });
          sendTransferChanged(response);
          return;
        }

        integrationInput = {
          postPeerAccountId: integration.id,
          displayName: integration.displayName,
          externalAccountId: integration.platformUserId
        };
        claim = integration;
      }
      const holder = await findTransferableHolder(authUser.id, attempt.platform, claim);
      if (!holder) {
        const externalAccountId = claim.platformUserId?.trim();
        const currentHolder = externalAccountId && store.findExternalAccountHolder
          ? await store.findExternalAccountHolder({ platform: attempt.platform, externalAccountId })
          : undefined;
        if (currentHolder && currentHolder.userId !== authUser.id) {
          // Still held, but not transferable (support off, inactive holder,
          // reused provider id). Nothing is written.
          trace.set({ outcome: 'transfer_unavailable' });
          sendTransferUnavailable(response);
          return;
        }
        // The holder disconnected meanwhile: finish as an ordinary connect.
        const completed = await store.completeConnectAttempt({
          userId: authUser.id,
          platform: attempt.platform,
          profileId,
          nonceHash,
          integration: integrationInput,
          now: now().toISOString(),
          setNumber: attempt.setNumber ?? defaultSocialAccountSet
        });
        if (!completed) {
          trace.set({ outcome: 'attempt_consume_failed' });
          sendAttemptExpired(response);
          return;
        }
        trace.set({ outcome: 'completed' });
        response.set('Cache-Control', 'private, no-store');
        response.json({ status: 'ok', ...(await connectionsPayload(authUser, request)), connectAttemptConsumed: true });
        return;
      }

      const result = await store.transferConnection!({
        userId: authUser.id,
        platform: attempt.platform,
        profileId,
        nonceHash,
        integration: { ...integrationInput, externalAccountId: holder.externalAccountId },
        now: now().toISOString(),
        setNumber: attempt.setNumber ?? defaultSocialAccountSet,
        expectedHolder: {
          userId: holder.userId,
          ...(holder.id ? { connectionId: holder.id } : {}),
          postPeerAccountId: holder.postPeerAccountId,
          externalAccountId: holder.externalAccountId
        }
      });
      if (result.status === 'attempt_expired') {
        trace.set({ outcome: 'attempt_consume_failed' });
        sendAttemptExpired(response);
        return;
      }
      if (result.status === 'holder_changed') {
        trace.set({ outcome: 'transfer_changed' });
        sendTransferChanged(response);
        return;
      }

      const { previous } = result;
      // The move is committed. The previous holder's PostDee row is gone, so
      // publish-time revalidation already stops their old posts; the steps
      // below are cleanup and must not fail the caller's response. With the
      // free plan on PostPeer a holder of the other provider is left in place
      // there (a remote revoke could end the caller's new grant).
      if (viaPostProxy) {
        // PostProxy mode: the holder's PostProxy profile is deleted. A legacy
        // PostPeer holder is left to PostPeer (no PostPeer call here).
        if (readConnectionProvider(previous) === 'POSTPROXY') {
          try {
            await viaPostProxy.deleteHolderProfile(previous);
            trace.set({ holderCleanup: 'ok' });
          } catch {
            trace.set({ holderCleanup: 'failed' });
          }
        } else {
          trace.set({ holderCleanup: 'skipped' });
        }
      } else if (readConnectionProvider(previous) === 'POSTPROXY') {
        // PostPeer mode after a rollback: a PostProxy holder's profile is
        // deleted at PostProxy when its client is kept; PostPeer never gets
        // a PostProxy id.
        try {
          if (legacyPostProxyClient) {
            await legacyPostProxyClient.deleteProfile(previous.postPeerAccountId);
            trace.set({ holderCleanup: 'ok' });
          } else {
            trace.set({ holderCleanup: 'skipped' });
          }
        } catch {
          trace.set({ holderCleanup: 'failed' });
        }
      } else if (connectClient.supportsIntegrationCleanup !== false && connectClient.disconnectIntegration) {
        try {
          await deleteIntegration(connectClient.disconnectIntegration, previous.postPeerAccountId);
          trace.set({ holderCleanup: 'ok' });
        } catch {
          trace.set({ holderCleanup: 'failed' });
        }
      } else {
        trace.set({ holderCleanup: 'skipped' });
      }
      if (cancelPendingPlatformPosts) {
        try {
          const cancelled = await cancelPendingPlatformPosts({
            userId: previous.userId, platform: previous.platform, accountId: previous.postPeerAccountId
          });
          trace.set({ postCancel: 'ok', removedPosts: cancelled.removedPosts, trimmedPosts: cancelled.trimmedPosts });
        } catch {
          trace.set({ postCancel: 'failed' });
        }
      } else {
        trace.set({ postCancel: 'skipped' });
      }
      try {
        await notifyConnectionMoved?.({
          userId: previous.userId,
          platform: previous.platform,
          ...(previous.displayName ? { displayName: previous.displayName } : {})
        });
      } catch {
        // Push is best effort; the moved notice in the app still shows.
      }

      trace.set({ outcome: 'transferred' });
      response.set('Cache-Control', 'private, no-store');
      response.json({ status: 'ok', ...(await connectionsPayload(authUser, request)), connectAttemptConsumed: true });
    } catch (error) {
      const errorTrace = socialConnectionErrorTrace(error);
      trace.set({ outcome: undefined, ...errorTrace });

      if (sendConnectError(response, error)) {
        return;
      }

      throw error;
    }
  });

  router.delete(
    '/social-connections/:platform',
    authMiddleware,
    async (request, response) => {
      const trace = startSocialConnectionTrace(response, 'disconnect');
      const authUser = readAuthUser(response.locals);
      const platform = request.params.platform;

      if (!authUser) {
        trace.set({ outcome: 'unauthorized' });
        sendUnauthorized(response);
        return;
      }

      if (!isSocialConnectionPlatform(platform)) {
        trace.set({ outcome: 'unsupported_platform' });
        sendUnsupportedPlatform(response);
        return;
      }

      trace.set({ platform });
      // Optional: one account of the platform. Without it the primary account
      // is disconnected and a pending connect attempt is cancelled (legacy).
      const connectionIdResult = readConnectionId(request.query.connectionId);
      if (!connectionIdResult.ok) {
        trace.set({ outcome: 'invalid_connection_id' });
        response.status(400).json({
          status: 'error',
          code: 'SOCIAL_CONNECTION_ID_INVALID',
          message: 'connectionId must be a non-empty string when provided'
        });
        return;
      }
      const connectionInput = { userId: authUser.id, platform };
      // Snapshot both identities before waiting for the provider. Conditional
      // cleanup below cannot remove a later connection or connect attempt.
      const { connection, nonceHash } = await store.getDisconnectSnapshot({
        ...connectionInput,
        ...(connectionIdResult.value ? { connectionId: connectionIdResult.value } : {})
      });
      const cancelCapturedAttempt = async () => {
        if (nonceHash && !connectionIdResult.value) {
          await store.cancelConnectAttempt({ ...connectionInput, nonceHash });
        }
      };

      // A repeated DELETE is a successful no-op. More importantly, do not
      // remove a saved connection until PostPeer confirms that the external
      // integration is gone; otherwise the next refresh can recreate it.
      if (!connection) {
        await cancelCapturedAttempt();
        trace.set({ outcome: 'not_connected' });
        response.json({ status: 'ok' });
        return;
      }

      // A reminder channel exists only here: its row goes, with no provider
      // call. Waiting posts bound to it fail at their time with the unit
      // returned (modules/reminders).
      if (isReminderConnection(connection)) {
        await store.reconcileExistingConnection({
          ...connectionInput,
          expectedPostPeerAccountId: connection.postPeerAccountId,
          expectedExternalAccountId: connection.externalAccountId
        });
        await cancelCapturedAttempt();
        trace.set({ outcome: 'disconnected', providerCleanup: 'skipped' });
        response.json({ status: 'ok' });
        return;
      }

      const isPostProxyRow = readConnectionProvider(connection) === 'POSTPROXY';
      const isTikTokDirectRow = readConnectionProvider(connection) === 'TIKTOK';
      const canCleanPostPeer = connectClient.supportsIntegrationCleanup !== false &&
        Boolean(connectClient.disconnectIntegration);
      // Only a PostPeer row in PostPeer mode needs PostPeer to confirm first;
      // with the free plan on PostPeer, also a PostPeer row of a member who
      // posts through PostPeer (it is their live account, as in PostPeer mode).
      const isPostPeerRow = !isPostProxyRow && !isTikTokDirectRow;
      const postPeerConfirmsFirst = isPostPeerRow && (!postProxyFlow ||
        (memberPosting !== undefined && (await memberPosting.read(authUser)).provider === 'POSTPEER'));
      if (postPeerConfirmsFirst && !canCleanPostPeer) {
        trace.set({ outcome: 'provider_unavailable' });
        sendConnectError(response, new PostPeerConnectUnavailableError());
        return;
      }

      try {
        // Each row is removed at its own provider, never with another
        // provider's id. A PostProxy row loses its profile at PostProxy first
        // (already gone is fine): through the flow in postproxy mode, through
        // the kept PostProxy client after a rollback to PostPeer, else only
        // here. A PostPeer row loses its PostPeer integration: required in
        // PostPeer mode; best effort in postproxy mode, where the row cannot
        // post anyway. A direct TikTok row gives its grant back to TikTok,
        // best effort (its stored tokens go with the row); without the
        // direct TikTok setup (a rollback) there is nothing to call.
        if (isTikTokDirectRow) {
          if (tikTokDirect) {
            const revoked = await tikTokDirect.tokens.revokeConnection(connection);
            trace.set({ providerCleanup: revoked ? 'ok' : 'failed' });
          } else {
            trace.set({ providerCleanup: 'skipped' });
          }
        } else if (isPostProxyRow) {
          if (postProxyFlow) {
            await postProxyFlow.deleteProfile(connection.postPeerAccountId);
          } else if (legacyPostProxyClient) {
            await legacyPostProxyClient.deleteProfile(connection.postPeerAccountId);
            trace.set({ providerCleanup: 'ok' });
          } else {
            trace.set({ providerCleanup: 'skipped' });
          }
        } else if (!postPeerConfirmsFirst) {
          if (canCleanPostPeer) {
            try {
              await deleteIntegration(connectClient.disconnectIntegration!, connection.postPeerAccountId);
              trace.set({ providerCleanup: 'ok' });
            } catch {
              trace.set({ providerCleanup: 'failed' });
            }
          } else {
            trace.set({ providerCleanup: 'skipped' });
          }
        } else {
          await deleteIntegration(connectClient.disconnectIntegration!, connection.postPeerAccountId);
        }
        await store.reconcileExistingConnection({
          ...connectionInput,
          expectedPostPeerAccountId: connection.postPeerAccountId,
          expectedExternalAccountId: connection.externalAccountId
        });
        await cancelCapturedAttempt();
      } catch (error) {
        const errorTrace = socialConnectionErrorTrace(error);
        if (errorTrace) trace.set(errorTrace);

        if (sendConnectError(response, error)) {
          return;
        }

        throw error;
      }

      // The PostProxy account is gone from PostDee, so its waiting posts
      // cannot go out: cancel them (FAILED, one push), in either mode. Best
      // effort, like the transfer cleanup; the disconnect itself is done.
      if ((isPostProxyRow || isTikTokDirectRow) && cancelPendingPlatformPosts) {
        try {
          const cancelled = await cancelPendingPlatformPosts({
            userId: authUser.id, platform, accountId: connection.postPeerAccountId,
            ...(connection.externalAccountId ? { externalAccountId: connection.externalAccountId } : {}),
            mode: 'fail'
          });
          trace.set({ postCancel: 'ok', failedPlatforms: cancelled.failedPlatforms ?? 0 });
        } catch {
          trace.set({ postCancel: 'failed' });
        }
      }

      trace.set({ outcome: 'disconnected' });
      response.json({ status: 'ok' });
    }
  );

  // Account sets: the member picks which sets stay active (used after a
  // downgrade leaves sets over the plan limit).
  router.put('/social-connections/account-sets/active', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      sendUnauthorized(response);
      return;
    }

    const payload = request.body && typeof request.body === 'object'
      ? request.body as Record<string, unknown> : {};
    const setNumbers = payload.setNumbers;
    const accountSetLimit = await accountLimitFor(authUser);
    // Only ranked sets: 1..limit and sets holding an account or chosen
    // before; an empty set above the limit that was never chosen is not.
    const readListedSets = async () => {
      const [sets, connections] = await Promise.all([
        store.listAccountSets(authUser.id), store.listConnections({ userId: authUser.id })
      ]);
      return rankSocialAccountSets(sets, connections, accountSetLimit);
    };
    const listed = Array.isArray(setNumbers) && setNumbers.length >= 1 && setNumbers.length <= accountSetLimit &&
      setNumbers.every((setNumber) => isSocialAccountSetNumber(setNumber, accountSetMax))
      ? await readListedSets()
      : [];
    if (!Array.isArray(setNumbers) || setNumbers.length < 1 || setNumbers.length > accountSetLimit ||
        !setNumbers.every((setNumber) => isSocialAccountSetNumber(setNumber, accountSetMax) && listed.includes(setNumber)) ||
        new Set(setNumbers).size !== setNumbers.length) {
      response.status(400).json({
        status: 'error',
        code: 'SOCIAL_ACCOUNT_SETS_INVALID',
        message: 'setNumbers must list your account sets, up to your plan limit.'
      });
      return;
    }

    if (!store.setActiveAccountSets) {
      sendConnectError(response, new PostPeerConnectUnavailableError());
      return;
    }

    await store.setActiveAccountSets({ userId: authUser.id, setNumbers: setNumbers as number[], now: now().toISOString() });
    response.set('Cache-Control', 'private, no-store');
    response.json({ status: 'ok', ...(await connectionsPayload(authUser, request)) });
  });

  // Account sets: an optional member-chosen name; null or "" resets it.
  router.patch('/social-connections/account-sets/:setNumber', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      sendUnauthorized(response);
      return;
    }

    const rawSetNumber = String(request.params.setNumber ?? '');
    const setNumber = /^[0-9]+$/.test(rawSetNumber) ? Number(rawSetNumber) : Number.NaN;
    if (!isSocialAccountSetNumber(setNumber, accountSetMax)) {
      sendAccountSetInvalid(response, accountSetMax);
      return;
    }

    const payload = request.body && typeof request.body === 'object'
      ? request.body as Record<string, unknown> : {};
    const name = payload.name;
    const trimmed = typeof name === 'string' ? name.trim() : undefined;
    if (!(name === null || typeof name === 'string') ||
        (trimmed !== undefined && (Array.from(trimmed).length > maxAccountSetNameLength || controlCharacters.test(trimmed)))) {
      response.status(400).json({
        status: 'error',
        code: 'SOCIAL_ACCOUNT_SET_NAME_INVALID',
        message: `name must be up to ${maxAccountSetNameLength} characters, or null to reset.`
      });
      return;
    }

    if (!store.renameAccountSet) {
      sendConnectError(response, new PostPeerConnectUnavailableError());
      return;
    }

    await store.renameAccountSet({ userId: authUser.id, setNumber, ...(trimmed ? { name: trimmed } : {}) });
    response.set('Cache-Control', 'private, no-store');
    response.json({ status: 'ok', ...(await connectionsPayload(authUser, request)) });
  });
};
