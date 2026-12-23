import { randomUUID } from 'node:crypto';

import type { RequestHandler, Router } from 'express';
import type { MonthlyAddonStore } from '../billing/monthlyAddonStore.js';
import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { ReadPostPlatformStats } from '../postStats/postStatsRoutes.js';

import {
  createOwnerMutationLock,
  type OwnerMutationLock
} from '../account/ownerMutationLock.js';
import { readAuthUser } from '../auth/authTypes.js';
import type {
  PlatformPublishStore,
  RecordedPlatformPublish
} from '../platformPublishes/platformPublishStore.js';
import type { PublishQueue } from '../queue/publishQueue.js';
import { isStorageKeyOwnedByUser } from '../storage/storageKeyPolicy.js';
import { createOptionalPreviewUrlReader } from './optionalPreviewUrl.js';
import {
  canSchedulePosts,
  maxScheduleAheadDaysByPlan,
  monthlyPostUnitLimits,
  readPlanLabel,
  readSocialAccountSetLimit
} from '../subscriptions/subscriptionEntitlements.js';
import {
  findPlatformDailyLimitBreach,
  platformDailyLimitReachedResponse,
  readPlatformDailyLimitRange,
  type PlannedPlatformPost
} from './platformDailyPostLimits.js';
import {
  SocialAccountLockedError,
  SocialAccountReconnectRequiredError,
  isSocialAccountSetNumber
} from '../socialConnections/socialConnectionStore.js';
import type { SubscriptionPlan, SubscriptionStore } from '../subscriptions/subscriptionStore.js';
import type { ReadOwnerSocialAccountSetLimit } from '../subscriptions/socialAccountSetLimit.js';
import type { AccountSetNumberLookup } from '../socialConnections/socialAccountTargets.js';
import { isTikTokDirectAccountId } from '../socialConnections/socialConnectionProviders.js';
import {
  dropReminderPlatformItems, ensureReminderRows, readPublicReminderPost, readPublicReminderResult,
  readReminderPostUnitFields, routeReminderPost, type ReminderPostChannels
} from '../reminders/reminderPostRouting.js';
import { readReminderTextEdits } from '../reminders/reminderPostTexts.js';
import {
  facebookPageDraftUnavailableResponse, firstCommentNotAvailableResponse, socialAccountLockedResponse
} from './postRouteResponses.js';
import { hasUnavailableFirstComment } from './automaticFirstComment.js';
import { readPublicFirstComment } from '../platformPublishes/firstCommentCheckStore.js';
import {
  planPlatformNotIncludedResponse,
  readPlanLockedPlatforms,
  type ReadMemberPostPublishing
} from '../socialConnections/memberPostingProvider.js';
import { maxSocialAccountSetsWithExtras } from '../billing/extraAccountSetCatalog.js';
import {
  createFreeWelcomeService,
  createInMemoryFreeWelcomeGrantStore,
  freeWelcomePostLimitMessage,
  freeWelcomeUnavailableResponse,
  readFreeWelcomePostAllowance,
  type FreeWelcomeService,
  type FreeWelcomeState
} from '../freeWelcome/freeWelcomeGrant.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import type { UserStore } from '../users/userStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { postThumbnailUploadMaxBytes } from '../uploads/uploadService.js';
import {
  PostProxyChangeRefusedError,
  PostProxyChangeUnavailableError,
  isPostProxyCancelWindowOpen,
  isPostProxyEditWindowOpen,
  postProxyCancelWindowMinutes,
  postProxyEditWindowMinutes,
  type PostProxyPostSync
} from '../postProxy/postProxyPostSync.js';
import {
  PostIdempotencyKeyReusedError,
  buildIdempotentPostId,
  isMatchingIdempotentIntent,
  normalizePlatformVideoS3Keys,
  platformVideoStorageKeys,
  postStorageKeys,
  type CreatePostWithinMonthlyLimitInput,
  type Platform,
  type PostPublishProvider,
  type PostStore,
  type QueuedPost,
  isValidPlatform,
  isPostCaptionEditWindowOpen,
  postCaptionEditWindowMs,
  selectUpcomingPosts
} from './postStore.js';
import {
  findUnavailablePlatform,
  isValidThreadsTopicTag,
  platformNotAvailableResponse,
  threadsTopicInvalidResponse
} from './threadsPlatform.js';
import { isValidYoutubeTitle, normalizePersistedPlatformSettings, readEffectivePlatformCaption, readPlatformSettings, type PlatformSettings } from './platformSettings.js';
import { readCaptionStorageIssue, readPlatformCaptionIssue } from './platformCaptionValidation.js';
import { encodePostPageCursor, readPostPageRequest } from './postPageCursor.js';
import {
  buildTikTokConnectionRevision,
  createTikTokDirectPostDisabledError,
  isExplicitTikTokDirectSettings,
  validateTikTokDirectCaption,
  validateTikTokDirectSettings
} from './tikTokDirectSettings.js';
import { TikTokPublishingError, type TikTokCreatorInfo } from '../socialConnections/postPeerTikTokClient.js';
import {
  arePlatformTargetsEqual,
  normalizePersistedPlatformTargets,
  type PlatformTargets,
  type PlatformTarget,
  type ResolveCurrentPlatformTarget
} from './platformTargets.js';

const readRequiredString = (value: unknown) => {
  if (typeof value !== 'string') {
    return undefined;
  }

  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : undefined;
};

const readPostCaption = (
  value: unknown,
  platforms: Platform[],
  platformSettings?: PlatformSettings
) => {
  if (typeof value !== 'string') return undefined;
  const caption = value.trim();
  const youtubeSettings = platformSettings?.YOUTUBE_SHORTS;
  const isTitleOnlyYoutubePost = platforms.length === 1 &&
    platforms[0] === 'YOUTUBE_SHORTS' && youtubeSettings && 'title' in youtubeSettings;
  return caption || (isTitleOnlyYoutubePost ? '' : undefined);
};

const readPlatforms = (value: unknown) => {
  if (!Array.isArray(value)) {
    return { ok: false as const, value: [], hadDuplicates: false };
  }

  const valid = value.filter(isValidPlatform);
  const deduped = [...new Set(valid)];
  return {
    ok: valid.length === value.length && deduped.length > 0,
    value: deduped,
    hadDuplicates: deduped.length !== valid.length
  };
};

// Optional account set (1, 2, ...) the whole post goes to. Missing means the
// member's primary set.
const readOptionalAccountSet = (value: unknown, max?: number) => {
  if (value === undefined || value === null) {
    return { ok: true as const, value: undefined };
  }
  return isSocialAccountSetNumber(value, max)
    ? { ok: true as const, value }
    : { ok: false as const, value: undefined };
};

const clientRequestIdPattern = /^[A-Za-z0-9._:-]{1,128}$/;
const readOptionalClientRequestId = (value: unknown) => {
  if (value === undefined) {
    return { ok: true as const, value: undefined };
  }

  const requestId = readRequiredString(value);
  return requestId && clientRequestIdPattern.test(requestId)
    ? { ok: true as const, value: requestId }
    : { ok: false as const, value: undefined };
};

// The app's id for the posts of one send that goes as one post per channel.
// Same characters as clientRequestId; display only.
const readOptionalSendGroupId = (value: unknown) => {
  if (value === undefined || value === null) {
    return { ok: true as const, value: undefined };
  }

  return typeof value === 'string' && clientRequestIdPattern.test(value)
    ? { ok: true as const, value }
    : { ok: false as const, value: undefined };
};

const invalidSendGroupIdResponse = {
  status: 'error',
  code: 'INVALID_SEND_GROUP_ID',
  message:
    'sendGroupId must be 1-128 ASCII letters, numbers, dots, underscores, colons, or hyphens'
} as const;

const invalidClientRequestIdResponse = {
  status: 'error',
  code: 'INVALID_CLIENT_REQUEST_ID',
  message:
    'clientRequestId must be 1-128 ASCII letters, numbers, dots, underscores, colons, or hyphens'
} as const;

const readOptionalMediaContentFingerprint = (value: unknown) =>
  value === undefined
    ? { ok: true as const, value: undefined }
    : typeof value === 'string' && /^[0-9a-f]{64}$/.test(value)
      ? { ok: true as const, value }
      : { ok: false as const, value: undefined };

const idempotencyKeyReusedResponse = {
  status: 'error',
  code: 'IDEMPOTENCY_KEY_REUSED',
  message: 'clientRequestId was already used for a different publishing intent'
} as const;

// Any problem with the optional display-only thumbnail. Clients send the post
// again without the thumbnail, so a thumbnail can never block a post.
const postThumbnailInvalidResponse = (message: string) => ({
  status: 'error',
  code: 'POST_THUMBNAIL_INVALID',
  message
} as const);

const uploadMediaExpiredResponse = {
  status: 'error',
  code: 'UPLOAD_MEDIA_EXPIRED',
  message: 'The uploaded file expired and was deleted. Upload the clip again.'
} as const;

const idempotentPostFailedResponse = (postId: string) => ({
  status: 'error',
  code: 'IDEMPOTENT_POST_FAILED',
  message: 'The original post request already reached a failed terminal state',
  postId
});

const isoDateTimeWithTimezonePattern =
  /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?(Z|([+-])(\d{2}):(\d{2}))$/;

const isLeapYear = (year: number) =>
  year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0);

const daysInMonth = (year: number, month: number) => {
  if (month === 2) {
    return isLeapYear(year) ? 29 : 28;
  }

  return [4, 6, 9, 11].includes(month) ? 30 : 31;
};

const readStrictIsoDate = (value: string) => {
  const match = isoDateTimeWithTimezonePattern.exec(value);

  if (!match) {
    return undefined;
  }

  const [
    ,
    yearText,
    monthText,
    dayText,
    hourText,
    minuteText,
    secondText,
    fractionText,
    timezone,
    offsetSign,
    offsetHourText,
    offsetMinuteText
  ] = match;
  const year = Number(yearText);
  const month = Number(monthText);
  const day = Number(dayText);
  const hour = Number(hourText);
  const minute = Number(minuteText);
  const second = Number(secondText);
  const offsetHours = Number(offsetHourText ?? 0);
  const offsetMinutes = Number(offsetMinuteText ?? 0);

  if (
    month < 1 ||
    month > 12 ||
    day < 1 ||
    day > daysInMonth(year, month) ||
    hour > 23 ||
    minute > 59 ||
    second > 59 ||
    offsetHours > 23 ||
    offsetMinutes > 59
  ) {
    return undefined;
  }

  const milliseconds = Number((fractionText ?? '').slice(0, 3).padEnd(3, '0'));
  const localDate = new Date(0);
  localDate.setUTCFullYear(year, month - 1, day);
  localDate.setUTCHours(hour, minute, second, milliseconds);
  const signedOffsetMinutes =
    timezone === 'Z'
      ? 0
      : (offsetSign === '+' ? 1 : -1) * (offsetHours * 60 + offsetMinutes);
  const timestamp = localDate.getTime() - signedOffsetMinutes * 60_000;

  if (!Number.isFinite(timestamp)) {
    return undefined;
  }

  return new Date(timestamp).toISOString();
};

const readOptionalIsoDate = (value: unknown) => {
  if (value === undefined || value === null) {
    return { ok: true as const, value: undefined };
  }

  const rawDate = readRequiredString(value);

  if (!rawDate) {
    return { ok: false as const, value: undefined };
  }

  const normalizedDate = readStrictIsoDate(rawDate);
  return normalizedDate === undefined
    ? { ok: false as const, value: undefined }
    : { ok: true as const, value: normalizedDate };
};

export const platformSettingsVersion = 1;

const isScheduleBeyondLimit = (scheduledAt: string, now: Date, maxDays: number) =>
  Date.parse(scheduledAt) > now.getTime() + maxDays * 24 * 60 * 60 * 1000;

const isScheduleInPastOrPresent = (scheduledAt: string, now: Date) =>
  Date.parse(scheduledAt) <= now.getTime();

const invalidPlatformsResponse = {
  status: 'error',
  code: 'INVALID_PLATFORMS',
  message: 'platforms must contain at least one supported platform'
} as const;

const invalidPlatformSettingsResponse = {
  status: 'error',
  code: 'INVALID_PLATFORM_SETTINGS',
  message:
    'platformSettings must contain exactly one valid settings object for every selected platform'
} as const;

const platformTargetUnavailableResponse = {
  status: 'error',
  code: 'PLATFORM_TARGET_UNAVAILABLE',
  message: 'A selected connected account is no longer available. Review the post again.'
} as const;

// The cap follows the highest valid set number (3, or 10 with paid extra
// account sets on).
const accountSetInvalidResponse = (max = 3) => ({
  status: 'error',
  code: 'ACCOUNT_SET_INVALID',
  message: `accountSet must be a whole number from 1 to ${Math.max(3, max)} when provided`
} as const);

// SOCIAL_PUBLISHER=postproxy: the chosen account was saved through PostPeer.
const socialAccountReconnectRequiredResponse = {
  status: 'error',
  code: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED',
  message: 'Connect this account again before posting to it.'
} as const;

