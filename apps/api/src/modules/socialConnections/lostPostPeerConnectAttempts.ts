import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import type { PostPeerIntegration } from './postPeerConnectClient.js';
import {
  SocialAccountAlreadyLinkedError,
  defaultSocialAccountSet,
  type SocialConnectionPlatform,
  type SocialConnectionStore
} from './socialConnectionStore.js';

/**
 * A PostPeer refresh without the nonce (2026-12-10): the app lost it, for
 * example when Android stopped PostDee while the member signed in at the
 * platform, and the nonce lived only in the stopped screen.
 *
 * The caller's own live PostPeer attempts on their current profile complete
 * only on a clean success: exactly one integration of the attempt's platform
 * that its baseline did not hold, saved into the attempt's set without a
 * conflict (the store's compare-and-set consumes the attempt by its stored
 * nonce hash). Anything else (nothing new yet, several new ones, an account
 * another member holds, a failure) leaves the attempt untouched for its
 * nonce, and the refresh answers as before. Returns the slots completed.
 */
export const completeLostPostPeerAttempts = async ({ store, now, userId, profileId, integrations }: {
  store: Pick<SocialConnectionStore, 'listLiveConnectAttempts' | 'completeConnectAttempt'>;
  now: Date;
  userId: string;
  // The caller's current PostPeer profile and its integrations, as listed.
  profileId: string;
  integrations: readonly PostPeerIntegration[];
}): Promise<Array<{ platform: SocialConnectionPlatform; setNumber: number }>> => {
  if (!store.listLiveConnectAttempts) return [];
  const at = now.toISOString();
  const attempts = await store.listLiveConnectAttempts({ userId, now: at });
  const completed: Array<{ platform: SocialConnectionPlatform; setNumber: number }> = [];
  for (const attempt of attempts) {
    if (attempt.userId !== userId || (attempt.provider ?? 'POSTPEER') !== 'POSTPEER' || attempt.profileId !== profileId) {
      continue;
    }
    const candidates = integrations.filter((integration) =>
      integration.platform === attempt.platform && !attempt.baselineIntegrationIds.includes(integration.id));
    const integration = candidates.length === 1 ? candidates[0] : undefined;
    if (!integration) continue;
    const setNumber = attempt.setNumber ?? defaultSocialAccountSet;
    try {
      const saved = await store.completeConnectAttempt({
        userId,
        platform: attempt.platform,
        profileId,
        nonceHash: attempt.nonceHash,
        integration: {
          postPeerAccountId: integration.id,
          displayName: integration.displayName,
          externalAccountId: integration.platformUserId
        },
        now: at,
        setNumber
      });
      if (saved) completed.push({ platform: attempt.platform, setNumber });
    } catch (error) {
      // The attempt stays for its nonce. Another member's account is the
      // nonce's to answer (a transfer offer), so it is not reported.
      if (!(error instanceof SocialAccountAlreadyLinkedError)) {
        reportMonitoringError(error, { operation: 'postpeer.refresh.lostAttempt' });
      }
    }
  }
  return completed;
};
