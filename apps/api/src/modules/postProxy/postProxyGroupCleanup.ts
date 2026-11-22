import { createHash } from 'node:crypto';

import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { NotifySocialAccountSetCleanup } from '../notifications/postProxyGroupCleanupNotifier.js';
import type { CancelPendingPlatformPosts } from '../posts/pendingPlatformPostCanceller.js';
import type { PostStore } from '../posts/postStore.js';
import {
  isSocialAccountSetLocked,
  rankSocialAccountSets,
  readConnectionProvider,
  readConnectionSetNumber,
  type PostProxyGroupCleanupPatch,
  type PostProxyGroupCleanupReason,
  type PostProxyGroupCleanupRecord,
  type SocialConnection,
  type SocialConnectionStore
} from '../socialConnections/socialConnectionStore.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { readSocialAccountSetLimit } from '../subscriptions/subscriptionEntitlements.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import type { UserStore } from '../users/userStore.js';
import type { SocialGroupCleanupMode } from '../../config/env.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import type { ReadOwnerPlan } from '../../workers/scheduledPublishPlan.js';
import {
  PostProxyApiError,
  PostProxyRequestError,
  type PostProxyClient,
  type PostProxyProfile
} from './postProxyClient.js';
import type { ReadPaidAccessEnd } from './paidAccessEnd.js';
import type { PostProxyGroupCleanupEventAction, PostProxyGroupCleanupStateStore } from './postProxyGroupCleanupState.js';

/**
 * Automatic PostProxy group cleanup (SOCIAL_GROUP_CLEANUP, owner-approved
 * rules of 2026-11-22). PostProxy bills every profile group that still holds a
 * profile (expired ones too), so groups of customers who stopped using
 * PostDee are deleted:
 *
 * - Rule 1, account deletion: every group at once, inside the deletion flow
 *   (accountRoutes.ts), not here.
 * - Rule 2, SET_LOCKED: the set is locked by the plan's account-set limit for
 *   7 days in a row (a paid plan ended or moved down). See
 *   `paidPlanEndCleanupScope` for which sets that covers.
 * - Rule 3, INACTIVE_FREE_ACCOUNT: a BASIC member with no activity for 30
 *   days. Activity is the later of User.lastActiveAt plus one day (it keeps
 *   the first request of the last active UTC day; updatedAt while unset) and
 *   the member's newest post. After paid access (a bought plan or a trial)
 *   ends the clock starts no earlier than 7 days after that end, so a member
 *   who was idle while paying is never overdue the moment the plan reads
 *   BASIC (a card hold, a late renewal webhook). Every group of the member.
 * - Rule 4, a bought extra set lapses: comes with paid extra sets (step 5).
 *   Until then a lapsed set reads as locked and follows rule 2.
 * - Rule 5, CONNECTIONS_UNHEALTHY: no profile of the group is active at
 *   PostProxy (all expired, inactive or gone, or none at all) for more than
 *   14 days.
 *
 * A warning goes out 3 days before the deadline: it is stored on the group
 * (a compare-and-set, so only one API instance sends it), listed for the
 * member by GET /social-connections (`cleanupWarnings`, shown on Connect
 * channels even with notifications off), recorded for the admin console and
 * pushed. A group is deleted only once its deadline has passed and its
 * warning is at least 48 hours old, so nobody loses a set without a warning,
 * even after downtime. A group with no profile at all and no warning is
 * deleted without one (nothing visible goes). An empty read counts only when
 * a later run (at least 30 minutes on) reads the group empty again, and a 404
 * on the list is confirmed with a direct group lookup. The warning is
 * withdrawn as soon as its condition stops (renewal, reconnect, activity). A
 * group is left alone while the member has a live connect attempt into it.
 *
 * Deleting a group: PostProxy first, then the set's waiting PostProxy posts
 * fail as for a disconnected account, then the local group record, the set's
 * PostProxy connections and its pending connect attempt go (the set's name
 * stays), then one push. Local rows go only after PostProxy deleted the group
 * or a direct lookup confirmed it is gone. The design listed the posts first;
 * this order is kept on purpose: if PostProxy cannot delete the group, the
 * member keeps working channels and their waiting posts, instead of losing
 * the posts while the set stays connected. Every step repeats safely, so a
 * failure after the remote delete finishes on the next run.
 *
 * PostProxy being down, refusing the key or rate limiting stops the run (the
 * next one resumes at the same owner); any other PostProxy error skips that
 * group only, is reported, and the run goes on.
 *
 * Hourly and in-process, for a bounded batch of groups (resuming after the
 * last owner checked; the cursor is stored, so a deploy does not start again
 * at the first owner), one owner at a time inside its owner lifetime. Owners
 * being deleted are skipped. `dry_run` keeps the condition timestamps (so its
 * log is meaningful) but sends nothing, deletes nothing and never records a
 * warning.
 */

