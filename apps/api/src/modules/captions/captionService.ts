import type { Platform } from '../posts/postStore.js';
import { readCaptionStorageIssue, readPlatformCaptionIssue } from '../posts/platformCaptionValidation.js';
import { normalizeAppLanguage, type AppLanguage } from '../shared/appLanguage.js';
import { captionLanguageCatalog, type CaptionLanguageCode } from './captionLanguages.generated.js';
import { fitChannelHashtags } from './realClipCaptionHashtags.js';

const affiliateLinkPlaceholder = '[ใส่ลิงก์ Affiliate ที่นี่]';
const trendingHashtags = ['#ของดีบอกต่อ', '#ช้อปออนไลน์', '#โปรดีบอกต่อ', '#รีวิวจริง', '#สายช้อป'];
const captionKeywordMaxLength = 80;

export type GeneratedCaption = {
  caption: string;
  hashtags: string[];
  affiliateLinkPlaceholder: string;
  model: 'local-template';
};

const normalizeKeywords = (keywords: unknown) => {
  if (!Array.isArray(keywords)) {
    return [];
  }

  return keywords
    .filter((keyword): keyword is string => typeof keyword === 'string')
    .map((keyword) => keyword.trim())
    .filter(Boolean)
    .slice(0, 3);
};

export const validateCaptionKeywords = (keywords: unknown) => {
  const normalized = normalizeKeywords(keywords);

  if (normalized.length < 1 || normalized.length > 2) {
    return {
      ok: false as const,
      message: 'keywords must contain 1 or 2 non-empty values'
    };
  }

  if (normalized.some((keyword) => keyword.length > captionKeywordMaxLength)) {
    return {
      ok: false as const,
      message: `keywords must be ${captionKeywordMaxLength} characters or fewer`
    };
  }

  return {
    ok: true as const,
    keywords: normalized
  };
};

export const generateLocalAffiliateCaption = (keywords: string[]): GeneratedCaption => {
  const keywordText = keywords.join(' + ');
  const hashtags = [...trendingHashtags];

  return {
    model: 'local-template',
    affiliateLinkPlaceholder,
    hashtags,
    caption: [
      `ของมันต้องมี! ${keywordText} ตัวนี้น่าลองมาก 🔥`,
      'ใครกำลังมองหาไอเทมช่วยให้ชีวิตง่ายขึ้น ห้ามเลื่อนผ่านนะ ✨',
      'รีบเช็กโปรก่อนหมด แล้วค่อยตัดสินใจก็ยังทัน 🛒',
      '',
      hashtags.join(' '),
      '',
      affiliateLinkPlaceholder
    ].join('\n')
  };
};

export type RealClipCaptionMode = 'AUDIO_ONLY' | 'AUDIO_WITH_FRAMES';

// One generation costs the same regardless of how many channels it writes.
// Smart uses the stronger model and the clip's preview video.
export const realClipCaptionTiers = ['standard', 'smart'] as const;
export type RealClipCaptionTier = (typeof realClipCaptionTiers)[number];
export const realClipCaptionCreditsPerGeneration: Record<RealClipCaptionTier, number> = { standard: 1, smart: 2 };
// Kept only to recognize installed clients' former quotes during rollout.
export const realClipCaptionCreditsPerChannel = realClipCaptionCreditsPerGeneration;
// The app sends one frame near the start plus evenly spaced frames.
export const maxRealClipCaptionFrames = 10;

// Product output choices, not a claim about supported spoken/audio languages.
export const realClipCaptionLanguages = [
  'auto', ...captionLanguageCatalog.map(({ code }) => code)
] as const;
export type RealClipCaptionLanguage = 'auto' | CaptionLanguageCode;
const realClipCaptionLanguageCodes = new Set<string>(realClipCaptionLanguages);
const realClipCaptionLanguageRequestAliases = new Map<string, CaptionLanguageCode>(
  captionLanguageCatalog.flatMap(({ code, aliases }) => aliases.map((alias) => [alias, code] as const))
);

