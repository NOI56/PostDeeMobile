import type { Platform } from '../posts/postStore.js';
import { isValidThreadsTopicTag } from '../posts/threadsPlatform.js';
import type { RealClipPlatformCaptions } from './captionService.js';

// A channel caption with one or two hashtags gives search little to match
// (live check 2026-12-04: channel captions came back with one or two each).
const minChannelHashtags = 3;
// Most a channel's delivered text may hold: the hashtags typed in its caption
// plus its list. Threads takes one topic tag instead of inline hashtags.
const maxChannelHashtags = 5;
const maxThreadsCaptionHashtags = 1;

const hashtagBody = /^[\p{L}\p{M}\p{N}_]+$/u;
// A `#` right after a Latin letter, a digit or URL punctuation belongs to a
// link (`/p#reviews`) or an entity (`&#39;`), not to a hashtag. One attached to
// text of a language written without spaces (`ลอง#ลิปสติก`) still counts.
const typedHashtag = /(?<![A-Za-z0-9_/&=?.:%-])#[\p{L}\p{M}\p{N}_]+/gu;

/**
 * One AI hashtag in the stored form: `#` and one word of letters, marks,
 * digits or `_`. Anything else (not text, empty, several words, punctuation)
 * is undefined, so the caller drops it instead of failing the caption.
 */
export const normalizeCaptionHashtag = (value: unknown) => {
  if (typeof value !== 'string') return undefined;
  const body = value.normalize('NFC').trim().replace(/\s+/gu, ' ').replace(/^#+/u, '');
  return hashtagBody.test(body) ? `#${body}` : undefined;
};

/** The hashtags typed inside a caption's own text, in order. */
export const readTypedHashtags = (caption: string): string[] =>
  (caption.match(typedHashtag) ?? []).map((tag) => tag.normalize('NFC'));

/** A caption without the hashtags typed in it, for measuring its own text. */
export const withoutTypedHashtags = (caption: string) => caption.replace(typedHashtag, '').replace(/\s+/gu, ' ').trim();

/**
 * A channel's caption and hashtag list as they may reach the seller. The app
 * posts the caption with the list after it, so both count towards the most
 * the channel takes (five; Threads one). The prompt asks for no hashtags in
 * the caption, but a model may type some anyway (audit 2026-12-15):
 *
 * - Hashtags typed in the caption count first. Past the limit, a hashtag at
 *   the end of the caption is removed and one inside a sentence keeps its word
 *   without the `#`. On Threads a typed hashtag Threads refuses as a topic
 *   (over 50 characters) also keeps only its word.
 * - The list is filtered before it is cut: unusable entries, repeats, a
 *   hashtag the caption already has and, on Threads, a topic Threads refuses
 *   (over 50 characters) are dropped, then the list fills what is left.
 */
export const fitChannelHashtags = (platform: Platform, caption: string, hashtags: readonly unknown[]) => {
  const limit = platform === 'THREADS' ? maxThreadsCaptionHashtags : maxChannelHashtags;
  let fitted = platform === 'THREADS'
    ? caption.replace(typedHashtag, (tag) => (isValidThreadsTopicTag(tag.slice(1)) ? tag : tag.slice(1)))
    : caption;
  let typedCount = readTypedHashtags(fitted).length;
  while (typedCount > limit) {
    const last = [...fitted.matchAll(typedHashtag)].at(-1);
    if (!last || last.index + last[0].length !== fitted.length) break;
    fitted = fitted.slice(0, last.index).trimEnd();
    typedCount -= 1;
  }
  if (typedCount > limit) {
    let kept = 0;
    fitted = fitted.replace(typedHashtag, (tag) => {
      kept += 1;
      return kept > limit ? tag.slice(1) : tag;
    });
    typedCount = limit;
  }
  const seen = new Set(readTypedHashtags(fitted).map((tag) => tag.toLowerCase()));
  const list: string[] = [];
  for (const value of hashtags) {
    const tag = normalizeCaptionHashtag(value);
    if (!tag || seen.has(tag.toLowerCase())) continue;
    if (platform === 'THREADS' && !isValidThreadsTopicTag(tag.slice(1))) continue;
    seen.add(tag.toLowerCase());
    list.push(tag);
  }
  return { caption: fitted, hashtags: list.slice(0, limit - typedCount) };
};

/**
 * Fills each channel's hashtags up to three from the shared hashtag list, in
 * that list's order and without repeats. Hashtags typed in the channel's
 * caption count as its own. It never invents a hashtag: with a short shared
 * list the channel keeps what it has. Threads keeps its single topic tag.
 * Call it after the script check, so a dropped hashtag stays out.
 */
export const topUpChannelHashtags = (
  sharedHashtags: readonly string[],
  platformCaptions: RealClipPlatformCaptions | undefined
) => {
  for (const [platform, entry] of Object.entries(platformCaptions ?? {})) {
    if (platform === 'THREADS') continue;
    const typed = readTypedHashtags(entry.caption);
    const seen = new Set([...typed, ...entry.hashtags].map((tag) => tag.toLowerCase()));
    // A new array: the draft kept for the audit may share the old one.
    const filled = [...entry.hashtags];
    for (const tag of sharedHashtags) {
      if (typed.length + filled.length >= minChannelHashtags) break;
      const key = tag.toLowerCase();
      if (seen.has(key)) continue;
      seen.add(key);
      filled.push(tag);
    }
    entry.hashtags = filled;
  }
};
