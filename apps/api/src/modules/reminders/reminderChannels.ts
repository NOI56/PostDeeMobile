/**
 * Reminder channels (2026-12-16). Meta's APIs cannot post to an Instagram
 * personal account, a Facebook personal profile or a Facebook group. A
 * reminder channel is such an account, saved by name only (no sign-in). When
 * a post to it is due, PostDee pushes a reminder instead of calling a posting
 * provider; the member posts in the Instagram or Facebook app and then says
 * so in PostDee.
 *
 * - Connection: a SocialConnection on INSTAGRAM_REELS or FACEBOOK_REELS with
 *   provider REMINDER, postPeerAccountId `reminder:<uuid>`, no
 *   externalAccountId, the member's name as displayName and an accountKind.
 * - Post: publishProvider REMINDER; each platform row has deliveryProvider
 *   REMINDER. A post goes either to reminder channels only or to automatic
 *   channels only.
 * - Old app builds do not send the `REMINDER` token in X-PostDee-Platforms:
 *   they see reminder rows as not connected and cannot post to them.
 *
 * Only pure helpers live here, so any module can import them without a cycle.
 */

export const reminderConnectionProvider = 'REMINDER' as const;
export const reminderPublishProvider = 'REMINDER' as const;
export const reminderDeliveryProvider = 'REMINDER' as const;

// The X-PostDee-Platforms token of an app that knows reminder channels.
export const reminderClientToken = 'REMINDER';

// The POST /devices capability of an app that shows the reminder screen.
export const reminderDeviceCapability = 'reminders';

// The provider account id prefix of a reminder connection. Posts carry it in
// their platform target snapshot, so a post's reminder targets are known
// without reading connections.
export const reminderAccountIdPrefix = 'reminder:';

export const isReminderAccountId = (accountId: string | undefined | null): boolean =>
  typeof accountId === 'string' && accountId.startsWith(reminderAccountIdPrefix) &&
  accountId.length > reminderAccountIdPrefix.length;

// A pushed reminder the member does not answer expires after 7 days.
export const reminderExpiryMs = 7 * 24 * 60 * 60 * 1000;

export type ReminderPlatform = 'INSTAGRAM_REELS' | 'FACEBOOK_REELS';

export const reminderPlatforms: readonly ReminderPlatform[] = ['INSTAGRAM_REELS', 'FACEBOOK_REELS'];

export const isReminderPlatform = (value: unknown): value is ReminderPlatform =>
  typeof value === 'string' && reminderPlatforms.includes(value as ReminderPlatform);

// PERSONAL: an Instagram personal account. PROFILE or GROUP: a Facebook
// personal profile or a group the member posts in.
export type ReminderAccountKind = 'PERSONAL' | 'PROFILE' | 'GROUP';

const accountKindsByPlatform: Readonly<Record<ReminderPlatform, readonly ReminderAccountKind[]>> = {
  INSTAGRAM_REELS: ['PERSONAL'],
  FACEBOOK_REELS: ['PROFILE', 'GROUP']
};

export const isReminderAccountKind = (value: unknown): value is ReminderAccountKind =>
  value === 'PERSONAL' || value === 'PROFILE' || value === 'GROUP';

export const isReminderAccountKindFor = (platform: ReminderPlatform, value: unknown): value is ReminderAccountKind =>
  isReminderAccountKind(value) && accountKindsByPlatform[platform].includes(value);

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
