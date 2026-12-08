import { reportMonitoringError } from '../monitoring/sentryMonitoring.js';
import { accountLevelProviderRefusals, type ProviderRefusal, type ProviderRefusalReason } from './publishWorker.js';

// A service that is unavailable or keeps limiting requests alerts the team
// only once refusals have lasted this long with no post going through.
export const providerRefusalAlertAfterMs = 30 * 60_000;
// Refusals further apart than this start a new stretch (a refused post is
// tried again at most about 10 minutes later, after the pause).
export const providerRefusalStretchGapMs = 15 * 60_000;
// One alert per reason at most this often.
export const providerRefusalAlertIntervalMs = 60 * 60_000;

/** What the team hears: why the publisher refuses posts, and for how long so far. */
export type ProviderRefusingAlert = { reason: ProviderRefusalReason; refusingForMinutes: number };

/**
 * Decides when the in-process publisher's refusals (the free plan on
 * PostPeer) are worth a team alert. A refusal is always about PostDee's
 * account at the provider, never about one post (a bad video or a member's
 * disconnected account fails that post and never comes here):
 * - used-up credits or a refused API key alert at once;
 * - an unavailable service or rate limiting alert once refusals have lasted
 *   providerRefusalAlertAfterMs without a post going through.
 * Each reason alerts at most once per providerRefusalAlertIntervalMs, and
 * the alert is also reported to monitoring. Kept in memory: the scheduler
 * runs in one instance, and a restart can only repeat one alert. The alert
 * is best effort and never awaited, so it can never change publishing.
 */
export const createProviderRefusalAlerts = ({
  onAlert,
  nowMs
}: {
  onAlert?: (alert: ProviderRefusingAlert) => void | Promise<void>;
  nowMs: () => number;
}) => {
  let stretch: { startedAtMs: number; lastAtMs: number } | undefined;
  const lastAlertAtMs = new Map<ProviderRefusalReason, number>();

  const alert = (reason: ProviderRefusalReason, current: number, refusingForMs: number) => {
    const last = lastAlertAtMs.get(reason);
    if (last !== undefined && current - last < providerRefusalAlertIntervalMs) return;
    lastAlertAtMs.set(reason, current);
    // Account-level refusals are already reported when the pause starts.
    if (!accountLevelProviderRefusals.has(reason)) {
      reportMonitoringError(new Error('Publishing provider kept refusing posts'), {
        operation: 'scheduler.providerRefusal'
      });
    }
    try {
      void Promise.resolve(onAlert?.({ reason, refusingForMinutes: Math.floor(refusingForMs / 60_000) }))
        .catch(() => undefined);
    } catch {
      // An alert must never change publishing.
    }
  };

  return {
    /** A post (or one of its platforms) was refused by the provider. */
    noteRefusal: ({ reason }: ProviderRefusal) => {
      const current = nowMs();
      if (!stretch || current - stretch.lastAtMs > providerRefusalStretchGapMs) {
        stretch = { startedAtMs: current, lastAtMs: current };
      } else {
        stretch.lastAtMs = current;
      }
      const refusingForMs = current - stretch.startedAtMs;
      if (accountLevelProviderRefusals.has(reason) || refusingForMs >= providerRefusalAlertAfterMs) {
        alert(reason, current, refusingForMs);
      }
    },
    /** The provider accepted a post: any stretch of refusals is over. */
    noteAccepted: () => {
      stretch = undefined;
    }
  };
};
