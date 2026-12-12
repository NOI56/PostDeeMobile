import type { RealClipCaptionTier } from './captionService.js';
import { isSmartCaptionModelConfigured } from './realClipCaptionProvider.js';

/**
 * Whether a caption tier whose primary model is `model` gets the clip as a
 * signed link when AI_CAPTION_MEDIA_INPUT=url. Models of the Gemini 1 and 2
 * families get the downloaded clip instead.
 *
 * Live probe 2026-12-12 (one 12.6 s clip): gemini-2.5-flash-lite read the
 * linked clip correctly but took 9.8 s, against 3.0 s for the same clip
 * inline and 5.5 s for gemini-3.1-flash-lite by link. On Staging its
 * evidence stage took 8–10 s on a 60 s linked clip and passed the stage
 * limit on a 4-minute one, so the pricier backup model started at the 8 s
 * hedge almost every time. Google also reports no tokens for a clip 2.5
 * fetched itself, so the caption trace could not show what it used. The
 * Gemini 2.0 family does not take links at all. Gemini 3 models count the
 * linked clip as video tokens and kept Smart under 8 s.
 */
export const captionModelTakesClipLinks = (model: string) =>
  !/^(?:models\/)?gemini-[12](?:\.|-)/iu.test(model.trim());

/** The tiers that get the clip as a link in url mode, from the configured models. */
export const readCaptionTiersTakingClipLinks = (config: {
  geminiCaptionModel: string;
  geminiCaptionSmartModel?: string;
}): RealClipCaptionTier[] => [
  ...(captionModelTakesClipLinks(config.geminiCaptionModel) ? ['standard' as const] : []),
  ...(isSmartCaptionModelConfigured(config.geminiCaptionSmartModel) &&
    captionModelTakesClipLinks(config.geminiCaptionSmartModel ?? '') ? ['smart' as const] : [])
];