// Writing-style choices shared with saved caption style memory
// (modules/captionStyles), so both accept exactly the same values.
export const captionWritingStyleTones = ['auto', 'friendly', 'playful', 'direct_review', 'soft_sell'] as const;
export const captionWritingStyleLengths = ['auto', 'short', 'medium'] as const;
export const captionWritingStyleEmojis = ['auto', 'none', 'light'] as const;

export type RealClipCaptionWritingStyle = {
  tone: (typeof captionWritingStyleTones)[number];
  length: (typeof captionWritingStyleLengths)[number];
  emoji: (typeof captionWritingStyleEmojis)[number];
  examples: string[];
};

/**
 * One part of a clip the seller splits into several posts, as a time range of
 * the original clip the AI sees whole (2026-12-10). `id` is `p` plus 1-2 digits.
 */
export type RealClipCaptionPart = {
  id: string;
  startSeconds: number;
  endSeconds: number;
};

export const minRealClipCaptionParts = 2;
export const maxRealClipCaptionParts = 30;
// Six hours: far past any clip the app can split, but keeps the numbers sane.
export const maxRealClipCaptionClipSeconds = 6 * 60 * 60;
const realClipCaptionPartIdPattern = /^p[0-9]{1,2}$/;
// The app adds the part number and this line before each part's caption; the
// AI is asked for at most 60 characters and anything longer is dropped.
export const maxRealClipPartOpeningCharacters = 80;

export type RealClipCaptionRequest = {
  // Clip media key: the extracted M4A when mediaKind is 'audio', else the video.
  videoS3Key: string;
  mediaKind?: 'audio' | 'video';
  platforms?: Platform[];
  guidance?: string;
  /** Requested text output language; omitted/auto keeps media-based selection. */
  captionLanguage?: RealClipCaptionLanguage;
  /** Final automatic fallback only; omission preserves the legacy Thai prompt. */
  appLanguage?: AppLanguage;
  writingStyle?: RealClipCaptionWritingStyle;
  /** Omitted means Standard, so older apps keep their price and behavior. */
  captionTier?: RealClipCaptionTier;
  /**
   * Parts of a split clip set. The AI then also writes one opening line per
   * part (`partOpenings`); the price is unchanged. Omitted keeps the legacy flow.
   */
  parts?: RealClipCaptionPart[];
  selectedFrameKeys: string[];
  /**
   * Second in the clip each selected frame was taken at, aligned with
   * `selectedFrameKeys`. Kept only together with `parts`.
   */
  selectedFrameSeconds?: number[];
  deleteAfterUse: boolean;
};

export type RealClipCaptionContext = {
  selectedCaptionLanguage: string;
  selectedTargetMarket: string;
  selectedTone: string;
  detectedSpokenLanguage: string;
  suggestedCaptionLanguage: string;
  suggestedTargetMarket: string;
};

export type RealClipCaptionTranscriptContext = {
  text: string;
  language: string;
  durationSeconds: number;
  model: string;
};

export type RealClipCaptionResult = {
  model: 'local-real-clip-template';
  caption: string;
  captionOptions: string[];
  hooks: string[];
  hashtags: string[];
  platformCaptions?: RealClipPlatformCaptions;
  seoKeywords: string[];
  searchTitle: string;
  /**
   * AI-written YouTube Shorts title. Present only when the model wrote a valid
   * one (at most 100 code points, no `<` `>`, hashtags or emoji); never on the
   * local fallback template. Older apps ignore it.
   */
  youtubeTitle?: string;
  /**
   * One opening sentence per requested part id, written only from what is
   * heard or seen in that part. Present only when the request had `parts`;
   * ids without a valid, grounded opening are left out, so it may be `{}`.
   */
  partOpenings?: Record<string, string>;
  affiliateLinkPlaceholder: string;
  context: RealClipCaptionContext;
  source: {
    videoS3Key: string;
    mode: RealClipCaptionMode;
    selectedFrameCount: number;
  };
};

