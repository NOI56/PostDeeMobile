/**
 * Reminder channels (2026-12-16; own platform values since 2026-12-18).
 * Meta's APIs cannot post to an Instagram personal account, a Facebook
 * personal profile or a Facebook group. A reminder channel is such an
 * account, saved by name only (no sign-in). When a post to it is due,
 * PostDee pushes a reminder instead of calling a posting provider; the member
 * posts in the Instagram or Facebook app and then says so in PostDee.
 *
 * - Platforms: each reminder kind is its own Platform value
 *   (INSTAGRAM_PERSONAL, FACEBOOK_PROFILE, FACEBOOK_GROUP), so an account set
 *   holds one automatic Instagram (INSTAGRAM_REELS) and one Instagram
 *   personal account at the same time, and one Facebook Page
 *   (FACEBOOK_REELS), one profile and one group (owner decision 2026-12-17).
 *   Until 2026-12-18 a reminder channel lived on INSTAGRAM_REELS or
 *   FACEBOOK_REELS; migration 20261218100100_reminder_platform_backfill moved
 *   those rows.
 * - Connection: a SocialConnection on a reminder platform with provider
 *   REMINDER, postPeerAccountId `reminder:<uuid>`, no externalAccountId, the
 *   member's name as displayName and the platform's accountKind.
 * - Post: publishProvider REMINDER; each platform row has deliveryProvider
 *   REMINDER. A post goes either to reminder platforms only or to automatic
 *   platforms only.
 * - Old app builds: an app lists and posts to a reminder platform only when it
 *   names it in X-PostDee-Platforms (socialPlatformListing.ts). The retired
 *   token `REMINDER` names none.
 *
 * Only pure helpers live here, so any module can import them without a cycle.
 */

export const reminderConnectionProvider = 'REMINDER' as const;
export const reminderPublishProvider = 'REMINDER' as const;
export const reminderDeliveryProvider = 'REMINDER' as const;

// The POST /devices capability of an app that shows the reminder screen for
// the reminder platforms. Devices that registered only the retired
// `reminders` (builds that knew reminder rows on INSTAGRAM_REELS and
// FACEBOOK_REELS) get the copy asking the member to update.
export const reminderDeviceCapability = 'reminder_platforms';

// The provider account id prefix of a reminder connection. Posts carry it in
// their platform target snapshot, so a post's reminder targets are known
// without reading connections.
export const reminderAccountIdPrefix = 'reminder:';

export const isReminderAccountId = (accountId: string | undefined | null): boolean =>
  typeof accountId === 'string' && accountId.startsWith(reminderAccountIdPrefix) &&
  accountId.length > reminderAccountIdPrefix.length;

// A pushed reminder the member does not answer expires after 7 days.
export const reminderExpiryMs = 7 * 24 * 60 * 60 * 1000;

// Platforms a posting provider posts to. THREADS is offered only through
// PostProxy (posts/threadsPlatform.ts).
export type AutomaticPlatform = 'TIKTOK' | 'YOUTUBE_SHORTS' | 'INSTAGRAM_REELS' | 'FACEBOOK_REELS' | 'THREADS';

export const automaticPlatforms: readonly AutomaticPlatform[] = [
  'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'
];

export const isAutomaticPlatform = (value: unknown): value is AutomaticPlatform =>
  typeof value === 'string' && automaticPlatforms.includes(value as AutomaticPlatform);

// Platforms the member posts to by hand after a reminder push.
export type ReminderPlatform = 'INSTAGRAM_PERSONAL' | 'FACEBOOK_PROFILE' | 'FACEBOOK_GROUP';

export const reminderPlatforms: readonly ReminderPlatform[] = ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'];

export const isReminderPlatform = (value: unknown): value is ReminderPlatform =>
  typeof value === 'string' && reminderPlatforms.includes(value as ReminderPlatform);

// The platforms that held reminder channels before 2026-12-18. The reminder
// routes answer 409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED for them (only
// builds from that time send them there).
export const legacyReminderPlatforms: readonly AutomaticPlatform[] = ['INSTAGRAM_REELS', 'FACEBOOK_REELS'];

