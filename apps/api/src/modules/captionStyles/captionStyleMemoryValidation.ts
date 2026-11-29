import {
  captionWritingStyleEmojis,
  captionWritingStyleLengths,
  captionWritingStyleTones
} from '../captions/captionService.js';
import {
  captionStyleMaxAccountSet,
  captionStyleMaxExampleLength,
  captionStyleMaxExamples,
  captionStyleMaxSlots,
  type CaptionStyleSlot,
  type CaptionStyleSlotInput
} from './captionStyleMemoryStore.js';

type ParseResult<T> = { ok: true; value: T } | { ok: false; message: string };

const invalid = (message: string): { ok: false; message: string } => ({ ok: false, message });

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

// Contacts, links, handles and hashtags, removed in this order. Mobile applies
// the same list in Dart (keep both identical): a cleaned example must not
// change when the other side cleans it again.
const captionStyleExampleRemovals: readonly RegExp[] = [
  // Links.
  /(?:https?:\/\/|www\.)\S+/gi,
  // Email addresses.
  /[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+/g,
  // LINE ids written as "Line: x", "LINE ID: x", "ไลน์ x", "ไอดีไลน์ x".
  /(?:\bline\s*(?:id)?\s*[:：]|ไอดี\s*ไลน์|ไลน์\s*(?:ไอดี)?)\s*[:：]?\s*@?[A-Za-z0-9._-]+/gi,
  // @handles.
  /(?<![A-Za-z0-9_@])@[A-Za-z0-9._]{2,}/g,
  // Bare domains such as shopee.co.th/myshop.
  /\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:com|net|org|co|th|me|app|link|ly|io|shop|store|asia|page|gl|to|cc|info|biz|vn|ph|id|my|sg)\b(?:\/\S*)?/gi,
  // Phone numbers: nine or more digits, optionally separated.
  /(?<![A-Za-z0-9_])\+?\d(?:[ .-]?\d){8,}(?![A-Za-z0-9_])/g,
  // Hashtags.
  /[#＃][^\s#＃]+/g
];

/**
 * Removes links, emails, LINE ids, @handles, domains, phone numbers and
 * hashtags from a caption example, then tidies the spacing. Idempotent.
 */
export const cleanCaptionStyleExample = (value: string): string => {
  let text = value;

  for (const pattern of captionStyleExampleRemovals) {
    text = text.replace(pattern, ' ');
  }

  return text
    .split('\n')
    .map((line) => line.replace(/[ \t\u00a0]+/g, ' ').trim())
    .join('\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
};

const captionLanguagePattern = /^(auto|[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})?)$/;
const accountSetPathPattern = /^(?:[1-9]|10)$/;
// PostgreSQL cannot store U+0000 or a lone surrogate in a JSON column.
// eslint-disable-next-line no-control-regex -- PostgreSQL JSON cannot store U+0000
const unstorableTextPattern = /\u0000|[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/;

const readEnum = <T extends string>(value: unknown, values: readonly T[], field: string): ParseResult<T> =>
  typeof value === 'string' && (values as readonly string[]).includes(value)
    ? { ok: true, value: value as T }
    : invalid(`${field} must be one of ${values.join(', ')}.`);

/**
 * The longest entry accepted before cleaning. Cleaning only removes text, so
 * a valid example (at most 500 characters after cleaning) with its hashtags,
 * links and contacts still fits; a longer one is rejected before any pattern
 * runs.
 */
export const captionStyleMaxRawExampleLength = 2000;

const readCleanedList = (value: unknown, field: string): ParseResult<string[]> => {
  if (!Array.isArray(value) || value.length > captionStyleMaxExamples) {
    return invalid(`${field} must be an array of at most ${captionStyleMaxExamples} strings.`);
  }

  const cleaned: string[] = [];

  for (const entry of value) {
    if (typeof entry !== 'string') {
      return invalid(`${field} must contain only strings.`);
    }

    // Checked before cleaning: some cleaning patterns take time that grows
    // with the square of the length, so an oversized entry must never reach
    // them (a 1 MB body could otherwise block the server for minutes).
    if (entry.length > captionStyleMaxRawExampleLength) {
      return invalid(`${field} entries must be at most ${captionStyleMaxExampleLength} characters.`);
    }

    if (unstorableTextPattern.test(entry)) {
      return invalid(`${field} must be valid Unicode text.`);
    }

    const text = cleanCaptionStyleExample(entry);

    if (text.length === 0 || cleaned.includes(text)) {
      continue;
    }

    if (text.length > captionStyleMaxExampleLength) {
      return invalid(`${field} entries must be at most ${captionStyleMaxExampleLength} characters.`);
    }

    cleaned.push(text);
  }

  return { ok: true, value: cleaned };
};

type SlotStyle = Omit<CaptionStyleSlotInput, 'accountSet' | 'captionLanguage'>;

const readSlotStyle = (body: Record<string, unknown>, prefix: string): ParseResult<SlotStyle> => {
  const tone = readEnum(body.tone, captionWritingStyleTones, `${prefix}tone`);
  if (!tone.ok) return tone;
  const length = readEnum(body.length, captionWritingStyleLengths, `${prefix}length`);
  if (!length.ok) return length;
  const emoji = readEnum(body.emoji, captionWritingStyleEmojis, `${prefix}emoji`);
  if (!emoji.ok) return emoji;

  const examples = readCleanedList(body.examples, `${prefix}examples`);
  if (!examples.ok) return examples;

  const pinned = readCleanedList(body.pinnedExamples ?? [], `${prefix}pinnedExamples`);
  if (!pinned.ok) return pinned;

  return {
    ok: true,
    value: {
      tone: tone.value,
      length: length.value,
      emoji: emoji.value,
      examples: examples.value,
      // Pinned is a subset of examples: anything else is dropped silently.
      pinnedExamples: pinned.value.filter((text) => examples.value.includes(text))
    }
  };
};

const readCaptionLanguage = (value: unknown, field: string): ParseResult<string> =>
  typeof value === 'string' && captionLanguagePattern.test(value)
    ? { ok: true, value }
    : invalid(`${field} must be "auto" or a language code such as th, en or zh-Hant.`);

const readAccountSetNumber = (value: unknown, field: string): ParseResult<number> =>
  typeof value === 'number' && Number.isInteger(value) && value >= 1 && value <= captionStyleMaxAccountSet
    ? { ok: true, value }
    : invalid(`${field} must be an integer from 1 to ${captionStyleMaxAccountSet}.`);

/** Parses PUT /caption-style-memory/slots/:accountSet/:captionLanguage. */
export const parseCaptionStyleSlotRequest = (
  params: { accountSet: unknown; captionLanguage: unknown },
  body: unknown
): ParseResult<CaptionStyleSlotInput> => {
  if (typeof params.accountSet !== 'string' || !accountSetPathPattern.test(params.accountSet)) {
    return invalid(`accountSet must be an integer from 1 to ${captionStyleMaxAccountSet}.`);
  }

  const captionLanguage = readCaptionLanguage(params.captionLanguage, 'captionLanguage');
  if (!captionLanguage.ok) return captionLanguage;

  if (!isRecord(body)) {
    return invalid('Request body must be a JSON object with tone, length, emoji and examples.');
  }

  const style = readSlotStyle(body, '');
  if (!style.ok) return style;

  return {
    ok: true,
    value: { accountSet: Number(params.accountSet), captionLanguage: captionLanguage.value, ...style.value }
  };
};

/** Parses PUT /caption-style-memory/settings. */
export const parseCaptionStyleSettingsRequest = (body: unknown): ParseResult<{ rememberEdits: boolean }> => {
  if (!isRecord(body) || typeof body.rememberEdits !== 'boolean') {
    return invalid('rememberEdits must be true or false.');
  }

  return { ok: true, value: { rememberEdits: body.rememberEdits } };
};

const readSlotObject = (value: unknown, prefix: string): ParseResult<CaptionStyleSlotInput> => {
  if (!isRecord(value)) {
    return invalid(`${prefix.slice(0, -1)} must be an object.`);
  }

  const accountSet = readAccountSetNumber(value.accountSet, `${prefix}accountSet`);
  if (!accountSet.ok) return accountSet;
  const captionLanguage = readCaptionLanguage(value.captionLanguage, `${prefix}captionLanguage`);
  if (!captionLanguage.ok) return captionLanguage;
  const style = readSlotStyle(value, prefix);
  if (!style.ok) return style;

  return {
    ok: true,
    value: { accountSet: accountSet.value, captionLanguage: captionLanguage.value, ...style.value }
  };
};

/** Parses POST /caption-style-memory/import. */
export const parseCaptionStyleImportRequest = (
  body: unknown
): ParseResult<{ rememberEdits: boolean; slot: CaptionStyleSlotInput }> => {
  if (!isRecord(body)) {
    return invalid('Request body must be a JSON object with rememberEdits and slot.');
  }

  if (typeof body.rememberEdits !== 'boolean') {
    return invalid('rememberEdits must be true or false.');
  }

  const slot = readSlotObject(body.slot, 'slot.');
  if (!slot.ok) return slot;

  return { ok: true, value: { rememberEdits: body.rememberEdits, slot: slot.value } };
};

/**
 * Reads slots stored in the database with the same rules, but skips malformed
 * or duplicate entries instead of failing, so one bad entry never breaks the
 * member's memory. At most captionStyleMaxSlots are returned.
 */
export const readStoredCaptionStyleSlots = (value: unknown): CaptionStyleSlot[] => {
  if (!Array.isArray(value)) {
    return [];
  }

  const slots: CaptionStyleSlot[] = [];

  for (const entry of value) {
    if (!isRecord(entry) || typeof entry.updatedAt !== 'string' || Number.isNaN(Date.parse(entry.updatedAt))) {
      continue;
    }

    const slot = readSlotObject(entry, 'slot.');

    if (!slot.ok || slots.some((candidate) =>
      candidate.accountSet === slot.value.accountSet && candidate.captionLanguage === slot.value.captionLanguage)) {
      continue;
    }

    slots.push({ ...slot.value, updatedAt: new Date(entry.updatedAt).toISOString() });

    if (slots.length === captionStyleMaxSlots) {
      break;
    }
  }

  return slots;
};
