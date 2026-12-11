/**
 * Token counts of the Gemini requests behind one AI caption, and their
 * estimated cost, for the operations log. Counts and model ids only: never
 * text, media or keys. Nothing here is shown to sellers.
 */

export type CaptionTokenModality = 'text' | 'image' | 'video' | 'audio' | 'document';

/** What one `generateContent` response says it used (`usageMetadata`). */
export type CaptionRequestTokens = {
  /** `promptTokenCount`: everything sent, media and cached tokens included. */
  input: number;
  /** `candidatesTokenCount`: the answer. */
  output: number;
  /** `thoughtsTokenCount`: thinking, billed at the output price. */
  thinking: number;
  /** `cachedContentTokenCount`: the part of `input` billed at the cache price. */
  cached: number;
  /** `promptTokensDetails` by modality; modalities it leaves out are absent. */
  inputByModality: Partial<Record<CaptionTokenModality, number>>;
  /** `cacheTokensDetails` by modality, only when something was cached. */
  cachedByModality?: Partial<Record<CaptionTokenModality, number>>;
  /**
   * `toolUsePromptTokenCount`, only when above 0: content the model fetched
   * itself, which may include a clip sent as a link. Billed as input.
   */
  toolUse?: number;
  /** `toolUsePromptTokensDetails` by modality, only with `toolUse`. */
  toolUseByModality?: Partial<Record<CaptionTokenModality, number>>;
  /**
   * `totalTokenCount` beyond input, tool use, output and thinking, only when
   * above 0. Normally absent; tokens counted here are not priced.
   */
  unlisted?: number;
};

const modalities: Record<string, CaptionTokenModality> = {
  TEXT: 'text', IMAGE: 'image', VIDEO: 'video', AUDIO: 'audio', DOCUMENT: 'document'
};

const readCount = (value: unknown) =>
  typeof value === 'number' && Number.isFinite(value) && value >= 0 ? Math.round(value) : undefined;

const readModalityCounts = (value: unknown) => {
  const counts: Partial<Record<CaptionTokenModality, number>> = {};
  if (!Array.isArray(value)) return counts;
  for (const entry of value as unknown[]) {
    if (typeof entry !== 'object' || entry === null) continue;
    const { modality, tokenCount } = entry as { modality?: unknown; tokenCount?: unknown };
    const name = typeof modality === 'string' ? modalities[modality] : undefined;
    const count = readCount(tokenCount);
    if (name && count !== undefined) counts[name] = (counts[name] ?? 0) + count;
  }
  return counts;
};

const sumCounts = (counts: Partial<Record<CaptionTokenModality, number>>) =>
  Object.values(counts).reduce((total, count) => total + count, 0);

/** The token counts of one Gemini response, or undefined when it has none. */
export const readGeminiTokenUsage = (payload: unknown): CaptionRequestTokens | undefined => {
  if (typeof payload !== 'object' || payload === null) return undefined;
  const usage = (payload as { usageMetadata?: unknown }).usageMetadata;
  if (typeof usage !== 'object' || usage === null) return undefined;
  const fields = usage as Record<string, unknown>;
  const inputByModality = readModalityCounts(fields.promptTokensDetails);
  const cachedByModality = readModalityCounts(fields.cacheTokensDetails);
  const cached = readCount(fields.cachedContentTokenCount) ?? sumCounts(cachedByModality);
  const toolUseByModality = readModalityCounts(fields.toolUsePromptTokensDetails);
  const toolUse = readCount(fields.toolUsePromptTokenCount) ?? sumCounts(toolUseByModality);
  const input = readCount(fields.promptTokenCount) ?? sumCounts(inputByModality);
  const output = readCount(fields.candidatesTokenCount) ?? 0;
  const thinking = readCount(fields.thoughtsTokenCount) ?? 0;
  const unlisted = (readCount(fields.totalTokenCount) ?? 0) - input - toolUse - output - thinking;
  return {
    input,
    output,
    thinking,
    cached,
    inputByModality,
    ...(cached > 0 && Object.keys(cachedByModality).length > 0 ? { cachedByModality } : {}),
    ...(toolUse > 0 ? { toolUse, ...(Object.keys(toolUseByModality).length > 0 ? { toolUseByModality } : {}) } : {}),
    ...(unlisted > 0 ? { unlisted } : {})
  };
};

/** USD per million tokens. */
export type CaptionModelPrice = {
  /** Text, image and video input. */
  input: number;
  audioInput: number;
  /** Output, thinking included. */
  output: number;
  cachedInput: number;
  cachedAudioInput: number;
};

