import { randomUUID } from 'node:crypto';

import {
  registerInMemoryTikTokCredentials,
  type SealedTikTokCredential,
  type TikTokCredential
} from '../tikTok/tikTokCredentialStore.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import { buildTikTokConnectionRevision } from '../posts/tikTokDirectSettings.js';
import type { Platform } from '../posts/postStore.js';
import {
  automaticPlatforms,
  isAutomaticPlatform,
  isReminderPlatform,
  reminderAccountIdPrefix,
  reminderKindByPlatform,
  reminderPlatforms,
  type AutomaticPlatform,
  type ReminderAccountKind,
  type ReminderPlatform
} from '../reminders/reminderChannels.js';

// Every platform a connection can be saved on: the automatic platforms a
// posting provider posts to, then the reminder platforms
// (modules/reminders, saved by name only).
export type SocialConnectionPlatform = AutomaticPlatform | ReminderPlatform;

// In listing order: the automatic platforms (THREADS last of them), then the
// reminder platforms.
export const supportedSocialConnectionPlatforms: SocialConnectionPlatform[] = [
  ...automaticPlatforms,
  ...reminderPlatforms
];

// The platforms a provider connect (PostPeer, PostProxy, direct TikTok) can
// save; connect attempts exist only for them.
export const automaticSocialConnectionPlatforms: readonly AutomaticPlatform[] = automaticPlatforms;

export const isSocialConnectionPlatform = (
  value: unknown
): value is SocialConnectionPlatform =>
  typeof value === 'string' &&
  supportedSocialConnectionPlatforms.includes(value as SocialConnectionPlatform);

// A platform a posting provider posts to; never a reminder platform.
export const isPublishableSocialPlatform = (
  platform: Platform
): platform is AutomaticPlatform => isAutomaticPlatform(platform);

// Account sets (owner decision 2026-11-14): "account 1", "account 2", ... each
// hold at most one account per platform. A post goes to one set. Every plan
// includes one set and more are bought, up to 10 (2026-11-24, the member's
// `max`, socialAccountSetLimit.ts). Set numbers 1..3 always stay valid: Pro
// and Business included 2 and 3 sets before, and those sets may still hold
// accounts (locked over the limit, never deleted).
export const maxSocialAccountSets = 3;
export const defaultSocialAccountSet = 1;

export const isSocialAccountSetNumber = (value: unknown, max: number = maxSocialAccountSets): value is number =>
  typeof value === 'number' && Number.isInteger(value) && value >= 1 && value <= Math.max(maxSocialAccountSets, max);

// Which provider holds a saved connection. Rows of the provider that is not
// active (SOCIAL_PUBLISHER, and TIKTOK_PUBLISHER for TikTok) read as
// "reconnect needed". TIKTOK: PostDee's own TikTok app (TIKTOK_PUBLISHER=direct).
// REMINDER: a reminder channel saved by name only (modules/reminders); no
// provider posts to it, so it never reads "reconnect needed".
export type SocialConnectionProvider = 'POSTPEER' | 'POSTPROXY' | 'TIKTOK' | 'REMINDER';

export const isSocialConnectionProvider = (value: unknown): value is SocialConnectionProvider =>
  value === 'POSTPEER' || value === 'POSTPROXY' || value === 'TIKTOK' || value === 'REMINDER';

// A reminder channel (provider REMINDER).
export const isReminderConnection = (connection: Pick<SocialConnection, 'provider'>) =>
  connection.provider === 'REMINDER';

export type SocialConnection = {
  id?: string;
  userId: string;
  platform: SocialConnectionPlatform;
  // Missing means set 1 (records written before account sets).
  setNumber?: number;
  // Missing means POSTPEER (records written before PostProxy).
  provider?: SocialConnectionProvider;
  // The provider account id: a PostPeer integration id or a PostProxy profile id.
  postPeerAccountId: string;
  displayName?: string;
  // The platform account. PostProxy Facebook: the chosen Page id.
  externalAccountId?: string;
  // PostProxy Facebook: the chosen Page (placement) id used for posting.
  providerPlacementId?: string;
  // PostProxy only: when PostProxy reported the profile disconnected after
  // the platform rejected its credentials. The account reads "reconnect
  // needed" until a reconnect (or any other save into the slot) clears it.
  providerDisconnectedAt?: string;
  // REMINDER rows only: PERSONAL, PROFILE or GROUP.
  accountKind?: ReminderAccountKind;
  connectedAt: string;
  updatedAt: string;
};

export const readConnectionSetNumber = (connection: Pick<SocialConnection, 'setNumber'>) =>
  connection.setNumber ?? defaultSocialAccountSet;

export const readConnectionProvider = (connection: Pick<SocialConnection, 'provider'>): SocialConnectionProvider =>
  connection.provider ?? 'POSTPEER';

// A member's account set settings. A set without a record is unnamed and was
// never chosen as active.
export type SocialAccountSet = {
  setNumber: number;
  name?: string;
  activeSelectedAt?: string;
};

export type SocialConnectionStatus = {
  connectionId?: string;
  connectionRevision?: string;
  platform: SocialConnectionPlatform;
  connected: boolean;
  displayName?: string;
  externalAccountId?: string;
  connectedAt?: string;
  // Reminder platforms, listed only for apps that name them
  // (socialPlatformListing.ts): `deliveryMode` REMINDER and the platform's
  // account kind, connected or not. Absent means an automatic platform.
  deliveryMode?: 'REMINDER';
  accountKind?: ReminderAccountKind;
};

