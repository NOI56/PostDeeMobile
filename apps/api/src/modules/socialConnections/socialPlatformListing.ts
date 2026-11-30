import type { Request } from 'express';

import {
  supportedSocialConnectionPlatforms,
  type SocialConnection,
  type SocialConnectionPlatform
} from './socialConnectionStore.js';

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

export const readClientListsThreads = (request: Pick<Request, 'get'> | undefined) =>
  (request?.get(socialPlatformsHeader) ?? '')
    .split(',')
    .some((value) => value.trim().toUpperCase() === 'THREADS');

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
