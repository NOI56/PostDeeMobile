import type {
  PlatformPublishStore,
  ProviderPublishRow,
  ProviderPublishStore
} from '../platformPublishes/platformPublishStore.js';
import { readEffectivePlatformCaption } from '../posts/platformSettings.js';
import type { Platform, QueuedPost } from '../posts/postStore.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { readPlatformSettingsForPublish } from '../../workers/platformDeliveryOutcome.js';
import {
  PostProxyApiError,
  PostProxyRequestError,
  type PostProxyClient,
  type PostProxyUpdatePostInput
} from './postProxyClient.js';
import { owePostProxyDelete, type PostProxyPendingDeleteStore } from './postProxyPendingDeleteStore.js';
import { buildPostProxyPlatformParameters } from './postProxyPostMapping.js';
import {
  describePostProxyError,
  postProxyPostLostMessage,
  postProxyResultCheckDelayMs,
  type SettlePostProxyPost
} from './postProxyPublishing.js';

/**
 * Keeps PostProxy's copy of a waiting post in step with local changes
 * (posts with publishProvider POSTPROXY). PostProxy holds the schedule, so a
 * local change that PostProxy did not take would publish the old version.
 *
 * - Rows PostProxy accepted (providerPostId set) are changed at PostProxy
 *   first; a PostProxy failure throws before the local change.
 * - Rows still only in our outbox change locally. After the local change they
 *   move to the next generation, so a create already in flight with the old
 *   values can no longer be recorded: the outbox deletes it at PostProxy and
 *   creates the row again from the current post. A row the outbox accepted
 *   in between is changed at PostProxy afterwards.
 * - PostProxy accepts PATCH only until 5 minutes before the post's time.
 *   Routes close edits 6 minutes before (`isPostProxyEditWindowOpen`) and
 *   cancels 5 minutes before (`isPostProxyCancelWindowOpen`).
 *
 * - A PostProxy delete that fails while the local change goes on anyway
 *   ('continue' hooks, a create recorded after the local change) is owed
 *   and retried by the outbox until PostProxy confirms
 *   (postProxyPendingDeleteStore).
 *
 * Callers hold the post's route locks; PostProxy calls never delete anything
 * on the social platform.
 *
 * Direct TikTok rows (deliveryProvider 'TIKTOK', TIKTOK_PUBLISHER=direct)
 * never reach PostProxy. Before TikTok accepted them they change locally only
 * (a new generation, due at the post's current time, so an init already in
 * flight never uploads); once TikTok accepted one it cannot change, since
 * TikTok has no cancel: edits, reschedules, publish now and cancels that
 * would touch it are refused (PostProxyChangeRefusedError), hooks that go on
 * anyway ('continue') leave it to the TikTok runner, and failWaitingRows
 * skips it.
 */

export const postProxyEditWindowMinutes = 6;
export const postProxyCancelWindowMinutes = 5;

// Open while the post's time is more than 6 minutes away. A post without a
// time (publish now) is already going out.
export const isPostProxyEditWindowOpen = (scheduledAt: string | undefined, now: Date) =>
  scheduledAt !== undefined && Date.parse(scheduledAt) - now.getTime() > postProxyEditWindowMinutes * 60_000;

export const isPostProxyCancelWindowOpen = (scheduledAt: string | undefined, now: Date) =>
  scheduledAt !== undefined && Date.parse(scheduledAt) - now.getTime() > postProxyCancelWindowMinutes * 60_000;

/** PostProxy refused the change (422): the post is too close to its time. */
export class PostProxyChangeRefusedError extends Error {
  constructor() {
    super('PostProxy no longer accepts changes to this post');
    this.name = 'PostProxyChangeRefusedError';
  }
}

/** PostProxy could not be reached or answered with a passing error. */
export class PostProxyChangeUnavailableError extends Error {
  constructor() {
    super('PostProxy is temporarily unavailable');
    this.name = 'PostProxyChangeUnavailableError';
  }
}

