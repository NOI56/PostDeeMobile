import { isReminderAccountId, isReminderPlatform, type AutomaticPlatform } from '../reminders/reminderChannels.js';
import type { PlatformSettings } from './platformSettings.js';
import type { PlatformTarget, PlatformTargets } from './platformTargets.js';
import type { Platform, QueuedPost } from './postStore.js';

// Posts per connected account in any rolling 24 hours, on every plan. Owner
// decision 2026-11-24: 15 on every platform. The platforms' own published
// API limits are about 15 per TikTok creator per day (all apps together), a
// per-channel daily upload limit on YouTube without a published number, 50
// (reference) to 100 (guide) for Instagram, and 30 for a Facebook Page.
// Threads (2026-12-01) gets the same 15. Reminder platforms
// (INSTAGRAM_PERSONAL, FACEBOOK_PROFILE, FACEBOOK_GROUP) have no limit: the
// member posts them by hand. The billing status lists exactly these keys.
export const platformDailyPostLimits: Readonly<Record<AutomaticPlatform, number>> = Object.freeze({
  TIKTOK: 15,
  YOUTUBE_SHORTS: 15,
  INSTAGRAM_REELS: 15,
  FACEBOOK_REELS: 15,
  THREADS: 15
});

// TikTok inbox drafts (upload as draft): TikTok keeps at most 5 pending inbox
// shares per account in 24 hours. Drafts count toward the 15 as well.
export const platformDailyDraftLimits: Readonly<Partial<Record<Platform, number>>> = Object.freeze({
  TIKTOK: 5
});

export const platformDailyLimitWindowMs = 24 * 60 * 60 * 1000;

// The stored fields the check reads.
export type PlatformDailyLimitPost = Pick<QueuedPost, 'id' | 'platforms' | 'status' | 'createdAt'> &
  Partial<Pick<QueuedPost, 'platformSettings' | 'platformTargets' | 'scheduledAt' | 'publishedAt' | 'updatedAt' |
    'publishProvider' | 'refundedPlatforms'>>;

// A post about to be created, or moved to a new time.
export type PlannedPlatformPost = {
  platforms: Platform[];
  // Missing: post now.
  scheduledAt?: string;
  platformSettings?: PlatformSettings;
  platformTargets?: PlatformTargets;
};

export type PlatformDailyLimitBreach = {
  platform: AutomaticPlatform;
  limit: number;
  // True when the TikTok inbox-draft limit was reached.
  draft: boolean;
  // The planned post (index in the planned list) that would go over.
  plannedIndex: number;
};

const platformLabels: Record<AutomaticPlatform, string> = {
  TIKTOK: 'TikTok',
  YOUTUBE_SHORTS: 'YouTube Shorts',
  INSTAGRAM_REELS: 'Instagram Reels',
  FACEBOOK_REELS: 'Facebook Reels',
  THREADS: 'Threads'
};

export const isTikTokInboxDraft = (platformSettings: PlatformSettings | undefined, platform: Platform) =>
  platform === 'TIKTOK' && platformSettings?.TIKTOK?.publishMode === 'INBOX_DRAFT';

// A reminder channel's post (modules/reminders): the member posts it by hand,
// so it is exempt from these limits (owner decision 2026-12-16). Known from
// the platform, and from the account snapshot for rows stored before the
// reminder platforms (2026-12-18), so stored and planned posts read the same.
const isReminderTarget = (target: PlatformTarget | undefined) => isReminderAccountId(target?.accountId);

// A platform of a stored post counts unless it never reached the platform:
// its post unit was returned (refundedPlatforms), or the whole post failed
// with the in-process (PostPeer) publisher, which records no per-platform
// proof. Cancelled and deleted posts are gone from the store. Reminder posts
// never count.
export const countsTowardPlatformDailyLimit = (post: PlatformDailyLimitPost, platform: Platform) =>
  post.platforms.includes(platform) && !isReminderPlatform(platform) &&
  post.publishProvider !== 'REMINDER' && !isReminderTarget(post.platformTargets?.[platform]) &&
  !(post.refundedPlatforms?.includes(platform) ?? false) &&
  !(post.status === 'FAILED' && post.publishProvider !== 'POSTPROXY');

// When a stored post goes (or went) out: its scheduled time; a waiting or
// sending post without one is going out now; a finished one went out when it
// was published, else when it finished.
export const readPlatformDailyLimitTimeMs = (post: PlatformDailyLimitPost, nowMs: number) => {
  if (post.scheduledAt !== undefined) return Date.parse(post.scheduledAt);
  if (post.status === 'QUEUED' || post.status === 'PUBLISHING') return nowMs;
  return Date.parse(post.publishedAt ?? post.updatedAt ?? post.createdAt);
};

const readPlannedTimeMs = (post: PlannedPlatformPost, nowMs: number) =>
  post.scheduledAt !== undefined ? Date.parse(post.scheduledAt) : nowMs;