// Gemini Developer API, paid tier, Standard (not Batch, Flex or Priority).
// Read 2026-12-12 from https://ai.google.dev/gemini-api/docs/pricing (served
// at https://aistudio.google.com/docs/pricing). None of these models has a
// long-prompt price tier. Check the page again before trusting a cost figure
// from a later date, and add a model here when the caption models change.
const captionModelPrices: Record<string, CaptionModelPrice> = {
  'gemini-2.5-flash-lite': { input: 0.1, audioInput: 0.3, output: 0.4, cachedInput: 0.01, cachedAudioInput: 0.03 },
  'gemini-3.1-flash-lite': { input: 0.25, audioInput: 0.5, output: 1.5, cachedInput: 0.025, cachedAudioInput: 0.05 },
  'gemini-3.5-flash-lite': { input: 0.3, audioInput: 0.3, output: 2.5, cachedInput: 0.03, cachedAudioInput: 0.03 }
};

/**
 * The price of a model id, also under a dated or preview name such as
 * `gemini-2.5-flash-lite-preview-09-2025`; undefined for any other model.
 */
export const findCaptionModelPrice = (model: string): CaptionModelPrice | undefined => {
  const name = model.trim().toLowerCase().replace(/^models\//, '');
  const key = Object.keys(captionModelPrices)
    .filter((candidate) => name === candidate || name.startsWith(`${candidate}-`))
    .sort((a, b) => b.length - a.length)[0];
  return key ? captionModelPrices[key] : undefined;
};

/** Estimated USD for one request, or undefined for a model without a price. */
export const estimateCaptionRequestUsd = (model: string, tokens: CaptionRequestTokens) => {
  const price = findCaptionModelPrice(model);
  if (!price) return undefined;
  // Cached tokens without a modality split are taken as text, the usual case.
  const cachedAudio = Math.min(tokens.cachedByModality?.audio ?? 0, tokens.cached);
  const cachedOther = tokens.cached - cachedAudio;
  const audio = Math.min(tokens.inputByModality.audio ?? 0, tokens.input);
  const freshAudio = Math.max(0, audio - cachedAudio);
  const freshOther = Math.max(0, tokens.input - audio - cachedOther);
  const toolUse = tokens.toolUse ?? 0;
  const toolUseAudio = Math.min(tokens.toolUseByModality?.audio ?? 0, toolUse);
  return (
    (freshOther + toolUse - toolUseAudio) * price.input +
    (freshAudio + toolUseAudio) * price.audioInput +
    cachedOther * price.cachedInput +
    cachedAudio * price.cachedAudioInput +
    (tokens.output + tokens.thinking) * price.output
  ) / 1_000_000;
};

export type CaptionTokenUsageRequest = {
  model: string;
  stage: string;
  result: string;
  tokens?: CaptionRequestTokens;
};

export type CaptionModelTokenUsage = {
  model: string;
  meteredRequests: number;
  unmeteredRequests: number;
  inputTokens: number;
  /** Fetched-content tokens (`toolUse`), only when above 0. */
  toolUseTokens?: number;
  outputTokens: number;
  thinkingTokens: number;
  /** Absent for a model without a price. */
  estimatedUsd?: number;
};

export type CaptionTokenUsageSummary = {
  /** Requests whose response reported token counts. */
  meteredRequests: number;
  /**
   * Requests that were sent but reported no counts (cut off, timed out,
   * unreadable, or a response without usage). They may still have been
   * billed, so `estimatedUsd` is a floor when this is above 0. A request that
   * answered an HTTP error is not billed and is not counted here.
   */
  unmeteredRequests: number;
  inputTokens: number;
  inputByModality: Partial<Record<CaptionTokenModality, number>>;
  /** Tokens of content the models fetched themselves; only when above 0. */
  toolUseTokens?: number;
  toolUseByModality?: Partial<Record<CaptionTokenModality, number>>;
  /** Total tokens no other count explains (not priced); only when above 0. */
  unlistedTokens?: number;
  cachedTokens: number;
  outputTokens: number;
  thinkingTokens: number;
  /** Clip length from the evidence stage's audio tokens (32 per second). */
  audioSeconds?: number;
  /** Clip length the request gave (the end of its last part). */
  clipSeconds?: number;
  /** Sum over priced models; see `unpricedModels` and `unmeteredRequests`. */
  estimatedUsd: number;
  byModel: CaptionModelTokenUsage[];
  /** Models that used tokens but have no price in the table. */
  unpricedModels?: string[];
};

// Gemini API audio understanding docs (read 2026-12-12): "32 tokens per
// second of audio (1 minute = 1,920 tokens)".
const audioTokensPerSecond = 32;

const roundUsd = (usd: number) => Math.round(usd * 1_000_000) / 1_000_000;

/** One cost summary for a caption's requests; undefined when none was sent. */
export const summarizeCaptionTokenUsage = (
  requests: readonly CaptionTokenUsageRequest[],
  options: { clipSeconds?: number } = {}
): CaptionTokenUsageSummary | undefined => {
  if (requests.length === 0) return undefined;
  const byModel = new Map<string, CaptionModelTokenUsage & { usd: number; toolUse: number }>();
  const inputByModality: Partial<Record<CaptionTokenModality, number>> = {};
  const toolUseByModality: Partial<Record<CaptionTokenModality, number>> = {};
  const totals = { metered: 0, unmetered: 0, input: 0, toolUse: 0, unlisted: 0, cached: 0, output: 0, thinking: 0, usd: 0 };
  let evidenceAudioTokens = 0;

  for (const request of requests) {
    let model = byModel.get(request.model);
    if (!model) {
      model = {
        model: request.model, meteredRequests: 0, unmeteredRequests: 0,
        inputTokens: 0, outputTokens: 0, thinkingTokens: 0, usd: 0, toolUse: 0
      };
      byModel.set(request.model, model);
    }
    const { tokens } = request;
    if (!tokens) {
      if (!request.result.startsWith('http_')) {
        model.unmeteredRequests += 1;
        totals.unmetered += 1;
      }
      continue;
    }
    model.meteredRequests += 1;
    model.inputTokens += tokens.input;
    model.outputTokens += tokens.output;
    model.thinkingTokens += tokens.thinking;
    model.toolUse += tokens.toolUse ?? 0;
    totals.metered += 1;
    totals.input += tokens.input;
    totals.toolUse += tokens.toolUse ?? 0;
    totals.unlisted += tokens.unlisted ?? 0;
    totals.cached += tokens.cached;
    totals.output += tokens.output;
    totals.thinking += tokens.thinking;
    for (const [modality, count] of Object.entries(tokens.inputByModality) as [CaptionTokenModality, number][]) {
      inputByModality[modality] = (inputByModality[modality] ?? 0) + count;
    }
    for (const [modality, count] of Object.entries(tokens.toolUseByModality ?? {}) as [CaptionTokenModality, number][]) {
      toolUseByModality[modality] = (toolUseByModality[modality] ?? 0) + count;
    }
    if (request.stage === 'evidence') {
      evidenceAudioTokens = Math.max(evidenceAudioTokens,
        (tokens.inputByModality.audio ?? 0) + (tokens.toolUseByModality?.audio ?? 0));
    }
    const usd = estimateCaptionRequestUsd(request.model, tokens) ?? 0;
    model.usd += usd;
    totals.usd += usd;
  }

  const models = [...byModel.values()];
  const isPriced = (model: string) => findCaptionModelPrice(model) !== undefined;
  const unpricedModels = models
    .filter((model) => model.meteredRequests > 0 && !isPriced(model.model))
    .map((model) => model.model);
  return {
    meteredRequests: totals.metered,
    unmeteredRequests: totals.unmetered,
    inputTokens: totals.input,
    inputByModality,
    ...(totals.toolUse > 0 ? { toolUseTokens: totals.toolUse } : {}),
    ...(Object.keys(toolUseByModality).length > 0 ? { toolUseByModality } : {}),
    ...(totals.unlisted > 0 ? { unlistedTokens: totals.unlisted } : {}),
    cachedTokens: totals.cached,
    outputTokens: totals.output,
    thinkingTokens: totals.thinking,
    ...(evidenceAudioTokens > 0 ? { audioSeconds: Math.round(evidenceAudioTokens / audioTokensPerSecond) } : {}),
    ...(options.clipSeconds === undefined ? {} : { clipSeconds: options.clipSeconds }),
    estimatedUsd: roundUsd(totals.usd),
    byModel: models.map(({ usd, toolUse, ...model }) => ({
      ...model,
      ...(toolUse > 0 ? { toolUseTokens: toolUse } : {}),
      ...(isPriced(model.model) ? { estimatedUsd: roundUsd(usd) } : {})
    })),
    ...(unpricedModels.length > 0 ? { unpricedModels } : {})
  };
};
