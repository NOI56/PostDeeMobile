import { randomUUID } from 'node:crypto';

import { buildPlatformTarget } from '../posts/platformTargets.js';
import { buildTikTokConnectionRevision } from '../posts/tikTokDirectSettings.js';
import type { Platform } from '../posts/postStore.js';

export type SocialConnectionPlatform =
  | 'TIKTOK'
  | 'YOUTUBE_SHORTS'
  | 'INSTAGRAM_REELS'
  | 'FACEBOOK_REELS';

export const supportedSocialConnectionPlatforms: SocialConnectionPlatform[] = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

export const isSocialConnectionPlatform = (
  value: unknown
): value is SocialConnectionPlatform =>
  typeof value === 'string' &&
  supportedSocialConnectionPlatforms.includes(value as SocialConnectionPlatform);

export const isPublishableSocialPlatform = (
  platform: Platform
): platform is SocialConnectionPlatform => isSocialConnectionPlatform(platform);

export type SocialConnection = {
  id?: string;
  userId: string;
  platform: SocialConnectionPlatform;
  postPeerAccountId: string;
  displayName?: string;
  externalAccountId?: string;
  connectedAt: string;
  // Set when the member picks which accounts stay active (multi-account).
  activeSelectedAt?: string;
  updatedAt: string;
};

// One connected account of a platform. Lists are in rank order (see
// compareSocialConnectionRank); the first is the platform's primary account.
export type SocialConnectionAccountStatus = {
  connectionId?: string;
  connectionRevision: string;
  displayName?: string;
  externalAccountId?: string;
  connectedAt: string;
};

// Top-level fields describe the primary account so older clients keep
// working; `accounts` lists every account of the platform.
export type SocialConnectionStatus = {
  connectionId?: string;
  connectionRevision?: string;
  platform: SocialConnectionPlatform;
  connected: boolean;
  displayName?: string;
  externalAccountId?: string;
  connectedAt?: string;
  accounts?: SocialConnectionAccountStatus[];
};

export class PostPeerProfileOwnershipConflictError extends Error {
  constructor() {
    super('PostPeer profile is already assigned to another user');
    this.name = 'PostPeerProfileOwnershipConflictError';
  }
}

export class SocialAccountAlreadyLinkedError extends Error {
  constructor() {
    super('Social account is already linked');
    this.name = 'SocialAccountAlreadyLinkedError';
  }
}

// The chosen account ranks beyond the member's plan limit.
export class SocialAccountLockedError extends Error {
  constructor() {
    super('This social account is over the plan limit');
    this.name = 'SocialAccountLockedError';
  }
}

export type UpsertSocialConnectionInput = {
  userId: string;
  platform: SocialConnectionPlatform;
  postPeerAccountId: string;
  displayName?: string;
  externalAccountId?: string;
  // true adds another account of the platform. Otherwise (legacy) the saved
  // account of the platform is replaced.
  addAccount?: boolean;
};

type SocialConnectionIntegrationInput = Omit<UpsertSocialConnectionInput, 'userId' | 'platform' | 'addAccount'>;

export type GetSocialConnectionAccountIdInput = {
  userId: string;
  platform: SocialConnectionPlatform;
};

export type DisconnectSocialConnectionInput = {
  userId: string;
  platform: SocialConnectionPlatform;
  // One account of the platform. Without it the primary account is meant.
  connectionId?: string;
};

export type DisconnectSocialConnectionSnapshot = {
  connection?: SocialConnection;
  nonceHash?: string;
};

// The raw completion nonce is returned only to the initiating authenticated
// client. Persist its hash and the integrations observed before OAuth starts.
export type SocialConnectAttempt = {
  userId: string;
  platform: SocialConnectionPlatform;
  profileId: string;
  nonceHash: string;
  expiresAt: string;
  baselineIntegrationIds: string[];
};

export type CompleteSocialConnectAttemptInput = {
  userId: string;
  platform: SocialConnectionPlatform;
  profileId: string;
  nonceHash: string;
  integration: SocialConnectionIntegrationInput;
  now: string;
  // true keeps the platform's saved accounts and adds this one.
  addAccount?: boolean;
};

export type ReconcileExistingSocialConnectionInput = {
  userId: string;
  platform: SocialConnectionPlatform;
  expectedPostPeerAccountId: string;
  expectedExternalAccountId?: string;
  integration?: SocialConnectionIntegrationInput;
};

