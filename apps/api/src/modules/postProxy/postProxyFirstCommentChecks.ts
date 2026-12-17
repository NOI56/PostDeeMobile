import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { readPlatformSettingsForPublish } from '../../workers/platformDeliveryOutcome.js';
import type { FirstCommentNoticeKind, NotifyFirstComment } from '../notifications/firstCommentNotifier.js';
import type {
  FirstCommentCheckRow,
  FirstCommentCheckStore,
  FirstCommentState
} from '../platformPublishes/firstCommentCheckStore.js';
import { automaticFirstCommentPlatforms } from '../posts/automaticFirstComment.js';
import type { Platform, PostStore, QueuedPost } from '../posts/postStore.js';
import type { AutomaticPlatform } from '../reminders/reminderChannels.js';
import {
  PostProxyApiError,
  PostProxyRequestError,
  isPostProxyKeyRefused,
  type PostProxyClient,
  type PostProxyComment
} from './postProxyClient.js';
import { postProxyPlatformByPlatform } from './postProxyPostMapping.js';

/**
 * Automatic first comment checks (2026-12-18). PostProxy posts a row's first
 * comment itself (`first_comment` on create) and sends no result for it, so
 * once the row is PUBLISHED PostDee reads the post's comments through
 * PostProxy's Comments API (`GET /api/posts/:id/comments?profile_id=`) and
 * looks for a comment whose text, with white space collapsed, is the first
 * comment's. PostProxy's reference does not say whether it lists its own
 * first comment as an outgoing comment (`published`, `failed`, ...) or only
 * as `synced` once fetched from the platform, so both count:
 *
 * - `published` or `synced`: POSTED. On TikTok it is then pinned
 *   (`POST .../comments/:id/pin`, asynchronous): PIN_REQUESTED, and the next
 *   look reads `platform_data.pinned` (true or absent: PINNED; false: pin
 *   again, at most 3 pin requests in all, then PIN_FAILED). A pin refused
 *   with a 4xx is PIN_FAILED at once; a passing failure is tried again.
 * - `failed`: NOT_POSTED, and the member is pushed. A failed comment that
 *   carries PostProxy's note (it may have been delivered after all) is
 *   treated as still in progress, so the member is never told to paste a
 *   comment that may be there.
 * - Still in progress, or not found: looked for again after 10, 15, 30 and
 *   60 minutes, then hourly, until 6 hours after publishing (TikTok: 48 hours,
 *   because TikTok adds the comment only after moderation). Then
 *   UNCONFIRMED, and the member is pushed to check.
 * - The list answers 404, 405, 422 or another refusal of this post or
 *   profile (comments not available, such as a TikTok profile connected
 *   before 2026-09-30): UNCHECKED, nothing shown, no push. A refused API key
 *   pauses PostProxy calls; 429, 5xx and network failures are tried again at
 *   the next gap (they count toward the deadline).
 *
 * Comments are read only to find the member's own; their text and authors
 * are never stored or logged. Each due row is claimed with a 10-minute lease
 * first, so two runs never check one row and a crashed check runs again.
 */

const minuteMs = 60_000;
const hourMs = 60 * minuteMs;

export const firstCommentFirstCheckDelayMs = 5 * minuteMs;
export const tikTokFirstCommentFirstCheckDelayMs = 15 * minuteMs;
// After check n (1-based) the next one is gaps[n - 1] later, then hourly.
export const firstCommentCheckGapsMs = [10 * minuteMs, 15 * minuteMs, 30 * minuteMs, 60 * minuteMs] as const;
export const firstCommentCheckWindowMs = 6 * hourMs;
export const tikTokFirstCommentCheckWindowMs = 48 * hourMs;
export const maxFirstCommentPinRequests = 3;
export const firstCommentCheckLeaseMs = 10 * minuteMs;
export const firstCommentListPageSize = 50;
export const firstCommentListMaxPages = 3;
// Comments PostProxy received from this long before it accepted the post.
export const firstCommentListLookbackMs = 10 * minuteMs;
// The PostProxy scheduler poll runs the checks at most this often.
export const postProxyFirstCommentCheckIntervalMs = 60_000;
const defaultChecksPerRun = 25;
const defaultConcurrentOwners = 4;

