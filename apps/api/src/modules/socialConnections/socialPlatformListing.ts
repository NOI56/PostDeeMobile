import type { Request } from 'express';

import {
  supportedSocialConnectionPlatforms,
  type SocialConnection,
  type SocialConnectionPlatform
} from './socialConnectionStore.js';
import { reminderClientToken } from '../reminders/reminderChannels.js';

/**
 * Which platforms the connection lists (GET /social-connections, the refresh,
 * connect-return and account-set answers, and publishing readiness) show.
 *
 * Installed app builds before Threads know exactly four platforms: their
 * publishing readiness parser refuses a fifth entry or an unknown platform.
 * So THREADS is listed only for an app that names it in the
 * `X-PostDee-Platforms` request header (comma-separated platform values, for
 * example `THREADS`), and only while it can be used: with the PostProxy
 * publisher, or when the member still has a saved Threads account (for
 * example after a rollback to PostPeer, where it needs a reconnect). An app
 * that sends the header but gets no THREADS entry shows Threads as not
 * available. THREADS is always the last entry.
 */
export const socialPlatformsHeader = 'X-PostDee-Platforms';

const readClientTokens = (request: Pick<Request, 'get'> | undefined) =>
  (request?.get(socialPlatformsHeader) ?? '')
    .split(',')
    .map((value) => value.trim().toUpperCase());

export const readClientListsThreads = (request: Pick<Request, 'get'> | undefined) =>
  readClientTokens(request).includes('THREADS');

// Reminder channels (modules/reminders, 2026-12-16): an app that knows them
// sends the token `REMINDER` in the same header (for example
// `THREADS,REMINDER`) on the connection lists, publishing readiness and
// POST /posts. Without it a reminder channel reads as not connected and a
// post to one is refused with 409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED.
export const readClientKnowsReminders = (request: Pick<Request, 'get'> | undefined) =>
  readClientTokens(request).includes(reminderClientToken);

export const listSocialConnectionPlatforms = ({
  clientListsThreads,
  postProxy,
  connections
}: {
  clientListsThreads: boolean;
  postProxy: boolean;
  connections: readonly Pick<SocialConnection, 'platform'>[];
}): SocialConnectionPlatform[] => {
  const listThreads = clientListsThreads &&
    (postProxy || connections.some((connection) => connection.platform === 'THREADS'));
  return listThreads
    ? [...supportedSocialConnectionPlatforms]
    : supportedSocialConnectionPlatforms.filter((platform) => platform !== 'THREADS');
};
