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
 *   days. Activity is the later of User.lastActiveAt (updatedAt while unset)
 *   and the member's newest post. Every group of the member.
 * - Rule 4, a bought extra set lapses: comes with paid extra sets (step 5).
 *   Until then a lapsed set reads as locked and follows rule 2.
 * - Rule 5, CONNECTIONS_UNHEALTHY: no profile of the group is active and
 *   saved as one of the set's connections (all expired, inactive or gone, or
 *   none at all) for more than 14 days.
 *
 * A warning push goes out 3 days before the deadline, and a group is deleted
 * only once its deadline has passed and its warning is at least 48 hours old,
 * so nobody loses a set without a warning, even after downtime. A group with
 * no profile at all is deleted without a warning (nothing visible goes). The
 * warning is withdrawn as soon as its condition stops (renewal, reconnect,
 * activity). Deleting a group: PostProxy first (`not_found` is fine), then the
 * set's waiting PostProxy posts fail as for a disconnected account, then the
 * local group record, the set's PostProxy connections and its pending connect
 * attempt go (the set's name stays), then one push. A PostProxy failure stops
 * the run before anything local changes; the next run tries again.
 *
 * Hourly and in-process, for a bounded batch of groups (resuming after the
 * last owner checked), one owner at a time inside its owner lifetime. Owners
 * being deleted are skipped. Every step can repeat safely. `dry_run` keeps
 * the condition timestamps (so its log is meaningful) but sends nothing,
 * deletes nothing and never records a warning.
 */

// Rule 2 scope. The owner approved "delete after 7 days" when a paid plan
// ends; the plan's reading (told to the owner, may still change) is that only
// sets above the new plan's limit go, and the main set then follows rule 3.
// 'every_set' deletes every set of a member whose paid plan ended (BASIC now,
// paid subscription on record) after the same grace; it needs
// `readEndedPaidPlan`, which app.ts wires.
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

const dayMs = 24 * 60 * 60 * 1000;
// More groups than one member can hold; reads one owner's groups at once.
const maxGroupsPerOwner = 50;

export type PostProxyGroupCleanupSweeper = {
  start: () => void;
  stop: () => void;
  drain: () => Promise<void>;
  runOnce: () => Promise<void>;
};

type CleanupStore = Required<Pick<SocialConnectionStore,
  'listPostProxyGroupsForCleanup' | 'updatePostProxyGroupCleanup' | 'removePostProxyGroupSet'>> &
  Pick<SocialConnectionStore, 'listConnections' | 'listAccountSets'>;

// PostProxy refused or could not be reached: the run stops untouched.
class PostProxyCleanupUnavailableError extends Error {
  constructor(readonly operation: string, readonly providerError: unknown) {
    super(`PostProxy ${operation} failed during group cleanup`);
    this.name = 'PostProxyCleanupUnavailableError';
  }
}

const isPostProxyError = (error: unknown) =>
  error instanceof PostProxyApiError || error instanceof PostProxyRequestError;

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

export const createPostProxyGroupCleanupSweeper = ({
  mode,
  client,
  store,
  userStore,
  postStore,
  cancelPendingPlatformPosts,
  notify,
  readOwnerPlan,
  readEndedPaidPlan,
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
  client: Pick<PostProxyClient, 'listProfiles' | 'deleteProfileGroup'>;
  store: CleanupStore;
  userStore: Pick<UserStore, 'readActivity'>;
  postStore: Pick<PostStore, 'list'>;
  cancelPendingPlatformPosts: CancelPendingPlatformPosts;
  notify?: NotifySocialAccountSetCleanup;
  // Missing (local mock plans from a request header) turns rules 2 and 3 off.
  readOwnerPlan?: ReadOwnerPlan;
  // True when the member's subscription on record is a paid plan that ended.
  // Only the 'every_set' scope reads it.
  readEndedPaidPlan?: (userId: string) => Promise<boolean>;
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
  let cursor: string | undefined;
  let firstRun: ReturnType<typeof setTimeout> | undefined;
  let interval: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<void> | undefined;
  let stopped = false;
  let counts = { warned: 0, removed: 0 };

  const nowMs = () => now().getTime();
  const iso = (ms: number) => new Date(ms).toISOString();

  // How many of the member's ranked sets rule 2 keeps; undefined turns rule 2
  // off. With multiple accounts switched off no set counts as locked: the
  // switch is a launch control, not a plan limit.
  const readKeptSets = async (userId: string, plan: SubscriptionPlan | undefined) => {
    if (!plan) return undefined;
    if (scope === 'every_set' && plan === 'BASIC' && readEndedPaidPlan && await readEndedPaidPlan(userId)) return 0;
    if (!multiAccountEnabled) return undefined;
    return readSocialAccountSetLimit(plan, true);
  };

  // Rule 3: the time the inactivity deadline counts from, for BASIC members.
  const readLastActivityMs = async (userId: string): Promise<number | undefined> => {
    if (!userStore.readActivity) return undefined;
    const activity = await userStore.readActivity(userId);
    if (!activity) return undefined;
    const [latestPost] = await postStore.list({ userId, limit: 1 });
    const times = [activity.lastActiveAt ?? activity.updatedAt, latestPost?.userId === userId ? latestPost.createdAt : undefined]
      .map((value) => value === undefined ? Number.NaN : Date.parse(value))
      .filter(Number.isFinite);
    return times.length > 0 ? Math.max(...times) : undefined;
  };

  // A group PostProxy no longer has lists as empty.
  const listGroupProfiles = async (groupId: string) => {
    try {
      return await client.listProfiles({ groupId });
    } catch (error) {
      if (error instanceof PostProxyApiError && error.kind === 'not_found') return [];
      if (isPostProxyError(error)) throw new PostProxyCleanupUnavailableError('listProfiles', error);
      throw error;
    }
  };

  const writePatch = async (group: PostProxyGroupCleanupRecord, patch: PostProxyGroupCleanupPatch) => {
    if (Object.keys(patch).length === 0) return;
    await store.updatePostProxyGroupCleanup({
      userId: group.userId, setNumber: group.setNumber, groupId: group.groupId, patch
    });
  };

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
  // local rows. Returns false when the local record changed meanwhile.
  const removeGroup = async (decision: GroupDecision) => {
    const { group, setConnections } = decision;
    try {
      await client.deleteProfileGroup(group.groupId);
    } catch (error) {
      if (isPostProxyError(error)) throw new PostProxyCleanupUnavailableError('deleteProfileGroup', error);
      throw error;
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
    const keptSets = await readKeptSets(userId, plan);
    const lastActivityMs = plan === 'BASIC' ? await readLastActivityMs(userId) : undefined;

    const decisions: GroupDecision[] = [];
    for (const group of groups) {
      if (isPaused() || stopped) return;
      const profiles = await listGroupProfiles(group.groupId);
      const setConnections = connections.filter((connection) =>
        readConnectionSetNumber(connection) === group.setNumber && readConnectionProvider(connection) === 'POSTPROXY');
      const healthy = profiles.some((profile) => profile.status === 'active' &&
        setConnections.some((connection) => connection.postPeerAccountId === profile.id));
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
      if (lastActivityMs !== undefined) {
        conditions.push({
          reason: 'INACTIVE_FREE_ACCOUNT', sinceMs: lastActivityMs,
          deadlineMs: lastActivityMs + inactiveFreeAccountDays * dayMs
        });
      }

      const patch: PostProxyGroupCleanupPatch = {};
      if (locked && !group.lockedSince) patch.lockedSince = iso(currentMs);
      if (!locked && group.lockedSince) patch.lockedSince = null;
      if (!healthy && !group.unhealthySince) patch.unhealthySince = iso(currentMs);
      if (healthy && group.unhealthySince) patch.unhealthySince = null;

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
      }
      const condition = warnedCondition ?? [...conditions].sort((left, right) =>
        left.deadlineMs - right.deadlineMs ||
        reasonOrder.indexOf(left.reason) - reasonOrder.indexOf(right.reason))[0];
      await writePatch(group, patch);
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
    const inactiveWarnings: GroupDecision[] = [];
    const inactiveRemovals: GroupDecision[] = [];
    // Sends the member's one inactive-account warning or removal notice, also
    // when a PostProxy failure ends the loop part way.
    const finishInactiveNotices = async () => {
      if (inactiveWarnings.length > 0) {
        const first = inactiveWarnings[0]!.group;
        await notify?.({ userId, stage: 'warning', reason: 'INACTIVE_FREE_ACCOUNT', setNumber: first.setNumber });
        for (const { group } of inactiveWarnings) {
          await writePatch(group, { cleanupWarnedAt: iso(currentMs), cleanupWarnReason: 'INACTIVE_FREE_ACCOUNT' });
          counts.warned += 1;
        }
      }
      if (inactiveRemovals.length > 0) {
        await notify?.({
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
    inactiveWarnings: GroupDecision[],
    inactiveRemovals: GroupDecision[]
  ) => {
    for (const decision of decisions) {
      if (isPaused() || stopped) return;
      const { condition, group } = decision;
      const { userId } = group;
      if (!condition) continue;
      // Nothing visible goes with a group without profiles: no warning.
      const warningRequired = decision.profiles.length > 0;
      const due = currentMs >= condition.deadlineMs;
      const warned = decision.warnedAtMs !== undefined;
      const warningAgeMs = warned ? currentMs - decision.warnedAtMs! : -1;

      if (!warningRequired || warned) {
        if (!due || (warningRequired && warningAgeMs < cleanupWarningMinimumAgeMs)) continue;
        if (dryRun) {
          logDryRun('delete', decision);
          continue;
        }
        if (!await removeGroup(decision)) continue;
        counts.removed += 1;
        if (!warningRequired) continue;
        if (condition.reason === 'INACTIVE_FREE_ACCOUNT') {
          inactiveRemovals.push(decision);
          continue;
        }
        await notify?.({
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
      if (condition.reason === 'INACTIVE_FREE_ACCOUNT') {
        inactiveWarnings.push(decision);
        continue;
      }
      await notify?.({
        userId, stage: 'warning', reason: condition.reason, setNumber: group.setNumber,
        setName: await setNameOf(userId, group.setNumber, setCache)
      });
      await writePatch(group, { cleanupWarnedAt: iso(currentMs), cleanupWarnReason: condition.reason });
      counts.warned += 1;
    }
  };

  // One owner inside its lifetime; an owner being deleted is skipped (the
  // deletion removes its groups). PostProxy failures end the whole run.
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
    const startCursor = cursor;
    const rows = await store.listPostProxyGroupsForCleanup({
      limit, ...(startCursor !== undefined ? { afterUserId: startCursor } : {})
    });
    const owners = [...new Set(rows.map((row) => row.userId))];
    for (const userId of owners) {
      if (isPaused() || stopped) return;
      try {
        await runOwner(userId);
      } catch (error) {
        // The next run starts again from this owner.
        cursor = startCursor;
        reportMonitoringError(error, { operation: `postproxy.groupCleanup.${(error as PostProxyCleanupUnavailableError).operation}` });
        console.error('PostProxy group cleanup stopped', { code: 'SOCIAL_GROUP_CLEANUP_PROVIDER_UNAVAILABLE' });
        return;
      }
    }
    // A short batch ends the cycle; the next run starts from the first owner.
    cursor = rows.length >= limit ? owners.at(-1) : undefined;
  };

  const runOnce = (): Promise<void> => {
    if (activeRun) return activeRun;
    activeRun = (async () => {
      counts = { warned: 0, removed: 0 };
      try {
        await sweepOnce();
      } catch (error) {
        reportMonitoringError(error, { operation: 'postproxy.groupCleanup' });
      }
      // Counts only: never owners, sets or account names.
      if (counts.warned > 0 || counts.removed > 0) {
        console.log('PostProxy group cleanup', { warned: counts.warned, removed: counts.removed });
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
