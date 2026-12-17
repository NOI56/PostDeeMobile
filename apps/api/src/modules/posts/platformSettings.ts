import type { Platform } from './postStore.js';
import { normalizeThreadsTopicTag } from './threadsPlatform.js';
import { isReminderPlatform } from '../reminders/reminderChannels.js';

export type YoutubeVisibility = 'private' | 'unlisted' | 'public';
export type TikTokPrivacyLevel =
  | 'PUBLIC_TO_EVERYONE' | 'FOLLOWER_OF_CREATOR' | 'MUTUAL_FOLLOW_FRIENDS' | 'SELF_ONLY';

export type TikTokDirectPostSettings = {
  publishMode: 'DIRECT_POST';
  privacyLevel: TikTokPrivacyLevel;
  disableComment: boolean;
  disableDuet: boolean;
  disableStitch: boolean;
  brandContentToggle: boolean;
  brandOrganicToggle: boolean;
  isAigc: boolean;
  videoDurationSeconds: number;
  musicUsageConfirmed: true;
  brandedContentPolicyConfirmed: boolean;
  creatorInfoRevision: string;
};

export type TikTokPlatformSettings =
  | TikTokDirectPostSettings
  | {
      publishMode: 'DIRECT_POST';
      // Historical queued work retains its exact private delivery intent.
      privacyLevel: 'SELF_ONLY';
    }
  | {
      publishMode: 'INBOX_DRAFT';
    };

export type YoutubePlatformSettings =
  | {
      // Legacy installed clients did not collect YouTube's uploader choices
      // or title. Preserve their existing private behavior; only the
      // explicit request parser may create the full shape below.
      visibility: 'private';
      // Existing queued posts may edit a title without adding uploader choices.
      title?: string;
    }
  | {
      // containsSyntheticMedia marks this explicit shape in code. Installed
      // older apps also send communityGuidelinesCertified: true, a PostDee-only
      // checkbox removed 2026-11-15; the parser accepts it and drops it.
      title: string;
      visibility: YoutubeVisibility;
      madeForKids: boolean;
      containsSyntheticMedia: boolean;
    };

export const isExplicitYoutubeSettings = (
  settings: YoutubePlatformSettings | undefined
): settings is Extract<YoutubePlatformSettings, { containsSyntheticMedia: boolean }> =>
  settings !== undefined && 'containsSyntheticMedia' in settings;

export type PlatformSettings = Partial<{
  TIKTOK: TikTokPlatformSettings & AutomaticFirstCommentSettings & PlatformCaptionSettings;
  YOUTUBE_SHORTS: YoutubePlatformSettings & AutomaticFirstCommentSettings & PlatformCaptionSettings;
  INSTAGRAM_REELS: {
    shareToFeed: boolean;
    isAiGenerated?: boolean;
  } & AutomaticFirstCommentSettings & PlatformCaptionSettings;
  FACEBOOK_REELS: {
    // Facebook Reels publish to Pages. Keep the internal key for stored posts;
    // PAGE_DRAFT means an unpublished Reel on the Page.
    publishMode: 'PUBLISH' | 'PAGE_DRAFT';
    isAiGenerated?: boolean;
  } & AutomaticFirstCommentSettings & PlatformCaptionSettings;
  THREADS: {
    // One optional topic tag, stored without the leading '#'. POST /posts
    // refuses an invalid one with THREADS_TOPIC_INVALID (threadsPlatform.ts).
    topicTag?: string;
  } & AutomaticFirstCommentSettings & PlatformCaptionSettings;
  // Reminder platforms (modules/reminders): the member posts by hand, so
  // only the caption, a first comment and a note to self.
  INSTAGRAM_PERSONAL: ReminderPlatformSettings;
  FACEBOOK_PROFILE: ReminderPlatformSettings;
  FACEBOOK_GROUP: ReminderPlatformSettings;
}>;

type PlatformCaptionSettings = {
  // Absence retains the shared post caption for installed legacy clients.
  // An explicit empty YouTube description stays empty; other platforms
  // require non-empty overrides in the request/persisted-settings parser.
  caption?: string;
};

// First comment and note to self (2026-12-17): one optional text of each
// per reminder post, copied to every reminder platform of it. The member
// pastes the first comment under the post by hand; the note is private and
// never posted. Neither is sent to a posting provider. Both are trimmed and
// counted in UTF-16 units like captions; an empty one is not stored.
export type ReminderPlatformSettings = PlatformCaptionSettings & {
  firstComment?: string;
  note?: string;
};

