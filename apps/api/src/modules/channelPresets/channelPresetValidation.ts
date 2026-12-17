import {
  channelPresetConnectionIdMaxLength,
  channelPresetMaxChannels,
  channelPresetNameMaxCodePoints,
  channelPresetPlatforms,
  type ChannelPresetChannel,
  type ChannelPresetInput,
  type ChannelPresetPlatform
} from './channelPresetStore.js';

type ParseResult<T> = { ok: true; value: T } | { ok: false; message: string };

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

const hasExactKeys = (value: Record<string, unknown>, expectedKeys: readonly string[]) => {
  const keys = Object.keys(value);
  return (
    keys.length === expectedKeys.length &&
    expectedKeys.every((key) => Object.prototype.hasOwnProperty.call(value, key))
  );
};

const invalid = (message: string): { ok: false; message: string } => ({ ok: false, message });

// U+0000-U+001F and U+007F.
// eslint-disable-next-line no-control-regex -- rejects ASCII control characters in preset names
const asciiControlPattern = /[\u0000-\u001F\u007F]/;
// A high surrogate without a following low surrogate, or a low surrogate
// without a preceding high one. PostgreSQL cannot store either.
const loneSurrogatePattern = /[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/;

const isPlatform = (value: unknown): value is ChannelPresetPlatform =>
  typeof value === 'string' && (channelPresetPlatforms as readonly string[]).includes(value);

const readName = (value: unknown): ParseResult<string> => {
  if (typeof value !== 'string') {
    return invalid('name must be a string.');
  }

  const name = value.trim();

  if (name.length === 0) {
    return invalid('name must not be empty.');
  }

  if (asciiControlPattern.test(name)) {
    return invalid('name must not contain control characters.');
  }

  if (loneSurrogatePattern.test(name)) {
    return invalid('name must be valid Unicode text.');
  }

  // Count code points, not UTF-16 units, so Thai and emoji names get the
  // full allowance.
  if ([...name].length > channelPresetNameMaxCodePoints) {
    return invalid(`name must be at most ${channelPresetNameMaxCodePoints} characters.`);
  }

  return { ok: true, value: name };
};

const readConnectionId = (value: unknown, path: string): ParseResult<string | null> => {
  if (value === null) {
    return { ok: true, value: null };
  }

  // Opaque: the app resolves it against the member's own connections and
  // publishing checks ownership again, so only the shape is checked here.
  // Blank values are rejected.
  if (
    typeof value !== 'string' ||
    value.trim().length === 0 ||
    value.length > channelPresetConnectionIdMaxLength ||
    asciiControlPattern.test(value) ||
    loneSurrogatePattern.test(value)
  ) {
    return invalid(
      `${path}.connectionId must be null or a non-empty string of at most ` +
      `${channelPresetConnectionIdMaxLength} characters.`
    );
  }

  return { ok: true, value };
};

// Each platform allows exactly one of these key lists. YouTube, Instagram and
// Facebook also allow their AI answer since 2026-11-15; presets saved by older
// apps (and older app builds, which check these settings for an exact key
// count) keep the shorter shape, so the answer is echoed only when it was
// stored.
const settingsKeys: Record<ChannelPresetPlatform, readonly (readonly string[])[]> = {
  TIKTOK: [['mode']],
  YOUTUBE_SHORTS: [
    ['visibility', 'madeForKids'],
    ['visibility', 'madeForKids', 'containsSyntheticMedia']
  ],
  INSTAGRAM_REELS: [
    ['shareToFeed'],
    ['shareToFeed', 'isAiGenerated']
  ],
  FACEBOOK_REELS: [
    ['mode'],
    ['mode', 'isAiGenerated']
  ],
  THREADS: [[]],
  INSTAGRAM_PERSONAL: [[]],
  FACEBOOK_PROFILE: [[]],
  FACEBOOK_GROUP: [[]]
};

// Reads an optional AI answer. When the key is absent the result is empty, so
// the caller echoes exactly the keys that were sent or stored; otherwise the
// answer is true, false or null (not chosen yet).
const readOptionalAiAnswer = <Key extends string>(
  settings: Record<string, unknown>,
  key: Key,
  platform: ChannelPresetPlatform,
  path: string
): ParseResult<Partial<Record<Key, boolean | null>>> => {
  if (!Object.prototype.hasOwnProperty.call(settings, key)) {
    return { ok: true, value: {} };
  }

  const answer = settings[key];

  if (answer !== null && typeof answer !== 'boolean') {
    return invalid(`${path}.settings.${key} for ${platform} must be true, false or null.`);
  }

  return { ok: true, value: { [key]: answer } as Partial<Record<Key, boolean | null>> };
};

const readChannel = (value: unknown, path: string): ParseResult<ChannelPresetChannel> => {
  if (!isRecord(value)) {
    return invalid(`${path} must be an object.`);
  }

  if (!hasExactKeys(value, ['platform', 'connectionId', 'settings'])) {
    return invalid(`${path} must have exactly the keys platform, connectionId and settings.`);
  }

  if (!isPlatform(value.platform)) {
    return invalid(`${path}.platform must be one of ${channelPresetPlatforms.join(', ')}.`);
  }

  const platform = value.platform;
  const connectionId = readConnectionId(value.connectionId, path);

  if (!connectionId.ok) {
    return connectionId;
  }

  const settings = value.settings;
  const allowedKeyLists = settingsKeys[platform];

  // An exact allowlist: TikTok's per-clip choices (privacy, interaction,
  // branded content, AI content, confirmations), which TikTok's rules require
  // for every post, and YouTube titles can never be stored in a preset. The
  // YouTube, Instagram and Facebook AI answers are allowed because the member
  // sees them in the review and can change them before every post.
  if (!isRecord(settings) || !allowedKeyLists.some((keys) => hasExactKeys(settings, keys))) {
    return invalid(
      `${path}.settings for ${platform} must be an object with exactly the keys ` +
      `${allowedKeyLists.map((keys) => keys.join(', ')).join(' or ')}.`
    );
  }

  if (platform === 'TIKTOK') {
    if (settings.mode !== 'inboxDraft' && settings.mode !== 'directPost') {
      return invalid(`${path}.settings.mode for TIKTOK must be "inboxDraft" or "directPost".`);
    }

    return {
      ok: true,
      value: { platform, connectionId: connectionId.value, settings: { mode: settings.mode } }
    };
  }

  if (platform === 'YOUTUBE_SHORTS') {
    if (
      settings.visibility !== 'private' &&
      settings.visibility !== 'unlisted' &&
      settings.visibility !== 'public'
    ) {
      return invalid(`${path}.settings.visibility for YOUTUBE_SHORTS must be "private", "unlisted" or "public".`);
    }

    if (settings.madeForKids !== null && typeof settings.madeForKids !== 'boolean') {
      return invalid(`${path}.settings.madeForKids for YOUTUBE_SHORTS must be true, false or null.`);
    }

    const syntheticMediaAnswer = readOptionalAiAnswer(settings, 'containsSyntheticMedia', platform, path);

    if (!syntheticMediaAnswer.ok) {
      return syntheticMediaAnswer;
    }

    return {
      ok: true,
      value: {
        platform,
        connectionId: connectionId.value,
        settings: {
          visibility: settings.visibility,
          madeForKids: settings.madeForKids,
          ...syntheticMediaAnswer.value
        }
      }
    };
  }

  if (platform === 'INSTAGRAM_REELS') {
    if (typeof settings.shareToFeed !== 'boolean') {
      return invalid(`${path}.settings.shareToFeed for INSTAGRAM_REELS must be true or false.`);
    }

    const instagramAiLabel = readOptionalAiAnswer(settings, 'isAiGenerated', platform, path);

    if (!instagramAiLabel.ok) {
      return instagramAiLabel;
    }

    return {
      ok: true,
      value: {
        platform,
        connectionId: connectionId.value,
        settings: { shareToFeed: settings.shareToFeed, ...instagramAiLabel.value }
      }
    };
  }

  if (platform === 'THREADS' || platform === 'INSTAGRAM_PERSONAL' || platform === 'FACEBOOK_PROFILE' ||
      platform === 'FACEBOOK_GROUP') {
    return { ok: true, value: { platform, connectionId: connectionId.value, settings: {} } };
  }

  if (settings.mode !== 'pageDraft' && settings.mode !== 'publish' && settings.mode !== null) {
    return invalid(`${path}.settings.mode for FACEBOOK_REELS must be "pageDraft", "publish" or null.`);
  }

  const facebookAiLabel = readOptionalAiAnswer(settings, 'isAiGenerated', platform, path);

  if (!facebookAiLabel.ok) {
    return facebookAiLabel;
  }

  return {
    ok: true,
    value: {
      platform,
      connectionId: connectionId.value,
      settings: { mode: settings.mode, ...facebookAiLabel.value }
    }
  };
};

const readChannels = (value: unknown): ParseResult<ChannelPresetChannel[]> => {
  if (!Array.isArray(value)) {
    return invalid('channels must be an array.');
  }

  if (value.length < 1 || value.length > channelPresetMaxChannels) {
    return invalid(`channels must contain 1 to ${channelPresetMaxChannels} entries.`);
  }

  const channels: ChannelPresetChannel[] = [];
  const seen = new Set<ChannelPresetPlatform>();

  for (const [index, entry] of value.entries()) {
    const path = `channels[${index}]`;
    const channel = readChannel(entry, path);

    if (!channel.ok) {
      return channel;
    }

    if (seen.has(channel.value.platform)) {
      return invalid(`${path}.platform ${channel.value.platform} appears more than once.`);
    }

    seen.add(channel.value.platform);
    channels.push(channel.value);
  }

  return { ok: true, value: channels };
};

/**
 * Parses a POST/PUT /channel-presets body. Anything outside the documented
 * shape is rejected; the returned value is a normalized copy (trimmed name,
 * fixed key order) that is safe to store and echo back.
 */
export const parseChannelPresetInput = (body: unknown): ParseResult<ChannelPresetInput> => {
  if (!isRecord(body)) {
    return invalid('Request body must be a JSON object with name and channels.');
  }

  const unknownKey = Object.keys(body).find((key) => key !== 'name' && key !== 'channels');

  if (unknownKey !== undefined) {
    return invalid(`Unknown field "${unknownKey}". Only name and channels are allowed.`);
  }

  const name = readName(body.name);

  if (!name.ok) {
    return name;
  }

  const channels = readChannels(body.channels);

  if (!channels.ok) {
    return channels;
  }

  return { ok: true, value: { name: name.value, channels: channels.value } };
};

/**
 * Reads channels stored in the database with the same rules, but skips
 * malformed, unknown or duplicate entries instead of failing, so one bad row
 * can never break the member's list. The preset itself stays listed so it can
 * still be edited or deleted.
 */
export const readStoredChannelPresetChannels = (value: unknown): ChannelPresetChannel[] => {
  if (!Array.isArray(value)) {
    return [];
  }

  const channels: ChannelPresetChannel[] = [];
  const seen = new Set<ChannelPresetPlatform>();

  for (const entry of value) {
    const channel = readChannel(entry, 'channel');

    if (!channel.ok || seen.has(channel.value.platform)) {
      continue;
    }

    seen.add(channel.value.platform);
    channels.push(channel.value);

    if (channels.length === channelPresetMaxChannels) {
      break;
    }
  }

  return channels;
};