// Saves the member's reminder channel into one slot (reminder platform and
// set), under the owner lock. `create` saves only into an empty slot (one of
// each kind per set, owner decision 2026-12-17); `update` renames the slot's
// reminder channel, keeping its id and provider account id, so waiting posts
// stay bound to it. The account kind is always the platform's.
export type SaveReminderConnectionInput = {
  userId: string;
  platform: ReminderPlatform;
  setNumber: number;
  displayName: string;
  mode: 'create' | 'update';
};

export type SaveReminderConnectionResult =
  | { status: 'saved'; connection: SocialConnection; created: boolean }
  // create: the slot already holds an account.
  | { status: 'occupied' }
  // update: the slot holds no reminder channel.
  | { status: 'not_found' };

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

// The chosen account's set ranks beyond the member's plan limit.
export class SocialAccountLockedError extends Error {
  constructor() {
    super('This account set is over the plan limit');
    this.name = 'SocialAccountLockedError';
  }
}

// The chosen account was saved through a provider that is not active
// (a PostPeer connection while SOCIAL_PUBLISHER=postproxy): it cannot post
// until the member connects it again.
export class SocialAccountReconnectRequiredError extends Error {
  constructor() {
    super('This account must be connected again before posting');
    this.name = 'SocialAccountReconnectRequiredError';
  }
}

export type UpsertSocialConnectionInput = {
  userId: string;
  platform: SocialConnectionPlatform;
  // Missing means set 1. The set's previous account of the platform is replaced.
  setNumber?: number;
  // Missing means POSTPEER. Replacing a slot always rewrites the provider.
  provider?: SocialConnectionProvider;
  postPeerAccountId: string;
  displayName?: string;
  externalAccountId?: string;
  providerPlacementId?: string;
  // REMINDER rows only; any other save clears it.
  accountKind?: ReminderAccountKind;
};

type SocialConnectionIntegrationInput = Omit<UpsertSocialConnectionInput, 'userId' | 'platform' | 'setNumber'>;

// Marks (or with `disconnectedAt: null` clears) a PostProxy connection as
// disconnected at the provider. Matched by id, owner, profile id and provider,
// so a slot that was reconnected or replaced meanwhile is never touched.
export type SetProviderDisconnectedInput = {
  userId: string;
  connectionId: string;
  postPeerAccountId: string;
  disconnectedAt: string | null;
};

export type GetSocialConnectionAccountIdInput = {
  userId: string;
  platform: SocialConnectionPlatform;
};

export type DisconnectSocialConnectionInput = {
  userId: string;
  platform: SocialConnectionPlatform;
  // One account (any set). Without it the primary set's account is meant.
  connectionId?: string;
};

export type DisconnectSocialConnectionSnapshot = {
  connection?: SocialConnection;
  nonceHash?: string;
};

// App return targets a connect may ask for: the Android Production and
// Staging packages, and the iPhone app's in-app sign-in sheet. Each maps to
// one fixed app return URL (postPeerReturnUriByTarget).
export const socialConnectReturnTargets = ['android', 'android-staging', 'ios', 'ios-staging'] as const;

export type SocialConnectReturnTarget = (typeof socialConnectReturnTargets)[number];

export const isSocialConnectReturnTarget = (value: unknown): value is SocialConnectReturnTarget =>
  socialConnectReturnTargets.some((target) => target === value);

// PostProxy return URL failure codes; any other value is stored as unknown.
export type PostProxyConnectErrorCode =
  | 'user_abandoned'
  | 'account_is_already_connected'
  | 'update_failed'
  | 'unknown';

// What the PostProxy return URL reported for an attempt. Anyone holding the
// return URL can change its query, so this is never trusted alone.
// `chosenPageId` is never read from the return URL: the authenticated flow
// adds it when it offers a Facebook Page transfer (the Page it may move).
// `authorized` is written only by the direct TikTok callback: the one-time
// TikTok code, sealed (tikTokTokenBox.ts) and bound to the return token hash.
// Only the authenticated refresh opens and exchanges it.
export type SocialConnectProviderResult =
  | { status: 'connected'; profileId?: string; platformId?: string; chosenPageId?: string }
  | { status: 'failed'; errorCode: PostProxyConnectErrorCode; platformId?: string; chosenPageId?: string }
  // `chosenPageId` is never set here (Facebook only); it keeps the union
  // readable by the PostProxy Facebook code.
  | { status: 'authorized'; codeSealed: string; chosenPageId?: string };

// The raw completion nonce is returned only to the initiating authenticated
// client. Persist its hash and the integrations observed before OAuth starts.
export type SocialConnectAttempt = {
  userId: string;
  platform: SocialConnectionPlatform;
  // The set the completed connect saves into. Missing means set 1.
  setNumber?: number;
  // PostPeer profile id, or the set's PostProxy profile group id.
  profileId: string;
  nonceHash: string;
  expiresAt: string;
  // Empty for PostProxy attempts.
  baselineIntegrationIds: string[];
  // Missing means POSTPEER.
  provider?: SocialConnectionProvider;
  // PostProxy: sha256 of the token in the return URL, where the return route
  // sends the browser, and what the return URL reported.
  returnTokenHash?: string;
  returnTarget?: SocialConnectReturnTarget;
  providerResult?: SocialConnectProviderResult;
};

// One PostProxy profile group per account set.
export type PostProxyProfileGroupRecord = {
  setNumber: number;
  groupId: string;
  createdAt: string;
};

// Why automatic cleanup (postProxyGroupCleanup.ts) warned about a group.
// EXTRA_SET_ENDED (rule 4): a bought extra set was not renewed. Older API
// builds read an unknown stored reason as "no warning".
export type PostProxyGroupCleanupReason =
  | 'SET_LOCKED' | 'INACTIVE_FREE_ACCOUNT' | 'CONNECTIONS_UNHEALTHY' | 'EXTRA_SET_ENDED';