// Rank order of one member's accounts on one platform: accounts the member
// chose as active come first (newest choice first), then the earliest
// connected. An account whose rank is at or beyond the plan limit is locked.
export const compareSocialConnectionRank = (
  left: Pick<SocialConnection, 'activeSelectedAt' | 'connectedAt' | 'id'>,
  right: Pick<SocialConnection, 'activeSelectedAt' | 'connectedAt' | 'id'>
): number => {
  const leftSelected = left.activeSelectedAt ? Date.parse(left.activeSelectedAt) : Number.NaN;
  const rightSelected = right.activeSelectedAt ? Date.parse(right.activeSelectedAt) : Number.NaN;
  const leftHasSelection = Number.isFinite(leftSelected);
  const rightHasSelection = Number.isFinite(rightSelected);
  if (leftHasSelection !== rightHasSelection) return leftHasSelection ? -1 : 1;
  if (leftHasSelection && rightHasSelection && leftSelected !== rightSelected) {
    return rightSelected - leftSelected;
  }
  const connectedOrder = Date.parse(left.connectedAt) - Date.parse(right.connectedAt);
  if (Number.isFinite(connectedOrder) && connectedOrder !== 0) return connectedOrder;
  return (left.id ?? '').localeCompare(right.id ?? '');
};

export const rankSocialConnections = <Connection extends SocialConnection>(
  connections: Connection[]
): Connection[] => [...connections].sort(compareSocialConnectionRank);

export const isSocialConnectionLocked = (rank: number, accountLimit: number) =>
  rank >= Math.max(1, accountLimit);

export const isExpectedSocialConnection = (
  connection: SocialConnection | undefined,
  input: ReconcileExistingSocialConnectionInput
): boolean => Boolean(connection &&
  connection.postPeerAccountId === input.expectedPostPeerAccountId &&
  connection.externalAccountId === input.expectedExternalAccountId &&
  (!input.integration || (
    input.integration.postPeerAccountId === input.expectedPostPeerAccountId &&
    normalizeOptionalMetadata(input.integration.externalAccountId) === input.expectedExternalAccountId
  )));

// The member whose saved connection currently claims a social account that
// another member just completed OAuth for. Compared again inside the transfer.
export type SocialConnectionHolderSnapshot = {
  userId: string;
  connectionId?: string;
  postPeerAccountId: string;
  externalAccountId: string;
};

export type TransferSocialConnectionInput = CompleteSocialConnectAttemptInput & {
  integration: CompleteSocialConnectAttemptInput['integration'] & { externalAccountId: string };
  expectedHolder: SocialConnectionHolderSnapshot;
};

export type TransferSocialConnectionResult =
  | { status: 'transferred'; connection: SocialConnection; previous: SocialConnection }
  | { status: 'attempt_expired' }
  | { status: 'holder_changed' };

// Shown to the previous holder for a limited time after a transfer.
export type SocialConnectionMovedNotice = {
  platform: SocialConnectionPlatform;
  displayName?: string;
  movedAt: string;
};

export const isExpectedSocialConnectionHolder = (
  connection: SocialConnection | undefined,
  expected: SocialConnectionHolderSnapshot
): connection is SocialConnection => Boolean(connection &&
  connection.userId === expected.userId &&
  (expected.connectionId === undefined || connection.id === expected.connectionId) &&
  connection.postPeerAccountId === expected.postPeerAccountId &&
  connection.externalAccountId === expected.externalAccountId);

export const isMatchingSocialConnectAttempt = (
  attempt: SocialConnectAttempt | undefined,
  input: CompleteSocialConnectAttemptInput
): boolean => Boolean(attempt &&
  attempt.userId === input.userId && attempt.platform === input.platform &&
  attempt.profileId === input.profileId && attempt.nonceHash === input.nonceHash &&
  Date.parse(attempt.expiresAt) > Date.parse(input.now) &&
  !attempt.baselineIntegrationIds.includes(input.integration.postPeerAccountId));

export type SetActiveSocialConnectionsInput = {
  userId: string;
  platform: SocialConnectionPlatform;
  // Unique ids of the caller's accounts on the platform, in the wanted order.
  connectionIds: string[];
  now: string;
};

