import type { RequestHandler, Response, Router } from 'express';

import { readAuthUser } from '../auth/authTypes.js';
import type { ReminderPublishRow, ReminderPublishStore } from '../platformPublishes/platformPublishStore.js';
import { resolvePlatformVideoKey } from '../postProxy/postProxyPostMapping.js';
import { readEffectivePlatformCaption, readReminderPostTexts } from '../posts/platformSettings.js';
import type { Platform, PostStore, QueuedPost } from '../posts/postStore.js';
import { isSocialConnectionPlatform, type SocialConnection, type SocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import type { SettleReminderPost } from './reminderPublishing.js';
import {
  isReminderAccountKind,
  isReminderPlatform,
  readReminderMemberAction,
  reminderKindByPlatform,
  reminderNotPostedError,
  type ReminderAccountKind,
  type ReminderMemberAction
} from './reminderChannels.js';

/**
 * The member's side of a reminder post (reminder channels, 2026-12-16).
 *
 * - GET /posts/:id/reminders: per reminder channel of the post, what the
 *   member needs to post it by hand: the channel's name and kind, the
 *   platform's caption, its first comment and note to self when it has
 *   them, a fresh short-lived link to that platform's video file (while the
 *   files are kept), the state and its times.
 * - POST /posts/:id/reminders/:platform/result {result: POSTED|NOT_POSTED}:
 *   the member's answer, once the reminder was pushed (409 REMINDER_NOT_DUE
 *   before). POSTED publishes the platform now; NOT_POSTED fails it without
 *   giving the unit back. The same answer again is 200; a different answer
 *   after a final one is 409 REMINDER_ALREADY_FINISHED.
 *
 * Owner scoped: another member's post reads as 404.
 */

// WAITING: before the time; DUE: pushed, waiting for the member; NOT_SENT:
// PostDee could not deliver the reminder (its unit went back).
export type ReminderState = ReminderMemberAction | 'NOT_SENT';

export type ReminderRouteDependencies = {
  postStore: Pick<PostStore, 'findOwned'>;
  reminderStore: ReminderPublishStore;
  socialConnectionStore: Pick<SocialConnectionStore, 'listConnections'>;
  settlePost: SettleReminderPost;
  // A short-lived link to a stored file; undefined when storage gives none.
  createMediaDownloadUrl?: (storageKey: string) => Promise<string | undefined>;
  now?: () => Date;
};

const reminderPostNotFoundResponse = {
  status: 'error',
  code: 'REMINDER_POST_NOT_FOUND',
  message: 'Reminder post not found'
} as const;

const readState = (row: ReminderPublishRow): ReminderState =>
  readReminderMemberAction({
    status: row.status,
    ...(row.notifiedAt ? { memberNotifiedAt: row.notifiedAt } : {}),
    ...(row.result ? { memberResult: row.result } : {})
  }) ?? 'NOT_SENT';

const isFinal = (row: ReminderPublishRow) => row.status === 'PUBLISHED' || row.status === 'FAILED';

export const registerReminderRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  { postStore, reminderStore, socialConnectionStore, settlePost, createMediaDownloadUrl, now = () => new Date() }:
  ReminderRouteDependencies
) => {
  const readReminderPost = async (postId: string, userId: string) => {
    const post = await postStore.findOwned({ postId, userId });
    return post?.publishProvider === 'REMINDER' ? post : undefined;
  };

  const readDownloadUrl = async (post: QueuedPost, platform: Platform) => {
    // Files of finished posts are deleted after the retention period.
    if (post.mediaDeletedAt || !createMediaDownloadUrl) return undefined;
    try {
      return await createMediaDownloadUrl(resolvePlatformVideoKey(post, platform));
    } catch (error) {
      console.error('Reminder video link failed:', error instanceof Error ? error.message : error);
      return undefined;
    }
  };

  const toReminderView = async (
    post: QueuedPost,
    row: ReminderPublishRow,
    connections: SocialConnection[],
    { withMedia }: { withMedia: boolean }
  ) => {
    const target = post.platformTargets?.[row.platform];
    // The channel as it is now (renamed or not); the post's snapshot after
    // it was removed.
    const connection = target
      ? connections.find((candidate) => candidate.platform === row.platform && candidate.postPeerAccountId === target.accountId)
      : undefined;
    const displayName = connection?.displayName ?? target?.displayName;
    // The platform's kind (every reminder row is on a reminder platform since
    // 2026-12-18); a stored kind only as a fallback.
    const accountKind: ReminderAccountKind | undefined = isReminderPlatform(row.platform)
      ? reminderKindByPlatform[row.platform]
      : isReminderAccountKind(connection?.accountKind) ? connection.accountKind : undefined;
    const state = readState(row);
    const downloadUrl = withMedia ? await readDownloadUrl(post, row.platform) : undefined;
    return {
      platform: row.platform,
      ...(displayName ? { displayName } : {}),
      ...(accountKind ? { accountKind } : {}),
      caption: readEffectivePlatformCaption(post.caption, row.platform, post.platformSettings) ?? '',
      // The first comment and note to self, when the post has them.
      ...readReminderPostTexts(row.platform, post.platformSettings),
      ...(downloadUrl ? { videoDownloadUrl: downloadUrl } : {}),
      state,
      ...(row.notifiedAt ? { notifiedAt: row.notifiedAt } : {}),
      ...(row.expiresAt && state === 'DUE' ? { expiresAt: row.expiresAt } : {}),
      ...(row.confirmedAt ? { confirmedAt: row.confirmedAt } : {})
    };
  };

  const readConnections = async (userId: string) => {
    try {
      return await socialConnectionStore.listConnections({ userId });
    } catch (error) {
      // Names fall back to the post's snapshot.
      console.error('Reminder channel read failed:', error instanceof Error ? error.message : error);
      return [];
    }
  };

  const sendUnauthorized = (response: Response) =>
    response.status(401).json({ status: 'error', message: 'Authenticated user is required' });

  router.get('/posts/:id/reminders', authMiddleware, async (request, response) => {
    response.setHeader('Cache-Control', 'private, no-store');
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      sendUnauthorized(response);
      return;
    }
    const post = await readReminderPost(String(request.params.id), authUser.id);
    if (!post) {
      response.status(404).json(reminderPostNotFoundResponse);
      return;
    }
    const [rows, connections] = await Promise.all([
      reminderStore.listForPost(post.id), readConnections(authUser.id)
    ]);
    const reminders = await Promise.all([...new Set(post.platforms)].flatMap((platform) => {
      const row = rows.find((candidate) => candidate.platform === platform);
      return row ? [toReminderView(post, row, connections, { withMedia: true })] : [];
    }));
    response.json({ status: 'ok', postId: post.id, postStatus: post.status, reminders });
  });

  router.post('/posts/:id/reminders/:platform/result', authMiddleware, async (request, response) => {
    response.setHeader('Cache-Control', 'private, no-store');
    // Nothing here creates a social post.
    response.locals.ownerOperationNoRemoteCreate = true;
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      sendUnauthorized(response);
      return;
    }
    const platform = String(request.params.platform).toUpperCase();
    if (!isSocialConnectionPlatform(platform) || !isReminderPlatform(platform)) {
      response.status(400).json({
        status: 'error',
        code: 'REMINDER_CHANNEL_PLATFORM_UNSUPPORTED',
        message: 'Reminder posts exist only for INSTAGRAM_PERSONAL, FACEBOOK_PROFILE and FACEBOOK_GROUP'
      });
      return;
    }
    const result: unknown = request.body?.result;
    if (result !== 'POSTED' && result !== 'NOT_POSTED') {
      response.status(400).json({
        status: 'error',
        code: 'REMINDER_RESULT_INVALID',
        message: 'result must be POSTED or NOT_POSTED'
      });
      return;
    }
    const post = await readReminderPost(String(request.params.id), authUser.id);
    const findRow = async () => post
      ? (await reminderStore.listForPost(post.id)).find((row) => row.platform === platform)
      : undefined;
    let row = await findRow();
    if (!post || !post.platforms.includes(platform) || !row) {
      response.status(404).json(reminderPostNotFoundResponse);
      return;
    }
    const answer = async (current: ReminderPublishRow) => {
      const connections = await readConnections(authUser.id);
      const latest = await postStore.findOwned({ postId: post.id, userId: authUser.id });
      response.json({
        status: 'ok',
        postId: post.id,
        postStatus: (latest ?? post).status,
        reminder: await toReminderView(latest ?? post, current, connections, { withMedia: false })
      });
    };
    const alreadyFinishedResponse = {
      status: 'error',
      code: 'REMINDER_ALREADY_FINISHED',
      message: 'This reminder already has a different result',
      state: readState(row)
    };
    if (isFinal(row)) {
      if (row.result === result) {
        await answer(row);
      } else {
        response.status(409).json(alreadyFinishedResponse);
      }
      return;
    }
    if (!row.notifiedAt) {
      response.status(409).json({
        status: 'error',
        code: 'REMINDER_NOT_DUE',
        message: 'The reminder for this post has not been sent yet'
      });
      return;
    }
    const changed = await reminderStore.finish({
      postId: post.id, platform, result, at: now().toISOString(),
      ...(result === 'NOT_POSTED' ? { errorMessage: reminderNotPostedError } : {})
    });
    row = await findRow();
    if (!row) {
      response.status(404).json(reminderPostNotFoundResponse);
      return;
    }
    if (!changed && row.result !== result) {
      response.status(409).json({ ...alreadyFinishedResponse, state: readState(row) });
      return;
    }
    if (changed) {
      try {
        await settlePost(post.id, authUser.id);
      } catch (error) {
        // The answer is stored; the settle sweep finishes the post.
        console.error('Reminder post settle failed:', error instanceof Error ? error.message : error);
      }
    }
    await answer(row);
  });
};
