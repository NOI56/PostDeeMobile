import type { TikTokCredentialCursor, TikTokCredentialStore } from './tikTokCredentialStore.js';
import { TikTokReconnectRequiredError, type TikTokTokenService } from './tikTokTokenService.js';

// TikTok refresh tokens live 180 days and rotate on every refresh. A member
// who never posts would lose TikTok silently, so credentials whose refresh
// token expires within 30 days are refreshed every 12 hours.
export const tikTokRefreshSweepIntervalMs = 12 * 60 * 60 * 1000;
export const tikTokRefreshFirstSweepDelayMs = 3 * 60 * 1000;
export const tikTokRefreshHorizonMs = 30 * 24 * 60 * 60 * 1000;
export const tikTokRefreshBatchSize = 50;
export const tikTokRefreshMaxPerRun = 500;

export type TikTokRefreshSweeper = {
  start: () => void;
  stop: () => void;
  drain: () => Promise<void>;
  runOnce: () => Promise<void>;
};

/**
 * Present only with TIKTOK_PUBLISHER=direct. Never part of readiness; one
 * failed credential never stops the run, and a failed run is logged by code
 * and retried on the next interval. Logs counts only.
 */
export const createTikTokRefreshSweeper = ({
  credentials,
  tokens,
  now = () => new Date(),
  batchSize = tikTokRefreshBatchSize,
  maxPerRun = tikTokRefreshMaxPerRun,
  firstRunDelayMs = tikTokRefreshFirstSweepDelayMs,
  intervalMs = tikTokRefreshSweepIntervalMs
}: {
  credentials: Pick<TikTokCredentialStore, 'listRefreshDue'>;
  tokens: Pick<TikTokTokenService, 'refreshNow'>;
  now?: () => Date;
  batchSize?: number;
  maxPerRun?: number;
  firstRunDelayMs?: number;
  intervalMs?: number;
}): TikTokRefreshSweeper => {
  let firstRun: ReturnType<typeof setTimeout> | undefined;
  let interval: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<void> | undefined;
  let stopped = false;
  const limit = Math.max(1, Math.floor(batchSize));

  const runOnce = (): Promise<void> => {
    if (activeRun) return activeRun;
    activeRun = (async () => {
      const counts = { refreshed: 0, reconnectRequired: 0, failed: 0 };
      let listFailed = false;
      try {
        const before = new Date(now().getTime() + tikTokRefreshHorizonMs).toISOString();
        let after: TikTokCredentialCursor | undefined;
        let seen = 0;
        while (!stopped && seen < maxPerRun) {
          const page = await credentials.listRefreshDue({
            before, limit: Math.min(limit, maxPerRun - seen), ...(after ? { after } : {})
          });
          for (const credential of page) {
            if (stopped) break;
            seen += 1;
            try {
              await tokens.refreshNow({ id: credential.connectionId, userId: credential.userId });
              counts.refreshed += 1;
            } catch (error) {
              if (error instanceof TikTokReconnectRequiredError) counts.reconnectRequired += 1;
              else counts.failed += 1;
            }
          }
          const last = page.at(-1);
          if (!last || page.length < limit) break;
          after = { refreshExpiresAt: last.refreshExpiresAt, connectionId: last.connectionId };
        }
      } catch {
        listFailed = true;
      }
      if (counts.refreshed > 0 || counts.reconnectRequired > 0 || counts.failed > 0) {
        console.log('TikTok tokens refreshed', counts);
      }
      if (listFailed) console.error('TikTok token refresh sweep failed', { code: 'TIKTOK_REFRESH_SWEEP_FAILED' });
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
