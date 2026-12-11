import { describe, expect, it } from 'vitest';

import {
  estimateCaptionRequestUsd,
  findCaptionModelPrice,
  readGeminiTokenUsage,
  summarizeCaptionTokenUsage,
  type CaptionTokenUsageRequest
} from './captionTokenUsage.js';

// The owner could only estimate what one AI caption costs (2026-12-12): the
// token counts every Gemini response carries were read nowhere.
describe('readGeminiTokenUsage', () => {
  it('reads input, output, thinking and cached tokens with the input split by modality', () => {
    expect(readGeminiTokenUsage({
      candidates: [{ content: { parts: [{ text: '{}' }] } }],
      usageMetadata: {
        promptTokenCount: 6180,
        candidatesTokenCount: 412,
        thoughtsTokenCount: 96,
        totalTokenCount: 6688,
        cachedContentTokenCount: 1024,
        promptTokensDetails: [{ modality: 'TEXT', tokenCount: 420 }, { modality: 'AUDIO', tokenCount: 5760 }],
        cacheTokensDetails: [{ modality: 'TEXT', tokenCount: 1024 }]
      }
    })).toEqual({
      input: 6180, output: 412, thinking: 96, cached: 1024,
      inputByModality: { text: 420, audio: 5760 },
      cachedByModality: { text: 1024 }
    });
  });

  it('defaults missing counts to zero and leaves out an empty cache split', () => {
    expect(readGeminiTokenUsage({ usageMetadata: { promptTokenCount: 900 } })).toEqual({
      input: 900, output: 0, thinking: 0, cached: 0, inputByModality: {}
    });
  });

  it('sums the modality split when the prompt count is missing', () => {
    expect(readGeminiTokenUsage({
      usageMetadata: {
        candidatesTokenCount: 10,
        promptTokensDetails: [{ modality: 'IMAGE', tokenCount: 2580 }, { modality: 'TEXT', tokenCount: 300 }]
      }
    })).toMatchObject({ input: 2880, inputByModality: { image: 2580, text: 300 } });
  });

  it('ignores junk counts and unknown modalities, and adds repeated modalities', () => {
    expect(readGeminiTokenUsage({
      usageMetadata: {
        promptTokenCount: 'lots',
        candidatesTokenCount: -5,
        thoughtsTokenCount: Number.NaN,
        promptTokensDetails: [
          { modality: 'VIDEO', tokenCount: 1000 },
          { modality: 'VIDEO', tokenCount: 500 },
          { modality: 'MODALITY_UNSPECIFIED', tokenCount: 7 },
          { modality: 'HOLOGRAM', tokenCount: 9 },
          { modality: 'AUDIO', tokenCount: '12' },
          'not an entry'
        ]
      }
    })).toEqual({ input: 1500, output: 0, thinking: 0, cached: 0, inputByModality: { video: 1500 } });
  });

  it('returns undefined when the response carries no usage', () => {
    expect(readGeminiTokenUsage({ candidates: [] })).toBeUndefined();
    expect(readGeminiTokenUsage({ usageMetadata: 'none' })).toBeUndefined();
    expect(readGeminiTokenUsage(null)).toBeUndefined();
    expect(readGeminiTokenUsage('text')).toBeUndefined();
  });
});

describe('findCaptionModelPrice', () => {
  it('finds the price of each caption model and of its dated or preview names', () => {
    expect(findCaptionModelPrice('gemini-2.5-flash-lite')).toMatchObject({ input: 0.1, audioInput: 0.3, output: 0.4 });
    expect(findCaptionModelPrice('models/gemini-2.5-flash-lite-preview-09-2025')).toMatchObject({ input: 0.1 });
    expect(findCaptionModelPrice('gemini-3.1-flash-lite')).toMatchObject({ input: 0.25, audioInput: 0.5, output: 1.5 });
    expect(findCaptionModelPrice('gemini-3.1-flash-lite-preview')).toMatchObject({ input: 0.25 });
    expect(findCaptionModelPrice('gemini-3.5-flash-lite')).toMatchObject({ input: 0.3, audioInput: 0.3, output: 2.5 });
  });

  it('does not price a different model whose name only shares a prefix', () => {
    expect(findCaptionModelPrice('gemini-2.5-flash')).toBeUndefined();
    expect(findCaptionModelPrice('gemini-2.5-flash-lite2')).toBeUndefined();
    expect(findCaptionModelPrice('mystery-model')).toBeUndefined();
  });
});

