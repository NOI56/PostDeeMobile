import type { RequestHandler, Router } from 'express';

import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import { buildTikTokConnectionRevision } from '../posts/tikTokDirectSettings.js';
import { PostProxyApiError, type PostProxyClient, type PostProxyProfile } from '../postProxy/postProxyClient.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import type { MemberPostingProvider } from './memberPostingProvider.js';
import type { PostPeerConnectClient } from './postPeerConnectClient.js';
import { connectionKey, type SocialProviderRules } from './socialConnectionProviders.js';
import { listSocialConnectionPlatforms, readClientListsThreads, readClientReminderPlatforms } from './socialPlatformListing.js';
import {
  isAutomaticPlatform,
  isReminderPlatform,
  reminderKindByPlatform,
  type AutomaticPlatform,
  type ReminderAccountKind
} from '../reminders/reminderChannels.js';
import {
  isConnectionShownOn,
  isReminderConnection,
  isSocialAccountSetLocked,
  listSocialAccountSetNumbers,
  primarySocialAccountSet,
  rankSocialAccountSets,
  readConnectionProvider,
  readConnectionSetNumber,
  type PostProxyProfileGroupRecord,
  type SocialConnection,
  type SocialConnectionStore
} from './socialConnectionStore.js';

export type PublishingReadiness = {
  platform: SocialConnection['platform'];
  connectionId?: string;
  connectionRevision?: string;
  state: 'ready' | 'connected' | 'reconnect_required' | 'permission_missing' | 'not_connected' | 'unavailable';
  reasonCode?: 'NOT_CONNECTED' | 'PROVIDER_PROFILE_MISSING' | 'PROVIDER_INTEGRATION_MISSING' | 'PROVIDER_RECONNECT_REQUIRED' | 'PUBLISH_PERMISSION_MISSING' | 'PUBLISH_CAPABILITY_UNCONFIRMED';
  // Reminder platforms, listed only for an app that names them: `ready` when
  // a reminder channel is saved (nothing posts to it), with the platform's
  // account kind either way. Absent means an automatic platform.
  deliveryMode?: 'REMINDER';
  accountKind?: ReminderAccountKind;
};

// Readiness of one account set's platforms (THREADS and the reminder
// platforms only for an app that names them, socialPlatformListing.ts).
export type AccountSetPublishingReadiness = {
  setNumber: number;
  locked: boolean;
  connections: PublishingReadiness[];
};

const revision = (owner: string, connection: SocialConnection | undefined) => connection
  ? buildTikTokConnectionRevision({ userId: owner, target: buildPlatformTarget(connection) }) : undefined;

const postProxySlugByPlatform: Record<AutomaticPlatform, string> = {
  TIKTOK: 'tiktok',
  YOUTUBE_SHORTS: 'youtube',
  INSTAGRAM_REELS: 'instagram',
  FACEBOOK_REELS: 'facebook',
  THREADS: 'threads'
};

// PostProxy readiness of one saved connection from its set group's profiles.
// Legacy PostPeer rows need a reconnect: PostProxy cannot post with them.
const readPostProxyState = (
  connection: SocialConnection,
  groups: PostProxyProfileGroupRecord[],
  profilesByGroup: Map<string, PostProxyProfile[]>
): Pick<PublishingReadiness, 'state' | 'reasonCode'> => {
  if (readConnectionProvider(connection) !== 'POSTPROXY') {
    return { state: 'reconnect_required', reasonCode: 'PROVIDER_RECONNECT_REQUIRED' };
  }
  const group = groups.find(({ setNumber }) => setNumber === readConnectionSetNumber(connection));
  if (!group) return { state: 'reconnect_required', reasonCode: 'PROVIDER_PROFILE_MISSING' };
  const slug = isAutomaticPlatform(connection.platform) ? postProxySlugByPlatform[connection.platform] : undefined;
  const profile = (profilesByGroup.get(group.groupId) ?? []).find((candidate) =>
    candidate.id === connection.postPeerAccountId &&
    candidate.platform === slug &&
    // Facebook rows hold the Page id, not the profile's platform id.
    (connection.platform === 'FACEBOOK_REELS' || !connection.externalAccountId || !candidate.platformId ||
      candidate.platformId === connection.externalAccountId));
  if (!profile) return { state: 'reconnect_required', reasonCode: 'PROVIDER_INTEGRATION_MISSING' };
  if (profile.status !== 'active') return { state: 'reconnect_required', reasonCode: 'PROVIDER_RECONNECT_REQUIRED' };
  return { state: 'ready' };
};

