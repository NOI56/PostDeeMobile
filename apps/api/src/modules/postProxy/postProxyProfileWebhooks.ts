import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { NotifySocialConnectionDisconnected } from '../notifications/socialConnectionDisconnectedNotifier.js';
import {
  readConnectionSetNumber,
  type SocialConnection,
  type SocialConnectionStore
} from '../socialConnections/socialConnectionStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { PostProxyApiError, type PostProxyClient, type PostProxyProfileStatus } from './postProxyClient.js';
import { postProxyPlatformByPlatform } from './postProxyPostMapping.js';
import type { PostProxyWebhookEvent, PostProxyWebhookHandlers } from './postProxyWebhookRoutes.js';

/**
 * PostProxy profile webhooks: `profile.disconnected` and `profile.connected`.
 *
 * - Only `origin: 'automated'` counts: PostProxy deactivated the profile after
 *   the platform rejected its credentials. `origin: 'user'` covers every
 *   removal made from the dashboard or the API, which includes every delete
 *   PostDee makes itself (member disconnect, transfer, group cleanup,
 *   account deletion), and is never alerted. A missing origin does nothing.
 * - Staging and Production share one PostProxy account, so each receives
 *   the other's profile events: a profile this database does not hold is
 *   acknowledged quietly.
 * - The payload's `status` is not trusted (the documentation disagrees with
 *   itself); the profile is read back live first. A profile that reads
 *   active again needs no alert.
 * - The member is told once: the stored date is a compare-and-set, so a
 *   repeated delivery or a second API instance sends nothing. A reconnect,
 *   `profile.connected`, or a refresh that reads the profile active clears it.
 * - Writes run inside the owner's lifetime: an owner being deleted is
 *   acknowledged; any other failure throws, so PostProxy delivers again.
 *
 * Nothing from the payload is logged (postProxyWebhookRoutes.ts logs only the
 * event type and delivery id).
 */

type ProfileWebhookStore = Pick<SocialConnectionStore,
  'listAccountSets' | 'findPostProxyConnectionByProfileId' | 'setProviderDisconnected'>;

const readRecord = (value: unknown): Record<string, unknown> | undefined =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : undefined;

const readString = (value: unknown): string | undefined =>
  typeof value === 'string' && value.trim() ? value.trim() : undefined;

const isOwnerUnavailableError = (error: unknown) =>
  error instanceof UploadSessionConflictError ||
  (error instanceof ManagedUploadServiceError && error.code === 'ACCOUNT_DELETION_IN_PROGRESS');

export const createPostProxyProfileWebhookHandlers = ({
  client,
  socialConnectionStore: store,
  notify,
  assertOwnerActive,
  runWithOwnerLifetime,
  now = () => new Date()
}: {
  client: Pick<PostProxyClient, 'getProfile'>;
  socialConnectionStore: ProfileWebhookStore;
  notify: NotifySocialConnectionDisconnected;
  assertOwnerActive: (ownerId: string) => Promise<void>;
  runWithOwnerLifetime: RunWithActiveOwner;
  now?: () => Date;
}): PostProxyWebhookHandlers => {
  // The saved POSTPROXY connection a profile event names, when this
  // environment holds it and the event's platform (if any) agrees.
  const findEventConnection = async (event: PostProxyWebhookEvent) => {
    const object = readRecord(event.data.object);
    const profileId = readString(object?.id);
    if (!object || !profileId || !store.findPostProxyConnectionByProfileId || !store.setProviderDisconnected) {
      return undefined;
    }
    const connection = await store.findPostProxyConnectionByProfileId(profileId);
    if (!connection?.id || connection.postPeerAccountId !== profileId) return undefined;
    const platform = readString(object.platform);
    if (platform && platform !== postProxyPlatformByPlatform[connection.platform]) return undefined;
    return connection as SocialConnection & { id: string };
  };

  // The profile's live status at PostProxy; undefined when PostProxy no
  // longer has it. Any other failure throws, so PostProxy delivers again.
  const readLiveStatus = async (profileId: string): Promise<PostProxyProfileStatus | undefined> => {
    try {
      return (await client.getProfile(profileId)).status;
    } catch (error) {
      if (error instanceof PostProxyApiError && error.kind === 'not_found') return undefined;
      throw error;
    }
  };

  // Runs `work` inside the owner's operation lifetime. An owner being
  // deleted is acknowledged; any other failure is rethrown outside the
  // lifetime (a throw inside would keep the owner's ticket).
  const withOwner = async (userId: string, work: () => Promise<void>) => {
    let result: { status: 'done' } | { status: 'error'; error: unknown };
    try {
      result = await runWithOwnerLifetime(userId, async () => {
        try {
          await assertOwnerActive(userId);
          await work();
          return { status: 'done' as const };
        } catch (error) {
          return isOwnerUnavailableError(error) ? { status: 'done' as const } : { status: 'error' as const, error };
        }
      });
    } catch (error) {
      // Admission refused: the owner is being deleted or busy.
      if (isOwnerUnavailableError(error)) return;
      throw error;
    }
    if (result.status === 'error') throw result.error;
  };

  const writeFlag = (connection: SocialConnection & { id: string }, disconnectedAt: string | null) =>
    store.setProviderDisconnected!({
      userId: connection.userId,
      connectionId: connection.id,
      postPeerAccountId: connection.postPeerAccountId,
      disconnectedAt
    });

  const clearFlag = async (connection: SocialConnection & { id: string }) => {
    if (!connection.providerDisconnectedAt) return;
    await withOwner(connection.userId, async () => { await writeFlag(connection, null); });
  };

  // The member's own name for the set, best effort: the push goes without it.
  const readSetName = async (userId: string, setNumber: number) => {
    try {
      return (await store.listAccountSets(userId)).find((set) => set.setNumber === setNumber)?.name;
    } catch {
      return undefined;
    }
  };

  return {
    'profile.disconnected': async (event) => {
      if (readRecord(event.data.object)?.origin !== 'automated') return;
      const connection = await findEventConnection(event);
      if (!connection) return;
      const status = await readLiveStatus(connection.postPeerAccountId);
      if (status === undefined) return;
      if (status === 'active') {
        await clearFlag(connection);
        return;
      }
      await withOwner(connection.userId, async () => {
        if (!await writeFlag(connection, now().toISOString())) return;
        const setNumber = readConnectionSetNumber(connection);
        const setName = await readSetName(connection.userId, setNumber);
        try {
          await notify({
            userId: connection.userId,
            platform: connection.platform,
            setNumber,
            ...(connection.displayName ? { displayName: connection.displayName } : {}),
            ...(setName ? { setName } : {})
          });
        } catch {
          // Best effort: the account already reads "reconnect needed".
        }
      });
    },
    // The profile is connected again. It is read back first, so a late
    // delivery never clears a disconnect that came after it.
    'profile.connected': async (event) => {
      const connection = await findEventConnection(event);
      if (!connection?.providerDisconnectedAt) return;
      if (await readLiveStatus(connection.postPeerAccountId) !== 'active') return;
      await clearFlag(connection);
    }
  };
};
