import type { ServerConfig } from './config/env.js';
import type { PublishScheduler } from './workers/publishScheduler.js';

type StartupLog = (message: string) => void;

const isEmptyBacklogGuardEnforced = (config: ServerConfig) =>
  config.socialPublisher === 'postpeer' && config.socialPublishRequireEmptyBacklog;

export const logSocialPublishingStartupConfiguration = ({
  config,
  log = console.info
}: {
  config: ServerConfig;
  log?: StartupLog;
}) => {
  const mode = config.socialPublisher === 'disabled' ? 'disabled' : 'enabled';
  const emptyBacklogGuard = isEmptyBacklogGuardEnforced(config)
    ? 'enforced'
    : 'not-enforced';

  log(
    `Social publishing startup: mode=${mode}; ` +
      `publisher=${config.socialPublisher}; emptyBacklogGuard=${emptyBacklogGuard}`
  );
  // Group cleanup runs only with PostProxy, so other publishers print nothing.
  if (config.socialPublisher === 'postproxy') {
    log(`Social group cleanup startup: mode=${config.socialGroupCleanup ?? 'off'}`);
  }
};

// SOCIAL_FREE_PLAN_PUBLISHER runs only beside PostProxy, so other publishers
// print nothing. A line of its own, so the lines above keep their shape.
export const logFreePlanPublisherStartupConfiguration = ({
  config,
  log = console.info
}: {
  config: ServerConfig;
  log?: StartupLog;
}) => {
  if (config.socialPublisher === 'postproxy') {
    log(`Free plan publisher: ${config.socialFreePlanPublisher ?? 'off'}`);
  }
};

export const startPublishSchedulerWithDiagnostics = async ({
  config,
  scheduler,
  log = console.info
}: {
  config: ServerConfig;
  scheduler?: PublishScheduler;
  log?: StartupLog;
}) => {
  await scheduler?.start();

  if (scheduler && isEmptyBacklogGuardEnforced(config)) {
    log('Social publishing activation guard passed: publish backlog is empty');
  }
};