// What a hook does when PostProxy cannot delete a waiting post: 'throw'
// keeps the local rows (try again later); 'continue' finishes locally anyway,
// for hooks whose PostProxy profile or group is already gone.
export type ProviderFailurePolicy = 'throw' | 'continue';

export type PostProxyPostSync = {
  // True when PostProxy holds at least one still-waiting platform of the post.
  hasAcceptedRows: (postId: string) => Promise<boolean>;
  // Deletes the platform's post at PostProxy (when it was accepted; never on
  // the social platform) and its waiting row. 'not_waiting' when the row is
  // missing or already final, so nothing changed.
  cancelPlatformPublish: (input: { postId: string; platform: Platform }) => Promise<'cancelled' | 'not_waiting'>;
  // Sends the caption, YouTube title and schedule of `post` to every
  // accepted platform row, and moves its result check to the new time.
  updateScheduledPosts: (input: { post: QueuedPost }) => Promise<void>;
  // Caption edit and reschedule: PostProxy first (accepted rows), then
  // `commit` (the local compare-and-set). Undefined when the commit lost;
  // PostProxy is then put back to `previous`.
  changeWaitingPost: (input: {
    previous: QueuedPost;
    next: QueuedPost;
    commit: () => Promise<QueuedPost | undefined>;
  }) => Promise<QueuedPost | undefined>;
  // Publish now: accepted rows are deleted at PostProxy, then `commit`, then
  // every waiting row is created again by the outbox without scheduled_at.
  publishNow: (input: {
    post: QueuedPost;
    commit: () => Promise<QueuedPost | undefined>;
  }) => Promise<QueuedPost | undefined>;
  // Delete of a post a platform already received (isDeliveredRow): undefined
  // when none did, so the post may be removed (cancelPost). Otherwise the
  // post and its results stay: its still-waiting platforms are cancelled like
  // failWaitingRows (PostProxy first for accepted rows; their units go back)
  // and the post is settled. Refuses (PostProxyChangeRefusedError) a sent
  // direct TikTok row before changing anything.
  keepDeliveredPost: (input: { post: QueuedPost }) => Promise<{ cancelledPlatforms: Platform[] } | undefined>;
  // Delete/cancel: accepted rows are deleted at PostProxy, then `remove`
  // (the local delete and its refund). False without any change when a
  // platform already received the post (see keepDeliveredPost).
  cancelPost: (input: {
    post: QueuedPost;
    remove: () => Promise<boolean>;
    onProviderFailure?: ProviderFailurePolicy;
  }) => Promise<boolean>;
  // One platform leaves a waiting post: PostProxy first, then `remove`
  // (the local removal), then the waiting row. Undefined without any change
  // when that platform already received the post.
  removePlatform: (input: {
    post: QueuedPost;
    platform: Platform;
    remove: () => Promise<QueuedPost | undefined>;
    onProviderFailure?: ProviderFailurePolicy;
  }) => Promise<QueuedPost | undefined>;
  // Hooks and the schedule guard: the waiting rows of `platforms` are
  // deleted at PostProxy and become FAILED with `errorMessage`; the post is
  // then settled once (status and push). `refundable`: nothing reached the
  // social platform, so each platform's unit goes back. Returns the rows
  // failed here.
  failWaitingRows: (input: {
    post: QueuedPost;
    platforms: Platform[];
    errorMessage: string;
    lastError: string;
    onProviderFailure: ProviderFailurePolicy;
    refundable: boolean;
  }) => Promise<number>;
};

const isPostProxyError = (error: unknown) =>
  error instanceof PostProxyApiError || error instanceof PostProxyRequestError;

// An update never sends the first comment (2026-12-17): PostProxy merges
// `platforms` on an update into the post's stored parameters, so the comment
// sent at create stays, and resending it only risks a 422.
const withoutFirstComment = ({ first_comment: _firstComment, ...parameters }: Record<string, unknown>) =>
  parameters;

