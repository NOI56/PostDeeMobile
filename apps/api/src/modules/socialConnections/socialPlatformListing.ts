import type { Request } from 'express';

import {
  automaticSocialConnectionPlatforms,
  type SocialConnection,
  type SocialConnectionPlatform
} from './socialConnectionStore.js';
import { reminderPlatforms, type ReminderPlatform } from '../reminders/reminderChannels.js';

/**
 * Which platforms the connection lists (GET /social-connections, the refresh,
 * connect-return, transfer and account-set answers, the reminder channel
 * routes, and publishing readiness) show.
 *
 * Installed app builds before Threads know exactly four platforms: their
 * publishing readiness parser refuses a fifth entry or an unknown platform.
 * So THREADS is listed only for an app that names it in the
 * `X-PostDee-Platforms` request header (comma-separated platform values, for
 * example `THREADS`), and only while it can be used: with the PostProxy
 * publisher, or when the member still has a saved Threads account (for
 * example after a rollback to PostPeer, where it needs a reconnect). An app
 * that sends the header but gets no THREADS entry shows Threads as not
 * available.
 *
 * The reminder platforms (INSTAGRAM_PERSONAL, FACEBOOK_PROFILE,
 * FACEBOOK_GROUP, modules/reminders) follow the same rule: each is listed
 * only when the app names it, after the original platforms and THREADS, in
 * that order. The token `REMINDER` (sent by Staging builds of 2026-12-16 that
 * kept reminder channels on INSTAGRAM_REELS and FACEBOOK_REELS) is retired:
 * it names no platform, so those builds see no reminder platform.
 */
export const socialPlatformsHeader = 'X-PostDee-Platforms';

const readClientTokens = (request: Pick<Request, 'get'> | undefined) =>
  (request?.get(socialPlatformsHeader) ?? '')
    .split(',')
    .map((value) => value.trim().toUpperCase());

export const readClientListsThreads = (request: Pick<Request, 'get'> | undefined) =>
  readClientTokens(request).includes('THREADS');

// The reminder platforms the app names, in listing order. Empty for every
// app that does not know them; such an app never sees them listed and a post
// to one is refused with 409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED.
export const readClientReminderPlatforms = (request: Pick<Request, 'get'> | undefined): ReminderPlatform[] => {
  const tokens = readClientTokens(request);
  return reminderPlatforms.filter((platform) => tokens.includes(platform));
};

export const listSocialConnectionPlatforms = ({
  clientListsThreads,
  clientReminderPlatforms = [],
  postProxy,
  connections
}: {
  clientListsThreads: boolean;
  // readClientReminderPlatforms; none by default.
  clientReminderPlatforms?: readonly ReminderPlatform[];
  postProxy: boolean;
  connections: readonly Pick<SocialConnection, 'platform'>[];
}): SocialConnectionPlatform[] => {
  const listThreads = clientListsThreads &&
    (postProxy || connections.some((connection) => connection.platform === 'THREADS'));
  return [
    ...automaticSocialConnectionPlatforms.filter((platform) => listThreads || platform !== 'THREADS'),
    ...reminderPlatforms.filter((platform) => clientReminderPlatforms.includes(platform))
  ];
};