// A Facebook row is ready only while its saved Page is still one of the
// profile's Pages (placements). A Page seen there is remembered for a short
// while so readiness reads do not ask PostProxy for the Pages every time; a
// missing Page is never remembered, so a reconnect shows at once.
export const facebookPageSeenTtlMs = 10 * 60_000;
const facebookPageSeenMaxEntries = 5000;

const savedFacebookPageId = (connection: SocialConnection) =>
  connection.providerPlacementId ?? connection.externalAccountId;

const facebookPageKey = (profileId: string, pageId: string) => JSON.stringify([profileId, pageId]);

const createFacebookPageCheck = (now: () => Date) => {
  const seen = new Map<string, number>();
  const remember = (key: string) => {
    seen.delete(key);
    if (seen.size >= facebookPageSeenMaxEntries) {
      const oldest = seen.keys().next().value;
      if (oldest !== undefined) seen.delete(oldest);
    }
    seen.set(key, now().getTime() + facebookPageSeenTtlMs);
  };
  // Keys (facebookPageKey) of saved Pages the profile no longer has.
  // One Page list per profile per read. Pages still being read by PostProxy,
  // or a list it cannot give, keep the row as it was (posting checks the
  // Page itself); a profile PostProxy no longer has loses its Page.
  return async (client: PostProxyClient, checks: Array<{ profile: PostProxyProfile; pageId: string }>) => {
    const missing = new Set<string>();
    const pagesByProfile = new Map<string, Promise<Set<string> | undefined>>();
    for (const { profile, pageId } of checks) {
      const key = facebookPageKey(profile.id, pageId);
      if ((seen.get(key) ?? 0) > now().getTime()) continue;
      seen.delete(key);
      if (profile.placementsSyncStatus === null || profile.placementsSyncStatus === 'syncing') continue;
      let pages = pagesByProfile.get(profile.id);
      if (!pages) {
        pages = client.listPlacements(profile.id).then(
          (placements) => new Set(placements.flatMap(({ id }) => (id ? [id] : []))),
          (error: unknown) => (error instanceof PostProxyApiError && error.kind === 'not_found' ? new Set<string>() : undefined)
        );
        pagesByProfile.set(profile.id, pages);
      }
      const found = await pages;
      if (!found) continue;
      if (found.has(pageId)) remember(key);
      else missing.add(key);
    }
    return missing;
  };
};