export type SocialConnectionStore = {
  listForUser: (userId: string) => Promise<SocialConnectionStatus[]>;
  // Every account of the member (optionally of one platform), in rank order
  // within each platform.
  listConnections: (input: {
    userId: string;
    platform?: SocialConnectionPlatform;
  }) => Promise<SocialConnection[]>;
  // The primary (first ranked) account of the platform.
  getAccountId: (
    input: GetSocialConnectionAccountIdInput
  ) => Promise<string | undefined>;
  getConnection: (
    input: GetSocialConnectionAccountIdInput
  ) => Promise<SocialConnection | undefined>;
  upsert: (input: UpsertSocialConnectionInput) => Promise<SocialConnection>;
  // Compares and updates (or removes) the one account whose provider id is
  // `expectedPostPeerAccountId`; other accounts of the platform stay.
  reconcileExistingConnection: (input: ReconcileExistingSocialConnectionInput) => Promise<SocialConnection | undefined>;
  // With `connectionId` removes that account only; without it removes every
  // account of the platform and its pending attempt (legacy).
  disconnect: (input: DisconnectSocialConnectionInput) => Promise<boolean>;
  getDisconnectSnapshot: (input: DisconnectSocialConnectionInput) => Promise<DisconnectSocialConnectionSnapshot>;
  // The PostPeer profile id groups all of a user's connected accounts. It is
  // created once per user and reused for connect URLs and integration polling.
  getProfileId: (userId: string) => Promise<string | undefined>;
  setProfileId: (input: { userId: string; profileId: string }) => Promise<string>;
  beginConnectAttempt: (input: SocialConnectAttempt) => Promise<void>;
  getConnectAttempt: (input: { userId: string; nonceHash: string }) => Promise<SocialConnectAttempt | undefined>;
  completeConnectAttempt: (input: CompleteSocialConnectAttemptInput) => Promise<SocialConnection | undefined>;
  cancelConnectAttempt: (input: { userId: string; platform: SocialConnectionPlatform; nonceHash?: string }) => Promise<void>;
  // Transfer support (2026-11-12). Optional so older test doubles still fit;
  // the API offers a transfer only when all three exist.
  // Reads any member's connection by the platform account it claims. Internal
  // only: never return the result to another member.
  findExternalAccountHolder?: (input: {
    platform: SocialConnectionPlatform;
    externalAccountId: string;
  }) => Promise<SocialConnection | undefined>;
  // Atomically consumes the caller's attempt, removes the expected holder's
  // connection (that account only) and pending attempt for that platform,
  // saves the caller's connection and records the move. A changed holder
  // writes nothing.
  transferConnection?: (input: TransferSocialConnectionInput) => Promise<TransferSocialConnectionResult>;
  listMovedAway?: (input: { userId: string; since: string }) => Promise<SocialConnectionMovedNotice[]>;
  // Multi-account: the listed accounts become the active ones, in order.
  // false when any id is not one of the caller's accounts on the platform.
  setActiveConnections?: (input: SetActiveSocialConnectionsInput) => Promise<boolean>;
  deleteAllForUser?: (userId: string) => Promise<void>;
};

const attemptKey = ({
  userId,
  platform
}: {
  userId: string;
  platform: SocialConnectionPlatform;
}) => `${userId}:${platform}`;

const normalizeOptionalMetadata = (value?: string): string | undefined =>
  value === undefined || value.trim() === '' ? undefined : value;

const connectedConnection = ({
  userId,
  platform,
  postPeerAccountId,
  displayName,
  externalAccountId,
  connectedAt,
  activeSelectedAt,
  updatedAt,
  id
}: SocialConnectionIntegrationInput & {
  userId: string;
  platform: SocialConnectionPlatform;
  connectedAt: string;
  activeSelectedAt?: string;
  updatedAt: string;
  id: string;
}): SocialConnection => {
  const normalizedDisplayName = normalizeOptionalMetadata(displayName);
  const normalizedExternalAccountId = normalizeOptionalMetadata(externalAccountId);

  return {
    id,
    userId,
    platform,
    postPeerAccountId,
    ...(normalizedDisplayName ? { displayName: normalizedDisplayName } : {}),
    ...(normalizedExternalAccountId
      ? { externalAccountId: normalizedExternalAccountId }
      : {}),
    connectedAt,
    ...(activeSelectedAt ? { activeSelectedAt } : {}),
    updatedAt
  };
};

const connectionRevision = (connection: SocialConnection) =>
  buildTikTokConnectionRevision({ userId: connection.userId, target: buildPlatformTarget(connection) });