export const readFirstCommentFirstCheckAt = (platform: Platform, publishedAt: string) =>
  new Date(Date.parse(publishedAt) +
    (platform === 'TIKTOK' ? tikTokFirstCommentFirstCheckDelayMs : firstCommentFirstCheckDelayMs)).toISOString();

export const readFirstCommentDeadlineMs = (platform: Platform, publishedAtMs: number) =>
  publishedAtMs + (platform === 'TIKTOK' ? tikTokFirstCommentCheckWindowMs : firstCommentCheckWindowMs);

// The wait after `count` checks (or pin requests) made, at least one.
export const readFirstCommentGapMs = (count: number) =>
  firstCommentCheckGapsMs[Math.min(Math.max(count, 1), firstCommentCheckGapsMs.length) - 1]!;

// The automatic first comment PostProxy was sent for this platform of the
// post (postProxyPostMapping.ts), or undefined: not an automatic platform,
// none stored, or a TikTok inbox draft, which never carries one.
export const readAutomaticFirstComment = (
  post: Pick<QueuedPost, 'platformSettings'>,
  platform: Platform
): string | undefined => {
  if (!(automaticFirstCommentPlatforms as readonly Platform[]).includes(platform)) return undefined;
  const automatic = platform as AutomaticPlatform;
  const settings = readPlatformSettingsForPublish({ platform, platformSettings: post.platformSettings });
  if (automatic === 'TIKTOK' && settings.TIKTOK?.publishMode === 'INBOX_DRAFT') return undefined;
  const text = settings[automatic]?.firstComment;
  return text?.trim() ? text : undefined;
};

// The same text as the platform shows it: Unicode-composed, white space
// collapsed and trimmed.
export const normalizeCommentText = (value: string) => value.normalize('NFC').replace(/\s+/g, ' ').trim();

const isLive = (comment: PostProxyComment) => comment.status === 'published' || comment.status === 'synced';
const isFailed = (comment: PostProxyComment) => comment.status === 'failed' && !comment.providerNote;

// The best match: live first, then still in progress, then failed.
const pickMatch = (comments: PostProxyComment[], text: string) => {
  const wanted = normalizeCommentText(text);
  const rank = (comment: PostProxyComment) => (isLive(comment) ? 0 : isFailed(comment) ? 2 : 1);
  return comments
    .filter((comment) => comment.body !== null && normalizeCommentText(comment.body) === wanted)
    .sort((left, right) => rank(left) - rank(right))[0];
};

// How a PostProxy call failed, as far as the check cares.
type CallFailure = 'unavailable' | 'retry' | 'key_refused' | 'rate_limited';

const classifyFailure = (error: unknown, { operation }: { operation: string }): CallFailure => {
  if (isPostProxyKeyRefused(error)) return 'key_refused';
  if (error instanceof PostProxyApiError) {
    if (error.kind === 'rate_limited') return 'rate_limited';
    if (error.kind === 'unavailable' || error.kind === 'conflict') return 'retry';
    // An answer we cannot read will not change on its own; someone should look.
    if (error.kind === 'bad_response') reportMonitoringError(error, { operation });
    // 404, 405, 422, other 4xx and 403: comments are not available here.
    return 'unavailable';
  }
  if (error instanceof PostProxyRequestError) return 'retry';
  // A request built here was refused (programming error).
  reportMonitoringError(error, { operation });
  return 'unavailable';
};

type CheckOutcome = {
  state: FirstCommentState;
  checks: number;
  checkAt?: string;
  commentId?: string;
  notice?: FirstCommentNoticeKind;
};

type WithOwner = (userId: string, work: () => Promise<void>) => Promise<
  { status: 'done' } | { status: 'owner_unavailable' } | { status: 'error'; error: unknown }
>;

export type PostProxyFirstCommentChecks = {
  runOnce: () => Promise<void>;
};