export type RealClipPlatformCaptions = Partial<Record<Platform, { caption: string; hashtags: string[] }>>;

const captionPlatforms: readonly Platform[] = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'];

// One channel's caption and hashtag list, or undefined when the entry has no
// caption text, no hashtag list, or its delivered text breaks a limit of that
// channel. A hashtag that cannot be used is dropped and never fails the entry;
// `fitChannelHashtags` holds the hashtag rules (Threads keeps one topic tag,
// which the app offers as the topic).
export const readRealClipPlatformCaption = (platform: Platform, entry: unknown) => {
  if (!entry || typeof entry !== 'object' || Array.isArray(entry)) return undefined;
  const { caption, hashtags } = entry as Record<string, unknown>;
  if (typeof caption !== 'string' || !caption.trim() || !Array.isArray(hashtags)) return undefined;
  const fitted = fitChannelHashtags(platform, caption.trim(), hashtags);
  // Mobile appends the tags after a blank line. Validate that delivered text,
  // including multibyte Thai characters, before accepting a paid AI result.
  const deliveredCaption = [fitted.caption, fitted.hashtags.join(' ')].filter(Boolean).join('\n\n');
  if (readCaptionStorageIssue(deliveredCaption, [platform]) || readPlatformCaptionIssue(deliveredCaption, [platform])) return undefined;
  return fitted;
};

// Require every requested channel. Never silently substitute a shared caption
// for a missing AI variant or return a partial set as a successful generation.
export const readRealClipPlatformCaptions = (value: unknown, platforms: readonly Platform[]): RealClipPlatformCaptions | undefined => {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return undefined;
  const input = value as Record<string, unknown>;
  const captions: RealClipPlatformCaptions = {};
  for (const platform of platforms) {
    const entry = readRealClipPlatformCaption(platform, input[platform]);
    if (!entry) return undefined;
    captions[platform] = entry;
  }
  return captions;
};

const graphemeSegmenter = new Intl.Segmenter(undefined, { granularity: 'grapheme' });
const countGraphemes = (text: string) => {
  let count = 0;
  for (const _segment of graphemeSegmenter.segment(text)) count += 1;
  return count;
};

// The route's last check on any provider's openings: requested ids only,
// non-empty trimmed text within the length limit. Anything else is left out;
// missing or invalid openings never fail or refund a caption.
export const readRealClipPartOpenings = (value: unknown, parts: readonly RealClipCaptionPart[]): Record<string, string> => {
  const openings: Record<string, string> = {};
  if (!value || typeof value !== 'object' || Array.isArray(value)) return openings;
  const input = value as Record<string, unknown>;
  for (const { id } of parts) {
    const text = Object.hasOwn(input, id) ? input[id] : undefined;
    if (typeof text !== 'string') continue;
    const trimmed = text.trim();
    if (trimmed && countGraphemes(trimmed) <= maxRealClipPartOpeningCharacters) openings[id] = trimmed;
  }
  return openings;
};

const readRequiredString = (value: unknown) => {
  if (typeof value !== 'string') {
    return undefined;
  }

  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : undefined;
};

const readOptionalString = (value: unknown, maxLength = 240) => {
  const trimmed = readRequiredString(value);
  return trimmed ? trimmed.slice(0, maxLength) : undefined;
};

const normalizeStringList = (value: unknown) => {
  if (!Array.isArray(value)) {
    return [];
  }

  return [...new Set(value
    .filter((item): item is string => typeof item === 'string')
    .map((item) => item.trim())
    .filter(Boolean))];
};

// The app uploads caption frames as JPEG stills (frame_N.jpg).
const isCaptionFrameImageKey = (key: string) => /\.(?:jpe?g|png|webp)$/i.test(key);

const readBoolean = (value: unknown) => value === true;