// Automatic first comment (2026-12-17): the same one-per-post first comment
// on an Instagram professional or Facebook Page Reel, and since round 3 on
// TikTok, YouTube Shorts and Threads, which PostProxy posts under the post
// after publishing (postProxyPostMapping.ts). POST /posts refuses it with
// FIRST_COMMENT_NOT_AVAILABLE when another provider would publish the post
// (automaticFirstComment.ts). It is read like a reminder first comment; the
// note to self stays on reminder platforms.
type AutomaticFirstCommentSettings = {
  firstComment?: string;
};

// PostProxy's Instagram first comment limit (2,196 characters), held on
// every platform that takes a first comment since 2026-12-17 (2,200 before,
// on reminder platforms only) unless the platform's own limit is lower.
export const firstCommentMaxLength = 2196;

// The first comment limit of each automatic platform on new requests, in
// UTF-16 units after trimming (PostProxy reference, 2026-12-17): TikTok 150
// and Threads 500 characters; YouTube takes 10,000, held to PostDee's 2,196.
export const automaticFirstCommentMaxLengths = {
  TIKTOK: 150,
  YOUTUBE_SHORTS: firstCommentMaxLength,
  INSTAGRAM_REELS: firstCommentMaxLength,
  FACEBOOK_REELS: firstCommentMaxLength,
  THREADS: 500
} as const;
export const reminderNoteMaxLength = 1000;

export type ReminderTextKey = 'firstComment' | 'note';

export const reminderTextMaxLengths: Readonly<Record<ReminderTextKey, number>> = {
  firstComment: firstCommentMaxLength,
  note: reminderNoteMaxLength
};

const reminderTextKeys: readonly ReminderTextKey[] = ['firstComment', 'note'];

/**
 * One first comment or note: a string, trimmed. `value` is undefined when
 * it is empty after trimming (not stored). Longer than `maxLength` UTF-16
 * units after trimming is invalid; without `maxLength` any length is read.
 */
export const readReminderText = (
  value: unknown,
  maxLength?: number
): { ok: true; value?: string } | { ok: false } => {
  if (typeof value !== 'string') return { ok: false };
  const text = value.trim();
  if (maxLength !== undefined && text.length > maxLength) return { ok: false };
  return text ? { ok: true, value: text } : { ok: true };
};

// The first comment and note of one platform of a post, for the reminder
// screen. Empty for an automatic platform.
export const readReminderPostTexts = (
  platform: Platform,
  platformSettings?: PlatformSettings | null
): Partial<Record<ReminderTextKey, string>> => {
  if (!isReminderPlatform(platform)) return {};
  const settings = platformSettings?.[platform];
  return {
    ...(settings?.firstComment ? { firstComment: settings.firstComment } : {}),
    ...(settings?.note ? { note: settings.note } : {})
  };
};

export const readEffectivePlatformCaption = (
  caption: string | undefined,
  platform: Platform,
  platformSettings?: PlatformSettings | null
): string | undefined => platformSettings?.[platform]?.caption ?? caption;

export type ReadPlatformSettingsResult =
  | { ok: true; value: PlatformSettings }
  | { ok: false };

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

const hasExactKeys = (value: Record<string, unknown>, expectedKeys: readonly string[]) => {
  const keys = Object.keys(value);
  return (
    keys.length === expectedKeys.length &&
    expectedKeys.every((key) => Object.prototype.hasOwnProperty.call(value, key))
  );
};

const readSettingsWithCaption = <T extends object>(
  value: unknown,
  readSettings: (value: unknown) => T | undefined,
  allowEmptyCaption = false
): (T & PlatformCaptionSettings) | undefined => {
  if (!isRecord(value)) return undefined;
  const hasCaption = Object.prototype.hasOwnProperty.call(value, 'caption');
  if (hasCaption && (typeof value.caption !== 'string' ||
      (!allowEmptyCaption && value.caption.trim().length === 0))) {
    return undefined;
  }
  const { caption, ...settings } = value;
  const parsed = readSettings(settings);
  return parsed
    ? { ...parsed, ...(hasCaption ? { caption: (caption as string).trim() } : {}) }
    : undefined;
};

