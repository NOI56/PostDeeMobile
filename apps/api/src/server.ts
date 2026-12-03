import 'dotenv/config';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import {
  logFreePlanPublisherStartupConfiguration,
  logSocialPublishingStartupConfiguration,
  startPublishSchedulerWithDiagnostics
} from './startupDiagnostics.js';
import type { PublishScheduler } from './workers/publishScheduler.js';
import type { DeletionEvidenceSweeper } from './modules/account/deletionEvidenceRetention.js';
import type { CapacityAlertMonitor } from './modules/capacity/capacityAlertMonitor.js';
import type { PostMediaRetentionSweeper } from './modules/posts/postMediaRetention.js';
import type { PostProxyGroupCleanupSweeper } from './modules/postProxy/postProxyGroupCleanup.js';
import type { PostStatsSyncSweeper } from './modules/postStats/postStatsSync.js';
import type { SupportImageRetentionSweeper } from './modules/supportChat/supportImageRetention.js';
import type { TikTokRefreshSweeper } from './modules/tikTok/tikTokRefreshSweeper.js';
import { createGracefulShutdown } from './shutdown.js';
import { createSentryMonitoring, reportMonitoringError } from './monitoring/sentryMonitoring.js';

const config = readServerConfig();
const monitoring = await createSentryMonitoring(config.sentry);
logSocialPublishingStartupConfiguration({ config });
logFreePlanPublisherStartupConfiguration({ config });
const app = createApp({ config });
// How many AI captions this instance takes at once, and why: "setting"
// (AI_CAPTION_MAX_CONCURRENT), "memory" (sized from the instance's memory
// limit) or "fallback" (limit unknown).
console.log('AI caption slots', JSON.stringify(app.locals.aiCaptionCapacity));

const publishScheduler = app.locals.publishScheduler as PublishScheduler | undefined;
await startPublishSchedulerWithDiagnostics({ config, scheduler: publishScheduler });

const server = app.listen(config.port, () => {
  console.log(`PostDee API listening on port ${config.port}`);

  if (publishScheduler) {
    console.log('In-process publish scheduler started (PUBLISH_QUEUE=memory)');
  }
});

// Present whenever a database is used. It first runs a minute after start,
// then every 12 hours, and never affects readiness.
const deletionEvidenceSweeper = app.locals.deletionEvidenceSweeper as DeletionEvidenceSweeper | undefined;
deletionEvidenceSweeper?.start();

// Present whenever the post store supports it. First run two minutes after
// start, then every 30 minutes; never affects readiness.
const postMediaSweeper = app.locals.postMediaSweeper as PostMediaRetentionSweeper | undefined;
postMediaSweeper?.start();

// Present only with SOCIAL_PUBLISHER=postproxy and SOCIAL_GROUP_CLEANUP=dry_run
// or on. First run five minutes after start, then hourly; never affects readiness.
const groupCleanupSweeper = app.locals.postProxyGroupCleanupSweeper as PostProxyGroupCleanupSweeper | undefined;
groupCleanupSweeper?.start();

// Present only with TIKTOK_PUBLISHER=direct. First run three minutes after
// start, then every 12 hours; never affects readiness.
const tikTokRefreshSweeper = app.locals.tikTokRefreshSweeper as TikTokRefreshSweeper | undefined;
tikTokRefreshSweeper?.start();

// Present only with SOCIAL_PUBLISHER=postproxy and POST_STATS_SYNC=on. First
// run seven minutes after start, then hourly; never affects readiness.
const postStatsSyncSweeper = app.locals.postStatsSyncSweeper as PostStatsSyncSweeper | undefined;
postStatsSyncSweeper?.start();

// Always present. First run eleven minutes after start, then hourly; never
// affects readiness.
const supportImageSweeper = app.locals.supportImageSweeper as SupportImageRetentionSweeper | undefined;
supportImageSweeper?.start();

// Present only with the admin console on. First run a minute after start,
// then every 15 minutes; never affects readiness.
const capacityAlertMonitor = app.locals.capacityAlertMonitor as CapacityAlertMonitor | undefined;
capacityAlertMonitor?.start();

const shutdown = createGracefulShutdown({
  markUnavailable: () => { app.locals.shuttingDown = true; },
  stopScheduling: () => { publishScheduler?.stop(); deletionEvidenceSweeper?.stop(); postMediaSweeper?.stop();
    groupCleanupSweeper?.stop(); tikTokRefreshSweeper?.stop(); postStatsSyncSweeper?.stop();
    supportImageSweeper?.stop(); capacityAlertMonitor?.stop(); },
  stopAcceptingRequests: () => new Promise<void>((resolve, reject) => {
    server.close((error) => { if (error) reject(error); else resolve(); });
  }),
  // A prune batch in flight finishes before the database closes.
  drainPublishing: async () => {
    await Promise.all([publishScheduler?.drain?.(), deletionEvidenceSweeper?.drain(), postMediaSweeper?.drain(),
      groupCleanupSweeper?.drain(), tikTokRefreshSweeper?.drain(), postStatsSyncSweeper?.drain(),
      supportImageSweeper?.drain(), capacityAlertMonitor?.drain()]);
  },
  closeResources: async () => {
    try { await app.locals.closeResources(); }
    finally { await monitoring.flush(); }
  }
});
for (const signal of ['SIGTERM', 'SIGINT'] as const) {
  process.on(signal, () => {
    void shutdown().then(() => {
      console.log('PostDee API shutdown completed');
      process.exitCode = 0;
    }, async (error: unknown) => {
      reportMonitoringError(error, { operation: 'server.shutdown' });
      console.error('PostDee API shutdown did not complete', { code: 'SHUTDOWN_FAILED' });
      server.closeAllConnections();
      await monitoring.flush();
      process.exit(1);
    });
  });
}