const readStyleEnum = <T extends string>(value: unknown, values: readonly T[]): T | undefined => {
  if (value === undefined) return 'auto' as T;
  return typeof value === 'string' && values.includes(value as T) ? value as T : undefined;
};

const validateWritingStyle = (value: unknown) => {
  if (value === undefined) return { ok: true as const, style: undefined };
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    return { ok: false as const, message: 'writingStyle must be an object' };
  }

  const input = value as Record<string, unknown>;
  const tone = readStyleEnum(input.tone, captionWritingStyleTones);
  const length = readStyleEnum(input.length, captionWritingStyleLengths);
  const emoji = readStyleEnum(input.emoji, captionWritingStyleEmojis);
  if (!tone) return { ok: false as const, message: 'writingStyle.tone is invalid' };
  if (!length) return { ok: false as const, message: 'writingStyle.length is invalid' };
  if (!emoji) return { ok: false as const, message: 'writingStyle.emoji is invalid' };

  const examples = input.examples === undefined ? [] : input.examples;
  if (!Array.isArray(examples) || examples.length > 3) {
    return { ok: false as const, message: 'writingStyle.examples must be an array of at most 3 strings' };
  }
  const normalizedExamples: string[] = [];
  for (const example of examples) {
    if (typeof example !== 'string' || !example.trim() || example.trim().length > 500) {
      return { ok: false as const, message: 'writingStyle.examples must contain non-empty strings of at most 500 characters' };
    }
    normalizedExamples.push(example.trim());
  }

  return { ok: true as const, style: { tone, length, emoji, examples: normalizedExamples } };
};

const isClipSecond = (value: unknown): value is number =>
  typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= maxRealClipCaptionClipSeconds;

const validateParts = (value: unknown) => {
  if (value === undefined) return { ok: true as const, parts: undefined };
  const invalid = {
    ok: false as const,
    message: `parts must contain ${minRealClipCaptionParts} to ${maxRealClipCaptionParts} entries, each with a unique id ` +
      `("p" and 1-2 digits) and 0 <= startSeconds < endSeconds <= ${maxRealClipCaptionClipSeconds}`
  };
  if (!Array.isArray(value) || value.length < minRealClipCaptionParts || value.length > maxRealClipCaptionParts) return invalid;
  const parts: RealClipCaptionPart[] = [];
  const ids = new Set<string>();
  for (const entry of value) {
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) return invalid;
    const { id, startSeconds, endSeconds } = entry as Record<string, unknown>;
    if (typeof id !== 'string' || !realClipCaptionPartIdPattern.test(id) || ids.has(id)) return invalid;
    if (!isClipSecond(startSeconds) || !isClipSecond(endSeconds) || endSeconds <= startSeconds) return invalid;
    ids.add(id);
    parts.push({ id, startSeconds, endSeconds });
  }
  return { ok: true as const, parts };
};

// One second per raw `selectedFrameKeys` entry, then kept for the same
// entries `normalizeStringList` keeps (first copy of each trimmed key).
const validateFrameSeconds = (value: unknown, rawFrameKeys: unknown) => {
  const keys = Array.isArray(rawFrameKeys) ? rawFrameKeys as unknown[] : [];
  if (!Array.isArray(value) || value.length !== keys.length || !value.every(isClipSecond)) {
    return {
      ok: false as const,
      code: 'AI_CAPTION_FRAME_INVALID',
      message: `selectedFrameSeconds must hold one second (0 to ${maxRealClipCaptionClipSeconds}) for each selectedFrameKeys entry`
    };
  }
  const seen = new Set<string>();
  const seconds: number[] = [];
  keys.forEach((key, index) => {
    if (typeof key !== 'string') return;
    const trimmed = key.trim();
    if (!trimmed || seen.has(trimmed)) return;
    seen.add(trimmed);
    seconds.push(value[index] as number);
  });
  return { ok: true as const, seconds };
};