// Rule 2 scope. The owner approved "delete after 7 days" when a paid plan
// ends; the plan's reading (told to the owner, may still change) is that only
// sets above the new plan's limit go, and the main set then follows rule 3.
// 'every_set' deletes every set of a member whose paid plan ended (BASIC now,
// paid access on record) after the same grace; it needs `readPaidAccessEnd`,
// which app.ts wires.
export type PaidPlanEndCleanupScope = 'sets_above_plan_limit' | 'every_set';
export const paidPlanEndCleanupScope: PaidPlanEndCleanupScope = 'sets_above_plan_limit';

export const postProxyGroupCleanupIntervalMs = 60 * 60_000;
export const postProxyGroupCleanupFirstRunDelayMs = 5 * 60_000;
export const postProxyGroupCleanupBatchSize = 100;
export const lockedSetGraceDays = 7;
export const inactiveFreeAccountDays = 30;
export const unhealthyConnectionsDays = 14;
export const cleanupWarningLeadDays = 3;
export const cleanupWarningMinimumAgeMs = 48 * 60 * 60 * 1000;
// Rule 3 never counts the first 7 days after paid access ended.
export const paidAccessEndGraceDays = 7;
// An empty read counts once a later run, this long after, reads it again.
export const emptyGroupConfirmationMs = 30 * 60_000;

const dayMs = 24 * 60 * 60 * 1000;
// lastActiveAt keeps the first request of the member's last active UTC day.
const lastActiveSlackMs = dayMs;
// More groups than one member can hold; reads one owner's groups at once.
const maxGroupsPerOwner = 50;

export type PostProxyGroupCleanupSweeper = {
  start: () => void;
  stop: () => void;
  drain: () => Promise<void>;
  runOnce: () => Promise<void>;
};

type CleanupStore = Required<Pick<SocialConnectionStore,
  'listPostProxyGroupsForCleanup' | 'updatePostProxyGroupCleanup' | 'removePostProxyGroupSet' |
  'hasLivePostProxyConnectAttempt'>> &
  Pick<SocialConnectionStore, 'listConnections' | 'listAccountSets'>;

// PostProxy is down, refusing the key or rate limiting (every owner would
// fail the same way): the run stops; the next one resumes at this owner.
class PostProxyCleanupUnavailableError extends Error {
  constructor(readonly operation: string, readonly providerError: unknown) {
    super(`PostProxy ${operation} failed during group cleanup`);
    this.name = 'PostProxyCleanupUnavailableError';
  }
}

// Any other PostProxy answer about one group (validation, conflict, a bad
// response, a lookup that contradicts the list): only that group is skipped.
class PostProxyGroupSkippedError extends Error {
  constructor(readonly operation: string, readonly providerError?: unknown) {
    super(`PostProxy ${operation} gave no usable answer for a group during cleanup`);
    this.name = 'PostProxyGroupSkippedError';
  }
}

const isPostProxyError = (error: unknown) =>
  error instanceof PostProxyApiError || error instanceof PostProxyRequestError;

const providerWideKinds = new Set(['unavailable', 'rate_limited', 'unauthorized']);

const isProviderWideError = (error: unknown) =>
  error instanceof PostProxyRequestError ||
  (error instanceof PostProxyApiError && providerWideKinds.has(error.kind));

const isNotFound = (error: unknown) => error instanceof PostProxyApiError && error.kind === 'not_found';

const readCleanupError = (operation: string, error: unknown): unknown => {
  if (isProviderWideError(error)) return new PostProxyCleanupUnavailableError(operation, error);
  if (isPostProxyError(error)) return new PostProxyGroupSkippedError(operation, error);
  return error;
};

const isOwnerUnavailableError = (error: unknown) =>
  error instanceof UploadSessionConflictError ||
  (error instanceof ManagedUploadServiceError && error.code === 'ACCOUNT_DELETION_IN_PROGRESS');

