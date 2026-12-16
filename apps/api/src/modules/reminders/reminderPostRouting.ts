import type { Request, Response } from 'express';

import type { RecordedPlatformPublish, ReminderPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { ResolveCurrentPlatformTarget } from '../posts/platformTargets.js';
import type { PlatformSettings } from '../posts/platformSettings.js';
import {
  facebookPageDraftUnavailableResponse,
  platformTargetLookupFailedResponse,
  socialAccountLockedResponse
} from '../posts/postRouteResponses.js';
import type { Platform, PostPublishProvider, QueuedPost } from '../posts/postStore.js';
import { SocialAccountLockedError } from '../socialConnections/socialConnectionStore.js';
import { readClientKnowsReminders } from '../socialConnections/socialPlatformListing.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { readReminderMemberAction } from './reminderChannels.js';

/**
 * Reminder channels in the post routes (postRoutes.ts). A post whose
 * accounts (the chosen set) are reminder channels becomes a reminder post
 * (publishProvider REMINDER): open to every plan, never mixed with automatic
 * accounts, refused to apps without the REMINDER platform token and, for new
 * posts, while `enabled` is false. Pro and Business reminder posts count no
 * post unit, and reminder channels are exempt from the daily limits (owner
 * decisions 2026-12-16).
 */
export type ReminderPostChannels = {
  enabled: boolean;
  readReminderPlatforms: (input: {
    userId: string; platforms: Platform[]; accountSet?: number; accountLimit?: number;
  }) => Promise<Platform[]>;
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

// The post's reminder platforms; undefined once it answered (a locked set,
// or the lookup failed), like the account lookup of the post routes.
const readReminderPlatformsOrAnswer = async (
  channels: ReminderPostChannels,
  input: Parameters<ReminderPostChannels['readReminderPlatforms']>[0],
  response: Response
): Promise<Platform[] | undefined> => {
  try {
    return await channels.readReminderPlatforms(input);
  } catch (error) {
    if (error instanceof SocialAccountLockedError) {
      response.status(409).json(socialAccountLockedResponse);
      return undefined;
    }
    console.error('Reminder channel lookup failed:', error);
    response.status(503).json(platformTargetLookupFailedResponse);
    return undefined;
  }
};

// POST /posts/daily-limit-check: reminder platforms leave each post's check,
// and a post with only reminder channels leaves the check (POST /posts
// refuses mixed posts). Changes `items` in place; false once it answered.
export const dropReminderPlatformItems = async <T extends { platforms: Platform[]; accountSet?: number }>(
  channels: ReminderPostChannels | undefined,
  { userId, items, accountLimit }: { userId: string; items: T[]; accountLimit: number },
  response: Response
): Promise<boolean> => {
  if (!channels) return true;
  for (const item of items) {
    const reminderPlatforms = await readReminderPlatformsOrAnswer(channels, {
      userId, platforms: item.platforms,
      ...(item.accountSet !== undefined ? { accountSet: item.accountSet } : {}), accountLimit
    }, response);
    if (!reminderPlatforms) return false;
    item.platforms = item.platforms.filter((platform) => !reminderPlatforms.includes(platform));
  }
  for (let index = items.length - 1; index >= 0; index -= 1) {
    if (items[index]!.platforms.length === 0) items.splice(index, 1);
  }
  return true;
};

export type ReminderPostRoute = {
  // Set for a reminder post: its provider and account lookup replace the
  // member's, and the plan's platform lock does not apply.
  reminder?: { publishProvider: 'REMINDER'; resolvePlatformTarget: ResolveCurrentPlatformTarget };
};

// POST /posts, before the plan's platform lock: whether the post is a
// reminder post. Undefined once it answered (refused).
export const routeReminderPost = async (
  channels: ReminderPostChannels | undefined,
  { request, userId, platforms, accountSet, accountLimit, platformSettings }: {
    request: Request; userId: string; platforms: Platform[]; accountSet: number | undefined;
    accountLimit: number; platformSettings: PlatformSettings;
  },
  response: Response
): Promise<ReminderPostRoute | undefined> => {
  if (!channels) return {};
  const reminderPlatforms = await readReminderPlatformsOrAnswer(channels, {
    userId, platforms, ...(accountSet !== undefined ? { accountSet } : {}), accountLimit
  }, response);
  if (!reminderPlatforms) return undefined;
  if (reminderPlatforms.length === 0) return {};
  // Older apps list reminder channels as not connected.
  if (!readClientKnowsReminders(request)) {
    response.status(409).json(reminderChannelAppUpdateRequiredResponse);
    return undefined;
  }
  if (reminderPlatforms.length !== platforms.length) {
    response.status(409).json(reminderChannelSeparatePostResponse);
    return undefined;
  }
  if (!channels.enabled) {
    response.status(409).json(reminderChannelsDisabledPostResponse);
    return undefined;
  }
  // The member posts by hand: there is no Page draft.
  if (platformSettings.FACEBOOK_REELS?.publishMode === 'PAGE_DRAFT') {
    response.status(400).json(facebookPageDraftUnavailableResponse);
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