export const postProxyGroupCleanupReasons: readonly PostProxyGroupCleanupReason[] = [
  'SET_LOCKED', 'INACTIVE_FREE_ACCOUNT', 'CONNECTIONS_UNHEALTHY', 'EXTRA_SET_ENDED'
];

export const isPostProxyGroupCleanupReason = (value: unknown): value is PostProxyGroupCleanupReason =>
  typeof value === 'string' && postProxyGroupCleanupReasons.includes(value as PostProxyGroupCleanupReason);

// A group with its owner and cleanup state. Missing times mean "not now".
export type PostProxyGroupCleanupRecord = PostProxyProfileGroupRecord & {
  userId: string;
  lockedSince?: string;
  unhealthySince?: string;
  // First run that read the group without any profile (an empty list, or a
  // group PostProxy confirmed gone). A group counts as empty only when a
  // later run reads it empty again.
  emptySeenAt?: string;
  cleanupWarnedAt?: string;
  cleanupWarnReason?: PostProxyGroupCleanupReason;
  // With a warning: the earliest time the group may be deleted (shown in the
  // app on Connect channels).
  cleanupDeleteAfter?: string;
};

// Fields the cleanup writes; null clears one, a missing key keeps it.
export type PostProxyGroupCleanupPatch = {
  lockedSince?: string | null;
  unhealthySince?: string | null;
  emptySeenAt?: string | null;
  cleanupWarnedAt?: string | null;
  cleanupWarnReason?: PostProxyGroupCleanupReason | null;
  cleanupDeleteAfter?: string | null;
};

export const postProxyGroupCleanupPatchFields = [
  'lockedSince', 'unhealthySince', 'emptySeenAt', 'cleanupWarnedAt', 'cleanupWarnReason', 'cleanupDeleteAfter'
] as const;

export type CompleteSocialConnectAttemptInput = {
  userId: string;
  platform: SocialConnectionPlatform;
  // Must equal the attempt's set.
  setNumber?: number;
  profileId: string;
  nonceHash: string;
  integration: SocialConnectionIntegrationInput;
  now: string;
  // Direct TikTok (integration.provider TIKTOK only): the sealed tokens,
  // saved with the connection in one write.
  tikTokCredential?: SealedTikTokCredential;
};

export type ReconcileExistingSocialConnectionInput = {
  userId: string;
  platform: SocialConnectionPlatform;
  expectedPostPeerAccountId: string;
  expectedExternalAccountId?: string;
  integration?: SocialConnectionIntegrationInput;
};

// Rank of a member's set numbers: sets the member chose as active first
// (newest choice first, then in the chosen order), then by set number. Every
// set number 1..limit (at least set 1) is ranked even when empty, plus any
// higher number that still holds an account or was chosen as active. The
// first is the primary set; a set whose rank reaches the limit is locked, and
// so is a set that is not ranked. Leaving out empty sets above the limit
// (ranked 1..3 before 2026-11-24) changes no set's lock or the primary set:
// they ranked after every set 1..limit.
export const rankSocialAccountSets = (
  sets: SocialAccountSet[],
  connections: Array<Pick<SocialConnection, 'setNumber'>> = [],
  accountSetLimit = 0
): number[] => {
  const numbers = new Set<number>();
  const listedThrough = Math.max(defaultSocialAccountSet, Math.floor(accountSetLimit));
  for (let number = 1; number <= listedThrough; number += 1) numbers.add(number);
  for (const connection of connections) numbers.add(readConnectionSetNumber(connection));
  for (const set of sets) if (set.activeSelectedAt && Number.isFinite(Date.parse(set.activeSelectedAt))) numbers.add(set.setNumber);
  const selectedAt = new Map(sets.flatMap((set) => {
    const time = set.activeSelectedAt ? Date.parse(set.activeSelectedAt) : Number.NaN;
    return Number.isFinite(time) ? [[set.setNumber, time] as const] : [];
  }));
  return [...numbers].sort((left, right) => {
    const leftTime = selectedAt.get(left);
    const rightTime = selectedAt.get(right);
    if ((leftTime === undefined) !== (rightTime === undefined)) return leftTime === undefined ? 1 : -1;
    if (leftTime !== undefined && rightTime !== undefined && leftTime !== rightTime) return rightTime - leftTime;
    return left - right;
  });
};

export const isSocialAccountSetLocked = (rankedSets: number[], setNumber: number, accountSetLimit: number) => {
  const rank = rankedSets.indexOf(setNumber);
  return rank < 0 || rank >= Math.max(1, accountSetLimit);
};

export const primarySocialAccountSet = (rankedSets: number[]) => rankedSets[0] ?? defaultSocialAccountSet;

// The sets a member sees, in set order (2026-11-24: no empty locked sets).
// With multiple accounts on: the sets the member can use now (ranked below
// the limit; 1..limit unless other sets were chosen as active) plus every set
// that still holds an account, locked when over the limit. With it off: set 1
// plus any other set that still holds an account.
export const listSocialAccountSetNumbers = ({
  ranked,
  connections,
  accountSetLimit,
  multiAccountEnabled
}: {
  ranked: number[];
  connections: Array<Pick<SocialConnection, 'setNumber'>>;
  accountSetLimit: number;
  multiAccountEnabled: boolean;
}): number[] => {
  const numbers = new Set<number>(multiAccountEnabled
    ? ranked.slice(0, Math.max(1, Math.floor(accountSetLimit)))
    : [defaultSocialAccountSet]);
  for (const connection of connections) numbers.add(readConnectionSetNumber(connection));
  return [...numbers].sort((left, right) => left - right);
};