// Logs never carry user ids, names or emails: a short one-way hash only.
export const hashCleanupOwner = (userId: string) =>
  createHash('sha256').update(`postdee-group-cleanup:${userId}`).digest('hex').slice(0, 16);

const ruleNumbers: Record<PostProxyGroupCleanupReason, number> = {
  SET_LOCKED: 2,
  INACTIVE_FREE_ACCOUNT: 3,
  CONNECTIONS_UNHEALTHY: 5
};

// Ties go to the first reason listed.
const reasonOrder: PostProxyGroupCleanupReason[] = ['SET_LOCKED', 'CONNECTIONS_UNHEALTHY', 'INACTIVE_FREE_ACCOUNT'];

type Condition = {
  reason: PostProxyGroupCleanupReason;
  // When the condition began (lockedSince, unhealthySince, last activity).
  sinceMs: number;
  deadlineMs: number;
};

type GroupDecision = {
  group: PostProxyGroupCleanupRecord;
  profiles: PostProxyProfile[];
  setConnections: SocialConnection[];
  condition?: Condition;
  // The stored warning, when it still stands for `condition`.
  warnedAtMs?: number;
};

type PendingInactiveWarning = { decision: GroupDecision; deleteAfterMs: number };

export const createPostProxyGroupCleanupSweeper = ({
  mode,
  client,
  store,
  userStore,
  postStore,
  cancelPendingPlatformPosts,
  notify,
  readOwnerPlan,
  readPaidAccessEnd,
  state,
  multiAccountEnabled = false,
  assertOwnerActive,
  runWithOwnerLifetime,
  isPaused = () => false,
  now = () => new Date(),
  log = console.info,
  batchSize = postProxyGroupCleanupBatchSize,
  firstRunDelayMs = postProxyGroupCleanupFirstRunDelayMs,
  intervalMs = postProxyGroupCleanupIntervalMs,
  scope = paidPlanEndCleanupScope
}: {
  mode: Exclude<SocialGroupCleanupMode, 'off'>;
  client: Pick<PostProxyClient, 'listProfiles' | 'getProfileGroup' | 'deleteProfileGroup'>;
  store: CleanupStore;
  userStore: Pick<UserStore, 'readActivity'>;
  postStore: Pick<PostStore, 'list'>;
  cancelPendingPlatformPosts: CancelPendingPlatformPosts;
  notify?: NotifySocialAccountSetCleanup;
  // Missing (local mock plans from a request header) turns rules 2 and 3 off.
  readOwnerPlan?: ReadOwnerPlan;
  // When the member's paid access last ended (see paidAccessEnd.ts). Read
  // for BASIC members: rule 3's grace and the 'every_set' scope.
  readPaidAccessEnd?: ReadPaidAccessEnd;
  // Stored cursor and admin records; missing keeps the cursor in memory.
  state?: PostProxyGroupCleanupStateStore;
  multiAccountEnabled?: boolean;
  assertOwnerActive: (ownerId: string) => Promise<void>;
  runWithOwnerLifetime: RunWithActiveOwner;
  // PostProxy refused calls for a while (see PostProxyPublishing.isPaused).
  isPaused?: () => boolean;
  now?: () => Date;
  log?: (message: string, fields: Record<string, unknown>) => void;
  batchSize?: number;
  firstRunDelayMs?: number;
  intervalMs?: number;
  scope?: PaidPlanEndCleanupScope;
}): PostProxyGroupCleanupSweeper => {
  const dryRun = mode === 'dry_run';
  const limit = Math.max(1, Math.floor(batchSize));
  let memoryCursor: string | undefined;
  let firstRun: ReturnType<typeof setTimeout> | undefined;
  let interval: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<void> | undefined;
  let stopped = false;
  let counts = { warned: 0, removed: 0, skipped: 0 };

  const nowMs = () => now().getTime();
  const iso = (ms: number) => new Date(ms).toISOString();

  const readCursor = async () => {
    if (!state) return memoryCursor;
    try {
      return await state.readCursor();
    } catch (error) {
      reportMonitoringError(error, { operation: 'postproxy.groupCleanup.cursor' });
      return memoryCursor;
    }
  };

  const saveCursor = async (cursor: string | undefined) => {
    memoryCursor = cursor;
    if (!state) return;
    try {
      await state.writeCursor(cursor);
    } catch (error) {
      reportMonitoringError(error, { operation: 'postproxy.groupCleanup.cursor' });
    }
  };

  // Admin records are best-effort: the group row already holds the warning.
  const recordEvent = async (
    group: PostProxyGroupCleanupRecord,
    action: PostProxyGroupCleanupEventAction,
    reason: PostProxyGroupCleanupReason,
    at: number,
    deleteAfterMs?: number
  ) => {
    if (!state) return;
    try {
      await state.recordEvent({
        userId: group.userId, setNumber: group.setNumber, action, reason, createdAt: iso(at),
        ...(deleteAfterMs !== undefined ? { deleteAfter: iso(deleteAfterMs) } : {})
      });
    } catch (error) {
      reportMonitoringError(error, { operation: 'postproxy.groupCleanup.recordEvent' });
    }
  };

  // Pushes are best-effort: the warning is already stored and listed in the
  // app, so a failed push never undoes it.
  const sendNotice = async (notice: Parameters<NotifySocialAccountSetCleanup>[0]) => {
    try {
      await notify?.(notice);
    } catch (error) {
      reportMonitoringError(error, { operation: 'postproxy.groupCleanup.notify' });
    }
  };

  const reportSkippedGroup = (error: PostProxyGroupSkippedError) => {
    counts.skipped += 1;
    reportMonitoringError(error.providerError ?? error, { operation: `postproxy.groupCleanup.${error.operation}` });
    console.warn('PostProxy group cleanup skipped a group', {
      code: 'SOCIAL_GROUP_CLEANUP_GROUP_SKIPPED', operation: error.operation
    });
  };

  // How many of the member's ranked sets rule 2 keeps; undefined turns rule 2
  // off. With multiple accounts switched off no set counts as locked: the
  // switch is a launch control, not a plan limit.
  const readKeptSets = (plan: SubscriptionPlan | undefined, paidAccessEndMs: number | undefined) => {
    if (!plan) return undefined;
    if (scope === 'every_set' && plan === 'BASIC' && paidAccessEndMs !== undefined) return 0;
    if (!multiAccountEnabled) return undefined;
    return readSocialAccountSetLimit(plan, true);
  };

  // Rule 3: the last activity, for BASIC members.
  const readLastActivityMs = async (userId: string): Promise<number | undefined> => {
    if (!userStore.readActivity) return undefined;
    const activity = await userStore.readActivity(userId);
    if (!activity) return undefined;
    const [latestPost] = await postStore.list({ userId, limit: 1 });
    const lastActiveMs = activity.lastActiveAt ? Date.parse(activity.lastActiveAt) + lastActiveSlackMs : Number.NaN;
    const times = [
      Number.isFinite(lastActiveMs) ? lastActiveMs : Date.parse(activity.updatedAt),
      latestPost?.userId === userId ? Date.parse(latestPost.createdAt) : Number.NaN
    ].filter(Number.isFinite);
    return times.length > 0 ? Math.max(...times) : undefined;
  };

  const readPaidAccessEndMs = async (userId: string) => {
    const ended = readPaidAccessEnd ? await readPaidAccessEnd(userId) : undefined;
    const endedMs = ended ? Date.parse(ended) : Number.NaN;
    return Number.isFinite(endedMs) ? endedMs : undefined;
  };

  // The group as PostProxy reports it, or 'gone' for a confirmed 404.
  const lookupGroup = async (groupId: string) => {
    try {
      return await client.getProfileGroup(groupId);
    } catch (error) {
      if (isNotFound(error)) return 'gone' as const;
      throw readCleanupError('getProfileGroup', error);
    }
  };

  // The group's profiles; empty for an empty list or a group a direct lookup
  // confirmed gone (or holding no profile). A 404 on the list whose lookup
  // still finds profiles skips the group.
  const listGroupProfiles = async (groupId: string): Promise<PostProxyProfile[]> => {
    try {
      return await client.listProfiles({ groupId });
    } catch (error) {
      if (!isNotFound(error)) throw readCleanupError('listProfiles', error);
    }
    const group = await lookupGroup(groupId);
    if (group === 'gone' || group.profilesCount === 0) return [];
    throw new PostProxyGroupSkippedError('listProfiles');
  };

  const writePatch = async (group: PostProxyGroupCleanupRecord, patch: PostProxyGroupCleanupPatch) => {
    if (Object.keys(patch).length === 0) return;
    await store.updatePostProxyGroupCleanup({
      userId: group.userId, setNumber: group.setNumber, groupId: group.groupId, patch
    });
  };

  // Compare-and-set: true only for the instance whose write stored the warning.
  const storeWarning = (group: PostProxyGroupCleanupRecord, reason: PostProxyGroupCleanupReason, at: number, deleteAfterMs: number) =>
    store.updatePostProxyGroupCleanup({
      userId: group.userId, setNumber: group.setNumber, groupId: group.groupId, onlyIfNotWarned: true,
      patch: { cleanupWarnedAt: iso(at), cleanupWarnReason: reason, cleanupDeleteAfter: iso(deleteAfterMs) }
    });

  const hasLiveConnectAttempt = (group: PostProxyGroupCleanupRecord) =>
    store.hasLivePostProxyConnectAttempt({ userId: group.userId, groupId: group.groupId, now: now().toISOString() });

  const logDryRun = (action: 'warn' | 'delete', decision: GroupDecision, extra: Record<string, unknown> = {}) => {
    const condition = decision.condition!;
    log('PostProxy group cleanup dry run', {
      code: 'SOCIAL_GROUP_CLEANUP_DRY_RUN',
      action,
      rule: ruleNumbers[condition.reason],
      reason: condition.reason,
      owner: hashCleanupOwner(decision.group.userId),
      setNumber: decision.group.setNumber,
      days: Math.floor((nowMs() - condition.sinceMs) / dayMs),
      profiles: decision.profiles.length,
      ...extra
    });
  };

  const setNameOf = async (userId: string, setNumber: number, cache: { sets?: Awaited<ReturnType<CleanupStore['listAccountSets']>> }) => {
    cache.sets ??= await store.listAccountSets(userId);
    return cache.sets.find((set) => set.setNumber === setNumber)?.name;
  };

  // Deletes one group: PostProxy first, then its waiting posts, then the
  // local rows (see the file comment for why in this order). Returns false
  // when the member is connecting into the group right now or the local
  // record changed meanwhile.
  const removeGroup = async (decision: GroupDecision) => {
    const { group, setConnections } = decision;
    // Checked again right before the delete: the member may have started a
    // reconnect after reading the warning.
    if (await hasLiveConnectAttempt(group)) return false;
    let result: Awaited<ReturnType<PostProxyClient['deleteProfileGroup']>>;
    try {
      result = await client.deleteProfileGroup(group.groupId);
    } catch (error) {
      throw readCleanupError('deleteProfileGroup', error);
    }
    // Local rows go only once a direct lookup confirms PostProxy has no group.
    if (result === 'not_found' && await lookupGroup(group.groupId) !== 'gone') {
      throw new PostProxyGroupSkippedError('deleteProfileGroup');
    }
    // PostProxy no longer has the profiles, so these posts cannot publish;
    // they fail like posts of a disconnected account (one push per post).
    for (const connection of setConnections) {
      await cancelPendingPlatformPosts({
        userId: group.userId,
        platform: connection.platform,
        accountId: connection.postPeerAccountId,
        ...(connection.externalAccountId ? { externalAccountId: connection.externalAccountId } : {}),
        mode: 'fail'
      });
    }
    return store.removePostProxyGroupSet({ userId: group.userId, setNumber: group.setNumber, groupId: group.groupId });
  };

  const checkOwner = async (userId: string) => {
    const groups = await store.listPostProxyGroupsForCleanup({ userId, limit: maxGroupsPerOwner });
    if (groups.length === 0) return;
    const currentMs = nowMs();
    const plan = readOwnerPlan ? await readOwnerPlan(userId) : undefined;
    const [connections, sets] = await Promise.all([store.listConnections({ userId }), store.listAccountSets(userId)]);
    const setCache = { sets };
    const ranked = rankSocialAccountSets(sets, connections);
    const paidAccessEndMs = plan === 'BASIC' ? await readPaidAccessEndMs(userId) : undefined;
    const keptSets = readKeptSets(plan, paidAccessEndMs);
    const lastActivityMs = plan === 'BASIC' ? await readLastActivityMs(userId) : undefined;
    // Rule 3 never counts the paid period or the 7 days after it.
    const inactiveSinceMs = lastActivityMs === undefined ? undefined
      : paidAccessEndMs === undefined ? lastActivityMs
        : Math.max(lastActivityMs, paidAccessEndMs + paidAccessEndGraceDays * dayMs);

    const decisions: GroupDecision[] = [];
    for (const group of groups) {
      if (isPaused() || stopped) return;
      // Left alone while the member is connecting into it right now.
      if (await hasLiveConnectAttempt(group)) continue;
      let profiles: PostProxyProfile[];
      try {
        profiles = await listGroupProfiles(group.groupId);
      } catch (error) {
        if (error instanceof PostProxyGroupSkippedError) {
          reportSkippedGroup(error);
          continue;
        }
        throw error;
      }
      // An empty read stands only when a later run reads the group empty
      // again; until then the condition times are kept but nothing is done.
      const emptySeenMs = group.emptySeenAt ? Date.parse(group.emptySeenAt) : Number.NaN;
      const unconfirmedEmpty = profiles.length === 0 &&
        (!Number.isFinite(emptySeenMs) || currentMs - emptySeenMs < emptyGroupConfirmationMs);
      const setConnections = connections.filter((connection) =>
        readConnectionSetNumber(connection) === group.setNumber && readConnectionProvider(connection) === 'POSTPROXY');
      // Any active profile counts, saved locally or not: a member who just
      // reconnected may not have a saved connection yet.
      const healthy = profiles.some((profile) => profile.status === 'active');
      const locked = keptSets !== undefined &&
        (keptSets === 0 || isSocialAccountSetLocked(ranked, group.setNumber, keptSets));

      const lockedSinceMs = locked ? (group.lockedSince ? Date.parse(group.lockedSince) : currentMs) : undefined;
      const unhealthySinceMs = healthy ? undefined : (group.unhealthySince ? Date.parse(group.unhealthySince) : currentMs);
      const conditions: Condition[] = [];
      if (lockedSinceMs !== undefined) {
        conditions.push({ reason: 'SET_LOCKED', sinceMs: lockedSinceMs, deadlineMs: lockedSinceMs + lockedSetGraceDays * dayMs });
      }
      if (unhealthySinceMs !== undefined) {
        // "More than 14 days": due one millisecond after the 14th day ends.
        conditions.push({
          reason: 'CONNECTIONS_UNHEALTHY', sinceMs: unhealthySinceMs,
          deadlineMs: unhealthySinceMs + unhealthyConnectionsDays * dayMs + 1
        });
      }
      if (inactiveSinceMs !== undefined) {
        conditions.push({
          reason: 'INACTIVE_FREE_ACCOUNT', sinceMs: inactiveSinceMs,
          deadlineMs: inactiveSinceMs + inactiveFreeAccountDays * dayMs
        });
      }

      const patch: PostProxyGroupCleanupPatch = {};
      if (locked && !group.lockedSince) patch.lockedSince = iso(currentMs);
      if (!locked && group.lockedSince) patch.lockedSince = null;
      if (!healthy && !group.unhealthySince) patch.unhealthySince = iso(currentMs);
      if (healthy && group.unhealthySince) patch.unhealthySince = null;
      if (profiles.length === 0 && !group.emptySeenAt) patch.emptySeenAt = iso(currentMs);
      if (profiles.length > 0 && group.emptySeenAt) patch.emptySeenAt = null;

      // A warning stands while its condition holds with the deadline it
      // announced: renewing, reconnecting or new activity withdraws it (new
      // activity moves the deadline past the warning's window). The group
      // then keeps that reason; otherwise the nearest deadline decides.
      const storedWarnedAtMs = group.cleanupWarnedAt ? Date.parse(group.cleanupWarnedAt) : Number.NaN;
      const warnedCondition = Number.isFinite(storedWarnedAtMs) && group.cleanupWarnReason
        ? conditions.find((condition) => condition.reason === group.cleanupWarnReason &&
          storedWarnedAtMs >= condition.deadlineMs - cleanupWarningLeadDays * dayMs)
        : undefined;
      if (group.cleanupWarnedAt && !warnedCondition) {
        patch.cleanupWarnedAt = null;
        patch.cleanupWarnReason = null;
        patch.cleanupDeleteAfter = null;
      }
      const condition = warnedCondition ?? [...conditions].sort((left, right) =>
        left.deadlineMs - right.deadlineMs ||
        reasonOrder.indexOf(left.reason) - reasonOrder.indexOf(right.reason))[0];
      await writePatch(group, patch);
      if (unconfirmedEmpty) continue;
      decisions.push({
        group,
        profiles,
        setConnections,
        ...(condition ? { condition } : {}),
        ...(warnedCondition ? { warnedAtMs: storedWarnedAtMs } : {})
      });
    }

    // Warnings and removals of INACTIVE_FREE_ACCOUNT cover every set, so
    // the member gets one push for them, not one per set.
    const inactiveWarnings: PendingInactiveWarning[] = [];
    const inactiveRemovals: GroupDecision[] = [];
    // Sends the member's one inactive-account warning or removal notice, also
    // when a PostProxy failure ends the loop part way. The lowest set's
    // compare-and-set decides which API instance warns.
    const finishInactiveNotices = async () => {
      const [lead, ...rest] = inactiveWarnings;
      if (lead && await storeWarning(lead.decision.group, 'INACTIVE_FREE_ACCOUNT', currentMs, lead.deleteAfterMs)) {
        const warned = [lead];
        for (const pending of rest) {
          if (await storeWarning(pending.decision.group, 'INACTIVE_FREE_ACCOUNT', currentMs, pending.deleteAfterMs)) warned.push(pending);
        }
        for (const { decision, deleteAfterMs } of warned) {
          counts.warned += 1;
          await recordEvent(decision.group, 'WARNED', 'INACTIVE_FREE_ACCOUNT', currentMs, deleteAfterMs);
        }
        await sendNotice({ userId, stage: 'warning', reason: 'INACTIVE_FREE_ACCOUNT', setNumber: lead.decision.group.setNumber });
      }
      if (inactiveRemovals.length > 0) {
        await sendNotice({
          userId, stage: 'removed', reason: 'INACTIVE_FREE_ACCOUNT', setNumber: inactiveRemovals[0]!.group.setNumber
        });
      }
    };
    try {
      await decideGroups(decisions, currentMs, setCache, inactiveWarnings, inactiveRemovals);
    } finally {
      await finishInactiveNotices();
    }
  };

  // Warns or deletes each group as its condition requires (see the file
  // comment). INACTIVE_FREE_ACCOUNT notices are collected for one push.
  const decideGroups = async (
    decisions: GroupDecision[],
    currentMs: number,
    setCache: { sets?: Awaited<ReturnType<CleanupStore['listAccountSets']>> },
    inactiveWarnings: PendingInactiveWarning[],
    inactiveRemovals: GroupDecision[]
  ) => {
    for (const decision of decisions) {
      if (isPaused() || stopped) return;
      const { condition, group } = decision;
      const { userId } = group;
      if (!condition) continue;
      const due = currentMs >= condition.deadlineMs;
      const warned = decision.warnedAtMs !== undefined;
      // Nothing visible goes with a group without profiles: no warning. A
      // group already warned keeps its full 48 hours even if it now reads
      // empty, so a passing empty read never shortens the wait.
      const warningRequired = decision.profiles.length > 0 || warned;
      const warningAgeMs = warned ? currentMs - decision.warnedAtMs! : -1;

      if (!warningRequired || warned) {
        if (!due || (warned && warningAgeMs < cleanupWarningMinimumAgeMs)) continue;
        if (dryRun) {
          logDryRun('delete', decision);
          continue;
        }
        let removed: boolean;
        try {
          removed = await removeGroup(decision);
        } catch (error) {
          if (error instanceof PostProxyGroupSkippedError) {
            reportSkippedGroup(error);
            continue;
          }
          throw error;
        }
        if (!removed) continue;
        counts.removed += 1;
        await recordEvent(group, 'REMOVED', condition.reason, currentMs);
        if (!warningRequired) continue;
        if (condition.reason === 'INACTIVE_FREE_ACCOUNT') {
          inactiveRemovals.push(decision);
          continue;
        }
        await sendNotice({
          userId, stage: 'removed', reason: condition.reason, setNumber: group.setNumber,
          setName: await setNameOf(userId, group.setNumber, setCache)
        });
        continue;
      }

      if (currentMs < condition.deadlineMs - cleanupWarningLeadDays * dayMs) continue;
      if (dryRun) {
        logDryRun('warn', decision, due ? { overdue: true } : {});
        continue;
      }
      const deleteAfterMs = Math.max(condition.deadlineMs, currentMs + cleanupWarningMinimumAgeMs);
      if (condition.reason === 'INACTIVE_FREE_ACCOUNT') {
        inactiveWarnings.push({ decision, deleteAfterMs });
        continue;
      }
      // Stored before the push: of two instances only the one that stored it
      // sends it, and the app lists it even when the push never arrives.
      if (!await storeWarning(group, condition.reason, currentMs, deleteAfterMs)) continue;
      counts.warned += 1;
      await recordEvent(group, 'WARNED', condition.reason, currentMs, deleteAfterMs);
      await sendNotice({
        userId, stage: 'warning', reason: condition.reason, setNumber: group.setNumber,
        setName: await setNameOf(userId, group.setNumber, setCache)
      });
    }
  };

  // One owner inside its lifetime; an owner being deleted is skipped (the
  // deletion removes its groups). Provider-wide PostProxy failures end the
  // whole run; anything else is reported and the run moves on.
  const runOwner = async (userId: string) => {
    try {
      await runWithOwnerLifetime(userId, async () => {
        try {
          await assertOwnerActive(userId);
        } catch (error) {
          if (isOwnerUnavailableError(error)) return;
          throw error;
        }
        await checkOwner(userId);
      });
    } catch (error) {
      if (error instanceof PostProxyCleanupUnavailableError) throw error;
      if (!isOwnerUnavailableError(error)) reportMonitoringError(error, { operation: 'postproxy.groupCleanup' });
    }
  };

  const sweepOnce = async () => {
    if (isPaused()) return;
    const startCursor = await readCursor();
    const rows = await store.listPostProxyGroupsForCleanup({
      limit, ...(startCursor !== undefined ? { afterUserId: startCursor } : {})
    });
    const owners = [...new Set(rows.map((row) => row.userId))];
    // The last owner checked in full; the next run resumes after it.
    let lastChecked = startCursor;
    let completed = true;
    for (const userId of owners) {
      if (isPaused() || stopped) {
        completed = false;
        break;
      }
      try {
        await runOwner(userId);
      } catch (error) {
        // PostProxy is unavailable for everyone: the next run starts again
        // at this owner.
        await saveCursor(lastChecked);
        reportMonitoringError(error, { operation: `postproxy.groupCleanup.${(error as PostProxyCleanupUnavailableError).operation}` });
        console.error('PostProxy group cleanup stopped', { code: 'SOCIAL_GROUP_CLEANUP_PROVIDER_UNAVAILABLE' });
        return;
      }
      // An owner left part way (paused or stopped) is checked again next run.
      if (isPaused() || stopped) {
        completed = false;
        break;
      }
      lastChecked = userId;
    }
    if (!completed) {
      await saveCursor(lastChecked);
      return;
    }
    // A short batch ends the cycle; the next run starts from the first owner.
    await saveCursor(rows.length >= limit ? owners.at(-1) : undefined);
  };

  const runOnce = (): Promise<void> => {
    if (activeRun) return activeRun;
    activeRun = (async () => {
      counts = { warned: 0, removed: 0, skipped: 0 };
      try {
        await sweepOnce();
      } catch (error) {
        reportMonitoringError(error, { operation: 'postproxy.groupCleanup' });
      }
      // Counts only: never owners, sets or account names.
      if (counts.warned > 0 || counts.removed > 0 || counts.skipped > 0) {
        console.log('PostProxy group cleanup', { warned: counts.warned, removed: counts.removed, skipped: counts.skipped });
      }
    })().finally(() => { activeRun = undefined; });
    return activeRun;
  };

  const stop = () => {
    stopped = true;
    if (firstRun) {
      clearTimeout(firstRun);
      firstRun = undefined;
    }
    if (interval) {
      clearInterval(interval);
      interval = undefined;
    }
  };

  return {
    start: () => {
      if (interval) return;
      stopped = false;
      // Unreferenced, so these timers never keep the process alive on their own.
      firstRun = setTimeout(() => {
        firstRun = undefined;
        void runOnce();
      }, firstRunDelayMs);
      firstRun.unref();
      interval = setInterval(() => { void runOnce(); }, intervalMs);
      interval.unref();
    },
    stop,
    drain: async () => {
      stop();
      await activeRun;
    },
    runOnce
  };
};
