import type { Request, Response } from 'express';

import type { RecordedPlatformPublish, ReminderPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { ResolveCurrentPlatformTarget } from '../posts/platformTargets.js';
import type { Platform, PostPublishProvider, QueuedPost } from '../posts/postStore.js';
import { readClientReminderPlatforms } from '../socialConnections/socialPlatformListing.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { isReminderPlatform, readReminderMemberAction } from './reminderChannels.js';

/**
 * Reminder channels in the post routes (postRoutes.ts). A post whose
 * platforms are all reminder platforms (INSTAGRAM_PERSONAL, FACEBOOK_PROFILE,
 * FACEBOOK_GROUP) is a reminder post (publishProvider REMINDER): open to
 * every plan, never mixed with automatic platforms, refused to apps that do
 * not name its platforms in X-PostDee-Platforms and, for new posts, while
 * `enabled` is false. Pro and Business reminder posts count no post unit,
 * and reminder platforms are exempt from the daily limits (owner decisions
 * 2026-12-16).
 */
export type ReminderPostChannels = {
  enabled: boolean;
  // The reminder account lookup (createReminderAccountTargetResolver).
  resolvePlatformTarget: ResolveCurrentPlatformTarget;
};

// Answers of POST /posts (see API.md).
const reminderChannelAppUpdateRequiredResponse = {
  status: 'error',
  code: 'REMINDER_CHANNEL_APP_UPDATE_REQUIRED',
  message: 'Update PostDee to post to this account'
} as const;
const reminderChannelSeparatePostResponse = {
  status: 'error',
  code: 'REMINDER_CHANNEL_SEPARATE_POST',
  message: 'Send posts to reminder accounts separately from automatic accounts'
} as const;
const reminderChannelsDisabledPostResponse = {
  status: 'error',
  code: 'REMINDER_CHANNELS_DISABLED',
  message: 'Reminder accounts are not available right now'
} as const;

// POST /posts/daily-limit-check: reminder platforms leave each post's check,
// and a post with only reminder platforms leaves the check (POST /posts
// refuses mixed posts). Changes `items` in place.
export const dropReminderPlatformItems = <T extends { platforms: Platform[] }>(items: T[]) => {
  for (const item of items) {
    item.platforms = item.platforms.filter((platform) => !isReminderPlatform(platform));
  }
  for (let index = items.length - 1; index >= 0; index -= 1) {
    if (items[index]!.platforms.length === 0) items.splice(index, 1);
  }
};

export type ReminderPostRoute = {
  // Set for a reminder post: its provider and account lookup replace the
  // member's, and the plan's platform lock does not apply.
  reminder?: { publishProvider: 'REMINDER'; resolvePlatformTarget: ResolveCurrentPlatformTarget };
};

// POST /posts, before the plan's platform lock: whether the post is a
// reminder post (every platform a reminder platform). Undefined once it
// answered (refused). A reminder channel left on INSTAGRAM_REELS or
// FACEBOOK_REELS (saved before the reminder platforms and missed by the
// backfill) is never an automatic target: the automatic account lookup reads
// it as gone (socialAccountTargets.ts).
export const routeReminderPost = (
  channels: ReminderPostChannels | undefined,
  { request, platforms }: { request: Request; platforms: Platform[] },
  response: Response
): ReminderPostRoute | undefined => {
  const reminderPlatforms = platforms.filter(isReminderPlatform);
  if (reminderPlatforms.length === 0) return {};
  // Apps that do not name every chosen reminder platform cannot finish it.
  const named = readClientReminderPlatforms(request);
  if (reminderPlatforms.some((platform) => !named.includes(platform))) {
    response.status(409).json(reminderChannelAppUpdateRequiredResponse);
    return undefined;
  }
  if (reminderPlatforms.length !== platforms.length) {
    response.status(409).json(reminderChannelSeparatePostResponse);
    return undefined;
  }
  if (!channels?.enabled) {
    response.status(409).json(reminderChannelsDisabledPostResponse);
    return undefined;
  }
  return { reminder: { publishProvider: 'REMINDER', resolvePlatformTarget: channels.resolvePlatformTarget } };
};

// Pro and Business reminder posts count no unit (Post.unitFree), read from
// the plan checked last; Basic and Starter count them like any post.
export const readReminderPostUnitFields = (reminderPost: boolean, plan: SubscriptionPlan) =>
  reminderPost && (plan === 'PRO' || plan === 'BUSINESS') ? { unitFree: true as const } : {};

// A replayed reminder post gets its waiting rows back; true when the post is
// a reminder post (nothing else to add for it).
export const ensureReminderRows = async (
  store: Pick<ReminderPublishStore, 'ensurePending'> | undefined,
  post: QueuedPost,
  now: Date
): Promise<boolean> => {
  if (post.publishProvider !== 'REMINDER') return false;
  await store?.ensurePending({
    postId: post.id, userId: post.userId, platforms: post.platforms, dueAt: post.scheduledAt ?? now.toISOString()
  });
  return true;
};

// A reminder post's answer says the member posts it by hand.
export const readPublicReminderPost = (publishProvider: PostPublishProvider | undefined) =>
  publishProvider === 'REMINDER' ? { deliveryMode: 'REMINDER' as const } : {};

// A reminder row's answer adds `deliveryMode` REMINDER, the member's step
// (`memberAction`: WAITING before the push, DUE after it, then POSTED,
// NOT_POSTED or EXPIRED; absent when PostDee could not send the reminder)
// and its times; it stays PENDING until the member says POSTED.
export const readPublicReminderResult = (
  status: RecordedPlatformPublish['status'],
  reminder: RecordedPlatformPublish['reminder']
) => {
  if (!reminder) return {};
  const memberAction = readReminderMemberAction({
    status,
    ...(reminder.notifiedAt ? { memberNotifiedAt: reminder.notifiedAt } : {}),
    ...(reminder.result ? { memberResult: reminder.result } : {})
  });
  return {
    deliveryMode: 'REMINDER' as const,
    ...(memberAction ? { memberAction } : {}),
    ...(reminder.notifiedAt ? { memberNotifiedAt: reminder.notifiedAt } : {}),
    ...(reminder.confirmedAt ? { memberConfirmedAt: reminder.confirmedAt } : {})
  };
};