// Timestamps for an active-set choice: the first set gets `now`, each next one
// a millisecond earlier, so the rank keeps the given order.
export const activeSelectionTimestamps = (setNumbers: number[], now: string): Map<number, string> => {
  const base = Date.parse(now);
  return new Map(setNumbers.map((setNumber, index) => [setNumber, new Date(base - index).toISOString()]));
};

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
  (attempt.setNumber ?? defaultSocialAccountSet) === (input.setNumber ?? defaultSocialAccountSet) &&
  attempt.profileId === input.profileId && attempt.nonceHash === input.nonceHash &&
  // A provider's attempt completes only with that provider's account.
  (attempt.provider ?? 'POSTPEER') === (input.integration.provider ?? 'POSTPEER') &&
  Date.parse(attempt.expiresAt) > Date.parse(input.now) &&
  !attempt.baselineIntegrationIds.includes(input.integration.postPeerAccountId));

export type SocialConnectionStore = {
  // Legacy statuses: the primary set's account of each platform.
  listForUser: (userId: string) => Promise<SocialConnectionStatus[]>;
  // Every account of the member (optionally of one platform), all sets.
  listConnections: (input: {
    userId: string;
    platform?: SocialConnectionPlatform;
  }) => Promise<SocialConnection[]>;
  // The member's set settings (names and active choice).
  listAccountSets: (userId: string) => Promise<SocialAccountSet[]>;
  // The primary set's account of the platform.
  getAccountId: (
    input: GetSocialConnectionAccountIdInput
  ) => Promise<string | undefined>;
  getConnection: (
    input: GetSocialConnectionAccountIdInput
  ) => Promise<SocialConnection | undefined>;
  upsert: (input: UpsertSocialConnectionInput) => Promise<SocialConnection>;
  // Compares and updates (or removes) the one account whose provider id is
  // `expectedPostPeerAccountId`; other accounts stay.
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
  // The member's attempts that expire after `now` (at most one per platform),
  // in platform order. A refresh without a nonce (the app lost it, for
  // example when Android stopped PostDee during sign-in) may complete one on
  // a clean success. Optional so older test doubles still fit; without it a
  // refresh without a nonce only reconciles saved rows.
  listLiveConnectAttempts?: (input: { userId: string; now: string }) => Promise<SocialConnectAttempt[]>;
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
  // saves the caller's connection into the attempt's set and records the
  // move. A changed holder writes nothing.
  transferConnection?: (input: TransferSocialConnectionInput) => Promise<TransferSocialConnectionResult>;
  listMovedAway?: (input: { userId: string; since: string }) => Promise<SocialConnectionMovedNotice[]>;
  // Account sets: the listed sets become the active ones, in that order.
  setActiveAccountSets?: (input: { userId: string; setNumbers: number[]; now: string }) => Promise<void>;
  // Undefined (or empty) name resets the set to its default label.
  renameAccountSet?: (input: { userId: string; setNumber: number; name?: string }) => Promise<void>;
  // PostProxy (SOCIAL_PUBLISHER=postproxy). Optional so older test doubles
  // still fit; PostProxy connections need all four.
  // The member's PostProxy profile groups, one per account set.
  listPostProxyGroups?: (userId: string) => Promise<PostProxyProfileGroupRecord[]>;
  // Saves the set's group unless the set already has one; returns the stored
  // group, so the caller can tell whether its own group lost a race.
  savePostProxyGroup?: (input: { userId: string; setNumber: number; groupId: string }) => Promise<PostProxyProfileGroupRecord>;
  // Removes the set's group record only while it still names groupId.
  deletePostProxyGroup?: (input: { userId: string; setNumber: number; groupId: string }) => Promise<boolean>;
  // Automatic group cleanup (SOCIAL_GROUP_CLEANUP). Optional so older test
  // doubles still fit; the cleanup job needs all three.
  // Groups with their owner and cleanup state, ordered by owner then set:
  // one owner's groups (`userId`), or a page of every owner's groups after
  // `afterUserId`.
  listPostProxyGroupsForCleanup?: (input: {
    userId?: string;
    afterUserId?: string;
    limit: number;
  }) => Promise<PostProxyGroupCleanupRecord[]>;
  // Writes the cleanup state while the set's record still names groupId.
  // `onlyIfNotWarned` makes it a compare-and-set: it writes only while no
  // warning is stored, so of two API instances only one sends the warning.
  updatePostProxyGroupCleanup?: (input: {
    userId: string;
    setNumber: number;
    groupId: string;
    patch: PostProxyGroupCleanupPatch;
    onlyIfNotWarned?: boolean;
  }) => Promise<boolean>;
  // True while the member has an unexpired PostProxy connect attempt into
  // this group (they are connecting or reconnecting right now).
  hasLivePostProxyConnectAttempt?: (input: { userId: string; groupId: string; now: string }) => Promise<boolean>;
  // After PostProxy deleted the group: removes the set's group record (only
  // while it still names groupId) and, in the same owner-fenced write, the
  // set's PostProxy connections and any pending connect attempt into that
  // group. The set's name and active choice stay. False when the record no
  // longer named groupId (nothing removed).
  removePostProxyGroupSet?: (input: { userId: string; setNumber: number; groupId: string }) => Promise<boolean>;
  // Stores what the return URL reported (when it reported anything) on the
  // live attempt with this return token hash and returns the attempt;
  // undefined when the token is unknown or the attempt expired.
  recordConnectAttemptReturn?: (input: {
    returnTokenHash: string;
    result?: SocialConnectProviderResult;
    now: string;
  }) => Promise<SocialConnectAttempt | undefined>;
  // PostProxy profile webhooks (postProxyProfileWebhooks.ts). Optional so
  // older test doubles still fit; the webhooks need both.
  // Any member's POSTPROXY connection by its PostProxy profile id. Internal
  // only: never return the result to another member.
  findPostProxyConnectionByProfileId?: (profileId: string) => Promise<SocialConnection | undefined>;
  // With a date: a compare-and-set that writes only while no date is stored,
  // true only for the call that set it (so of two deliveries or API
  // instances only one tells the member). With null: clears it, true when a
  // row changed. Owner-fenced like every connection write.
  setProviderDisconnected?: (input: SetProviderDisconnectedInput) => Promise<boolean>;
  // Reminder channels (SaveReminderConnectionInput). Optional so older test
  // doubles still fit; the reminder routes need it.
  saveReminderConnection?: (input: SaveReminderConnectionInput) => Promise<SaveReminderConnectionResult>;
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
  setNumber,
  provider,
  postPeerAccountId,
  displayName,
  externalAccountId,
  providerPlacementId,
  accountKind,
  connectedAt,
  updatedAt,
  id
}: SocialConnectionIntegrationInput & {
  userId: string;
  platform: SocialConnectionPlatform;
  setNumber: number;
  accountKind?: ReminderAccountKind;
  connectedAt: string;
  updatedAt: string;
  id: string;
}): SocialConnection => {
  const normalizedDisplayName = normalizeOptionalMetadata(displayName);
  const normalizedExternalAccountId = normalizeOptionalMetadata(externalAccountId);
  const normalizedPlacementId = normalizeOptionalMetadata(providerPlacementId);

  return {
    id,
    userId,
    platform,
    setNumber,
    // Only the non-default provider is written out, like the Prisma mapping.
    ...(provider === 'POSTPROXY' || provider === 'TIKTOK' || provider === 'REMINDER' ? { provider } : {}),
    postPeerAccountId,
    ...(normalizedDisplayName ? { displayName: normalizedDisplayName } : {}),
    ...(normalizedExternalAccountId
      ? { externalAccountId: normalizedExternalAccountId }
      : {}),
    ...(normalizedPlacementId ? { providerPlacementId: normalizedPlacementId } : {}),
    ...(provider === 'REMINDER' && accountKind ? { accountKind } : {}),
    connectedAt,
    updatedAt
  };
};