export const createDefaultPlatformSettings = (platforms: Platform[]): PlatformSettings => {
  let settings: PlatformSettings = {};

  for (const platform of platforms) {
    if (platform === 'TIKTOK') {
      settings = {
        ...settings,
        TIKTOK: {
          publishMode: 'DIRECT_POST',
          privacyLevel: 'SELF_ONLY'
        }
      };
    } else if (platform === 'YOUTUBE_SHORTS') {
      settings = {
        ...settings,
        YOUTUBE_SHORTS: { visibility: 'private' }
      };
    } else if (platform === 'INSTAGRAM_REELS') {
      settings = {
        ...settings,
        INSTAGRAM_REELS: { shareToFeed: true }
      };
    } else if (platform === 'FACEBOOK_REELS') {
      settings = {
        ...settings,
        FACEBOOK_REELS: { publishMode: 'PUBLISH' }
      };
    } else if (platform === 'THREADS') {
      settings = { ...settings, THREADS: {} };
    } else if (isReminderPlatform(platform)) {
      settings = { ...settings, [platform]: {} };
    }
  }

  return settings;
};

const readTikTokSettings = (
  value: unknown,
  allowLegacyDirectPost: boolean
): TikTokPlatformSettings | undefined => {
  if (!isRecord(value) || typeof value.publishMode !== 'string') {
    return undefined;
  }

  if (value.publishMode === 'INBOX_DRAFT' && hasExactKeys(value, ['publishMode'])) {
    return { publishMode: 'INBOX_DRAFT' };
  }

  if (
    value.publishMode === 'DIRECT_POST' &&
    isTikTokPrivacyLevel(value.privacyLevel) &&
    hasExactKeys(value, tikTokDirectPostSettingKeys) &&
    tikTokDirectPostBooleanKeys.every((key) => typeof value[key] === 'boolean') &&
    typeof value.videoDurationSeconds === 'number' &&
    Number.isFinite(value.videoDurationSeconds) && value.videoDurationSeconds > 0 &&
    value.musicUsageConfirmed === true &&
    typeof value.creatorInfoRevision === 'string' && /^[a-f0-9]{64}$/.test(value.creatorInfoRevision) &&
    (!value.brandContentToggle || value.brandedContentPolicyConfirmed === true) &&
    !(value.brandContentToggle && value.privacyLevel === 'SELF_ONLY')
  ) {
    return { ...value } as TikTokDirectPostSettings;
  }

  if (
    allowLegacyDirectPost &&
    value.publishMode === 'DIRECT_POST' &&
    value.privacyLevel === 'SELF_ONLY' &&
    hasExactKeys(value, ['publishMode', 'privacyLevel'])
  ) {
    return {
      publishMode: 'DIRECT_POST',
      privacyLevel: 'SELF_ONLY'
    };
  }

  return undefined;
};

const tikTokDirectPostBooleanKeys = [
  'disableComment', 'disableDuet', 'disableStitch', 'brandContentToggle',
  'brandOrganicToggle', 'isAigc', 'brandedContentPolicyConfirmed'
] as const;
const tikTokDirectPostSettingKeys = [
  'publishMode', 'privacyLevel', ...tikTokDirectPostBooleanKeys,
  'videoDurationSeconds', 'musicUsageConfirmed', 'creatorInfoRevision'
] as const;
export const isTikTokPrivacyLevel = (value: unknown): value is TikTokPrivacyLevel =>
  value === 'PUBLIC_TO_EVERYONE' || value === 'FOLLOWER_OF_CREATOR' ||
  value === 'MUTUAL_FOLLOW_FRIENDS' || value === 'SELF_ONLY';