const isTikTokRow = (row: ProviderPublishRow) => row.deliveryProvider === 'TIKTOK';
// A direct TikTok row TikTok accepted: it can no longer change.
const isSentTikTokRow = (row: ProviderPublishRow) => isTikTokRow(row) && Boolean(row.providerPostId);
// PostProxy holds this row.
const isPostProxyAccepted = (row: ProviderPublishRow) => !isTikTokRow(row) && Boolean(row.providerPostId);
// The platform received the post, or failed with its unit kept (its
// failure may have reached the social platform). Such a post is a delivery
// record: removing it, or this platform from it, would hide that result and
// return a unit that was used.
const isDeliveredRow = (row: ProviderPublishRow) =>
  row.status === 'PUBLISHED' || (row.status === 'FAILED' && !row.refundable);

// Cancelling waiting platforms of a post that stays.
const keptPostCancelMessage = postProxyPostLostMessage;
const keptPostCancelLastError = 'cancelled: the member deleted the post after another platform received it';

export const createPostProxyPostSync = ({
  client,
  platformPublishStore,
  settlePost,
  pendingDeletes,
  now = () => new Date()
}: {
  client: Pick<PostProxyClient, 'deletePost' | 'updatePost'>;
  platformPublishStore: PlatformPublishStore;
  // Settles a post once its platforms are final (failWaitingRows). Without it
  // the post status waits for the outbox's recovery pass.
  settlePost?: SettlePostProxyPost;
  // Deletes owed after a failure (retried by the outbox).
  pendingDeletes?: PostProxyPendingDeleteStore;
  now?: () => Date;
}): PostProxyPostSync => {
  const provider: ProviderPublishStore | undefined = platformPublishStore.provider;
  if (!provider) throw new Error('PostProxy post sync requires a platform publish store with provider state');

  const nowIso = () => now().toISOString();
  // The local change goes on without PostProxy's delete: owe it.
  const oweDelete = (providerPostId: string, error: unknown) =>
    owePostProxyDelete(pendingDeletes, { providerPostId, now: nowIso(), lastError: describePostProxyError(error) });
  const waitingRows = async (postId: string) =>
    (await provider.listForPost(postId)).filter((row) => row.status === 'PENDING');
  const currentRow = async (postId: string, platform: Platform) =>
    (await provider.listForPost(postId)).find((row) => row.platform === platform);

  // PostProxy's 422 means the post can no longer change; every other PostProxy
  // error passes. Errors from our own code are rethrown as they are.
  const mapChangeError = (error: unknown): never => {
    if (error instanceof PostProxyApiError && error.kind === 'validation') throw new PostProxyChangeRefusedError();
    if (isPostProxyError(error)) throw new PostProxyChangeUnavailableError();
    throw error;
  };

  const buildUpdate = (post: QueuedPost, platform: Platform): PostProxyUpdatePostInput => {
    const settings = readPlatformSettingsForPublish({ platform, platformSettings: post.platformSettings });
    const body = readEffectivePlatformCaption(post.caption, platform, settings) ?? '';
    return {
      body,
      ...(post.scheduledAt ? { scheduledAt: post.scheduledAt } : {}),
      // The YouTube title lives in the platform parameters. Other platforms'
      // parameters do not change with a caption edit or a new time.
      ...(platform === 'YOUTUBE_SHORTS'
        ? { platforms: { youtube: withoutFirstComment(buildPostProxyPlatformParameters({ platform, caption: body, settings })) } }
        : {})
    };
  };

  // Sends one accepted row's current values. 'gone' when PostProxy no longer
  // has the post (the reconciler fails the row).
  const patchRow = async (row: ProviderPublishRow, post: QueuedPost): Promise<'patched' | 'gone'> => {
    try {
      await client.updatePost(row.providerPostId!, buildUpdate(post, row.platform));
      return 'patched';
    } catch (error) {
      if (error instanceof PostProxyApiError && error.kind === 'not_found') return 'gone';
      return mapChangeError(error);
    }
  };

  // The row is due at the post's (new) time.
  const moveResultCheck = async (row: ProviderPublishRow, post: QueuedPost) => {
    const dueMs = Math.max(Date.parse(post.scheduledAt ?? nowIso()), now().getTime());
    await provider.scheduleResultCheck({
      postId: post.id, platform: row.platform, providerPostId: row.providerPostId!,
      nextCheckAt: new Date(dueMs + postProxyResultCheckDelayMs).toISOString(),
      dueAt: new Date(dueMs).toISOString()
    });
  };

  // When a row created again from `post` is due: its time, or now.
  const dueAtFor = (post: QueuedPost) => post.scheduledAt ?? nowIso();
  // When a requeued row is tried next: a direct TikTok row waits for its due
  // time (nobody else holds it); a PostProxy row is created again at once.
  const nextAttemptFor = (row: ProviderPublishRow, dueAt: string | undefined) =>
    isTikTokRow(row) ? dueAt ?? row.providerDueAt ?? nowIso() : nowIso();
  const refuseSentTikTok = (rows: ProviderPublishRow[]) => {
    if (rows.some(isSentTikTokRow)) throw new PostProxyChangeRefusedError();
  };

  // Deletes one PostProxy post; already gone is fine.
  const deleteRemote = async (providerPostId: string) => {
    try {
      await client.deletePost(providerPostId);
    } catch (error) {
      if (isPostProxyError(error)) throw new PostProxyChangeUnavailableError();
      throw error;
    }
  };

  // Forgets deleted PostProxy posts so the outbox creates them again from the
  // stored post: after publish now (due now, `dueAt`), or when the local
  // change did not happen after all (due time unchanged).
  const requeueDeleted = async (rows: ProviderPublishRow[], dueAt?: string) => {
    for (const row of rows) {
      await provider.requeue({
        postId: row.postId, platform: row.platform, expectedProviderPostId: row.providerPostId!, nextAttemptAt: nowIso(),
        ...(dueAt ? { dueAt } : {})
      }).catch((error: unknown) => reportMonitoringError(error, { operation: 'postproxy.sync.requeue' }));
    }
  };

  // Puts PostProxy back after a refused or lost change. Best effort.
  const revert = async (rows: ProviderPublishRow[], previous: QueuedPost) => {
    for (const row of rows) {
      await patchRow(row, previous).catch((error: unknown) =>
        reportMonitoringError(error, { operation: 'postproxy.sync.revert' }));
    }
  };

  // A row the outbox accepted while the local change was committed may hold
  // the old values. `patch` sends the new ones; `recreate` (publish now, a
  // new time PATCH cannot express) deletes it so the outbox creates it again.
  const syncLateAcceptedRow = async (row: ProviderPublishRow, post: QueuedPost, mode: 'patch' | 'recreate') => {
    try {
      if (mode === 'patch') {
        await patchRow(row, post);
        await moveResultCheck(row, post);
        return;
      }
    } catch (error) {
      reportMonitoringError(error, { operation: 'postproxy.sync.latePatch' });
    }
    try {
      await deleteRemote(row.providerPostId!);
      await provider.requeue({
        postId: row.postId, platform: row.platform, expectedProviderPostId: row.providerPostId!, nextAttemptAt: nowIso(),
        dueAt: dueAtFor(post)
      });
    } catch (error) {
      // The row keeps its PostProxy post (the earlier version, which is not
      // duplicated) and its result check.
      reportMonitoringError(error, { operation: 'postproxy.sync.lateRecreate' });
    }
  };

  // After a committed change: every waiting row not handed over before the
  // change moves to the next generation (see the file comment), due at the
  // post's current time.
  const afterCommit = async (rowsBefore: ProviderPublishRow[], post: QueuedPost, mode: 'patch' | 'recreate') => {
    for (const before of rowsBefore) {
      if (before.providerPostId || !post.platforms.includes(before.platform)) continue;
      const moved = await provider.requeue({
        postId: post.id, platform: before.platform, expectedProviderPostId: null,
        nextAttemptAt: nextAttemptFor(before, dueAtFor(post)), dueAt: dueAtFor(post)
      });
      if (moved) continue;
      const current = await currentRow(post.id, before.platform);
      if (current?.status === 'PENDING' && current.providerPostId) {
        // TikTok took a direct row meanwhile: it can no longer change.
        if (isTikTokRow(current)) {
          reportMonitoringError(new Error('A direct TikTok row was sent during a change'), { operation: 'tiktok.sync.lateSend' });
          continue;
        }
        await syncLateAcceptedRow(current, post, mode);
      }
    }
  };

  // PostProxy deletes that failed during one 'continue' change.
  type FailedDeletes = Array<{ providerPostId: string; error: unknown }>;

  // Deletes one PostProxy post for a change that goes on even when PostProxy
  // fails ('continue'): the failure is collected in `failed`. 'throw' keeps
  // the error. True when PostProxy confirmed.
  const deleteForChange = async (
    providerPostId: string, onProviderFailure: ProviderFailurePolicy, failed: FailedDeletes
  ) => {
    try {
      await deleteRemote(providerPostId);
      return true;
    } catch (error) {
      if (onProviderFailure === 'throw') throw error;
      reportMonitoringError(error, { operation: 'postproxy.sync.cancelDelete' });
      failed.push({ providerPostId, error });
      return false;
    }
  };

  // Owes the failed deletes the local change has let go of: a PostProxy post
  // no waiting row names any more. One a row still waits on (the local
  // change did not happen) keeps publishing as scheduled.
  const oweUnreferenced = async (postId: string, failed: FailedDeletes) => {
    if (failed.length === 0) return;
    const waiting = new Set((await waitingRows(postId)).flatMap((row) => row.providerPostId ? [row.providerPostId] : []));
    for (const { providerPostId, error } of failed) {
      if (!waiting.has(providerPostId)) await oweDelete(providerPostId, error);
    }
  };

  // Fails one waiting row: PostProxy's post goes first when it was accepted.
  // A row the outbox accepts meanwhile is deleted at PostProxy as well.
  const failRow = async (
    row: ProviderPublishRow,
    { errorMessage, lastError, onProviderFailure, refundable }: {
      errorMessage: string; lastError: string; onProviderFailure: ProviderFailurePolicy; refundable: boolean;
    }
  ) => {
    // TikTok has a sent direct row: the TikTok runner finishes it.
    if (isSentTikTokRow(row)) return false;
    const failed: FailedDeletes = [];
    try {
      if (row.providerPostId) await deleteForChange(row.providerPostId, onProviderFailure, failed);
      const outcome = { status: 'FAILED' as const, errorMessage };
      if (await provider.complete({
        postId: row.postId, platform: row.platform, outcome, lastError, refundable,
        expectedProviderPostId: row.providerPostId ?? null
      })) return true;
      const current = await currentRow(row.postId, row.platform);
      if (current?.status !== 'PENDING' || !current.providerPostId || current.providerPostId === row.providerPostId ||
          isTikTokRow(current)) {
        return false;
      }
      await deleteForChange(current.providerPostId, onProviderFailure, failed);
      return await provider.complete({
        postId: row.postId, platform: row.platform, outcome, lastError, refundable,
        expectedProviderPostId: current.providerPostId
      });
    } finally {
      await oweUnreferenced(row.postId, failed);
    }
  };

  return {
    hasAcceptedRows: async (postId) =>
      (await provider.listForPost(postId)).some((row) => row.status === 'PENDING' && Boolean(row.providerPostId)),

    cancelPlatformPublish: async ({ postId, platform }) => {
      const row = await currentRow(postId, platform);
      if (!row || row.status !== 'PENDING') return 'not_waiting';
      refuseSentTikTok([row]);
      // 'not_found' is fine: PostProxy no longer has it.
      if (isPostProxyAccepted(row)) await client.deletePost(row.providerPostId!);
      // A row the outbox accepted meanwhile is not removed here; the outbox
      // deletes a post it could not record (see sendRow).
      return await provider.deletePending({
        postId, platform, expectedProviderPostId: row.providerPostId ?? null
      }) ? 'cancelled' : 'not_waiting';
    },

    updateScheduledPosts: async ({ post }) => {
      const rows = (await waitingRows(post.id)).filter((row) =>
        isPostProxyAccepted(row) && post.platforms.includes(row.platform));
      for (const row of rows) {
        if (await patchRow(row, post) === 'patched') await moveResultCheck(row, post);
      }
    },

    changeWaitingPost: async ({ previous, next, commit }) => {
      const rowsBefore = await waitingRows(previous.id);
      refuseSentTikTok(rowsBefore.filter((row) => next.platforms.includes(row.platform)));
      const accepted = rowsBefore.filter((row) => isPostProxyAccepted(row) && next.platforms.includes(row.platform));
      const patched: ProviderPublishRow[] = [];
      for (const row of accepted) {
        try {
          if (await patchRow(row, next) === 'patched') patched.push(row);
        } catch (error) {
          await revert(patched, previous);
          throw error;
        }
      }
      let committed: QueuedPost | undefined;
      try {
        committed = await commit();
      } finally {
        if (!committed) await revert(patched, previous);
      }
      if (!committed) return undefined;
      for (const row of patched) await moveResultCheck(row, committed);
      await afterCommit(rowsBefore, committed, 'patch');
      return committed;
    },

    publishNow: async ({ post, commit }) => {
      const rowsBefore = await waitingRows(post.id);
      refuseSentTikTok(rowsBefore);
      const deleted: ProviderPublishRow[] = [];
      for (const row of rowsBefore.filter(isPostProxyAccepted)) {
        try {
          await deleteRemote(row.providerPostId!);
        } catch (error) {
          // The local post keeps its time; recreate what was deleted.
          await requeueDeleted(deleted);
          throw error;
        }
        deleted.push(row);
      }
      let committed: QueuedPost | undefined;
      try {
        committed = await commit();
      } finally {
        // Created again by the outbox: without scheduled_at and due now after
        // the commit, with the unchanged time when the commit lost or failed.
        await requeueDeleted(deleted, committed ? nowIso() : undefined);
      }
      if (!committed) return undefined;
      await afterCommit(rowsBefore, committed, 'recreate');
      return committed;
    },

    keepDeliveredPost: async ({ post }) => {
      const rows = await provider.listForPost(post.id);
      if (!rows.some(isDeliveredRow)) return undefined;
      const waiting = rows.filter((row) => row.status === 'PENDING');
      refuseSentTikTok(waiting);
      const cancelledPlatforms: Platform[] = [];
      try {
        for (const row of waiting) {
          // Never sent, so each platform's unit goes back.
          if (await failRow(row, {
            errorMessage: keptPostCancelMessage, lastError: keptPostCancelLastError,
            onProviderFailure: 'throw', refundable: true
          })) cancelledPlatforms.push(row.platform);
        }
      } finally {
        // Also when nothing was waiting: a post whose platforms are all final
        // stops waiting now rather than at the settle sweep.
        if (settlePost) {
          await settlePost(post.id, post.userId)
            .catch((error: unknown) => reportMonitoringError(error, { operation: 'postproxy.sync.keepSettle' }));
        }
      }
      return { cancelledPlatforms };
    },

    cancelPost: async ({ post, remove, onProviderFailure = 'throw' }) => {
      // A platform already received the post: it is not removed (see
      // keepDeliveredPost), whatever the caller.
      if ((await provider.listForPost(post.id)).some(isDeliveredRow)) return false;
      const deleted: ProviderPublishRow[] = [];
      const failed: FailedDeletes = [];
      const deleteAccepted = async (row: ProviderPublishRow) => {
        try {
          if (await deleteForChange(row.providerPostId!, onProviderFailure, failed)) deleted.push(row);
        } catch (error) {
          await requeueDeleted(deleted);
          throw error;
        }
      };
      const rows = await waitingRows(post.id);
      // A sent direct TikTok row cannot be stopped: refused, unless the
      // change goes on anyway ('continue'), which leaves it to TikTok.
      if (onProviderFailure === 'throw') refuseSentTikTok(rows);
      for (const row of rows.filter(isPostProxyAccepted)) await deleteAccepted(row);
      // Rows still only in the outbox move to the next generation first, so
      // a create already in flight can no longer be recorded once the post
      // (and its rows) are gone: the outbox deletes it at PostProxy. A row
      // the outbox recorded meanwhile is deleted here like the others. A
      // direct TikTok row keeps waiting for its time, and an init in flight
      // never uploads.
      for (const row of rows.filter((candidate) => !candidate.providerPostId)) {
        if (await provider.requeue({
          postId: post.id, platform: row.platform, expectedProviderPostId: null,
          nextAttemptAt: nextAttemptFor(row, undefined)
        })) continue;
        const current = await currentRow(post.id, row.platform);
        if (current?.status === 'PENDING' && current.providerPostId) {
          if (isTikTokRow(current)) {
            if (onProviderFailure === 'throw') {
              await requeueDeleted(deleted);
              throw new PostProxyChangeRefusedError();
            }
            continue;
          }
          await deleteAccepted(current);
        }
      }
      let removed = false;
      try {
        removed = await remove();
      } finally {
        if (!removed) await requeueDeleted(deleted);
      }
      if (removed) {
        // The database deletes the rows with the post; the memory store does not.
        for (const row of await provider.listForPost(post.id)) {
          await provider.deletePending({ postId: post.id, platform: row.platform }).catch(() => false);
        }
      }
      // Only deletes the removal let go of are owed.
      await oweUnreferenced(post.id, failed);
      return removed;
    },

    removePlatform: async ({ post, platform, remove, onProviderFailure = 'throw' }) => {
      // Its result and its used unit stay with the post.
      if ((await provider.listForPost(post.id)).some((row) => row.platform === platform && isDeliveredRow(row))) {
        return undefined;
      }
      const failed: FailedDeletes = [];
      const row = (await waitingRows(post.id)).find((candidate) => candidate.platform === platform);
      if (row && onProviderFailure === 'throw') refuseSentTikTok([row]);
      const deleted = row && isPostProxyAccepted(row)
        ? await deleteForChange(row.providerPostId!, onProviderFailure, failed)
        : false;
      let updated: QueuedPost | undefined;
      try {
        updated = await remove();
      } finally {
        if (!updated && deleted && row) await requeueDeleted([row]);
      }
      if (updated && row &&
          !await provider.deletePending({ postId: post.id, platform, expectedProviderPostId: row.providerPostId ?? null })) {
        // Accepted by the outbox meanwhile: that post must not publish either.
        // The platform has left the post already, so this one always goes on.
        const current = await currentRow(post.id, platform);
        if (current?.status === 'PENDING' && current.providerPostId) {
          // TikTok has no cancel: only the row goes.
          if (!isTikTokRow(current)) await deleteForChange(current.providerPostId, 'continue', failed);
          await provider.deletePending({ postId: post.id, platform, expectedProviderPostId: current.providerPostId });
        }
      }
      // Only deletes the removal let go of are owed.
      await oweUnreferenced(post.id, failed);
      return updated;
    },

    failWaitingRows: async ({ post, platforms, errorMessage, lastError, onProviderFailure, refundable }) => {
      const selected = new Set(platforms);
      let failed = 0;
      try {
        for (const row of await waitingRows(post.id)) {
          if (!selected.has(row.platform)) continue;
          if (await failRow(row, { errorMessage, lastError, onProviderFailure, refundable })) failed += 1;
        }
      } finally {
        if (failed > 0) await settlePost?.(post.id, post.userId);
      }
      return failed;
    }
  };
};