export const isLegacyReminderPlatform = (value: unknown): boolean =>
  typeof value === 'string' && legacyReminderPlatforms.includes(value as AutomaticPlatform);

// PERSONAL: an Instagram personal account. PROFILE or GROUP: a Facebook
// personal profile or a group the member posts in.
export type ReminderAccountKind = 'PERSONAL' | 'PROFILE' | 'GROUP';

// Each reminder platform is exactly one kind. SocialConnection.accountKind is
// still written from it (older API builds read the column); new code reads
// the platform.
export const reminderKindByPlatform: Readonly<Record<ReminderPlatform, ReminderAccountKind>> = {
  INSTAGRAM_PERSONAL: 'PERSONAL',
  FACEBOOK_PROFILE: 'PROFILE',
  FACEBOOK_GROUP: 'GROUP'
};

// The social platform (brand) a reminder platform belongs to: its media,
// duration and caption rules, and the app the member posts in.
export const reminderBrandPlatform: Readonly<Record<ReminderPlatform, 'INSTAGRAM_REELS' | 'FACEBOOK_REELS'>> = {
  INSTAGRAM_PERSONAL: 'INSTAGRAM_REELS',
  FACEBOOK_PROFILE: 'FACEBOOK_REELS',
  FACEBOOK_GROUP: 'FACEBOOK_REELS'
};

// The brand of any platform: itself for an automatic platform.
export const readBrandPlatform = (platform: AutomaticPlatform | ReminderPlatform): AutomaticPlatform =>
  isReminderPlatform(platform) ? reminderBrandPlatform[platform] : platform;

export const isReminderAccountKind = (value: unknown): value is ReminderAccountKind =>
  value === 'PERSONAL' || value === 'PROFILE' || value === 'GROUP';

// Whether a request's accountKind fits the reminder platform.
export const isReminderAccountKindFor = (platform: ReminderPlatform, value: unknown): value is ReminderAccountKind =>
  value === reminderKindByPlatform[platform];

export const reminderDisplayNameMaxLength = 60;
// eslint-disable-next-line no-control-regex
const controlCharacters = /[\u0000-\u001f\u007f]/;

// The member's name for a reminder channel: trimmed, 1-60 characters, no
// control characters. Undefined when it is not usable.
export const readReminderDisplayName = (value: unknown): string | undefined => {
  if (typeof value !== 'string') return undefined;
  const name = value.trim();
  if (name.length < 1 || [...name].length > reminderDisplayNameMaxLength || controlCharacters.test(name)) {
    return undefined;
  }
  return name;
};

// The member's answer, or EXPIRED when the reminder was never answered.
export type ReminderMemberResult = 'POSTED' | 'NOT_POSTED' | 'EXPIRED';

export const isReminderMemberResult = (value: unknown): value is ReminderMemberResult =>
  value === 'POSTED' || value === 'NOT_POSTED' || value === 'EXPIRED';

// Public state of one reminder row: WAITING (before the post time), DUE
// (pushed, waiting for the member), then the member's answer or EXPIRED.
export type ReminderMemberAction = 'WAITING' | 'DUE' | ReminderMemberResult;

// The platform result's errorMessage codes of reminder rows. The app maps
// them to its own copy, like SOCIAL_ACCOUNT_LOCKED and PAID_PLAN_REQUIRED.
export const reminderNotPostedError = 'REMINDER_NOT_POSTED';
export const reminderExpiredError = 'REMINDER_EXPIRED';
export const reminderChannelRemovedError = 'REMINDER_CHANNEL_REMOVED';
export const reminderNotSentError = 'REMINDER_NOT_SENT';

export const readReminderMemberAction = (row: {
  status: 'PENDING' | 'PUBLISHING' | 'PUBLISHED' | 'FAILED';
  memberNotifiedAt?: string;
  memberResult?: ReminderMemberResult;
}): ReminderMemberAction | undefined => {
  if (row.memberResult) return row.memberResult;
  if (row.status === 'PENDING' || row.status === 'PUBLISHING') return row.memberNotifiedAt ? 'DUE' : 'WAITING';
  // FAILED before the push: PostDee could not send the reminder.
  return undefined;
};