// The member's own account names per platform; provider ids stay internal.
const readPlatformAccountNames = (targets: PlatformTargets | undefined) => {
  const names = Object.fromEntries(Object.entries(targets ?? {}).flatMap(([platform, target]) =>
    target?.displayName ? [[platform, target.displayName]] : []
  ));
  return Object.keys(names).length > 0 ? { platformAccountNames: names } : {};
};

// When each change to a waiting post closes, in whole seconds before its
// time; null means it never closes while the post waits. Posts sent by the
// in-process scheduler keep the earlier rules; PostProxy accepts changes only
// until 5 minutes before the time, so its posts close earlier, and cancel
// closes only once PostProxy holds one of the post's platforms.
export type PostChangeRules = {
  captionEditClosesSecondsBefore: number;
  rescheduleClosesSecondsBefore: number | null;
  cancelClosesSecondsBefore: number | null;
};

export const readPostChangeRules = (
  post: Pick<QueuedPost, 'publishProvider'>,
  heldAtProvider: boolean
): PostChangeRules => post.publishProvider === 'POSTPROXY'
  ? {
      captionEditClosesSecondsBefore: postProxyEditWindowMinutes * 60,
      rescheduleClosesSecondsBefore: postProxyEditWindowMinutes * 60,
      cancelClosesSecondsBefore: heldAtProvider ? postProxyCancelWindowMinutes * 60 : null
    }
  : {
      captionEditClosesSecondsBefore: postCaptionEditWindowMs / 1000,
      rescheduleClosesSecondsBefore: null,
      cancelClosesSecondsBefore: null
    };

// True when PostProxy holds a still-waiting platform of the post (results
// as listForPostIds returns them).
const isHeldAtProvider = (postId: string, results: RecordedPlatformPublish[]) =>
  results.some((result) => result.postId === postId && result.status === 'PENDING' && Boolean(result.providerPostId));

// The account set (1..10) a post goes to: the stored set, else, for a post
// stored before the set was kept (or by an older build after a rollback), the
// set that holds its accounts now. Undefined when neither is known.
const readPostAccountSet = (
  post: Pick<QueuedPost, 'accountSet' | 'platforms' | 'platformTargets'>,
  lookup?: AccountSetNumberLookup
) => {
  if (post.accountSet !== undefined) {
    return isSocialAccountSetNumber(post.accountSet, maxSocialAccountSetsWithExtras) ? post.accountSet : undefined;
  }
  if (!post.platformTargets || !lookup) return undefined;
  for (const platform of post.platforms) {
    const accountId = post.platformTargets[platform]?.accountId;
    const setNumber = accountId ? lookup({ platform, accountId }) : undefined;
    if (setNumber !== undefined && isSocialAccountSetNumber(setNumber, maxSocialAccountSetsWithExtras)) return setNumber;
  }
  return undefined;
};

// True when the post's set can only be worked out from current connections.
const needsAccountSetLookup = (post: QueuedPost) =>
  post.accountSet === undefined && post.platformTargets !== undefined;

// `accountSet` is present only when known (readPostAccountSet).
const toPublicPost = ({ platformTargets, mediaContentFingerprint: _mediaContentFingerprint,
  addonPostUnits: _addonPostUnits, publishProvider, refundedPlatforms: _refundedPlatforms,
  accountSet: storedAccountSet, ...post }: QueuedPost,
{ heldAtProvider = false, accountSetLookup }: { heldAtProvider?: boolean; accountSetLookup?: AccountSetNumberLookup } = {}) => {
  const accountSet = readPostAccountSet(
    { ...(storedAccountSet !== undefined ? { accountSet: storedAccountSet } : {}), platforms: post.platforms,
      ...(platformTargets ? { platformTargets } : {}) },
    accountSetLookup
  );
  return {
    ...post,
    ...readPlatformAccountNames(platformTargets),
    ...(accountSet !== undefined ? { accountSet } : {}),
    changeRules: readPostChangeRules({ ...(publishProvider ? { publishProvider } : {}) }, heldAtProvider),
    ...readPublicReminderPost(publishProvider)
  };
};
// `refunded`: the platform never reached the social platform and its post
// unit was returned. A reminder row adds its member step; a published row
// with an automatic first comment check adds `firstComment: { status }`.
const toPublicPlatformResult = (
  { providerPostId: _providerPostId, reminder, firstCommentState, ...result }: RecordedPlatformPublish,
  post: Pick<QueuedPost, 'refundedPlatforms'>
) => ({
  ...result,
  ...(post.refundedPlatforms?.includes(result.platform) ? { refunded: true as const } : {}),
  ...readPublicReminderResult(result.status, reminder),
  ...readPublicFirstComment({ status: result.status, firstCommentState })
});

const readOptionalCoverImageKey = (value: unknown) => {
  if (value === undefined || value === null) {
    return { ok: true as const, value: undefined };
  }

  const key = readRequiredString(value);
  return key
    ? { ok: true as const, value: key }
    : { ok: false as const, value: undefined };
};

// Optional extra video per platform: an object from a selected platform to
// the upload key of that platform's copy (for example a 9:16 padded copy for
// Facebook). An empty object is the same as no map.
const readOptionalPlatformVideoS3Keys = (value: unknown, platforms: Platform[]) => {
  if (value === undefined || value === null) {
    return { ok: true as const, value: undefined };
  }
  const isValid = typeof value === 'object' && !Array.isArray(value) &&
    Object.entries(value).every(([platform, key]) =>
      isValidPlatform(platform) && platforms.includes(platform) && readRequiredString(key) !== undefined);
  return isValid
    ? { ok: true as const, value: normalizePlatformVideoS3Keys(value) }
    : { ok: false as const, value: undefined };
};

const invalidPlatformVideoS3KeysResponse = {
  status: 'error',
  code: 'INVALID_PLATFORM_VIDEO_KEYS',
  message:
    'platformVideoS3Keys must map selected platforms to upload keys other than the video and cover'
} as const;

const readOptionalCoverFrameTimeMs = (value: unknown) => {
  if (value === undefined || value === null) {
    return { ok: true as const, value: undefined };
  }

  return typeof value === 'number' &&
    Number.isSafeInteger(value) &&
    value >= 0 &&
    value <= 2_147_483_647
    ? { ok: true as const, value }
    : { ok: false as const, value: undefined };
};

// PostProxy posts: a caption edit or new time closes 6 minutes before the
// post's time (PostProxy accepts changes until 5 minutes before).
const postEditWindowClosedResponse = {
  status: 'error',
  code: 'POST_EDIT_WINDOW_CLOSED',
  minutesBefore: postProxyEditWindowMinutes,
  message: 'It is too close to the scheduled time to change this post'
} as const;

// PostProxy posts: cancel closes 5 minutes before the time once PostProxy
// holds at least one platform.
const postCancelWindowClosedResponse = {
  status: 'error',
  code: 'POST_CANCEL_WINDOW_CLOSED',
  message: 'It is too close to the scheduled time to cancel this post'
} as const;

// DELETE of a post one platform already received: the post stays (see the
// delete route). The message mentions cancelled platforms only when some
// were cancelled.
const postAlreadyPublishedResponse = (cancelledPlatforms: Platform[]) => ({
  status: 'error',
  code: 'POST_ALREADY_PUBLISHED',
  message: cancelledPlatforms.length > 0
    ? 'This post already reached at least one platform, so it was kept. Platforms still waiting were cancelled.'
    : 'This post already reached at least one platform, so it was kept.',
  cancelledPlatforms
} as const);

const publishQueueUnavailableResponse = {
  status: 'error',
  code: 'PUBLISH_QUEUE_UNAVAILABLE',
  message: 'Publish queue is temporarily unavailable. Please try again.'
} as const;

const socialPublishingUnavailableResponse = {
  status: 'error',
  code: 'SOCIAL_PUBLISHING_UNAVAILABLE',
  message: 'Social publishing is temporarily unavailable. Please try again later.'
} as const;

type SubscriptionPlanOverrideResult =
  | {
      ok: true;
      plan?: SubscriptionPlan;
    }
  | {
      ok: false;
      message: string;
    };

const readSubscriptionPlanOverride = (value: unknown): SubscriptionPlanOverrideResult => {
  if (value === undefined || value === null) {
    return {
      ok: true as const,
      plan: undefined
    };
  }

  if (value === 'BASIC' || value === 'STARTER' || value === 'PRO' || value === 'BUSINESS') {
    return {
      ok: true as const,
      plan: value
    };
  }

  return {
    ok: false as const,
    message: 'subscriptionPlan must be BASIC, STARTER, PRO, or BUSINESS'
  };
};

export const postCoverUploadPolicy = {
  acceptedContentTypes: ['image/jpeg', 'image/png'] as const,
  maxSizeBytes: 2 * 1024 * 1024
};

// The most posts one daily-limit check reads (a clip group or the channels
// of one upload).
const maxDailyLimitCheckPosts = 50;

// GET /posts?scheduled=true&upcoming=true: posts answered without a limit,
// and how far back a post still counts as upcoming (small clock differences
// between the app and the server).
const defaultUpcomingPostLimit = 10;
// Most posts an unpaged list (GET /posts or GET /posts?scheduled=true without
// pageSize, limit or upcoming) returns. Installed builds read their Calendar
// that way; the newest-created posts are kept. It sits above the 20 pages of
// 100 posts the current Calendar reads at most, so no member sees less than
// in the current app, while one request can no longer read an unbounded
// history.
export const legacyPostListMaxPosts = 2000;
const upcomingPostClockToleranceMs = 2 * 60 * 1000;

// The app's still is a 288x512 JPEG of about 20-40 KB.
export const postThumbnailUploadPolicy = {
  acceptedContentTypes: ['image/jpeg'] as const,
  maxSizeBytes: postThumbnailUploadMaxBytes
};