export const createPostProxyFirstCommentChecks = ({
  client,
  store,
  postStore,
  notify,
  withOwner,
  isPaused,
  onKeyRefused,
  now = () => new Date(),
  checksPerRun = defaultChecksPerRun,
  maxConcurrentOwners = defaultConcurrentOwners
}: {
  client: Pick<PostProxyClient, 'listPostComments' | 'pinComment' | 'getPost'>;
  store: FirstCommentCheckStore;
  postStore: Pick<PostStore, 'findOwned'>;
  notify?: NotifyFirstComment;
  // Runs the work inside the owner's operation lifetime (account deletion
  // waits; an account being deleted is skipped). The work must not throw.
  withOwner: WithOwner;
  // PostProxy calls are paused (postProxyPublishing.ts).
  isPaused: () => boolean;
  // PostProxy refused our API key: pause every call.
  onKeyRefused: () => void;
  now?: () => Date;
  checksPerRun?: number;
  maxConcurrentOwners?: number;
}): PostProxyFirstCommentChecks => {
  const nowMs = () => now().getTime();
  const iso = (ms: number) => new Date(ms).toISOString();
  // A rate limit ends the run; the rows wait for their next gap.
  let rateLimited = false;

  const noteFailure = (failure: CallFailure) => {
    if (failure === 'key_refused') onKeyRefused();
    if (failure === 'rate_limited') rateLimited = true;
  };

  // Up to three pages of the post's comments (replies included), from a
  // little before PostProxy accepted the post, until `isEnough` says stop.
  const readComments = async (
    row: FirstCommentCheckRow,
    profileId: string,
    isEnough: (comments: PostProxyComment[]) => boolean
  ): Promise<{ ok: true; comments: PostProxyComment[] } | { ok: false; failure: CallFailure }> => {
    const acceptedMs = row.providerAcceptedAt ? Date.parse(row.providerAcceptedAt) : Number.NaN;
    const from = Number.isFinite(acceptedMs) ? iso(acceptedMs - firstCommentListLookbackMs) : undefined;
    const comments: PostProxyComment[] = [];
    for (let page = 1; page <= firstCommentListMaxPages; page += 1) {
      let result;
      try {
        result = await client.listPostComments({
          postId: row.providerPostId!, profileId, page, perPage: firstCommentListPageSize, ...(from ? { from } : {})
        });
      } catch (error) {
        return { ok: false, failure: classifyFailure(error, { operation: 'postproxy.firstComment.list' }) };
      }
      for (const comment of result.comments) comments.push(comment, ...comment.replies);
      if (isEnough(comments)) break;
      const pageSize = result.perPage && result.perPage > 0 ? result.perPage : firstCommentListPageSize;
      if (result.comments.length < pageSize || (result.total !== undefined && page * pageSize >= result.total)) break;
    }
    return { ok: true, comments };
  };

  // The profile that published the post: the account bound to it (its
  // PostProxy profile id), else the one PostProxy names for the post.
  const readProfileId = async (
    row: FirstCommentCheckRow,
    post: QueuedPost
  ): Promise<{ ok: true; profileId: string } | { ok: false; failure: CallFailure }> => {
    const bound = post.platformTargets?.[row.platform]?.accountId;
    if (bound) return { ok: true, profileId: bound };
    try {
      const remote = await client.getPost(row.providerPostId!);
      const profileId = remote.platforms
        .find((entry) => entry.platform === postProxyPlatformByPlatform[row.platform])?.profileId;
      return profileId ? { ok: true, profileId } : { ok: false, failure: 'unavailable' };
    } catch (error) {
      return { ok: false, failure: classifyFailure(error, { operation: 'postproxy.firstComment.post' }) };
    }
  };

  // Asks for a TikTok pin; `previous` pin requests were made before.
  const requestPin = async (
    row: FirstCommentCheckRow,
    profileId: string,
    commentId: string,
    previous: number
  ): Promise<CheckOutcome> => {
    const requests = previous + 1;
    try {
      const { accepted } = await client.pinComment({ postId: row.providerPostId!, commentId, profileId });
      if (accepted) {
        return { state: 'PIN_REQUESTED', checks: requests, commentId, checkAt: iso(nowMs() + readFirstCommentGapMs(requests)) };
      }
    } catch (error) {
      const failure = error instanceof PostProxyApiError && error.kind === 'bad_response'
        ? 'retry' : classifyFailure(error, { operation: 'postproxy.firstComment.pin' });
      if (failure === 'unavailable') return { state: 'PIN_FAILED', checks: requests, commentId };
      noteFailure(failure);
    }
    if (requests >= maxFirstCommentPinRequests) return { state: 'PIN_FAILED', checks: requests, commentId };
    return { state: 'POSTED', checks: requests, commentId, checkAt: iso(nowMs() + readFirstCommentGapMs(requests)) };
  };

  // CHECKING: one more look for the comment.
  const lookForComment = async (
    row: FirstCommentCheckRow,
    profileId: string,
    text: string,
    deadlineMs: number
  ): Promise<CheckOutcome> => {
    const checks = row.checks + 1;
    const waitOrGiveUp = (): CheckOutcome => nowMs() >= deadlineMs
      ? { state: 'UNCONFIRMED', checks, notice: 'UNCONFIRMED' }
      : { state: 'CHECKING', checks, checkAt: iso(Math.min(nowMs() + readFirstCommentGapMs(checks), deadlineMs)) };
    const read = await readComments(row, profileId, (comments) => {
      const match = pickMatch(comments, text);
      return match !== undefined && isLive(match);
    });
    if (!read.ok) {
      if (read.failure === 'unavailable') return { state: 'UNCHECKED', checks };
      noteFailure(read.failure);
      return waitOrGiveUp();
    }
    const match = pickMatch(read.comments, text);
    if (!match) return waitOrGiveUp();
    if (isFailed(match)) return { state: 'NOT_POSTED', checks, commentId: match.id, notice: 'NOT_POSTED' };
    if (!isLive(match)) return waitOrGiveUp();
    if (row.platform !== 'TIKTOK') return { state: 'POSTED', checks, commentId: match.id };
    // From here on `checks` counts pin requests.
    if (match.pinned === true) return { state: 'PINNED', checks: 0, commentId: match.id };
    return requestPin(row, profileId, match.id, 0);
  };

  // TikTok after the comment was found: read the pin, or pin again.
  const followPin = async (
    row: FirstCommentCheckRow,
    profileId: string,
    deadlineMs: number
  ): Promise<CheckOutcome> => {
    const commentId = row.commentId!;
    const read = await readComments(row, profileId, (comments) => comments.some((comment) => comment.id === commentId));
    if (!read.ok) {
      if (read.failure === 'unavailable' || nowMs() >= deadlineMs) return { state: 'POSTED', checks: row.checks, commentId };
      noteFailure(read.failure);
      return { state: row.state, checks: row.checks, commentId, checkAt: iso(nowMs() + readFirstCommentGapMs(row.checks)) };
    }
    const comment = read.comments.find((candidate) => candidate.id === commentId);
    // Gone from the list (deleted, or out of reach): it did go up.
    if (!comment) return { state: 'POSTED', checks: row.checks, commentId };
    if (comment.pinned === true || (row.state === 'PIN_REQUESTED' && comment.pinned === undefined)) {
      return { state: 'PINNED', checks: row.checks, commentId };
    }
    if (row.checks >= maxFirstCommentPinRequests) return { state: 'PIN_FAILED', checks: row.checks, commentId };
    return requestPin(row, profileId, commentId, row.checks);
  };

  // What one due row becomes. A row that should no longer be checked stops
  // (no next check): one still looking becomes UNCHECKED, one waiting for a
  // pin POSTED.
  const decide = async (row: FirstCommentCheckRow): Promise<CheckOutcome> => {
    const stop = (): CheckOutcome => ({
      state: row.state === 'CHECKING' ? 'UNCHECKED' : row.state === 'PIN_REQUESTED' ? 'POSTED' : row.state,
      checks: row.checks
    });
    const active = row.state === 'CHECKING' ||
      (row.platform === 'TIKTOK' && (row.state === 'POSTED' || row.state === 'PIN_REQUESTED') && Boolean(row.commentId));
    if (!active || row.status !== 'PUBLISHED' || row.deliveryProvider !== undefined || !row.providerPostId) return stop();
    const post = await postStore.findOwned({ postId: row.postId, userId: row.userId });
    if (!post || post.publishProvider !== 'POSTPROXY' || !post.platforms.includes(row.platform)) return stop();
    const text = readAutomaticFirstComment(post, row.platform);
    const publishedAtMs = row.publishedAt ? Date.parse(row.publishedAt) : Number.NaN;
    if (!text || !Number.isFinite(publishedAtMs)) return stop();
    const deadlineMs = readFirstCommentDeadlineMs(row.platform, publishedAtMs);
    const profile = await readProfileId(row, post);
    if (!profile.ok) {
      // The same as the list failing.
      if (profile.failure === 'unavailable') return row.state === 'CHECKING' ? { state: 'UNCHECKED', checks: row.checks + 1 } : stop();
      noteFailure(profile.failure);
      const checks = row.state === 'CHECKING' ? row.checks + 1 : row.checks;
      if (nowMs() >= deadlineMs) {
        return row.state === 'CHECKING' ? { state: 'UNCONFIRMED', checks, notice: 'UNCONFIRMED' } : stop();
      }
      return {
        state: row.state, checks, ...(row.commentId ? { commentId: row.commentId } : {}),
        checkAt: iso(Math.min(nowMs() + readFirstCommentGapMs(checks), row.state === 'CHECKING' ? deadlineMs : Infinity))
      };
    }
    return row.state === 'CHECKING'
      ? lookForComment(row, profile.profileId, text, deadlineMs)
      : followPin(row, profile.profileId, deadlineMs);
  };

  // Claims, checks and records one row inside its owner's lifetime; the push
  // follows only the write that changed the row, so it is sent once.
  const checkRow = async (row: FirstCommentCheckRow) => {
    const leaseUntil = iso(nowMs() + firstCommentCheckLeaseMs);
    if (!await store.claim({ postId: row.postId, platform: row.platform, expectedCheckAt: row.checkAt, leaseUntil })) {
      return;
    }
    const outcome = await decide(row);
    const finished = await store.finish({
      postId: row.postId, platform: row.platform, expectedCheckAt: leaseUntil,
      state: outcome.state, checks: outcome.checks, now: iso(nowMs()),
      ...(outcome.checkAt ? { checkAt: outcome.checkAt } : {}),
      ...(outcome.commentId ? { commentId: outcome.commentId } : {})
    });
    if (!finished || !outcome.notice || !notify) return;
    try {
      await notify({
        userId: row.userId, postId: row.postId, platform: row.platform as AutomaticPlatform, kind: outcome.notice
      });
    } catch {
      // A push must not change a stored result.
    }
  };

  const runOnce = async () => {
    if (isPaused()) return;
    rateLimited = false;
    const rows = await store.listDue({ now: iso(nowMs()), limit: Math.max(1, Math.floor(checksPerRun)) });
    const byOwner = new Map<string, FirstCommentCheckRow[]>();
    for (const row of rows) byOwner.set(row.userId, [...(byOwner.get(row.userId) ?? []), row]);
    const owners = [...byOwner.entries()];
    const blocked = () => rateLimited || isPaused();
    let next = 0;
    // A bounded pool over owners; one owner's rows run one after another
    // inside one owner lifetime. An account being deleted is skipped (its
    // rows go with it).
    const worker = async () => {
      while (next < owners.length && !blocked()) {
        const [userId, ownerRows] = owners[next]!;
        next += 1;
        const result = await withOwner(userId, async () => {
          for (const row of ownerRows) {
            if (blocked()) return;
            await checkRow(row);
          }
        });
        if (result.status === 'error') reportMonitoringError(result.error, { operation: 'postproxy.firstComment' });
      }
    };
    await Promise.all(Array.from({ length: Math.min(Math.max(1, maxConcurrentOwners), owners.length) }, worker));
  };

  return { runOnce };
};