const readYoutubeSettings = (
  value: unknown,
  allowLegacyShape: boolean
): PlatformSettings['YOUTUBE_SHORTS'] | undefined => {
  if (!isRecord(value)) {
    return undefined;
  }

  if (
    allowLegacyShape &&
    value.visibility === 'private' &&
    (hasExactKeys(value, ['visibility']) ||
      (hasExactKeys(value, ['visibility', 'title']) && isValidYoutubeTitle(value.title)))
  ) {
    return { visibility: 'private', ...(typeof value.title === 'string' ? { title: value.title.trim() } : {}) };
  }

  // Installed older apps (and posts stored before 2026-11-15) still carry
  // communityGuidelinesCertified. It must stay exactly true when present, but
  // it is never sent anywhere, so it is not kept in the normalized copy.
  const hasOlderCertification = Object.prototype.hasOwnProperty.call(
    value,
    'communityGuidelinesCertified'
  );
  if (
    !hasExactKeys(value, [
      'title',
      'visibility',
      'madeForKids',
      'containsSyntheticMedia',
      ...(hasOlderCertification ? ['communityGuidelinesCertified'] : [])
    ]) ||
    !isValidYoutubeTitle(value.title) ||
    (value.visibility !== 'private' &&
      value.visibility !== 'unlisted' &&
      value.visibility !== 'public') ||
    typeof value.madeForKids !== 'boolean' ||
    typeof value.containsSyntheticMedia !== 'boolean' ||
    (hasOlderCertification && value.communityGuidelinesCertified !== true)
  ) {
    return undefined;
  }

  return {
    title: value.title.trim(),
    visibility: value.visibility,
    madeForKids: value.madeForKids,
    containsSyntheticMedia: value.containsSyntheticMedia
  };
};

export const isValidYoutubeTitle = (value: unknown): value is string =>
  typeof value === 'string' && value.trim().length > 0 &&
  [...value.trim()].length <= 100 && !/[<>]/.test(value);

const readInstagramSettings = (
  value: unknown
): PlatformSettings['INSTAGRAM_REELS'] | undefined =>
  isRecord(value) &&
  (hasExactKeys(value, ['shareToFeed']) ||
    (hasExactKeys(value, ['shareToFeed', 'isAiGenerated']) &&
      typeof value.isAiGenerated === 'boolean')) &&
  typeof value.shareToFeed === 'boolean'
    ? {
        shareToFeed: value.shareToFeed,
        ...(typeof value.isAiGenerated === 'boolean' ? { isAiGenerated: value.isAiGenerated } : {})
      }
    : undefined;

// Automatic platforms: an optional first comment beside the other choices
// (read around them like the caption). A new request is held to the
// platform's limit and, through `takesFirstComment`, to the choices under
// which the platform posts it (a public TikTok Direct Post with comments
// allowed, a YouTube video not made for kids); an empty one is never
// refused. A stored snapshot is read back at any length and with any choices.
const readSettingsWithFirstComment = <T extends object>(
  value: unknown,
  readSettings: (value: unknown) => T | undefined,
  enforceLimits: boolean,
  maxLength: number = firstCommentMaxLength,
  takesFirstComment: (settings: T) => boolean = () => true
): (T & AutomaticFirstCommentSettings) | undefined => {
  if (!isRecord(value)) return undefined;
  if (!Object.prototype.hasOwnProperty.call(value, 'firstComment')) return readSettings(value);
  const { firstComment, ...settings } = value;
  const text = readReminderText(firstComment, enforceLimits ? maxLength : undefined);
  if (!text.ok) return undefined;
  const parsed = readSettings(settings);
  if (!parsed || (enforceLimits && text.value !== undefined && !takesFirstComment(parsed))) return undefined;
  return { ...parsed, ...(text.value !== undefined ? { firstComment: text.value } : {}) };
};

// TikTok adds a first comment only to a Direct Post whose comments are on,
// once it is public (an Only me post, the only kind while
// POSTPROXY_TIKTOK_PRIVATE_ONLY is on, never is).
const tikTokTakesFirstComment = (settings: TikTokPlatformSettings) =>
  settings.publishMode === 'DIRECT_POST' && settings.privacyLevel === 'PUBLIC_TO_EVERYONE' &&
  'disableComment' in settings && !settings.disableComment;

// YouTube turns comments off on a video made for kids.
const youtubeTakesFirstComment = (settings: YoutubePlatformSettings) =>
  isExplicitYoutubeSettings(settings) && !settings.madeForKids;

const readFacebookSettings = (
  value: unknown
): PlatformSettings['FACEBOOK_REELS'] | undefined =>
  isRecord(value) &&
  (hasExactKeys(value, ['publishMode']) ||
    (hasExactKeys(value, ['publishMode', 'isAiGenerated']) &&
      typeof value.isAiGenerated === 'boolean')) &&
  (value.publishMode === 'PUBLISH' || value.publishMode === 'PAGE_DRAFT')
    ? {
        publishMode: value.publishMode,
        ...(typeof value.isAiGenerated === 'boolean' ? { isAiGenerated: value.isAiGenerated } : {})
      }
    : undefined;

