import { createHash, createHmac, hkdfSync, randomBytes } from 'node:crypto';

import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import type { AuthUser } from '../auth/authTypes.js';
import {
  PostProxyApiError,
  PostProxyRequestError,
  type PostProxyClient,
  type PostProxyPlacement,
  type PostProxyPlatform,
  type PostProxyProfile
} from '../postProxy/postProxyClient.js';
import type { UserStore } from '../users/userStore.js';
import { isAutomaticPlatform, type AutomaticPlatform } from '../reminders/reminderChannels.js';
import {
  PostPeerConnectProviderError,
  PostPeerConnectUnavailableError,
  isTrustedSocialConnectUrl
} from './postPeerConnectClient.js';
import {
  SocialAccountAlreadyLinkedError,
  defaultSocialAccountSet,
  readConnectionProvider,
  readConnectionSetNumber,
  type PostProxyConnectErrorCode,
  type PostProxyProfileGroupRecord,
  type SocialConnectAttempt,
  type SocialConnectProviderResult,
  type SocialConnectReturnTarget,
  type SocialConnection,
  type SocialConnectionPlatform,
  type SocialConnectionStore,
  type UpsertSocialConnectionInput
} from './socialConnectionStore.js';
import { traceProviderCode, type SocialConnectionTraceFields } from './socialConnectionTrace.js';

/**
 * Social account connections through PostProxy (SOCIAL_PUBLISHER=postproxy).
 *
 * - Each account set has one PostProxy profile group (created on first use).
 * - Connect asks PostProxy for an OAuth URL whose redirect is our public return
 *   route with a random return token; the app keeps its nonce as today.
 * - Refresh reads the group's profiles: PostProxy's list is the source of
 *   truth. What the return URL reported only explains a missing profile.
 * - Facebook Pages are placements of the Facebook profile; the member's
 *   chosen Page is saved on the connection.
 */
export type PostProxyConnectionSettings = {
  client: PostProxyClient;
  // Public origin of this API, for the return URL.
  publicApiBaseUrl: string;
  // Keys the HMAC in group names and idempotency keys (server secret). The
  // app passes derivePostProxyNameSecret(POSTPROXY_API_KEY), never the key.
  nameSecret: string;
  // POSTPROXY_INSTAGRAM_ONBOARDING: which sign-in PostProxy uses for an
  // Instagram connect. `facebook` signs in through Facebook (an Instagram
  // account linked to a Page the member manages); `instagram` uses
  // Instagram's own sign-in; unset leaves the choice to PostProxy (on
  // 2026-12-16 that was Instagram's own sign-in). Added 2026-12-16: on phones with the Instagram
  // app, Instagram's own sign-in hands the step after the password to that
  // app and the connect never returns.
  instagramOnboarding?: PostProxyInstagramLogin;
};

/** How PostProxy signs a member in to connect Instagram (its `onboarding`). */
export type PostProxyInstagramLogin = 'instagram' | 'facebook';

/** The connect request's optional `instagramLogin`, when it is one of the two. */
export const isPostProxyInstagramLogin = (value: unknown): value is PostProxyInstagramLogin =>
  value === 'instagram' || value === 'facebook';

export const postProxyReturnPath = '/social-connections/postproxy/return';

// Reminder platforms never reach a PostProxy connect.
const postProxyPlatformBySocialPlatform: Record<AutomaticPlatform, PostProxyPlatform> = {
  TIKTOK: 'tiktok',
  YOUTUBE_SHORTS: 'youtube',
  INSTAGRAM_REELS: 'instagram',
  FACEBOOK_REELS: 'facebook',
  THREADS: 'threads'
};

// The PostProxy slug of a saved row's platform; none for a reminder platform.
const postProxySlugOf = (platform: SocialConnectionPlatform): PostProxyPlatform | undefined =>
  isAutomaticPlatform(platform) ? postProxyPlatformBySocialPlatform[platform] : undefined;

// PostProxy connect pages live on postproxy.dev; OAuth may also start on the
// platform's own host, like PostPeer's.
const postProxyHostnameRoot = 'postproxy.dev';
// Same lifetime as PostPeer attempts.
const connectAttemptLifetimeMs = 10 * 60 * 1_000;
const pendingRetryAfterSeconds = 5;
const maxReturnValueLength = 256;
const returnTokenPattern = /^[A-Za-z0-9_-]{43}$/;
const postProxyConnectErrorCodes = new Set<PostProxyConnectErrorCode>([
  'user_abandoned', 'account_is_already_connected', 'update_failed'
]);

const sha256 = (value: string) => createHash('sha256').update(value).digest('hex');

const hmac = (secret: string, value: string) => createHmac('sha256', secret).update(value).digest('hex');

// The group-name and idempotency-key HMAC key: an HKDF-SHA256 subkey of the
// PostProxy API key, so the API key itself serves only API calls. Names are
// cosmetic (a group is always found by its stored id), so groups made with
// the raw key keep working under their old names.
export const derivePostProxyNameSecret = (apiKey: string) =>
  Buffer.from(hkdfSync('sha256', apiKey, Buffer.alloc(0), 'postdee-postproxy-group-name-v1', 32)).toString('hex');

// Never the raw user id or email: a versioned 128-bit HMAC suffix, shared by
// the member's sets, plus the set number.
export const buildPostProxyGroupName = ({ userId, setNumber, secret }: {
  userId: string; setNumber: number; secret: string;
}) => `PostDee v3 ${hmac(secret, `postdee-group:v3:${userId.trim()}`).slice(0, 32)} s${setNumber}`;

// Stable for one member and set, so a retried or concurrent create replays the
// same group. A replacement for a group PostProxy no longer has gets its own key.
export const buildPostProxyGroupIdempotencyKey = ({ userId, setNumber, secret, replacedGroupId }: {
  userId: string; setNumber: number; secret: string; replacedGroupId?: string;
}) => `postdee-group-v3-${hmac(secret, `postdee-group-key:v3:${userId.trim()}:${setNumber}:${replacedGroupId ?? ''}`).slice(0, 48)}`;

const isPostProxyNotFound = (error: unknown) => error instanceof PostProxyApiError && error.kind === 'not_found';