export const registerPublishingReadinessRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  { store, client, postProxyClient: configuredPostProxyClient, providerRules, assertOwnerActive, runWithOwnerLifetime,
    now = () => new Date(), multiAccountEnabled = false, readAccountLimit, readMemberProvider }: {
    store: SocialConnectionStore;
    client: PostPeerConnectClient;
    /** SOCIAL_PUBLISHER=postproxy: readiness comes from PostProxy profiles. */
    postProxyClient?: PostProxyClient;
    /**
     * With postProxyClient and TIKTOK_PUBLISHER=direct: TikTok rows are ready
     * only as direct TikTok rows with stored tokens (no PostProxy lookup).
     */
    providerRules?: SocialProviderRules;
    assertOwnerActive: (userId: string) => Promise<void>;
    runWithOwnerLifetime: RunWithActiveOwner;
    now?: () => Date;
    /** Account sets (SOCIAL_MULTI_ACCOUNT_ENABLED); missing means off. */
    multiAccountEnabled?: boolean;
    /** Number of account sets the member's plan allows; missing means 1. */
    readAccountLimit?: (authUser: AuthUser) => Promise<number>;
    /**
     * SOCIAL_FREE_PLAN_PUBLISHER=postpeer (with postProxyClient): readiness
     * comes from the member's provider (memberPostingProvider.ts): PostPeer
     * integrations for a member on PostPeer, PostProxy profiles otherwise.
     * Missing means postProxyClient decides for everyone.
     */
    readMemberProvider?: (authUser: AuthUser) => Promise<MemberPostingProvider>;
  }
) => {
  const checkFacebookPages = createFacebookPageCheck(now);
  router.get('/social-connections/publishing-readiness', authMiddleware, async (request, response) => {
    response.setHeader('Cache-Control', 'private, no-store');
    const user = readAuthUser(response.locals);
    if (!user) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    const sendError = (error: unknown) => {
      if (error instanceof ManagedUploadServiceError) {
        response.status(error.statusCode).json({ status: 'error', code: error.code, message: error.message });
        return;
      }
      response.status(503).json({ status: 'error', code: 'PUBLISHING_READINESS_UNAVAILABLE', message: 'Connected channel publishing access could not be checked. Please try again.' });
    };
    try {
      const result = await runWithOwnerLifetime(user.id, async () => {
        try {
          await assertOwnerActive(user.id);
          const postProxyClient = configuredPostProxyClient &&
            (!readMemberProvider || (await readMemberProvider(user)) === 'POSTPROXY')
            ? configuredPostProxyClient : undefined;
          if (!postProxyClient && client.publishingReadinessConfigured === false) throw new Error('Provider unavailable');
          if (postProxyClient && !store.listPostProxyGroups) throw new Error('Provider unavailable');
          const profileId = postProxyClient ? undefined : await store.getProfileId(user.id);
          const groups = postProxyClient ? await store.listPostProxyGroups!(user.id) : [];
          const connections = await store.listConnections({ userId: user.id });
          const sets = await store.listAccountSets(user.id);
          // This endpoint never creates, discovers, synchronizes, or repairs a
          // provider profile. It only reads integrations in the stored owner
          // scope. Reminder channels are never a provider's: alone, they need
          // no read.
          const integrations = !postProxyClient && profileId &&
            connections.some((connection) => !isReminderConnection(connection))
            ? await client.listIntegrations({ profileId, publishingReadiness: true }) : [];
          // PostProxy: one profile list per group that holds a PostProxy row.
          const profilesByGroup = new Map<string, PostProxyProfile[]>();
          for (const group of groups) {
            if (!connections.some((connection) => readConnectionProvider(connection) === 'POSTPROXY' &&
                readConnectionSetNumber(connection) === group.setNumber)) continue;
            try {
              profilesByGroup.set(group.groupId, await postProxyClient!.listProfiles({ groupId: group.groupId }));
            } catch (error) {
              // A group PostProxy no longer has: its accounts need a reconnect.
              if (!(error instanceof PostProxyApiError) || error.kind !== 'not_found') throw error;
              profilesByGroup.set(group.groupId, []);
            }
          }
          const currentProfileId = postProxyClient ? undefined : await store.getProfileId(user.id);
          const currentGroups = postProxyClient ? await store.listPostProxyGroups!(user.id) : [];
          const currentConnections = await store.listConnections({ userId: user.id });
          await assertOwnerActive(user.id);
          if (profileId !== currentProfileId || connections.length !== currentConnections.length ||
            groups.length !== currentGroups.length ||
            groups.some((group, index) => group.groupId !== currentGroups[index]?.groupId) ||
            connections.some((connection, index) =>
              connection.id !== currentConnections[index]?.id || revision(user.id, connection) !== revision(user.id, currentConnections[index])
            )) {
            return { changed: true as const };
          }
          // Direct TikTok rows the provider rules accept (postproxy mode only).
          const directTikTok = postProxyClient && providerRules?.tikTokDirect ? new Set<string>() : undefined;
          if (directTikTok) {
            for (const connection of connections) {
              if (connection.platform === 'TIKTOK' && await providerRules!.isActive(connection)) directTikTok.add(connectionKey(connection));
            }
          }
          // Facebook rows whose profile reads as ready: is the saved Page
          // still one of the profile's Pages?
          const facebookChecks = postProxyClient ? connections.flatMap((connection) => {
            const pageId = savedFacebookPageId(connection);
            if (connection.platform !== 'FACEBOOK_REELS' || !pageId ||
                readPostProxyState(connection, groups, profilesByGroup).state !== 'ready') return [];
            const group = groups.find(({ setNumber }) => setNumber === readConnectionSetNumber(connection));
            const profile = (profilesByGroup.get(group?.groupId ?? '') ?? [])
              .find((candidate) => candidate.id === connection.postPeerAccountId);
            return profile ? [{ profile, pageId }] : [];
          }) : [];
          const missingPages = facebookChecks.length > 0
            ? await checkFacebookPages(postProxyClient!, facebookChecks) : new Set<string>();
          // Older apps never get more entries than they know: the original
          // platforms, plus THREADS and the reminder platforms only when named.
          const listedPlatforms = listSocialConnectionPlatforms({
            clientListsThreads: readClientListsThreads(request),
            clientReminderPlatforms: readClientReminderPlatforms(request),
            postProxy: Boolean(postProxyClient), connections
          });
          const readinessOf = (setNumber: number): PublishingReadiness[] => listedPlatforms.map((platform) => {
            const connection = connections.find((candidate) =>
              candidate.platform === platform && readConnectionSetNumber(candidate) === setNumber);
            // A reminder platform is always ready once its channel is saved.
            const reminder = isReminderPlatform(platform)
              ? { deliveryMode: 'REMINDER' as const, accountKind: reminderKindByPlatform[platform] }
              : {};
            if (!connection || !isConnectionShownOn(platform, connection)) {
              return { platform, state: 'not_connected', reasonCode: 'NOT_CONNECTED', ...reminder };
            }
            const identity = { platform, ...(connection.id ? { connectionId: connection.id } : {}), connectionRevision: revision(user.id, connection) };
            if (isReminderConnection(connection)) return { ...identity, state: 'ready', ...reminder };
            if (directTikTok && platform === 'TIKTOK') {
              return directTikTok.has(connectionKey(connection))
                ? { ...identity, state: 'ready' }
                : { ...identity, state: 'reconnect_required', reasonCode: 'PROVIDER_RECONNECT_REQUIRED' };
            }
            if (postProxyClient) {
              const pageId = platform === 'FACEBOOK_REELS' ? savedFacebookPageId(connection) : undefined;
              if (pageId && missingPages.has(facebookPageKey(connection.postPeerAccountId, pageId))) {
                return { ...identity, state: 'reconnect_required', reasonCode: 'PROVIDER_INTEGRATION_MISSING' };
              }
              return { ...identity, ...readPostProxyState(connection, groups, profilesByGroup) };
            }
            // PostPeer mode (a rollback): PostPeer cannot post with a row
            // saved through PostProxy, and its id is never matched there.
            if (readConnectionProvider(connection) === 'POSTPROXY') {
              return { ...identity, state: 'reconnect_required', reasonCode: 'PROVIDER_RECONNECT_REQUIRED' };
            }
            if (!profileId) return { ...identity, state: 'reconnect_required', reasonCode: 'PROVIDER_PROFILE_MISSING' };
            const matches = integrations.filter((integration) => integration.id === connection.postPeerAccountId && integration.platform === platform &&
              (!connection.externalAccountId || !integration.platformUserId || connection.externalAccountId === integration.platformUserId));
            if (matches.length !== 1) return { ...identity, state: 'reconnect_required', reasonCode: 'PROVIDER_INTEGRATION_MISSING' };
            const integration = matches[0]!;
            if (integration.reconnectRequired === true) return { ...identity, state: 'reconnect_required', reasonCode: 'PROVIDER_RECONNECT_REQUIRED' };
            if (integration.canPublish === false) return { ...identity, state: 'permission_missing', reasonCode: 'PUBLISH_PERMISSION_MISSING' };
            if (integration.canPublish === true) return { ...identity, state: 'ready' };
            return { ...identity, state: 'connected', reasonCode: 'PUBLISH_CAPABILITY_UNCONFIRMED' };
          });
          const accountSetLimit = multiAccountEnabled && readAccountLimit ? Math.max(1, await readAccountLimit(user)) : 1;
          const ranked = rankSocialAccountSets(sets, connections, accountSetLimit);
          // The same sets as GET /social-connections: the sets the member can
          // use plus sets that still hold an account.
          const accountSets: AccountSetPublishingReadiness[] = listSocialAccountSetNumbers({
            ranked, connections, accountSetLimit, multiAccountEnabled: multiAccountEnabled === true
          }).map((setNumber) => ({
              setNumber,
              locked: isSocialAccountSetLocked(ranked, setNumber, accountSetLimit),
              connections: readinessOf(setNumber)
            }));
          return { value: {
            status: 'ok',
            checkedAt: now().toISOString(),
            connections: readinessOf(primarySocialAccountSet(ranked)),
            accountSets
          } };
        } catch (error) {
          // Read-only errors complete normally inside the owner lifetime so
          // they never retain the durable blocker used for ambiguous writes.
          return { error };
        }
      });
      if ('error' in result) sendError(result.error);
      else if ('changed' in result) response.status(409).json({ status: 'error', code: 'SOCIAL_CONNECTIONS_CHANGED', message: 'Connected accounts changed. Review the channel settings again.' });
      else response.json(result.value);
    } catch (error) { sendError(error); }
  });
};