describe('estimateCaptionRequestUsd', () => {
  it('prices audio, other input, cached input and thinking at their own rates', () => {
    // 3.1 Flash-Lite: 4,000 text at 0.25, 4,000 audio at 0.50, 2,000 cached
    // text at 0.025, 500 output + 300 thinking at 1.50 (USD per million).
    expect(estimateCaptionRequestUsd('gemini-3.1-flash-lite', {
      input: 10_000, output: 500, thinking: 300, cached: 2000,
      inputByModality: { text: 6000, audio: 4000 }, cachedByModality: { text: 2000 }
    })).toBeCloseTo(0.00425, 9);
  });

  it('prices cached audio at the cached audio rate', () => {
    // 2.5 Flash-Lite: 1,000 audio at 0.30 + 1,000 cached audio at 0.03.
    expect(estimateCaptionRequestUsd('gemini-2.5-flash-lite', {
      input: 2000, output: 0, thinking: 0, cached: 1000,
      inputByModality: { audio: 2000 }, cachedByModality: { audio: 1000 }
    })).toBeCloseTo(0.00033, 9);
  });

  it('prices input without a modality split at the text rate', () => {
    expect(estimateCaptionRequestUsd('gemini-2.5-flash-lite', {
      input: 1_000_000, output: 0, thinking: 0, cached: 0, inputByModality: {}
    })).toBeCloseTo(0.1, 9);
  });

  it('returns undefined for a model without a price', () => {
    expect(estimateCaptionRequestUsd('mystery-model', {
      input: 10, output: 1, thinking: 0, cached: 0, inputByModality: { text: 10 }
    })).toBeUndefined();
  });
});

describe('summarizeCaptionTokenUsage', () => {
  const evidenceTokens = (output: number, thinking: number) => ({
    input: 50_000, output, thinking, cached: 0, inputByModality: { text: 800, video: 46_000, audio: 3200 }
  });

  it('totals a hedged Smart caption by model and counts requests that reported no tokens', () => {
    const requests: CaptionTokenUsageRequest[] = [
      { model: 'gemini-3.5-flash-lite', stage: 'evidence', result: 'http_429' },
      { model: 'gemini-3.5-flash-lite', stage: 'evidence', result: 'ok', tokens: evidenceTokens(900, 1200) },
      { model: 'gemini-3.5-flash-lite', stage: 'write', result: 'aborted' },
      { model: 'gemini-3.1-flash-lite', stage: 'evidence', result: 'ok', tokens: evidenceTokens(1000, 0) },
      { model: 'gemini-3.1-flash-lite', stage: 'write', result: 'ok',
        tokens: { input: 3000, output: 600, thinking: 0, cached: 0, inputByModality: { text: 3000 } } },
      { model: 'gemini-3.1-flash-lite', stage: 'audit', result: 'ok',
        tokens: { input: 3500, output: 200, thinking: 0, cached: 1024, inputByModality: { text: 3500 } } },
      { model: 'mystery-model', stage: 'evidence', result: 'empty',
        tokens: { input: 100, output: 10, thinking: 0, cached: 0, inputByModality: { text: 100 } } }
    ];

    const summary = summarizeCaptionTokenUsage(requests);

    expect(summary).toMatchObject({
      meteredRequests: 5,
      unmeteredRequests: 1,
      inputTokens: 106_600,
      inputByModality: { text: 8200, video: 92_000, audio: 6400 },
      cachedTokens: 1024,
      outputTokens: 2710,
      thinkingTokens: 1200,
      audioSeconds: 100,
      unpricedModels: ['mystery-model']
    });
    // 3.5: 50,000 input at 0.30 + 2,100 output at 2.50 = 0.02025.
    // 3.1: evidence 0.0148, write 0.00165, audit 0.0009446.
    expect(summary?.estimatedUsd).toBeCloseTo(0.037645, 6);
    expect(summary?.byModel).toEqual([
      { model: 'gemini-3.5-flash-lite', meteredRequests: 1, unmeteredRequests: 1,
        inputTokens: 50_000, outputTokens: 900, thinkingTokens: 1200, estimatedUsd: 0.02025 },
      { model: 'gemini-3.1-flash-lite', meteredRequests: 3, unmeteredRequests: 0,
        inputTokens: 56_500, outputTokens: 1800, thinkingTokens: 0, estimatedUsd: 0.017395 },
      { model: 'mystery-model', meteredRequests: 1, unmeteredRequests: 0,
        inputTokens: 100, outputTokens: 10, thinkingTokens: 0 }
    ]);
  });

  it('adds the clip length when the request knew it and leaves out what is empty', () => {
    const summary = summarizeCaptionTokenUsage([
      { model: 'gemini-2.5-flash-lite', stage: 'evidence', result: 'ok',
        tokens: { input: 420, output: 40, thinking: 0, cached: 0, inputByModality: { text: 420 } } }
    ], { clipSeconds: 75 });

    expect(summary).toEqual({
      meteredRequests: 1, unmeteredRequests: 0,
      inputTokens: 420, inputByModality: { text: 420 }, cachedTokens: 0, outputTokens: 40, thinkingTokens: 0,
      clipSeconds: 75,
      estimatedUsd: 0.000058,
      byModel: [{ model: 'gemini-2.5-flash-lite', meteredRequests: 1, unmeteredRequests: 0,
        inputTokens: 420, outputTokens: 40, thinkingTokens: 0, estimatedUsd: 0.000058 }]
    });
  });

  it('counts a failed HTTP request as neither metered nor possibly billed', () => {
    expect(summarizeCaptionTokenUsage([
      { model: 'gemini-2.5-flash-lite', stage: 'evidence', result: 'http_503' }
    ])).toMatchObject({ meteredRequests: 0, unmeteredRequests: 0, inputTokens: 0, estimatedUsd: 0 });
  });

  it('returns undefined when no model was asked', () => {
    expect(summarizeCaptionTokenUsage([])).toBeUndefined();
  });
});