export const validateRealClipCaptionRequest = (body: unknown) => {
  const payload = body && typeof body === 'object' ? (body as Record<string, unknown>) : {};
  const audioS3Key = readRequiredString(payload.audioS3Key);
  const requestedVideoS3Key = readRequiredString(payload.videoS3Key);

  if (audioS3Key && requestedVideoS3Key) {
    return {
      ok: false as const,
      message: 'Provide exactly one of audioS3Key or videoS3Key'
    };
  }

  const videoS3Key = audioS3Key ?? requestedVideoS3Key;

  if (!videoS3Key) {
    return {
      ok: false as const,
      message: 'audioS3Key or videoS3Key is required'
    };
  }

  if (audioS3Key && !audioS3Key.toLowerCase().endsWith('.m4a')) {
    return {
      ok: false as const,
      message: 'audioS3Key must identify an M4A file'
    };
  }

  const writingStyle = validateWritingStyle(payload.writingStyle);
  if (!writingStyle.ok) return writingStyle;

  const rawCaptionLanguage = payload.captionLanguage;
  const captionLanguage = typeof rawCaptionLanguage === 'string'
    ? (realClipCaptionLanguageCodes.has(rawCaptionLanguage)
      ? rawCaptionLanguage as RealClipCaptionLanguage
      : realClipCaptionLanguageRequestAliases.get(rawCaptionLanguage))
    : undefined;
  if (rawCaptionLanguage !== undefined && !captionLanguage) {
    return { ok: false as const, message: 'captionLanguage must be auto or a supported caption output language' };
  }
  const appLanguage = normalizeAppLanguage(payload.appLanguage);

  const platforms = payload.platforms;
  if (platforms !== undefined && (!Array.isArray(platforms) || platforms.length < 1 || platforms.length > captionPlatforms.length ||
    platforms.some((platform) => typeof platform !== 'string' || !captionPlatforms.includes(platform as Platform)) ||
    new Set(platforms).size !== platforms.length)) {
    return { ok: false as const, message: `platforms must contain 1 to ${captionPlatforms.length} unique supported platforms` };
  }

  const parts = validateParts(payload.parts);
  if (!parts.ok) return parts;

  const selectedFrameKeys = normalizeStringList(payload.selectedFrameKeys);
  if (selectedFrameKeys.length > maxRealClipCaptionFrames) {
    return {
      ok: false as const,
      code: 'AI_CAPTION_FRAME_INVALID',
      message: `selectedFrameKeys must contain at most ${maxRealClipCaptionFrames} images`
    };
  }
  if (!selectedFrameKeys.every(isCaptionFrameImageKey)) {
    return {
      ok: false as const,
      code: 'AI_CAPTION_FRAME_INVALID',
      message: 'selectedFrameKeys must reference JPEG, PNG or WebP images'
    };
  }
  // Frame times only matter for part openings; a request without parts keeps
  // ignoring the field, as servers did before it existed.
  const frameSeconds = parts.parts && payload.selectedFrameSeconds !== undefined
    ? validateFrameSeconds(payload.selectedFrameSeconds, payload.selectedFrameKeys)
    : undefined;
  if (frameSeconds && !frameSeconds.ok) return frameSeconds;

  const rawCaptionTier = payload.captionTier;
  if (rawCaptionTier !== undefined && !realClipCaptionTiers.includes(rawCaptionTier as RealClipCaptionTier)) {
    return {
      ok: false as const,
      code: 'AI_CAPTION_TIER_INVALID',
      message: 'captionTier must be standard or smart'
    };
  }
  const captionTier = rawCaptionTier as RealClipCaptionTier | undefined;

  return {
    ok: true as const,
    request: {
      videoS3Key,
      ...(audioS3Key ? { mediaKind: 'audio' as const } : {}),
      ...(platforms !== undefined ? { platforms: platforms as Platform[] } : {}),
      guidance: readOptionalString(payload.guidance),
      ...(captionLanguage !== undefined ? { captionLanguage } : {}),
      ...(appLanguage ? { appLanguage } : {}),
      ...(writingStyle.style ? { writingStyle: writingStyle.style } : {}),
      ...(captionTier !== undefined ? { captionTier } : {}),
      ...(parts.parts ? { parts: parts.parts } : {}),
      selectedFrameKeys,
      ...(frameSeconds?.ok ? { selectedFrameSeconds: frameSeconds.seconds } : {}),
      deleteAfterUse: readBoolean(payload.deleteAfterUse)
    }
  };
};