// The stored posts a check must read: every post whose time is within one
// window of a planned time.
export const readPlatformDailyLimitRange = (planned: PlannedPlatformPost[], nowMs: number) => {
  const times = planned.map((post) => readPlannedTimeMs(post, nowMs));
  return {
    from: new Date(Math.min(...times) - platformDailyLimitWindowMs).toISOString(),
    to: new Date(Math.max(...times) + platformDailyLimitWindowMs).toISOString()
  };
};

// The same connected account: the same provider account, or the same
// platform account (a reconnect gives it a new provider id). Posts made
// without account snapshots (no publisher) share one bucket per platform.
const isSameAccount = (left: PlatformTarget | undefined, right: PlatformTarget | undefined) =>
  !left || !right
    ? left === right
    : left.accountId === right.accountId ||
      (left.externalAccountId !== undefined && left.externalAccountId === right.externalAccountId);

// True when a 24-hour window holding the time `timeMs` holds more than
// `limit` of `times`. Checking the windows that start at one of the times is
// enough: any window can move forward to its first time without losing one.
const isWindowOverLimit = (times: number[], timeMs: number, limit: number) => times.some((startMs) =>
  startMs <= timeMs && timeMs < startMs + platformDailyLimitWindowMs &&
  times.filter((time) => time >= startMs && time < startMs + platformDailyLimitWindowMs).length > limit);

/**
 * The first planned post that would make a rolling 24-hour window hold more
 * than its platform's limit for one connected account, counting the stored
 * posts and every planned post together (all or nothing). Windows already
 * over the limit without a planned post in them never refuse anything.
 * `excludePostIds`: stored posts being moved, which the planned list holds.
 */
export const findPlatformDailyLimitBreach = ({
  existing,
  planned,
  nowMs,
  excludePostIds = []
}: {
  existing: PlatformDailyLimitPost[];
  planned: PlannedPlatformPost[];
  nowMs: number;
  excludePostIds?: string[];
}): PlatformDailyLimitBreach | undefined => {
  const stored = existing.filter((post) => !excludePostIds.includes(post.id));
  for (const [plannedIndex, post] of planned.entries()) {
    const timeMs = readPlannedTimeMs(post, nowMs);
    if (!Number.isFinite(timeMs)) continue;
    for (const platform of post.platforms) {
      if (isReminderPlatform(platform)) continue;
      const target = post.platformTargets?.[platform];
      const limit = platformDailyPostLimits[platform];
      if (isReminderTarget(target)) continue;
      const draft = isTikTokInboxDraft(post.platformSettings, platform);
      const times = (draftsOnly: boolean): number[] => [
        ...stored.filter((candidate) => countsTowardPlatformDailyLimit(candidate, platform) &&
          isSameAccount(candidate.platformTargets?.[platform], target) &&
          (!draftsOnly || isTikTokInboxDraft(candidate.platformSettings, platform)))
          .map((candidate) => readPlatformDailyLimitTimeMs(candidate, nowMs)),
        ...planned.filter((candidate) => candidate.platforms.includes(platform) &&
          !isReminderTarget(candidate.platformTargets?.[platform]) &&
          isSameAccount(candidate.platformTargets?.[platform], target) &&
          (!draftsOnly || isTikTokInboxDraft(candidate.platformSettings, platform)))
          .map((candidate) => readPlannedTimeMs(candidate, nowMs))
      ].filter(Number.isFinite);
      const draftLimit = platformDailyDraftLimits[platform];
      if (draft && draftLimit !== undefined && isWindowOverLimit(times(true), timeMs, draftLimit)) {
        return { platform, limit: draftLimit, draft: true, plannedIndex };
      }
      if (isWindowOverLimit(times(false), timeMs, limit)) {
        return { platform, limit, draft: false, plannedIndex };
      }
    }
  }
  return undefined;
};

// HTTP 409 body for a refused create, reschedule or publish now.
// `accountSet`: the set the post goes to, null when it cannot be read.
export const platformDailyLimitReachedResponse = (breach: PlatformDailyLimitBreach, accountSet: number | null) => ({
  status: 'error' as const,
  code: 'PLATFORM_DAILY_LIMIT_REACHED' as const,
  message: breach.draft
    ? `${platformLabels[breach.platform]} accepts at most ${breach.limit} inbox drafts per account in 24 hours. Choose another time.`
    : `${platformLabels[breach.platform]} allows at most ${breach.limit} posts per account in 24 hours. Choose another time.`,
  platform: breach.platform,
  limit: breach.limit,
  accountSet,
  ...(breach.draft ? { draft: true as const } : {})
});

// Billing status fields: the limits the app shows and checks against.
export const readPlatformDailyLimitEntitlements = () => ({
  platformDailyPostLimits: { ...platformDailyPostLimits },
  platformDailyDraftLimits: { ...platformDailyDraftLimits }
});