const accountStatus = (connection: SocialConnection): SocialConnectionAccountStatus => ({
  ...(connection.id ? { connectionId: connection.id } : {}),
  connectionRevision: connectionRevision(connection),
  ...(connection.displayName ? { displayName: connection.displayName } : {}),
  ...(connection.externalAccountId ? { externalAccountId: connection.externalAccountId } : {}),
  connectedAt: connection.connectedAt
});

// Builds a platform status from that platform's accounts in rank order.
export const buildSocialConnectionStatus = (
  platform: SocialConnectionPlatform,
  rankedConnections: SocialConnection[]
): SocialConnectionStatus => {
  const primary = rankedConnections[0];
  if (!primary) {
    return { platform, connected: false };
  }

  return {
    platform,
    connected: true,
    ...(primary.id ? { connectionId: primary.id } : {}),
    connectionRevision: connectionRevision(primary),
    displayName: primary.displayName,
    externalAccountId: primary.externalAccountId,
    connectedAt: primary.connectedAt,
    accounts: rankedConnections.map(accountStatus)
  };
};

// Timestamps for SetActiveSocialConnectionsInput: the first id gets `now`,
// each next id one millisecond earlier, so the rank keeps the given order.
export const activeSelectionTimestamps = (connectionIds: string[], now: string): Map<string, string> => {
  const base = Date.parse(now);
  return new Map(connectionIds.map((id, index) => [id, new Date(base - index).toISOString()]));
};

export const isValidActiveSelection = (
  connectionIds: string[],
  accounts: Array<Pick<SocialConnection, 'id'>>
): boolean => connectionIds.length > 0 &&
  new Set(connectionIds).size === connectionIds.length &&
  connectionIds.every((id) => accounts.some((account) => account.id === id));

