import { summarizeCaptionTokenUsage } from './captionTokenUsage.js';
import type { RealClipCaptionTraceEvent } from './realClipCaptionProvider.js';

export type CaptionTraceOutcome =
  | 'ok'
  | 'fallback_insufficient_evidence'
  | 'fallback_provider_unavailable'
  | 'timeout'
  | 'client_closed'
  | 'seller_cancelled'
  | 'media_error'
  | 'media_busy'
  | 'quota_reached';

/**
 * One operations-log line per AI caption request, written when the response
 * closes: tier, timings, which models ran, how each Gemini request ended, the
 * language codes behind the caption language, and the tokens the caption used
 * with their estimated cost (`tokenUsage`).
 * Never logs media, storage keys, user ids, transcripts, caption text, keys or
 * error messages.
 */
export const createCaptionRequestTrace = ({ clipSeconds, ...base }: {
  tier: string;
  mode: string;
  channels: number;
  /** The time this request was given, after any limit the app sent. */
  deadlineMs?: number;
  /** What the app said it still waits, when it sent one. */
  clientTimeoutMs?: number;
  /** Clip length when the request said it (the end of its last part). */
  clipSeconds?: number;
}) => {
  const startedAt = Date.now();
  const at = () => Date.now() - startedAt;
  const details: Record<string, unknown> = {};
  const requests: Omit<Extract<RealClipCaptionTraceEvent, { type: 'request' }>, 'type'>[] = [];
  const models: Omit<Extract<RealClipCaptionTraceEvent, { type: 'model' }>, 'type'>[] = [];
  const languages: Omit<Extract<RealClipCaptionTraceEvent, { type: 'language' }>, 'type'>[] = [];
  const openingChecks: Omit<Extract<RealClipCaptionTraceEvent, { type: 'openings' }>, 'type'>[] = [];
  let outcome: CaptionTraceOutcome | undefined;
  let logged = false;

  return {
    // Time spent waiting for a media slot (0 when one was free).
    slotWaited: (waitedMs: number) => {
      details.slotWaitMs = waitedMs;
    },
    // `mediaInput` says whether the clip went inline or as a link
    // (AI_CAPTION_MEDIA_INPUT); older callers leave it out.
    mediaReady: (mediaBytes: number, frames: number, mediaInput?: 'inline' | 'url') => {
      Object.assign(details, { mediaMs: at(), mediaBytes, frames, ...(mediaInput ? { mediaInput } : {}) });
    },
    providerStarted: () => {
      details.providerStartMs = at();
    },
    // Counts only, for a request with parts: parts asked for and openings
    // answered. The opening text is never logged.
    partOpenings: (parts: number, written: number) => {
      Object.assign(details, { parts, partOpenings: written });
    },
    onProviderEvent: (event: RealClipCaptionTraceEvent) => {
      const { type, ...fields } = event;
      if (event.type === 'request') requests.push(fields as (typeof requests)[number]);
      else if (event.type === 'model') models.push(fields as (typeof models)[number]);
      else if (event.type === 'language') languages.push(fields as (typeof languages)[number]);
      else if (event.type === 'openings') openingChecks.push(fields as (typeof openingChecks)[number]);
      else details.backup = fields;
    },
    setOutcome: (value: CaptionTraceOutcome, answer?: { answeredBy?: string; model?: string }) => {
      outcome = value;
      if (answer?.answeredBy) details.answeredBy = answer.answeredBy;
      if (answer?.model) details.model = answer.model;
    },
    log: (status: number, finished: boolean) => {
      if (logged) return;
      logged = true;
      const tokenUsage = summarizeCaptionTokenUsage(requests, clipSeconds === undefined ? {} : { clipSeconds });
      console.info('AI caption trace', JSON.stringify({
        ...base,
        status: finished ? status : null,
        outcome: outcome ?? (finished ? 'error' : 'client_closed'),
        totalMs: at(),
        ...details,
        requests,
        models,
        ...(languages.length > 0 ? { languages } : {}),
        ...(openingChecks.length > 0 ? { openingChecks } : {}),
        ...(tokenUsage ? { tokenUsage } : {})
      }));
    }
  };
};