// Reminder platforms: {} with an optional first comment and note (the
// caption is read around it). A new request is held to the limits; a stored
// snapshot is read back at any length, so a queued post never becomes
// unreadable if a limit is ever lowered.
const readReminderSettings = (
  value: unknown,
  enforceLimits: boolean
): Omit<ReminderPlatformSettings, 'caption'> | undefined => {
  if (!isRecord(value) || Object.keys(value).some((key) => !reminderTextKeys.includes(key as ReminderTextKey))) {
    return undefined;
  }
  const settings: Omit<ReminderPlatformSettings, 'caption'> = {};
  for (const key of reminderTextKeys) {
    if (!Object.prototype.hasOwnProperty.call(value, key)) continue;
    const text = readReminderText(value[key], enforceLimits ? reminderTextMaxLengths[key] : undefined);
    if (!text.ok) return undefined;
    if (text.value !== undefined) settings[key] = text.value;
  }
  return settings;
};

// Threads: {} or { topicTag }. A null topic means none. The topic is only
// normalized here; its validity is checked by POST /posts.
const readThreadsSettings = (
  value: unknown
): PlatformSettings['THREADS'] | undefined => {
  if (!isRecord(value)) return undefined;
  if (hasExactKeys(value, [])) return {};
  if (!hasExactKeys(value, ['topicTag'])) return undefined;
  if (value.topicTag === null) return {};
  return typeof value.topicTag === 'string'
    ? { topicTag: normalizeThreadsTopicTag(value.topicTag) }
    : undefined;
};

/**
 * Reads one immutable settings snapshot for the selected destinations.
 * Omission is reserved for installed legacy clients and maps to the exact
 * controlled defaults used before this field existed. Once the object is
 * present, every selected platform must be explicit so malformed new-client
 * intent cannot silently fall back to a different outcome.
 */
const readPlatformSettingsSnapshot = (
  value: unknown,
  platforms: Platform[],
  allowLegacyShapes: boolean
): ReadPlatformSettingsResult => {
  if (value === undefined) {
    return { ok: true, value: createDefaultPlatformSettings(platforms) };
  }

  if (
    !isRecord(value) ||
    new Set(platforms).size !== platforms.length ||
    !hasExactKeys(value, platforms)
  ) {
    return { ok: false };
  }

  let settings: PlatformSettings = {};

  for (const platform of platforms) {
    if (platform === 'TIKTOK') {
      const parsed = readSettingsWithCaption(value.TIKTOK, (settings) =>
        readSettingsWithFirstComment(settings, (tikTok) => readTikTokSettings(tikTok, allowLegacyShapes),
          !allowLegacyShapes, automaticFirstCommentMaxLengths.TIKTOK, tikTokTakesFirstComment));
      if (!parsed) {
        return { ok: false };
      }
      settings = { ...settings, TIKTOK: parsed };
    } else if (platform === 'YOUTUBE_SHORTS') {
      const parsed = readSettingsWithCaption(value.YOUTUBE_SHORTS, (settings) =>
        readSettingsWithFirstComment(settings, (youtube) => readYoutubeSettings(youtube, allowLegacyShapes),
          !allowLegacyShapes, automaticFirstCommentMaxLengths.YOUTUBE_SHORTS, youtubeTakesFirstComment), true);
      if (!parsed) {
        return { ok: false };
      }
      settings = { ...settings, YOUTUBE_SHORTS: parsed };
    } else if (platform === 'INSTAGRAM_REELS') {
      const parsed = readSettingsWithCaption(value.INSTAGRAM_REELS, (settings) =>
        readSettingsWithFirstComment(settings, readInstagramSettings, !allowLegacyShapes));
      if (!parsed) {
        return { ok: false };
      }
      settings = { ...settings, INSTAGRAM_REELS: parsed };
    } else if (platform === 'FACEBOOK_REELS') {
      const parsed = readSettingsWithCaption(value.FACEBOOK_REELS, (settings) =>
        readSettingsWithFirstComment(settings, readFacebookSettings, !allowLegacyShapes));
      if (!parsed) {
        return { ok: false };
      }
      settings = { ...settings, FACEBOOK_REELS: parsed };
    } else if (platform === 'THREADS') {
      const parsed = readSettingsWithCaption(value.THREADS, (settings) =>
        readSettingsWithFirstComment(settings, readThreadsSettings, !allowLegacyShapes,
          automaticFirstCommentMaxLengths.THREADS));
      if (!parsed) {
        return { ok: false };
      }
      settings = { ...settings, THREADS: parsed };
    } else if (isReminderPlatform(platform)) {
      const parsed = readSettingsWithCaption(value[platform], (settings) =>
        readReminderSettings(settings, !allowLegacyShapes));
      if (!parsed) {
        return { ok: false };
      }
      settings = { ...settings, [platform]: parsed };
    }
  }

  return { ok: true, value: settings };
};