export const createInMemorySocialConnectionStore = ({
  now = () => new Date().toISOString()
}: {
  now?: () => string;
} = {}): SocialConnectionStore => {
  // Keyed by connection id.
  const connections = new Map<string, SocialConnection>();
  const profiles = new Map<string, string>();
  const profileOwners = new Map<string, string>();
  const attempts = new Map<string, SocialConnectAttempt>();
  // postPeerAccountId -> connection id, and `${platform}:${externalAccountId}` -> connection id.
  const providerAccountKeys = new Map<string, string>();
  const externalAccountKeys = new Map<string, string>();
  const transfers: Array<SocialConnectionMovedNotice & { fromUserId: string; toUserId?: string }> = [];

  const rankedFor = (userId: string, platform: SocialConnectionPlatform) =>
    rankSocialConnections([...connections.values()].filter((connection) =>
      connection.userId === userId && connection.platform === platform));

  const primaryFor = (userId: string, platform: SocialConnectionPlatform) => rankedFor(userId, platform)[0];

  const findAccount = (userId: string, platform: SocialConnectionPlatform, connectionId?: string) =>
    connectionId === undefined
      ? primaryFor(userId, platform)
      : rankedFor(userId, platform).find((connection) => connection.id === connectionId);

  const removeConnection = (id: string | undefined): boolean => {
    if (!id) return false;
    const existing = connections.get(id);
    if (!existing) return false;
    providerAccountKeys.delete(existing.postPeerAccountId);
    if (existing.externalAccountId) externalAccountKeys.delete(`${existing.platform}:${existing.externalAccountId}`);
    return connections.delete(id);
  };

  // No await occurs between uniqueness checks and the write, so competing
  // in-memory claims cannot both observe an unclaimed account.
  const upsertConnection = (input: UpsertSocialConnectionInput): SocialConnection => {
    const externalAccountId = normalizeOptionalMetadata(input.externalAccountId);
    const providerOwnerId = providerAccountKeys.get(input.postPeerAccountId);
    const externalOwnerId = externalAccountId ? externalAccountKeys.get(`${input.platform}:${externalAccountId}`) : undefined;
    const providerOwner = providerOwnerId ? connections.get(providerOwnerId) : undefined;
    const externalOwner = externalOwnerId ? connections.get(externalOwnerId) : undefined;
    const ownsRow = (row: SocialConnection | undefined) =>
      row !== undefined && row.userId === input.userId && row.platform === input.platform;
    // The row this write updates: the same provider integration, else the
    // same platform account, else (replace mode) the platform's primary.
    const target = (ownsRow(providerOwner) ? providerOwner : undefined) ??
      (ownsRow(externalOwner) ? externalOwner : undefined) ??
      (input.addAccount ? undefined : primaryFor(input.userId, input.platform));
    if ((providerOwner && providerOwner.id !== target?.id) || (externalOwner && externalOwner.id !== target?.id)) {
      throw new SocialAccountAlreadyLinkedError();
    }
    const timestamp = now();
    const record = connectedConnection({
      userId: input.userId,
      platform: input.platform,
      postPeerAccountId: input.postPeerAccountId,
      displayName: input.displayName,
      externalAccountId: input.externalAccountId,
      id: target?.id ?? randomUUID(),
      connectedAt: target?.connectedAt ?? timestamp,
      ...(target?.activeSelectedAt ? { activeSelectedAt: target.activeSelectedAt } : {}),
      updatedAt: timestamp
    });
    if (!input.addAccount) {
      for (const other of rankedFor(input.userId, input.platform)) {
        if (other.id !== target?.id) removeConnection(other.id);
      }
    }
    removeConnection(record.id);
    connections.set(record.id!, record);
    providerAccountKeys.set(record.postPeerAccountId, record.id!);
    if (record.externalAccountId) externalAccountKeys.set(`${record.platform}:${record.externalAccountId}`, record.id!);
    return record;
  };

  return {
    listForUser: async (userId) =>
      supportedSocialConnectionPlatforms.map(
        (platform) => buildSocialConnectionStatus(platform, rankedFor(userId, platform))
      ),
    listConnections: async ({ userId, platform }) =>
      (platform ? [platform] : supportedSocialConnectionPlatforms)
        .flatMap((candidate) => rankedFor(userId, candidate))
        .map((connection) => ({ ...connection })),
    getAccountId: async (input) =>
      primaryFor(input.userId, input.platform)?.postPeerAccountId,
    getConnection: async (input) => {
      const connection = primaryFor(input.userId, input.platform);
      return connection ? { ...connection } : undefined;
    },
    upsert: async (input) => upsertConnection(input),
    reconcileExistingConnection: async (input) => {
      const current = rankedFor(input.userId, input.platform)
        .find((connection) => connection.postPeerAccountId === input.expectedPostPeerAccountId);
      if (!isExpectedSocialConnection(current, input)) return undefined;
      if (!input.integration) {
        // A provider refresh may retire an old binding, but must never cancel a
        // newer explicit connect attempt that is still waiting for OAuth.
        removeConnection(current?.id);
        return undefined;
      }
      return upsertConnection({
        userId: input.userId, platform: input.platform, ...input.integration, addAccount: true
      });
    },
    disconnect: async (input) => {
      if (input.connectionId !== undefined) {
        return removeConnection(findAccount(input.userId, input.platform, input.connectionId)?.id);
      }
      attempts.delete(attemptKey(input));
      let removed = false;
      for (const connection of rankedFor(input.userId, input.platform)) {
        removed = removeConnection(connection.id) || removed;
      }
      return removed;
    },
    getDisconnectSnapshot: async (input) => {
      const connection = findAccount(input.userId, input.platform, input.connectionId);
      const nonceHash = attempts.get(attemptKey(input))?.nonceHash;
      return {
        ...(connection ? { connection: { ...connection } } : {}),
        ...(nonceHash ? { nonceHash } : {})
      };
    },
    getProfileId: async (userId) => profiles.get(userId),
    setProfileId: async ({ userId, profileId }) => {
      const existingProfileId = profiles.get(userId);

      if (existingProfileId) {
        return existingProfileId;
      }

      const currentOwner = profileOwners.get(profileId);

      if (currentOwner && currentOwner !== userId) {
        throw new PostPeerProfileOwnershipConflictError();
      }

      profiles.set(userId, profileId);
      profileOwners.set(profileId, userId);
      return profileId;
    },
    beginConnectAttempt: async (input) => {
      attempts.set(attemptKey(input), { ...input, baselineIntegrationIds: [...input.baselineIntegrationIds] });
    },
    getConnectAttempt: async ({ userId, nonceHash }) => {
      for (const platform of supportedSocialConnectionPlatforms) {
        const attempt = attempts.get(attemptKey({ userId, platform }));
        if (attempt?.nonceHash === nonceHash) return { ...attempt, baselineIntegrationIds: [...attempt.baselineIntegrationIds] };
      }
      return undefined;
    },
    completeConnectAttempt: async (input) => {
      const key = attemptKey(input);
      if (!isMatchingSocialConnectAttempt(attempts.get(key), input)) return undefined;
      const connection = upsertConnection({
        userId: input.userId,
        platform: input.platform,
        ...input.integration,
        ...(input.addAccount ? { addAccount: true } : {})
      });
      attempts.delete(key);
      return connection;
    },
    cancelConnectAttempt: async ({ userId, platform, nonceHash }) => {
      const key = attemptKey({ userId, platform });
      if (nonceHash === undefined || attempts.get(key)?.nonceHash === nonceHash) attempts.delete(key);
    },
    findExternalAccountHolder: async ({ platform, externalAccountId }) => {
      const id = externalAccountKeys.get(`${platform}:${externalAccountId}`);
      const connection = id ? connections.get(id) : undefined;
      return connection ? { ...connection } : undefined;
    },
    // No await between the checks and the writes, matching upsertConnection.
    transferConnection: async (input) => {
      const callerKey = attemptKey(input);
      if (!isMatchingSocialConnectAttempt(attempts.get(callerKey), input)) return { status: 'attempt_expired' };
      const holderId = externalAccountKeys.get(`${input.platform}:${input.integration.externalAccountId}`);
      const previous = holderId ? connections.get(holderId) : undefined;
      if (!previous || previous.userId === input.userId || !isExpectedSocialConnectionHolder(previous, input.expectedHolder)) {
        return { status: 'holder_changed' };
      }
      const providerOwnerId = providerAccountKeys.get(input.integration.postPeerAccountId);
      const providerOwner = providerOwnerId ? connections.get(providerOwnerId) : undefined;
      if (providerOwner && providerOwner.id !== previous.id &&
          !(providerOwner.userId === input.userId && providerOwner.platform === input.platform)) {
        throw new SocialAccountAlreadyLinkedError();
      }
      // Only the moved account leaves the holder; their other accounts stay.
      removeConnection(previous.id);
      attempts.delete(attemptKey({ userId: previous.userId, platform: input.platform }));
      const connection = upsertConnection({
        userId: input.userId,
        platform: input.platform,
        ...input.integration,
        ...(input.addAccount ? { addAccount: true } : {})
      });
      attempts.delete(callerKey);
      transfers.push({
        platform: input.platform,
        ...(previous.displayName ? { displayName: previous.displayName } : {}),
        movedAt: input.now,
        fromUserId: previous.userId,
        toUserId: input.userId
      });
      return { status: 'transferred', connection, previous: { ...previous } };
    },
    listMovedAway: async ({ userId, since }) => transfers
      .filter((transfer) => transfer.fromUserId === userId && Date.parse(transfer.movedAt) >= Date.parse(since))
      .sort((left, right) => Date.parse(right.movedAt) - Date.parse(left.movedAt))
      .map(({ platform, displayName, movedAt }) => ({ platform, ...(displayName ? { displayName } : {}), movedAt })),
    setActiveConnections: async ({ userId, platform, connectionIds, now: selectedAt }) => {
      const accounts = rankedFor(userId, platform);
      if (!isValidActiveSelection(connectionIds, accounts)) return false;
      const timestamps = activeSelectionTimestamps(connectionIds, selectedAt);
      for (const account of accounts) {
        const activeSelectedAt = timestamps.get(account.id!);
        const { activeSelectedAt: _previous, ...rest } = account;
        connections.set(account.id!, { ...rest, ...(activeSelectedAt ? { activeSelectedAt } : {}) });
      }
      return true;
    },
    deleteAllForUser: async (userId) => {
      for (let index = transfers.length - 1; index >= 0; index -= 1) {
        const transfer = transfers[index]!;
        if (transfer.fromUserId === userId) transfers.splice(index, 1);
        else if (transfer.toUserId === userId) delete transfer.toUserId;
      }
      const profileId = profiles.get(userId);

      if (profileId) {
        profileOwners.delete(profileId);
      }

      profiles.delete(userId);
      for (const [id, record] of [...connections]) {
        if (record.userId === userId) {
          removeConnection(id);
        }
      }
      for (const platform of supportedSocialConnectionPlatforms) attempts.delete(attemptKey({ userId, platform }));
    }
  };
};