const copyAttempt = (attempt: SocialConnectAttempt): SocialConnectAttempt => ({
  ...attempt,
  baselineIntegrationIds: [...attempt.baselineIntegrationIds],
  ...(attempt.providerResult ? { providerResult: { ...attempt.providerResult } } : {})
});

// A connection shows on its platform only when its kind fits: a reminder
// channel on a reminder platform, an automatic account on an automatic one.
// A reminder row left on INSTAGRAM_REELS or FACEBOOK_REELS (written before
// 2026-12-18 and missed by the backfill) reads as not connected, so a
// connect can replace it.
export const isConnectionShownOn = (platform: SocialConnectionPlatform, connection: Pick<SocialConnection, 'provider'>) =>
  isReminderConnection(connection) === isReminderPlatform(platform);

// A reminder platform's entry always carries `deliveryMode` REMINDER and the
// platform's account kind, connected or not. Callers list reminder platforms
// only to apps that name them (socialPlatformListing.ts).
export const buildSocialConnectionStatus = (
  platform: SocialConnectionPlatform,
  connection?: SocialConnection
): SocialConnectionStatus => {
  const reminder = isReminderPlatform(platform)
    ? { deliveryMode: 'REMINDER' as const, accountKind: reminderKindByPlatform[platform] }
    : {};
  if (!connection || !isConnectionShownOn(platform, connection)) {
    return { platform, connected: false, ...reminder };
  }

  return {
    platform,
    connected: true,
    ...(connection.id ? { connectionId: connection.id } : {}),
    connectionRevision: buildTikTokConnectionRevision({ userId: connection.userId, target: buildPlatformTarget(connection) }),
    displayName: connection.displayName,
    externalAccountId: connection.externalAccountId,
    connectedAt: connection.connectedAt,
    ...reminder
  };
};

// The listed platform statuses of one set.
export const buildSocialAccountSetStatuses = (
  connections: SocialConnection[],
  setNumber: number,
  // The platforms to list (socialPlatformListing.ts); every platform by default.
  platforms: readonly SocialConnectionPlatform[] = supportedSocialConnectionPlatforms
): SocialConnectionStatus[] => platforms.map((platform) =>
  buildSocialConnectionStatus(platform, connections.find((connection) =>
    connection.platform === platform && readConnectionSetNumber(connection) === setNumber)));

// A new reminder channel's provider account id.
export const createReminderAccountId = () => `${reminderAccountIdPrefix}${randomUUID()}`;

// What a reminder save does with the slot it read: a create needs an empty
// slot, an update a reminder channel.
export const decideReminderSave = (
  slot: Pick<SocialConnection, 'provider'> | undefined,
  mode: SaveReminderConnectionInput['mode']
): 'save' | 'occupied' | 'not_found' => {
  if (mode === 'create') return slot ? 'occupied' : 'save';
  return slot && isReminderConnection(slot) ? 'save' : 'not_found';
};

// The row a reminder save writes: a rename keeps the provider account id.
export const reminderConnectionInput = (
  input: SaveReminderConnectionInput,
  slot: Pick<SocialConnection, 'postPeerAccountId'> | undefined
): UpsertSocialConnectionInput => ({
  userId: input.userId, platform: input.platform, setNumber: input.setNumber, provider: 'REMINDER',
  postPeerAccountId: slot?.postPeerAccountId ?? createReminderAccountId(),
  displayName: input.displayName, accountKind: reminderKindByPlatform[input.platform]
});