export const readPlatformSettings = (
  value: unknown,
  platforms: Platform[]
): ReadPlatformSettingsResult =>
  readPlatformSettingsSnapshot(value, platforms, false);

export const normalizePersistedPlatformSettings = (
  value: unknown,
  platforms: Platform[]
): PlatformSettings => {
  const parsed = readPlatformSettingsSnapshot(
    value === null ? undefined : value,
    platforms,
    true
  );

  if (!parsed.ok) {
    throw new Error('Persisted platform settings are invalid');
  }

  return parsed.value;
};

export const arePlatformSettingsEqual = (
  left: PlatformSettings | undefined,
  right: PlatformSettings | undefined,
  platforms: Platform[]
) => {
  const normalizedLeft = normalizePersistedPlatformSettings(left, platforms);
  const normalizedRight = normalizePersistedPlatformSettings(right, platforms);

  return platforms.every((platform) => {
    if (normalizedLeft[platform]?.caption !== normalizedRight[platform]?.caption) {
      return false;
    }
    // Every platform may hold a first comment (reminder or automatic).
    if (normalizedLeft[platform]?.firstComment !== normalizedRight[platform]?.firstComment) {
      return false;
    }
    if (platform === 'TIKTOK') {
      const leftSettings = normalizedLeft.TIKTOK;
      const rightSettings = normalizedRight.TIKTOK;
      if (
        leftSettings?.publishMode === 'DIRECT_POST' &&
        rightSettings?.publishMode === 'DIRECT_POST'
      ) {
        return tikTokDirectPostSettingKeys.every((key) =>
          (leftSettings as unknown as Record<string, unknown>)[key] ===
          (rightSettings as unknown as Record<string, unknown>)[key]
        );
      }
      return (
        leftSettings?.publishMode === rightSettings?.publishMode
      );
    }

    if (platform === 'YOUTUBE_SHORTS') {
      const leftSettings = normalizedLeft.YOUTUBE_SHORTS;
      const rightSettings = normalizedRight.YOUTUBE_SHORTS;

      if (leftSettings?.visibility !== rightSettings?.visibility) {
        return false;
      }

      if (leftSettings?.title !== rightSettings?.title) return false;
      // Both sides are normalized, so the removed certification is already
      // gone: an older-app post and a new-app retry with the same answers match.
      const leftIsExplicit = isExplicitYoutubeSettings(leftSettings);
      const rightIsExplicit = isExplicitYoutubeSettings(rightSettings);
      if (!leftIsExplicit || !rightIsExplicit) {
        return leftIsExplicit === rightIsExplicit;
      }

      return (
        leftSettings.title === rightSettings.title &&
        leftSettings.madeForKids === rightSettings.madeForKids &&
        leftSettings.containsSyntheticMedia === rightSettings.containsSyntheticMedia
      );
    }

    if (platform === 'INSTAGRAM_REELS') {
      return (
        normalizedLeft.INSTAGRAM_REELS?.shareToFeed ===
        normalizedRight.INSTAGRAM_REELS?.shareToFeed &&
        normalizedLeft.INSTAGRAM_REELS?.isAiGenerated ===
        normalizedRight.INSTAGRAM_REELS?.isAiGenerated
      );
    }

    if (platform === 'THREADS') {
      return normalizedLeft.THREADS?.topicTag === normalizedRight.THREADS?.topicTag;
    }

    // A reminder platform holds its caption and first comment (compared
    // above) and a note.
    if (isReminderPlatform(platform)) {
      return normalizedLeft[platform]?.note === normalizedRight[platform]?.note;
    }

    return (
      normalizedLeft.FACEBOOK_REELS?.publishMode ===
      normalizedRight.FACEBOOK_REELS?.publishMode &&
      normalizedLeft.FACEBOOK_REELS?.isAiGenerated ===
      normalizedRight.FACEBOOK_REELS?.isAiGenerated
    );
  });
};