const languageProfiles: Record<string, { language: string; market: string }> = {
  ar: { language: 'Arabic', market: 'Middle East' },
  de: { language: 'German', market: 'Germany' },
  en: { language: 'English', market: 'Global' },
  es: { language: 'Spanish', market: 'Spanish-speaking markets' },
  fr: { language: 'French', market: 'France' },
  hi: { language: 'Hindi', market: 'India' },
  id: { language: 'Indonesian', market: 'Indonesia' },
  ja: { language: 'Japanese', market: 'Japan' },
  ko: { language: 'Korean', market: 'South Korea' },
  ms: { language: 'Malay', market: 'Malaysia' },
  pt: { language: 'Portuguese', market: 'Brazil' },
  th: { language: 'Thai', market: 'Thailand' },
  vi: { language: 'Vietnamese', market: 'Vietnam' },
  zh: { language: 'Chinese', market: 'Chinese-speaking markets' }
};

const normalizeLanguageCode = (language: string) =>
  language.trim().toLowerCase().split(/[-_]/)[0] || 'auto';

const readLanguageProfile = (language: string) => {
  const languageCode = normalizeLanguageCode(language);

  return {
    code: languageCode,
    ...(languageProfiles[languageCode] ?? {
      language: languageCode === 'auto' ? 'auto' : languageCode,
      market: 'Global'
    })
  };
};

const buildRealClipCaptionContext = (
  transcript?: RealClipCaptionTranscriptContext
): RealClipCaptionContext => {
  if (!transcript) {
    return {
      selectedCaptionLanguage: 'auto',
      selectedTargetMarket: 'auto',
      selectedTone: 'auto',
      detectedSpokenLanguage: 'auto',
      suggestedCaptionLanguage: 'auto',
      suggestedTargetMarket: 'auto'
    };
  }

  const profile = readLanguageProfile(transcript.language);

  return {
    selectedCaptionLanguage: profile.language,
    selectedTargetMarket: profile.market,
    selectedTone: 'auto',
    detectedSpokenLanguage: profile.code,
    suggestedCaptionLanguage: profile.language,
    suggestedTargetMarket: profile.market
  };
};

export const generateLocalRealClipCaption = ({
  request,
  mode,
  transcript
}: {
  request: RealClipCaptionRequest;
  mode: RealClipCaptionMode;
  transcript?: RealClipCaptionTranscriptContext;
}): RealClipCaptionResult => {
  const context = buildRealClipCaptionContext(transcript);
  // A local template cannot verify the current media. Keep both shared and
  // advanced fallbacks visibly blank instead of inventing a sales caption.
  const caption = '[เขียนเรื่องที่เห็นจริงในคลิปของคุณที่นี่]';
  return {
    model: 'local-real-clip-template',
    caption,
    captionOptions: [caption],
    hooks: [],
    hashtags: [],
    ...(request.platforms ? { platformCaptions: Object.fromEntries(request.platforms.map(platform =>
      [platform, { caption, hashtags: [] }])) as RealClipPlatformCaptions } : {}),
    seoKeywords: [],
    searchTitle: '',
    // The template has no evidence for any part, so it writes no openings.
    ...(request.parts ? { partOpenings: {} } : {}),
    affiliateLinkPlaceholder,
    context,
    source: {
      videoS3Key: request.videoS3Key,
      mode,
      selectedFrameCount: mode === 'AUDIO_WITH_FRAMES' ? request.selectedFrameKeys.length : 0
    }
  };
};