export const findPrimarySetConnection = (
  connections: SocialConnection[],
  sets: SocialAccountSet[],
  platform: SocialConnectionPlatform
) => {
  const primary = primarySocialAccountSet(rankSocialAccountSets(sets, connections));
  return connections.find((connection) =>
    connection.platform === platform && readConnectionSetNumber(connection) === primary);
};

// Tokens are saved only for a direct TikTok connection.
export const assertCredentialMatchesProvider = (input: CompleteSocialConnectAttemptInput) => {
  if (input.tikTokCredential && (input.integration.provider !== 'TIKTOK' || input.platform !== 'TIKTOK')) {
    throw new Error('TikTok credentials belong to a direct TikTok connection only');
  }
};

const normalizeSetName = (name?: string) => {
  const trimmed = name?.trim();
  return trimmed ? trimmed : undefined;
};

export const createInMemorySocialConnectionStore = ({
  now = () => new Date().toISOString()
}: {
  now?: () => string;
} = {}): SocialConnectionStore => {
  // Keyed by connection id.
  const connections = new Map<string, SocialConnection>();
  const accountSets = new Map<string, SocialAccountSet>();
  const profiles = new Map<string, string>();
  const profileOwners = new Map<string, string>();
  const attempts = new Map<string, SocialConnectAttempt>();
  // postPeerAccountId -> connection id, and `${platform}:${externalAccountId}` -> connection id.
  const providerAccountKeys = new Map<string, string>();
  const externalAccountKeys = new Map<string, string>();
  const transfers: Array<SocialConnectionMovedNotice & { fromUserId: string; toUserId?: string }> = [];
  // Direct TikTok credentials by connection id; removed with the connection,
  // like the Prisma cascade. Read through createInMemoryTikTokCredentialStore.
  const tikTokCredentials = new Map<string, TikTokCredential>();
  // Set key -> PostProxy group (with its cleanup state), and group id -> set key.
  const postProxyGroups = new Map<string, PostProxyGroupCleanupRecord>();
  const postProxyGroupKeys = new Map<string, string>();

  const connectionsOf = (userId: string) =>
    [...connections.values()].filter((connection) => connection.userId === userId);
  const setsOf = (userId: string) =>
    [...accountSets.entries()].filter(([key]) => key.startsWith(`${userId}\u0000`)).map(([, set]) => ({ ...set }));
  const primaryConnection = (userId: string, platform: SocialConnectionPlatform) =>
    findPrimarySetConnection(connectionsOf(userId), setsOf(userId), platform);
  const findAccount = (userId: string, platform: SocialConnectionPlatform, connectionId?: string) =>
    connectionId === undefined
      ? primaryConnection(userId, platform)
      : connectionsOf(userId).find((connection) => connection.platform === platform && connection.id === connectionId);

  const removeConnection = (id: string | undefined): boolean => {
    if (!id) return false;
    const existing = connections.get(id);
    if (!existing) return false;
    providerAccountKeys.delete(existing.postPeerAccountId);
    if (existing.externalAccountId) externalAccountKeys.delete(`${existing.platform}:${existing.externalAccountId}`);
    tikTokCredentials.delete(id);
    return connections.delete(id);
  };

  // No await occurs between uniqueness checks and the write, so competing
  // in-memory claims cannot both observe an unclaimed account. Every save
  // into a slot clears `providerDisconnectedAt` unless `keepProviderDisconnectedAt`
  // carries it over (a refresh that only renames the same profile).
  const upsertConnection = (
    input: UpsertSocialConnectionInput,
    keepProviderDisconnectedAt?: string
  ): SocialConnection => {
    const setNumber = input.setNumber ?? defaultSocialAccountSet;
    const externalAccountId = normalizeOptionalMetadata(input.externalAccountId);
    const slot = connectionsOf(input.userId).find((connection) =>
      connection.platform === input.platform && readConnectionSetNumber(connection) === setNumber);
    const providerOwnerId = providerAccountKeys.get(input.postPeerAccountId);
    const externalOwnerId = externalAccountId ? externalAccountKeys.get(`${input.platform}:${externalAccountId}`) : undefined;
    if ((providerOwnerId && providerOwnerId !== slot?.id) || (externalOwnerId && externalOwnerId !== slot?.id)) {
      throw new SocialAccountAlreadyLinkedError();
    }
    const timestamp = now();
    // A slot rewritten to the same direct TikTok account keeps its tokens; any
    // other rewrite drops them (a credential belongs to one TikTok account).
    const keptCredential = slot?.id && input.provider === 'TIKTOK' && slot.postPeerAccountId === input.postPeerAccountId
      ? tikTokCredentials.get(slot.id) : undefined;
    const record = connectedConnection({
      userId: input.userId,
      platform: input.platform,
      setNumber,
      ...(input.provider ? { provider: input.provider } : {}),
      postPeerAccountId: input.postPeerAccountId,
      displayName: input.displayName,
      externalAccountId: input.externalAccountId,
      ...(input.providerPlacementId ? { providerPlacementId: input.providerPlacementId } : {}),
      ...(input.accountKind ? { accountKind: input.accountKind } : {}),
      id: slot?.id ?? randomUUID(),
      connectedAt: slot?.connectedAt ?? timestamp,
      updatedAt: timestamp
    });
    if (keepProviderDisconnectedAt) record.providerDisconnectedAt = keepProviderDisconnectedAt;
    removeConnection(slot?.id);
    connections.set(record.id!, record);
    providerAccountKeys.set(record.postPeerAccountId, record.id!);
    if (record.externalAccountId) externalAccountKeys.set(`${record.platform}:${record.externalAccountId}`, record.id!);
    if (keptCredential) tikTokCredentials.set(record.id!, keptCredential);
    return record;
  };

  const setKey = (userId: string, setNumber: number) => `${userId}\u0000${setNumber}`;

  const store: SocialConnectionStore = {
    listForUser: async (userId) =>
      automaticSocialConnectionPlatforms.map((platform) =>
        buildSocialConnectionStatus(platform, primaryConnection(userId, platform))),
    listConnections: async ({ userId, platform }) =>
      connectionsOf(userId)
        .filter((connection) => platform === undefined || connection.platform === platform)
        .sort((left, right) => readConnectionSetNumber(left) - readConnectionSetNumber(right))
        .map((connection) => ({ ...connection })),
    listAccountSets: async (userId) => setsOf(userId).sort((left, right) => left.setNumber - right.setNumber),
    getAccountId: async (input) => primaryConnection(input.userId, input.platform)?.postPeerAccountId,
    getConnection: async (input) => {
      const connection = primaryConnection(input.userId, input.platform);
      return connection ? { ...connection } : undefined;
    },
    upsert: async (input) => upsertConnection(input),
    saveReminderConnection: async (input) => {
      // No await between reading the slot and writing it.
      const slot = connectionsOf(input.userId).find((connection) =>
        connection.platform === input.platform && readConnectionSetNumber(connection) === input.setNumber);
      const decision = decideReminderSave(slot, input.mode);
      if (decision !== 'save') return { status: decision };
      const saved = upsertConnection(reminderConnectionInput(input, slot));
      return { status: 'saved', connection: { ...saved }, created: !slot };
    },
    reconcileExistingConnection: async (input) => {
      const current = connectionsOf(input.userId).find((connection) =>
        connection.platform === input.platform && connection.postPeerAccountId === input.expectedPostPeerAccountId);
      if (!isExpectedSocialConnection(current, input)) return undefined;
      if (!input.integration) {
        // A provider refresh may retire an old binding, but must never cancel a
        // newer explicit connect attempt that is still waiting for OAuth.
        removeConnection(current?.id);
        return undefined;
      }
      // The same profile (isExpectedSocialConnection), so a provider-side
      // disconnect still stands.
      return upsertConnection({
        userId: input.userId, platform: input.platform, setNumber: readConnectionSetNumber(current!), ...input.integration
      }, current?.providerDisconnectedAt);
    },
    disconnect: async (input) => {
      if (input.connectionId !== undefined) {
        return removeConnection(findAccount(input.userId, input.platform, input.connectionId)?.id);
      }
      attempts.delete(attemptKey(input));
      let removed = false;
      for (const connection of connectionsOf(input.userId).filter(({ platform }) => platform === input.platform)) {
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
      attempts.set(attemptKey(input), copyAttempt(input));
    },
    getConnectAttempt: async ({ userId, nonceHash }) => {
      for (const platform of automaticSocialConnectionPlatforms) {
        const attempt = attempts.get(attemptKey({ userId, platform }));
        if (attempt?.nonceHash === nonceHash) return copyAttempt(attempt);
      }
      return undefined;
    },
    listLiveConnectAttempts: async ({ userId, now: at }) => automaticSocialConnectionPlatforms.flatMap((platform) => {
      const attempt = attempts.get(attemptKey({ userId, platform }));
      return attempt && Date.parse(attempt.expiresAt) > Date.parse(at) ? [copyAttempt(attempt)] : [];
    }),
    completeConnectAttempt: async (input) => {
      assertCredentialMatchesProvider(input);
      const key = attemptKey(input);
      if (!isMatchingSocialConnectAttempt(attempts.get(key), input)) return undefined;
      const connection = upsertConnection({
        userId: input.userId, platform: input.platform, setNumber: input.setNumber ?? defaultSocialAccountSet, ...input.integration
      });
      if (input.tikTokCredential) {
        tikTokCredentials.set(connection.id!, {
          ...input.tikTokCredential,
          scopes: [...input.tikTokCredential.scopes],
          connectionId: connection.id!,
          userId: input.userId
        });
      }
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
      const setNumber = input.setNumber ?? defaultSocialAccountSet;
      const callerSlot = connectionsOf(input.userId).find((connection) =>
        connection.platform === input.platform && readConnectionSetNumber(connection) === setNumber);
      const providerOwnerId = providerAccountKeys.get(input.integration.postPeerAccountId);
      if (providerOwnerId && providerOwnerId !== previous.id && providerOwnerId !== callerSlot?.id) {
        throw new SocialAccountAlreadyLinkedError();
      }
      // Only the moved account leaves the holder; their other accounts stay.
      removeConnection(previous.id);
      attempts.delete(attemptKey({ userId: previous.userId, platform: input.platform }));
      const connection = upsertConnection({ userId: input.userId, platform: input.platform, setNumber, ...input.integration });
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
    setActiveAccountSets: async ({ userId, setNumbers, now: selectedAt }) => {
      const timestamps = activeSelectionTimestamps(setNumbers, selectedAt);
      const known = new Set([...setsOf(userId).map(({ setNumber }) => setNumber), ...setNumbers]);
      for (const setNumber of known) {
        const key = setKey(userId, setNumber);
        const { activeSelectedAt: _previous, ...rest } = accountSets.get(key) ?? { setNumber };
        const activeSelectedAt = timestamps.get(setNumber);
        accountSets.set(key, { ...rest, setNumber, ...(activeSelectedAt ? { activeSelectedAt } : {}) });
      }
    },
    renameAccountSet: async ({ userId, setNumber, name }) => {
      const key = setKey(userId, setNumber);
      const { name: _previous, ...rest } = accountSets.get(key) ?? { setNumber };
      const normalized = normalizeSetName(name);
      accountSets.set(key, { ...rest, setNumber, ...(normalized ? { name: normalized } : {}) });
    },
    listPostProxyGroups: async (userId) => [...postProxyGroups.values()]
      .filter((group) => group.userId === userId)
      .map(({ setNumber, groupId, createdAt }) => ({ setNumber, groupId, createdAt }))
      .sort((left, right) => left.setNumber - right.setNumber),
    savePostProxyGroup: async ({ userId, setNumber, groupId }) => {
      const key = setKey(userId, setNumber);
      const existing = postProxyGroups.get(key);
      if (existing) return { setNumber: existing.setNumber, groupId: existing.groupId, createdAt: existing.createdAt };
      const owner = postProxyGroupKeys.get(groupId);
      if (owner && owner !== key) throw new PostPeerProfileOwnershipConflictError();
      const record = { setNumber, groupId, createdAt: now() };
      postProxyGroups.set(key, { ...record, userId });
      postProxyGroupKeys.set(groupId, key);
      return { ...record };
    },
    deletePostProxyGroup: async ({ userId, setNumber, groupId }) => {
      const key = setKey(userId, setNumber);
      if (postProxyGroups.get(key)?.groupId !== groupId) return false;
      postProxyGroups.delete(key);
      postProxyGroupKeys.delete(groupId);
      return true;
    },
    listPostProxyGroupsForCleanup: async ({ userId, afterUserId, limit }) => [...postProxyGroups.values()]
      .filter((group) => (userId === undefined || group.userId === userId) &&
        (afterUserId === undefined || group.userId > afterUserId))
      .sort((left, right) => left.userId < right.userId ? -1 : left.userId > right.userId ? 1 : left.setNumber - right.setNumber)
      .slice(0, Math.max(0, Math.floor(limit)))
      .map((group) => ({ ...group })),
    updatePostProxyGroupCleanup: async ({ userId, setNumber, groupId, patch, onlyIfNotWarned }) => {
      const key = setKey(userId, setNumber);
      const current = postProxyGroups.get(key);
      if (current?.groupId !== groupId) return false;
      if (onlyIfNotWarned && current.cleanupWarnedAt) return false;
      const next: PostProxyGroupCleanupRecord = { ...current };
      for (const field of postProxyGroupCleanupPatchFields) {
        if (!(field in patch)) continue;
        const value = patch[field];
        if (value === null || value === undefined) delete next[field];
        else (next as Record<string, unknown>)[field] = value;
      }
      postProxyGroups.set(key, next);
      return true;
    },
    hasLivePostProxyConnectAttempt: async ({ userId, groupId, now: at }) => [...attempts.values()].some((attempt) =>
      attempt.userId === userId && attempt.profileId === groupId && Date.parse(attempt.expiresAt) > Date.parse(at)),
    // No await between the check and the removals, matching upsertConnection.
    removePostProxyGroupSet: async ({ userId, setNumber, groupId }) => {
      const key = setKey(userId, setNumber);
      if (postProxyGroups.get(key)?.groupId !== groupId) return false;
      postProxyGroups.delete(key);
      postProxyGroupKeys.delete(groupId);
      for (const connection of connectionsOf(userId)) {
        if (readConnectionSetNumber(connection) === setNumber && readConnectionProvider(connection) === 'POSTPROXY') {
          removeConnection(connection.id);
        }
      }
      for (const platform of automaticSocialConnectionPlatforms) {
        const attemptKeyValue = attemptKey({ userId, platform });
        if (attempts.get(attemptKeyValue)?.profileId === groupId) attempts.delete(attemptKeyValue);
      }
      return true;
    },
    findPostProxyConnectionByProfileId: async (profileId) => {
      const id = providerAccountKeys.get(profileId);
      const connection = id ? connections.get(id) : undefined;
      return connection && readConnectionProvider(connection) === 'POSTPROXY' ? { ...connection } : undefined;
    },
    setProviderDisconnected: async ({ userId, connectionId, postPeerAccountId, disconnectedAt }) => {
      const current = connections.get(connectionId);
      if (!current || current.userId !== userId || current.postPeerAccountId !== postPeerAccountId ||
          readConnectionProvider(current) !== 'POSTPROXY') {
        return false;
      }
      if (disconnectedAt !== null) {
        if (current.providerDisconnectedAt) return false;
        connections.set(connectionId, { ...current, providerDisconnectedAt: disconnectedAt });
        return true;
      }
      if (!current.providerDisconnectedAt) return false;
      const { providerDisconnectedAt: _cleared, ...rest } = current;
      connections.set(connectionId, rest);
      return true;
    },
    recordConnectAttemptReturn: async ({ returnTokenHash, result, now: recordedAt }) => {
      for (const [key, attempt] of attempts) {
        if (attempt.returnTokenHash !== returnTokenHash) continue;
        if (!(Date.parse(attempt.expiresAt) > Date.parse(recordedAt))) return undefined;
        const updated = result ? { ...attempt, providerResult: { ...result } } : attempt;
        attempts.set(key, updated);
        return copyAttempt(updated);
      }
      return undefined;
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
      for (const key of [...accountSets.keys()]) {
        if (key.startsWith(`${userId}\u0000`)) accountSets.delete(key);
      }
      for (const [key, group] of [...postProxyGroups]) {
        if (group.userId !== userId) continue;
        postProxyGroups.delete(key);
        postProxyGroupKeys.delete(group.groupId);
      }
      for (const platform of automaticSocialConnectionPlatforms) attempts.delete(attemptKey({ userId, platform }));
    }
  };
  registerInMemoryTikTokCredentials(store, tikTokCredentials);
  return store;
};