// eslint-disable-next-line no-control-regex
const controlCharacters = /[\u0000-\u001f\u007f]/;

const readReturnValue = (value: string | null): string | undefined => {
  const trimmed = value?.trim();
  return trimmed && trimmed.length <= maxReturnValueLength && !controlCharacters.test(trimmed) ? trimmed : undefined;
};

/**
 * Reads the return URL PostProxy sent the browser to:
 * `?attempt=<token>&id=<profileId>&platform_id=<id>` after a connect, or
 * `?attempt=<token>&failure=true&error_code=<code>`. If PostProxy appends its
 * own `?id=...` to our URL (which already has a query), the second `?` is
 * read as `&`. Values are untrusted. `unknownErrorCode` is the raw
 * error_code when it is not one PostDee knows; it is only ever logged
 * through traceProviderCode and never stored.
 */
export const readPostProxyReturnQuery = (originalUrl: string): {
  token?: string;
  result?: SocialConnectProviderResult;
  unknownErrorCode?: string;
} => {
  const queryStart = originalUrl.indexOf('?');
  if (queryStart < 0) return {};
  const params = new URLSearchParams(originalUrl.slice(queryStart + 1).replace(/\?/g, '&'));
  const rawToken = params.get('attempt');
  const token = rawToken && returnTokenPattern.test(rawToken) ? rawToken : undefined;
  const platformId = readReturnValue(params.get('platform_id'));
  const failureCode = params.get('error_code');
  if (params.get('failure') === 'true' || failureCode !== null) {
    const errorCode = postProxyConnectErrorCodes.has(failureCode as PostProxyConnectErrorCode)
      ? failureCode as PostProxyConnectErrorCode : 'unknown';
    const unknownErrorCode = errorCode === 'unknown' && failureCode?.trim() ? failureCode.trim() : undefined;
    return {
      ...(token ? { token } : {}),
      result: { status: 'failed', errorCode, ...(platformId ? { platformId } : {}) },
      ...(unknownErrorCode ? { unknownErrorCode } : {})
    };
  }
  const profileId = readReturnValue(params.get('id'));
  if (profileId || platformId) {
    return {
      ...(token ? { token } : {}),
      result: { status: 'connected', ...(profileId ? { profileId } : {}), ...(platformId ? { platformId } : {}) }
    };
  }
  return token ? { token } : {};
};

export const hashPostProxyReturnToken = sha256;

// Only https picture URLs reach the app; anything else is null.
const readHttpsUrl = (value: string | null): string | null => {
  if (!value || value.includes('\\')) return null;
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && url.hostname && !url.username && !url.password ? url.toString() : null;
  } catch {
    return null;
  }
};

// The member's Facebook Pages offered by the Page picker.
export type PostProxyFacebookPageChoice = { id: string; name: string; avatarUrl: string | null };

type PlacementWithId = PostProxyPlacement & { id: string };

const readPages = (placements: PostProxyPlacement[]): PlacementWithId[] =>
  placements.filter((placement): placement is PlacementWithId => typeof placement.id === 'string' && placement.id.length > 0);

const pageChoices = (pages: PlacementWithId[]): PostProxyFacebookPageChoice[] =>
  pages.map((page) => ({ id: page.id, name: page.name, avatarUrl: readHttpsUrl(page.avatarUrl) }));

// The connection a completed PostProxy profile (or Facebook Page) is saved as.
const buildIntegration = (
  profile: PostProxyProfile,
  page?: PlacementWithId
): Omit<UpsertSocialConnectionInput, 'userId' | 'platform' | 'setNumber'> => {
  const displayName = page ? page.name : (profile.name ?? profile.username ?? undefined);
  const externalAccountId = page ? page.id : (profile.platformId ?? undefined);
  return {
    provider: 'POSTPROXY',
    postPeerAccountId: profile.id,
    ...(displayName ? { displayName } : {}),
    ...(externalAccountId ? { externalAccountId } : {}),
    ...(page ? { providerPlacementId: page.id } : {})
  };
};

export type TransferableHolderFinder = (
  userId: string,
  platform: SocialConnectionPlatform,
  claim: { id: string; platformUserId?: string }
) => Promise<(SocialConnection & { externalAccountId: string }) | undefined>;

// What a PostProxy refresh, Page choice or transfer decided. The routes turn
// `ok` into the usual connections payload and `error` into its JSON body.
export type PostProxyFlowOutcome =
  | { kind: 'ok'; connectAttemptConsumed?: boolean; trace: SocialConnectionTraceFields }
  | { kind: 'expired'; trace: SocialConnectionTraceFields }
  | { kind: 'error'; status: number; body: Record<string, unknown>; trace: SocialConnectionTraceFields };

const expired = (outcome: SocialConnectionTraceFields['outcome']): PostProxyFlowOutcome =>
  ({ kind: 'expired', trace: { outcome } });

const errorOutcome = (
  status: number,
  body: Record<string, unknown>,
  trace: SocialConnectionTraceFields
): PostProxyFlowOutcome => ({ kind: 'error', status, body: { status: 'error', ...body }, trace });

const connectionFailed = (trace: SocialConnectionTraceFields) => errorOutcome(502, {
  code: 'SOCIAL_CONNECTION_FAILED',
  message: 'Social account linking failed. Please try again later.'
}, { outcome: 'provider_failed', ...trace });

const connectionPending = (trace: SocialConnectionTraceFields) => errorOutcome(409, {
  code: 'SOCIAL_CONNECTION_PENDING',
  retryAfterSeconds: pendingRetryAfterSeconds,
  message: 'The social account is still being set up. Please wait a moment.'
}, { outcome: 'pending', ...trace });

// Where PostProxy keeps an account it refused to connect again: one of the
// member's own sets, or a place PostDee cannot name (another member, or a
// group no PostDee account uses). Without it the answer means another member.
type AlreadyConnectedPlace = { linkedTo: 'OWN_SET'; setNumber: number } | { linkedTo: 'ELSEWHERE' };

