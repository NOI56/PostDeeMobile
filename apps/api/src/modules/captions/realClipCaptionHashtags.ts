import type { RealClipPlatformCaptions } from './captionService.js';

// A channel caption with one or two hashtags gives search little to match
// (live check 2026-12-04: channel captions came back with one or two each).
const minChannelHashtags = 3;

/**
 * Fills each channel's hashtags up to three from the shared hashtag list, in
 * that list's order and without repeats. It never invents a hashtag: with a
 * short shared list the channel keeps what it has. Threads keeps its single
 * topic tag. Call it after the script check, so a dropped hashtag stays out.
 */
export const topUpChannelHashtags = (
  sharedHashtags: readonly string[],
  platformCaptions: RealClipPlatformCaptions | undefined
) => {
  for (const [platform, entry] of Object.entries(platformCaptions ?? {})) {
    if (platform === 'THREADS') continue;
    const seen = new Set(entry.hashtags.map((tag) => tag.toLowerCase()));
    // A new array: the draft kept for the audit may share the old one.
    const filled = [...entry.hashtags];
    for (const tag of sharedHashtags) {
      if (filled.length >= minChannelHashtags) break;
      const key = tag.toLowerCase();
      if (seen.has(key)) continue;
      seen.add(key);
      filled.push(tag);
    }
    entry.hashtags = filled;
  }
};