export const registerPostRoutes = (
  router: Router,
  store: PostStore,
  publishQueue: PublishQueue,
  authMiddleware: RequestHandler,
  userStore: UserStore,
  subscriptionStore: SubscriptionStore,
  platformPublishStore: PlatformPublishStore,
  options: {
    monthlyAddonStore?: Pick<MonthlyAddonStore, 'readCredits'>;
    billingAddonsEnabled?: boolean;
    allowSubscriptionPlanOverride?: boolean;
    socialPublishingEnabled?: boolean;
    /** Member-chosen TikTok Direct Post; missing means off (fail closed). */
    tikTokDirectPostEnabled?: boolean;
    /** More than one account per platform by plan (SOCIAL_MULTI_ACCOUNT_ENABLED). */
    socialMultiAccountEnabled?: boolean;
    /** Paid extra account sets: the member's set limit (included plus bought). */
    readSocialAccountSetLimit?: ReadOwnerSocialAccountSetLimit;
    /** Highest valid `accountSet`: 10 with paid extra account sets on, else 3. */
    socialAccountSetMax?: number;
    assertOwnerActive?: (ownerId: string) => Promise<void>;
    runWithOwnerLifetime?: RunWithActiveOwner;
    ownerMutationLock?: OwnerMutationLock;
    resolvePlatformTarget?: ResolveCurrentPlatformTarget;
    resolveTikTokCreatorInfo?: (input: { userId: string; target: PlatformTarget }) => Promise<TikTokCreatorInfo>;
    assertUploadReady?: (ownerId: string, videoS3Key: string) => Promise<void>;
    assertCoverUploadReady?: (ownerId: string, coverImageS3Key: string) => Promise<void>;
    assertThumbnailUploadReady?: (ownerId: string, thumbnailS3Key: string) => Promise<void>;
    createMediaDownloadUrl?: (storageKey: string) => Promise<string | undefined>;
    // POSTPROXY (SOCIAL_PUBLISHER=postproxy): new posts are handed to
    // PostProxy by its outbox, which needs a waiting result row per platform.
    publishProvider?: PostPublishProvider;
    // SOCIAL_FREE_PLAN_PUBLISHER=postpeer: each new post (and the daily-limit
    // check) takes the account lookup and publishProvider of the member's
    // provider instead of resolvePlatformTarget and publishProvider
    // (memberPostingProvider.ts), and BASIC members are refused the
    // platforms the free plan does not include (403
    // PLAN_PLATFORM_NOT_INCLUDED, before anything is stored or charged).
    readMemberPublishing?: ReadMemberPostPublishing;
    // Keeps PostProxy's copy of a POSTPROXY post in step with caption edits,
    // reschedules, publish now and cancels. Posts without publishProvider
    // never use it.
    postProxyPostSync?: PostProxyPostSync;
    // Post stats for GET /posts/:id (postStats/postStatsRoutes.ts); missing
    // or undefined: no `stats` in the answer.
    readPostPlatformStats?: ReadPostPlatformStats;
    // TIKTOK_PUBLISHER=direct: the TikTok row of a POSTPROXY post bound to a
    // direct TikTok account is delivered by PostDee's own TikTok runner
    // (deliveryProvider 'TIKTOK') and waits for the post's time.
    tikTokDirectDelivery?: boolean;
    // The account set that holds a connected account, for the daily
    // per-platform limit answer. Missing: the requested set, else null.
    readAccountSetNumber?: (input: { userId: string; platform: Platform; accountId: string }) => Promise<number | undefined>;
    // One member's current account set of each connected account, read once
    // per request: the set a new post goes to when none was requested, and
    // the set of older posts in answers. Missing: such posts answer without
    // `accountSet`.
    readAccountSetNumbers?: (userId: string) => Promise<AccountSetNumberLookup>;
    // Basic's one-time welcome grant (freeWelcome/freeWelcomeGrant.ts), the
    // only post allowance of the free plan. Missing: an in-memory grant store
    // (tests and local runs); the app passes the shared service.
    freeWelcome?: FreeWelcomeService;
    // Reminder channels (reminders/reminderPostRouting.ts). Missing: no post
    // is a reminder post.
    reminderChannels?: ReminderPostChannels;
    now?: () => Date;
  } = {}
) => {
  const allowSubscriptionPlanOverride = options.allowSubscriptionPlanOverride ?? true;
  const freeWelcome = options.freeWelcome ??
    createFreeWelcomeService({ store: createInMemoryFreeWelcomeGrantStore() });
  const socialPublishingEnabled = options.socialPublishingEnabled ?? true;
  const tikTokDirectPostEnabled = options.tikTokDirectPostEnabled ?? false;
  const now = options.now ?? (() => new Date());
  const ownerMutationLock = options.ownerMutationLock ?? createOwnerMutationLock();
  const creationLocks = new Map<string, Promise<void>>();
  const mutationLocks = new Map<string, Promise<void>>();

  // PostProxy posts: the Prisma store writes the waiting rows with the post;
  // this adds any that are missing (memory store, replayed requests).
  const postProxySyncFor = (post: QueuedPost) =>
    post.publishProvider === 'POSTPROXY' ? options.postProxyPostSync : undefined;

  // PostProxy could not take the change: nothing changed locally. The 503
  // never stands for a social post created at PostProxy (only PATCH and
  // DELETE are sent here), so it does not keep the owner's operation ticket.
  const respondWithPostProxyChangeError = (
    response: Parameters<RequestHandler>[1],
    error: unknown,
    refused: 'edit' | 'unavailable'
  ) => {
    if (error instanceof PostProxyChangeRefusedError && refused === 'edit') {
      response.status(409).json(postEditWindowClosedResponse);
      return true;
    }
    if (error instanceof PostProxyChangeRefusedError || error instanceof PostProxyChangeUnavailableError) {
      response.locals.ownerOperationNoRemoteCreate = true;
      response.status(503).json(publishQueueUnavailableResponse);
      return true;
    }
    return false;
  };

  // PostProxy holds the schedule, so the in-process queue never sends a
  // PostProxy post; its job only follows the post's time.
  const followPostProxySchedule = async (post: QueuedPost) => {
    try {
      await publishQueue.reschedule(post);
    } catch (error) {
      console.error('Publish queue follow-up failed for a PostProxy post:', error);
    }
  };

  // The daily per-platform limit (platformDailyPostLimits.ts): the 409 body
  // when the planned posts would make a rolling 24 hours hold more than a
  // platform's limit for one connected account, else undefined. Called under
  // the owner lock, before anything is stored, queued or charged.
  const readPlatformDailyLimitRefusal = async (
    userId: string,
    planned: PlannedPlatformPost[],
    { excludePostId, accountSets }: { excludePostId?: string; accountSets?: Array<number | undefined> } = {}
  ) => {
    if (planned.length === 0) return undefined;
    const nowMs = now().getTime();
    const { from, to } = readPlatformDailyLimitRange(planned, nowMs);
    const existing = store.listForPlatformDailyLimit
      ? await store.listForPlatformDailyLimit({ userId, from, to })
      : (await store.list({ userId })).filter((post) => post.userId === userId);
    const breach = findPlatformDailyLimitBreach({
      existing, planned, nowMs, ...(excludePostId ? { excludePostIds: [excludePostId] } : {})
    });
    if (!breach) return undefined;
    let accountSet = accountSets?.[breach.plannedIndex];
    const accountId = planned[breach.plannedIndex]?.platformTargets?.[breach.platform]?.accountId;
    if (accountSet === undefined && accountId && options.readAccountSetNumber) {
      try {
        accountSet = await options.readAccountSetNumber({ userId, platform: breach.platform, accountId });
      } catch {
        // The set number is only shown; the refusal stands without it.
      }
    }
    return platformDailyLimitReachedResponse(breach, accountSet ?? null);
  };

  // A stored post moved to a new time (undefined: publish now). Platforms
  // that never reached the platform are not sent again.
  const plannedFromStoredPost = (post: QueuedPost, scheduledAt: string | undefined): PlannedPlatformPost => ({
    platforms: post.platforms.filter((platform) => !post.refundedPlatforms?.includes(platform)),
    ...(scheduledAt !== undefined ? { scheduledAt } : {}),
    ...(post.platformSettings ? { platformSettings: post.platformSettings } : {}),
    ...(post.platformTargets ? { platformTargets: post.platformTargets } : {})
  });

  // True when the post's TikTok row goes to PostDee's own TikTok runner: a
  // POSTPROXY post bound to a direct TikTok account (TIKTOK_PUBLISHER=direct).
  const isTikTokDirectDelivery = (
    post: { publishProvider?: PostPublishProvider; platforms: Platform[]; platformTargets?: PlatformTargets }
  ) => options.tikTokDirectDelivery === true && post.publishProvider === 'POSTPROXY' &&
    post.platforms.includes('TIKTOK') && isTikTokDirectAccountId(post.platformTargets?.TIKTOK?.accountId);

  const ensureProviderRows = async (post: QueuedPost) => {
    if (post.status !== 'QUEUED' || await ensureReminderRows(platformPublishStore.reminder, post, now()) ||
        post.publishProvider !== 'POSTPROXY') return;
    const nowIso = now().toISOString();
    await platformPublishStore.provider?.ensurePending({
      postId: post.id, userId: post.userId, platforms: post.platforms, nextAttemptAt: nowIso,
      dueAt: post.scheduledAt ?? nowIso,
      ...(isTikTokDirectDelivery(post) ? { tikTokDirect: true } : {})
    });
  };

  // The member's connections, read at most once for these posts and only
  // when one of them has no stored set. A failed read leaves the derived set
  // out; it never fails the answer.
  const loadAccountSetLookup = async (userId: string, posts: QueuedPost[]) => {
    if (!options.readAccountSetNumbers || !posts.some(needsAccountSetLookup)) return undefined;
    try {
      return await options.readAccountSetNumbers(userId);
    } catch (error) {
      console.error('Account set lookup for posts failed:', error);
      return undefined;
    }
  };

  // Home's next-post card. A store without the bounded read gets the same
  // answer from the owner's full scheduled list.
  const listUpcomingPosts = async (userId: string, limit: number) => {
    const scheduledFrom = new Date(now().getTime() - upcomingPostClockToleranceMs).toISOString();
    const input = { userId, scheduledFrom, limit };
    return store.listUpcoming
      ? store.listUpcoming(input)
      : selectUpcomingPosts(await store.list({ userId, scheduledOnly: true }), input);
  };

  // The post a mutation answers with, change rules included. A PostProxy
  // post's cancel rule depends on whether PostProxy holds one of its
  // platforms; when that cannot be read the stricter rule is sent.
  const toAnsweredPost = async (post: QueuedPost) => {
    const accountSetLookup = await loadAccountSetLookup(post.userId, [post]);
    if (post.publishProvider !== 'POSTPROXY') return toPublicPost(post, { accountSetLookup });
    let heldAtProvider = true;
    try {
      heldAtProvider = (await platformPublishStore.provider?.listForPost(post.id))
        ?.some((row) => row.status === 'PENDING' && Boolean(row.providerPostId)) ?? false;
    } catch {
      // Keep the stricter rule.
    }
    return toPublicPost(post, { heldAtProvider, accountSetLookup });
  };

  // Best-effort signed links to the member's own files (optionalPreviewUrl.ts).
  const createOptionalPreviewUrl = createOptionalPreviewUrlReader(options.createMediaDownloadUrl);

  const acquireLock = async (locks: Map<string, Promise<void>>, key: string) => {
    const previous = locks.get(key) ?? Promise.resolve();
    let release!: () => void;
    const current = new Promise<void>((resolve) => {
      release = resolve;
    });
    locks.set(key, current);
    await previous;
    return () => {
      release();
      if (locks.get(key) === current) {
        locks.delete(key);
      }
    };
  };

  const resolvePlatformTargets = async (
    userId: string,
    platforms: Platform[],
    accountSet?: number,
    accountLimit?: number,
    resolvePlatformTarget: ResolveCurrentPlatformTarget | undefined = options.resolvePlatformTarget
  ) => {
    if (!resolvePlatformTarget) {
      return undefined;
    }

    const targets: PlatformTargets = {};
    for (const platform of platforms) {
      const target = await resolvePlatformTarget({
        userId,
        platform,
        ...(accountSet !== undefined ? { accountSet } : {}),
        ...(accountLimit !== undefined ? { accountLimit } : {})
      });
      if (!target) {
        return undefined;
      }
      targets[platform] = target;
    }
    return normalizePersistedPlatformTargets(targets, platforms);
  };

  const respondWithManagedUploadError = (
    response: Parameters<RequestHandler>[1],
    error: unknown
  ) => {
    if (!(error instanceof ManagedUploadServiceError) && !(error instanceof UploadSessionConflictError)) {
      return false;
    }
    response.status(error instanceof UploadSessionConflictError ? 409 : error.statusCode).json({
      status: 'error',
      code: error.code,
      message: error.message
    });
    return true;
  };

  // This is a fast configuration gate for clients before they upload media. It
  // intentionally does not probe the external publisher, storage, queue, or a
  // user's platform connection; POST /posts repeats the same check at the
  // write boundary.
  router.get('/publishing/readiness', authMiddleware, (_request, response) => {
    response.setHeader('Cache-Control', 'private, no-store');
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    if (!socialPublishingEnabled) {
      response.status(503).json(socialPublishingUnavailableResponse);
      return;
    }

    response.json({
      status: 'ok',
      acceptingPosts: true,
      platformSettingsVersion
    });
  });

  router.get('/posts', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    const includeMedia = request.query.includeMedia === 'true';
    const rawLimit = request.query.limit;
    const parsedLimit = typeof rawLimit === 'string' && /^\d+$/.test(rawLimit)
      ? Number(rawLimit)
      : undefined;
    if (rawLimit !== undefined &&
      (parsedLimit === undefined || !Number.isSafeInteger(parsedLimit) || parsedLimit < 1)) {
      response.status(400).json({
        status: 'error',
        code: 'INVALID_POST_LIMIT',
        message: 'limit must be a positive integer'
      });
      return;
    }
    // Opt-in cursor pages (pageSize/cursor) for Calendar. Without them the
    // legacy complete list below is unchanged for installed apps.
    const pageRequest = readPostPageRequest(request.query);
    if (pageRequest === 'invalid' ||
      (pageRequest && (includeMedia || rawLimit !== undefined))) {
      response.status(400).json({
        status: 'error',
        code: 'INVALID_POST_PAGE',
        message: 'pageSize must be 1-100, cursor must come from a previous page, and neither combines with limit or includeMedia'
      });
      return;
    }
    const scheduledOnly = request.query.scheduled === 'true';
    // Opt-in Home read (scheduled=true&upcoming=true): only the owner's
    // waiting posts from a little before now, earliest first, bounded.
    // Without it the legacy list below is unchanged; older servers ignore it.
    const upcomingOnly = scheduledOnly && request.query.upcoming === 'true';
    if (upcomingOnly && pageRequest) {
      response.status(400).json({
        status: 'error',
        code: 'INVALID_POST_PAGE',
        message: 'upcoming does not combine with pageSize or cursor'
      });
      return;
    }

    response.setHeader('Cache-Control', 'private, no-store');
    const isLimitedList = includeMedia || parsedLimit !== undefined;
    // Opt-in for the newest-posts read: also the owner's reminder posts that
    // wait for the member, which newer posts push out of a short list. Older
    // servers ignore it.
    const waitingReminders = isLimitedList && !scheduledOnly && request.query.waitingReminders === 'true'
      ? (await store.listWaitingReminders?.({ userId: authUser.id, limit: 50 }) ?? [])
          .filter((post) => post.userId === authUser.id)
      : undefined;
    const upcomingPosts = upcomingOnly
      ? await listUpcomingPosts(authUser.id, Math.min(parsedLimit ?? defaultUpcomingPostLimit, 50))
      : undefined;
    const postPage = pageRequest
      ? await store.listPage({
          userId: authUser.id,
          scheduledOnly,
          limit: pageRequest.pageSize,
          ...(pageRequest.after ? { after: pageRequest.after } : {}),
          ...(pageRequest.activeSince ? { activeSince: pageRequest.activeSince } : {})
        })
      : undefined;
    const isLegacyList = !upcomingPosts && !postPage && !isLimitedList;
    let posts = (upcomingPosts ?? postPage?.posts ?? await store.list({
      userId: authUser.id,
      scheduledOnly,
      limit: isLimitedList ? Math.min(parsedLimit ?? 50, 50) : legacyPostListMaxPosts
    })).filter((post) => post.userId === authUser.id);
    // A bounded read comes back newest-created first; the legacy scheduled
    // list keeps answering earliest scheduled time first.
    if (isLegacyList && scheduledOnly) {
      posts = [...posts].sort((left, right) =>
        Date.parse(left.scheduledAt ?? '') - Date.parse(right.scheduledAt ?? ''));
    }
    // Bound the optional preview work before signing any private objects.
    // Legacy lists keep their existing ordering, up to legacyPostListMaxPosts.
    // The upcoming list is already bounded and keeps its schedule order.
    if (isLimitedList && !upcomingPosts) {
      posts = [...posts]
        .sort((left, right) => Date.parse(right.createdAt) - Date.parse(left.createdAt))
        .slice(0, Math.min(parsedLimit ?? 50, 50));
    }
    const answeredPosts = new Map([...posts, ...(waitingReminders ?? [])].map((post) => [post.id, post]));
    const ownedPostIds = new Set(answeredPosts.keys());
    // Independent reads: run together. The account-set read never throws.
    const [platformResults, accountSetLookup] = await Promise.all([
      platformPublishStore.listForPostIds
        ? platformPublishStore.listForPostIds([...ownedPostIds]).then((results) =>
            results.filter((result) => ownedPostIds.has(result.postId)))
        : Promise.resolve<RecordedPlatformPublish[]>([]),
      loadAccountSetLookup(authUser.id, [...answeredPosts.values()])
    ]);
    const resultsByPostId = new Map<string, RecordedPlatformPublish[]>();

    for (const result of platformResults) {
      const existingResults = resultsByPostId.get(result.postId) ?? [];
      existingResults.push(result);
      resultsByPostId.set(result.postId, existingResults);
    }

    const publicPosts = new Map(await Promise.all([...answeredPosts.values()].map(async (post) => {
      // Files deleted by media retention have no preview link. The
      // thumbnail is kept, so it keeps its link after that.
      const withMedia = includeMedia && !post.mediaDeletedAt;
      const [thumbnailUrl, coverImageUrl] = await Promise.all([
        includeMedia ? createOptionalPreviewUrl(post.thumbnailS3Key, authUser.id) : undefined,
        withMedia ? createOptionalPreviewUrl(post.coverImageS3Key, authUser.id) : undefined
      ]);
      const videoUrl = withMedia && !coverImageUrl
        ? await createOptionalPreviewUrl(post.videoS3Key, authUser.id)
        : undefined;
      const results = resultsByPostId.get(post.id) ?? [];
      return [post.id, {
        ...toPublicPost(post, { heldAtProvider: isHeldAtProvider(post.id, results), accountSetLookup }),
        ...(thumbnailUrl ? { thumbnailUrl } : {}),
        ...(coverImageUrl ? { coverImageUrl } : {}),
        ...(videoUrl ? { videoUrl } : {}),
        platformResults: results.map((result) => toPublicPlatformResult(result, post))
      }] as const;
    })));
    response.json({
      status: 'ok',
      posts: posts.map((post) => publicPosts.get(post.id)),
      ...(waitingReminders ? { waitingReminderPosts: waitingReminders.map((post) => publicPosts.get(post.id)) } : {}),
      ...(postPage ? { nextCursor: postPage.next ? encodePostPageCursor(postPage.next) : null } : {})
    });
  });

  // A notification or status refresh reads one owned row, never the full history.
  // Optional signed media is best-effort and cannot hide an otherwise valid post.
  router.get('/posts/:id', authMiddleware, async (request, response) => {
    response.setHeader('Cache-Control', 'private, no-store');
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    const post = await store.findOwned({ postId: String(request.params.id), userId: authUser.id });
    if (!post || post.userId !== authUser.id) {
      response.status(404).json({ status: 'error', code: 'POST_NOT_FOUND', message: 'Post not found' });
      return;
    }
    const results = platformPublishStore.listForPostIds
      ? (await platformPublishStore.listForPostIds([post.id])).filter((result) => result.postId === post.id)
      : [];
    // Post stats (POST_STATS_SYNC, paid plans): additive `stats` per platform.
    const platformStats = await options.readPostPlatformStats?.({ authUser, postId: post.id });
    const platformResults = results.map((result) => {
      const stats = platformStats?.get(result.platform);
      return { ...toPublicPlatformResult(result, post), ...(stats ? { stats } : {}) };
    });
    // Files deleted by media retention have no preview link. The thumbnail
    // is kept, so it keeps its link after that.
    const includeThumbnail = request.query.includeMedia === 'true';
    const includeMedia = includeThumbnail && !post.mediaDeletedAt;
    const [thumbnailUrl, coverImageUrl, videoUrl] = await Promise.all([
      includeThumbnail ? createOptionalPreviewUrl(post.thumbnailS3Key, authUser.id) : undefined,
      includeMedia ? createOptionalPreviewUrl(post.coverImageS3Key, authUser.id) : undefined,
      includeMedia ? createOptionalPreviewUrl(post.videoS3Key, authUser.id) : undefined
    ]);
    const accountSetLookup = await loadAccountSetLookup(authUser.id, [post]);
    response.json({ status: 'ok', post: {
      ...toPublicPost(post, { heldAtProvider: isHeldAtProvider(post.id, results), accountSetLookup }), platformResults,
      ...(thumbnailUrl ? { thumbnailUrl } : {}),
      ...(coverImageUrl ? { coverImageUrl } : {}),
      ...(videoUrl ? { videoUrl } : {})
    } });
  });

  // POST keeps the private caption/intent out of URLs and access logs. This
  // lookup is strictly read-only: no gates, quota, profile or queue mutations.
  router.post('/posts/submissions/recover', authMiddleware, async (request, response) => {
    response.setHeader('Cache-Control', 'private, no-store');
    const user = readAuthUser(response.locals);
    if (!user) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    const rawCaption: unknown = request.body?.caption;
    const videoS3Key = readRequiredString(request.body?.videoS3Key);
    const requestId = readOptionalClientRequestId(request.body?.clientRequestId);
    const platforms = readPlatforms(request.body?.platforms);
    const scheduledAt = readOptionalIsoDate(request.body?.scheduledAt);
    const coverImage = readOptionalCoverImageKey(request.body?.coverImageS3Key);
    const coverFrame = readOptionalCoverFrameTimeMs(request.body?.coverFrameTimeMs);
    const fingerprint = readOptionalMediaContentFingerprint(request.body?.mediaContentFingerprint);
    const platformVideos = readOptionalPlatformVideoS3Keys(request.body?.platformVideoS3Keys, platforms.value);
    if (typeof rawCaption !== 'string' || !videoS3Key || !requestId.ok || !requestId.value || !platforms.ok || platforms.hadDuplicates || !scheduledAt.ok || !coverImage.ok || !coverFrame.ok || !fingerprint.ok || !platformVideos.ok) {
      response.status(400).json({ status: 'error', code: 'INVALID_POST_SUBMISSION_RECOVERY', message: 'A valid original post submission intent is required.' });
      return;
    }
    let platformSettings;
    try {
      const originalSettings: unknown = request.body?.platformSettings;
      // Historical Mobile did not collect a Facebook choice. Only recovery
      // may fill its known historical PUBLISH default; immutable comparison
      // still rejects a stored PAGE_DRAFT or any different accepted intent.
      const recoverySettings = platforms.value.includes('FACEBOOK_REELS') &&
        originalSettings !== null && typeof originalSettings === 'object' &&
        !Array.isArray(originalSettings) &&
        !Object.prototype.hasOwnProperty.call(originalSettings, 'FACEBOOK_REELS')
        ? { ...originalSettings, FACEBOOK_REELS: { publishMode: 'PUBLISH' } }
        : originalSettings;
      platformSettings = normalizePersistedPlatformSettings(recoverySettings, platforms.value);
    } catch {
      response.status(400).json({ status: 'error', code: 'INVALID_POST_SUBMISSION_RECOVERY', message: 'A valid original post submission intent is required.' });
      return;
    }
    const caption = readPostCaption(rawCaption, platforms.value, platformSettings);
    if (caption === undefined) {
      response.status(400).json({ status: 'error', code: 'INVALID_POST_SUBMISSION_RECOVERY', message: 'A valid original post submission intent is required.' });
      return;
    }
    const input = {
      userId: user.id, caption, videoS3Key, platforms: platforms.value, platformSettings,
      ...(platformVideos.value ? { platformVideoS3Keys: platformVideos.value } : {}),
      ...(scheduledAt.value ? { scheduledAt: scheduledAt.value } : {}),
      ...(coverImage.value ? { coverImageS3Key: coverImage.value } : {}),
      ...(coverFrame.value !== undefined ? { coverFrameTimeMs: coverFrame.value } : {}),
      ...(fingerprint.value ? { mediaContentFingerprint: fingerprint.value } : {})
    };
    const runRead: RunWithActiveOwner = options.runWithOwnerLifetime ?? (async (_owner, operation) => operation());
    const sendError = (error: unknown) => {
      if (respondWithManagedUploadError(response, error)) return;
      response.status(503).json({ status: 'error', code: 'POST_SUBMISSION_RECOVERY_UNAVAILABLE', message: 'The original post submission could not be checked. Please try again.' });
    };
    try {
      const outcome = await runRead(user.id, async () => {
        try {
          await options.assertOwnerActive?.(user.id);
          const post = await store.findIdempotent({ userId: user.id, clientRequestId: requestId.value! });
          await options.assertOwnerActive?.(user.id);
          return { post, matches: post ? isMatchingIdempotentIntent(post, input) : false };
        } catch (error) {
          // A failed local read must not retain a remote-write uncertainty ticket.
          return { error };
        }
      });
      if ('error' in outcome) { sendError(outcome.error); return; }
      if (!outcome.post) {
        response.status(404).json({ status: 'error', code: 'POST_SUBMISSION_NOT_FOUND', message: 'No accepted post submission was found.' });
        return;
      }
      if (!outcome.matches) {
        response.status(409).json(idempotencyKeyReusedResponse);
        return;
      }
      response.json({ status: 'ok', post: await toAnsweredPost(outcome.post), idempotentReplay: true, recovered: true });
    } catch (error) { sendError(error); }
  });

  // Read-only check before the app sends several posts one by one (a clip
  // group, or one post per channel with separate times): 409
  // PLATFORM_DAILY_LIMIT_REACHED when the posts together would go over a
  // daily per-platform limit, so the app can stop before uploading or
  // creating any of them. POST /posts checks every post again.
  router.post('/posts/daily-limit-check', authMiddleware, async (request, response) => {
    response.setHeader('Cache-Control', 'private, no-store');
    // Nothing here creates a social post, so an error never keeps the
    // owner's operation ticket.
    response.locals.ownerOperationNoRemoteCreate = true;
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    if (!socialPublishingEnabled) {
      response.status(503).json(socialPublishingUnavailableResponse);
      return;
    }
    const rawPosts: unknown = request.body?.posts;
    const sendInvalid = () => response.status(400).json({
      status: 'error',
      code: 'INVALID_DAILY_LIMIT_CHECK',
      message: `posts must list 1-${maxDailyLimitCheckPosts} posts, each with valid platforms and an optional scheduledAt and accountSet`
    });
    if (!Array.isArray(rawPosts) || rawPosts.length < 1 || rawPosts.length > maxDailyLimitCheckPosts) {
      sendInvalid();
      return;
    }
    const items: Array<{ platforms: Platform[]; scheduledAt?: string; accountSet?: number; inboxDraft: boolean }> = [];
    for (const raw of rawPosts) {
      const item = raw !== null && typeof raw === 'object' && !Array.isArray(raw)
        ? raw as Record<string, unknown> : undefined;
      const platforms = readPlatforms(item?.platforms);
      const scheduledAt = readOptionalIsoDate(item?.scheduledAt);
      const accountSet = readOptionalAccountSet(item?.accountSet, options.socialAccountSetMax);
      if (!item || !platforms.ok || platforms.hadDuplicates || !scheduledAt.ok || !accountSet.ok) {
        sendInvalid();
        return;
      }
      if (findUnavailablePlatform(platforms.value, options.publishProvider === 'POSTPROXY')) {
        response.status(409).json(platformNotAvailableResponse);
        return;
      }
      // Only the TikTok inbox-draft choice matters here; the full settings
      // are checked when each post is created.
      const settings = item.platformSettings;
      const tikTok = settings !== null && typeof settings === 'object' && !Array.isArray(settings)
        ? (settings as Record<string, unknown>).TIKTOK : undefined;
      items.push({
        platforms: platforms.value,
        ...(scheduledAt.value ? { scheduledAt: scheduledAt.value } : {}),
        ...(accountSet.value !== undefined ? { accountSet: accountSet.value } : {}),
        inboxDraft: platforms.value.includes('TIKTOK') && tikTok !== null && typeof tikTok === 'object' &&
          (tikTok as Record<string, unknown>).publishMode === 'INBOX_DRAFT'
      });
    }

    const plan = await subscriptionStore.getPlan(authUser);
    const accountLimit = options.readSocialAccountSetLimit
      ? await options.readSocialAccountSetLimit(authUser.id, plan)
      : readSocialAccountSetLimit(plan, options.socialMultiAccountEnabled);
    // Reminder channels are exempt from the daily limits.
    dropReminderPlatformItems(items);
    // The free plan on PostPeer: the same platform refusal POST /posts gives.
    if (options.readMemberPublishing &&
        items.some((item) => readPlanLockedPlatforms(plan, item.platforms).length > 0)) {
      response.status(403).json(planPlatformNotIncludedResponse);
      return;
    }
    const resolvePlatformTarget = options.readMemberPublishing
      ? (await options.readMemberPublishing({ userId: authUser.id, plan })).resolvePlatformTarget
      : options.resolvePlatformTarget;
    const planned: PlannedPlatformPost[] = [];
    for (const item of items) {
      let platformTargets: PlatformTargets | undefined;
      if (resolvePlatformTarget) {
        try {
          platformTargets = await resolvePlatformTargets(
            authUser.id, item.platforms, item.accountSet, accountLimit, resolvePlatformTarget
          );
        } catch (error) {
          if (error instanceof SocialAccountLockedError) {
            response.status(409).json(socialAccountLockedResponse);
            return;
          }
          if (error instanceof SocialAccountReconnectRequiredError) {
            response.status(409).json(socialAccountReconnectRequiredResponse);
            return;
          }
          // A TikTok refusal from the target lookup keeps its code.
          if (error instanceof TikTokPublishingError) {
            response.status(error.statusCode).json({ status: 'error', code: error.code, message: error.message });
            return;
          }
          console.error('Platform target lookup failed:', error);
          response.status(503).json({
            status: 'error',
            code: 'PLATFORM_TARGET_LOOKUP_FAILED',
            message: 'Connected accounts could not be checked. Please try again.'
          });
          return;
        }
        if (!platformTargets) {
          response.status(409).json(platformTargetUnavailableResponse);
          return;
        }
      }
      planned.push({
        platforms: item.platforms,
        ...(item.scheduledAt ? { scheduledAt: item.scheduledAt } : {}),
        ...(item.inboxDraft ? { platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' as const } } } : {}),
        ...(platformTargets ? { platformTargets } : {})
      });
    }

    const refusal = await readPlatformDailyLimitRefusal(authUser.id, planned, {
      accountSets: items.map((item) => item.accountSet)
    });
    if (refusal) {
      response.status(409).json(refusal);
      return;
    }
    response.json({ status: 'ok' });
  });

  router.post('/posts', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    const videoS3Key = readRequiredString(request.body?.videoS3Key);
    const clientRequestIdResult = readOptionalClientRequestId(request.body?.clientRequestId);
    const clientRequestId = clientRequestIdResult.value;
    const mediaFingerprintResult = readOptionalMediaContentFingerprint(request.body?.mediaContentFingerprint);
    const mediaContentFingerprint = mediaFingerprintResult.value;
    const platformsResult = readPlatforms(request.body?.platforms);
    const platformSettingsResult = readPlatformSettings(
      request.body?.platformSettings,
      platformsResult.value
    );
    const caption = readPostCaption(
      request.body?.caption,
      platformsResult.value,
      platformSettingsResult.ok ? platformSettingsResult.value : undefined
    );
    const platformVideoKeysResult = readOptionalPlatformVideoS3Keys(
      request.body?.platformVideoS3Keys,
      platformsResult.value
    );
    const platformVideoS3Keys = platformVideoKeysResult.value;
    const scheduledAtResult = readOptionalIsoDate(request.body?.scheduledAt);
    const scheduledAt = scheduledAtResult.value;
    const coverImageKeyResult = readOptionalCoverImageKey(request.body?.coverImageS3Key);
    const coverFrameTimeResult = readOptionalCoverFrameTimeMs(request.body?.coverFrameTimeMs);
    // Display-only and not part of the publishing intent: a replay below
    // answers with the accepted post whatever thumbnail the retry sends.
    const thumbnailKeyResult = readOptionalCoverImageKey(request.body?.thumbnailS3Key);
    const subscriptionPlanOverride = readSubscriptionPlanOverride(request.body?.subscriptionPlan);
    const accountSetResult = readOptionalAccountSet(request.body?.accountSet, options.socialAccountSetMax);
    // Display only and not part of the publishing intent: a replay answers
    // with the accepted post and its own group.
    const sendGroupIdResult = readOptionalSendGroupId(request.body?.sendGroupId);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    if (!socialPublishingEnabled) {
      response.status(503).json(socialPublishingUnavailableResponse);
      return;
    }

    if (
      clientRequestId &&
      caption !== undefined &&
      videoS3Key &&
      platformsResult.ok &&
      !platformsResult.hadDuplicates &&
      platformSettingsResult.ok &&
      scheduledAtResult.ok &&
      coverImageKeyResult.ok &&
      coverFrameTimeResult.ok &&
      mediaFingerprintResult.ok &&
      platformVideoKeysResult.ok
    ) {
      const existing = await store.findIdempotent({
        userId: authUser.id,
        clientRequestId
      });
      if (existing) {
        const replayInput: CreatePostWithinMonthlyLimitInput = {
          userId: authUser.id,
          clientRequestId,
          caption,
          videoS3Key,
          ...(platformVideoS3Keys ? { platformVideoS3Keys } : {}),
          ...(mediaContentFingerprint ? { mediaContentFingerprint } : {}),
          ...(coverImageKeyResult.value
            ? { coverImageS3Key: coverImageKeyResult.value }
            : {}),
          ...(coverFrameTimeResult.value !== undefined
            ? { coverFrameTimeMs: coverFrameTimeResult.value }
            : {}),
          platforms: platformsResult.value,
          platformSettings: platformSettingsResult.value,
          scheduledAt,
          monthlyPostUnitLimit: 0,
          now: now().toISOString()
        };

        if (!isMatchingIdempotentIntent(existing, replayInput)) {
          response.status(409).json(idempotencyKeyReusedResponse);
          return;
        }

        const releaseOwner = await ownerMutationLock.acquire(authUser.id);
        try {
          await options.assertOwnerActive?.(authUser.id);
          const current = await store.findIdempotent({
            userId: authUser.id,
            clientRequestId
          });
          if (current) {
            if (!isMatchingIdempotentIntent(current, replayInput)) {
              response.status(409).json(idempotencyKeyReusedResponse);
              return;
            }
            if (current.status === 'FAILED') {
              response.status(409).json(idempotentPostFailedResponse(current.id));
              return;
            }
            const publishJob =
              current.status === 'QUEUED'
                ? await publishQueue.ensureEnqueued(current)
                : undefined;
            await ensureProviderRows(current);
            response.status(200).json({
              status: 'ok',
              post: await toAnsweredPost(current),
              ...(publishJob ? { publishJob } : {}),
              idempotentReplay: true
            });
            return;
          }
        } catch (error) {
          if (respondWithManagedUploadError(response, error)) {
            return;
          }
          console.error('Publish queue recovery failed:', error);
          response.status(503).json({
            status: 'error',
            code: 'PUBLISH_QUEUE_UNAVAILABLE',
            message: 'Publish queue is temporarily unavailable. Please try again.'
          });
          return;
        } finally {
          releaseOwner();
        }
      }
    }

    if (caption === undefined || !videoS3Key) {
      response.status(400).json({
        status: 'error',
        message: 'caption, videoS3Key, and at least one valid platform are required'
      });
      return;
    }

    if (
      !platformsResult.ok ||
      (clientRequestId !== undefined && platformsResult.hadDuplicates)
    ) {
      response.status(400).json(invalidPlatformsResponse);
      return;
    }

    // Threads goes only through PostProxy; other publishing modes refuse it
    // before its settings are read.
    if (findUnavailablePlatform(platformsResult.value, options.publishProvider === 'POSTPROXY')) {
      response.status(409).json(platformNotAvailableResponse);
      return;
    }

    if (!platformSettingsResult.ok) {
      response.status(400).json(invalidPlatformSettingsResponse);
      return;
    }

    if (!clientRequestIdResult.ok) {
      response.status(400).json(invalidClientRequestIdResponse);
      return;
    }

    if (!mediaFingerprintResult.ok) {
      response.status(400).json({ status: 'error', code: 'INVALID_MEDIA_CONTENT_FINGERPRINT',
        message: 'mediaContentFingerprint must be a lowercase SHA-256 digest when provided' });
      return;
    }

    const platforms = platformsResult.value;
    const platformSettings = platformSettingsResult.value;

    const threadsTopic = platformSettings.THREADS?.topicTag;
    if (threadsTopic !== undefined && !isValidThreadsTopicTag(threadsTopic)) {
      response.status(400).json(threadsTopicInvalidResponse);
      return;
    }

    // Matching accepted requests were recovered above. Only new publishing
    // intents are subject to these guards, before media/provider/quota work.
    const captionIssue = readPlatformCaptionIssue(caption, platforms, platformSettings) ??
      readCaptionStorageIssue(caption, platforms, platformSettings);
    if (captionIssue) {
      response.status(400).json({ status: 'error', code: 'PLATFORM_CAPTION_INVALID', ...captionIssue });
      return;
    }

    // Settings PostProxy cannot honour; true when the refusal was sent.
    const refusePostProxyOnlySettings = () => {
      if (platformSettings.FACEBOOK_REELS?.publishMode === 'PAGE_DRAFT') {
        response.status(400).json(facebookPageDraftUnavailableResponse);
        return true;
      }
      // PostProxy's TikTok accounts publish Direct Post videos publicly, so
      // the private Direct Post default of very old apps cannot be honoured:
      // it is refused like a Direct Post with the switch off, instead of
      // changing its outcome. A member-chosen Direct Post is checked below
      // against the fixed public-only options (buildPostProxyTikTokCreatorInfo).
      const tikTok = platformSettings.TIKTOK;
      if (tikTok?.publishMode === 'DIRECT_POST' && !isExplicitTikTokDirectSettings(tikTok)) {
        const disabled = createTikTokDirectPostDisabledError();
        response.status(disabled.statusCode).json({ status: 'error', code: disabled.code, message: disabled.message });
        return true;
      }
      return false;
    };

    // An automatic first comment only PostProxy can post, never PostDee's
    // own TikTok runner (automaticFirstComment.ts); true when the refusal was sent.
    const refuseUnavailableFirstComment = (publishProvider: PostPublishProvider | undefined, tikTokDirect = false) => {
      if (!hasUnavailableFirstComment(platformSettings, publishProvider, tikTokDirect)) return false;
      response.status(409).json(firstCommentNotAvailableResponse);
      return true;
    };

    // With the free plan on PostPeer the provider is known only after the
    // plan is read (below).
    if (!options.readMemberPublishing && options.publishProvider === 'POSTPROXY' && refusePostProxyOnlySettings()) {
      return;
    }
    if (!options.readMemberPublishing && refuseUnavailableFirstComment(options.publishProvider)) return;

    if (!scheduledAtResult.ok) {
      response.status(400).json({
        status: 'error',
        message: 'scheduledAt must be a valid ISO date'
      });
      return;
    }

    if (!coverImageKeyResult.ok) {
      response.status(400).json({
        status: 'error',
        message: 'coverImageS3Key must be a non-empty string when provided'
      });
      return;
    }

    if (!coverFrameTimeResult.ok) {
      response.status(400).json({
        status: 'error',
        message: 'coverFrameTimeMs must be a non-negative integer when provided'
      });
      return;
    }

    if (!thumbnailKeyResult.ok) {
      response.status(400).json(postThumbnailInvalidResponse(
        'thumbnailS3Key must be a non-empty string when provided'
      ));
      return;
    }

    if (!accountSetResult.ok) {
      response.status(400).json(accountSetInvalidResponse(options.socialAccountSetMax));
      return;
    }

    if (!sendGroupIdResult.ok) {
      response.status(400).json(invalidSendGroupIdResponse);
      return;
    }

    const accountSet = accountSetResult.value;
    const sendGroupId = sendGroupIdResult.value;
    const coverImageS3Key = coverImageKeyResult.value;
    const coverFrameTimeMs = coverFrameTimeResult.value;
    const thumbnailS3Key = thumbnailKeyResult.value;
    const requestNow = now();
    // Distinct extra files; FACEBOOK_REELS and YOUTUBE_SHORTS may share one.
    const extraVideoS3Keys = platformVideoStorageKeys(platformVideoS3Keys);

    if (
      !platformVideoKeysResult.ok ||
      extraVideoS3Keys.some((key) => key === videoS3Key || key === coverImageS3Key)
    ) {
      response.status(400).json(invalidPlatformVideoS3KeysResponse);
      return;
    }

    if (scheduledAt && isScheduleInPastOrPresent(scheduledAt, requestNow)) {
      response.status(400).json({
        status: 'error',
        code: 'SCHEDULE_MUST_BE_FUTURE',
        message: 'scheduledAt must be in the future'
      });
      return;
    }

    if (
      !isStorageKeyOwnedByUser({ videoS3Key, userId: authUser.id }) ||
      extraVideoS3Keys.some((key) => !isStorageKeyOwnedByUser({ videoS3Key: key, userId: authUser.id }))
    ) {
      response.status(403).json({
        status: 'error',
        message: 'Selected media does not belong to the authenticated user'
      });
      return;
    }

    if (
      coverImageS3Key &&
      !isStorageKeyOwnedByUser({
        videoS3Key: coverImageS3Key,
        userId: authUser.id
      })
    ) {
      response.status(403).json({
        status: 'error',
        message: 'Selected cover does not belong to the authenticated user'
      });
      return;
    }

    if (
      options.assertUploadReady ||
      (coverImageS3Key && options.assertCoverUploadReady)
    ) {
      try {
        if (options.assertUploadReady) {
          await options.assertUploadReady(authUser.id, videoS3Key);
          for (const key of extraVideoS3Keys) {
            await options.assertUploadReady(authUser.id, key);
          }
        }
        if (coverImageS3Key) {
          const assertCoverUploadReady =
            options.assertCoverUploadReady ?? options.assertUploadReady;
          await assertCoverUploadReady?.(authUser.id, coverImageS3Key);
        }
      } catch (error) {
        if (!(error instanceof ManagedUploadServiceError)) {
          throw error;
        }

        response.status(error.statusCode).json({
          status: 'error',
          code: error.code,
          message: error.message
        });
        return;
      }
    }

    if (thumbnailS3Key) {
      if (!isStorageKeyOwnedByUser({ videoS3Key: thumbnailS3Key, userId: authUser.id })) {
        response.status(403).json(postThumbnailInvalidResponse(
          'Selected thumbnail does not belong to the authenticated user'
        ));
        return;
      }
      // Media retention deletes the videos and cover. A thumbnail sharing
      // one of those files would disappear with it.
      if (thumbnailS3Key === videoS3Key || thumbnailS3Key === coverImageS3Key ||
          extraVideoS3Keys.includes(thumbnailS3Key)) {
        response.status(400).json(postThumbnailInvalidResponse(
          'thumbnailS3Key must be its own upload, not the video or cover'
        ));
        return;
      }
      try {
        await options.assertThumbnailUploadReady?.(authUser.id, thumbnailS3Key);
      } catch (error) {
        if (!(error instanceof ManagedUploadServiceError)) {
          throw error;
        }
        response.status(409).json(postThumbnailInvalidResponse(
          'The thumbnail must be a finished JPEG upload of at most 256 KiB'
        ));
        return;
      }
      // A thumbnail of a deleted post whose file deletion started. It is
      // display-only, so the app sends the post again without it instead of
      // uploading the clip again.
      if (await store.hasDeletedMedia?.({ userId: authUser.id, storageKeys: [thumbnailS3Key] })) {
        response.status(409).json(postThumbnailInvalidResponse(
          'The thumbnail was deleted with an earlier post'
        ));
        return;
      }
    }

    // Files of finished posts are deleted after the media retention period,
    // and files of deleted posts a day after the delete. A new post must not
    // point at one: the provider could not fetch it. A
    // replay of the original request was answered above and never gets here.
    // This early answer saves the plan checks; the post store checks again
    // under the owner lock when it inserts the post.
    if (await store.hasDeletedMedia?.({
      userId: authUser.id,
      storageKeys: postStorageKeys({ videoS3Key, platformVideoS3Keys, coverImageS3Key })
    })) {
      response.status(409).json(uploadMediaExpiredResponse);
      return;
    }

    if (!subscriptionPlanOverride.ok) {
      response.status(400).json({
        status: 'error',
        message: subscriptionPlanOverride.message
      });
      return;
    }

    if (subscriptionPlanOverride.plan && !allowSubscriptionPlanOverride) {
      response.status(403).json({
        status: 'error',
        code: 'SUBSCRIPTION_PLAN_OVERRIDE_DISABLED',
        message: 'subscriptionPlan overrides are only available in local mock development'
      });
      return;
    }

    let subscriptionPlan =
      subscriptionPlanOverride.plan ?? (await subscriptionStore.getPlan(authUser));

    if (scheduledAt && !canSchedulePosts(subscriptionPlan)) {
      response.status(402).json({
        status: 'error',
        code: 'PAID_PLAN_REQUIRED',
        message: 'Cloud Scheduling requires the Starter or Pro plan'
      });
      return;
    }

    const maxScheduleAheadDays = maxScheduleAheadDaysByPlan[subscriptionPlan];
    if (scheduledAt && isScheduleBeyondLimit(scheduledAt, requestNow, maxScheduleAheadDays)) {
      response.status(400).json({
        status: 'error',
        code: 'SCHEDULE_LIMIT_EXCEEDED',
        message: `Posts can be scheduled up to ${maxScheduleAheadDays} days in advance`,
        maxScheduleAheadDays
      });
      return;
    }

    if (subscriptionPlan === 'BASIC' && !authUser.phoneVerified) {
      response.status(403).json({
        status: 'error',
        code: 'PHONE_VERIFICATION_REQUIRED',
        message: 'Phone verification is required to use the Basic free post quota'
      });
      return;
    }

    // Included sets plus counted bought extra sets (socialAccountSetLimit.ts);
    // without a reader the plan's limit as before.
    const socialAccountLimit = options.readSocialAccountSetLimit
      ? await options.readSocialAccountSetLimit(authUser.id, subscriptionPlan)
      : readSocialAccountSetLimit(subscriptionPlan, options.socialMultiAccountEnabled);

    const reminderRoute = routeReminderPost(options.reminderChannels, { request, platforms }, response);
    if (!reminderRoute) return;
    const reminderPost = reminderRoute.reminder !== undefined;

    // The free plan on PostPeer: the plan's platforms, then the member's
    // provider for the account lookup and the stored post.
    if (!reminderPost && options.readMemberPublishing && readPlanLockedPlatforms(subscriptionPlan, platforms).length > 0) {
      response.status(403).json(planPlatformNotIncludedResponse);
      return;
    }
    const memberPublishing = !reminderPost && options.readMemberPublishing
      ? await options.readMemberPublishing({ userId: authUser.id, plan: subscriptionPlan })
      : undefined;
    if (memberPublishing?.publishProvider === 'POSTPROXY' && refusePostProxyOnlySettings()) {
      return;
    }
    if (memberPublishing && refuseUnavailableFirstComment(memberPublishing.publishProvider)) return;
    const routed = reminderRoute.reminder ?? memberPublishing;
    const publishProvider = routed ? routed.publishProvider : options.publishProvider;
    const resolvePlatformTarget = routed ? routed.resolvePlatformTarget : options.resolvePlatformTarget;

    let platformTargets: PlatformTargets | undefined;
    if (resolvePlatformTarget) {
      try {
        platformTargets = await resolvePlatformTargets(
          authUser.id, platforms, accountSet, socialAccountLimit, resolvePlatformTarget
        );
      } catch (error) {
        if (error instanceof SocialAccountLockedError) {
          response.status(409).json(socialAccountLockedResponse);
          return;
        }
        if (error instanceof SocialAccountReconnectRequiredError) {
          response.status(409).json(socialAccountReconnectRequiredResponse);
          return;
        }
        // A TikTok refusal from the target lookup keeps its code.
        if (error instanceof TikTokPublishingError) {
          response.status(error.statusCode).json({ status: 'error', code: error.code, message: error.message });
          return;
        }
        console.error('Platform target lookup failed:', error);
        response.status(503).json({
          status: 'error',
          code: 'PLATFORM_TARGET_LOOKUP_FAILED',
          message: 'Connected accounts could not be checked. Please try again.'
        });
        return;
      }
      if (!platformTargets) {
        response.status(409).json(platformTargetUnavailableResponse);
        return;
      }
    }

    // Known only once the TikTok account is looked up (TIKTOK_PUBLISHER=direct).
    const tikTokDirectDelivery = isTikTokDirectDelivery({
      ...(publishProvider ? { publishProvider } : {}),
      platforms, ...(platformTargets ? { platformTargets } : {})
    });
    if (tikTokDirectDelivery && refuseUnavailableFirstComment(publishProvider, true)) return;

    // Null: unlimited (no plan since 2026-12-09), which never takes add-on units.
    let monthlyPostLimit = monthlyPostUnitLimits[subscriptionPlan];
    const idempotentInput: CreatePostWithinMonthlyLimitInput = {
      userId: authUser.id,
      ...(clientRequestId ? { clientRequestId } : {}),
      caption,
      videoS3Key,
      ...(platformVideoS3Keys ? { platformVideoS3Keys } : {}),
      ...(mediaContentFingerprint ? { mediaContentFingerprint } : {}),
      ...(coverImageS3Key ? { coverImageS3Key } : {}),
      ...(coverFrameTimeMs !== undefined ? { coverFrameTimeMs } : {}),
      ...(thumbnailS3Key ? { thumbnailS3Key } : {}),
      platforms,
      platformSettings,
      ...(platformTargets ? { platformTargets } : {}),
      ...(sendGroupId ? { sendGroupId } : {}),
      scheduledAt,
      ...(publishProvider ? { publishProvider } : {}),
      ...(tikTokDirectDelivery ? { tikTokDirectDelivery: true } : {}),
      monthlyPostUnitLimit: monthlyPostLimit,
      ...(subscriptionPlan !== 'BASIC' && monthlyPostLimit !== null
        ? { includeMonthlyAddons: true } : {}),
      now: requestNow.toISOString()
    };
    const releaseCreation = await acquireLock(
      creationLocks,
      clientRequestId
        ? buildIdempotentPostId({ userId: authUser.id, clientRequestId })
        : `legacy:${randomUUID()}`
    );

    try {
      const releaseOwner = await ownerMutationLock.acquire(authUser.id);
      try {
        try {
          await options.assertOwnerActive?.(authUser.id);
        } catch (error) {
          if (respondWithManagedUploadError(response, error)) {
            return;
          }
          throw error;
        }

        const tikTokSettings = platformSettings.TIKTOK;
        if (isExplicitTikTokDirectSettings(tikTokSettings) && clientRequestId) {
          const accepted = await store.findIdempotent({ userId: authUser.id, clientRequestId });
          if (accepted) {
            if (!isMatchingIdempotentIntent(accepted, idempotentInput)) {
              response.status(409).json(idempotencyKeyReusedResponse);
              return;
            }
            if (accepted.status === 'FAILED') {
              response.status(409).json(idempotentPostFailedResponse(accepted.id));
              return;
            }
            const publishJob = accepted.status === 'QUEUED' ? await publishQueue.ensureEnqueued(accepted) : undefined;
            await ensureProviderRows(accepted);
            response.status(200).json({
              status: 'ok', post: await toAnsweredPost(accepted),
              ...(publishJob ? { publishJob } : {}), idempotentReplay: true
            });
            return;
          }
        }

        if (platformTargets && resolvePlatformTarget) {
          let currentTargets: PlatformTargets | undefined;
          try {
            currentTargets = await resolvePlatformTargets(
              authUser.id, platforms, accountSet, socialAccountLimit, resolvePlatformTarget
            );
          } catch (error) {
            if (error instanceof SocialAccountLockedError) {
              response.status(409).json(socialAccountLockedResponse);
              return;
            }
            if (error instanceof SocialAccountReconnectRequiredError) {
              response.status(409).json(socialAccountReconnectRequiredResponse);
              return;
            }
            // A TikTok refusal from the target lookup keeps its code.
            if (error instanceof TikTokPublishingError) {
              response.status(error.statusCode).json({ status: 'error', code: error.code, message: error.message });
              return;
            }
            console.error('Platform target revalidation failed:', error);
            response.status(503).json({
              status: 'error',
              code: 'PLATFORM_TARGET_LOOKUP_FAILED',
              message: 'Connected accounts could not be checked. Please try again.'
            });
            return;
          }
          if (
            !currentTargets ||
            !arePlatformTargetsEqual(platformTargets, currentTargets, platforms)
          ) {
            response.status(409).json(platformTargetUnavailableResponse);
            return;
          }
        }

        if (isExplicitTikTokDirectSettings(tikTokSettings)) {
          try {
            // Accepted intents were replayed above. A new explicit Direct Post
            // stops here while the switch is off: no creator lookup, store,
            // quota or queue work. Legacy defaults and Inbox drafts are untouched.
            if (!tikTokDirectPostEnabled) throw createTikTokDirectPostDisabledError();
            validateTikTokDirectCaption(readEffectivePlatformCaption(caption, 'TIKTOK', platformSettings));
            const target = platformTargets?.TIKTOK;
            if (!target || !options.resolveTikTokCreatorInfo || !resolvePlatformTarget) {
              throw new TikTokPublishingError(
                'TIKTOK_PUBLISHING_UNAVAILABLE', 503, 'TikTok direct publishing is not available.'
              );
            }
            if (tikTokSettings.creatorInfoRevision !== buildTikTokConnectionRevision({ userId: authUser.id, target })) {
              throw new TikTokPublishingError(
                'TIKTOK_CONNECTION_CHANGED', 409, 'The connected TikTok account changed. Review the post again.'
              );
            }
            const info = await options.resolveTikTokCreatorInfo({ userId: authUser.id, target });
            validateTikTokDirectSettings(info, tikTokSettings);
            await options.assertOwnerActive?.(authUser.id);
            const currentTarget = await resolvePlatformTarget({
              userId: authUser.id,
              platform: 'TIKTOK',
              ...(accountSet !== undefined ? { accountSet } : {}),
              accountLimit: socialAccountLimit
            });
            if (
              !currentTarget ||
              tikTokSettings.creatorInfoRevision !== buildTikTokConnectionRevision({ userId: authUser.id, target: currentTarget })
            ) throw new TikTokPublishingError(
              'TIKTOK_CONNECTION_CHANGED', 409, 'The connected TikTok account changed. Review the post again.'
            );
          } catch (error) {
            if (respondWithManagedUploadError(response, error)) return;
            const safe = error instanceof TikTokPublishingError ? error : new TikTokPublishingError(
              'TIKTOK_CREATOR_INFO_UNAVAILABLE', 503, 'TikTok publishing options could not be checked. Please try again.'
            );
            response.status(safe.statusCode).json({ status: 'error', code: safe.code, message: safe.message });
            return;
          }
        }

        if (scheduledAt) {
          // A matching intent accepted while this request waited keeps its original
          // entitlement. Only new schedules must recheck the plan under the owner lock.
          const acceptedPost = clientRequestId
            ? await store.findIdempotent({ userId: authUser.id, clientRequestId })
            : undefined;
          if (!acceptedPost) {
            subscriptionPlan = subscriptionPlanOverride.plan ?? (await subscriptionStore.getPlan(authUser));
            if (!canSchedulePosts(subscriptionPlan)) {
              response.status(402).json({
                status: 'error',
                code: 'PAID_PLAN_REQUIRED',
                message: 'Cloud Scheduling requires the Starter or Pro plan'
              });
              return;
            }
            const currentMaxDays = maxScheduleAheadDaysByPlan[subscriptionPlan];
            if (isScheduleBeyondLimit(scheduledAt, requestNow, currentMaxDays)) {
              response.status(400).json({
                status: 'error',
                code: 'SCHEDULE_LIMIT_EXCEEDED',
                message: `Posts can be scheduled up to ${currentMaxDays} days in advance`,
                maxScheduleAheadDays: currentMaxDays
              });
              return;
            }
            monthlyPostLimit = monthlyPostUnitLimits[subscriptionPlan];
            idempotentInput.monthlyPostUnitLimit = monthlyPostLimit;
            if (monthlyPostLimit !== null) idempotentInput.includeMonthlyAddons = true;
            else delete idempotentInput.includeMonthlyAddons;
          }
        }

        if (scheduledAt && isScheduleInPastOrPresent(scheduledAt, now())) {
          response.status(400).json({
            status: 'error',
            code: 'SCHEDULE_MUST_BE_FUTURE',
            message: 'scheduledAt must be in the future'
          });
          return;
        }

        // New intents only: a replay of an accepted post answers with it.
        const alreadyAccepted = clientRequestId
          ? await store.findIdempotent({ userId: authUser.id, clientRequestId })
          : undefined;
        if (!alreadyAccepted) {
          const refusal = await readPlatformDailyLimitRefusal(authUser.id, [{
            platforms,
            ...(scheduledAt ? { scheduledAt } : {}),
            platformSettings,
            ...(platformTargets ? { platformTargets } : {})
          }], { accountSets: [accountSet] });
          if (refusal) {
            response.status(409).json(refusal);
            return;
          }
        }

        // The set the new post goes to, kept beside the account snapshot (never
        // inside it): the requested set, else the set of the accounts the
        // targets resolved to (the primary set). Unknown leaves it unset.
        let postAccountSet = platformTargets ? accountSet : undefined;
        if (platformTargets && postAccountSet === undefined && !alreadyAccepted && options.readAccountSetNumbers) {
          try {
            postAccountSet = readPostAccountSet({ platforms, platformTargets },
              await options.readAccountSetNumbers(authUser.id));
          } catch (error) {
            console.error('Account set lookup for a new post failed:', error);
          }
        }

        const user = await userStore.ensure(authUser);
        // Basic: the welcome grant is the whole allowance, counted inside its
        // window (claimed now if this is the first time). A replay of an
        // accepted post skips it; the store answers with that post.
        let freeWelcomeState: FreeWelcomeState | undefined;
        if (subscriptionPlan === 'BASIC' && !alreadyAccepted) {
          try {
            freeWelcomeState = await freeWelcome.read({ authUser, plan: subscriptionPlan, now: now() });
          } catch (error) {
            // Fail closed: nothing is posted without a confirmed allowance.
            reportMonitoringError(error, { operation: 'posts.freeWelcome' });
            console.error('Free welcome grant read failed:', error instanceof Error ? error.message : error);
            response.status(503).json(freeWelcomeUnavailableResponse);
            return;
          }
          const allowance = readFreeWelcomePostAllowance(freeWelcomeState);
          idempotentInput.monthlyPostUnitLimit = allowance.limit;
          if (allowance.quotaWindow) idempotentInput.quotaWindow = allowance.quotaWindow;
          delete idempotentInput.includeMonthlyAddons;
        }
        let createResult;
        try {
          createResult = await store.createWithinMonthlyLimit({
            ...idempotentInput,
            ...(postAccountSet !== undefined ? { accountSet: postAccountSet } : {}),
            ...readReminderPostUnitFields(reminderPost, subscriptionPlan),
            userId: user.id,
            now: now().toISOString()
          });
        } catch (error) {
          if (!(error instanceof PostIdempotencyKeyReusedError)) {
            throw error;
          }
          response.status(409).json(idempotencyKeyReusedResponse);
          return;
        }

        if (!createResult.ok && createResult.reason === 'UPLOAD_MEDIA_EXPIRED') {
          response.status(409).json(uploadMediaExpiredResponse);
          return;
        }
        if (!createResult.ok) {
          response.status(402).json({
            status: 'error',
            code: 'POST_LIMIT_REACHED',
            message: subscriptionPlan === 'BASIC'
              ? freeWelcomePostLimitMessage(freeWelcomeState?.status)
              : `${readPlanLabel(subscriptionPlan)} included monthly post units and available purchased credits are exhausted`,
            // ACTIVE: used up inside the 30 days; EXPIRED; PHONE_ALREADY_USED.
            ...(subscriptionPlan === 'BASIC' && freeWelcomeState ? { freeWelcomeStatus: freeWelcomeState.status } : {})
          });
          return;
        }

        const post = createResult.post;
        if (!createResult.created && post.status === 'FAILED') {
          response.status(409).json(idempotentPostFailedResponse(post.id));
          return;
        }
        let publishJob;
        try {
          publishJob = createResult.created
            ? await publishQueue.enqueue(post)
            : post.status === 'QUEUED'
              ? await publishQueue.ensureEnqueued(post)
              : undefined;
          await ensureProviderRows(post);
        } catch (error) {
          if (createResult.created && !clientRequestId) {
            try {
              const removePost = () => store.remove({ postId: post.id, userId: user.id });
              // The outbox may already have handed a PostProxy post over:
              // delete it there too (a failed delete is owed and retried).
              const postProxySync = postProxySyncFor(post);
              if (postProxySync) {
                await postProxySync.cancelPost({ post: structuredClone(post), remove: removePost, onProviderFailure: 'continue' });
              } else {
                await removePost();
              }
            } catch (rollbackError) {
              console.error(
                'Failed to rollback legacy post after queue failure:',
                rollbackError
              );
            }
          }
          if (respondWithManagedUploadError(response, error)) return;
          console.error('Publish queue enqueue failed:', error);
          response.status(503).json({
            status: 'error',
            code: 'PUBLISH_QUEUE_UNAVAILABLE',
            message: 'Publish queue is temporarily unavailable. Please try again.'
          });
          return;
        }

        response.status(createResult.created ? 201 : 200).json({
          status: 'ok',
          post: await toAnsweredPost(post),
          ...(publishJob ? { publishJob } : {}),
          ...(createResult.created ? {} : { idempotentReplay: true })
        });
      } finally {
        releaseOwner();
      }
    } finally {
      releaseCreation();
    }
  });

  router.patch('/posts/:id/caption', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    if (!socialPublishingEnabled) {
      response.status(503).json(socialPublishingUnavailableResponse);
      return;
    }
    const expectedRevision = readOptionalIsoDate(request.body?.expectedUpdatedAt);
    if (!expectedRevision.ok || request.body?.expectedUpdatedAt === null) {
      response.status(400).json({ status: 'error', code: 'INVALID_EXPECTED_UPDATED_AT', message: 'expectedUpdatedAt must be a valid ISO date' });
      return;
    }
    const postId = String(request.params.id);
    const releaseOwner = await ownerMutationLock.acquire(authUser.id);
    const releaseMutation = await acquireLock(mutationLocks, `${authUser.id}\0${postId}`);
    try {
      try {
        await options.assertOwnerActive?.(authUser.id);
      } catch (error) {
        if (respondWithManagedUploadError(response, error)) return;
        throw error;
      }
      const existingPost = await store.findOwned({ postId, userId: authUser.id });
      if (!existingPost) {
        response.status(404).json({ status: 'error', code: 'POST_NOT_FOUND', message: 'Post not found' });
        return;
      }
      if (existingPost.status !== 'QUEUED') {
        response.status(409).json({ status: 'error', code: 'POST_NOT_EDITABLE', message: 'This post can no longer be edited' });
        return;
      }
      // Capture primitives: memory reads can share a row with a publish claim.
      const expectedScheduledAt = existingPost.scheduledAt;
      const expectedUpdatedAt = existingPost.updatedAt;
      const postProxySync = postProxySyncFor(existingPost);
      // A snapshot: the memory store changes its row in place on commit.
      const previousPost = postProxySync ? structuredClone(existingPost) : undefined;
      if (postProxySync && !isPostProxyEditWindowOpen(expectedScheduledAt, now())) {
        response.status(409).json(postEditWindowClosedResponse);
        return;
      }
      if (!isPostCaptionEditWindowOpen(expectedScheduledAt, now().toISOString())) {
        response.status(409).json({ status: 'error', code: 'POST_CAPTION_EDIT_WINDOW_CLOSED', message: 'It is too close to the scheduled time to edit the caption' });
        return;
      }
      if (!expectedUpdatedAt || (expectedRevision.value && expectedRevision.value !== expectedUpdatedAt)) {
        response.status(409).json({ status: 'error', code: 'POST_CAPTION_CONFLICT', message: 'The post changed. Reload it before editing again.' });
        return;
      }
      const platformSettings = structuredClone(normalizePersistedPlatformSettings(existingPost.platformSettings, existingPost.platforms));
      const platformCaptions: unknown = request.body?.platformCaptions;
      if (platformCaptions !== undefined) {
        if (typeof platformCaptions !== 'object' || platformCaptions === null || Array.isArray(platformCaptions) ||
          Object.entries(platformCaptions).some(([platform, value]) =>
            !isValidPlatform(platform) || !existingPost.platforms.includes(platform) ||
            (value !== null && (typeof value !== 'string' || (platform !== 'YOUTUBE_SHORTS' && !value.trim()))))) {
          response.status(400).json({ status: 'error', code: 'INVALID_PLATFORM_CAPTIONS', message: 'platformCaptions must contain only captions for selected platforms' });
          return;
        }
        for (const [platform, value] of Object.entries(platformCaptions)) {
          const settings = platformSettings[platform as Platform]!;
          if (value === null) delete settings.caption;
          else settings.caption = (value as string).trim();
        }
      }
      const youtubeTitle: unknown = request.body?.youtubeTitle;
      if (youtubeTitle !== undefined) {
        if (!existingPost.platforms.includes('YOUTUBE_SHORTS') || !isValidYoutubeTitle(youtubeTitle)) {
          response.status(400).json({ status: 'error', code: 'INVALID_YOUTUBE_TITLE', message: 'YouTube titles must contain 1-100 characters and cannot contain < or >' });
          return;
        }
        platformSettings.YOUTUBE_SHORTS!.title = youtubeTitle.trim();
      }
      const reminderTexts = readReminderTextEdits(request.body, existingPost.platforms);
      if (!reminderTexts.ok) {
        response.status(400).json({ status: 'error', code: reminderTexts.code, message: reminderTexts.message });
        return;
      }
      reminderTexts.apply(platformSettings);
      const caption = readPostCaption(request.body?.caption, existingPost.platforms, platformSettings);
      if (caption === undefined) {
        response.status(400).json({ status: 'error', code: 'INVALID_CAPTION', message: 'caption must be a non-empty string unless the post has only YouTube with a title' });
        return;
      }
      const captionIssue = readPlatformCaptionIssue(caption, existingPost.platforms, platformSettings) ??
        readCaptionStorageIssue(caption, existingPost.platforms, platformSettings);
      if (captionIssue) {
        response.status(400).json({ status: 'error', code: 'PLATFORM_CAPTION_INVALID', ...captionIssue });
        return;
      }
      if (platformSettings.TIKTOK?.publishMode === 'DIRECT_POST') {
        try {
          validateTikTokDirectCaption(readEffectivePlatformCaption(caption, 'TIKTOK', platformSettings));
        } catch (error) {
          if (error instanceof TikTokPublishingError) {
            response.status(error.statusCode).json({ status: 'error', code: error.code, message: error.message });
            return;
          }
          throw error;
        }
      }
      // Accepted work needs no subscription, post reservation or AI-credit call.
      const hasSettingsEdits = youtubeTitle !== undefined || reminderTexts.hasEdits ||
        (platformCaptions !== undefined && Object.keys(platformCaptions).length > 0);
      const storedSettings = existingPost.platformSettings || hasSettingsEdits ? platformSettings : undefined;
      const commitCaption = () => store.updateCaption({ postId, userId: authUser.id,
        expectedScheduledAt: expectedScheduledAt!, expectedUpdatedAt, caption,
        platformSettings: storedSettings,
        now: () => now().toISOString() });
      let post: QueuedPost | undefined;
      if (postProxySync && previousPost) {
        try {
          post = await postProxySync.changeWaitingPost({
            previous: previousPost,
            next: { ...previousPost, caption, ...(storedSettings ? { platformSettings: structuredClone(storedSettings) } : {}) },
            commit: commitCaption
          });
        } catch (error) {
          if (respondWithPostProxyChangeError(response, error, 'edit')) return;
          throw error;
        }
        if (!post && !isPostProxyEditWindowOpen(expectedScheduledAt, now())) {
          response.status(409).json(postEditWindowClosedResponse);
          return;
        }
      } else {
        post = await commitCaption();
      }
      if (!post) {
        const windowOpen = isPostCaptionEditWindowOpen(expectedScheduledAt, now().toISOString());
        response.status(409).json({ status: 'error',
          code: windowOpen ? 'POST_CAPTION_CONFLICT' : 'POST_CAPTION_EDIT_WINDOW_CLOSED',
          message: windowOpen ? 'The post changed. Reload it before editing again.' : 'It is too close to the scheduled time to edit the caption' });
        return;
      }
      response.json({ status: 'ok', post: await toAnsweredPost(post) });
    } finally {
      releaseMutation();
      releaseOwner();
    }
  });

  router.patch('/posts/:id', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    if (!socialPublishingEnabled) {
      response.status(503).json(socialPublishingUnavailableResponse);
      return;
    }

    const scheduledAtResult = readOptionalIsoDate(request.body?.scheduledAt);
    const scheduledAt = scheduledAtResult.value;

    if (!scheduledAtResult.ok || !scheduledAt) {
      response.status(400).json({
        status: 'error',
        message: 'scheduledAt must be a valid ISO date'
      });
      return;
    }

    const requestNow = now();

    if (isScheduleInPastOrPresent(scheduledAt, requestNow)) {
      response.status(400).json({
        status: 'error',
        code: 'SCHEDULE_MUST_BE_FUTURE',
        message: 'scheduledAt must be in the future'
      });
      return;
    }

    const postId = String(request.params.id);
    const releaseOwner = await ownerMutationLock.acquire(authUser.id);
    const releaseMutation = await acquireLock(
      mutationLocks,
      `${authUser.id}\0${postId}`
    );
    try {
      try {
        await options.assertOwnerActive?.(authUser.id);
      } catch (error) {
        if (respondWithManagedUploadError(response, error)) {
          return;
        }
        throw error;
      }

      if (isScheduleInPastOrPresent(scheduledAt, now())) {
        response.status(400).json({
          status: 'error',
          code: 'SCHEDULE_MUST_BE_FUTURE',
          message: 'scheduledAt must be in the future'
        });
        return;
      }

      const ownedPost = await store.findOwned({ postId, userId: authUser.id });
      const existingPost = ownedPost?.status === 'QUEUED' ? ownedPost : undefined;
      if (!existingPost) {
        response.status(404).json({
          status: 'error',
          message: 'Scheduled post not found'
        });
        return;
      }

      const postProxySync = postProxySyncFor(existingPost);
      // PostProxy posts: both the current time and the new one must be more
      // than 6 minutes away (PostProxy refuses changes from 5 minutes before).
      if (postProxySync && (!isPostProxyEditWindowOpen(existingPost.scheduledAt, now()) ||
          !isPostProxyEditWindowOpen(scheduledAt, now()))) {
        response.status(409).json(postEditWindowClosedResponse);
        return;
      }

      const subscriptionPlan = await subscriptionStore.getPlan(authUser);
      if (!canSchedulePosts(subscriptionPlan)) {
        response.status(402).json({
          status: 'error',
          code: 'PAID_PLAN_REQUIRED',
          message: 'Cloud Scheduling requires the Starter or Pro plan'
        });
        return;
      }

      const maxScheduleAheadDays = maxScheduleAheadDaysByPlan[subscriptionPlan];
      if (isScheduleBeyondLimit(scheduledAt, requestNow, maxScheduleAheadDays)) {
        response.status(400).json({
          status: 'error',
          code: 'SCHEDULE_LIMIT_EXCEEDED',
          message: `Posts can be scheduled up to ${maxScheduleAheadDays} days in advance`,
          maxScheduleAheadDays
        });
        return;
      }

      if (isScheduleInPastOrPresent(scheduledAt, now())) {
        response.status(400).json({
          status: 'error',
          code: 'SCHEDULE_MUST_BE_FUTURE',
          message: 'scheduledAt must be in the future'
        });
        return;
      }

      const scheduleRefusal = await readPlatformDailyLimitRefusal(
        authUser.id, [plannedFromStoredPost(existingPost, scheduledAt)], { excludePostId: existingPost.id });
      if (scheduleRefusal) {
        response.status(409).json(scheduleRefusal);
        return;
      }

      const originalScheduledAt = existingPost.scheduledAt;
      const commitSchedule = () => store.reschedule({
        postId,
        userId: authUser.id,
        expectedScheduledAt: originalScheduledAt ?? null,
        scheduledAt
      });
      if (postProxySync) {
        // A snapshot: the memory store changes its row in place on commit.
        const previousPost = structuredClone(existingPost);
        let post: QueuedPost | undefined;
        try {
          post = await postProxySync.changeWaitingPost({
            previous: previousPost, next: { ...previousPost, scheduledAt }, commit: commitSchedule
          });
        } catch (error) {
          if (respondWithPostProxyChangeError(response, error, 'edit')) return;
          throw error;
        }
        if (!post) {
          response.status(404).json({
            status: 'error',
            message: 'Scheduled post not found'
          });
          return;
        }
        await followPostProxySchedule(post);
        response.json({ status: 'ok', post: await toAnsweredPost(post) });
        return;
      }

      const post = await commitSchedule();
      if (!post) {
        response.status(404).json({
          status: 'error',
          message: 'Scheduled post not found'
        });
        return;
      }

      try {
        await publishQueue.reschedule(post);
      } catch (error) {
        if (respondWithManagedUploadError(response, error)) return;
        console.error('Publish queue reschedule failed:', error);
        try {
          if (originalScheduledAt === undefined) {
            await store.publishNow({
              postId,
              userId: authUser.id,
              expectedScheduledAt: scheduledAt
            });
          } else {
            await store.reschedule({
              postId,
              userId: authUser.id,
              expectedScheduledAt: scheduledAt,
              scheduledAt: originalScheduledAt
            });
          }
        } catch (rollbackError) {
          console.error('Publish queue reschedule rollback failed:', rollbackError);
        }
        response.status(503).json({
          status: 'error',
          code: 'PUBLISH_QUEUE_UNAVAILABLE',
          message: 'Publish queue is temporarily unavailable. Please try again.'
        });
        return;
      }

      response.json({ status: 'ok', post: await toAnsweredPost(post) });
    } finally {
      releaseMutation();
      releaseOwner();
    }
  });

  router.post('/posts/:id/publish-now', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }
    if (!socialPublishingEnabled) {
      response.status(503).json(socialPublishingUnavailableResponse);
      return;
    }

    const postId = String(request.params.id);
    const releaseOwner = await ownerMutationLock.acquire(authUser.id);
    const releaseMutation = await acquireLock(
      mutationLocks,
      `${authUser.id}\0${postId}`
    );
    try {
      try {
        await options.assertOwnerActive?.(authUser.id);
      } catch (error) {
        if (respondWithManagedUploadError(response, error)) {
          return;
        }
        throw error;
      }

      const ownedPost = await store.findOwned({ postId, userId: authUser.id });
      const existingPost =
        ownedPost?.status === 'QUEUED' && ownedPost.scheduledAt !== undefined ? ownedPost : undefined;
      if (!existingPost) {
        response.status(404).json({
          status: 'error',
          code: 'SCHEDULED_POST_NOT_FOUND',
          message: 'Scheduled post not found'
        });
        return;
      }

      const originalScheduledAt = existingPost.scheduledAt as string;
      const commitPublishNow = () => store.publishNow({
        postId,
        userId: authUser.id,
        expectedScheduledAt: originalScheduledAt
      });
      const postProxySync = postProxySyncFor(existingPost);
      if (postProxySync) {
        // Within 5 minutes of its time (or past it) PostProxy is already
        // publishing the post: it is going out anyway, so nothing changes.
        if (!isPostProxyCancelWindowOpen(originalScheduledAt, now())) {
          response.json({ status: 'ok', post: await toAnsweredPost(existingPost) });
          return;
        }
      }

      const publishNowRefusal = await readPlatformDailyLimitRefusal(
        authUser.id, [plannedFromStoredPost(existingPost, undefined)], { excludePostId: existingPost.id });
      if (publishNowRefusal) {
        response.status(409).json(publishNowRefusal);
        return;
      }

      if (postProxySync) {
        let post: QueuedPost | undefined;
        try {
          post = await postProxySync.publishNow({ post: structuredClone(existingPost), commit: commitPublishNow });
        } catch (error) {
          if (respondWithPostProxyChangeError(response, error, 'unavailable')) return;
          throw error;
        }
        if (!post) {
          response.status(404).json({
            status: 'error',
            code: 'SCHEDULED_POST_NOT_FOUND',
            message: 'Scheduled post not found'
          });
          return;
        }
        await followPostProxySchedule(post);
        response.json({ status: 'ok', post: await toAnsweredPost(post) });
        return;
      }

      const post = await commitPublishNow();
      if (!post) {
        response.status(404).json({
          status: 'error',
          code: 'SCHEDULED_POST_NOT_FOUND',
          message: 'Scheduled post not found'
        });
        return;
      }

      let publishJob;
      try {
        publishJob = await publishQueue.reschedule(post);
      } catch (error) {
        if (respondWithManagedUploadError(response, error)) return;
        console.error('Publish-now queue transition failed:', error);
        try {
          await store.reschedule({
            postId,
            userId: authUser.id,
            expectedScheduledAt: null,
            scheduledAt: originalScheduledAt
          });
        } catch (rollbackError) {
          console.error('Publish-now rollback failed:', rollbackError);
        }
        response.status(503).json({
          status: 'error',
          code: 'PUBLISH_QUEUE_UNAVAILABLE',
          message: 'Publish queue is temporarily unavailable. Please try again.'
        });
        return;
      }

      response.json({
        status: 'ok',
        post: await toAnsweredPost(post),
        publishJob
      });
    } finally {
      releaseMutation();
      releaseOwner();
    }
  });

  router.delete('/posts/:id', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    const postId = String(request.params.id);
    const releaseOwner = await ownerMutationLock.acquire(authUser.id);
    const releaseMutation = await acquireLock(
      mutationLocks,
      `${authUser.id}\0${postId}`
    );
    try {
      try {
        await options.assertOwnerActive?.(authUser.id);
      } catch (error) {
        if (respondWithManagedUploadError(response, error)) {
          return;
        }
        throw error;
      }

      // The post's files are only released here; the post media retention
      // sweep deletes them later, so slow or failing storage never delays or
      // fails this answer.
      const removePost = () => store.remove({
        postId,
        userId: authUser.id
      });
      const ownedPost = options.postProxyPostSync
        ? await store.findOwned({ postId, userId: authUser.id })
        : undefined;
      const postProxySync = ownedPost?.status === 'QUEUED' ? postProxySyncFor(ownedPost) : undefined;
      let removed: boolean;
      let kept: { cancelledPlatforms: Platform[] } | undefined;
      try {
        if (postProxySync && ownedPost) {
          // Rows still only in our outbox may always be cancelled.
          if (!isPostProxyCancelWindowOpen(ownedPost.scheduledAt, now()) &&
              await postProxySync.hasAcceptedRows(ownedPost.id)) {
            response.status(409).json(postCancelWindowClosedResponse);
            return;
          }
          // A platform already received the post: the post, that result and
          // its unit stay; only the platforms still waiting are cancelled.
          kept = await postProxySync.keepDeliveredPost({ post: structuredClone(ownedPost) });
          removed = kept ? false : await postProxySync.cancelPost({ post: structuredClone(ownedPost), remove: removePost });
        } else {
          removed = await removePost();
        }
      } catch (error) {
        if (respondWithPostProxyChangeError(response, error, 'unavailable')) return;
        if (respondWithManagedUploadError(response, error)) return;
        throw error;
      }

      // The database store also keeps a waiting post one platform already
      // received (the other publisher); nothing was cancelled then.
      const keptPost = kept || !removed
        ? await store.findOwned({ postId, userId: authUser.id })
        : undefined;
      if (kept || keptPost?.status === 'QUEUED') {
        // Installed apps treat any refusal by reading the post again, and
        // then show it with its latest results.
        response.status(409).json({
          ...postAlreadyPublishedResponse(kept?.cancelledPlatforms ?? []),
          ...(keptPost ? { post: await toAnsweredPost(keptPost) } : {})
        });
        return;
      }

      if (!removed) {
        response.status(404).json({
          status: 'error',
          message: 'Scheduled post not found'
        });
        return;
      }

      await publishQueue.remove(postId);

      response.json({ status: 'ok' });
    } finally {
      releaseMutation();
      releaseOwner();
    }
  });
};