const alreadyLinked = (
  platform: SocialConnectionPlatform,
  transferAvailable: boolean,
  trace: SocialConnectionTraceFields,
  place?: AlreadyConnectedPlace
) =>
  errorOutcome(409, {
    code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
    message: 'This social account is already linked to another user.',
    transferAvailable,
    ...(transferAvailable ? { platform } : {}),
    ...(place ?? {})
  }, trace);

export const createPostProxyConnectionFlow = ({
  settings,
  store,
  userStore,
  now,
  findTransferableHolder,
  onAccountLeft,
  groupCreateRetryDelayMs = 250,
  profileLookupTimeoutMs = 5_000
}: {
  settings: PostProxyConnectionSettings;
  store: SocialConnectionStore;
  userStore: UserStore;
  now: () => Date;
  findTransferableHolder: TransferableHolderFinder;
  // A saved PostProxy account left its slot without a disconnect request: a
  // connect saved a different account into the slot, or refresh found its
  // profile gone from the group (confirmed, see confirmProfileGone). Waiting
  // posts bound to it are cancelled there. Best effort: a failure never
  // changes the connect answer.
  onAccountLeft?: (previous: SocialConnection) => Promise<void>;
  groupCreateRetryDelayMs?: number;
  // How long a refresh waits for confirmProfileGone's answer. The app gives a
  // refresh 20 seconds, less than the client's own request timeout.
  profileLookupTimeoutMs?: number;
}) => {
  const { client } = settings;
  const returnBase = settings.publicApiBaseUrl.replace(/\/+$/, '');
  const notifyAccountLeft = async (previous: SocialConnection) => {
    try {
      await onAccountLeft?.(previous);
    } catch {
      // The connection change is committed; posts are cleaned up best effort.
    }
  };

  const requireGroupStore = () => {
    const { listPostProxyGroups, savePostProxyGroup, deletePostProxyGroup } = store;
    if (!listPostProxyGroups || !savePostProxyGroup || !deletePostProxyGroup || !store.recordConnectAttemptReturn) {
      throw new PostPeerConnectUnavailableError();
    }
    return { listPostProxyGroups, savePostProxyGroup, deletePostProxyGroup };
  };

  const isLive = (attempt: SocialConnectAttempt) =>
    Number.isFinite(Date.parse(attempt.expiresAt)) && Date.parse(attempt.expiresAt) > now().getTime();

  // Group creation coalesced per member and set inside this API instance.
  const groupCreations = new Map<string, Promise<string>>();
  // Profile deletes running here, so a connect never repeats one a
  // disconnect owns.
  const profileDeletesInFlight = new Set<string>();

  const deleteProfile = async (profileId: string) => {
    profileDeletesInFlight.add(profileId);
    try {
      await client.deleteProfile(profileId);
    } finally {
      profileDeletesInFlight.delete(profileId);
    }
  };

  // A group this request created but did not keep (its record failed to save,
  // or another instance stored one first). PostProxy bills even an empty
  // group until it is deleted (PostProxy support, 2026-12-01), and no record
  // names this one, so the cleanup sweep never finds it: a failed delete is
  // reported so it can be removed by hand.
  const deleteGroupQuietly = async (groupId: string) => {
    try {
      await client.deleteProfileGroup(groupId);
    } catch (error) {
      reportMonitoringError(error, { operation: 'postproxy.connect.unkeptGroupDelete' });
      console.warn('PostProxy group left behind after a connect', { code: 'SOCIAL_POSTPROXY_UNKEPT_GROUP' });
    }
  };

  const createProfileGroup = async (name: string, idempotencyKey: string) => {
    try {
      return await client.createProfileGroup({ name, idempotencyKey });
    } catch (error) {
      // A concurrent request with the same key may still be running at
      // PostProxy; once it finishes the key replays its group.
      if (!(error instanceof PostProxyApiError) || error.kind !== 'conflict') throw error;
      await new Promise((resolve) => setTimeout(resolve, groupCreateRetryDelayMs));
      return client.createProfileGroup({ name, idempotencyKey });
    }
  };

  const readStoredGroup = async (userId: string, setNumber: number) =>
    (await requireGroupStore().listPostProxyGroups(userId)).find((group) => group.setNumber === setNumber);

  // The set's group id: the stored one, else a new group. `replacedGroupId`
  // names a group PostProxy no longer has; it is never returned.
  const ensureGroup = async (authUser: AuthUser, setNumber: number, replacedGroupId?: string): Promise<string> => {
    const groups = requireGroupStore();
    const stored = await readStoredGroup(authUser.id, setNumber);
    if (stored && stored.groupId !== replacedGroupId) return stored.groupId;

    const key = `${authUser.id}\u0000${setNumber}\u0000${replacedGroupId ?? ''}`;
    const inFlight = groupCreations.get(key);
    if (inFlight) return inFlight;

    const creation = (async () => {
      // The group row has a foreign key to User: persist the identity first.
      await userStore.ensure(authUser);
      const current = await readStoredGroup(authUser.id, setNumber);
      if (current && current.groupId !== replacedGroupId) return current.groupId;
      if (current) {
        await groups.deletePostProxyGroup({ userId: authUser.id, setNumber, groupId: current.groupId });
      }
      const group = await createProfileGroup(
        buildPostProxyGroupName({ userId: authUser.id, setNumber, secret: settings.nameSecret }),
        buildPostProxyGroupIdempotencyKey({
          userId: authUser.id, setNumber, secret: settings.nameSecret,
          ...(replacedGroupId ? { replacedGroupId } : {})
        })
      );
      if (group.id === replacedGroupId) throw new PostPeerConnectProviderError();
      let saved: PostProxyProfileGroupRecord;
      try {
        saved = await groups.savePostProxyGroup({ userId: authUser.id, setNumber, groupId: group.id });
      } catch (error) {
        await deleteGroupQuietly(group.id);
        throw error;
      }
      // Another instance stored its group first: keep that one.
      if (saved.groupId !== group.id) await deleteGroupQuietly(group.id);
      return saved.groupId;
    })();

    groupCreations.set(key, creation);
    try {
      return await creation;
    } finally {
      if (groupCreations.get(key) === creation) groupCreations.delete(key);
    }
  };

  // PostProxy no longer knows the stored group (deleted on its side): drop
  // the record and create a replacement once.
  const replaceGroup = async (authUser: AuthUser, setNumber: number, staleGroupId: string) => {
    await requireGroupStore().deletePostProxyGroup({ userId: authUser.id, setNumber, groupId: staleGroupId });
    return ensureGroup(authUser, setNumber, staleGroupId);
  };

  // A 404 from a call about a group proves nothing alone (it may name a
  // profile, or be transient): only a group PostProxy itself reports
  // missing is treated as gone. Any other answer rethrows.
  const confirmGroupMissing = async (groupId: string) => {
    try {
      await client.getProfileGroup(groupId);
      return false;
    } catch (error) {
      if (isPostProxyNotFound(error)) return true;
      throw error;
    }
  };

  // Logs how many listed profiles were set aside, never which.
  const reportForeignProfiles = (count: number) => {
    if (count > 0) {
      console.warn('PostProxy listed profiles outside the member group', {
        code: 'SOCIAL_POSTPROXY_PROFILE_GROUP_MISMATCH', count
      });
    }
  };

  // The group's profiles as PostProxy lists them, without any profile that
  // names another group (a filter PostProxy ignored must never let a
  // cleanup or a completion touch another member's profile). A profile
  // without a group id is kept: whether PostProxy always sends the field is
  // not confirmed live (audit run-4, config item 8), and dropping those
  // would leave abandoned profiles that block a new connect. How many lack
  // it is logged (a count, never ids) so the rule can be tightened once
  // logs show the field is always present.
  const readGroupProfiles = async (groupId: string) => {
    const listed = await client.listProfiles({ groupId });
    const kept = listed.filter((profile) =>
      profile.profileGroupId === undefined || profile.profileGroupId === groupId);
    reportForeignProfiles(listed.length - kept.length);
    const withoutGroup = kept.filter((profile) => profile.profileGroupId === undefined).length;
    if (withoutGroup > 0) {
      console.info('PostProxy listed profiles without a group id', {
        code: 'SOCIAL_POSTPROXY_PROFILE_GROUP_MISSING', count: withoutGroup
      });
    }
    return kept;
  };

  // Undefined: PostProxy confirms it no longer has the group, so every row in
  // it reads as gone.
  const listGroupProfiles = async (groupId: string): Promise<PostProxyProfile[] | undefined> => {
    try {
      return await readGroupProfiles(groupId);
    } catch (error) {
      if (isPostProxyNotFound(error) && await confirmGroupMissing(groupId)) return undefined;
      throw error;
    }
  };

  // Whether a listed or looked-up profile is still the account the row saved
  // (Facebook rows hold the Page, which profiles do not name).
  const isSavedAccount = (existing: SocialConnection, profile: PostProxyProfile) =>
    profile.platform === postProxySlugOf(existing.platform) &&
    (existing.platform === 'FACEBOOK_REELS' || !existing.externalAccountId || !profile.platformId ||
      profile.platformId === existing.externalAccountId);

  const lookUpProfile = async (profileId: string) => {
    let timer: NodeJS.Timeout | undefined;
    try {
      return await Promise.race([
        client.getProfile(profileId),
        new Promise<never>((_resolve, reject) => {
          timer = setTimeout(
            () => reject(new PostProxyRequestError({ operation: 'getProfile', kind: 'timeout' })), profileLookupTimeoutMs
          );
        })
      ]);
    } finally {
      clearTimeout(timer);
    }
  };

  // Whether a saved profile its group's list left out is really gone. The
  // list alone is not proof (full code check 2026-12-23, S6): treating it as
  // one costs the member the channel and its waiting posts. Only "not found",
  // or an answer naming another group, says so. Anything else keeps the row
  // for the next refresh and logs one line, never an id or a name; an answer
  // about the saved account comes back too, for its sign-in status.
  const confirmProfileGone = async (
    existing: SocialConnection,
    groupId: string
  ): Promise<{ gone: boolean; profile?: PostProxyProfile }> => {
    let found: PostProxyProfile | undefined;
    let reason: string;
    try {
      const profile = await lookUpProfile(existing.postPeerAccountId);
      if (profile.profileGroupId !== undefined && profile.profileGroupId !== groupId) return { gone: true };
      if (isSavedAccount(existing, profile)) found = profile;
      reason = found ? 'still_there' : 'account_changed';
    } catch (error) {
      if (isPostProxyNotFound(error)) return { gone: true };
      reason = error instanceof PostProxyApiError || error instanceof PostProxyRequestError ? error.kind : 'unknown';
    }
    console.warn('PostProxy list left out a saved profile', {
      code: 'SOCIAL_POSTPROXY_PROFILE_NOT_LISTED', platform: existing.platform, reason
    });
    return { gone: false, ...(found ? { profile: found } : {}) };
  };

  const connectInGroup = async ({ authUser, platform, setNumber, returnTarget, instagramLogin, groupId }: {
    authUser: AuthUser;
    platform: AutomaticPlatform;
    setNumber: number;
    returnTarget?: SocialConnectReturnTarget;
    // The member's pick for this Instagram attempt; wins over the default.
    instagramLogin?: PostProxyInstagramLogin;
    groupId: string;
  }) => {
    const slug = postProxyPlatformBySocialPlatform[platform];
    const platformProfiles = (await readGroupProfiles(groupId)).filter((profile) => profile.platform === slug);
    const connections = await store.listConnections({ userId: authUser.id });
    const savedProfileIds = new Set(connections
      .filter((connection) => readConnectionProvider(connection) === 'POSTPROXY')
      .map(({ postPeerAccountId }) => postPeerAccountId));
    const slot = connections.find((connection) =>
      connection.platform === platform && readConnectionSetNumber(connection) === setNumber &&
      readConnectionProvider(connection) === 'POSTPROXY');
    // The set already holds this platform's account: re-authorize it in place.
    const refreshConnection = Boolean(slot && platformProfiles.some(({ id }) => id === slot.postPeerAccountId));
    // A profile no saved connection uses is left from an abandoned attempt.
    // The group holds one profile per platform, so it would block this one.
    const leftovers = platformProfiles.filter(({ id }) => !savedProfileIds.has(id) && !profileDeletesInFlight.has(id));
    for (const leftover of leftovers) await deleteProfile(leftover.id);

    const nonce = randomBytes(32).toString('base64url');
    const nonceHash = sha256(nonce);
    const returnToken = randomBytes(32).toString('base64url');
    const expiresAt = new Date(now().getTime() + connectAttemptLifetimeMs).toISOString();
    await store.beginConnectAttempt({
      userId: authUser.id,
      platform,
      setNumber,
      profileId: groupId,
      nonceHash,
      expiresAt,
      baselineIntegrationIds: [],
      provider: 'POSTPROXY',
      returnTokenHash: sha256(returnToken),
      ...(returnTarget ? { returnTarget } : {})
    });

    const onboarding = platform === 'INSTAGRAM_REELS' ? instagramLogin ?? settings.instagramOnboarding : undefined;
    try {
      const { url } = await client.initializeConnection({
        groupId,
        platform: slug,
        redirectUrl: `${returnBase}${postProxyReturnPath}?attempt=${returnToken}`,
        ...(refreshConnection ? { refreshConnection: true } : {}),
        ...(onboarding ? { onboarding } : {})
      });
      if (!isTrustedSocialConnectUrl(url, platform, postProxyHostnameRoot)) {
        throw new PostPeerConnectProviderError();
      }
      return {
        connectUrl: url,
        nonce,
        expiresAt,
        trace: {
          existingIntegrations: platformProfiles.length,
          removedLeftovers: leftovers.length,
          refreshConnection,
          ...(onboarding ? { onboarding } : {})
        }
      };
    } catch (error) {
      // A failed older request must not cancel a newer concurrent attempt.
      await store.cancelConnectAttempt({ userId: authUser.id, platform, nonceHash });
      throw error;
    }
  };

  const connect = async (input: {
    authUser: AuthUser;
    platform: AutomaticPlatform;
    setNumber: number;
    returnTarget?: SocialConnectReturnTarget;
    instagramLogin?: PostProxyInstagramLogin;
  }) => {
    const groupId = await ensureGroup(input.authUser, input.setNumber);
    try {
      return await connectInGroup({ ...input, groupId });
    } catch (error) {
      // Replace the set's group only when PostProxy confirms it is gone; a
      // group that still exists is never left behind for a new one.
      if (!isPostProxyNotFound(error) || !(await confirmGroupMissing(groupId))) throw error;
      return connectInGroup({ ...input, groupId: await replaceGroup(input.authUser, input.setNumber, groupId) });
    }
  };

  // Reads a live PostProxy attempt of the caller and its group's profiles.
  const readAttemptScope = async (userId: string, nonceHash: string): Promise<
    { attempt: SocialConnectAttempt; profiles: PostProxyProfile[] } | { outcome: PostProxyFlowOutcome }
  > => {
    const attempt = await store.getConnectAttempt({ userId, nonceHash });
    if (!attempt || !isLive(attempt)) return { outcome: expired(attempt ? 'attempt_expired' : 'attempt_not_found') };
    const group = await readStoredGroup(userId, attempt.setNumber ?? defaultSocialAccountSet);
    if (attempt.provider !== 'POSTPROXY' || !group || group.groupId !== attempt.profileId) {
      return { outcome: expired('attempt_profile_changed') };
    }
    return { attempt, profiles: await listGroupProfiles(group.groupId) ?? [] };
  };

  const attemptProfile = (attempt: SocialConnectAttempt, profiles: PostProxyProfile[]) =>
    profiles.find((profile) => profile.platform === postProxySlugOf(attempt.platform));

  // What PostProxy says about the attempt's profile, for the trace only.
  const profileTrace = (profile: PostProxyProfile | undefined): SocialConnectionTraceFields => ({
    providerProfileStatus: profile?.status ?? 'missing',
    ...(profile?.inactiveReason?.trim()
      ? { providerInactiveReason: traceProviderCode(profile.inactiveReason.trim()) } : {})
  });

  // Notes on the attempt which Facebook Page a transfer was offered for, so
  // the transfer moves that Page and no other. Kept in the attempt's
  // provider result (no new column). The public return route only ever
  // writes what the return URL reported, so it can drop this note (the
  // transfer then answers "changed") but never set it.
  const rememberChosenPage = async (attempt: SocialConnectAttempt, pageId: string) => {
    if (!attempt.returnTokenHash || !store.recordConnectAttemptReturn) return;
    await store.recordConnectAttemptReturn({
      returnTokenHash: attempt.returnTokenHash,
      result: { ...(attempt.providerResult ?? { status: 'connected' }), chosenPageId: pageId },
      now: now().toISOString()
    });
  };

  // Saves the attempt's account. An account another member's connection
  // holds answers the transfer offer when the caller's own group proves it.
  // Without `offerTransfer` (a refresh without the nonce) that conflict
  // rethrows instead, and nothing is noted on the attempt.
  const complete = async (
    attempt: SocialConnectAttempt,
    nonceHash: string,
    profile: PostProxyProfile,
    page?: PlacementWithId,
    { offerTransfer = true }: { offerTransfer?: boolean } = {}
  ): Promise<PostProxyFlowOutcome> => {
    // Without the platform account id the one-account-per-member rule cannot
    // apply, so wait until PostProxy reports it (Facebook rows use the Page).
    if (!page && !profile.platformId?.trim()) return connectionPending({});
    const integration = buildIntegration(profile, page);
    const setNumber = attempt.setNumber ?? defaultSocialAccountSet;
    // The account the slot held before, to cancel its waiting posts when a
    // different account replaces it.
    const slotBefore = (await store.listConnections({ userId: attempt.userId })).find((connection) =>
      connection.platform === attempt.platform && readConnectionSetNumber(connection) === setNumber &&
      readConnectionProvider(connection) === 'POSTPROXY');
    let completed: SocialConnection | undefined;
    try {
      completed = await store.completeConnectAttempt({
        userId: attempt.userId,
        platform: attempt.platform,
        profileId: attempt.profileId,
        nonceHash,
        integration,
        now: now().toISOString(),
        setNumber: attempt.setNumber ?? defaultSocialAccountSet
      });
    } catch (error) {
      if (offerTransfer && error instanceof SocialAccountAlreadyLinkedError && integration.externalAccountId &&
          await findTransferableHolder(attempt.userId, attempt.platform, {
            id: profile.id, platformUserId: integration.externalAccountId
          })) {
        // A Facebook transfer moves only the Page offered here.
        if (page) await rememberChosenPage(attempt, page.id);
        return alreadyLinked(attempt.platform, true, { outcome: 'transfer_available' });
      }
      throw error;
    }
    if (!completed) return expired('attempt_consume_failed');
    if (slotBefore && (slotBefore.postPeerAccountId !== completed.postPeerAccountId ||
        (slotBefore.externalAccountId !== undefined && completed.externalAccountId !== undefined &&
          slotBefore.externalAccountId !== completed.externalAccountId))) {
      await notifyAccountLeft(slotBefore);
    }
    return { kind: 'ok', connectAttemptConsumed: true, trace: { outcome: 'completed' } };
  };

  // Facebook: the profile's Pages decide, once PostProxy has finished reading
  // them. While it is still syncing (or has not started) more Pages may
  // arrive, so the app waits instead of auto-picking an incomplete list.
  // Then one Page completes; several ask the member to pick; none is
  // reported. A 'failed' sync is final too: waiting will not change its
  // list, so its only Page still completes.
  const completeFacebook = async (
    attempt: SocialConnectAttempt,
    nonceHash: string,
    profile: PostProxyProfile,
    options?: { offerTransfer?: boolean }
  ): Promise<PostProxyFlowOutcome> => {
    const pages = readPages(await client.listPlacements(profile.id));
    if (profile.placementsSyncStatus === null || profile.placementsSyncStatus === 'syncing') {
      return connectionPending({ pages: pages.length });
    }
    if (pages.length === 1) return complete(attempt, nonceHash, profile, pages[0], options);
    if (pages.length > 1) {
      return errorOutcome(409, {
        code: 'SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED',
        message: 'Choose the Facebook Page to connect.',
        pages: pageChoices(pages)
      }, { outcome: 'page_choice_required', pages: pages.length });
    }
    return errorOutcome(409, {
      code: 'SOCIAL_FACEBOOK_PAGE_MISSING',
      message: 'No Facebook Page was found for this account. Connect an account that manages a Page.'
    }, { outcome: 'page_missing', pages: 0 });
  };

  const failureOutcome = async (
    attempt: SocialConnectAttempt,
    nonceHash: string,
    errorCode: PostProxyConnectErrorCode,
    platformId: string | undefined,
    connections: SocialConnection[]
  ): Promise<PostProxyFlowOutcome> => {
    const trace = { providerError: errorCode };
    if (errorCode === 'user_abandoned') {
      await store.cancelConnectAttempt({ userId: attempt.userId, platform: attempt.platform, nonceHash });
      return { kind: 'ok', connectAttemptConsumed: false, trace: { outcome: 'cancelled', ...trace } };
    }
    if (errorCode === 'account_is_already_connected') {
      // Only the return URL says so, and anyone holding it can edit it, so no
      // transfer is offered here: that would let a forged platform_id remove
      // another member's connection. A transfer needs the account in the
      // caller's own group (see complete()).
      // PostProxy keeps one account in one group, so the account may sit in
      // another of the caller's own sets. The reported id is matched only
      // against the caller's own accounts and only picks the wording.
      const ownSet = platformId ? connections.find((connection) =>
        connection.platform === attempt.platform && readConnectionProvider(connection) === 'POSTPROXY' &&
        connection.externalAccountId === platformId) : undefined;
      return alreadyLinked(attempt.platform, false, { outcome: 'already_linked', ...trace },
        ownSet ? { linkedTo: 'OWN_SET', setNumber: readConnectionSetNumber(ownSet) } : { linkedTo: 'ELSEWHERE' });
    }
    return connectionFailed(trace);
  };

  // Decides a live attempt from its group's profiles. `continue` means
  // nothing new yet (today's "no new integration").
  const decideAttempt = async (
    attempt: SocialConnectAttempt,
    nonceHash: string,
    profiles: PostProxyProfile[],
    connections: SocialConnection[]
  ): Promise<PostProxyFlowOutcome | 'continue'> => {
    const profile = attemptProfile(attempt, profiles);
    const result = attempt.providerResult;
    // Re-authorizing the account the set already holds changes nothing on
    // our side, so a reported failure is the better answer there.
    const alreadySaved = Boolean(profile && connections.some((connection) =>
      readConnectionProvider(connection) === 'POSTPROXY' && connection.postPeerAccountId === profile.id));
    if (profile?.status === 'active' && !(alreadySaved && result?.status === 'failed')) {
      return attempt.platform === 'FACEBOOK_REELS'
        ? completeFacebook(attempt, nonceHash, profile)
        : complete(attempt, nonceHash, profile);
    }
    if (result?.status === 'failed') {
      return failureOutcome(attempt, nonceHash, result.errorCode, result.platformId, connections);
    }
    if (result?.status === 'connected') {
      // An inactive profile with a reason (for example an Instagram account
      // its group cannot take) will not become usable by waiting.
      if (profile && profile.status === 'inactive' && profile.inactiveReason) return connectionFailed(profileTrace(profile));
      return connectionPending(profileTrace(profile));
    }
    return 'continue';
  };

  // A refresh without the nonce: the app lost it (for example Android
  // stopped PostDee while the member signed in at the platform). The
  // caller's own live PostProxy attempts into their sets' current groups
  // complete only on a clean success: the attempt's profile is active, it is
  // not an account the member already saved (a re-authorization waits for
  // its nonce), and the account saves without a conflict. Anything else
  // (waiting, a Facebook Page choice, an account another member holds, a
  // failure) leaves the attempt untouched for its nonce, and the refresh
  // answers as before. Returns the slots completed.
  const completeLostAttempts = async (
    userId: string,
    groups: PostProxyProfileGroupRecord[],
    profilesByGroup: Map<string, PostProxyProfile[]>,
    connections: SocialConnection[]
  ): Promise<Array<{ platform: SocialConnectionPlatform; setNumber: number }>> => {
    if (!store.listLiveConnectAttempts) return [];
    const attempts = await store.listLiveConnectAttempts({ userId, now: now().toISOString() });
    const completed: Array<{ platform: SocialConnectionPlatform; setNumber: number }> = [];
    for (const attempt of attempts) {
      const setNumber = attempt.setNumber ?? defaultSocialAccountSet;
      if (attempt.userId !== userId || attempt.provider !== 'POSTPROXY' || !isLive(attempt) ||
          !groups.some((group) => group.setNumber === setNumber && group.groupId === attempt.profileId)) {
        continue;
      }
      const profile = attemptProfile(attempt, profilesByGroup.get(attempt.profileId) ?? []);
      if (profile?.status !== 'active' || connections.some((connection) =>
        readConnectionProvider(connection) === 'POSTPROXY' && connection.postPeerAccountId === profile.id)) {
        continue;
      }
      try {
        const outcome = attempt.platform === 'FACEBOOK_REELS'
          ? await completeFacebook(attempt, attempt.nonceHash, profile, { offerTransfer: false })
          : await complete(attempt, attempt.nonceHash, profile, undefined, { offerTransfer: false });
        if (outcome.kind === 'ok' && outcome.connectAttemptConsumed) completed.push({ platform: attempt.platform, setNumber });
      } catch (error) {
        // The attempt stays for its nonce. Another member's account is the
        // nonce's to answer (a transfer offer), so it is not reported.
        if (!(error instanceof SocialAccountAlreadyLinkedError)) {
          reportMonitoringError(error, { operation: 'postproxy.refresh.lostAttempt' });
        }
      }
    }
    return completed;
  };

  // Keeps a row's provider-side disconnect in step with the profile the
  // group lists, without a push (postProxyProfileWebhooks.ts sends that): an
  // active profile clears it, one that is not active sets it, so a missed
  // webhook still shows "reconnect needed". Best effort: the refresh answer
  // never depends on it.
  const syncProviderDisconnected = async (userId: string, existing: SocialConnection, profile: PostProxyProfile) => {
    const flagged = Boolean(existing.providerDisconnectedAt);
    if (!existing.id || !store.setProviderDisconnected || flagged === (profile.status !== 'active')) return;
    try {
      await store.setProviderDisconnected({
        userId,
        connectionId: existing.id,
        postPeerAccountId: existing.postPeerAccountId,
        disconnectedAt: flagged ? null : now().toISOString()
      });
    } catch (error) {
      reportMonitoringError(error, { operation: 'postproxy.refresh.providerDisconnected' });
    }
  };

  // Ordinary refresh upkeep: a PostProxy row whose profile left its group is
  // removed (a profile only missing from the list is asked for first; a group
  // without an entry in `profilesByGroup` is confirmed gone); a renamed
  // account updates its display name; a profile that is not active marks the
  // row disconnected (and an active one clears that). PostPeer rows stay
  // untouched (they read as "reconnect needed"). `skip` holds the slots this
  // refresh just completed.
  const reconcile = async (
    userId: string,
    connections: SocialConnection[],
    groups: PostProxyProfileGroupRecord[],
    profilesByGroup: Map<string, PostProxyProfile[]>,
    skip: Array<{ platform: SocialConnectionPlatform; setNumber: number }> = []
  ) => {
    const rows = connections.filter((existing) => readConnectionProvider(existing) === 'POSTPROXY' &&
      !skip.some((slot) => slot.platform === existing.platform && slot.setNumber === readConnectionSetNumber(existing)));
    // Looked up together, so a slow PostProxy holds the refresh for one
    // timeout, not one per missing channel.
    const checked = await Promise.all(rows.map(async (existing): Promise<{
      existing: SocialConnection; gone: boolean; profile?: PostProxyProfile;
    }> => {
      const group = groups.find((candidate) => candidate.setNumber === readConnectionSetNumber(existing));
      const profiles = group && profilesByGroup.get(group.groupId);
      // No group: the row cannot post, and there is no list to doubt.
      if (!group || !profiles) return { existing, gone: true };
      const listed = profiles.find((candidate) => candidate.id === existing.postPeerAccountId);
      if (!listed) return { existing, ...await confirmProfileGone(existing, group.groupId) };
      // A listed profile that is now another account is not the saved one.
      return isSavedAccount(existing, listed) ? { existing, gone: false, profile: listed } : { existing, gone: true };
    }));
    for (const { existing, gone, profile } of checked) {
      const expected = {
        userId,
        platform: existing.platform,
        expectedPostPeerAccountId: existing.postPeerAccountId,
        expectedExternalAccountId: existing.externalAccountId
      };
      if (gone) {
        await store.reconcileExistingConnection(expected);
        await notifyAccountLeft(existing);
        continue;
      }
      if (!profile) continue;
      await syncProviderDisconnected(userId, existing, profile);
      // Facebook keeps the Page name; profiles carry the account name.
      const displayName = existing.platform === 'FACEBOOK_REELS'
        ? existing.displayName
        : (profile.name ?? profile.username ?? undefined);
      if (!displayName || displayName === existing.displayName) continue;
      await store.reconcileExistingConnection({
        ...expected,
        integration: {
          provider: 'POSTPROXY',
          postPeerAccountId: existing.postPeerAccountId,
          displayName,
          ...(existing.externalAccountId ? { externalAccountId: existing.externalAccountId } : {}),
          ...(existing.providerPlacementId ? { providerPlacementId: existing.providerPlacementId } : {})
        }
      });
    }
  };

  const refresh = async ({ userId, nonceHash }: { userId: string; nonceHash?: string }): Promise<PostProxyFlowOutcome> => {
    const { listPostProxyGroups } = requireGroupStore();
    let attempt: SocialConnectAttempt | undefined;
    if (nonceHash !== undefined) {
      attempt = await store.getConnectAttempt({ userId, nonceHash });
      if (!attempt || !isLive(attempt)) return expired(attempt ? 'attempt_expired' : 'attempt_not_found');
    }
    const groups = await listPostProxyGroups(userId);
    if (attempt && (attempt.provider !== 'POSTPROXY' || !groups.some((group) =>
      group.setNumber === (attempt!.setNumber ?? defaultSocialAccountSet) && group.groupId === attempt!.profileId))) {
      return expired('attempt_profile_changed');
    }
    // Capture known identities before asking PostProxy, like PostPeer refresh.
    const connections = await store.listConnections({ userId });
    const profilesByGroup = new Map<string, PostProxyProfile[]>();
    for (const group of groups) {
      const profiles = await listGroupProfiles(group.groupId);
      if (profiles) profilesByGroup.set(group.groupId, profiles);
    }

    let consumed = false;
    let trace: SocialConnectionTraceFields = { outcome: attempt ? 'no_new_integration' : 'reconciled' };
    let completedSlots: Array<{ platform: SocialConnectionPlatform; setNumber: number }> = [];
    if (nonceHash === undefined) {
      completedSlots = await completeLostAttempts(userId, groups, profilesByGroup, connections);
      if (completedSlots[0]) {
        trace = {
          platform: completedSlots[0].platform,
          completedWithoutNonce: completedSlots.length,
          outcome: 'completed_without_nonce'
        };
      }
    }
    if (attempt && nonceHash) {
      const attemptProfiles = profilesByGroup.get(attempt.profileId) ?? [];
      const decision = await decideAttempt(attempt, nonceHash, attemptProfiles, connections);
      if (decision === 'continue') {
        // Nothing usable yet: say what PostProxy holds for the platform, if
        // anything (for example a profile that is not active).
        const profile = attemptProfile(attempt, attemptProfiles);
        if (profile) trace = { ...trace, ...profileTrace(profile) };
      } else {
        if (decision.kind !== 'ok') return decision;
        consumed = decision.connectAttemptConsumed === true;
        trace = decision.trace;
        // A cancelled attempt still reconciles below.
        if (consumed) completedSlots = [{ platform: attempt.platform, setNumber: attempt.setNumber ?? defaultSocialAccountSet }];
      }
    }
    await reconcile(userId, connections, groups, profilesByGroup, completedSlots);
    return { kind: 'ok', ...(nonceHash === undefined ? {} : { connectAttemptConsumed: consumed }), trace };
  };

  // POST /social-connections/FACEBOOK/page: completes a Facebook attempt with
  // the Page the member picked from the profile's Pages.
  const choosePage = async ({ userId, nonceHash, pageId }: {
    userId: string; nonceHash: string; pageId: string;
  }): Promise<PostProxyFlowOutcome> => {
    requireGroupStore();
    const scope = await readAttemptScope(userId, nonceHash);
    if ('outcome' in scope) return scope.outcome;
    const { attempt, profiles } = scope;
    if (attempt.platform !== 'FACEBOOK_REELS') {
      return errorOutcome(400, {
        code: 'SOCIAL_CONNECTION_ATTEMPT_INVALID',
        message: 'A valid connection attempt nonce is required.'
      }, { outcome: 'invalid_nonce' });
    }
    const profile = attemptProfile(attempt, profiles);
    if (!profile || profile.status !== 'active') return expired('attempt_profile_changed');
    const page = readPages(await client.listPlacements(profile.id)).find(({ id }) => id === pageId);
    if (!page) {
      return errorOutcome(400, {
        code: 'SOCIAL_FACEBOOK_PAGE_INVALID',
        message: 'Choose one of the Facebook Pages offered for this account.'
      }, { outcome: 'page_invalid' });
    }
    return complete(attempt, nonceHash, profile, page);
  };

  // The account a transfer would move: the attempt group's active profile
  // (Facebook: the Page the transfer was offered for, while the profile
  // still has it). Undefined: changed.
  const readTransferCandidate = async (attempt: SocialConnectAttempt, profiles: PostProxyProfile[]) => {
    const profile = attemptProfile(attempt, profiles);
    if (!profile || profile.status !== 'active') return undefined;
    if (attempt.platform !== 'FACEBOOK_REELS') {
      return profile.platformId?.trim() ? { profile, integration: buildIntegration(profile) } : undefined;
    }
    const chosenPageId = attempt.providerResult?.chosenPageId;
    if (!chosenPageId) return undefined;
    const page = readPages(await client.listPlacements(profile.id)).find(({ id }) => id === chosenPageId);
    return page ? { profile, integration: buildIntegration(profile, page) } : undefined;
  };

  // Deletes a previous holder's PostProxy profile after a transfer.
  const deleteHolderProfile = (previous: SocialConnection) => deleteProfile(previous.postPeerAccountId);

  return {
    connect,
    refresh,
    choosePage,
    readAttemptScope,
    readTransferCandidate,
    deleteProfile,
    deleteHolderProfile,
    // Only for the public return route: annotate the attempt, never decide.
    recordReturn: async ({ token, result }: { token?: string; result?: SocialConnectProviderResult }) => {
      if (!token || !store.recordConnectAttemptReturn) return undefined;
      return store.recordConnectAttemptReturn({
        returnTokenHash: sha256(token),
        ...(result ? { result } : {}),
        now: now().toISOString()
      });
    }
  };
};

export type PostProxyConnectionFlow = ReturnType<typeof createPostProxyConnectionFlow>;

// The page the browser sees when there is no app to return to (iOS, or a
// browser without the Android return target). Never names a provider.
export const renderPostProxyReturnPage = (nonce: string): string => `<!doctype html>
<html lang="th">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>PostDee</title>
<style nonce="${nonce}">
body { margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
  background: #f6f8f7; color: #101812; font: 16px/1.6 system-ui, -apple-system, "Segoe UI", "Noto Sans Thai", sans-serif; }
@media (prefers-color-scheme: dark) { body { background: #0e1411; color: #f5f5f5; } }
main { max-width: 420px; padding: 24px; text-align: center; }
h1 { font-size: 1.3rem; margin: 0 0 12px; }
p { margin: 0 0 8px; }
</style>
</head>
<body>
<main>
<h1>ขั้นตอนเชื่อมบัญชีเสร็จแล้ว</h1>
<p>กลับไปที่แอป PostDee ได้เลย</p>
<h1 lang="en">Account step finished</h1>
<p lang="en">You can return to the PostDee app now.</p>
</main>
</body>
</html>
`;
